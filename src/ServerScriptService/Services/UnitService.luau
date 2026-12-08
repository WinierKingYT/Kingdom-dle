-- ServerScriptService/Services/UnitService.luau
-- Server-authoritative worker NPCs: idle, move, gather, return, deposit, and recruiting

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GridMath = require(Shared:WaitForChild("GridMath"))
local UnitCommands = require(Shared:WaitForChild("UnitCommands"))

local PlotService = require(script.Parent.PlotService)
local EconomyService = require(script.Parent.EconomyService)
local BuildingService = require(script.Parent.BuildingService)
local RNGService = require(script.Parent.RNGService)
local NavigationService = require(script.Parent.NavigationService)
local ResourceService = require(script.Parent.ResourceService)
local ModifierService = require(script.Parent.ModifierService)

local UnitService = {}

type WorkerRecord = {
	id: string,
	index: number,
	ownerUserId: number,
	workerBaseType: string,
	workerVariantId: string,
	plotId: number,
	plotOrigin: Vector3,
	state: string, -- "Idle" | "MovingToResource" | "Gathering" | "Returning" | "WaitingForDropoff" | "WaitingForResource" | "MovingToPoint" | "ReturningHome" | "Holding"
	activeOrder: string,
	orderSource: string, -- "Auto" | "Manual"
	autoEnabled: boolean,
	moveTargetPos: Vector3?,
	path: { Vector3 }?,
	pathIndex: number,
	pathNavVersion: number,
	targetResourceId: string?,
	assignedResourceType: string?, -- Persistent intent: "Wood" | "Stone" | "Food" (W1.1)
	assignedRegionId: string?, -- Optional target region (W2)
	assignedCampId: string?, -- Assigned Production Camp ID (W3)
	resourceType: string?, -- "Wood" | "Stone" | "Food"
	waitingRetryTimer: number,
	targetWorldPos: Vector3?,
	homePosition: Vector3,
	dropoffWorldPos: Vector3,
	carryAmount: number,
	carryResourceType: string?,
	gatherTimer: number,
	pos: Vector3,
	model: Model,
	bodyPart: Part,
	badgeLabel: TextLabel,
}

local playerWorkers: { [number]: { WorkerRecord } } = {}
local pendingRecruits: { [number]: number } = {}
local frozenUsers: { [number]: boolean } = {}
local civGenProvider: ((Player) -> number)? = nil
local civRunIdProvider: ((Player) -> string?)? = nil
local sessionValidator: ((number) -> boolean)? = nil
local dismissWorkerDedupRings: { [number]: { map: { [string]: boolean }, queue: { string } } } = {}
local MAX_DISMISS_DEDUP = 64
local nextWorkerSeq = 0
local onStateChangedCallback: ((Player) -> ())? = nil
local loopStarted = false
local perfStepTotalSec = 0
local perfStepCount = 0

function UnitService.SetPlayerFrozen(player: Player, frozen: boolean)
	frozenUsers[player.UserId] = if frozen then true else nil
end

function UnitService.SetCivGenProvider(fn: ((Player) -> number)?)
	civGenProvider = fn
end

function UnitService.SetCivRunIdProvider(fn: ((Player) -> string?)?)
	civRunIdProvider = fn
end

function UnitService.SetSessionValidator(fn: ((number) -> boolean)?)
	sessionValidator = fn
end

local function isDuplicateWorkerDismiss(userId: number, key: string): boolean
	local rec = dismissWorkerDedupRings[userId]
	return rec ~= nil and rec.map[key] == true
end

local function recordWorkerDismiss(userId: number, key: string)
	local rec = dismissWorkerDedupRings[userId]
	if not rec then
		rec = { map = {}, queue = {} }
		dismissWorkerDedupRings[userId] = rec
	end
	if not rec.map[key] then
		rec.map[key] = true
		table.insert(rec.queue, key)
		while #rec.queue > MAX_DISMISS_DEDUP do
			local oldest = table.remove(rec.queue, 1)
			if oldest then
				rec.map[oldest] = nil
			end
		end
	end
end

function UnitService.ResetPerfMetrics()
	perfStepTotalSec = 0
	perfStepCount = 0
end

function UnitService.GetPerfMetrics(): { totalMs: number, avgStepMs: number, steps: number }
	local avg = if perfStepCount > 0 then (perfStepTotalSec / perfStepCount) * 1000 else 0
	return {
		totalMs = math.floor(perfStepTotalSec * 100000) / 100,
		avgStepMs = math.floor(avg * 1000) / 1000,
		steps = perfStepCount,
	}
end

local function makePart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		(part :: any)[k] = v
	end
	return part
end

local function updateWorkerVisual(w: WorkerRecord)
	local varDef = Config.RNG.WORKER_VARIANTS[w.workerVariantId]
	if w.resourceType == "Wood" then
		w.bodyPart.Color = Color3.fromRGB(62, 168, 86)
	elseif w.resourceType == "Stone" then
		w.bodyPart.Color = Color3.fromRGB(96, 134, 198)
	elseif w.resourceType == "IronOre" then
		w.bodyPart.Color = Color3.fromRGB(168, 98, 58)
	elseif w.resourceType == "Food" then
		w.bodyPart.Color = Color3.fromRGB(224, 186, 56)
	else
		w.bodyPart.Color = (varDef and varDef.visualRef and varDef.visualRef.accentColor) or Color3.fromRGB(224, 178, 72)
	end

	local statusText = "Boşta"
	if w.state == "MovingToResource" then
		statusText = if w.resourceType == "Wood"
			then "Oduna gidiyor"
			elseif w.resourceType == "Stone" then "Taşa gidiyor"
			elseif w.resourceType == "IronOre" then "Demire gidiyor"
			else "Tarlaya gidiyor"
	elseif w.state == "Gathering" then
		statusText = if w.resourceType == "Wood"
			then "Odun kesiyor"
			elseif w.resourceType == "Stone" then "Taş kazıyor"
			elseif w.resourceType == "IronOre" then "Demir kazıyor"
			else "Hasat yapıyor"
	elseif w.state == "Returning" then
		statusText = string.format("Taşıyor (+%d)", w.carryAmount)
	elseif w.state == "WaitingForDropoff" then
		statusText = string.format("Teslimat bekliyor (+%d)", w.carryAmount)
	elseif w.state == "MovingToPoint" then
		statusText = "Yürüyor"
	elseif w.state == "ReturningHome" then
		statusText = "Köye dönüyor"
	elseif w.state == "Holding" then
		statusText = "Pozisyon tutuyor"
	elseif w.state == "WaitingForResource" then
		local camp = if w.assignedCampId then BuildingService.GetCamp(w.assignedCampId) else nil
		if camp and BuildingService.IsCampProductionBlockedByThreat(camp) then
			statusText = "Tehlike bekleniyor"
		else
			statusText = "Kaynak bekliyor"
		end
	end
	w.badgeLabel.Text = "#" .. tostring(w.index) .. " · " .. statusText
end

local function spawnWorkerModel(plotModel: Model, workerId: string, ownerUserId: number, pos: Vector3): (Model, Part, TextLabel)
	local workersFolder = plotModel:FindFirstChild("Workers")
	if not workersFolder then
		workersFolder = Instance.new("Folder")
		workersFolder.Name = "Workers"
		workersFolder.Parent = plotModel
	end

	local model = Instance.new("Model")
	model.Name = workerId
	model:SetAttribute("WorkerId", workerId)
	model:SetAttribute("OwnerUserId", ownerUserId)

	local body = makePart({
		Name = "Body",
		Size = Vector3.new(1.8, 2.4, 1.4),
		Position = pos + Vector3.new(0, 1.2, 0),
		Color = Color3.fromRGB(224, 178, 72),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	local head = makePart({
		Name = "Head",
		Size = Vector3.new(1.3, 1.3, 1.3),
		Position = body.Position + Vector3.new(0, 1.85, 0),
		Color = Color3.fromRGB(246, 214, 180),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "WorkerBadge"
	billboard.Size = UDim2.fromOffset(115, 24)
	billboard.StudsOffset = Vector3.new(0, 2.2, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 260
	billboard.Parent = head

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(20, 26, 36)
	label.BackgroundTransparency = 0.25
	label.TextColor3 = Color3.fromRGB(245, 248, 255)
	label.Font = Enum.Font.GothamSemibold
	label.TextSize = 11
	label.Text = "Boşta"
	label.Parent = billboard

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = label

	model.PrimaryPart = body
	model.Parent = workersFolder
	return model, body, label
end

local function spawnOneWorker(player: Player, forcedVariantId: string?)
	local plot = PlotService.GetPlotForPlayer(player)
	if not plot then
		return nil
	end
	local plotModel = workspace:FindFirstChild("World")
		and workspace.World:FindFirstChild("Plots")
		and workspace.World.Plots:FindFirstChild("Plot_" .. tostring(plot.plotId))
	if not plotModel or not plotModel:IsA("Model") then
		return nil
	end

	local list = playerWorkers[player.UserId]
	if not list then
		list = {}
		playerWorkers[player.UserId] = list
	end

	nextWorkerSeq += 1
	local workerId = "Worker_" .. tostring(nextWorkerSeq)
	local idx = #list + 1
	local variantId = if type(forcedVariantId) == "string" and Config.RNG.WORKER_VARIANTS[forcedVariantId]
		then forcedVariantId
		else "StandardWorker"

	-- Spawn slightly in front of Keep so workers don't stack on top of each other
	local angle = (idx - 1) * 0.9
	local dropoff = plot.origin + Vector3.new(0, 0.5, 8)
	local spawnPos = dropoff + Vector3.new(math.cos(angle) * 3.5, 0, math.sin(angle) * 2.5)

	local model, bodyPart, badgeLabel = spawnWorkerModel(plotModel, workerId, player.UserId, spawnPos)
	model:SetAttribute("WorkerVariantId", variantId)
	local record: WorkerRecord = {
		id = workerId,
		index = idx,
		ownerUserId = player.UserId,
		workerBaseType = "Worker",
		workerVariantId = variantId,
		plotId = plot.plotId,
		plotOrigin = plot.origin,
		state = "Idle",
		activeOrder = "Stop",
		orderSource = UnitCommands.Source.Auto,
		autoEnabled = true,
		moveTargetPos = nil,
		path = nil,
		pathIndex = 1,
		pathNavVersion = 0,
		targetResourceId = nil,
		assignedResourceType = nil,
		assignedRegionId = nil,
		assignedCampId = nil,
		resourceType = nil,
		waitingRetryTimer = 0,
		targetWorldPos = nil,
		homePosition = dropoff,
		dropoffWorldPos = dropoff,
		carryAmount = 0,
		carryResourceType = nil,
		gatherTimer = 0,
		pos = spawnPos,
		model = model,
		bodyPart = bodyPart,
		badgeLabel = badgeLabel,
	}
	updateWorkerVisual(record)
	table.insert(list, record)
	return record
end

local function assignWorkerPath(w: WorkerRecord, goalPos: Vector3): boolean
	local path, ok = NavigationService.ComputePath(w.pos, goalPos)
	if ok and path then
		w.path = path
		w.pathIndex = 1
		w.pathNavVersion = NavigationService.GetVersion()
		return true
	end
	w.path = nil
	w.pathIndex = 1
	return false
end

local function stepWorkerMove(w: WorkerRecord, goalPos: Vector3, speed: number, dt: number): (boolean, boolean)
	-- Returns (arrived, blocked)
	local curVer = NavigationService.GetVersion()
	if not w.path then
		if not assignWorkerPath(w, goalPos) then
			return false, true
		end
	elseif w.pathNavVersion ~= curVer then
		if NavigationService.IsPathBlocked(w.path, w.pathIndex) then
			if not assignWorkerPath(w, goalPos) then
				return false, true
			end
		else
			-- Path unaffected by obstacle change; bump version so we don't re-scan every Heartbeat
			w.pathNavVersion = curVer
		end
	end
	local newPos, nextIdx, dir, arrived = NavigationService.FollowPath(w.pos, w.path :: { Vector3 }, w.pathIndex, speed, dt)
	w.pos = newPos
	w.pathIndex = nextIdx
	local bob = math.abs(math.sin(os.clock() * 10 + w.index)) * 0.25
	local p = w.pos + Vector3.new(0, 1.2 + bob, 0)
	if dir.Magnitude > 0.05 then
		w.model:PivotTo(CFrame.lookAt(p, p + Vector3.new(dir.X, 0, dir.Z)))
	else
		w.model:PivotTo(CFrame.new(p))
	end
	return arrived, false
end

local WAITING_RETRY_INTERVAL = 2.0
local DROPOFF_INTERACT_RANGE = 10.0

-- P1 dynamic stat hooks via unified ModifierService
local function getWorkerMoveSpeed(player: Player): number
	return ModifierService.GetWorkerMoveSpeed(player)
end

local function getWorkerGatherTime(player: Player, resType: string?, workerVariantId: string?, activeCampDefId: string?, activeCampVariantId: string?): number
	return ModifierService.GetWorkerGatherTime(player, resType, workerVariantId, activeCampDefId, activeCampVariantId)
end

local function getWorkerCarryCapacity(player: Player, resType: string?, workerVariantId: string?): number
	return ModifierService.GetWorkerCarryCapacity(player, resType, workerVariantId)
end

local function retargetOrWait(w: WorkerRecord)
	-- P1.1: Never start new gather while carrying resources; protect cargo in WaitingForDropoff
	if w.carryAmount > 0 then
		w.state = "WaitingForDropoff"
		w.path = nil
		w.waitingRetryTimer = WAITING_RETRY_INTERVAL
		return
	end

	-- W3 Camp-based search anchored to camp.worldPos & camp.searchRadius
	local searchOrigin: Vector3? = nil
	local maxRange: number? = nil
	local regionId = w.assignedRegionId
	local intentType = w.assignedResourceType or w.resourceType

	if w.assignedCampId and w.autoEnabled then
		local camp = BuildingService.GetCamp(w.assignedCampId)
		if not camp then
			-- Camp removed: safely unassign without losing worker ownership
			w.assignedCampId = nil
			w.dropoffWorldPos = w.homePosition
			w.state = "Idle"
			w.targetResourceId = nil
			w.targetWorldPos = nil
			w.path = nil
			return
		end
		if camp.pendingPlacement or not camp.active or BuildingService.IsCampProductionBlockedByThreat(camp) then
			-- P1.1 / W5: Unplaced, manually paused, or under-attack/recovering camp pauses new gather tasks safely
			w.state = "WaitingForResource"
			w.targetResourceId = nil
			w.targetWorldPos = nil
			w.path = nil
			w.waitingRetryTimer = WAITING_RETRY_INTERVAL
			return
		end
		w.dropoffWorldPos = camp.dropoffPos
		searchOrigin = camp.worldPos
		maxRange = camp.searchRadius
		regionId = camp.regionId
		intentType = camp.resourceType
	end

	if not intentType then
		w.state = "Idle"
		w.targetResourceId = nil
		w.targetWorldPos = nil
		w.path = nil
		return
	end
	local nextNode, path = ResourceService.FindReachableActive(w.plotId, intentType, w.pos, searchOrigin, maxRange, regionId, 4)
	if nextNode and path then
		w.targetResourceId = nextNode.id
		w.targetWorldPos = nextNode.worldPos
		w.resourceType = nextNode.resourceType
		w.waitingRetryTimer = 0
		w.state = "MovingToResource"
		w.path = path
		w.pathIndex = 1
		w.pathNavVersion = NavigationService.GetVersion()
	else
		-- All matching nodes depleted or unreachable: wait cleanly without losing intent (W2.1/W3)
		w.state = "WaitingForResource"
		w.targetResourceId = nil
		w.targetWorldPos = nil
		w.path = nil
		w.waitingRetryTimer = WAITING_RETRY_INTERVAL
	end
end

local function stepSimulation(dt: number)
	local perfT0 = os.clock()
	for userId, list in pairs(playerWorkers) do
		if frozenUsers[userId] then
			continue
		end
		local player = Players:GetPlayerByUserId(userId)
		if not player then
			continue
		end

		local speed = getWorkerMoveSpeed(player)
		local stateDirty = false
		for _, w in ipairs(list) do
			if w.state == "MovingToResource" and w.targetWorldPos then
				-- If target node depleted mid-walk, retarget or wait immediately
				if w.targetResourceId and not ResourceService.GetNode(w.targetResourceId) then
					retargetOrWait(w)
					updateWorkerVisual(w)
					stateDirty = true
					continue
				end
				local arrived, blocked = stepWorkerMove(w, w.targetWorldPos, speed, dt)
				if blocked then
					-- Preserve worker resource intent on dynamic obstacle block (W3.1)
					retargetOrWait(w)
					updateWorkerVisual(w)
					stateDirty = true
				elseif arrived then
					w.path = nil
					w.state = "Gathering"
					-- G5.4 Section 15/19: Camp variant bonus applies ONLY when worker is actively working for that camp (autoEnabled == true)
					local campDefId: string? = nil
					local campVarId: string? = nil
					if w.assignedCampId and w.autoEnabled then
						local camp = BuildingService.GetCamp(w.assignedCampId)
						if camp and camp.ownerUserId == player.UserId and not camp.pendingPlacement and camp.resourceType == w.resourceType then
							campDefId = camp.definitionId
							campVarId = camp.buildingVariantId
						end
					end
					w.gatherTimer = getWorkerGatherTime(player, w.resourceType, w.workerVariantId, campDefId, campVarId)
					updateWorkerVisual(w)
					stateDirty = true
				end
			elseif w.state == "Gathering" then
				if w.carryAmount > 0 then
					-- Guard against ever overwriting carried cargo (P1.1)
					w.state = "WaitingForDropoff"
					w.waitingRetryTimer = 0
					updateWorkerVisual(w)
					stateDirty = true
					continue
				end
				w.gatherTimer -= dt
				if w.gatherTimer <= 0 then
					local baseAmt = getWorkerCarryCapacity(player, w.resourceType, w.workerVariantId)
					local node = w.targetResourceId and ResourceService.GetNode(w.targetResourceId)
					local inRange = node ~= nil and (node.worldPos - w.pos).Magnitude <= 12
					local actual = if node and inRange and ResourceService.CanPlayerAccess(player, node)
						then ResourceService.Consume(node.id, baseAmt)
						else 0
					if actual > 0 then
						w.carryAmount = actual
						w.carryResourceType = node.resourceType
						if assignWorkerPath(w, w.dropoffWorldPos) then
							w.state = "Returning"
						else
							w.state = "WaitingForDropoff"
							w.waitingRetryTimer = WAITING_RETRY_INTERVAL
						end
					else
						retargetOrWait(w)
					end
					updateWorkerVisual(w)
					stateDirty = true
				end
			elseif w.state == "Returning" then
				-- P1.1 / W5: Unplaced or under-attack camp holds carried cargo safely in WaitingForDropoff (zero loss/duplication)
				if w.assignedCampId then
					local camp = BuildingService.GetCamp(w.assignedCampId)
					if camp and (camp.pendingPlacement or (w.autoEnabled and BuildingService.IsCampProductionBlockedByThreat(camp))) then
						w.path = nil
						w.waitingRetryTimer = WAITING_RETRY_INTERVAL
						w.state = "WaitingForDropoff"
						updateWorkerVisual(w)
						stateDirty = true
						continue
					elseif not camp then
						w.assignedCampId = nil
						w.dropoffWorldPos = w.homePosition
						w.path = nil
					else
						w.dropoffWorldPos = camp.dropoffPos
					end
				end
				local arrived, blocked = stepWorkerMove(w, w.dropoffWorldPos, speed, dt)
				if blocked then
					-- P1.1: Preserve carried cargo in WaitingForDropoff; never re-gather or overwrite
					w.path = nil
					w.waitingRetryTimer = WAITING_RETRY_INTERVAL
					w.state = "WaitingForDropoff"
					updateWorkerVisual(w)
					stateDirty = true
				elseif arrived then
					w.path = nil
					-- P1.1: Verify real dropoff interaction distance before depositing
					if (w.dropoffWorldPos - w.pos).Magnitude > DROPOFF_INTERACT_RANGE then
						w.waitingRetryTimer = WAITING_RETRY_INTERVAL
						w.state = "WaitingForDropoff"
						updateWorkerVisual(w)
						stateDirty = true
						continue
					end
					if w.carryAmount > 0 then
						local carried = w.carryAmount
						local carriedType = w.carryResourceType or w.resourceType
						-- Clear cargo BEFORE credit to guarantee zero duplicate delivery (P1.1)
						w.carryAmount = 0
						w.carryResourceType = nil
						local mult = ModifierService.GetProductionMult(player)
						local finalAmt = math.max(1, math.round(carried * mult))
						if carriedType and EconomyService.IsValidResource(carriedType) then
							EconomyService.AddResources(player, { [carriedType] = finalAmt })
						end
					end
					-- Check camp active/pending/threat state BEFORE starting next gather cycle (W3.1 / P1.1 / W5)
					if w.assignedCampId and w.autoEnabled then
						local camp = BuildingService.GetCamp(w.assignedCampId)
						if not camp or camp.pendingPlacement or not camp.active or BuildingService.IsCampProductionBlockedByThreat(camp) then
							retargetOrWait(w)
							updateWorkerVisual(w)
							stateDirty = true
							continue
						end
					end
					local curNode = w.targetResourceId and ResourceService.GetNode(w.targetResourceId)
					if curNode then
						w.targetWorldPos = curNode.worldPos
						w.state = "MovingToResource"
						assignWorkerPath(w, curNode.worldPos)
					else
						retargetOrWait(w)
					end
					updateWorkerVisual(w)
					stateDirty = true
				end
			elseif w.state == "WaitingForDropoff" then
				-- P1.1: Retry path to dropoff while keeping cargo safe; never gather new resources
				w.waitingRetryTimer -= dt
				if w.waitingRetryTimer <= 0 then
					w.waitingRetryTimer = WAITING_RETRY_INTERVAL
					if w.carryAmount <= 0 then
						retargetOrWait(w)
						updateWorkerVisual(w)
						stateDirty = true
					else
						local canDeliver = true
						if w.assignedCampId then
							local camp = BuildingService.GetCamp(w.assignedCampId)
							if camp then
								if camp.pendingPlacement or (w.autoEnabled and BuildingService.IsCampProductionBlockedByThreat(camp)) then
									canDeliver = false
								else
									w.dropoffWorldPos = camp.dropoffPos
								end
							else
								w.assignedCampId = nil
								w.dropoffWorldPos = w.homePosition
							end
						end
						if canDeliver and assignWorkerPath(w, w.dropoffWorldPos) then
							w.state = "Returning"
							updateWorkerVisual(w)
							stateDirty = true
						end
					end
				end
			elseif w.state == "WaitingForResource" then
				if w.carryAmount > 0 then
					w.state = "WaitingForDropoff"
					w.waitingRetryTimer = WAITING_RETRY_INTERVAL
					updateWorkerVisual(w)
					stateDirty = true
					continue
				end
				-- Controlled periodic re-check (never scans every Heartbeat)
				w.waitingRetryTimer -= dt
				if w.waitingRetryTimer <= 0 then
					w.waitingRetryTimer = WAITING_RETRY_INTERVAL
					local prevState = w.state
					retargetOrWait(w)
					if w.state ~= prevState then
						updateWorkerVisual(w)
						stateDirty = true
					end
				end
			elseif w.state == "MovingToPoint" and w.moveTargetPos then
				local arrived, blocked = stepWorkerMove(w, w.moveTargetPos, speed, dt)
				if blocked or arrived then
					w.moveTargetPos = nil
					w.path = nil
					w.state = "Idle"
					updateWorkerVisual(w)
					stateDirty = true
				end
			elseif w.state == "ReturningHome" then
				local arrived, blocked = stepWorkerMove(w, w.dropoffWorldPos, speed, dt)
				if blocked or arrived then
					w.path = nil
					w.state = "Idle"
					updateWorkerVisual(w)
					stateDirty = true
				end
			end
		end

		if stateDirty and onStateChangedCallback then
			onStateChangedCallback(player)
		end
	end
	perfStepTotalSec += (os.clock() - perfT0)
	perfStepCount += 1
end

function UnitService.Start(onStateChanged: (Player) -> ())
	onStateChangedCallback = onStateChanged
	if not loopStarted then
		loopStarted = true
		RunService.Heartbeat:Connect(stepSimulation)
	end
end

function UnitService.InitPlayer(player: Player, savedWorkers: { any }?)
	playerWorkers[player.UserId] = {}
	pendingRecruits[player.UserId] = 0
	if savedWorkers and #savedWorkers > 0 then
		for _, sw in ipairs(savedWorkers) do
			local vId = if type(sw.workerVariantId) == "string" and Config.RNG.WORKER_VARIANTS[sw.workerVariantId]
				then sw.workerVariantId
				else "StandardWorker"
			local rec = spawnOneWorker(player, vId)
			if rec then
				-- Restore camp assignment first if saved camp exists, including pendingPlacement camps (W3-T21 / P1.1)
				if type(sw.assignedCampId) == "string" and BuildingService.GetCamp(sw.assignedCampId) then
					UnitService.AssignWorkerToCamp(player, rec.id, sw.assignedCampId, true)
					continue
				end
				-- Restore by persistent resourceType intent (fallback to legacy RESOURCE_NODES ID) (W1.1)
				local resType = sw.assignedResourceType
				if not resType and sw.targetResourceId and Config.RESOURCE_NODES[sw.targetResourceId] then
					resType = Config.RESOURCE_NODES[sw.targetResourceId].resourceType
				end
				if resType then
					local regionId = sw.assignedRegionId
					local ok = UnitService.IssueCommand(player, rec.id, UnitCommands.Type.Gather, {
						resourceType = resType,
						regionId = regionId,
					}, UnitCommands.Source.Auto)
					if not ok then
						-- No active node right now: keep intent and wait for respawn
						rec.assignedResourceType = resType
						rec.assignedRegionId = regionId
						rec.resourceType = resType
						rec.activeOrder = UnitCommands.Type.Gather
						rec.state = "WaitingForResource"
						rec.waitingRetryTimer = WAITING_RETRY_INTERVAL
						updateWorkerVisual(rec)
					end
				end
			end
		end
	else
		for _ = 1, Config.WORKER.STARTING_COUNT do
			spawnOneWorker(player)
		end
	end
end

function UnitService.CleanupPlayer(player: Player)
	local list = playerWorkers[player.UserId]
	if list then
		for _, w in ipairs(list) do
			if w.model then
				w.model:Destroy()
			end
		end
	end
	playerWorkers[player.UserId] = nil
	pendingRecruits[player.UserId] = nil
	frozenUsers[player.UserId] = nil
	dismissWorkerDedupRings[player.UserId] = nil
end

function UnitService.GetPopulationUsed(player: Player): number
	local list = playerWorkers[player.UserId]
	local active = if list then #list else 0
	local pending = pendingRecruits[player.UserId] or 0
	return active + pending
end

function UnitService.GetWorkersSummary(player: Player)
	local list = playerWorkers[player.UserId] or {}
	local out = {}
	for _, w in ipairs(list) do
		local vDef = Config.RNG.WORKER_VARIANTS[w.workerVariantId] or Config.RNG.WORKER_VARIANTS.StandardWorker
		table.insert(out, {
			id = w.id,
			index = w.index,
			workerBaseType = w.workerBaseType or "Worker",
			workerVariantId = w.workerVariantId or "StandardWorker",
			workerVariantName = vDef and (vDef.displayName or vDef.name) or "Standart İşçi",
			workerVariantShort = vDef and (vDef.shortName or vDef.name) or "Standart",
			state = w.state,
			activeOrder = w.activeOrder,
			orderSource = w.orderSource,
			autoEnabled = w.autoEnabled,
			resourceType = w.resourceType,
			assignedResourceType = w.assignedResourceType,
			assignedRegionId = w.assignedRegionId,
			assignedCampId = w.assignedCampId,
			targetResourceId = w.targetResourceId,
			carryAmount = w.carryAmount,
			carryResourceType = w.carryResourceType,
		})
	end
	return out, (pendingRecruits[player.UserId] or 0)
end

function UnitService.IssueCommand(
	player: Player,
	workerId: any,
	commandType: string,
	payload: any?,
	source: string?
): (boolean, string?)
	if type(workerId) ~= "string" then
		return false, "Geçersiz birim kimliği"
	end
	local list = playerWorkers[player.UserId]
	if not list then
		return false, "İşçi bulunamadı"
	end

	local worker: WorkerRecord? = nil
	for _, w in ipairs(list) do
		if w.id == workerId then
			worker = w
			break
		end
	end
	if not worker then
		return false, "Bu işçi sana ait değil"
	end

	local cmdSource = source or UnitCommands.Source.Manual
	-- Automation must NEVER override an active manual order
	if cmdSource == UnitCommands.Source.Auto and not worker.autoEnabled then
		return false, "Manuel emir devam ediyor"
	end

	if commandType == UnitCommands.Type.ResumeAuto then
		worker.autoEnabled = true
		worker.orderSource = UnitCommands.Source.Auto
		if worker.assignedCampId then
			retargetOrWait(worker)
		end
		updateWorkerVisual(worker)
		return true, nil
	elseif commandType == UnitCommands.Type.Stop or commandType == UnitCommands.Type.HoldPosition then
		worker.carryAmount = 0
		worker.carryResourceType = nil
		worker.gatherTimer = 0
		worker.targetResourceId = nil
		worker.assignedResourceType = nil
		worker.assignedRegionId = nil
		worker.resourceType = nil
		worker.waitingRetryTimer = 0
		worker.targetWorldPos = nil
		worker.moveTargetPos = nil
		worker.path = nil
		worker.pathIndex = 1
		worker.activeOrder = commandType
		worker.orderSource = cmdSource
		worker.autoEnabled = (cmdSource == UnitCommands.Source.Auto)
		worker.state = if commandType == UnitCommands.Type.HoldPosition then "Holding" else "Idle"
		updateWorkerVisual(worker)
		return true, nil
	elseif commandType == UnitCommands.Type.Return then
		local path, ok = NavigationService.ComputePath(worker.pos, worker.dropoffWorldPos)
		if not ok or not path then
			return false, "Köye dönüş yolu kapalı"
		end
		worker.carryAmount = 0
		worker.carryResourceType = nil
		worker.gatherTimer = 0
		worker.targetResourceId = nil
		worker.assignedResourceType = nil
		worker.assignedRegionId = nil
		worker.resourceType = nil
		worker.waitingRetryTimer = 0
		worker.targetWorldPos = nil
		worker.moveTargetPos = nil
		worker.path = path
		worker.pathIndex = 1
		worker.pathNavVersion = NavigationService.GetVersion()
		worker.activeOrder = commandType
		worker.orderSource = cmdSource
		worker.autoEnabled = (cmdSource == UnitCommands.Source.Auto)
		worker.state = "ReturningHome"
		updateWorkerVisual(worker)
		return true, nil
	elseif commandType == UnitCommands.Type.Move then
		local pos = payload and payload.position
		if not UnitCommands.isValidWorldPos(pos) then
			return false, "Geçersiz veya sınır dışı hedef konum"
		end
		local goal = Vector3.new(pos.X, 0.5, pos.Z)
		local path, ok = NavigationService.ComputePath(worker.pos, goal)
		if not ok or not path then
			return false, "Hedefe ulaşılamıyor"
		end
		worker.carryAmount = 0
		worker.carryResourceType = nil
		worker.gatherTimer = 0
		worker.targetResourceId = nil
		worker.assignedResourceType = nil
		worker.assignedRegionId = nil
		worker.resourceType = nil
		worker.waitingRetryTimer = 0
		worker.targetWorldPos = nil
		worker.moveTargetPos = goal
		worker.path = path
		worker.pathIndex = 1
		worker.pathNavVersion = NavigationService.GetVersion()
		worker.activeOrder = commandType
		worker.orderSource = cmdSource
		worker.autoEnabled = (cmdSource == UnitCommands.Source.Auto)
		worker.state = "MovingToPoint"
		updateWorkerVisual(worker)
		return true, nil
	elseif commandType == UnitCommands.Type.Gather then
		local resourceId = payload and payload.resourceId
		local reqType = payload and payload.resourceType
		local reqRegion = payload and payload.regionId
		local node = if resourceId then ResourceService.GetNode(resourceId) else nil
		if node and reqRegion and node.regionId ~= reqRegion then
			return false, "Kaynak ve bölge bilgisi tutarsız"
		end
		if not node and type(resourceId) == "string" and Config.RESOURCE_NODES[resourceId] then
			reqType = Config.RESOURCE_NODES[resourceId].resourceType
		end
		local path: { Vector3 }? = nil
		if not node and type(reqType) == "string" then
			node, path = ResourceService.FindReachableActive(worker.plotId, reqType, worker.pos, nil, nil, reqRegion, 4)
		end
		if not node then
			return false, "Kaynak tükenmiş veya erişilemez"
		end
		if not ResourceService.CanPlayerAccess(player, node) then
			return false, "Bu kaynağa erişim iznin yok"
		end
		if not path then
			local ok
			path, ok = NavigationService.ComputePath(worker.pos, node.worldPos)
			if not ok or not path then
				return false, "Kaynağa giden yol kapalı"
			end
		end
		worker.carryAmount = 0
		worker.carryResourceType = nil
		worker.gatherTimer = 0
		worker.waitingRetryTimer = 0
		worker.moveTargetPos = nil
		worker.targetResourceId = node.id
		worker.assignedResourceType = node.resourceType
		worker.assignedRegionId = reqRegion or node.regionId
		worker.resourceType = node.resourceType
		worker.targetWorldPos = node.worldPos
		worker.path = path
		worker.pathIndex = 1
		worker.pathNavVersion = NavigationService.GetVersion()
		worker.activeOrder = commandType
		worker.orderSource = cmdSource
		worker.autoEnabled = (cmdSource == UnitCommands.Source.Auto)
		worker.state = "MovingToResource"
		updateWorkerVisual(worker)
		return true, nil
	elseif commandType == UnitCommands.Type.Attack then
		return false, "İşçiler saldıramaz"
	end

	return false, "Desteklenmeyen emir"
end

function UnitService.AssignWorker(player: Player, workerId: any, resourceId: any): (boolean, string?)
	if resourceId == nil or resourceId == "Idle" then
		return UnitService.IssueCommand(player, workerId, UnitCommands.Type.Stop, nil, UnitCommands.Source.Manual)
	end
	-- Explicit village resource assignment detaches worker from any far-away world camp so dropoff returns to Keep
	if type(resourceId) == "string" and Config.RESOURCE_NODES[resourceId] then
		local list = playerWorkers[player.UserId]
		if list then
			for _, w in ipairs(list) do
				if w.id == workerId and w.assignedCampId ~= nil then
					w.assignedCampId = nil
					w.dropoffWorldPos = w.homePosition
					break
				end
			end
		end
	end
	return UnitService.IssueCommand(player, workerId, UnitCommands.Type.Gather, { resourceId = resourceId }, UnitCommands.Source.Manual)
end

function UnitService.SimpleAdjustResource(player: Player, resourceType: any, delta: any, regionId: any?): (boolean, string?)
	local validType = (resourceType == "Wood" or resourceType == "Stone" or resourceType == "Food" or resourceType == "IronOre")
	if not validType or type(delta) ~= "number" or delta == 0 then
		return false, "Geçersiz parametre"
	end
	if delta > 0 and not ResourceService.CanPlayerAccessResourceType(player, resourceType) then
		return false, "Bu kaynak türü henüz açık değil"
	end
	local list = playerWorkers[player.UserId]
	if not list or #list == 0 then
		return false, "İşçi yok"
	end
	local validRegion = if type(regionId) == "string" and Config.REGIONS[regionId] then regionId else nil
	if delta > 0 then
		for _, w in ipairs(list) do
			if w.assignedCampId == nil and w.state == "Idle" and w.resourceType == nil then
				return UnitService.IssueCommand(player, w.id, UnitCommands.Type.Gather, {
					resourceType = resourceType,
					regionId = validRegion,
				}, UnitCommands.Source.Auto)
			end
		end
		return false, "Boşta işçi yok"
	else
		for _, w in ipairs(list) do
			if w.assignedCampId == nil and w.resourceType == resourceType and (validRegion == nil or w.assignedRegionId == validRegion) then
				return UnitService.IssueCommand(player, w.id, UnitCommands.Type.Stop, nil, UnitCommands.Source.Auto)
			end
		end
		return false, "Bu kaynakta çalışan işçi yok"
	end
end

function UnitService.SimpleAutoBalance(player: Player): (boolean, string?)
	local list = playerWorkers[player.UserId]
	if not list or #list == 0 then
		return false, "İşçi yok"
	end
	-- Use resource types instead of hardcoded Plot 1 Tree_1/Rock_1/Farm_1 IDs (W2.1 / G7.2 IronOre compatible)
	local cycle = { "Wood", "Stone", "Food" }
	if ResourceService.CanPlayerAccessResourceType(player, "IronOre") then
		table.insert(cycle, "IronOre")
	end
	local idx = 0
	local assigned = 0
	for _, w in ipairs(list) do
		-- Never overwrite workers with active manual orders or active camp assignments (W3.1)
		if w.assignedCampId == nil and (w.autoEnabled or w.state == "Idle") then
			idx += 1
			local resType = cycle[((idx - 1) % #cycle) + 1]
			local ok = UnitService.IssueCommand(player, w.id, UnitCommands.Type.Gather, { resourceType = resType }, UnitCommands.Source.Auto)
			if ok then
				assigned += 1
			end
		end
	end
	return assigned > 0, if assigned > 0 then nil else "Dengelenebilir işçi yok"
end

-- G5.2 Data-driven Worker recruitment with strict variant ownership/unlock validation & civGeneration queue guard
function UnitService.RecruitWorker(player: Player, variantId: any?): (boolean, string?)
	if frozenUsers[player.UserId] then
		return false, "Dünya geçişi sırasında işçi eğitilemez"
	end

	local chosenVariantId = "StandardWorker"
	if variantId ~= nil then
		if type(variantId) ~= "string" or variantId == "" then
			return false, "Geçersiz işçi varyantı"
		end
		local vDefCheck = Config.RNG.WORKER_VARIANTS[variantId]
		if not vDefCheck or vDefCheck.enabled == false then
			return false, "Bilinmeyen veya devre dışı işçi varyantı"
		end
		if not RNGService.HasContent(player, variantId) then
			return false, "Bu işçi varyantına sahip değilsin"
		end
		local unlockOk, unlockErr = BuildingService.CheckUnlockAccess(player, vDefCheck)
		if not unlockOk then
			return false, unlockErr
		end
		chosenVariantId = variantId
	end

	local vDef = Config.RNG.WORKER_VARIANTS[chosenVariantId] or Config.RNG.WORKER_VARIANTS.StandardWorker
	local recruitCost = (vDef and vDef.recruitCost) or Config.WORKER.RECRUIT_COST

	local popUsed = UnitService.GetPopulationUsed(player)
	local popCap = BuildingService.GetPopulationCapacity(player)
	if popUsed >= popCap then
		return false, "Nüfus kapasitesi dolu (Yeni ev inşa et)"
	end

	if not EconomyService.TrySpend(player, recruitCost) then
		return false, "İşçi yetiştirmek için yetersiz kaynak"
	end

	-- Reserve capacity immediately (no yield between check and reservation)
	pendingRecruits[player.UserId] = (pendingRecruits[player.UserId] or 0) + 1
	local userId = player.UserId
	local scheduledGen = if civGenProvider then civGenProvider(player) else 0

	task.delay(Config.WORKER.RECRUIT_TIME, function()
		if not pendingRecruits[userId] or not playerWorkers[userId] then
			return -- Player left or civilization reset before training completed
		end
		if frozenUsers[userId] then
			pendingRecruits[userId] = math.max(0, pendingRecruits[userId] - 1)
			return
		end
		local p: any = Players:GetPlayerByUserId(userId) or player
		if civGenProvider and civGenProvider(p) ~= scheduledGen then
			-- Stale callback from previous civilization: drop silently (W6.3 / M1-T14 / G5-T29)
			return
		end
		pendingRecruits[userId] = math.max(0, pendingRecruits[userId] - 1)
		spawnOneWorker(p, chosenVariantId)
		if onStateChangedCallback and typeof(p) == "Instance" and p:IsA("Player") then
			onStateChangedCallback(p)
		end
	end)

	return true, nil
end

function UnitService.GetCampWorkerCount(player: Player, campId: string): number
	local count = 0
	for _, w in ipairs(playerWorkers[player.UserId] or {}) do
		if w.assignedCampId == campId then
			count += 1
		end
	end
	return count
end

function UnitService.AssignWorkerToCamp(player: Player, workerId: any, campId: any, allowPending: boolean?): (boolean, string?)
	if type(workerId) ~= "string" or type(campId) ~= "string" then
		return false, "Geçersiz parametre"
	end
	local camp = BuildingService.GetCamp(campId)
	if not camp or camp.ownerUserId ~= player.UserId then
		return false, "Bu kamp sana ait değil"
	end
	if camp.pendingPlacement and not allowPending then
		return false, "Kamp henüz yerleştirilmedi (önce yeniden yerleştir)"
	end
	local list = playerWorkers[player.UserId]
	if not list then
		return false, "İşçi bulunamadı"
	end
	local worker: WorkerRecord? = nil
	for _, w in ipairs(list) do
		if w.id == workerId then
			worker = w
			break
		end
	end
	if not worker then
		return false, "Bu işçi sana ait değil"
	end
	if worker.assignedCampId == campId then
		return true, nil
	end
	if UnitService.GetCampWorkerCount(player, campId) >= camp.workerCapacity then
		return false, string.format("Kamp işçi kapasitesi dolu (%d/%d)", camp.workerCapacity, camp.workerCapacity)
	end

	worker.carryAmount = 0
	worker.carryResourceType = nil
	worker.gatherTimer = 0
	worker.assignedCampId = campId
	worker.assignedResourceType = camp.resourceType
	worker.assignedRegionId = camp.regionId
	worker.resourceType = camp.resourceType
	worker.dropoffWorldPos = if camp.pendingPlacement then worker.homePosition else camp.dropoffPos
	worker.autoEnabled = true
	worker.orderSource = UnitCommands.Source.Auto
	worker.activeOrder = UnitCommands.Type.Gather
	retargetOrWait(worker)
	updateWorkerVisual(worker)
	return true, nil
end

function UnitService.RefreshCampDropoff(player: Player, campId: string, newDropoffPos: Vector3)
	for _, w in ipairs(playerWorkers[player.UserId] or {}) do
		if w.assignedCampId == campId then
			w.dropoffWorldPos = newDropoffPos
			if w.carryAmount > 0 then
				w.state = "WaitingForDropoff"
				w.waitingRetryTimer = 0
			elseif w.autoEnabled and w.state == "WaitingForResource" then
				retargetOrWait(w)
			end
			updateWorkerVisual(w)
		end
	end
end

-- G9.3-A: Safely unassign all workers from a demolished camp without deleting workers or losing carried cargo
function UnitService.UnassignWorkersFromCamp(player: Player, campId: string): number
	local count = 0
	for _, w in ipairs(playerWorkers[player.UserId] or {}) do
		if w.assignedCampId == campId then
			count += 1
			w.assignedCampId = nil
			w.dropoffWorldPos = w.homePosition
			w.gatherTimer = 0
			w.targetResourceId = nil
			w.targetWorldPos = nil
			w.assignedResourceType = nil
			w.assignedRegionId = nil
			w.path = nil
			if w.carryAmount > 0 then
				-- Preserve carried cargo and route back to village dropoff
				if assignWorkerPath(w, w.homePosition) then
					w.state = "Returning"
				else
					w.state = "WaitingForDropoff"
					w.waitingRetryTimer = 0
				end
			else
				w.resourceType = nil
				w.state = "Idle"
				w.activeOrder = UnitCommands.Type.Stop
				w.orderSource = UnitCommands.Source.Auto
				w.autoEnabled = true
			end
			updateWorkerVisual(w)
		end
	end
	return count
end

function UnitService.UnassignWorkerFromCamp(player: Player, workerId: any): (boolean, string?)
	local list = playerWorkers[player.UserId]
	if not list then
		return false, "İşçi bulunamadı"
	end
	for _, w in ipairs(list) do
		if w.id == workerId then
			w.carryAmount = 0
			w.carryResourceType = nil
			w.gatherTimer = 0
			w.assignedCampId = nil
			w.assignedResourceType = nil
			w.assignedRegionId = nil
			w.resourceType = nil
			w.targetResourceId = nil
			w.targetWorldPos = nil
			w.dropoffWorldPos = w.homePosition
			w.path = nil
			w.state = "Idle"
			updateWorkerVisual(w)
			return true, nil
		end
	end
	return false, "İşçi bulunamadı"
end

function UnitService.CampAdjustWorker(player: Player, campId: any, delta: any): (boolean, string?)
	if type(campId) ~= "string" or type(delta) ~= "number" or delta == 0 then
		return false, "Geçersiz parametre"
	end
	local camp = BuildingService.GetCamp(campId)
	if not camp or camp.ownerUserId ~= player.UserId then
		return false, "Bu kamp sana ait değil"
	end
	local list = playerWorkers[player.UserId] or {}
	if delta > 0 then
		-- G5.2 Section 20: Prefer Idle matching specialist (e.g., ExpertMiner for MiningCamp) -> Idle any -> Auto any (never overrides manual RTS orders)
		for _, w in ipairs(list) do
			local vDef = Config.RNG.WORKER_VARIANTS[w.workerVariantId]
			if w.assignedCampId == nil and w.state == "Idle" and vDef and vDef.preferredResource == camp.resourceType then
				return UnitService.AssignWorkerToCamp(player, w.id, campId)
			end
		end
		for _, w in ipairs(list) do
			if w.assignedCampId == nil and w.state == "Idle" then
				return UnitService.AssignWorkerToCamp(player, w.id, campId)
			end
		end
		for _, w in ipairs(list) do
			if w.assignedCampId == nil and w.autoEnabled then
				return UnitService.AssignWorkerToCamp(player, w.id, campId)
			end
		end
		return false, "Kampa atanabilecek boşta işçi yok"
	else
		for _, w in ipairs(list) do
			if w.assignedCampId == campId then
				return UnitService.UnassignWorkerFromCamp(player, w.id)
			end
		end
		return false, "Kampta atanmış işçi yok"
	end
end

-- G9.3-C: Server-authoritative Worker Dismissal
-- Zero resource refund; rejects last remaining worker (temporary safety floor); rejects carrying cargo; cleans camp/nav/task; preserves permanent WorkerVariant collection
function UnitService.DismissWorker(
	player: Player,
	workerId: any,
	requestId: any?,
	expectedSourceCivId: any?
): (boolean, string?, any?)
	local uid = player.UserId
	if frozenUsers[uid] or EconomyService.IsLocked(player) or (sessionValidator and not sessionValidator(uid)) then
		return false, "Geçersiz veya kilitli oyuncu oturumu", nil
	end
	if type(workerId) ~= "string" or workerId == "" or #workerId > 96 then
		return false, "Geçersiz işçi kimliği", nil
	end
	if type(requestId) ~= "string" or requestId == "" or #requestId > 64 then
		return false, "Geçerli işlem kimliği (requestId) zorunludur", nil
	end
	local activeCivId = if civRunIdProvider then civRunIdProvider(player) else nil
	if expectedSourceCivId ~= nil and activeCivId ~= nil and expectedSourceCivId ~= activeCivId then
		return false, "Eski medeniyete ait terhis isteği reddedildi", nil
	end
	local dedupKey = (activeCivId or "civ") .. ":" .. requestId
	if isDuplicateWorkerDismiss(uid, dedupKey) then
		return false, "Mükerrer terhis isteği reddedildi", { duplicate = true }
	end

	local list = playerWorkers[uid]
	if not list or #list == 0 then
		return false, "İşçi bulunamadı", nil
	end
	-- Temporary safety floor: prevent dismissing the last remaining worker (soft-lock prevention)
	if #list <= 1 then
		return false, "Son kalan işçi terhis edilemez (en az 1 işçi gereklidir)", nil
	end

	local targetIdx: number? = nil
	local target: WorkerRecord? = nil
	for idx, w in ipairs(list) do
		if w.id == workerId then
			targetIdx = idx
			target = w
			break
		end
	end
	if not target or not targetIdx then
		return false, "Bu işçi sana ait değil", nil
	end
	if (target.carryAmount or 0) > 0 then
		return false, "Üzerinde kaynak taşıyan işçi terhis edilemez; önce teslimatı bekle", nil
	end

	-- Clean task, camp assignment, nav path & 3D model (0 refund; permanent WorkerVariant collection untouched)
	target.assignedCampId = nil
	target.targetResourceId = nil
	target.assignedResourceType = nil
	target.assignedRegionId = nil
	target.targetWorldPos = nil
	target.moveTargetPos = nil
	target.path = nil
	target.gatherTimer = 0
	if target.model then
		target.model:Destroy()
	end
	table.remove(list, targetIdx)
	recordWorkerDismiss(uid, dedupKey)

	return true, nil, {
		dismissedWorkerId = target.id,
		workerVariantId = target.workerVariantId,
		remainingWorkers = #list,
		refund = 0,
	}
end

return UnitService
