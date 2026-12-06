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
local relocatePendingCampFunc = ensureRemote("RemoteFunction", "RelocatePendingCamp") :: RemoteFunction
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
local ModifierService = require(script.Parent.Services.ModifierService)
local NavigationService = require(script.Parent.Services.NavigationService)
local RunService = game:GetService("RunService")

PlotService.Init()
ResourceService.InitAllPlots()
ResourceService.InitSharedRegions()
CombatService.Init()

local function requireSession(player: Player): (boolean, string?)
	if not PlayerStateService.IsSessionActive(player) then
		local status, err = PlayerStateService.GetLoadStatus(player)
		return false, err or ("Oturum hazır değil (" .. tostring(status) .. ")")
	end
	return true, nil
end

local function buildStatePayload(player: Player, offlineGain: any?)
	local loadStatus, loadErr = PlayerStateService.GetLoadStatus(player)
	local sessionActive = PlayerStateService.IsSessionActive(player)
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
		local nearCount, nearRem = 0, 0
		if not c.pendingPlacement then
			nearCount, nearRem = ResourceService.GetRegionAreaStats(c.regionId, c.resourceType, c.worldPos, c.searchRadius)
		end
		table.insert(campList, {
			id = c.id,
			definitionId = c.definitionId,
			name = def and def.name or c.definitionId,
			level = c.level,
			regionId = c.regionId,
			resourceType = c.resourceType,
			active = c.active,
			pendingPlacement = c.pendingPlacement == true,
			workerCount = UnitService.GetCampWorkerCount(player, c.id),
			workerCapacity = c.workerCapacity,
			nearbyNodes = nearCount,
			nearbyRemaining = nearRem,
			worldPos = c.worldPos,
		})
	end
	return {
		sessionBlocked = not sessionActive,
		loadStatus = loadStatus,
		sessionError = loadErr,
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

local playerInitStarted: { [number]: boolean } = {}

PlayerStateService.SetOnSessionLost(function(player: Player, reason: string)
	EconomyService.LockPlayer(player)
	if typeof(player) == "Instance" and player:IsA("Player") then
		stateUpdatedEvent:FireClient(player, buildStatePayload(player, nil))
		if not RunService:IsStudio() then
			task.delay(2, function()
				if player.Parent == Players then
					player:Kick("Oturum sahipliği kaybedildi (" .. reason .. "). Lütfen tekrar bağlan.")
				end
			end)
		end
	end
end)

local function onPlayerAdded(player: Player)
	local userId = player.UserId
	if playerInitStarted[userId] then
		return
	end
	playerInitStarted[userId] = true

	-- P1.1: Load & claim DataStore session lock BEFORE starting gameplay session
	local loadStatus, savedData, offlineGain, loadErr = PlayerStateService.LoadPlayer(player)
	if player.Parent ~= Players then
		PlayerStateService.CleanupPlayer(player)
		playerInitStarted[userId] = nil
		return
	end
	if loadStatus ~= "Loaded" and loadStatus ~= "NewPlayer" then
		warn("[IdleKingdoms] Blocking session start for", player.Name, loadStatus, loadErr)
		stateUpdatedEvent:FireClient(player, buildStatePayload(player, nil))
		if not RunService:IsStudio() then
			task.delay(3, function()
				if player.Parent == Players then
					player:Kick("Kayıt verisi yüklenemedi veya oturum kilitli (" .. tostring(loadErr or loadStatus) .. "). Lütfen biraz sonra tekrar bağlan.")
				end
			end)
		end
		return
	end

	local plotData = PlotService.AssignPlot(player)
	if not plotData then
		warn("[IdleKingdoms] No free plot available for player:", player.Name)
		PlayerStateService.SavePlayer(player, true)
		PlayerStateService.CleanupPlayer(player)
		playerInitStarted[userId] = nil
		return
	end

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
	local userId = player.UserId
	lastCommandAt[userId] = nil
	if PlayerStateService.IsSessionActive(player) then
		PlayerStateService.SavePlayer(player, true)
	end
	PlayerStateService.CleanupPlayer(player)
	KingService.CleanupPlayer(player)
	RNGService.CleanupPlayer(player)
	SkillService.CleanupPlayer(player)
	CombatService.CleanupPlayer(player)
	UnitService.CleanupPlayer(player)
	BuildingService.CleanupPlayer(player)
	EconomyService.CleanupPlayer(player)
	PlotService.ReleasePlot(player)
	playerInitStarted[userId] = nil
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
	if not playerInitStarted[player.UserId] then
		task.spawn(onPlayerAdded, player)
	end
	local waited = 0
	while PlayerStateService.GetLoadStatus(player) == "Loading" and waited < 5 do
		task.wait(0.1)
		waited += 0.1
	end
	local myPlot = PlotService.GetPlotForPlayer(player)
	return {
		myPlot = myPlot,
		allPlots = PlotService.GetAllPlotsSummary(),
		sessionBlocked = not PlayerStateService.IsSessionActive(player),
	}
end

requestStateFunc.OnServerInvoke = function(player: Player)
	return buildStatePayload(player, nil)
end

placeBuildingFunc.OnServerInvoke = function(player: Player, definitionId: any, gx: any, gz: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason = BuildingService.TryPlaceBuilding(player, definitionId, gx, gz)
	local state = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, state)
	end
	return { ok = ok, reason = reason, state = state }
end

assignWorkerFunc.OnServerInvoke = function(player: Player, workerId: any, resourceId: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason = UnitService.AssignWorker(player, workerId, resourceId)
	local state = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, state)
	end
	return { ok = ok, reason = reason, state = state }
end

recruitWorkerFunc.OnServerInvoke = function(player: Player)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason = UnitService.RecruitWorker(player)
	local state = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, state)
	end
	return { ok = ok, reason = reason, state = state }
end

advanceAgeFunc.OnServerInvoke = function(player: Player)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason = PlayerStateService.TryAdvanceAge(player)
	local state = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, state)
	end
	return { ok = ok, reason = reason, state = state }
end

trainSoldierFunc.OnServerInvoke = function(player: Player, unitType: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason = CombatService.TrainSoldier(player, unitType)
	local state = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, state)
		broadcastLeaderboard()
	end
	return { ok = ok, reason = reason, state = state }
end

attackCampFunc.OnServerInvoke = function(player: Player)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason = CombatService.AttackCamp(player)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
		broadcastLeaderboard()
	end
	return { ok = ok, reason = reason, state = st }
end

upgradeBuildingFunc.OnServerInvoke = function(player: Player, buildingId: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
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
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason = UnitService.SimpleAdjustResource(player, resourceType, delta, regionId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
		broadcastLeaderboard()
	end
	return { ok = ok, reason = reason, state = st }
end

simpleAutoBalanceFunc.OnServerInvoke = function(player: Player)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason = UnitService.SimpleAutoBalance(player)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
		broadcastLeaderboard()
	end
	return { ok = ok, reason = reason, state = st }
end

rollKeepVariantFunc.OnServerInvoke = function(player: Player, requestId: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason, rollResult = RNGService.RollKeepVariant(player, requestId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, roll = rollResult, state = st }
end

equipKeepVariantFunc.OnServerInvoke = function(player: Player, variantId: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason = RNGService.EquipKeepVariant(player, variantId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, state = st }
end

unlockVariantWithShardsFunc.OnServerInvoke = function(player: Player, variantId: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason = RNGService.UnlockWithShards(player, variantId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, state = st }
end

rollEquipmentFunc.OnServerInvoke = function(player: Player, requestId: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason, rollResult = RNGService.RollTable(player, "EquipmentBanner", requestId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, roll = rollResult, state = st }
end

equipItemFunc.OnServerInvoke = function(player: Player, slot: any, contentId: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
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
	if not PlayerStateService.IsSessionActive(player) then return end
	KingService.SetMoveInput(player, dirX, dirZ)
end)

kingGatherFunc.OnServerInvoke = function(player: Player)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason, gained = KingService.TryGatherNearest(player)
	return { ok = ok, reason = reason, gained = gained, state = buildStatePayload(player, nil) }
end

kingAttackFunc.OnServerInvoke = function(player: Player)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason, info = KingService.TryAttackNearest(player)
	return { ok = ok, reason = reason, info = info, state = buildStatePayload(player, nil) }
end

placeWorldCampFunc.OnServerInvoke = function(player: Player, definitionId: any, worldPos: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason, camp = BuildingService.TryPlaceWorldCamp(player, definitionId, worldPos)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, campId = camp and camp.id or nil, state = st }
end

relocatePendingCampFunc.OnServerInvoke = function(player: Player, campId: any, worldPos: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason, camp = BuildingService.TryRelocatePendingCamp(player, campId, worldPos)
	if ok and camp then
		UnitService.RefreshCampDropoff(player, camp.id, camp.dropoffPos)
	end
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, campId = camp and camp.id or nil, state = st }
end

campAdjustWorkerFunc.OnServerInvoke = function(player: Player, campId: any, delta: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason = UnitService.CampAdjustWorker(player, campId, delta)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, state = st }
end

toggleCampActiveFunc.OnServerInvoke = function(player: Player, campId: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason, active = BuildingService.ToggleCampActive(player, campId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, active = active, state = st }
end

upgradeSkillFunc.OnServerInvoke = function(player: Player, skillId: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason, newLevel = SkillService.TryUpgrade(player, skillId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, level = newLevel, state = st }
end

issueUnitCommandFunc.OnServerInvoke = function(player: Player, unitIds: any, commandType: any, payload: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr, applied = 0 } end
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
		elseif action == "RunP11VerifyCore" then
			local p = args[1]
			PlayerStateService.MarkTestSession(p)
			local out = {
				dsName = PlayerStateService.GetDataStoreName(),
				loadStatus = PlayerStateService.GetLoadStatus(p),
			}

			-- 1. Reject LumberCamp via village TryPlaceBuilding
			local okCampInVillage, campVillageReason = BuildingService.TryPlaceBuilding(p, "LumberCamp", 4, 4)
			out.villageCampRejected = not okCampInVillage
			out.villageCampReason = campVillageReason

			-- 2. Dynamic SkillService.GetSummary check
			local skSum = SkillService.GetSummary(p)
			out.skillCount = #skSum
			out.skillOrder = {}
			for _, s in ipairs(skSum) do
				table.insert(out.skillOrder, s.category .. ":" .. s.id)
			end

			RNGService.EquipKeepVariant(p, "Standard")

			local function waitForState(wid, targetState, timeout)
				local t0 = os.clock()
				while os.clock() - t0 < timeout do
					for _, w in ipairs(UnitService.GetWorkersSummary(p)) do
						if w.id == wid and w.state == targetState then
							return w, os.clock() - t0
						end
					end
					task.wait(0.05)
				end
				return nil, os.clock() - t0
			end

			-- 3. Measure woodcutter gather duration & carry at Lv.0
			local workers = UnitService.GetWorkersSummary(p)
			local w1 = workers[1].id
			UnitService.AssignWorker(p, w1, "Tree_1")
			waitForState(w1, "Gathering", 14)
			local tGatherStart = os.clock()
			local wRet0 = waitForState(w1, "Returning", 10)
			local tGatherLv0 = os.clock() - tGatherStart
			local carryLv0 = wRet0 and wRet0.carryAmount or -1
			local woodBefore0 = EconomyService.GetResources(p).Wood
			waitForState(w1, "MovingToResource", 14)
			local woodAfter0 = EconomyService.GetResources(p).Wood
			out.gatherTimeLv0 = math.floor(tGatherLv0 * 100) / 100
			out.carryLv0 = carryLv0
			out.deliveredLv0 = woodAfter0 - woodBefore0

			-- 4. Upgrade WoodGatherSpeed Lv.5 & WorkerCarryCapacity Lv.3, re-measure
			EconomyService.AddResources(p, 3000, 3000, 500)
			for _ = 1, 5 do SkillService.TryUpgrade(p, "WoodGatherSpeed") end
			for _ = 1, 3 do SkillService.TryUpgrade(p, "WorkerCarryCapacity") end

			waitForState(w1, "Gathering", 14)
			local tGatherStart5 = os.clock()
			local wRet5 = waitForState(w1, "Returning", 10)
			local tGatherLv5 = os.clock() - tGatherStart5
			local carryLv3 = wRet5 and wRet5.carryAmount or -1
			local woodBefore5 = EconomyService.GetResources(p).Wood
			waitForState(w1, "MovingToResource", 14)
			local woodAfter5 = EconomyService.GetResources(p).Wood
			out.gatherTimeLv5 = math.floor(tGatherLv5 * 100) / 100
			out.carryLv3 = carryLv3
			out.deliveredLv3 = woodAfter5 - woodBefore5

			-- 5. Verify physical resource capacity (Tree 50) never exceeded
			local plot = PlotService.GetPlotForPlayer(p)
			local treeNode = ResourceService.FindNearestActive(plot.plotId, "Wood", plot.origin, 100)
			local startRem = treeNode.remaining
			local totalConsumed = 0
			for _ = 1, 20 do
				local got = ResourceService.Consume(treeNode.id, 7)
				totalConsumed += got
				if got == 0 then break end
			end
			out.treeStartRem = startRem
			out.treeTotalConsumed = totalConsumed
			out.treeNeverExceeded = (totalConsumed == startRem and startRem <= 50)

			-- 6. Verify 4th House rejected at HouseCapacity Lv.0 (3/3), accepted after Lv.1 (3->5)
			local function placeHouseAnywhere()
				for gx = 1, 12 do
					for gz = 1, 12 do
						local ok, r = BuildingService.TryPlaceBuilding(p, "House", gx, gz)
						if ok then return true, nil end
						if r and string.find(r, "sınırına", 1, true) then return false, r end
					end
				end
				return false, "no cell"
			end
			while BuildingService.GetBuildingCount(p, "House") < 3 do
				local ok = placeHouseAnywhere()
				if not ok then break end
			end
			local ok4Before, r4Before = placeHouseAnywhere()
			local okUpH = SkillService.TryUpgrade(p, "HouseCapacity")
			local ok4After = placeHouseAnywhere()
			out.house4BeforeOk = ok4Before
			out.house4BeforeReason = r4Before
			out.houseCapUpgraded = okUpH
			out.house4AfterOk = ok4After
			out.houseCountFinal = BuildingService.GetBuildingCount(p, "House")

			-- 7. Blocked delivery preserves carry in WaitingForDropoff and delivers ONCE on unblock
			local w2 = workers[2].id
			UnitService.AssignWorker(p, w2, "Farm_1")
			local w2Ret = waitForState(w2, "Returning", 16)
			local carryBeforeBlock = w2Ret and w2Ret.carryAmount or 0
			local dropoffPos = plot.origin + Vector3.new(0, 0.5, 8)
			local blockedCells = {}
			local dnx, dnz = NavigationService.WorldToNav(dropoffPos)
			for dx = -1, 1 do
				for dz = -1, 1 do
					local wp = NavigationService.NavToWorld(dnx + dx, dnz + dz, 0.5)
					NavigationService.SetWorldObstacle(wp, "TEST_BLOCK")
					table.insert(blockedCells, wp)
				end
			end
			local w2Wait = waitForState(w2, "WaitingForDropoff", 8)
			local carryDuringWait = w2Wait and w2Wait.carryAmount or -1
			task.wait(2.3)
			local carryAfterRetry, stateAfterRetry = -1, ""
			for _, w in ipairs(UnitService.GetWorkersSummary(p)) do
				if w.id == w2 then
					carryAfterRetry = w.carryAmount
					stateAfterRetry = w.state
				end
			end
			local foodBeforeUnblock = EconomyService.GetResources(p).Food
			for _, wp in ipairs(blockedCells) do
				NavigationService.ClearWorldObstacle(wp)
			end
			waitForState(w2, "MovingToResource", 12)
			task.wait(0.3)
			local foodAfterUnblock = EconomyService.GetResources(p).Food
			out.carryBeforeBlock = carryBeforeBlock
			out.enteredWaitingForDropoff = (w2Wait ~= nil)
			out.carryDuringWait = carryDuringWait
			out.stateAfterRetry = stateAfterRetry
			out.carryAfterRetry = carryAfterRetry
			out.deliveredAfterUnblock = foodAfterUnblock - foodBeforeUnblock

			UnitService.AssignWorker(p, w1, "Idle")
			UnitService.AssignWorker(p, w2, "Idle")
			pushState(p, nil)
			return out
		elseif action == "RunP11VerifyPendingCamp" then
			local mockP = { UserId = -991102, Name = "MockPendingCamp", DisplayName = "MockPendingCamp" } :: any
			PlotService.AssignPlot(mockP)
			EconomyService.InitPlayer(mockP, nil)
			SkillService.InitPlayer(mockP, nil)
			BuildingService.InitPlayer(mockP, nil)

			-- Temporarily block all SharedForest nav cells so saved camp MUST become pendingPlacement
			local b = Config.REGIONS.SharedForest.WorldBounds
			local tempObstacles = {}
			for wx = b.MinX, b.MaxX, Config.CELL_SIZE do
				for wz = b.MinZ, b.MaxZ, Config.CELL_SIZE do
					local wp = Vector3.new(wx, 0.5, wz)
					if NavigationService.IsWalkableWorldPos(wp) then
						NavigationService.SetWorldObstacle(wp, "TEMP_FOREST_FULL")
						table.insert(tempObstacles, wp)
					end
				end
			end

			BuildingService.InitCamps(mockP, {
				{ id = "LumberCamp_Test_1", definitionId = "LumberCamp", level = 1, regionId = "SharedForest", x = -132, z = -30, active = true },
			})
			UnitService.InitPlayer(mockP, {
				{ assignedCampId = "LumberCamp_Test_1", assignedResourceType = "Wood", assignedRegionId = "SharedForest" },
			})

			local camp = BuildingService.GetCamp("LumberCamp_Test_1")
			local wasPendingInitially = (camp ~= nil and camp.pendingPlacement == true)
			local wasActiveInitially = (camp ~= nil and camp.active == true)
			local toggleOk, toggleReason = BuildingService.ToggleCampActive(mockP, "LumberCamp_Test_1")
			local workersBefore = UnitService.GetWorkersSummary(mockP)
			local workerCount = UnitService.GetCampWorkerCount(mockP, "LumberCamp_Test_1")

			-- Clear temporary forest obstacles and relocate the pending camp cleanly
			for _, wp in ipairs(tempObstacles) do
				NavigationService.ClearWorldObstacle(wp)
			end
			local relocOk, relocReason = false, "no spot"
			for wx = b.MinX + 12, b.MaxX - 12, 6 do
				for wz = b.MinZ + 12, b.MaxZ - 12, 6 do
					local ok, r = BuildingService.TryRelocatePendingCamp(mockP, "LumberCamp_Test_1", Vector3.new(wx, 0.5, wz))
					if ok then
						relocOk, relocReason = true, nil
						break
					else
						relocReason = r
					end
				end
				if relocOk then break end
			end
			local countAfterReloc = BuildingService.GetBuildingCount(mockP, "LumberCamp")
			local relocTwiceOk, relocTwiceReason = BuildingService.TryRelocatePendingCamp(mockP, "LumberCamp_Test_1", Vector3.new(-132, 0.5, -30))

			local res = {
				isPendingInitially = wasPendingInitially,
				activeInitially = wasActiveInitially,
				togglePendingRejected = not toggleOk,
				togglePendingReason = toggleReason,
				savedWorkerPreserved = (workerCount == 1),
				workerStateWhilePending = workersBefore[1] and workersBefore[1].state or "none",
				relocateOk = relocOk,
				relocateReason = relocReason,
				pendingClearedAfterReloc = camp and camp.pendingPlacement == nil,
				activeAfterReloc = camp and camp.active == true,
				noFreeDuplicate = (countAfterReloc == 1),
				relocateTwiceRejected = not relocTwiceOk,
				relocateTwiceReason = relocTwiceReason,
			}

			UnitService.CleanupPlayer(mockP)
			BuildingService.CleanupPlayer(mockP)
			SkillService.CleanupPlayer(mockP)
			EconomyService.CleanupPlayer(mockP)
			PlotService.ReleasePlot(mockP)
			return res
		elseif action == "RunP11VerifyPersistenceAndLocks" then
			-- Isolated test userId inside Studio-only DataStore (never touches real players)
			local uid = -991100 - math.random(1, 50000)
			local mockA = { UserId = uid, Name = "IsoTestA", DisplayName = "IsoTestA" } :: any

			-- 1. Unloaded player cannot execute gameplay or economy
			local unloadedReqOk = requireSession(mockA)
			local unloadedSpendOk = EconomyService.TrySpend(mockA, { Wood = 1 })

			-- 2. First load -> NewPlayer
			local st1, data1 = PlayerStateService.LoadPlayer(mockA, 0)
			PlotService.AssignPlot(mockA)
			EconomyService.InitPlayer(mockA, data1 and data1.resources or nil)
			SkillService.InitPlayer(mockA, data1 and data1.civilizationSkills or nil)
			BuildingService.InitPlayer(mockA, data1 and data1.buildings or nil)
			BuildingService.InitCamps(mockA, data1 and data1.camps or nil)
			UnitService.InitPlayer(mockA, data1 and data1.workers or nil)
			CombatService.InitPlayer(mockA, data1 and data1.combat or nil)
			RNGService.InitPlayer(mockA, data1 and data1.rng or nil)

			EconomyService.AddResources(mockA, 500, 500, 100)
			SkillService.TryUpgrade(mockA, "WoodGatherSpeed")
			SkillService.TryUpgrade(mockA, "WoodGatherSpeed")
			SkillService.TryUpgrade(mockA, "HouseCapacity")

			-- 3. While mockA holds active lock (not released), second LoadPlayer gets LockConflict
			local mockB = { UserId = uid, Name = "IsoTestB", DisplayName = "IsoTestB" } :: any
			-- Save without releasing lock first so DataStore has active sessionId
			local save1Ok = PlayerStateService.SavePlayer(mockA, false)
			-- Now simulate another session trying to load the same userId (new sessionId generated inside LoadPlayer)
			-- Save current state first, release lock cleanly, then test reload
			local saveReleaseOk = PlayerStateService.SavePlayer(mockA, true)

			-- Cleanup memory and reload
			RNGService.CleanupPlayer(mockA)
			CombatService.CleanupPlayer(mockA)
			UnitService.CleanupPlayer(mockA)
			BuildingService.CleanupPlayer(mockA)
			SkillService.CleanupPlayer(mockA)
			EconomyService.CleanupPlayer(mockA)
			PlotService.ReleasePlot(mockA)
			PlayerStateService.CleanupPlayer(mockA)

			local st2, data2 = PlayerStateService.LoadPlayer(mockA, 0)
			local reloadedWoodLv = data2 and data2.civilizationSkills and data2.civilizationSkills.WoodGatherSpeed or -1
			local reloadedHouseLv = data2 and data2.civilizationSkills and data2.civilizationSkills.HouseCapacity or -1

			-- 4. LockConflict test while mockA holds active lock in DataStore
			local conflictUser = { UserId = uid, Name = "IsoConflict", DisplayName = "IsoConflict" } :: any
			-- Note: PlayerStateService indexes by UserId, so test lock conflict by writing foreign lock to a 2nd isolated key
			local uid2 = uid - 100000
			local ds = game:GetService("DataStoreService"):GetDataStore(PlayerStateService.GetDataStoreName())
			pcall(function()
				ds:SetAsync("player_" .. tostring(uid2), {
					schemaVersion = 4,
					sessionId = "FOREIGN_ACTIVE_SESSION",
					sessionLockExpiresAt = os.time() + 180,
					saveRevision = 5,
					lastSavedAt = os.time(),
					resources = { Wood = 100, Stone = 100, Food = 100 },
				})
			end)
			local mockLocked = { UserId = uid2, Name = "IsoLocked", DisplayName = "IsoLocked" } :: any
			local lockSt = PlayerStateService.LoadPlayer(mockLocked, 0)
			local lockedSessionActive = PlayerStateService.IsSessionActive(mockLocked)
			local lockedReqOk = requireSession(mockLocked)
			PlayerStateService.CleanupPlayer(mockLocked)

			-- 5. SessionLost test: bump saveRevision externally while mockA is active, then SavePlayer(mockA) must fail & lock
			EconomyService.InitPlayer(mockA, data2 and data2.resources or nil)
			SkillService.InitPlayer(mockA, data2 and data2.civilizationSkills or nil)
			BuildingService.InitPlayer(mockA, data2 and data2.buildings or nil)
			UnitService.InitPlayer(mockA, data2 and data2.workers or nil)
			CombatService.InitPlayer(mockA, data2 and data2.combat or nil)
			RNGService.InitPlayer(mockA, data2 and data2.rng or nil)
			pcall(function()
				ds:UpdateAsync("player_" .. tostring(uid), function(old)
					if type(old) == "table" then
						old.saveRevision = (tonumber(old.saveRevision) or 0) + 10
						old.sessionId = "HIJACKING_NEWER_SESSION"
						old.sessionLockExpiresAt = os.time() + 180
					end
					return old
				end)
			end)
			local staleSaveOk, staleSaveErr = PlayerStateService.SavePlayer(mockA, false)
			local statusAfterStale = PlayerStateService.GetLoadStatus(mockA)
			local activeAfterStale = PlayerStateService.IsSessionActive(mockA)
			local spendAfterStale = EconomyService.TrySpend(mockA, { Wood = 1 })

			RNGService.CleanupPlayer(mockA)
			CombatService.CleanupPlayer(mockA)
			UnitService.CleanupPlayer(mockA)
			BuildingService.CleanupPlayer(mockA)
			SkillService.CleanupPlayer(mockA)
			EconomyService.CleanupPlayer(mockA)
			PlayerStateService.CleanupPlayer(mockA)

			return {
				unloadedReqRejected = not unloadedReqOk,
				unloadedSpendRejected = not unloadedSpendOk,
				firstLoadStatus = st1,
				save1Ok = save1Ok,
				saveReleaseOk = saveReleaseOk,
				reloadStatus = st2,
				reloadedWoodLv = reloadedWoodLv,
				reloadedHouseLv = reloadedHouseLv,
				lockConflictStatus = lockSt,
				lockedSessionBlocked = (not lockedSessionActive and not lockedReqOk),
				staleSaveRejected = not staleSaveOk,
				staleSaveErr = staleSaveErr,
				statusAfterStale = statusAfterStale,
				activeAfterStale = activeAfterStale,
				spendBlockedAfterSessionLost = not spendAfterStale,
			}
		end
		return nil
	end
	hook.Parent = game:GetService("ServerScriptService")
end
