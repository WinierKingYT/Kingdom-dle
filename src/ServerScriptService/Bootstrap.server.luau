-- ServerScriptService/Bootstrap.server.luau
-- Entry point for S4 server lifecycle: plots, economy, buildings, workers, persistence, ages

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

Players.CharacterAutoLoads = false

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local UnitCommands = require(Shared:WaitForChild("UnitCommands"))

local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
if not remotesFolder then
	remotesFolder = Instance.new("Folder")
	remotesFolder.Name = "Remotes"
	remotesFolder.Parent = ReplicatedStorage
end

local function ensureRemote(className: string, name: string)
	local existing = remotesFolder:FindFirstChild(name)
	if existing then
		return existing
	end
	local inst = Instance.new(className)
	inst.Name = name
	inst.Parent = remotesFolder
	return inst
end

local plotAssignedEvent = ensureRemote("RemoteEvent", "PlotAssigned") :: RemoteEvent
local stateUpdatedEvent = ensureRemote("RemoteEvent", "StateUpdated") :: RemoteEvent
local requestPlotInfoFunc = ensureRemote("RemoteFunction", "RequestPlotInfo") :: RemoteFunction
local requestStateFunc = ensureRemote("RemoteFunction", "RequestState") :: RemoteFunction
local placeBuildingFunc = ensureRemote("RemoteFunction", "PlaceBuilding") :: RemoteFunction
local assignWorkerFunc = ensureRemote("RemoteFunction", "AssignWorker") :: RemoteFunction
local recruitWorkerFunc = ensureRemote("RemoteFunction", "RecruitWorker") :: RemoteFunction
local advanceAgeFunc = ensureRemote("RemoteFunction", "AdvanceAge") :: RemoteFunction
local trainSoldierFunc = ensureRemote("RemoteFunction", "TrainSoldier") :: RemoteFunction
local attackCampFunc = ensureRemote("RemoteFunction", "AttackCamp") :: RemoteFunction
local upgradeBuildingFunc = ensureRemote("RemoteFunction", "UpgradeBuilding") :: RemoteFunction
local issueUnitCommandFunc = ensureRemote("RemoteFunction", "IssueUnitCommand") :: RemoteFunction
local simpleWorkerAdjustFunc = ensureRemote("RemoteFunction", "SimpleWorkerAdjust") :: RemoteFunction
local simpleAutoBalanceFunc = ensureRemote("RemoteFunction", "SimpleAutoBalance") :: RemoteFunction
local rollKeepVariantFunc = ensureRemote("RemoteFunction", "RollKeepVariant") :: RemoteFunction
local equipKeepVariantFunc = ensureRemote("RemoteFunction", "EquipKeepVariant") :: RemoteFunction
local unlockVariantWithShardsFunc = ensureRemote("RemoteFunction", "UnlockVariantWithShards") :: RemoteFunction
local rollEquipmentFunc = ensureRemote("RemoteFunction", "RollEquipment") :: RemoteFunction
local equipItemFunc = ensureRemote("RemoteFunction", "EquipItem") :: RemoteFunction
local kingMoveEvent = ensureRemote("RemoteEvent", "KingMoveInput") :: RemoteEvent
local kingGatherFunc = ensureRemote("RemoteFunction", "KingGather") :: RemoteFunction
local kingAttackFunc = ensureRemote("RemoteFunction", "KingAttack") :: RemoteFunction
local placeWorldCampFunc = ensureRemote("RemoteFunction", "PlaceWorldCamp") :: RemoteFunction
local campAdjustWorkerFunc = ensureRemote("RemoteFunction", "CampAdjustWorker") :: RemoteFunction
local toggleCampActiveFunc = ensureRemote("RemoteFunction", "ToggleCampActive") :: RemoteFunction
local upgradeSkillFunc = ensureRemote("RemoteFunction", "UpgradeSkill") :: RemoteFunction
local requestLeaderboardFunc = ensureRemote("RemoteFunction", "RequestLeaderboard") :: RemoteFunction
local leaderboardUpdatedEvent = ensureRemote("RemoteEvent", "LeaderboardUpdated") :: RemoteEvent

local PlotService = require(script.Parent.Services.PlotService)
local EconomyService = require(script.Parent.Services.EconomyService)
local BuildingService = require(script.Parent.Services.BuildingService)
local UnitService = require(script.Parent.Services.UnitService)
local PlayerStateService = require(script.Parent.Services.PlayerStateService)
local CombatService = require(script.Parent.Services.CombatService)
local RNGService = require(script.Parent.Services.RNGService)
local KingService = require(script.Parent.Services.KingService)
local ResourceService = require(script.Parent.Services.ResourceService)
local SkillService = require(script.Parent.Services.SkillService)

PlotService.Init()
ResourceService.InitAllPlots()
ResourceService.InitSharedRegions()
CombatService.Init()

local function buildStatePayload(player: Player, offlineGain: any?)
	local myPlot = PlotService.GetPlotForPlayer(player)
	local workers, pending = UnitService.GetWorkersSummary(player)
	local age = PlayerStateService.GetAge(player)
	local ageDef = Config.AGES[age] or Config.AGES[1]
	local combat = CombatService.GetSummary(player)
	local kingHp, kingMaxHp = KingService.GetHealth(player)
	local mods = RNGService.GetModifiers(player)
	local campList = {}
	for _, c in ipairs(BuildingService.GetPlayerCamps(player)) do
		local def = Config.BUILDINGS[c.definitionId]
		local nearCount, nearRem = ResourceService.GetRegionAreaStats(c.regionId, c.resourceType, c.worldPos, c.searchRadius)
		table.insert(campList, {
			id = c.id,
			definitionId = c.definitionId,
			name = def and def.name or c.definitionId,
			level = c.level,
			regionId = c.regionId,
			resourceType = c.resourceType,
			active = c.active,
			workerCount = UnitService.GetCampWorkerCount(player, c.id),
			workerCapacity = c.workerCapacity,
			nearbyNodes = nearCount,
			nearbyRemaining = nearRem,
			worldPos = c.worldPos,
		})
	end
	return {
		resources = EconomyService.GetResources(player),
		popUsed = UnitService.GetPopulationUsed(player),
		popCap = BuildingService.GetPopulationCapacity(player),
		age = age,
		ageName = ageDef.name,
		workers = workers,
		camps = campList,
		skills = SkillService.GetSummary(player),
		buildingCounts = {
			House = BuildingService.GetBuildingCount(player, "House"),
			HouseCap = BuildingService.GetBuildingLimit(player, "House") or 3,
			Barracks = BuildingService.GetBuildingCount(player, "Barracks"),
			BarracksCap = BuildingService.GetBuildingLimit(player, "Barracks") or 1,
		},
		pendingRecruits = pending,
		hasBarracks = BuildingService.HasBuilding(player, "Barracks"),
		combat = combat,
		king = { hp = kingHp, maxHp = kingMaxHp, damage = mods.kingDamage, defense = mods.kingDefense },
		rng = RNGService.GetSummary(player),
		plotId = myPlot and myPlot.plotId or nil,
		occupiedCells = myPlot and myPlot.occupiedCells or {},
		offlineGain = offlineGain,
	}
end

local function buildLeaderboardPayload()
	local rows = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local plot = PlotService.GetPlotForPlayer(p)
		if not plot then
			continue
		end
		local workers = UnitService.GetWorkersSummary(p)
		local prodRate = 0
		for _, w in ipairs(workers) do
			if w.resourceType and Config.OFFLINE.RATES_PER_MIN[w.resourceType] then
				prodRate += Config.OFFLINE.RATES_PER_MIN[w.resourceType]
			end
		end
		local age = PlayerStateService.GetAge(p)
		local ageDef = Config.AGES[age] or Config.AGES[1]
		local combat = CombatService.GetSummary(p)
		table.insert(rows, {
			userId = p.UserId,
			displayName = p.DisplayName,
			plotId = plot.plotId,
			origin = plot.origin,
			age = age,
			ageName = ageDef.name,
			popUsed = UnitService.GetPopulationUsed(p),
			popCap = BuildingService.GetPopulationCapacity(p),
			soldierCount = combat.soldierCount,
			campConquered = combat.campConquered,
			prodPerMin = prodRate,
		})
	end
	table.sort(rows, function(a, b)
		if a.age ~= b.age then return a.age > b.age end
		if a.popUsed ~= b.popUsed then return a.popUsed > b.popUsed end
		return a.prodPerMin > b.prodPerMin
	end)
	return rows
end

local function broadcastLeaderboard()
	leaderboardUpdatedEvent:FireAllClients(buildLeaderboardPayload())
end

local function pushState(player: Player, offlineGain: any?)
	stateUpdatedEvent:FireClient(player, buildStatePayload(player, offlineGain))
	broadcastLeaderboard()
end

UnitService.Start(function(player)
	pushState(player, nil)
end)
CombatService.Start(
	function(player) pushState(player, nil) end,
	function(userId, dmg) KingService.DamageKing(userId, dmg) end,
	function(userId) return KingService.GetPosition(userId) end
)
KingService.Start(function(player)
	pushState(player, nil)
end)

local function onPlayerAdded(player: Player)
	local plotData = PlotService.AssignPlot(player)
	if not plotData then
		warn("[IdleKingdoms] No free plot available for player:", player.Name)
		return
	end

	local savedData, offlineGain = PlayerStateService.LoadPlayer(player)
	EconomyService.InitPlayer(player, savedData and savedData.resources or nil)
	if offlineGain and (offlineGain.Wood > 0 or offlineGain.Stone > 0 or offlineGain.Food > 0) then
		EconomyService.AddResources(player, offlineGain.Wood, offlineGain.Stone, offlineGain.Food)
	end

	SkillService.InitPlayer(player, savedData and savedData.civilizationSkills or nil)
	BuildingService.InitPlayer(player, savedData and savedData.buildings or nil)
	BuildingService.InitCamps(player, savedData and savedData.camps or nil)
	UnitService.InitPlayer(player, savedData and savedData.workers or nil)
	CombatService.InitPlayer(player, savedData and savedData.combat or nil)
	RNGService.InitPlayer(player, savedData and savedData.rng or nil)
	KingService.InitPlayer(player)
	KingService.RefreshStats(player)
	PlotService.ApplyKeepAgeVisual(plotData.plotId, PlayerStateService.GetAge(player))

	local updatedPlot = PlotService.GetPlotForPlayer(player)
	plotAssignedEvent:FireClient(player, updatedPlot)
	pushState(player, offlineGain)
end

local lastCommandAt: { [number]: number } = {}

local function onPlayerRemoving(player: Player)
	lastCommandAt[player.UserId] = nil
	PlayerStateService.SavePlayer(player, true)
	PlayerStateService.CleanupPlayer(player)
	KingService.CleanupPlayer(player)
	RNGService.CleanupPlayer(player)
	SkillService.CleanupPlayer(player)
	CombatService.CleanupPlayer(player)
	UnitService.CleanupPlayer(player)
	BuildingService.CleanupPlayer(player)
	EconomyService.CleanupPlayer(player)
	PlotService.ReleasePlot(player)
	broadcastLeaderboard()
end

game:BindToClose(function()
	for _, player in ipairs(Players:GetPlayers()) do
		PlayerStateService.SavePlayer(player, true)
	end
end)

-- Periodic autosave every 120s (DataStore budget friendly)
task.spawn(function()
	while true do
		task.wait(120)
		for _, player in ipairs(Players:GetPlayers()) do
			PlayerStateService.SavePlayer(player, false)
		end
	end
end)

requestPlotInfoFunc.OnServerInvoke = function(player: Player)
	local myPlot = PlotService.GetPlotForPlayer(player)
	if not myPlot then
		onPlayerAdded(player)
		myPlot = PlotService.GetPlotForPlayer(player)
	end
	return {
		myPlot = myPlot,
		allPlots = PlotService.GetAllPlotsSummary(),
	}
end

requestStateFunc.OnServerInvoke = function(player: Player)
	return buildStatePayload(player, nil)
end

placeBuildingFunc.OnServerInvoke = function(player: Player, definitionId: any, gx: any, gz: any)
	local ok, reason = BuildingService.TryPlaceBuilding(player, definitionId, gx, gz)
	local state = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, state)
	end
	return { ok = ok, reason = reason, state = state }
end

assignWorkerFunc.OnServerInvoke = function(player: Player, workerId: any, resourceId: any)
	local ok, reason = UnitService.AssignWorker(player, workerId, resourceId)
	local state = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, state)
	end
	return { ok = ok, reason = reason, state = state }
end

recruitWorkerFunc.OnServerInvoke = function(player: Player)
	local ok, reason = UnitService.RecruitWorker(player)
	local state = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, state)
	end
	return { ok = ok, reason = reason, state = state }
end

advanceAgeFunc.OnServerInvoke = function(player: Player)
	local ok, reason = PlayerStateService.TryAdvanceAge(player)
	local state = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, state)
	end
	return { ok = ok, reason = reason, state = state }
end

trainSoldierFunc.OnServerInvoke = function(player: Player, unitType: any)
	local ok, reason = CombatService.TrainSoldier(player, unitType)
	local state = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, state)
		broadcastLeaderboard()
	end
	return { ok = ok, reason = reason, state = state }
end

attackCampFunc.OnServerInvoke = function(player: Player)
	local ok, reason = CombatService.AttackCamp(player)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
		broadcastLeaderboard()
	end
	return { ok = ok, reason = reason, state = st }
end

upgradeBuildingFunc.OnServerInvoke = function(player: Player, buildingId: any)
	local ok, reason = BuildingService.TryUpgradeBuilding(player, buildingId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
		broadcastLeaderboard()
	end
	return { ok = ok, reason = reason, state = st }
end

requestLeaderboardFunc.OnServerInvoke = function(_player: Player)
	return buildLeaderboardPayload()
end

simpleWorkerAdjustFunc.OnServerInvoke = function(player: Player, resourceType: any, delta: any, regionId: any)
	local ok, reason = UnitService.SimpleAdjustResource(player, resourceType, delta, regionId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
		broadcastLeaderboard()
	end
	return { ok = ok, reason = reason, state = st }
end

simpleAutoBalanceFunc.OnServerInvoke = function(player: Player)
	local ok, reason = UnitService.SimpleAutoBalance(player)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
		broadcastLeaderboard()
	end
	return { ok = ok, reason = reason, state = st }
end

rollKeepVariantFunc.OnServerInvoke = function(player: Player, requestId: any)
	local ok, reason, rollResult = RNGService.RollKeepVariant(player, requestId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, roll = rollResult, state = st }
end

equipKeepVariantFunc.OnServerInvoke = function(player: Player, variantId: any)
	local ok, reason = RNGService.EquipKeepVariant(player, variantId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, state = st }
end

unlockVariantWithShardsFunc.OnServerInvoke = function(player: Player, variantId: any)
	local ok, reason = RNGService.UnlockWithShards(player, variantId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, state = st }
end

rollEquipmentFunc.OnServerInvoke = function(player: Player, requestId: any)
	local ok, reason, rollResult = RNGService.RollTable(player, "EquipmentBanner", requestId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, roll = rollResult, state = st }
end

equipItemFunc.OnServerInvoke = function(player: Player, slot: any, contentId: any)
	local ok, reason = RNGService.EquipItem(player, slot, contentId)
	if ok then
		KingService.RefreshStats(player)
	end
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, state = st }
end

kingMoveEvent.OnServerEvent:Connect(function(player: Player, dirX: any, dirZ: any)
	KingService.SetMoveInput(player, dirX, dirZ)
end)

kingGatherFunc.OnServerInvoke = function(player: Player)
	local ok, reason, gained = KingService.TryGatherNearest(player)
	return { ok = ok, reason = reason, gained = gained, state = buildStatePayload(player, nil) }
end

kingAttackFunc.OnServerInvoke = function(player: Player)
	local ok, reason, info = KingService.TryAttackNearest(player)
	return { ok = ok, reason = reason, info = info, state = buildStatePayload(player, nil) }
end

placeWorldCampFunc.OnServerInvoke = function(player: Player, definitionId: any, worldPos: any)
	local ok, reason, camp = BuildingService.TryPlaceWorldCamp(player, definitionId, worldPos)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, campId = camp and camp.id or nil, state = st }
end

campAdjustWorkerFunc.OnServerInvoke = function(player: Player, campId: any, delta: any)
	local ok, reason = UnitService.CampAdjustWorker(player, campId, delta)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, state = st }
end

toggleCampActiveFunc.OnServerInvoke = function(player: Player, campId: any)
	local ok, reason, active = BuildingService.ToggleCampActive(player, campId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, active = active, state = st }
end

upgradeSkillFunc.OnServerInvoke = function(player: Player, skillId: any)
	local ok, reason, newLevel = SkillService.TryUpgrade(player, skillId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, level = newLevel, state = st }
end

issueUnitCommandFunc.OnServerInvoke = function(player: Player, unitIds: any, commandType: any, payload: any)
	local now = os.clock()
	if lastCommandAt[player.UserId] and (now - lastCommandAt[player.UserId]) < 0.05 then
		return { ok = false, reason = "Çok hızlı komut", applied = 0 }
	end
	lastCommandAt[player.UserId] = now

	if type(unitIds) ~= "table" or not UnitCommands.isValid(commandType) then
		return { ok = false, reason = "Geçersiz emir parametresi", applied = 0 }
	end

	local applied = 0
	local lastErr: string? = nil
	local maxBatch = math.min(#unitIds, 40)
	for i = 1, maxBatch do
		local uid = unitIds[i]
		if type(uid) == "string" then
			local ok, reason
			if string.sub(uid, 1, 7) == "Worker_" then
				ok, reason = UnitService.IssueCommand(player, uid, commandType, payload, UnitCommands.Source.Manual)
			elseif string.sub(uid, 1, 8) == "Soldier_" then
				ok, reason = CombatService.IssueCommand(player, uid, commandType, payload, UnitCommands.Source.Manual)
			else
				ok, reason = false, "Bilinmeyen birim"
			end
			if ok then
				applied += 1
			else
				lastErr = reason
			end
		end
	end

	local st = buildStatePayload(player, nil)
	if applied > 0 then
		stateUpdatedEvent:FireClient(player, st)
		broadcastLeaderboard()
	end
	return { ok = applied > 0, applied = applied, reason = if applied > 0 then nil else (lastErr or "Emir uygulanamadı"), state = st }
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

-- Studio-only test hook (never created in published games, server-only in ServerScriptService)
if game:GetService("RunService"):IsStudio() then
	local hook = Instance.new("BindableFunction")
	hook.Name = "StudioTestHook"
	hook.OnInvoke = function(action: string, ...: any)
		local args = { ... }
		if action == "AddResources" then
			local p, w, s, f = args[1], args[2], args[3], args[4]
			PlayerStateService.MarkTestSession(p)
			EconomyService.AddResources(p, w, s, f)
			pushState(p, nil)
			return EconomyService.GetResources(p)
		elseif action == "TestOfflineMath" then
			local fakeSave = {
				lastSavedAt = os.time() - 7200, -- 2 hours ago
				workers = {
					{ targetResourceId = "Tree_1" },
					{ targetResourceId = "Rock_1" },
					{ targetResourceId = "Farm_1" },
				},
			}
			local fakeCapSave = {
				lastSavedAt = os.time() - (20 * 3600), -- 20 hours ago (should cap at 8h)
				workers = { { targetResourceId = "Tree_1" } },
			}
			return {
				twoHours = PlayerStateService.ComputeOfflineGain(fakeSave),
				twentyHoursCapped = PlayerStateService.ComputeOfflineGain(fakeCapSave),
			}
		elseif action == "SimulateTwoPlayerT11AndCleanup" then
			local realPlayer = args[1]
			local mockP2 = { UserId = 888002, DisplayName = "MockPlayer2" } :: any
			local p2Plot = PlotService.AssignPlot(mockP2)
			EconomyService.InitPlayer(mockP2, nil)
			BuildingService.InitPlayer(mockP2, nil)
			UnitService.InitPlayer(mockP2, nil)
			local p2Workers = UnitService.GetWorkersSummary(mockP2)
			local p2WorkerId = p2Workers[1] and p2Workers[1].id or ""

			-- Real Player 1 tries to command Mock Player 2's REAL worker ID
			local okHijack, hijackReason = UnitService.AssignWorker(realPlayer, p2WorkerId, "Tree_1")

			-- Cleanup Mock Player 2 (T13)
			UnitService.CleanupPlayer(mockP2)
			BuildingService.CleanupPlayer(mockP2)
			EconomyService.CleanupPlayer(mockP2)
			PlotService.ReleasePlot(mockP2)

			local p2PlotAfter = PlotService.GetPlotForPlayer(mockP2)
			local p2WorkersAfter = UnitService.GetWorkersSummary(mockP2)
			return {
				p2PlotId = p2Plot and p2Plot.plotId or -1,
				p2WorkerId = p2WorkerId,
				hijackOk = okHijack,
				hijackReason = hijackReason,
				plotReleased = (p2PlotAfter == nil),
				workersCleared = (#p2WorkersAfter == 0),
			}
		end
		return nil
	end
	hook.Parent = game:GetService("ServerScriptService")
end
