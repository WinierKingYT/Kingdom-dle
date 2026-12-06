-- ServerScriptService/Services/ResourceService.luau
-- Server-authoritative depletable natural resources (50-wood trees, rocks, non-depletable farms) & safe respawn (V0.3 W1)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GridMath = require(Shared:WaitForChild("GridMath"))

local PlotService = require(script.Parent.PlotService)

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
local plotNodes: { [number]: { ResourceNode } } = {}
local nextSeq = 100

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

	local record: ResourceNode = {
		id = nodeId,
		defId = defId,
		resourceType = def.resourceType,
		plotId = plotId,
		regionId = "Plot_" .. tostring(plotId),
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
	local pList = plotNodes[plotId] or {}
	plotNodes[plotId] = pList
	table.insert(pList, record)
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
	plotNodes = {}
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

function ResourceService.CanPlayerAccess(player: Player, node: ResourceNode?): boolean
	if not node or not node.active then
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
		-- Clear grid occupancy & NavigationService obstacle immediately
		PlotService.Vacate(node.plotId, node.gx, node.gz, 1, 1)

		-- Schedule respawn at a safe unoccupied cell with a brand-new unique ID
		local def = Config.RESOURCE_TYPES[node.defId]
		local delaySec = math.random(def.respawnMin, def.respawnMax)
		local pId, pOrigin, dId = node.plotId, node.plotOrigin, node.defId
		task.delay(delaySec, function()
			local world = workspace:FindFirstChild("World")
			local plotsFolder = world and world:FindFirstChild("Plots")
			local plotModel = plotsFolder and plotsFolder:FindFirstChild("Plot_" .. tostring(pId))
			if plotModel and plotModel:IsA("Model") then
				local ngx, ngz = findRandomFreeCell(pId)
				if ngx and ngz then
					spawnNode(pId, pOrigin, plotModel, dId, ngx, ngz, nil)
				end
			end
		end)
		return actual, true
	end

	return actual, false
end

return ResourceService
