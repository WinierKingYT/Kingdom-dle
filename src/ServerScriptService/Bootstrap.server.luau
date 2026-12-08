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
local rollTableFunc = ensureRemote("RemoteFunction", "RollTable") :: RemoteFunction
local equipKeepVariantFunc = ensureRemote("RemoteFunction", "EquipKeepVariant") :: RemoteFunction
local equipKingFunc = ensureRemote("RemoteFunction", "EquipKing") :: RemoteFunction
local unlockVariantWithShardsFunc = ensureRemote("RemoteFunction", "UnlockVariantWithShards") :: RemoteFunction
local rollEquipmentFunc = ensureRemote("RemoteFunction", "RollEquipment") :: RemoteFunction
local equipItemFunc = ensureRemote("RemoteFunction", "EquipItem") :: RemoteFunction
local kingMoveEvent = ensureRemote("RemoteEvent", "KingMoveInput") :: RemoteEvent
local kingGatherFunc = ensureRemote("RemoteFunction", "KingGather") :: RemoteFunction
local kingAttackFunc = ensureRemote("RemoteFunction", "KingAttack") :: RemoteFunction
local kingUseAbilityFunc = ensureRemote("RemoteFunction", "KingUseAbility") :: RemoteFunction
local startEncounterFunc = ensureRemote("RemoteFunction", "StartEncounter") :: RemoteFunction
local advanceEncounterStageFunc = ensureRemote("RemoteFunction", "AdvanceEncounterStage") :: RemoteFunction
local leaveEncounterFunc = ensureRemote("RemoteFunction", "LeaveEncounter") :: RemoteFunction
local requestEncounterStateFunc = ensureRemote("RemoteFunction", "RequestEncounterState") :: RemoteFunction
local executeTradeFunc = ensureRemote("RemoteFunction", "ExecuteTrade") :: RemoteFunction
local startProductionJobFunc = ensureRemote("RemoteFunction", "StartProductionJob") :: RemoteFunction
local pauseProductionJobFunc = ensureRemote("RemoteFunction", "PauseProductionJob") :: RemoteFunction
local resumeProductionJobFunc = ensureRemote("RemoteFunction", "ResumeProductionJob") :: RemoteFunction
local requestSocialSummaryFunc = ensureRemote("RemoteFunction", "RequestSocialSummary") :: RemoteFunction
local sendDuelInviteFunc = ensureRemote("RemoteFunction", "SendDuelInvite") :: RemoteFunction
local respondDuelInviteFunc = ensureRemote("RemoteFunction", "RespondDuelInvite") :: RemoteFunction
local requestTerritoriesFunc = ensureRemote("RemoteFunction", "RequestTerritories") :: RemoteFunction
local sendSoldiersToTerritoryFunc = ensureRemote("RemoteFunction", "SendSoldiersToTerritory") :: RemoteFunction
local assignTerritoryGuardFunc = ensureRemote("RemoteFunction", "AssignTerritoryGuard") :: RemoteFunction
local recallTerritoryGuardsFunc = ensureRemote("RemoteFunction", "RecallTerritoryGuards") :: RemoteFunction
local selectDuelArmyFunc = ensureRemote("RemoteFunction", "SelectDuelArmy") :: RemoteFunction
local forfeitDuelFunc = ensureRemote("RemoteFunction", "ForfeitDuel") :: RemoteFunction
local issueDuelCommandFunc = ensureRemote("RemoteFunction", "IssueDuelCommand") :: RemoteFunction
local requestWorldBossFunc = ensureRemote("RemoteFunction", "RequestWorldBoss") :: RemoteFunction
local sendSoldiersToWorldBossFunc = ensureRemote("RemoteFunction", "SendSoldiersToWorldBoss") :: RemoteFunction
local placeWorldCampFunc = ensureRemote("RemoteFunction", "PlaceWorldCamp") :: RemoteFunction
local relocatePendingCampFunc = ensureRemote("RemoteFunction", "RelocatePendingCamp") :: RemoteFunction
local placeDefenseFunc = ensureRemote("RemoteFunction", "PlaceDefenseStructure") :: RemoteFunction
local relocatePendingDefenseFunc = ensureRemote("RemoteFunction", "RelocatePendingDefense") :: RemoteFunction
local towerShotEvent = ensureRemote("RemoteEvent", "TowerShot") :: RemoteEvent
local campAdjustWorkerFunc = ensureRemote("RemoteFunction", "CampAdjustWorker") :: RemoteFunction
local campAdjustGuardFunc = ensureRemote("RemoteFunction", "CampAdjustGuard") :: RemoteFunction
local assignGuardsToCampFunc = ensureRemote("RemoteFunction", "AssignGuardsToCamp") :: RemoteFunction
local toggleCampActiveFunc = ensureRemote("RemoteFunction", "ToggleCampActive") :: RemoteFunction
local upgradeSkillFunc = ensureRemote("RemoteFunction", "UpgradeSkill") :: RemoteFunction
local requestLeaderboardFunc = ensureRemote("RemoteFunction", "RequestLeaderboard") :: RemoteFunction
local leaderboardUpdatedEvent = ensureRemote("RemoteEvent", "LeaderboardUpdated") :: RemoteEvent
local requestWorldSessionFunc = ensureRemote("RemoteFunction", "RequestWorldSession") :: RemoteFunction
local requestNewWorldFunc = ensureRemote("RemoteFunction", "RequestNewWorld") :: RemoteFunction
local requestMergeSummaryFunc = ensureRemote("RemoteFunction", "RequestMergeSummary") :: RemoteFunction
local requestMergeFunc = ensureRemote("RemoteFunction", "RequestMerge") :: RemoteFunction
local demolishBuildingFunc = ensureRemote("RemoteFunction", "DemolishBuilding") :: RemoteFunction
local moveBuildingFunc = ensureRemote("RemoteFunction", "MoveBuilding") :: RemoteFunction
local dismissWorkerFunc = ensureRemote("RemoteFunction", "DismissWorker") :: RemoteFunction
local dismissSoldierFunc = ensureRemote("RemoteFunction", "DismissSoldier") :: RemoteFunction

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
local PassiveIncomeService = require(script.Parent.Services.PassiveIncomeService)
local NavigationService = require(script.Parent.Services.NavigationService)
local WorldSessionService = require(script.Parent.Services.WorldSessionService)
local MergeService = require(script.Parent.Services.MergeService)
local EncounterService = require(script.Parent.Services.EncounterService)
local TradeService = require(script.Parent.Services.TradeService)
local ProductionService = require(script.Parent.Services.ProductionService)
local SocialService = require(script.Parent.Services.SocialService)
local TerritoryService = require(script.Parent.Services.TerritoryService)
local DuelService = require(script.Parent.Services.DuelService)
local WorldBossService = require(script.Parent.Services.WorldBossService)
local RunService = game:GetService("RunService")

PlotService.Init()
ResourceService.InitAllPlots()
ResourceService.InitSharedRegions()
CombatService.Init()
BuildingService.SetMergeCountProvider(PlayerStateService.GetMergeCount)
BuildingService.SetAgeProvider(PlayerStateService.GetAge)
BuildingService.SetHasContentProvider(RNGService.HasContent)
SkillService.SetMergeCountProvider(PlayerStateService.GetMergeCount)
SkillService.SetAgeProvider(PlayerStateService.GetAge)
SkillService.SetOnSkillUpgraded(function(p: Player)
	CombatService.RefreshSoldierStats(p)
end)
RNGService.SetMergeCountProvider(PlayerStateService.GetMergeCount)
RNGService.SetAgeProvider(PlayerStateService.GetAge)
ResourceService.SetAgeProvider(PlayerStateService.GetAge)
ResourceService.SetMergeCountProvider(PlayerStateService.GetMergeCount)
RNGService.SetCivGenProvider(PlayerStateService.GetCivGeneration)
RNGService.SetCivRunIdProvider(function(p: Player): string?
	local meta = PlayerStateService.GetActiveCivilizationMeta(p)
	return meta and meta.civilizationRunId or nil
end)
PlayerStateService.SetServerWorldRunId(WorldSessionService.GetServerWorldRunId())
ModifierService.SetPlayerLevelProvider(PlayerStateService.GetPlayerLevel)
PlayerStateService.SetOnPlayerLevelChanged(function(p: Player, _newLevel: number)
	-- Refresh King maxHp/damage on level up without ever healing HP (G6.0 Section 4)
	KingService.RefreshStats(p)
end)
UnitService.SetCivGenProvider(PlayerStateService.GetCivGeneration)
local function isCombatSessionValid(userId: number): boolean
	if userId > 0 then
		local p = Players:GetPlayerByUserId(userId)
		if not p then
			return false
		end
		return PlayerStateService.IsSessionActive(p)
			and PlayerStateService.IsInitialized(p)
			and not PlayerStateService.IsTransitionUnknown(p)
			and not EconomyService.IsLocked(p)
	end
	if not RunService:IsStudio() then
		return false
	end
	local mockRef: any = { UserId = userId }
	if PlayerStateService.IsTransitionUnknown(mockRef) or EconomyService.IsLocked(mockRef) then
		return false
	end
	local st = PlayerStateService.GetLoadStatus(mockRef)
	if st == "SessionLost" or st == "LockConflict" or st == "LoadFailed" or st == "NoFreePlot" or st == "InitFailed" then
		return false
	end
	if st ~= "Unloaded" then
		return PlayerStateService.IsSessionActive(mockRef) and PlayerStateService.IsInitialized(mockRef)
	end
	return EconomyService.HasWallet(userId)
end
CombatService.SetSessionValidator(isCombatSessionValid)
CombatService.SetCivRunIdProvider(function(p: Player): string?
	local meta = PlayerStateService.GetActiveCivilizationMeta(p)
	return meta and meta.civilizationRunId or nil
end)
UnitService.SetSessionValidator(isCombatSessionValid)
UnitService.SetCivRunIdProvider(function(p: Player): string?
	local meta = PlayerStateService.GetActiveCivilizationMeta(p)
	return meta and meta.civilizationRunId or nil
end)
CombatService.SetOnMobKilled(function(attackerPlayer: Player, _mobInfo: { id: string, defId: string }, attackerCtx: any?)
	-- G6.0 Section 4: ONLY active King kills grant permanent PlayerXP (soldiers/towers never generate unlimited passive XP)
	if attackerCtx and attackerCtx.kind == "King" then
		local xpAmt = (Config.PLAYER_LEVEL and Config.PLAYER_LEVEL.WORLD_KING_KILL_XP) or 15
		if xpAmt > 0 then
			PlayerStateService.AddPlayerXP(attackerPlayer, xpAmt, "WorldKingKill")
		end
	end
end)
KingService.SetSessionValidator(isCombatSessionValid)
KingService.SetCivRunIdProvider(function(p: Player): string?
	local meta = PlayerStateService.GetActiveCivilizationMeta(p)
	return meta and meta.civilizationRunId or nil
end)
EncounterService.SetSessionValidator(isCombatSessionValid)
ProductionService.SetSessionValidator(isCombatSessionValid)
ProductionService.SetAgeProvider(PlayerStateService.GetAge)
ProductionService.SetMergeCountProvider(PlayerStateService.GetMergeCount)
ProductionService.SetCivContextProvider(function(p: Player): (string?, number)
	local meta = PlayerStateService.GetActiveCivilizationMeta(p)
	return meta and meta.civilizationRunId or nil, PlayerStateService.GetCivGeneration(p)
end)
WorldSessionService.SetActiveEncounterChecker(EncounterService.HasActiveEncounter)
WorldSessionService.AddActiveActivityChecker(EncounterService.CheckTransitionBlock)
PlayerStateService.AddOnSaveSucceededListener(EncounterService.ReconcilePendingRewards)
SocialService.SetSessionValidator(isCombatSessionValid)
WorldSessionService.AddOnCivilizationChangedListener(SocialService.OnPlayerCivilizationChanged)
TerritoryService.Init()
TerritoryService.SetSessionValidator(isCombatSessionValid)
ModifierService.SetTerritoryBonusProvider(TerritoryService.GetPlayerTerritoryBonuses)
SocialService.SetTerritoryCountProvider(TerritoryService.GetControlledCount)
WorldSessionService.AddOnCivilizationChangedListener(TerritoryService.OnPlayerCivilizationChanged)
DuelService.SetSessionValidator(isCombatSessionValid)
DuelService.SetActiveEncounterChecker(EncounterService.HasActiveEncounter)
DuelService.SetShotVisualCallback(function(fromPos, toPos) towerShotEvent:FireAllClients(fromPos, toPos) end)
EncounterService.SetExtraActivityBlocker(DuelService.CheckTransitionBlock)
WorldSessionService.AddActiveActivityChecker(DuelService.CheckTransitionBlock)
WorldSessionService.AddOnCivilizationChangedListener(DuelService.OnPlayerCivilizationChanged)
SocialService.SetOnInviteAccepted(DuelService.CreateFromAcceptedInvite)
WorldBossService.Init()
WorldBossService.SetSessionValidator(isCombatSessionValid)
WorldBossService.SetShotVisualCallback(function(fromPos, toPos) towerShotEvent:FireAllClients(fromPos, toPos) end)
KingService.SetWorldBossCombatHooks({
	findNearestBoss = WorldBossService.FindNearestAliveBoss,
	damageBoss = WorldBossService.DamageBoss,
})
WorldSessionService.AddOnCivilizationChangedListener(WorldBossService.OnPlayerCivilizationChanged)
WorldSessionService.AddOnCivilizationChangedListener(TradeService.CleanupPlayer) -- G9.2-D F11: Clear old-civ trade dedup ring (stale expectedSourceCivId still rejected)
WorldSessionService.AddActiveActivityChecker(WorldBossService.CheckTransitionBlock)
PlayerStateService.AddOnSaveSucceededListener(WorldBossService.ReconcilePendingRewards)

-- G9.2-D F12: Lightweight per-player Remote rate-limit & finite-number helpers
local remoteRateLimits: { [number]: { [string]: number } } = {}

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function isFiniteVector3(v: any): boolean
	return typeof(v) == "Vector3" and isFiniteNumber(v.X) and isFiniteNumber(v.Y) and isFiniteNumber(v.Z)
end

local function checkRemoteRateLimit(player: Player, bucket: string, minInterval: number): boolean
	local uid = player.UserId
	local now = os.clock()
	local map = remoteRateLimits[uid]
	if not map then
		map = {}
		remoteRateLimits[uid] = map
	end
	local last = map[bucket]
	if last and (now - last) < minInterval then
		return false
	end
	map[bucket] = now
	return true
end

local function requireSession(player: Player): (boolean, string?)
	if not PlayerStateService.IsSessionActive(player) or not PlayerStateService.IsInitialized(player) then
		local status, err = PlayerStateService.GetLoadStatus(player)
		return false, err or ("Oturum hazır değil (" .. tostring(status) .. ")")
	end
	if PlayerStateService.IsTransitionUnknown(player) then
		return false, "Geçiş sonucu doğrulanıyor; lütfen yeniden bağlan"
	end
	if WorldSessionService.IsTransitionInProgress(player) then
		return false, "Dünya geçişi devam ediyor"
	end
	return true, nil
end

BuildingService.SetManagementHooks({
	getCivRunId = function(p: Player): string?
		local meta = PlayerStateService.GetActiveCivilizationMeta(p)
		return meta and meta.civilizationRunId or nil
	end,
	isSessionValid = requireSession,
	getPopulationUsed = UnitService.GetPopulationUsed,
	getSoldierCount = function(p: Player): number
		return #CombatService.GetLivingSoldiersForPlayer(p.UserId)
	end,
	hasActiveOrPendingProduction = ProductionService.HasActiveOrPendingJob,
	removeProductionJob = ProductionService.RemoveJobForBuilding,
	flushPassiveIncome = PassiveIncomeService.FlushNow,
	onCampDemolished = function(p: Player, campId: string)
		UnitService.UnassignWorkersFromCamp(p, campId)
		CombatService.RefreshCampGuards(p, campId)
	end,
	onDefenseDemolished = CombatService.ClearTowerState,
})

RNGService.SetSessionGuardProvider(function(player: Player): (boolean, string?)
	if PlayerStateService.IsTransitionUnknown(player) then
		return false, "Geçiş sonucu belirsiz; RNG işlemi kilitli"
	end
	if WorldSessionService.IsTransitionInProgress(player) then
		return false, "Dünya geçişi sırasında RNG işlemi yapılamaz"
	end
	if EconomyService.IsLocked(player) then
		return false, "Oturum kilitli; RNG işlemi yapılamaz"
	end
	return true, nil
end)

local function buildStatePayload(player: Player, offlineGain: any?)
	local loadStatus, loadErr = PlayerStateService.GetLoadStatus(player)
	local sessionActive = PlayerStateService.IsSessionActive(player)
	local myPlot = PlotService.GetPlotForPlayer(player)
	local workers, pending = UnitService.GetWorkersSummary(player)
	local age = PlayerStateService.GetAge(player)
	local ageDef = Config.AGES[age] or Config.AGES[1]
	local combat = CombatService.GetSummary(player)
	local kingSummary = KingService.GetSummary(player)
	local playerLv = PlayerStateService.GetPlayerLevel(player)
	local playerXp = PlayerStateService.GetPlayerXP(player)
	local nextLvXp = PlayerStateService.GetXpRequiredForNextLevel(playerLv)
	local lvBonusPct = math.round(ModifierService.GetPlayerLevelBonus(player) * 1000) / 10
	local campList = {}
	for _, c in ipairs(BuildingService.GetPlayerCamps(player)) do
		local def = Config.BUILDINGS[c.definitionId]
		local nearCount, nearRem = 0, 0
		if not c.pendingPlacement then
			nearCount, nearRem = ResourceService.GetRegionAreaStats(c.regionId, c.resourceType, c.worldPos, c.searchRadius)
		end
		local gSum = CombatService.GetCampGuardSummary(player, c.id)
		local nearbyTowers = if not c.pendingPlacement
			then BuildingService.GetNearbyOwnTowersCount(player, c.regionId, c.worldPos, 42)
			else 0
		local pauseReason: string? = nil
		if c.pendingPlacement then
			pauseReason = "Yerleşim bekleniyor"
		elseif not c.active then
			pauseReason = "Oyuncu tarafından durduruldu"
		elseif BuildingService.IsCampProductionBlockedByThreat(c) then
			pauseReason = if c.threatState == "Recovering" then "Toparlanıyor" else "Düşman tehdidi"
		end
		local cvDef = c.buildingVariantId and Config.RNG.BUILDING_VARIANTS and Config.RNG.BUILDING_VARIANTS[c.buildingVariantId]
		table.insert(campList, {
			id = c.id,
			definitionId = c.definitionId,
			buildingVariantId = c.buildingVariantId,
			variantName = if cvDef then (cvDef.displayName or cvDef.name) else nil,
			name = if cvDef and c.buildingVariantId ~= "StandardLumberCamp" and c.buildingVariantId ~= "StandardMiningCamp"
				then (cvDef.displayName or (def and def.name) or c.definitionId)
				else (def and def.name or c.definitionId),
			level = c.level,
			regionId = c.regionId,
			resourceType = c.resourceType,
			active = c.active,
			threatState = c.threatState or "Safe",
			productionBlockedByThreat = BuildingService.IsCampProductionBlockedByThreat(c),
			productionPauseReason = pauseReason,
			nearbyTowers = nearbyTowers,
			pendingPlacement = c.pendingPlacement == true,
			workerCount = UnitService.GetCampWorkerCount(player, c.id),
			workerCapacity = c.workerCapacity,
			guardCount = gSum.guardCount,
			guardCapacity = gSum.guardCapacity,
			autoDefenseActive = gSum.autoDefenseActive,
			guardStatusText = gSum.guardStatusText,
			nearbyNodes = nearCount,
			nearbyRemaining = nearRem,
			worldPos = c.worldPos,
		})
	end
	local defenseList = {}
	for _, d in ipairs(BuildingService.GetPlayerDefenses(player)) do
		local def = Config.BUILDINGS[d.definitionId]
		local tvDef = d.buildingVariantId and Config.RNG.BUILDING_VARIANTS and Config.RNG.BUILDING_VARIANTS[d.buildingVariantId]
		local tStats = ModifierService.GetTowerEffectiveStats(player, d.definitionId, d.buildingVariantId)
		table.insert(defenseList, {
			id = d.id,
			definitionId = d.definitionId,
			buildingVariantId = d.buildingVariantId,
			variantName = if tvDef then (tvDef.displayName or tvDef.name) else nil,
			name = if tvDef and d.buildingVariantId ~= "StandardArcherTower" and d.buildingVariantId ~= "StandardMageTower"
				then (tvDef.displayName or (def and def.name) or d.definitionId)
				else (def and def.name or d.definitionId),
			level = d.level,
			regionId = d.regionId,
			worldPos = d.worldPos,
			pendingPlacement = d.pendingPlacement == true,
			damage = tStats.damage,
			range = tStats.range,
			attackInterval = tStats.attackInterval,
			splashRadius = tStats.splashRadius,
			maxTargets = tStats.maxTargets,
		})
	end
	return {
		sessionBlocked = not sessionActive,
		loadStatus = loadStatus,
		sessionError = loadErr,
		resources = EconomyService.GetResources(player),
		passiveGold = PassiveIncomeService.GetRateSummary(player),
		buildingDetails = BuildingService.GetBuildingDetails(player),
		popUsed = UnitService.GetPopulationUsed(player),
		popCap = BuildingService.GetPopulationCapacity(player),
		age = age,
		ageName = ageDef.name,
		nextAge = PlayerStateService.EvaluateNextAge(player),
		workers = workers,
		camps = campList,
		defenses = defenseList,
		skills = SkillService.GetSummary(player),
		buildingCounts = {
			House = BuildingService.GetBuildingCount(player, "House"),
			HouseCap = BuildingService.GetBuildingLimit(player, "House") or 3,
			Barracks = BuildingService.GetBuildingCount(player, "Barracks"),
			BarracksCap = BuildingService.GetBuildingLimit(player, "Barracks") or 1,
			Stable = BuildingService.GetBuildingCount(player, "Stable"),
			StableCap = BuildingService.GetBuildingLimit(player, "Stable") or 1,
			ArcheryRange = BuildingService.GetBuildingCount(player, "ArcheryRange"),
			ArcheryRangeCap = BuildingService.GetBuildingLimit(player, "ArcheryRange") or 1,
			MageAcademy = BuildingService.GetBuildingCount(player, "MageAcademy"),
			MageAcademyCap = BuildingService.GetBuildingLimit(player, "MageAcademy") or 1,
			Market = BuildingService.GetBuildingCount(player, "Market"),
			MarketCap = BuildingService.GetBuildingLimit(player, "Market") or 1,
			IronSmelter = BuildingService.GetBuildingCount(player, "IronSmelter"),
			IronSmelterCap = BuildingService.GetBuildingLimit(player, "IronSmelter") or 2,
			ArcherTower = BuildingService.GetBuildingCount(player, "ArcherTower"),
			ArcherTowerCap = ModifierService.GetTowerCapacity(player, "ArcherTower"),
			MageTower = BuildingService.GetBuildingCount(player, "MageTower"),
			MageTowerCap = ModifierService.GetTowerCapacity(player, "MageTower"),
		},
		pendingRecruits = pending,
		hasBarracks = BuildingService.HasBuilding(player, "Barracks"),
		combat = combat,
		king = kingSummary,
		progression = {
			playerLevel = playerLv,
			playerXP = playerXp,
			nextLevelXP = nextLvXp,
			maxLevel = (Config.PLAYER_LEVEL and Config.PLAYER_LEVEL.MAX_LEVEL) or 50,
			levelBonusPct = lvBonusPct,
			highestTowerFloor = PlayerStateService.GetHighestTowerFloor(player),
		},
		rng = RNGService.GetSummary(player),
		persistentProfile = PlayerStateService.GetPersistentProfile(player),
		worldSession = WorldSessionService.GetSummary(player),
		merge = MergeService.GetSummary(player),
		encounter = EncounterService.GetSummary(player),
		trade = TradeService.GetSummary(player),
		production = ProductionService.GetSummary(player),
		social = SocialService.GetSummary(player),
		territories = TerritoryService.GetSummary(player),
		duel = DuelService.GetSummary(player),
		worldBoss = WorldBossService.GetSummary(player),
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
	if typeof(player) == "Instance" and player:IsA("Player") then
		stateUpdatedEvent:FireClient(player, buildStatePayload(player, offlineGain))
	end
	broadcastLeaderboard()
end

UnitService.Start(function(player)
	pushState(player, nil)
end)
CombatService.Start(
	function(player) pushState(player, nil) end,
	function(userId, dmg, sourceCtx) KingService.DamageKing(userId, dmg, sourceCtx) end,
	function(userId) return KingService.GetWorldPosition(userId) end,
	function(fromPos, toPos) towerShotEvent:FireAllClients(fromPos, toPos) end
)
KingService.Start(function(player)
	pushState(player, nil)
end)
EncounterService.Start(function(player)
	pushState(player, nil)
end)
PassiveIncomeService.Start(function(player)
	pushState(player, nil)
end)
ProductionService.Start(function(player)
	pushState(player, nil)
end)
SocialService.SetPvPAllowedProvider(DuelService.IsPvPAllowed)
SocialService.SetModeAllowedProvider(DuelService.IsModeAllowed)
SocialService.SetOnSocialUpdated(function(userId: number)
	local p = Players:GetPlayerByUserId(userId)
	if p then
		pushState(p, nil)
	end
end)
SocialService.Start()
TerritoryService.Start(function(player)
	pushState(player, nil)
end)
DuelService.Start(function(player)
	pushState(player, nil)
end)
WorldBossService.Start(function(player)
	pushState(player, nil)
end)

local playerInitStarted: { [number]: boolean } = {}

PlayerStateService.SetOnSessionLost(function(player: Player, reason: string)
	-- G9.2-C F08: Freeze & invalidate ALL 10 gameplay/social/economy systems for THIS player only (never freezes other players)
	EncounterService.CleanupPlayer(player)
	DuelService.CleanupPlayer(player)
	WorldBossService.OnPlayerCivilizationChanged(player)
	WorldBossService.CleanupPlayer(player)
	TerritoryService.CleanupPlayer(player)
	SocialService.CleanupPlayer(player)
	TradeService.CleanupPlayer(player)
	ProductionService.SetPlayerFrozen(player, true)
	ProductionService.CleanupPlayer(player)
	UnitService.SetPlayerFrozen(player, true)
	CombatService.SetPlayerFrozen(player, true)
	KingService.SetPlayerFrozen(player, true)
	EconomyService.LockPlayer(player)
	PassiveIncomeService.CleanupPlayer(player)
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

local function cleanupAllPlayerServices(player: Player)
	EncounterService.CleanupPlayer(player)
	DuelService.CleanupPlayer(player)
	WorldBossService.CleanupPlayer(player)
	TerritoryService.CleanupPlayer(player)
	SocialService.CleanupPlayer(player)
	TradeService.CleanupPlayer(player)
	ProductionService.CleanupPlayer(player)
	WorldSessionService.CleanupPlayer(player)
	PassiveIncomeService.CleanupPlayer(player)
	KingService.CleanupPlayer(player)
	RNGService.CleanupPlayer(player)
	SkillService.CleanupPlayer(player)
	CombatService.CleanupPlayer(player)
	UnitService.CleanupPlayer(player)
	BuildingService.CleanupPlayer(player)
	EconomyService.CleanupPlayer(player)
	PlotService.ReleasePlot(player)
	PlayerStateService.CleanupPlayer(player)
	remoteRateLimits[player.UserId] = nil
end

local function onPlayerAdded(player: Player)
	local userId = player.UserId
	if playerInitStarted[userId] then
		return
	end
	playerInitStarted[userId] = true

	-- P1.1: Load & claim DataStore session lock BEFORE starting gameplay session
	local loadStatus, savedData, offlineGain, loadErr = PlayerStateService.LoadPlayer(player)
	if player.Parent ~= Players then
		if loadStatus == "Loaded" or loadStatus == "NewPlayer" then
			PlayerStateService.ReleaseSessionLockOnly(player)
		end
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
		-- P2.1: Never overwrite existing save with empty snapshot when no plot is free; release lock only
		warn("[IdleKingdoms] No free plot available for player:", player.Name)
		local relOk, relErr = PlayerStateService.ReleaseSessionLockOnly(player)
		if not relOk then
			warn("[IdleKingdoms] Lock release after NoFreePlot failed:", player.Name, relErr)
		end
		local noPlotMsg = "Sunucuda boş köy alanı (plot) kalmadı. Lütfen biraz sonra tekrar bağlan."
		if typeof(player) == "Instance" and player:IsA("Player") then
			stateUpdatedEvent:FireClient(player, {
				sessionBlocked = true,
				loadStatus = "NoFreePlot",
				sessionError = noPlotMsg,
				resources = { Wood = 0, Stone = 0, Food = 0, Gold = 0 },
			})
		end
		cleanupAllPlayerServices(player)
		playerInitStarted[userId] = nil
		if not RunService:IsStudio() and typeof(player) == "Instance" and player:IsA("Player") then
			task.delay(3, function()
				if player.Parent == Players then
					player:Kick(noPlotMsg)
				end
			end)
		end
		return
	end

	local savedCiv = savedData and savedData.activeCivilization or nil
	local savedProfile = savedData and savedData.persistentProfile or nil
	local initOk, initErr = pcall(function()
		EconomyService.InitPlayer(player, savedCiv and savedCiv.resources or nil)
		if offlineGain and (offlineGain.Wood > 0 or offlineGain.Stone > 0 or offlineGain.Food > 0) then
			EconomyService.AddResources(player, offlineGain.Wood, offlineGain.Stone, offlineGain.Food)
		end

		SkillService.InitPlayer(player, savedCiv and savedCiv.civilizationSkills or nil)
		BuildingService.InitPlayer(player, savedCiv and savedCiv.buildings or nil)
		BuildingService.InitCamps(player, savedCiv and savedCiv.camps or nil)
		BuildingService.InitDefenses(player, savedCiv and savedCiv.defenses or nil)
		PassiveIncomeService.InitPlayer(player, savedCiv and savedCiv.passiveIncome or nil)
		ProductionService.InitPlayer(player, savedCiv and savedCiv.productionJobs or nil)
		UnitService.InitPlayer(player, savedCiv and savedCiv.workers or nil)
		CombatService.InitPlayer(player, savedCiv and savedCiv.combat or nil)
		RNGService.InitPlayer(player, savedProfile and savedProfile.rng or nil)
		KingService.InitPlayer(player)
		KingService.RefreshStats(player)
		PlotService.ApplyKeepAgeVisual(plotData.plotId, PlayerStateService.GetAge(player))
	end)

	if not initOk then
		-- P2.1: Clean up all partial service records and release lock without overwriting saved data
		warn("[IdleKingdoms] Player init failed for", player.Name, initErr)
		PlayerStateService.ReleaseSessionLockOnly(player)
		cleanupAllPlayerServices(player)
		playerInitStarted[userId] = nil
		if typeof(player) == "Instance" and player:IsA("Player") then
			stateUpdatedEvent:FireClient(player, {
				sessionBlocked = true,
				loadStatus = "InitFailed",
				sessionError = "Oturum başlatılamadı. Lütfen tekrar bağlan.",
				resources = { Wood = 0, Stone = 0, Food = 0, Gold = 0 },
			})
		end
		return
	end

	PlayerStateService.MarkInitialized(player)

	local updatedPlot = PlotService.GetPlotForPlayer(player)
	plotAssignedEvent:FireClient(player, updatedPlot)
	pushState(player, offlineGain)
end

local lastCommandAt: { [number]: number } = {}

local function onPlayerRemoving(player: Player)
	local userId = player.UserId
	lastCommandAt[userId] = nil
	if PlayerStateService.IsSessionActive(player) then
		if WorldSessionService.IsTransitionInProgress(player) or PlayerStateService.IsTransitionUnknown(player) then
			-- W6.3 / M1-T20: Never overwrite a potentially committed transition during exit; release lock only if safe
			PlayerStateService.ReleaseSessionLockOnly(player)
		elseif PlayerStateService.IsInitialized(player) then
			local ok, err = PlayerStateService.SavePlayer(player, true)
			if not ok then
				warn("[IdleKingdoms] Final exit save failed for", player.Name, err)
			end
		else
			PlayerStateService.ReleaseSessionLockOnly(player)
		end
	end
	cleanupAllPlayerServices(player)
	playerInitStarted[userId] = nil
	broadcastLeaderboard()
end

game:BindToClose(function()
	for _, player in ipairs(Players:GetPlayers()) do
		if PlayerStateService.IsSessionActive(player) then
			if WorldSessionService.IsTransitionInProgress(player) or PlayerStateService.IsTransitionUnknown(player) then
				PlayerStateService.ReleaseSessionLockOnly(player)
			elseif PlayerStateService.IsInitialized(player) then
				local ok, err = PlayerStateService.SavePlayer(player, true)
				if not ok then
					warn("[IdleKingdoms] BindToClose save failed for", player.Name, err)
				end
			else
				PlayerStateService.ReleaseSessionLockOnly(player)
			end
		end
	end
end)

-- Periodic autosave every 120s (DataStore budget friendly; skipped during active/unknown transitions — W6.3)
task.spawn(function()
	while true do
		task.wait(120)
		for _, player in ipairs(Players:GetPlayers()) do
			if not WorldSessionService.IsTransitionInProgress(player) and not PlayerStateService.IsTransitionUnknown(player) then
				PlayerStateService.SavePlayer(player, false)
			end
		end
	end
end)

requestWorldSessionFunc.OnServerInvoke = function(player: Player, targetUserId: any?)
	-- Cross-player protection (W6-T19): never allow querying another player's session/world data
	if targetUserId ~= nil and targetUserId ~= player.UserId then
		return { ok = false, reason = "Başka oyuncunun dünya oturumu sorgulanamaz" }
	end
	local sOk, sErr = requireSession(player)
	if not sOk then
		return { ok = false, reason = sErr }
	end
	return { ok = true, worldSession = WorldSessionService.GetSummary(player) }
end

requestNewWorldFunc.OnServerInvoke = function(player: Player, transitionId: any, confirmed: any, targetUserId: any?)
	-- Cross-player protection (W6-T19): never allow resetting another player's civilization
	if targetUserId ~= nil and targetUserId ~= player.UserId then
		return { ok = false, reason = "Başka oyuncunun medeniyeti üzerinde işlem yapılamaz" }
	end
	local sOk, sErr = requireSession(player)
	if not sOk then
		return { ok = false, reason = sErr }
	end
	local ok, reason, info = WorldSessionService.RequestNewWorld(player, transitionId, confirmed, "NewWorld")
	local st = buildStatePayload(player, nil)
	if ok then
		local updatedPlot = PlotService.GetPlotForPlayer(player)
		if updatedPlot and typeof(player) == "Instance" and player:IsA("Player") then
			plotAssignedEvent:FireClient(player, updatedPlot)
		end
		if typeof(player) == "Instance" and player:IsA("Player") then
			stateUpdatedEvent:FireClient(player, st)
		end
		broadcastLeaderboard()
	end
	return { ok = ok, reason = reason, info = info, state = st }
end

requestMergeSummaryFunc.OnServerInvoke = function(player: Player, targetUserId: any?)
	if targetUserId ~= nil and targetUserId ~= player.UserId then
		return { ok = false, reason = "Başka oyuncunun Merge durumu sorgulanamaz" }
	end
	local sOk, sErr = requireSession(player)
	if not sOk then
		return { ok = false, reason = sErr }
	end
	return { ok = true, merge = MergeService.GetSummary(player) }
end

requestMergeFunc.OnServerInvoke = function(player: Player, transitionId: any, confirmed: any, expectedSourceCivId: any?, targetUserId: any?)
	if targetUserId ~= nil and targetUserId ~= player.UserId then
		return { ok = false, reason = "Başka oyuncunun medeniyetinde Merge yapılamaz" }
	end
	local sOk, sErr = requireSession(player)
	if not sOk then
		return { ok = false, reason = sErr }
	end
	local ok, reason, info = MergeService.RequestMerge(player, transitionId, confirmed, expectedSourceCivId)
	local st = buildStatePayload(player, nil)
	if ok then
		local updatedPlot = PlotService.GetPlotForPlayer(player)
		if updatedPlot and typeof(player) == "Instance" and player:IsA("Player") then
			plotAssignedEvent:FireClient(player, updatedPlot)
		end
		if typeof(player) == "Instance" and player:IsA("Player") then
			stateUpdatedEvent:FireClient(player, st)
		end
		broadcastLeaderboard()
	end
	return { ok = ok, reason = reason, info = info, state = st }
end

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

placeBuildingFunc.OnServerInvoke = function(player: Player, definitionId: any, gx: any, gz: any, variantId: any?)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	if not isFiniteNumber(gx) or not isFiniteNumber(gz) then
		return { ok = false, reason = "Geçersiz ızgara koordinatı" }
	end
	PassiveIncomeService.FlushNow(player)
	local ok, reason = BuildingService.TryPlaceBuilding(player, definitionId, gx, gz, variantId)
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

recruitWorkerFunc.OnServerInvoke = function(player: Player, variantId: any?)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason = UnitService.RecruitWorker(player, variantId)
	local state = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, state)
	end
	return { ok = ok, reason = reason, state = state }
end

dismissWorkerFunc.OnServerInvoke = function(player: Player, workerId: any, requestId: any, expectedSourceCivId: any?)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	if not checkRemoteRateLimit(player, "DismissWorker", 0.15) then
		return { ok = false, reason = "Çok hızlı işçi terhis isteği" }
	end
	local ok, reason, info = UnitService.DismissWorker(player, workerId, requestId, expectedSourceCivId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
		broadcastLeaderboard()
	end
	return { ok = ok, reason = reason, info = info, state = st }
end

dismissSoldierFunc.OnServerInvoke = function(player: Player, soldierId: any, requestId: any, expectedSourceCivId: any?)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	if not checkRemoteRateLimit(player, "DismissSoldier", 0.15) then
		return { ok = false, reason = "Çok hızlı asker terhis isteği" }
	end
	local ok, reason, info = CombatService.DismissSoldier(player, soldierId, requestId, expectedSourceCivId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
		broadcastLeaderboard()
	end
	return { ok = ok, reason = reason, info = info, state = st }
end

advanceAgeFunc.OnServerInvoke = function(player: Player, expectedCurrentAge: any?, expectedSourceCivId: any?)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason = PlayerStateService.TryAdvanceAge(player, expectedCurrentAge, expectedSourceCivId)
	local state = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, state)
	end
	return { ok = ok, reason = reason, state = state }
end

trainSoldierFunc.OnServerInvoke = function(player: Player, unitType: any, variantId: any?)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason = CombatService.TrainSoldier(player, unitType, variantId)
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
	PassiveIncomeService.FlushNow(player)
	local ok, reason = BuildingService.TryUpgradeBuilding(player, buildingId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
		broadcastLeaderboard()
	end
	return { ok = ok, reason = reason, state = st }
end

demolishBuildingFunc.OnServerInvoke = function(player: Player, targetId: any, confirmed: any, requestId: any, expectedSourceCivId: any?)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	if not checkRemoteRateLimit(player, "DemolishBuilding", 0.15) then
		return { ok = false, reason = "Çok hızlı yıkım isteği" }
	end
	local ok, reason, info = BuildingService.TryDemolishBuilding(player, targetId, confirmed, requestId, expectedSourceCivId)
	local st = buildStatePayload(player, nil)
	if ok then
		local updatedPlot = PlotService.GetPlotForPlayer(player)
		if updatedPlot and typeof(player) == "Instance" and player:IsA("Player") then
			plotAssignedEvent:FireClient(player, updatedPlot)
		end
		stateUpdatedEvent:FireClient(player, st)
		broadcastLeaderboard()
	end
	return { ok = ok, reason = reason, info = info, state = st }
end

moveBuildingFunc.OnServerInvoke = function(player: Player, buildingId: any, newGx: any, newGz: any, expectedSourceCivId: any?)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	if not checkRemoteRateLimit(player, "MoveBuilding", 0.15) then
		return { ok = false, reason = "Çok hızlı taşıma isteği" }
	end
	if not isFiniteNumber(newGx) or not isFiniteNumber(newGz) then
		return { ok = false, reason = "Geçersiz hedef ızgara koordinatı" }
	end
	local ok, reason, info = BuildingService.TryMoveBuilding(player, buildingId, newGx, newGz, expectedSourceCivId)
	local st = buildStatePayload(player, nil)
	if ok then
		local updatedPlot = PlotService.GetPlotForPlayer(player)
		if updatedPlot and typeof(player) == "Instance" and player:IsA("Player") then
			plotAssignedEvent:FireClient(player, updatedPlot)
		end
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, info = info, state = st }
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

rollKeepVariantFunc.OnServerInvoke = function(player: Player, requestId: any, expectedSourceCivId: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason, rollResult = RNGService.RollKeepVariant(player, requestId, expectedSourceCivId, true)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, roll = rollResult, state = st }
end

rollTableFunc.OnServerInvoke = function(player: Player, tableId: any, requestId: any, expectedSourceCivId: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	if not checkRemoteRateLimit(player, "RollTable", 0.1) then
		return { ok = false, reason = "Çok hızlı RNG isteği" }
	end
	-- Never accept or forward any client-supplied RNG function, cost, or result (G5.2.1)
	local ok, reason, rollResult = RNGService.RollTable(player, tableId, requestId, expectedSourceCivId, nil, true)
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

equipKingFunc.OnServerInvoke = function(player: Player, kingId: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	if not checkRemoteRateLimit(player, "EquipKing", 0.15) then
		return { ok = false, reason = "Çok hızlı kral değiştirme isteği" }
	end
	if EncounterService.HasActiveEncounter(player) or DuelService.HasActiveDuel(player) then
		return { ok = false, reason = "Aktif karşılaşma veya düello sırasında kral değiştirilemez" }
	end
	if not KingService.IsKingInSafeVillage(player) then
		return { ok = false, reason = "Kral yalnızca güvenli köy alanında değiştirilebilir" }
	end
	-- G5.1 Section 14 / G5-T14: Flush passive Gold at old rate BEFORE swapping King (e.g. MerchantKing)
	PassiveIncomeService.FlushNow(player)
	local ok, reason = RNGService.EquipKing(player, kingId)
	if ok then
		KingService.RefreshStats(player)
		CombatService.RefreshSoldierStats(player)
	end
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, state = st }
end

unlockVariantWithShardsFunc.OnServerInvoke = function(player: Player, variantId: any, requestId: any, expectedSourceCivId: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason = RNGService.UnlockWithShards(player, variantId, requestId, expectedSourceCivId, true)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, state = st }
end

rollEquipmentFunc.OnServerInvoke = function(player: Player, requestId: any, expectedSourceCivId: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason, rollResult = RNGService.RollTable(player, "EquipmentBanner", requestId, expectedSourceCivId, nil, true)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, roll = rollResult, state = st }
end

equipItemFunc.OnServerInvoke = function(player: Player, slot: any, contentId: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	if not checkRemoteRateLimit(player, "EquipItem", 0.15) then
		return { ok = false, reason = "Çok hızlı ekipman değiştirme isteği" }
	end
	if type(slot) ~= "string" or type(contentId) ~= "string" or #contentId == 0 or #contentId > 64 then
		return { ok = false, reason = "Geçersiz ekipman parametresi" }
	end
	if EncounterService.HasActiveEncounter(player) or DuelService.HasActiveDuel(player) then
		return { ok = false, reason = "Aktif karşılaşma veya düello sırasında ekipman değiştirilemez" }
	end
	if not KingService.IsKingInSafeVillage(player) then
		return { ok = false, reason = "Ekipman yalnızca güvenli köy alanında değiştirilebilir" }
	end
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
	-- G9.2-D F12: Full session/init/unknown/lock, finite-number & rate-limit validation on KingMoveInput
	local sOk = requireSession(player)
	if not sOk or EconomyService.IsLocked(player) then return end
	if not isFiniteNumber(dirX) or not isFiniteNumber(dirZ) then return end
	if not checkRemoteRateLimit(player, "KingMoveInput", 0.03) then return end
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

kingUseAbilityFunc.OnServerInvoke = function(player: Player, abilityId: any, dirX: any?, dirZ: any?)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	if (dirX ~= nil and not isFiniteNumber(dirX)) or (dirZ ~= nil and not isFiniteNumber(dirZ)) then
		return { ok = false, reason = "Geçersiz yön parametresi" }
	end
	local ok, reason, info = KingService.UseAbility(player, abilityId, dirX, dirZ)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, info = info, state = st }
end

startEncounterFunc.OnServerInvoke = function(player: Player, encounterId: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason, encSummary = EncounterService.StartEncounter(player, encounterId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, encounter = encSummary, state = st }
end

advanceEncounterStageFunc.OnServerInvoke = function(player: Player)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason, encSummary = EncounterService.AdvanceStage(player)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, encounter = encSummary, state = st }
end

leaveEncounterFunc.OnServerInvoke = function(player: Player)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason, encSummary = EncounterService.LeaveEncounter(player)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, encounter = encSummary, state = st }
end

requestEncounterStateFunc.OnServerInvoke = function(player: Player)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	return { ok = true, encounter = EncounterService.GetSummary(player) }
end

executeTradeFunc.OnServerInvoke = function(player: Player, action: any, resourceId: any, bundleCount: any, requestId: any, expectedSourceCivId: any?)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	if not checkRemoteRateLimit(player, "ExecuteTrade", 0.1) then
		return { ok = false, reason = "Çok hızlı ticaret isteği" }
	end
	local ok, reason, info = TradeService.ExecuteTrade(player, action, resourceId, bundleCount, requestId, expectedSourceCivId, true)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, trade = info, state = st }
end

startProductionJobFunc.OnServerInvoke = function(player: Player, buildingId: any, recipeId: any?)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason, info = ProductionService.StartJob(player, buildingId, recipeId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, production = info, state = st }
end

pauseProductionJobFunc.OnServerInvoke = function(player: Player, buildingId: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason, info = ProductionService.PauseJob(player, buildingId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, production = info, state = st }
end

resumeProductionJobFunc.OnServerInvoke = function(player: Player, buildingId: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason, info = ProductionService.ResumeJob(player, buildingId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, production = info, state = st }
end

requestSocialSummaryFunc.OnServerInvoke = function(player: Player, sortCategory: any?)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	return { ok = true, social = SocialService.GetSummary(player, sortCategory) }
end

sendDuelInviteFunc.OnServerInvoke = function(player: Player, targetUserId: any, gameMode: any?)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason, inv = SocialService.SendDuelInvite(player, targetUserId, gameMode)
	local st = buildStatePayload(player, nil)
	return { ok = ok, reason = reason, invite = inv, state = st }
end

respondDuelInviteFunc.OnServerInvoke = function(player: Player, action: any, inviteId: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason, info = false, "Geçersiz davet işlemi", nil
	if action == "Accept" then
		ok, reason, info = SocialService.AcceptDuelInvite(player, inviteId)
	elseif action == "Decline" then
		ok, reason = SocialService.DeclineDuelInvite(player, inviteId)
	elseif action == "Cancel" then
		ok, reason = SocialService.CancelDuelInvite(player, inviteId)
	end
	local st = buildStatePayload(player, nil)
	return { ok = ok, reason = reason, info = info, state = st }
end

requestTerritoriesFunc.OnServerInvoke = function(player: Player)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	return { ok = true, territories = TerritoryService.GetSummary(player) }
end

sendSoldiersToTerritoryFunc.OnServerInvoke = function(player: Player, territoryId: any, soldierIds: any?)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason, count = TerritoryService.SendSoldiersToTerritory(player, territoryId, soldierIds)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, count = count, state = st }
end

assignTerritoryGuardFunc.OnServerInvoke = function(player: Player, territoryId: any, soldierId: any?)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason = TerritoryService.AssignGuardToTerritory(player, territoryId, soldierId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, state = st }
end

recallTerritoryGuardsFunc.OnServerInvoke = function(player: Player, territoryId: any, soldierId: any?)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason = TerritoryService.RecallGuardsFromTerritory(player, territoryId, soldierId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, state = st }
end

selectDuelArmyFunc.OnServerInvoke = function(player: Player, duelRunId: any, soldierIds: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason, duelSummary = DuelService.SelectDuelArmy(player, duelRunId, soldierIds)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, duel = duelSummary, state = st }
end

forfeitDuelFunc.OnServerInvoke = function(player: Player, duelRunId: any?)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason = DuelService.ForfeitDuel(player, duelRunId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, state = st }
end

issueDuelCommandFunc.OnServerInvoke = function(player: Player, duelRunId: any, unitId: any, commandType: any, payload: any?)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason = DuelService.IssueDuelUnitCommand(player, duelRunId, unitId, commandType, payload)
	return { ok = ok, reason = reason }
end

requestWorldBossFunc.OnServerInvoke = function(player: Player)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	return { ok = true, worldBoss = WorldBossService.GetSummary(player) }
end

sendSoldiersToWorldBossFunc.OnServerInvoke = function(player: Player, bossId: any?, soldierIds: any?)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason, count = WorldBossService.SendSoldiersToBoss(player, bossId, soldierIds)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, count = count, state = st }
end

placeWorldCampFunc.OnServerInvoke = function(player: Player, definitionId: any, worldPos: any, variantId: any?)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	if not isFiniteVector3(worldPos) then
		return { ok = false, reason = "Geçersiz kamp konumu" }
	end
	local ok, reason, camp = BuildingService.TryPlaceWorldCamp(player, definitionId, worldPos, variantId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, campId = camp and camp.id or nil, state = st }
end

relocatePendingCampFunc.OnServerInvoke = function(player: Player, campId: any, worldPos: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	if not isFiniteVector3(worldPos) then
		return { ok = false, reason = "Geçersiz kamp konumu" }
	end
	local ok, reason, camp = BuildingService.TryRelocatePendingCamp(player, campId, worldPos)
	if ok and camp then
		UnitService.RefreshCampDropoff(player, camp.id, camp.dropoffPos)
		CombatService.RefreshCampGuards(player, camp.id)
	end
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, campId = camp and camp.id or nil, state = st }
end

placeDefenseFunc.OnServerInvoke = function(player: Player, definitionId: any, worldPos: any, variantId: any?)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	if not isFiniteVector3(worldPos) then
		return { ok = false, reason = "Geçersiz savunma konumu" }
	end
	local ok, reason, rec = BuildingService.TryPlaceDefenseStructure(player, definitionId, worldPos, variantId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, defenseId = rec and rec.id or nil, state = st }
end

relocatePendingDefenseFunc.OnServerInvoke = function(player: Player, defenseId: any, worldPos: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	if not isFiniteVector3(worldPos) then
		return { ok = false, reason = "Geçersiz savunma konumu" }
	end
	local ok, reason, rec = BuildingService.TryRelocatePendingDefense(player, defenseId, worldPos)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, defenseId = rec and rec.id or nil, state = st }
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

campAdjustGuardFunc.OnServerInvoke = function(player: Player, campId: any, delta: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr } end
	local ok, reason = CombatService.CampAdjustGuard(player, campId, delta)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, state = st }
end

assignGuardsToCampFunc.OnServerInvoke = function(player: Player, soldierIds: any, campId: any)
	local sOk, sErr = requireSession(player)
	if not sOk then return { ok = false, reason = sErr, applied = 0 } end
	local ok, reason, applied = CombatService.AssignSoldiersToCamp(player, soldierIds, campId)
	local st = buildStatePayload(player, nil)
	if ok then
		stateUpdatedEvent:FireClient(player, st)
	end
	return { ok = ok, reason = reason, applied = applied, state = st }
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
	PassiveIncomeService.FlushNow(player)
	local ok, reason, newLevel = SkillService.TryUpgrade(player, skillId)
	if ok then
		-- M2.2 Section 16: Refresh living soldiers safely when Military skills (e.g. ArcheryDamage) upgrade — never heals or stacks!
		CombatService.RefreshSoldierStats(player)
	end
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
if RunService:IsStudio() then
	local StudioTestSuite = require(script.Parent.Services.StudioTestSuite)
	local hook = Instance.new("BindableFunction")
	hook.Name = "StudioTestHook"
	hook.OnInvoke = function(action: string, ...: any)
		local args = { ... }
		local extRes, handled = StudioTestSuite.Run(action, args, {
			requireSession = requireSession,
			pushState = pushState,
			cleanupAllPlayerServices = cleanupAllPlayerServices,
		})
		if handled then
			return extRes
		end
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
			PlayerStateService.MarkInitialized(mockA)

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
			local civ2 = data2 and data2.activeCivilization or data2
			local reloadedWoodLv = civ2 and civ2.civilizationSkills and civ2.civilizationSkills.WoodGatherSpeed or -1
			local reloadedHouseLv = civ2 and civ2.civilizationSkills and civ2.civilizationSkills.HouseCapacity or -1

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
			EconomyService.InitPlayer(mockA, civ2 and civ2.resources or nil)
			SkillService.InitPlayer(mockA, data2 and data2.civilizationSkills or nil)
			BuildingService.InitPlayer(mockA, data2 and data2.buildings or nil)
			UnitService.InitPlayer(mockA, data2 and data2.workers or nil)
			CombatService.InitPlayer(mockA, data2 and data2.combat or nil)
			RNGService.InitPlayer(mockA, data2 and data2.rng or nil)
			PlayerStateService.MarkInitialized(mockA)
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
		elseif action == "RunP2VerifySuite" then
			local out = {}
			local function makeMock(uid, name)
				return { UserId = uid, Name = name, DisplayName = name } :: any
			end
			local function cleanupMock(mp)
				PassiveIncomeService.CleanupPlayer(mp)
				RNGService.CleanupPlayer(mp)
				CombatService.CleanupPlayer(mp)
				UnitService.CleanupPlayer(mp)
				BuildingService.CleanupPlayer(mp)
				SkillService.CleanupPlayer(mp)
				EconomyService.CleanupPlayer(mp)
				PlotService.ReleasePlot(mp)
				PlayerStateService.CleanupPlayer(mp)
			end
			local function initFreshMock(mp, savedRes)
				PlotService.AssignPlot(mp)
				EconomyService.InitPlayer(mp, savedRes)
				SkillService.InitPlayer(mp, nil)
				BuildingService.InitPlayer(mp, nil)
				BuildingService.InitCamps(mp, nil)
				PassiveIncomeService.InitPlayer(mp, nil)
				RNGService.InitPlayer(mp, nil)
				KingService.InitPlayer(mp)
			end

			-- P2-T01: New player starts with 0 Gold
			local m1 = makeMock(-992001, "P2Mock1")
			initFreshMock(m1, nil)
			out.T01_newPlayerGold0 = (EconomyService.GetResources(m1).Gold == 0)

			-- P2-T03 & P2-T10: Without Taxation, House produces 0 Gold and TaxEfficiency is blocked
			local rateNoTax = PassiveIncomeService.GetRateSummary(m1).ratePerMin
			local gainedNoTax = PassiveIncomeService.StepPlayer(m1, 60)
			local effBeforeTaxOk, effBeforeTaxReason = SkillService.TryUpgrade(m1, "TaxEfficiency")
			out.T03_noTaxZeroGold = (rateNoTax == 0 and gainedNoTax == 0 and EconomyService.GetResources(m1).Gold == 0)
			out.T10_effBeforeTaxRejected = (not effBeforeTaxOk)
			out.T10_reason = effBeforeTaxReason

			-- P2-T04: Taxation unlocks with 60 Wood + 40 Stone (0 Gold required)
			EconomyService.AddResources(m1, 0, 20, 0, 0) -- Now 60W, 40S, 40F, 0G
			local beforeTax = EconomyService.GetResources(m1)
			local taxOk = SkillService.TryUpgrade(m1, "Taxation")
			local afterTax = EconomyService.GetResources(m1)
			out.T04_taxUnlockOk = taxOk
			out.T04_costExact = (beforeTax.Wood - afterTax.Wood == 60 and beforeTax.Stone - afterTax.Stone == 40 and afterTax.Gold == 0)

			-- P2-T05: 1 x Lv.1 House = 5 Gold in 60s
			local g5 = PassiveIncomeService.StepPlayer(m1, 60)
			out.T05_oneLv1_60s = g5

			-- P2-T11 & P2-T12: Insufficient Gold rejects TaxEfficiency + atomic multi-currency validation & invalid inputs
			local effNoGoldOk = SkillService.TryUpgrade(m1, "TaxEfficiency")
			local beforeAtomic = EconomyService.GetResources(m1)
			local atomicFail = EconomyService.TrySpend(m1, { Wood = 10, Stone = 5, Gold = 99999 })
			local negSpend = EconomyService.TrySpend(m1, { Gold = -5 })
			local nanSpend = EconomyService.TrySpend(m1, { Gold = 0 / 0 })
			local infSpend = EconomyService.TrySpend(m1, { Gold = math.huge })
			local badCurr = EconomyService.TrySpend(m1, { Diamonds = 1 })
			local badAdd = EconomyService.AddResources(m1, 0, 0, 0, -10)
			local dup1 = EconomyService.TryGrantRewardOnce(m1, "P2_TEST_REWARD", { Gold = 1 })
			local dup2 = EconomyService.TryGrantRewardOnce(m1, "P2_TEST_REWARD", { Gold = 1 })
			-- Undo the +1 test reward so balances stay exact
			EconomyService.TrySpend(m1, { Gold = 1 })
			local afterAtomic = EconomyService.GetResources(m1)
			out.T11_effInsufficientGoldRejected = (not effNoGoldOk)
			out.T12_atomicAndValidationOk = (
				not atomicFail and not negSpend and not nanSpend and not infSpend and not badCurr and not badAdd
				and dup1 and not dup2
				and beforeAtomic.Wood == afterAtomic.Wood
				and beforeAtomic.Stone == afterAtomic.Stone
				and beforeAtomic.Food == afterAtomic.Food
				and beforeAtomic.Gold == afterAtomic.Gold
			)

			-- P2-T07 & P2-T08: 1 x Lv.2 House = 10 Gold/60s, 1 x Lv.3 House = 15 Gold/60s
			EconomyService.AddResources(m1, 1000, 1000, 0, 0)
			local h1Id = BuildingService.GetVillageBuildings(m1)[1].id
			local up2Ok = BuildingService.TryUpgradeBuilding(m1, h1Id)
			local gLv2 = PassiveIncomeService.StepPlayer(m1, 60)
			local up3Ok = BuildingService.TryUpgradeBuilding(m1, h1Id)
			local up4Rejected = not BuildingService.TryUpgradeBuilding(m1, h1Id)
			local gLv3 = PassiveIncomeService.StepPlayer(m1, 60)
			out.T07_oneLv2_60s = gLv2
			out.T08_oneLv3_60s = gLv3
			out.T08_upgradeFlags = (up2Ok and up3Ok and up4Rejected)

			-- P2-T09 & P2-T20: Base 20 Gold/min (Lv.3=15 + Lv.1=5) + TaxEfficiency Lv.5 (+50%) = 30 Gold/min;
			-- RNG Economy KeepVariant (1.25x) must NOT inflate Gold/min, and RNG/King equipment bonuses remain intact
			BuildingService.TryPlaceBuilding(m1, "House", 4, 7) -- 2nd house Lv.1 (+5) -> base = 20/min
			EconomyService.AddResources(m1, 0, 0, 0, 2000) -- 100+200+300+400+500 = 1500 Gold
			local effCostsOk = true
			for lv = 1, 5 do
				local gBefore = EconomyService.GetResources(m1).Gold
				local ok = SkillService.TryUpgrade(m1, "TaxEfficiency")
				local gSpent = gBefore - EconomyService.GetResources(m1).Gold
				if not ok or gSpent ~= lv * 100 then effCostsOk = false end
			end
			local effOverMaxRejected = not SkillService.TryUpgrade(m1, "TaxEfficiency")
			-- Give m1 Economy KeepVariant & IronSword/IronArmor to test T20 + non-bleeding into Gold
			RNGService.InitPlayer(m1, {
				collection = { Standard = true, Economy = true, Military = true, WoodenSword = true, IronSword = true, LeatherArmor = true, IronArmor = true },
				activeVariant = "Economy",
				equipped = { Weapon = "IronSword", Armor = "IronArmor" },
				shards = 50,
			})
			KingService.RefreshStats(m1)
			local rateLv5 = PassiveIncomeService.GetRateSummary(m1)
			local gLv5_60s = PassiveIncomeService.StepPlayer(m1, 60)
			local kingHp, kingMaxHp = KingService.GetHealth(m1)
			local rngMods = RNGService.GetModifiers(m1)
			out.T09_rate20To30 = (rateLv5.baseRatePerMin == 20 and rateLv5.ratePerMin == 30 and gLv5_60s == 30 and effCostsOk and effOverMaxRejected)
			out.T20_rngAndKingOk = (rngMods.productionMult == 1.25 and kingMaxHp == 130 and rngMods.kingDamage == 26 and rngMods.kingDefense == 2 and rateLv5.ratePerMin == 30)

			-- P2-T06: 3 x Lv.1 Houses = 15 Gold/60s, and unbuilt HouseCapacity slots (cap=5, built=3) do NOT pay
			local m2 = makeMock(-992002, "P2Mock2")
			initFreshMock(m2, nil)
			EconomyService.AddResources(m2, 1000, 1000, 0, 0)
			SkillService.TryUpgrade(m2, "Taxation")
			SkillService.TryUpgrade(m2, "HouseCapacity") -- cap 3 -> 5
			BuildingService.TryPlaceBuilding(m2, "House", 4, 7)
			BuildingService.TryPlaceBuilding(m2, "House", 3, 7) -- 3 built Lv.1 houses, cap is 5
			local gThreeLv1 = PassiveIncomeService.StepPlayer(m2, 60)
			out.T06_threeLv1_60s = gThreeLv1
			out.T06_unbuiltSlotsIgnored = (BuildingService.GetBuildingLimit(m2, "House") == 5 and BuildingService.GetBuildingCount(m2, "House") == 3 and gThreeLv1 == 15)

			-- P2-T13: Tick interval invariance (0.5s, 1.0s, 2.5s, 5.0s, 15.0s, 60.0s -> all exact 15 Gold over 60s)
			local intervals = { 0.5, 1.0, 2.5, 5.0, 15.0, 60.0 }
			local tickResults = {}
			local allTickExact = true
			for _, dtStep in ipairs(intervals) do
				PassiveIncomeService.InitPlayer(m2, { fractionalGold = 0 })
				local steps = math.round(60 / dtStep)
				local sum = 0
				for _ = 1, steps do
					sum += PassiveIncomeService.StepPlayer(m2, dtStep)
				end
				tickResults[tostring(dtStep)] = sum
				if sum ~= 15 then allTickExact = false end
			end
			out.T13_tickInvarianceOk = allTickExact
			out.T13_tickResults = tickResults

			-- P2-T14: Building upgrade applies new rate ONLY to time after upgrade (30s@5/min + 30s@10/min = 7 whole + 0.5 frac)
			local m3 = makeMock(-992003, "P2Mock3")
			initFreshMock(m3, nil)
			EconomyService.AddResources(m3, 500, 500, 0, 0)
			SkillService.TryUpgrade(m3, "Taxation")
			local gFirst30 = PassiveIncomeService.StepPlayer(m3, 30) -- 2.5 -> 2 whole, 0.5 frac
			local h3Id = BuildingService.GetVillageBuildings(m3)[1].id
			BuildingService.TryUpgradeBuilding(m3, h3Id) -- now Lv.2 (10/min)
			local gSecond30 = PassiveIncomeService.StepPlayer(m3, 30) -- +5.0 -> 5.5 -> 5 whole, 0.5 frac
			local fracAfter = PassiveIncomeService.Serialize(m3).fractionalGold
			out.T14_rateChangeTimingOk = (gFirst30 == 2 and gSecond30 == 5 and math.abs(fracAfter - 0.5) < 1e-6)

			-- P2-T21: Player isolation (stepping m1 does not add Gold to m3)
			local m3GoldBefore = EconomyService.GetResources(m3).Gold
			PassiveIncomeService.StepPlayer(m1, 60)
			local m3GoldAfter = EconomyService.GetResources(m3).Gold
			out.T21_playerIsolationOk = (m3GoldBefore == m3GoldAfter)

			-- P2-T16: On player leave (CleanupPlayer), online gold stops immediately
			PassiveIncomeService.CleanupPlayer(m3)
			local gAfterLeave = PassiveIncomeService.StepPlayer(m3, 60)
			out.T16_stopsOnLeaveOk = (not PassiveIncomeService.IsActive(m3) and gAfterLeave == 0)

			-- P2-T22: Unloaded player cannot run economy or gameplay remotes
			local mUnloaded = makeMock(-992099, "P2Unloaded")
			out.T22_unloadedBlockedOk = (
				not requireSession(mUnloaded)
				and not EconomyService.TrySpend(mUnloaded, { Wood = 1 })
				and not EconomyService.AddGold(mUnloaded, 10)
			)

			-- Cleanup m1, m2, m3 before DataStore tests
			KingService.CleanupPlayer(m1)
			KingService.CleanupPlayer(m2)
			KingService.CleanupPlayer(m3)
			cleanupMock(m1)
			cleanupMock(m2)
			cleanupMock(m3)

			-- P2-T02, P2-T17, P2-T18: Real isolated Studio DataStore legacy migration (v4 without Gold) + reload persistence + no duplicate income
			local ds = game:GetService("DataStoreService"):GetDataStore(PlayerStateService.GetDataStoreName())
			local legUid = -992500 - math.random(1, 30000)
			pcall(function()
				ds:SetAsync("player_" .. tostring(legUid), {
					schemaVersion = 4,
					lastSavedAt = os.time() - 3600, -- 1 hour ago
					age = 2,
					resources = { Wood = 123, Stone = 45, Food = 67 }, -- NO Gold field!
					buildings = { { definitionId = "House", gx = 5, gz = 7, level = 2 } },
					civilizationSkills = { WoodGatherSpeed = 2 },
					workers = { { assignedResourceType = "Food" } },
					rng = { collection = { Standard = true, Economy = true, WoodenSword = true, LeatherArmor = true }, activeVariant = "Economy", equipped = { Weapon = "WoodenSword", Armor = "LeatherArmor" }, shards = 75 },
				})
			end)
			local mLeg = makeMock(legUid, "P2Legacy")
			local stLeg, dLeg, offLeg = PlayerStateService.LoadPlayer(mLeg, 0)
			local legCiv = dLeg and dLeg.activeCivilization or nil
			local legProf = dLeg and dLeg.persistentProfile or nil
			PlotService.AssignPlot(mLeg)
			EconomyService.InitPlayer(mLeg, legCiv and legCiv.resources or nil)
			SkillService.InitPlayer(mLeg, legCiv and legCiv.civilizationSkills or nil)
			BuildingService.InitPlayer(mLeg, legCiv and legCiv.buildings or nil)
			PassiveIncomeService.InitPlayer(mLeg, legCiv and legCiv.passiveIncome or nil)
			RNGService.InitPlayer(mLeg, legProf and legProf.rng or nil)
			UnitService.InitPlayer(mLeg, legCiv and legCiv.workers or nil)
			CombatService.InitPlayer(mLeg, legCiv and legCiv.combat or nil)
			PlayerStateService.MarkInitialized(mLeg)
			local legRes = EconomyService.GetResources(mLeg)
			out.T02_legacyLoadOk = (
				stLeg == "Loaded"
				and legRes.Gold == 0
				and legRes.Wood == 123 and legRes.Stone == 45 and legRes.Food == 67
				and SkillService.GetLevel(mLeg, "WoodGatherSpeed") == 2
				and RNGService.GetSummary(mLeg).shards == 75
				and PlayerStateService.GetAge(mLeg) == 2
				and (offLeg and offLeg.Gold == nil) -- No offline Gold
			)

			-- Now unlock Taxation, earn 250 Gold, buy TaxEfficiency Lv.1 (100 Gold -> 150 left), save & reload!
			SkillService.TryUpgrade(mLeg, "Taxation")
			EconomyService.AddGold(mLeg, 250)
			SkillService.TryUpgrade(mLeg, "TaxEfficiency") -- spends 100 Gold -> 150 Gold
			local saveOk = PlayerStateService.SavePlayer(mLeg, true)
			cleanupMock(mLeg)

			task.wait(0.2)
			local stRel, dRel = PlayerStateService.LoadPlayer(mLeg, 0)
			local relCiv = dRel and dRel.activeCivilization or nil
			PlotService.AssignPlot(mLeg)
			EconomyService.InitPlayer(mLeg, relCiv and relCiv.resources or nil)
			SkillService.InitPlayer(mLeg, relCiv and relCiv.civilizationSkills or nil)
			BuildingService.InitPlayer(mLeg, relCiv and relCiv.buildings or nil)
			PassiveIncomeService.InitPlayer(mLeg, relCiv and relCiv.passiveIncome or nil)
			PlayerStateService.MarkInitialized(mLeg)
			local relRes = EconomyService.GetResources(mLeg)
			-- Immediately check no duplicate passive gold granted on rejoin
			out.T17_persistGoldAndSkillsOk = (
				saveOk and stRel == "Loaded"
				and relRes.Gold == 150
				and SkillService.GetLevel(mLeg, "Taxation") == 1
				and SkillService.GetLevel(mLeg, "TaxEfficiency") == 1
			)
			out.T18_noDuplicateOnRejoinOk = (relRes.Gold == 150)

			PlayerStateService.SavePlayer(mLeg, true)
			cleanupMock(mLeg)
			return out
		elseif action == "RunP2Real60sMeasure" then
			local p = args[1]
			PlayerStateService.MarkTestSession(p)
			-- Stop all workers/combat/input so ONLY passive Gold loop runs while player is AFK (P2-T15)
			for _, w in ipairs(UnitService.GetWorkersSummary(p)) do
				UnitService.AssignWorker(p, w.id, "Idle")
			end
			-- Ensure Taxation is unlocked on real player
			if SkillService.GetLevel(p, "Taxation") < 1 then
				EconomyService.AddResources(p, 100, 100, 0, 0)
				SkillService.TryUpgrade(p, "Taxation")
			end
			-- Reset fractional remainder cleanly to 0 for an exact 60s window measurement
			PassiveIncomeService.InitPlayer(p, { fractionalGold = 0 })
			local rateSnap = PassiveIncomeService.GetRateSummary(p)
			local startGold = EconomyService.GetResources(p).Gold
			local t0 = os.clock()
			-- Wait real 60.5 seconds (yielding smoothly each second) so centralized loop ticks 60 real times
			while (os.clock() - t0) < 60.2 do
				task.wait(0.5)
			end
			local elapsed = os.clock() - t0
			local endGold = EconomyService.GetResources(p).Gold
			pushState(p, nil)
			return {
				elapsedSec = math.floor(elapsed * 100) / 100,
				expectedRatePerMin = rateSnap.ratePerMin,
				baseRatePerMin = rateSnap.baseRatePerMin,
				bonusPct = rateSnap.bonusPct,
				startGold = startGold,
				endGold = endGold,
				goldDelta = endGold - startGold,
				exactMatch = ((endGold - startGold) == math.floor(rateSnap.ratePerMin)),
			}
		elseif action == "RunPerf20Workers" then
			local p = args[1]
			PlayerStateService.MarkTestSession(p)
			EconomyService.AddResources(p, 5000, 5000, 2000, 0)
			-- Ensure enough HouseCapacity & Houses for 20 workers
			for _ = 1, 3 do SkillService.TryUpgrade(p, "HouseCapacity") end
			for gx = 1, 12 do
				for gz = 1, 12 do
					if BuildingService.GetPopulationCapacity(p) >= 20 then break end
					BuildingService.TryPlaceBuilding(p, "House", gx, gz)
				end
				if BuildingService.GetPopulationCapacity(p) >= 20 then break end
			end
			-- Recruit up to 20 workers
			while UnitService.GetPopulationUsed(p) < 20 do
				local ok = UnitService.RecruitWorker(p)
				if not ok then break end
			end
			-- Wait for 5s recruit timer to finish spawning all 20 workers
			local wt = 0
			while #UnitService.GetWorkersSummary(p) < 20 and wt < 8 do
				task.wait(0.2)
				wt += 0.2
			end
			local wList = UnitService.GetWorkersSummary(p)
			-- Assign all 20 workers across Wood, Stone, Food (including SharedForest & SharedQuarry)
			for i, w in ipairs(wList) do
				local mod = i % 3
				if mod == 1 then
					UnitService.IssueCommand(p, w.id, UnitCommands.Type.Gather, { resourceType = "Wood", regionId = "SharedForest" }, UnitCommands.Source.Auto)
				elseif mod == 2 then
					UnitService.IssueCommand(p, w.id, UnitCommands.Type.Gather, { resourceType = "Stone", regionId = "SharedQuarry" }, UnitCommands.Source.Auto)
				else
					UnitService.IssueCommand(p, w.id, UnitCommands.Type.Gather, { resourceType = "Food" }, UnitCommands.Source.Auto)
				end
			end
			-- Measure Heartbeat frame times over 5 seconds with 20 active pathfinding/moving workers
			local samples = {}
			local conn = RunService.Heartbeat:Connect(function(dt)
				table.insert(samples, dt * 1000)
			end)
			task.wait(5.0)
			conn:Disconnect()
			table.sort(samples)
			local sum = 0
			for _, ms in ipairs(samples) do sum += ms end
			local avgMs = if #samples > 0 then sum / #samples else 0
			local p95Ms = if #samples > 0 then samples[math.max(1, math.floor(#samples * 0.95))] else 0
			local maxMs = if #samples > 0 then samples[#samples] else 0
			-- Stop all 20 workers cleanly
			for _, w in ipairs(UnitService.GetWorkersSummary(p)) do
				UnitService.AssignWorker(p, w.id, "Idle")
			end
			return {
				activeWorkers = #wList,
				sampleFrames = #samples,
				avgFrameMs = math.floor(avgMs * 100) / 100,
				p95FrameMs = math.floor(p95Ms * 100) / 100,
				maxFrameMs = math.floor(maxMs * 100) / 100,
			}
		end
		return nil
	end
	hook.Parent = game:GetService("ServerScriptService")
end
