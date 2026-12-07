-- ServerScriptService/Services/ResourceService.luau
-- Server-authoritative depletable natural resources (50-wood trees, rocks, non-depletable farms) & safe respawn (V0.3 W1)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GridMath = require(Shared:WaitForChild("GridMath"))

local PlotService = require(script.Parent.PlotService)
local NavigationService = require(script.Parent.NavigationService)

local ResourceService = {}

export type ResourceNode = {
	id: string,
	defId: string, -- "Tree" | "Rock" | "Farm"
	resourceType: string, -- "Wood" | "Stone" | "Food"
	plotId: number,
	regionId: string,
	accessPolicy: string, -- "OwnerOnly" | "Shared"
	plotOrigin: Vector3,
	gx: number,
	gz: number,
	worldPos: Vector3,
	maxCapacity: number,
	remaining: number,
	depletable: boolean,
	active: boolean,
	model: Model?,
	label: TextLabel?,
}

local nodes: { [string]: ResourceNode } = {}
local regionActiveCounts: { [string]: number } = {}
local pendingRespawns = 0
local pendingByRegion: { [string]: number } = {}
local replLoopStarted = false
local nextSeq = 100
local ageProvider: ((Player) -> number)? = nil
local mergeCountProvider: ((Player) -> number)? = nil

function ResourceService.SetAgeProvider(fn: ((Player) -> number)?)
	ageProvider = fn
end

function ResourceService.SetMergeCountProvider(fn: ((Player) -> number)?)
	mergeCountProvider = fn
end

function ResourceService.IsOnProtectedRoad(pos: Vector3): boolean
	for _, r in ipairs(Config.PROTECTED_ROADS) do
		if pos.X >= r.MinX and pos.X <= r.MaxX and pos.Z >= r.MinZ and pos.Z <= r.MaxZ then
			return true
		end
	end
	return false
end

function ResourceService.IsInsideAnyPlot(pos: Vector3): boolean
	local half = Config.PLOT_SIZE * 0.5 + 3
	for _, origin in ipairs(Config.PLOT_ORIGINS) do
		if math.abs(pos.X - origin.X) <= half and math.abs(pos.Z - origin.Z) <= half then
			return true
		end
	end
	return false
end

local isOnProtectedRoad = ResourceService.IsOnProtectedRoad
local isInsideAnyPlot = ResourceService.IsInsideAnyPlot

local function makePart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		(part :: any)[k] = v
	end
	return part
end

local function attachCapacityLabel(adornee: BasePart, text: string): TextLabel
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(110, 22)
	bb.StudsOffset = Vector3.new(0, 4.2, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 220
	bb.Parent = adornee

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Color3.fromRGB(22, 30, 38)
	lbl.BackgroundTransparency = 0.25
	lbl.TextColor3 = Color3.fromRGB(235, 245, 235)
	lbl.Font = Enum.Font.GothamSemibold
	lbl.TextSize = 11
	lbl.Text = text
	lbl.Parent = bb
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 5)
	c.Parent = lbl
	return lbl
end

local function buildResourceModel(defId: string, pos: Vector3, nodeId: string, maxCap: number, parent: Instance): (Model, TextLabel?)
	local model = Instance.new("Model")
	model.Name = nodeId
	local lbl: TextLabel? = nil

	if defId == "Tree" then
		makePart({ Name = "Trunk", Size = Vector3.new(1.2, 3.6, 1.2), Position = pos + Vector3.new(0, 1.8, 0), Color = Color3.fromRGB(124, 83, 52), Material = Enum.Material.SmoothPlastic, Parent = model })
		local canopy = makePart({ Name = "Canopy", Size = Vector3.new(4.2, 4.2, 4.2), Position = pos + Vector3.new(0, 5.2, 0), Color = Color3.fromRGB(64, 156, 76), Material = Enum.Material.SmoothPlastic, Parent = model })
		lbl = attachCapacityLabel(canopy, string.format("Ağaç · %d/%d", maxCap, maxCap))
	elseif defId == "Rock" then
		local rock = makePart({ Name = "RockMain", Size = Vector3.new(3.8, 2.6, 3.4), Position = pos + Vector3.new(0, 1.3, 0), Color = Color3.fromRGB(134, 140, 148), Material = Enum.Material.SmoothPlastic, Parent = model })
		lbl = attachCapacityLabel(rock, string.format("Kaya · %d/%d", maxCap, maxCap))
	elseif defId == "IronVein" then
		local rock = makePart({ Name = "IronRock", Size = Vector3.new(4.0, 2.8, 3.6), Position = pos + Vector3.new(0, 1.4, 0), Color = Color3.fromRGB(88, 84, 86), Material = Enum.Material.Slate, Parent = model })
		makePart({ Name = "OreStreak", Size = Vector3.new(2.2, 1.2, 3.8), Position = rock.Position + Vector3.new(0, 0.3, 0), Color = Color3.fromRGB(184, 108, 62), Material = Enum.Material.Metal, Parent = model })
		lbl = attachCapacityLabel(rock, string.format("Demir · %d/%d", maxCap, maxCap))
	else
		makePart({ Name = "Soil", Size = Vector3.new(Config.CELL_SIZE * 0.88, 0.35, Config.CELL_SIZE * 0.88), Position = pos + Vector3.new(0, 0.18, 0), Color = Color3.fromRGB(132, 92, 54), Material = Enum.Material.SmoothPlastic, Parent = model })
		makePart({ Name = "Wheat", Size = Vector3.new(Config.CELL_SIZE * 0.76, 1.1, Config.CELL_SIZE * 0.76), Position = pos + Vector3.new(0, 0.85, 0), Color = Color3.fromRGB(224, 194, 72), Material = Enum.Material.SmoothPlastic, Parent = model })
	end

	model.Parent = parent
	return model, lbl
end

local function spawnNode(plotId: number, plotOrigin: Vector3, plotModel: Model, defId: string, gx: number, gz: number, forcedId: string?): ResourceNode?
	local def = Config.RESOURCE_TYPES[defId]
	if not def then
		return nil
	end
	if not PlotService.CanPlace(plotId, gx, gz, 1, 1) then
		return nil
	end

	local nodeId = forcedId
	if not nodeId then
		nextSeq += 1
		nodeId = defId .. "_" .. tostring(nextSeq)
	end

	local ok = PlotService.Occupy(plotId, gx, gz, 1, 1, {
		kind = "Resource",
		id = nodeId,
		label = def.label .. " (" .. (if def.resourceType == "Wood" then "Odun" elseif def.resourceType == "Stone" then "Taş" else "Gıda") .. ")",
	})
	if not ok then
		return nil
	end

	local worldPos = GridMath.gridToWorld(plotOrigin, gx, gz, 0.5)
	local model, lbl = buildResourceModel(defId, worldPos, nodeId, def.maxCapacity, plotModel)
	local regId = "Plot_" .. tostring(plotId)
	model:SetAttribute("ResourceId", nodeId)
	model:SetAttribute("RegionId", regId)

	local record: ResourceNode = {
		id = nodeId,
		defId = defId,
		resourceType = def.resourceType,
		plotId = plotId,
		regionId = regId,
		accessPolicy = "OwnerOnly",
		plotOrigin = plotOrigin,
		gx = gx,
		gz = gz,
		worldPos = worldPos,
		maxCapacity = def.maxCapacity,
		remaining = def.maxCapacity,
		depletable = def.depletable,
		active = true,
		model = model,
		label = lbl,
	}

	nodes[nodeId] = record
	regionActiveCounts[regId] = (regionActiveCounts[regId] or 0) + 1
	return record
end

local function findSharedFreePos(regionDef: any): Vector3?
	local b = regionDef.WorldBounds
	local cell = Config.CELL_SIZE
	local minNx = math.ceil(b.MinX / cell)
	local maxNx = math.floor(b.MaxX / cell)
	local minNz = math.ceil(b.MinZ / cell)
	local maxNz = math.floor(b.MaxZ / cell)
	for _ = 1, 50 do
		local nx = math.random(minNx, maxNx)
		local nz = math.random(minNz, maxNz)
		local wp = NavigationService.NavToWorld(nx, nz, 0.5)
		if NavigationService.IsWalkableNav(nx, nz) and not isOnProtectedRoad(wp) and not isInsideAnyPlot(wp) then
			return wp
		end
	end
	return nil
end

local function spawnSharedNode(regionDef: any, regionFolder: Instance, defId: string): ResourceNode?
	local def = Config.RESOURCE_TYPES[defId]
	if not def then
		return nil
	end
	local regId = regionDef.RegionId
	if (regionActiveCounts[regId] or 0) >= regionDef.MaximumActiveNodes then
		return nil
	end
	local wp = findSharedFreePos(regionDef)
	if not wp then
		return nil
	end

	nextSeq += 1
	local nodeId = regId .. "_" .. defId .. "_" .. tostring(nextSeq)
	NavigationService.SetWorldObstacle(wp, nodeId)

	local model, lbl = buildResourceModel(defId, wp, nodeId, def.maxCapacity, regionFolder)
	model:SetAttribute("ResourceId", nodeId)
	model:SetAttribute("RegionId", regId)

	local record: ResourceNode = {
		id = nodeId,
		defId = defId,
		resourceType = def.resourceType,
		plotId = 0,
		regionId = regId,
		accessPolicy = regionDef.AccessPolicy or "Shared",
		plotOrigin = Vector3.zero,
		gx = 0,
		gz = 0,
		worldPos = wp,
		maxCapacity = def.maxCapacity,
		remaining = def.maxCapacity,
		depletable = def.depletable,
		active = true,
		model = model,
		label = lbl,
	}

	nodes[nodeId] = record
	regionActiveCounts[regId] = (regionActiveCounts[regId] or 0) + 1
	return record
end

local function findRandomFreeCell(plotId: number): (number?, number?)
	for _ = 1, 40 do
		local gx = math.random(1, Config.GRID_SIZE)
		local gz = math.random(1, Config.GRID_SIZE)
		if PlotService.CanPlace(plotId, gx, gz, 1, 1) then
			return gx, gz
		end
	end
	return nil, nil
end

function ResourceService.InitAllPlots()
	nodes = {}
	regionActiveCounts = {}
	pendingRespawns = 0
	pendingByRegion = {}
	local world = workspace:FindFirstChild("World")
	local plotsFolder = world and world:FindFirstChild("Plots")
	if not plotsFolder then
		return
	end

	for plotId, origin in ipairs(Config.PLOT_ORIGINS) do
		local plotModel = plotsFolder:FindFirstChild("Plot_" .. tostring(plotId))
		if plotModel and plotModel:IsA("Model") then
			-- Remove static S1 placeholder resource models & vacate their cells so ResourceService owns them
			for _, oldName in ipairs({ "PlaceholderTree_1", "PlaceholderTree_2", "PlaceholderRock_1", "PlaceholderRock_2", "PlaceholderFarm_1" }) do
				local old = plotModel:FindFirstChild(oldName)
				if old then old:Destroy() end
			end
			PlotService.Vacate(plotId, 2, 2, 1, 1)
			PlotService.Vacate(plotId, 3, 2, 1, 1)
			PlotService.Vacate(plotId, 11, 2, 1, 1)
			PlotService.Vacate(plotId, 11, 11, 1, 1)
			PlotService.Vacate(plotId, 2, 11, 1, 1)

			-- Spawn dynamic depletable resources with plot-unique IDs
			spawnNode(plotId, origin, plotModel, "Tree", 2, 2, if plotId == 1 then "Tree_1" else nil)
			spawnNode(plotId, origin, plotModel, "Tree", 3, 2, if plotId == 1 then "Tree_2" else nil)
			spawnNode(plotId, origin, plotModel, "Rock", 11, 2, if plotId == 1 then "Rock_1" else nil)
			spawnNode(plotId, origin, plotModel, "Rock", 11, 11, if plotId == 1 then "Rock_2" else nil)
			spawnNode(plotId, origin, plotModel, "Farm", 2, 11, if plotId == 1 then "Farm_1" else nil)
		end
	end
end

function ResourceService.InitSharedRegions()
	local world = workspace:FindFirstChild("World")
	if not world then
		return
	end
	local existing = world:FindFirstChild("SharedRegions")
	if existing then
		existing:Destroy()
	end
	local sharedFolder = Instance.new("Folder")
	sharedFolder.Name = "SharedRegions"
	sharedFolder.Parent = world

	for _, regionDef in pairs(Config.REGIONS) do
		local rFolder = Instance.new("Folder")
		rFolder.Name = regionDef.RegionId
		rFolder.Parent = sharedFolder

		local b = regionDef.WorldBounds
		local cx = (b.MinX + b.MaxX) * 0.5
		local cz = (b.MinZ + b.MaxZ) * 0.5
		local pad = makePart({
			Name = "RegionGround",
			Size = Vector3.new(b.MaxX - b.MinX, 0.3, b.MaxZ - b.MinZ),
			Position = Vector3.new(cx, -0.32, cz),
			Color = regionDef.GroundColor or Color3.fromRGB(78, 128, 72),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CanQuery = false,
			Parent = rFolder,
		})
		pad.CastShadow = false

		local signAnchor = makePart({
			Name = "RegionSign",
			Size = Vector3.new(1, 1, 1),
			Position = Vector3.new(cx, 12, cz),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			Parent = rFolder,
		})
		local bb = Instance.new("BillboardGui")
		bb.Size = UDim2.fromOffset(160, 30)
		bb.AlwaysOnTop = true
		bb.MaxDistance = 380
		bb.Parent = signAnchor
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundColor3 = Color3.fromRGB(22, 30, 42)
		lbl.BackgroundTransparency = 0.25
		lbl.TextColor3 = Color3.fromRGB(245, 248, 255)
		lbl.Font = Enum.Font.GothamBold
		lbl.TextSize = 14
		lbl.Text = regionDef.Label
		lbl.Parent = bb
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 7)
		c.Parent = lbl

		for _ = 1, regionDef.MaximumActiveNodes do
			local defId = regionDef.AllowedResourceTypes[math.random(1, #regionDef.AllowedResourceTypes)]
			spawnSharedNode(regionDef, rFolder, defId)
		end
	end

	-- Centralized low-frequency replenishment loop (prevents permanent region shrinkage — W2.1)
	if not replLoopStarted then
		replLoopStarted = true
		task.spawn(function()
			while true do
				task.wait(15)
				local w = workspace:FindFirstChild("World")
				local sf = w and w:FindFirstChild("SharedRegions")
				if not sf then
					continue
				end
				for regId, regionDef in pairs(Config.REGIONS) do
					local active = regionActiveCounts[regId] or 0
					local pending = pendingByRegion[regId] or 0
					local deficit = regionDef.MaximumActiveNodes - (active + pending)
					if deficit > 0 then
						local rf = sf:FindFirstChild(regId)
						if rf then
							local defId = regionDef.AllowedResourceTypes[math.random(1, #regionDef.AllowedResourceTypes)]
							spawnSharedNode(regionDef, rf, defId)
						end
					end
				end
			end
		end)
	end
end

-- Find nearest REACHABLE active node (checks up to maxCandidates to avoid unreachable stalls — W2.1)
function ResourceService.FindReachableActive(
	plotId: number,
	resourceType: string?,
	fromPos: Vector3,
	searchOrigin: Vector3?,
	maxRange: number?,
	regionId: string?,
	maxCandidates: number?
): (ResourceNode?, { Vector3 }?)
	local origin = searchOrigin or fromPos
	local range = maxRange or math.huge
	local candidates: { { node: ResourceNode, dist: number } } = {}
	for _, n in pairs(nodes) do
		if n.active and (resourceType == nil or n.resourceType == resourceType) then
			local allowed = (n.accessPolicy == "Shared") or (n.plotId == plotId)
			local regionMatch = (regionId == nil) or (n.regionId == regionId)
			if allowed and regionMatch then
				local d = (n.worldPos - origin).Magnitude
				if d <= range then
					table.insert(candidates, { node = n, dist = d })
				end
			end
		end
	end
	if #candidates == 0 then
		return nil, nil
	end
	table.sort(candidates, function(a, b) return a.dist < b.dist end)
	local limit = math.min(#candidates, maxCandidates or 4)
	for i = 1, limit do
		local c = candidates[i].node
		local path, ok = NavigationService.ComputePath(fromPos, c.worldPos)
		if ok and path then
			return c, path
		end
	end
	return nil, nil
end

function ResourceService.GetRegionAreaStats(regionId: string, resourceType: string, centerPos: Vector3, radius: number): (number, number)
	local count, totalRem = 0, 0
	for _, n in pairs(nodes) do
		if n.active and n.regionId == regionId and n.resourceType == resourceType then
			if (n.worldPos - centerPos).Magnitude <= radius then
				count += 1
				totalRem += n.remaining
			end
		end
	end
	return count, totalRem
end

function ResourceService.GetStats(): { activeCount: number, totalTableSize: number, pendingRespawns: number }
	local active, total = 0, 0
	for _, n in pairs(nodes) do
		total += 1
		if n.active then
			active += 1
		end
	end
	return { activeCount = active, totalTableSize = total, pendingRespawns = pendingRespawns }
end

function ResourceService.GetNode(nodeId: any): ResourceNode?
	if type(nodeId) ~= "string" then
		return nil
	end
	local n = nodes[nodeId]
	if n and n.active then
		return n
	end
	return nil
end

local function checkUnlockReq(player: Player, req: any): boolean
	if type(req) ~= "table" then
		return true
	end
	if type(req.minAge) == "number" and req.minAge > 1 then
		local curAge = if ageProvider then ageProvider(player) else 1
		if curAge < req.minAge then
			return false
		end
	end
	if type(req.minMerge) == "number" and req.minMerge > 0 then
		local curMerge = if mergeCountProvider then mergeCountProvider(player) else 0
		if curMerge < req.minMerge then
			return false
		end
	end
	return true
end

function ResourceService.CanPlayerAccessResourceType(player: Player, resourceType: string): boolean
	local resDef = Config.RESOURCES and Config.RESOURCES[resourceType]
	if resDef and not checkUnlockReq(player, resDef.UnlockRequirements) then
		return false
	end
	return true
end

function ResourceService.CanPlayerAccess(player: Player, node: ResourceNode?): boolean
	if not node or not node.active then
		return false
	end
	local nodeTypeDef = Config.RESOURCE_TYPES and Config.RESOURCE_TYPES[node.defId]
	if nodeTypeDef and not checkUnlockReq(player, nodeTypeDef.unlockRequirements) then
		return false
	end
	local regDef = Config.REGIONS and Config.REGIONS[node.regionId]
	if regDef and not checkUnlockReq(player, regDef.unlockRequirements) then
		return false
	end
	if not ResourceService.CanPlayerAccessResourceType(player, node.resourceType) then
		return false
	end
	if node.accessPolicy == "Shared" then
		return true
	end
	local plot = PlotService.GetPlotForPlayer(player)
	return plot ~= nil and plot.plotId == node.plotId
end

function ResourceService.FindNearestActive(plotId: number, resourceType: string?, fromPos: Vector3, maxRange: number?, regionId: string?): (ResourceNode?, number?)
	local best: ResourceNode? = nil
	local bestDist = maxRange or math.huge
	for _, n in pairs(nodes) do
		if n.active and (resourceType == nil or n.resourceType == resourceType) then
			local allowed = (n.accessPolicy == "Shared") or (n.plotId == plotId)
			local regionMatch = (regionId == nil) or (n.regionId == regionId)
			if allowed and regionMatch then
				local d = (n.worldPos - fromPos).Magnitude
				if d <= bestDist then
					bestDist = d
					best = n
				end
			end
		end
	end
	return best, if best then bestDist else nil
end

-- Atomic resource consumption: never exceeds remaining capacity, never goes negative (W1)
function ResourceService.Consume(nodeId: string, requestedAmount: number): (number, boolean)
	local node = nodes[nodeId]
	if not node or not node.active then
		return 0, true
	end
	local req = math.max(0, math.floor(requestedAmount))
	if req == 0 then
		return 0, false
	end
	if not node.depletable then
		return req, false
	end

	local actual = math.min(req, node.remaining)
	node.remaining -= actual

	if node.label then
		local def = Config.RESOURCE_TYPES[node.defId]
		node.label.Text = string.format("%s · %d/%d", def.label, node.remaining, node.maxCapacity)
	end

	if node.remaining <= 0 then
		node.active = false
		if node.model then
			node.model:Destroy()
			node.model = nil
		end
		-- Remove depleted entry from memory immediately (prevents unbounded growth — W2-T16)
		nodes[nodeId] = nil
		regionActiveCounts[node.regionId] = math.max(0, (regionActiveCounts[node.regionId] or 1) - 1)

		-- Clear grid occupancy & NavigationService obstacle immediately
		if node.plotId > 0 then
			PlotService.Vacate(node.plotId, node.gx, node.gz, 1, 1)
		else
			NavigationService.ClearWorldObstacle(node.worldPos)
		end

		-- Schedule controlled respawn with bounded retry (W2-T16)
		local def = Config.RESOURCE_TYPES[node.defId]
		local delaySec = math.random(def.respawnMin, def.respawnMax)
		local pId, pOrigin, dId, rId = node.plotId, node.plotOrigin, node.defId, node.regionId
		pendingRespawns += 1
		pendingByRegion[rId] = (pendingByRegion[rId] or 0) + 1
		local function attemptRespawn(retriesLeft: number)
			local spawned: ResourceNode? = nil
			local world = workspace:FindFirstChild("World")
			if pId > 0 then
				local plotsFolder = world and world:FindFirstChild("Plots")
				local plotModel = plotsFolder and plotsFolder:FindFirstChild("Plot_" .. tostring(pId))
				if plotModel and plotModel:IsA("Model") then
					local ngx, ngz = findRandomFreeCell(pId)
					if ngx and ngz then
						spawned = spawnNode(pId, pOrigin, plotModel, dId, ngx, ngz, nil)
					end
				end
			else
				local regionDef = Config.REGIONS[rId]
				local sharedFolder = world and world:FindFirstChild("SharedRegions")
				local rFolder = sharedFolder and sharedFolder:FindFirstChild(rId)
				if regionDef and rFolder then
					spawned = spawnSharedNode(regionDef, rFolder, dId)
				end
			end

			if spawned or retriesLeft <= 0 then
				pendingRespawns = math.max(0, pendingRespawns - 1)
				pendingByRegion[rId] = math.max(0, (pendingByRegion[rId] or 1) - 1)
			else
				task.delay(5, function()
					attemptRespawn(retriesLeft - 1)
				end)
			end
		end
		task.delay(delaySec, function()
			attemptRespawn(3)
		end)
		return actual, true
	end

	return actual, false
end

return ResourceService
