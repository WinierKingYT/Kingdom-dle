-- ServerScriptService/Services/PlayerStateService.luau
-- Schema-versioned DataStore persistence facade (R2.3 modularization; SCHEMA_VERSION = 7 preserved verbatim).
-- Owns the single authoritative shared mutable persistence state table and delegates pure sanitization,
-- v1->v7 migrations, offline production math, and UpdateAsync session-lock transactions to Persistence/*.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local EconomyService = require(script.Parent.EconomyService)
local BuildingService = require(script.Parent.BuildingService)
local UnitService = require(script.Parent.UnitService)
local PlotService = require(script.Parent.PlotService)
local RNGService = require(script.Parent.RNGService)
local CombatService = require(script.Parent.CombatService)
local SkillService = require(script.Parent.SkillService)
local PassiveIncomeService = require(script.Parent.PassiveIncomeService)
local ProductionService = require(script.Parent.ProductionService)

local PersistenceFolder = script.Parent.Persistence
local ProfileSanitizer = require(PersistenceFolder.ProfileSanitizer)
local SchemaMigrations = require(PersistenceFolder.SchemaMigrations)
local OfflineCalculator = require(PersistenceFolder.OfflineCalculator)
local SessionLockStore = require(PersistenceFolder.SessionLockStore)

local PlayerStateService = {}

local SCHEMA_VERSION = SchemaMigrations.SCHEMA_VERSION
-- P1.1 / W6: Isolate Studio test data from production player DataStore
local DATASTORE_NAME = SessionLockStore.GetDataStoreName(RunService:IsStudio())
local initialDataStore = nil
pcall(function()
	initialDataStore = DataStoreService:GetDataStore(DATASTORE_NAME)
end)

export type DuelStats = {
	wins: number,
	losses: number,
	draws: number,
}

export type ArenaStats = {
	arenaWins: number,
	arenaLosses: number,
	arenaDraws: number,
	arenaMatchesPlayed: number,
}

export type PersistentProfile = {
	mergeCount: number,
	playerLevel: number,
	playerXP: number,
	highestTowerFloor: number,
	encounterFirstClears: { [string]: boolean },
	recentRewardIds: { string },
	recentDuelIds: { string }, -- G9.2-A F09: Separated from economic reward dedup ring
	encounterCooldowns: { [string]: number },
	duelStats: DuelStats,
	arenaStats: ArenaStats, -- G9.4-C: Separate CollectionArena competitive stats (zero economic rewards)
	permanentUnlocks: { [string]: boolean },
}

export type ActiveCivMeta = {
	worldRunId: string,
	civilizationRunId: string,
	plotId: number?,
	worldBonuses: { [string]: any },
	lastOfflineRewardedAt: number,
	lastOfflineCivRunId: string?,
}

-- Single authoritative mutable state table owned exclusively by PlayerStateService (R2.3 invariant).
local state = {
	dataStore = initialDataStore,
	playerAges = {} :: { [number]: number },
	loadStatus = {} :: { [number]: string }, -- "Loading" | "Loaded" | "NewPlayer" | "LockConflict" | "LoadFailed" | "SessionLost" | "NoFreePlot"
	loadErrors = {} :: { [number]: string },
	playerInitialized = {} :: { [number]: boolean },
	sessionIds = {} :: { [number]: string },
	sessionRevisions = {} :: { [number]: number },
	persistentProfiles = {} :: { [number]: PersistentProfile },
	activeCivMeta = {} :: { [number]: ActiveCivMeta },
	lastTransitions = {} :: { [number]: { id: string?, reason: string?, recentIds: { string }? } },
	transitionUnknownUsers = {} :: { [number]: boolean },
	civGenerations = {} :: { [number]: number },
	testSeededUsers = {} :: { [number]: boolean },
	saveInProgress = {} :: { [number]: boolean },
	serverWorldRunId = "World_" .. HttpService:GenerateGUID(false),
	callbacks = {
		onSessionLost = nil :: ((Player, string) -> ())?,
		onPlayerLevelChanged = nil :: ((Player, number) -> ())?,
		onSaveSucceededListeners = {} :: { (Player) -> () },
		studioFaultInjector = nil :: ((string, number) -> (boolean, string?))?,
	},
}

local function generateGuid(): string
	return HttpService:GenerateGUID(false)
end

local function migrateSave(data: any): (any?, string?)
	return SchemaMigrations.MigrateSave(data, {
		Config = Config,
		ProfileSanitizer = ProfileSanitizer,
		serverWorldRunId = state.serverWorldRunId,
		generateGuid = generateGuid,
	})
end

local function buildPersistentProfilePayload(player: Player)
	return ProfileSanitizer.BuildPersistentProfilePayload(
		state.persistentProfiles[player.UserId],
		RNGService.Serialize(player)
	)
end

local function buildActiveCivilizationPayload(player: Player, now: number)
	local userId = player.UserId
	local workersSummary = UnitService.GetWorkersSummary(player)
	local savedWorkers = {}
	for _, w in ipairs(workersSummary) do
		table.insert(savedWorkers, {
			workerVariantId = w.workerVariantId or "StandardWorker",
			assignedResourceType = w.assignedResourceType or w.resourceType,
			assignedRegionId = w.assignedRegionId,
			assignedCampId = w.assignedCampId,
			targetResourceId = w.targetResourceId,
		})
	end

	PassiveIncomeService.FlushNow(player)
	local resSnap = EconomyService.GetResources(player)
	local plot = PlotService.GetPlotForPlayer(player)
	local meta = state.activeCivMeta[userId]
	if not meta then
		local newCid = "Civ_" .. HttpService:GenerateGUID(false)
		meta = {
			worldRunId = state.serverWorldRunId,
			civilizationRunId = newCid,
			plotId = plot and plot.plotId or nil,
			worldBonuses = {},
			lastOfflineRewardedAt = 0,
			lastOfflineCivRunId = nil,
		}
		state.activeCivMeta[userId] = meta
	elseif plot then
		meta.plotId = plot.plotId
	end

	local resPayload: { [string]: number } = {}
	for _, resId in ipairs(Config.CURRENCIES or { "Wood", "Stone", "Food", "Gold", "IronOre", "Iron" }) do
		resPayload[resId] = tonumber(resSnap[resId]) or 0
	end
	return {
		worldRunId = meta.worldRunId,
		civilizationRunId = meta.civilizationRunId,
		plotId = meta.plotId,
		age = state.playerAges[userId] or 1,
		resources = resPayload,
		passiveIncome = PassiveIncomeService.Serialize(player),
		buildings = BuildingService.SerializeBuildings(player),
		camps = BuildingService.SerializeCamps(player),
		defenses = BuildingService.SerializeDefenses(player),
		civilizationSkills = SkillService.Serialize(player),
		productionJobs = ProductionService.Serialize(player),
		workers = savedWorkers,
		combat = CombatService.Serialize(player),
		worldBonuses = ProfileSanitizer.DeepCopy(meta.worldBonuses or {}),
		lastSavedAt = now,
		lastOfflineRewardedAt = meta.lastOfflineRewardedAt,
		lastOfflineCivRunId = meta.lastOfflineCivRunId,
	}
end

local storeCtx = {
	shared = { Config = Config },
	services = {
		HttpService = HttpService,
		RunService = RunService,
		EconomyService = EconomyService,
	},
	persistence = {
		ProfileSanitizer = ProfileSanitizer,
		SchemaMigrations = SchemaMigrations,
		OfflineCalculator = OfflineCalculator,
	},
	state = state,
	helpers = {
		migrateSave = migrateSave,
		buildPersistentProfilePayload = buildPersistentProfilePayload,
		buildActiveCivilizationPayload = buildActiveCivilizationPayload,
	},
}

-- Pure previews & server world metadata
function PlayerStateService.MigrateSavePreview(rawData: any): (any?, string?)
	return migrateSave(ProfileSanitizer.DeepCopy(rawData))
end

function PlayerStateService.ComputeOfflineGain(savedData: any): { seconds: number, Wood: number, Stone: number, Food: number }
	return OfflineCalculator.ComputeOfflineGain(savedData, Config)
end

function PlayerStateService.SetServerWorldRunId(worldRunId: string)
	if type(worldRunId) == "string" and worldRunId ~= "" then
		state.serverWorldRunId = worldRunId
	end
end

function PlayerStateService.GetServerWorldRunId(): string
	return state.serverWorldRunId
end

function PlayerStateService.SetStudioFaultInjector(fn: ((string, number) -> (boolean, string?))?)
	if not RunService:IsStudio() then
		return
	end
	state.callbacks.studioFaultInjector = fn
end

function PlayerStateService.SetOnSessionLost(cb: (Player, string) -> ())
	state.callbacks.onSessionLost = cb
end

function PlayerStateService.SetOnPlayerLevelChanged(cb: ((Player, number) -> ())?)
	state.callbacks.onPlayerLevelChanged = cb
end

function PlayerStateService.AddOnSaveSucceededListener(cb: (Player) -> ())
	table.insert(state.callbacks.onSaveSucceededListeners, cb)
end

function PlayerStateService.IsSaveInProgress(player: Player): boolean
	return state.saveInProgress[player.UserId] == true
end

-- Progression, Duel, Arena, Encounter & Reward coordination (in-memory on state.persistentProfiles)
function PlayerStateService.GetXpRequiredForNextLevel(level: number): number
	return ProfileSanitizer.GetXpRequiredForLevel(level, Config)
end

function PlayerStateService.GetPlayerLevel(player: Player): number
	local prof = state.persistentProfiles[player.UserId]
	return if prof then prof.playerLevel else 1
end

function PlayerStateService.GetPlayerXP(player: Player): number
	local prof = state.persistentProfiles[player.UserId]
	return if prof then prof.playerXP else 0
end

function PlayerStateService.GetHighestTowerFloor(player: Player): number
	local prof = state.persistentProfiles[player.UserId]
	return if prof then (prof.highestTowerFloor or 0) else 0
end

-- G8.0 / G8.2 Backward-compatible persistent PvP duel statistics (wins / losses / draws; zero economic payout)
function PlayerStateService.GetDuelStats(player: Player): DuelStats
	local prof = state.persistentProfiles[player.UserId]
	return ProfileSanitizer.SanitizeDuelStats(prof and prof.duelStats or nil)
end

-- G9.4-C Backward-compatible persistent CollectionArena competitive statistics (zero economic payout)
function PlayerStateService.GetArenaStats(player: Player): ArenaStats
	local prof = state.persistentProfiles[player.UserId]
	return ProfileSanitizer.SanitizeArenaStats(prof and prof.arenaStats or nil)
end

function PlayerStateService.HasProcessedDuelId(player: Player, duelRunId: string, gameMode: string?): boolean
	if type(duelRunId) ~= "string" or duelRunId == "" then
		return false
	end
	local prof = state.persistentProfiles[player.UserId]
	if not prof or type(prof.recentDuelIds) ~= "table" then
		return false
	end
	local scoped = if type(gameMode) == "string" and gameMode ~= "" then ProfileSanitizer.MakeModeScopedDuelKey(duelRunId, gameMode) else nil
	for _, oldId in ipairs(prof.recentDuelIds) do
		if scoped then
			if oldId == scoped or oldId == duelRunId then
				return true
			end
		else
			if oldId == duelRunId or oldId == ("ArmyDuel:" .. duelRunId) or oldId == ("CollectionArena:" .. duelRunId) then
				return true
			end
		end
	end
	return false
end

function PlayerStateService.RecordProcessedDuelId(player: Player, duelRunId: string, gameMode: string?): boolean
	if not PlayerStateService.IsSessionActive(player) or PlayerStateService.IsTransitionUnknown(player) then
		return false
	end
	local key = ProfileSanitizer.MakeModeScopedDuelKey(duelRunId, gameMode)
	if type(duelRunId) ~= "string" or duelRunId == "" or #key > 96 then
		return false
	end
	local prof = state.persistentProfiles[player.UserId]
	if not prof then
		return false
	end
	prof.recentDuelIds = prof.recentDuelIds or {}
	for _, oldId in ipairs(prof.recentDuelIds) do
		if oldId == key or oldId == duelRunId then
			return false
		end
	end
	table.insert(prof.recentDuelIds, key)
	while #prof.recentDuelIds > ProfileSanitizer.MAX_RECENT_DUEL_IDS do
		table.remove(prof.recentDuelIds, 1)
	end
	return true
end

-- G9.4-C Record CollectionArena match result strictly once via mode-scoped recentDuelIds (NEVER writes to recentRewardIds)
function PlayerStateService.RecordArenaResult(player: Player, duelRunId: string, outcome: string): boolean
	if type(duelRunId) ~= "string" or duelRunId == "" then
		return false
	end
	if outcome ~= "Win" and outcome ~= "Loss" and outcome ~= "Draw" then
		return false
	end
	local prof = state.persistentProfiles[player.UserId]
	if not prof then
		return false
	end
	if PlayerStateService.HasProcessedDuelId(player, duelRunId, "CollectionArena") then
		return false
	end
	if not PlayerStateService.RecordProcessedDuelId(player, duelRunId, "CollectionArena") then
		return false
	end
	prof.arenaStats = ProfileSanitizer.SanitizeArenaStats(prof.arenaStats)
	if outcome == "Win" then
		prof.arenaStats.arenaWins += 1
	elseif outcome == "Loss" then
		prof.arenaStats.arenaLosses += 1
	elseif outcome == "Draw" then
		prof.arenaStats.arenaDraws += 1
	end
	prof.arenaStats.arenaMatchesPlayed += 1
	return true
end

function PlayerStateService.RecordDuelResult(player: Player, duelRunId: string, outcome: string, gameMode: string?): boolean
	if gameMode == "CollectionArena" then
		return PlayerStateService.RecordArenaResult(player, duelRunId, outcome)
	end
	if type(duelRunId) ~= "string" or duelRunId == "" then
		return false
	end
	if outcome ~= "Win" and outcome ~= "Loss" and outcome ~= "Draw" then
		return false
	end
	local prof = state.persistentProfiles[player.UserId]
	if not prof then
		return false
	end
	local modeTag = if type(gameMode) == "string" and gameMode ~= "" then gameMode else "ArmyDuel"
	-- G9.2-A F09 / G9.4-C: Strictly isolated from economic recentRewardIds ring and bound to gameMode
	if PlayerStateService.HasProcessedDuelId(player, duelRunId, modeTag) then
		return false
	end
	if not PlayerStateService.RecordProcessedDuelId(player, duelRunId, modeTag) then
		return false
	end
	prof.duelStats = ProfileSanitizer.SanitizeDuelStats(prof.duelStats)
	if outcome == "Win" then
		prof.duelStats.wins += 1
	elseif outcome == "Loss" then
		prof.duelStats.losses += 1
	elseif outcome == "Draw" then
		prof.duelStats.draws += 1
	end
	return true
end

function PlayerStateService.RecordHighestTowerFloor(player: Player, floor: number): boolean
	if not PlayerStateService.IsSessionActive(player) or PlayerStateService.IsTransitionUnknown(player) then
		return false
	end
	if type(floor) ~= "number" or floor ~= floor or floor <= 0 then
		return false
	end
	local prof = state.persistentProfiles[player.UserId]
	if not prof then
		return false
	end
	local f = math.floor(floor)
	if f > (prof.highestTowerFloor or 0) then
		prof.highestTowerFloor = f
		return true
	end
	return false
end

function PlayerStateService.HasEncounterFirstClear(player: Player, milestoneId: string): boolean
	local prof = state.persistentProfiles[player.UserId]
	return prof ~= nil and type(milestoneId) == "string" and prof.encounterFirstClears ~= nil and prof.encounterFirstClears[milestoneId] == true
end

function PlayerStateService.MarkEncounterFirstClear(player: Player, milestoneId: string): boolean
	if not PlayerStateService.IsSessionActive(player) or PlayerStateService.IsTransitionUnknown(player) then
		return false
	end
	if type(milestoneId) ~= "string" or milestoneId == "" then
		return false
	end
	local prof = state.persistentProfiles[player.UserId]
	if not prof then
		return false
	end
	prof.encounterFirstClears = prof.encounterFirstClears or {}
	if prof.encounterFirstClears[milestoneId] then
		return false
	end
	prof.encounterFirstClears[milestoneId] = true
	return true
end

function PlayerStateService.HasProcessedRewardId(player: Player, rewardId: string): boolean
	if type(rewardId) ~= "string" or rewardId == "" then
		return false
	end
	local prof = state.persistentProfiles[player.UserId]
	if not prof or type(prof.recentRewardIds) ~= "table" then
		return false
	end
	for _, oldId in ipairs(prof.recentRewardIds) do
		if oldId == rewardId then
			return true
		end
	end
	return false
end

function PlayerStateService.RecordProcessedRewardId(player: Player, rewardId: string): boolean
	if not PlayerStateService.IsSessionActive(player) or PlayerStateService.IsTransitionUnknown(player) then
		return false
	end
	if type(rewardId) ~= "string" or rewardId == "" or #rewardId > 80 then
		return false
	end
	local prof = state.persistentProfiles[player.UserId]
	if not prof then
		return false
	end
	prof.recentRewardIds = prof.recentRewardIds or {}
	for _, oldId in ipairs(prof.recentRewardIds) do
		if oldId == rewardId then
			return false
		end
	end
	table.insert(prof.recentRewardIds, rewardId)
	while #prof.recentRewardIds > ProfileSanitizer.MAX_RECENT_REWARD_IDS do
		table.remove(prof.recentRewardIds, 1)
	end
	return true
end

function PlayerStateService.GetEncounterCooldownRemaining(player: Player, encounterId: string): number
	local prof = state.persistentProfiles[player.UserId]
	if not prof or type(prof.encounterCooldowns) ~= "table" or type(encounterId) ~= "string" then
		return 0
	end
	local expiresAt = tonumber(prof.encounterCooldowns[encounterId]) or 0
	return math.max(0, expiresAt - os.time())
end

function PlayerStateService.SetEncounterCooldown(player: Player, encounterId: string, durationSec: number)
	if not PlayerStateService.IsSessionActive(player) or PlayerStateService.IsTransitionUnknown(player) then
		return
	end
	if type(encounterId) ~= "string" or encounterId == "" or type(durationSec) ~= "number" or durationSec <= 0 then
		return
	end
	local prof = state.persistentProfiles[player.UserId]
	if not prof then
		return
	end
	prof.encounterCooldowns = prof.encounterCooldowns or {}
	prof.encounterCooldowns[encounterId] = os.time() + math.floor(durationSec)
end

function PlayerStateService.ResetEncounterCooldownsForTest(player: Player)
	if not RunService:IsStudio() then
		return
	end
	local prof = state.persistentProfiles[player.UserId]
	if prof then
		prof.encounterCooldowns = {}
	end
end

-- G6.0 Persistent XP & Level progression (supports multi-level-up & max level cap; never heals King HP)
function PlayerStateService.AddPlayerXP(player: Player, amount: number, _source: string?): (boolean, string?, { xpGained: number, levelsGained: number, playerLevel: number, playerXP: number, nextLevelXP: number }?)
	if not PlayerStateService.IsSessionActive(player) or PlayerStateService.IsTransitionUnknown(player) then
		return false, "Oturum XP kazanımı için uygun değil", nil
	end
	if type(amount) ~= "number" or amount ~= amount or amount == math.huge or amount == -math.huge or amount <= 0 then
		return false, "Geçersiz XP tutarı", nil
	end
	local userId = player.UserId
	local prof = state.persistentProfiles[userId]
	if not prof then
		prof = {
			mergeCount = 0,
			playerLevel = 1,
			playerXP = 0,
			highestTowerFloor = 0,
			encounterFirstClears = {},
			recentRewardIds = {},
			recentDuelIds = {},
			encounterCooldowns = {},
			duelStats = { wins = 0, losses = 0, draws = 0 },
			arenaStats = { arenaWins = 0, arenaLosses = 0, arenaDraws = 0, arenaMatchesPlayed = 0 },
			permanentUnlocks = {},
		}
		state.persistentProfiles[userId] = prof
	end
	local maxLv = (Config.PLAYER_LEVEL and Config.PLAYER_LEVEL.MAX_LEVEL) or 50
	local gained = math.floor(amount)
	if gained <= 0 then
		return false, "Geçersiz XP tutarı", nil
	end
	local prevLv = prof.playerLevel
	if prof.playerLevel >= maxLv then
		prof.playerLevel = maxLv
		prof.playerXP = 0
		return true, nil, {
			xpGained = 0,
			levelsGained = 0,
			playerLevel = maxLv,
			playerXP = 0,
			nextLevelXP = 0,
		}
	end

	prof.playerXP += gained
	while prof.playerLevel < maxLv do
		local req = ProfileSanitizer.GetXpRequiredForLevel(prof.playerLevel, Config)
		if req <= 0 or prof.playerXP < req then
			break
		end
		prof.playerXP -= req
		prof.playerLevel += 1
	end
	if prof.playerLevel >= maxLv then
		prof.playerLevel = maxLv
		prof.playerXP = 0
	end

	local levelsGained = prof.playerLevel - prevLv
	if levelsGained > 0 and state.callbacks.onPlayerLevelChanged then
		state.callbacks.onPlayerLevelChanged(player, prof.playerLevel)
	end

	return true, nil, {
		xpGained = gained,
		levelsGained = levelsGained,
		playerLevel = prof.playerLevel,
		playerXP = prof.playerXP,
		nextLevelXP = ProfileSanitizer.GetXpRequiredForLevel(prof.playerLevel, Config),
	}
end

-- Session & profile metadata accessors
function PlayerStateService.GetDataStoreName(): string
	return DATASTORE_NAME
end

function PlayerStateService.GetSchemaVersion(): number
	return SCHEMA_VERSION
end

function PlayerStateService.IsSessionActive(player: Player): boolean
	local st = state.loadStatus[player.UserId]
	return (st == "Loaded" or st == "NewPlayer") and state.sessionIds[player.UserId] ~= nil
end

function PlayerStateService.MarkInitialized(player: Player)
	state.playerInitialized[player.UserId] = true
end

function PlayerStateService.IsInitialized(player: Player): boolean
	return state.playerInitialized[player.UserId] == true
end

function PlayerStateService.GetLoadStatus(player: Player): (string, string?)
	return state.loadStatus[player.UserId] or "Unloaded", state.loadErrors[player.UserId]
end

function PlayerStateService.GetPersistentProfile(player: Player): PersistentProfile
	local prof = state.persistentProfiles[player.UserId]
	if not prof then
		return {
			mergeCount = 0,
			playerLevel = 1,
			playerXP = 0,
			highestTowerFloor = 0,
			encounterFirstClears = {},
			recentRewardIds = {},
			recentDuelIds = {},
			encounterCooldowns = {},
			duelStats = { wins = 0, losses = 0, draws = 0 },
			arenaStats = { arenaWins = 0, arenaLosses = 0, arenaDraws = 0, arenaMatchesPlayed = 0 },
			permanentUnlocks = {},
		}
	end
	local unlocksCopy: { [string]: boolean } = {}
	for k, v in pairs(prof.permanentUnlocks) do
		unlocksCopy[k] = v
	end
	return {
		mergeCount = prof.mergeCount,
		playerLevel = prof.playerLevel,
		playerXP = prof.playerXP,
		highestTowerFloor = prof.highestTowerFloor or 0,
		encounterFirstClears = ProfileSanitizer.SanitizeFirstClears(prof.encounterFirstClears),
		recentRewardIds = ProfileSanitizer.NormalizeRecentRewardIds(prof.recentRewardIds),
		recentDuelIds = ProfileSanitizer.NormalizeRecentDuelIds(prof.recentDuelIds),
		encounterCooldowns = ProfileSanitizer.SanitizeEncounterCooldowns(prof.encounterCooldowns),
		duelStats = ProfileSanitizer.SanitizeDuelStats(prof.duelStats),
		arenaStats = ProfileSanitizer.SanitizeArenaStats(prof.arenaStats),
		permanentUnlocks = unlocksCopy,
	}
end

function PlayerStateService.GetMergeCount(player: Player): number
	local prof = state.persistentProfiles[player.UserId]
	return if prof then prof.mergeCount else 0
end

function PlayerStateService.GetActiveCivilizationMeta(player: Player): ActiveCivMeta?
	local meta = state.activeCivMeta[player.UserId]
	if not meta then
		return nil
	end
	return {
		worldRunId = meta.worldRunId,
		civilizationRunId = meta.civilizationRunId,
		plotId = meta.plotId,
		worldBonuses = ProfileSanitizer.DeepCopy(meta.worldBonuses),
		lastOfflineRewardedAt = meta.lastOfflineRewardedAt,
		lastOfflineCivRunId = meta.lastOfflineCivRunId,
	}
end

function PlayerStateService.GetLastTransitionId(player: Player): string?
	local tr = state.lastTransitions[player.UserId]
	return tr and tr.id or nil
end

function PlayerStateService.HasProcessedTransitionId(player: Player, transitionId: string): boolean
	if type(transitionId) ~= "string" or transitionId == "" then
		return false
	end
	local tr = state.lastTransitions[player.UserId]
	if not tr then
		return false
	end
	if tr.id == transitionId then
		return true
	end
	for _, oldId in ipairs(tr.recentIds or {}) do
		if oldId == transitionId then
			return true
		end
	end
	return false
end

function PlayerStateService.GetSessionRevision(player: Player): number
	return state.sessionRevisions[player.UserId] or 0
end

function PlayerStateService.GetCivGeneration(player: Player): number
	return state.civGenerations[player.UserId] or 0
end

function PlayerStateService.IsTransitionUnknown(player: Player): boolean
	return state.transitionUnknownUsers[player.UserId] == true
end

function PlayerStateService.ClearTransitionUnknown(player: Player)
	state.transitionUnknownUsers[player.UserId] = nil
end

-- Mark a Studio test session so seeded test resources never overwrite real/Studio DataStore saves (G0.1 / P1.1)
function PlayerStateService.MarkTestSession(player: Player)
	state.testSeededUsers[player.UserId] = true
end

function PlayerStateService.IsTestSession(player: Player): boolean
	return state.testSeededUsers[player.UserId] == true
end

-- G6.4 Snapshot/Restore persistent profile fields for transactional rollback on partial reward failure
function PlayerStateService.SnapshotPersistentProfile(player: Player): any?
	local prof = state.persistentProfiles[player.UserId]
	return if prof then ProfileSanitizer.DeepCopy(prof) else nil
end

function PlayerStateService.RestorePersistentProfileSnapshot(player: Player, snap: any?)
	if type(snap) == "table" then
		state.persistentProfiles[player.UserId] = ProfileSanitizer.DeepCopy(snap)
	end
end

-- Atomic DataStore session-lock, save, transition & reconciliation (delegated to SessionLockStore)
function PlayerStateService.LoadPlayer(player: Player, maxRetries: number?): (string, any?, any?, string?)
	return SessionLockStore.LoadPlayer(storeCtx, player, maxRetries)
end

function PlayerStateService.ReleaseSessionLockOnly(player: Player): (boolean, string?)
	return SessionLockStore.ReleaseSessionLockOnly(storeCtx, player)
end

function PlayerStateService.SavePlayer(player: Player, releaseLock: boolean?): (boolean, string?)
	return SessionLockStore.SavePlayer(storeCtx, player, releaseLock)
end

function PlayerStateService.CommitCivilizationTransition(
	player: Player,
	newCivPayload: any,
	transitionId: string,
	reason: string,
	profilePatch: { mergeDelta: number?, unlocks: { [string]: boolean }? }?,
	expectedSourceCivId: string?,
	expectedMergeCount: number?
): (string, string?, boolean?)
	return SessionLockStore.CommitCivilizationTransition(
		storeCtx,
		player,
		newCivPayload,
		transitionId,
		reason,
		profilePatch,
		expectedSourceCivId,
		expectedMergeCount
	)
end

function PlayerStateService.VerifyAuthoritativeRecord(player: Player): (boolean, any?)
	return SessionLockStore.VerifyAuthoritativeRecord(storeCtx, player)
end

function PlayerStateService.SyncFromAuthoritativeRecord(player: Player, record: any): boolean
	return SessionLockStore.SyncFromAuthoritativeRecord(storeCtx, player, record)
end

function PlayerStateService.QueryPersistedTransitionId(player: Player): (boolean, string?)
	local ok, rec = PlayerStateService.VerifyAuthoritativeRecord(player)
	if not ok or type(rec) ~= "table" then
		return false, nil
	end
	return true, rec.lastTransitionId
end

function PlayerStateService.GetAge(player: Player): number
	return state.playerAges[player.UserId] or 1
end

function PlayerStateService.CleanupPlayer(player: Player)
	state.playerAges[player.UserId] = nil
	state.loadStatus[player.UserId] = nil
	state.loadErrors[player.UserId] = nil
	state.playerInitialized[player.UserId] = nil
	state.sessionIds[player.UserId] = nil
	state.sessionRevisions[player.UserId] = nil
	state.persistentProfiles[player.UserId] = nil
	state.activeCivMeta[player.UserId] = nil
	state.lastTransitions[player.UserId] = nil
	state.transitionUnknownUsers[player.UserId] = nil
	state.civGenerations[player.UserId] = nil
	state.testSeededUsers[player.UserId] = nil
	state.saveInProgress[player.UserId] = nil
end

-- G7.0 Data-Driven Next Age Evaluation (kept in coordinator to avoid splitting multi-service age orchestration)
function PlayerStateService.EvaluateNextAge(player: Player)
	local currentAge = PlayerStateService.GetAge(player)
	local nextAgeDef = Config.AGES[currentAge + 1]
	local meta = state.activeCivMeta[player.UserId]
	if not nextAgeDef then
		return {
			currentAge = currentAge,
			nextAge = nil,
			nextAgeName = nil,
			maxAgeReached = true,
			requirements = {},
			allMet = false,
			canAdvance = false,
			cost = {},
			civilizationRunId = meta and meta.civilizationRunId or nil,
		}
	end

	local req = nextAgeDef.requirements or {}
	local items = {}
	local allMet = true
	local firstMissing: string? = nil

	local function addReq(id: string, label: string, cur: any, target: any, met: boolean)
		table.insert(items, { id = id, label = label, current = cur, target = target, met = met })
		if not met then
			allMet = false
			if not firstMissing then
				firstMissing = label
			end
		end
	end

	local reqCurAge = req.minCurrentAge or nextAgeDef.requiredCurrentAge or (nextAgeDef.id - 1)
	addReq("CurrentAge", string.format("Mevcut Çağ %d", reqCurAge), currentAge, reqCurAge, currentAge >= reqCurAge)

	if type(req.minMerge) == "number" and req.minMerge > 0 then
		local curMerge = PlayerStateService.GetMergeCount(player)
		addReq("MinMerge", string.format("En az Merge %d (%d/%d)", req.minMerge, curMerge, req.minMerge), curMerge, req.minMerge, curMerge >= req.minMerge)
	end

	local minHouses = req.minHouses or nextAgeDef.minHouses
	if type(minHouses) == "number" and minHouses > 0 then
		local hc = BuildingService.GetHouseCount(player)
		addReq("Houses", string.format("En az %d Ev (%d/%d)", minHouses, hc, minHouses), hc, minHouses, hc >= minHouses)
	end

	for _, bReq in ipairs(req.requiredBuildings or {}) do
		local minC = tonumber(bReq.minCount) or 1
		local minLv = tonumber(bReq.minLevel) or 1
		local cnt = BuildingService.GetBuildingCountAtMinLevel(player, bReq.id, minLv)
		local bDef = Config.BUILDINGS[bReq.id]
		local bName = if bDef then bDef.name else bReq.id
		local lbl = if minLv > 1
			then string.format("En az %d %s Lv.%d (%d/%d)", minC, bName, minLv, cnt, minC)
			else string.format("En az %d %s (%d/%d)", minC, bName, cnt, minC)
		addReq("Building_" .. bReq.id, lbl, cnt, minC, cnt >= minC)
	end

	for _, cReq in ipairs(req.minPlacedCampsByType or {}) do
		local minC = tonumber(cReq.minCount) or 1
		local cnt = BuildingService.GetPlacedCampCountByType(player, cReq.id)
		local cDef = Config.BUILDINGS[cReq.id]
		local cName = if cDef then cDef.name else cReq.id
		addReq("Camp_" .. cReq.id, string.format("En az %d %s (%d/%d)", minC, cName, cnt, minC), cnt, minC, cnt >= minC)
	end

	for _, sReq in ipairs(req.requiredSkills or {}) do
		local minLv = tonumber(sReq.minLevel) or 1
		local lv = SkillService.GetLevel(player, sReq.id)
		local sDef = Config.SKILLS[sReq.id]
		local sName = if sDef then sDef.displayName else sReq.id
		addReq("Skill_" .. sReq.id, string.format("%s Lv.%d (%d/%d)", sName, minLv, lv, minLv), lv, minLv, lv >= minLv)
	end

	local affordable = if type(nextAgeDef.cost) == "table" then EconomyService.CanAfford(player, nextAgeDef.cost) else true
	return {
		currentAge = currentAge,
		nextAge = nextAgeDef.id,
		nextAgeName = nextAgeDef.name,
		maxAgeReached = false,
		requirements = items,
		allMet = allMet,
		firstMissing = firstMissing,
		affordable = affordable,
		canAdvance = allMet and affordable,
		cost = nextAgeDef.cost or {},
		unlocks = nextAgeDef.unlocks,
		civilizationRunId = meta and meta.civilizationRunId or nil,
	}
end

function PlayerStateService.TryAdvanceAge(player: Player, expectedCurrentAge: any?, expectedSourceCivId: any?): (boolean, string?)
	if not PlayerStateService.IsSessionActive(player) or PlayerStateService.IsTransitionUnknown(player) then
		return false, "Kayıt oturumu aktif değil"
	end
	if EconomyService.IsLocked(player) then
		return false, "Oturum kilitli; çağ atlanamaz"
	end
	local currentAge = PlayerStateService.GetAge(player)
	-- G7.0 Duplicate / stale age advance protection
	if expectedCurrentAge ~= nil then
		if type(expectedCurrentAge) ~= "number" or expectedCurrentAge ~= currentAge then
			return false, string.format("Eski veya mükerrer çağ atlama isteği reddedildi (Mevcut: Çağ %d)", currentAge)
		end
	end
	if expectedSourceCivId ~= nil then
		local meta = state.activeCivMeta[player.UserId]
		if type(expectedSourceCivId) ~= "string" or not meta or expectedSourceCivId ~= meta.civilizationRunId then
			return false, "Eski medeniyete ait çağ atlama isteği reddedildi"
		end
	end

	local eval = PlayerStateService.EvaluateNextAge(player)
	if eval.maxAgeReached or not eval.nextAge then
		return false, "Zaten son çağdasın"
	end
	if not eval.allMet then
		return false, "Eksik çağ gereksinimi: " .. tostring(eval.firstMissing or "Gereksinimler tamamlanmadı")
	end

	local nextAgeDef = Config.AGES[eval.nextAge]
	if not EconomyService.TrySpend(player, nextAgeDef.cost or {}) then
		return false, "Çağ atlamak için yetersiz kaynak"
	end

	state.playerAges[player.UserId] = nextAgeDef.id
	local plot = PlotService.GetPlotForPlayer(player)
	if plot then
		PlotService.ApplyKeepAgeVisual(plot.plotId, nextAgeDef.id)
	end
	return true, nil
end

return PlayerStateService
