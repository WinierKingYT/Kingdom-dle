-- ServerScriptService/Bootstrap.server.luau
-- R2.0: Server lifecycle coordinator (plots, economy, buildings, workers, persistence, ages, shared world)
-- Delegates Remote registry/validation, state payload serialization, Remote routing, and Studio-only legacy tests to dedicated modules.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

Players.CharacterAutoLoads = false

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local UnitCommands = require(Shared:WaitForChild("UnitCommands"))

local ServerModules = script.Parent.ServerModules
local RemoteRegistry = require(ServerModules.RemoteRegistry)
local StatePayloadBuilder = require(ServerModules.StatePayloadBuilder)
local RemoteRouter = require(ServerModules.RemoteRouter)

local remotes = RemoteRegistry.CreateAll()
local plotAssignedEvent = remotes.PlotAssigned :: RemoteEvent
local stateUpdatedEvent = remotes.StateUpdated :: RemoteEvent
local towerShotEvent = remotes.TowerShot :: RemoteEvent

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

local services = {
	PlotService = PlotService,
	EconomyService = EconomyService,
	BuildingService = BuildingService,
	UnitService = UnitService,
	PlayerStateService = PlayerStateService,
	CombatService = CombatService,
	RNGService = RNGService,
	KingService = KingService,
	ResourceService = ResourceService,
	SkillService = SkillService,
	ModifierService = ModifierService,
	PassiveIncomeService = PassiveIncomeService,
	NavigationService = NavigationService,
	WorldSessionService = WorldSessionService,
	MergeService = MergeService,
	EncounterService = EncounterService,
	TradeService = TradeService,
	ProductionService = ProductionService,
	SocialService = SocialService,
	TerritoryService = TerritoryService,
	DuelService = DuelService,
	WorldBossService = WorldBossService,
}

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

local requireSession = RemoteRegistry.CreateRequireSession(PlayerStateService, WorldSessionService)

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

local stateBuilder = StatePayloadBuilder.Create({
	Config = Config,
	remotes = remotes,
	services = services,
})
local buildStatePayload = stateBuilder.BuildStatePayload
local broadcastLeaderboard = stateBuilder.BroadcastLeaderboard
local pushState = stateBuilder.PushState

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
	RemoteRegistry.ClearPlayerRateLimits(player.UserId)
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

local function onPlayerRemoving(player: Player)
	local userId = player.UserId
	RemoteRouter.ClearPlayer(userId)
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

RemoteRouter.Bind({
	UnitCommands = UnitCommands,
	remotes = remotes,
	services = services,
	guards = {
		requireSession = requireSession,
		isFiniteNumber = RemoteRegistry.IsFiniteNumber,
		isFiniteVector3 = RemoteRegistry.IsFiniteVector3,
		checkRemoteRateLimit = RemoteRegistry.CheckRateLimit,
	},
	stateBuilder = stateBuilder,
	lifecycle = {
		ensurePlayerInitStarted = function(player: Player)
			if not playerInitStarted[player.UserId] then
				task.spawn(onPlayerAdded, player)
			end
		end,
	},
})

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

-- Studio-only test hook (never created in published games, server-only in ServerScriptService)
if RunService:IsStudio() then
	local StudioTestSuite = require(script.Parent.Services.StudioTestSuite)
	local LegacyStudioTests = require(script.Parent.Services.LegacyStudioTests)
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
		local legacyRes, legacyHandled = LegacyStudioTests.Run(action, args, {
			Config = Config,
			UnitCommands = UnitCommands,
			services = services,
			requireSession = requireSession,
			pushState = pushState,
		})
		if legacyHandled then
			return legacyRes
		end
		return nil
	end
	hook.Parent = game:GetService("ServerScriptService")
end
