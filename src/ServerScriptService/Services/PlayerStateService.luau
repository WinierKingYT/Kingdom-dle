-- ServerScriptService/Services/PlayerStateService.luau
-- Schema-versioned DataStore persistence (v7: PersistentProfile + ActiveCivilization), atomic session-lock & transition safety, Studio isolation (W6.1)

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

local PlayerStateService = {}

local SCHEMA_VERSION = 7
-- P1.1 / W6: Isolate Studio test data from production player DataStore
local DATASTORE_NAME = if RunService:IsStudio() then "IdleKingdoms_Studio_V1" else "IdleKingdoms_V1"
local dataStore = nil
pcall(function()
	dataStore = DataStoreService:GetDataStore(DATASTORE_NAME)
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

local playerAges: { [number]: number } = {}
local loadStatus: { [number]: string } = {} -- "Loading" | "Loaded" | "NewPlayer" | "LockConflict" | "LoadFailed" | "SessionLost" | "NoFreePlot"
local loadErrors: { [number]: string } = {}
local playerInitialized: { [number]: boolean } = {}
local sessionIds: { [number]: string } = {}
local sessionRevisions: { [number]: number } = {}
local persistentProfiles: { [number]: PersistentProfile } = {}
local activeCivMeta: { [number]: ActiveCivMeta } = {}
local lastTransitions: { [number]: { id: string?, reason: string?, recentIds: { string }? } } = {}
local MAX_RECENT_TRANSITION_IDS = 12
local MAX_RECENT_REWARD_IDS = 32
local MAX_RECENT_DUEL_IDS = 32

local function normalizeBoundedIdList(rawList: any, cap: number): { string }
	local out: { string } = {}
	local seen: { [string]: boolean } = {}
	if type(rawList) == "table" then
		for _, v in ipairs(rawList) do
			if type(v) == "string" and v ~= "" and not seen[v] then
				seen[v] = true
				table.insert(out, v)
			end
		end
	end
	while #out > cap do
		table.remove(out, 1)
	end
	return out
end

local function normalizeRecentRewardIds(rawList: any): { string }
	return normalizeBoundedIdList(rawList, MAX_RECENT_REWARD_IDS)
end

local function normalizeRecentDuelIds(rawList: any): { string }
	return normalizeBoundedIdList(rawList, MAX_RECENT_DUEL_IDS)
end

local function sanitizeFirstClears(raw: any): { [string]: boolean }
	local out: { [string]: boolean } = {}
	if type(raw) == "table" then
		for k, v in pairs(raw) do
			if type(k) == "string" and k ~= "" and v == true then
				out[k] = true
			end
		end
	end
	return out
end

local function sanitizeEncounterCooldowns(raw: any): { [string]: number }
	local out: { [string]: number } = {}
	if type(raw) == "table" then
		for k, v in pairs(raw) do
			local ts = tonumber(v)
			if type(k) == "string" and k ~= "" and ts and ts == ts and ts > 0 then
				out[k] = math.floor(ts)
			end
		end
	end
	return out
end

local function sanitizeDuelStats(raw: any): DuelStats
	if type(raw) ~= "table" then
		return { wins = 0, losses = 0, draws = 0 }
	end
	local function nonNegInt(v: any): number
		local n = tonumber(v)
		if not n or n ~= n or math.abs(n) == math.huge or n < 0 then
			return 0
		end
		return math.floor(n)
	end
	return {
		wins = nonNegInt(raw.wins),
		losses = nonNegInt(raw.losses),
		draws = nonNegInt(raw.draws),
	}
end

local function sanitizeArenaStats(raw: any): ArenaStats
	if type(raw) ~= "table" then
		return { arenaWins = 0, arenaLosses = 0, arenaDraws = 0, arenaMatchesPlayed = 0 }
	end
	local function nonNegInt(v: any): number
		local n = tonumber(v)
		if not n or n ~= n or math.abs(n) == math.huge or n < 0 then
			return 0
		end
		return math.floor(n)
	end
	local w = nonNegInt(raw.arenaWins)
	local l = nonNegInt(raw.arenaLosses)
	local d = nonNegInt(raw.arenaDraws)
	local mp = math.max(nonNegInt(raw.arenaMatchesPlayed), w + l + d)
	return {
		arenaWins = w,
		arenaLosses = l,
		arenaDraws = d,
		arenaMatchesPlayed = mp,
	}
end

local function normalizeRecentTransitionIds(rawList: any, lastId: string?): { string }
	local out: { string } = {}
	local seen: { [string]: boolean } = {}
	if type(rawList) == "table" then
		for _, v in ipairs(rawList) do
			if type(v) == "string" and v ~= "" and not seen[v] then
				seen[v] = true
				table.insert(out, v)
			end
		end
	end
	if type(lastId) == "string" and lastId ~= "" and not seen[lastId] then
		table.insert(out, lastId)
	end
	while #out > MAX_RECENT_TRANSITION_IDS do
		table.remove(out, 1)
	end
	return out
end

local function appendRecentTransitionId(list: { string }?, trId: string): { string }
	local out = normalizeRecentTransitionIds(list, nil)
	for _, v in ipairs(out) do
		if v == trId then
			return out
		end
	end
	table.insert(out, trId)
	while #out > MAX_RECENT_TRANSITION_IDS do
		table.remove(out, 1)
	end
	return out
end
local transitionUnknownUsers: { [number]: boolean } = {}
local civGenerations: { [number]: number } = {}
local testSeededUsers: { [number]: boolean } = {}
local saveInProgress: { [number]: boolean } = {}
local onSessionLostCallback: ((Player, string) -> ())? = nil
local onPlayerLevelChangedCallback: ((Player, number) -> ())? = nil
local onSaveSucceededListeners: { (Player) -> () } = {}
local studioFaultInjector: ((string, number) -> (boolean, string?))? = nil
local serverWorldRunId: string = "World_" .. HttpService:GenerateGUID(false)
local SESSION_LOCK_TTL = 180 -- 3 min crash-recovery lease

local function getKey(userId: number): string
	return "player_" .. tostring(userId)
end

local function deepCopy(val: any): any
	if type(val) ~= "table" then
		return val
	end
	local copy = {}
	for k, v in pairs(val) do
		copy[k] = deepCopy(v)
	end
	return copy
end

local function defaultRNGData()
	return {
		collection = {
			Standard = true,
			WoodenSword = true,
			LeatherArmor = true,
			VillageKing = true,
			StandardWorker = true,
			StandardInfantry = true,
			StandardCavalry = true,
			StandardArcher = true,
			StandardMage = true,
			StandardHouse = true,
			StandardLumberCamp = true,
			StandardMiningCamp = true,
			StandardArcherTower = true,
			StandardMageTower = true,
		},
		activeVariant = "Standard",
		activeKing = "VillageKing",
		equipped = { Weapon = "WoodenSword", Armor = "LeatherArmor" },
		shards = 0,
	}
end

local function getXpRequiredForLevel(level: number): number
	local cfg = Config.PLAYER_LEVEL
	local maxLv = (cfg and cfg.MAX_LEVEL) or 50
	local lv = math.clamp(math.floor(tonumber(level) or 1), 1, maxLv)
	if lv >= maxLv then
		return 0
	end
	local baseXp = (cfg and cfg.XP_BASE) or 100
	local stepXp = (cfg and cfg.XP_STEP) or 50
	return baseXp + stepXp * (lv - 1)
end

local function ensureProfileDefaults(prof: any)
	if type(prof) ~= "table" then
		prof = {}
	end
	local maxLv = (Config.PLAYER_LEVEL and Config.PLAYER_LEVEL.MAX_LEVEL) or 50
	prof.mergeCount = math.max(0, math.floor(tonumber(prof.mergeCount) or 0))
	prof.playerLevel = math.clamp(math.floor(tonumber(prof.playerLevel) or 1), 1, maxLv)
	prof.playerXP = if prof.playerLevel >= maxLv then 0 else math.max(0, math.floor(tonumber(prof.playerXP) or 0))
	prof.highestTowerFloor = math.max(0, math.floor(tonumber(prof.highestTowerFloor) or 0))
	prof.encounterFirstClears = sanitizeFirstClears(prof.encounterFirstClears)
	prof.recentRewardIds = normalizeRecentRewardIds(prof.recentRewardIds)
	prof.recentDuelIds = normalizeRecentDuelIds(prof.recentDuelIds)
	prof.encounterCooldowns = sanitizeEncounterCooldowns(prof.encounterCooldowns)
	prof.duelStats = sanitizeDuelStats(prof.duelStats)
	prof.arenaStats = sanitizeArenaStats(prof.arenaStats)
	if type(prof.permanentUnlocks) ~= "table" then
		prof.permanentUnlocks = {}
	end
	if type(prof.rng) ~= "table" then
		prof.rng = defaultRNGData()
	else
		prof.rng.collection = if type(prof.rng.collection) == "table" then prof.rng.collection else { Standard = true }
		prof.rng.collection.Standard = true
		prof.rng.collection.WoodenSword = true
		prof.rng.collection.LeatherArmor = true
		prof.rng.collection.VillageKing = true
		prof.rng.collection.StandardWorker = true
		prof.rng.collection.StandardInfantry = true
		prof.rng.collection.StandardCavalry = true
		prof.rng.collection.StandardHouse = true
		prof.rng.collection.StandardLumberCamp = true
		prof.rng.collection.StandardMiningCamp = true
		prof.rng.activeVariant = if type(prof.rng.activeVariant) == "string" then prof.rng.activeVariant else "Standard"
		prof.rng.activeKing = if type(prof.rng.activeKing) == "string" and Config.RNG.KINGS[prof.rng.activeKing] then prof.rng.activeKing else "VillageKing"
		prof.rng.equipped = if type(prof.rng.equipped) == "table" then prof.rng.equipped else { Weapon = "WoodenSword", Armor = "LeatherArmor" }
		prof.rng.shards = math.max(0, math.floor(tonumber(prof.rng.shards) or 0))
	end
	return prof
end

local function ensureCivDefaults(civ: any, fallbackWorldId: string, fallbackSavedAt: number)
	if type(civ) ~= "table" then
		civ = {}
	end
	if type(civ.worldRunId) ~= "string" or civ.worldRunId == "" then
		civ.worldRunId = fallbackWorldId
	end
	if type(civ.civilizationRunId) ~= "string" or civ.civilizationRunId == "" then
		civ.civilizationRunId = "Civ_" .. HttpService:GenerateGUID(false)
	end
	civ.age = math.clamp(math.floor(tonumber(civ.age) or 1), 1, #Config.AGES)
	if type(civ.resources) == "table" then
		for _, resId in ipairs(Config.CURRENCIES or { "Wood", "Stone", "Food", "Gold", "IronOre", "Iron" }) do
			if type(civ.resources[resId]) ~= "number" then
				civ.resources[resId] = 0
			end
		end
	end
	civ.passiveIncome = if type(civ.passiveIncome) == "table" then civ.passiveIncome else { fractionalGold = 0 }
	civ.buildings = if type(civ.buildings) == "table" then civ.buildings else {}
	civ.camps = if type(civ.camps) == "table" then civ.camps else {}
	civ.defenses = if type(civ.defenses) == "table" then civ.defenses else {}
	civ.civilizationSkills = if type(civ.civilizationSkills) == "table" then civ.civilizationSkills else {}
	civ.productionJobs = if type(civ.productionJobs) == "table" then civ.productionJobs else {}
	civ.workers = if type(civ.workers) == "table" then civ.workers else {}
	civ.combat = if type(civ.combat) == "table" then civ.combat else { campConquered = false, soldiers = {} }
	civ.worldBonuses = if type(civ.worldBonuses) == "table" then civ.worldBonuses else {}
	civ.lastSavedAt = tonumber(civ.lastSavedAt) or fallbackSavedAt
	civ.lastOfflineRewardedAt = tonumber(civ.lastOfflineRewardedAt) or 0
	return civ
end

-- Idempotent schema migration (v1 -> v7). NEVER silently downgrades a newer unsupported schema version.
local function migrateSave(data: any): (any?, string?)
	if data == nil then
		return nil, nil
	end
	if type(data) ~= "table" then
		return nil, "Geçersiz kayıt biçimi"
	end

	local ver = tonumber(data.schemaVersion) or 1
	if ver > SCHEMA_VERSION then
		return nil, string.format("Desteklenmeyen gelecek kayıt sürümü (v%d > v%d)", ver, SCHEMA_VERSION)
	end

	if ver < 2 then
		data.combat = data.combat or { campConquered = false, soldiers = {} }
		data.rng = data.rng or { collection = { Standard = true }, activeVariant = "Standard", shards = 0 }
		data.schemaVersion = 2
	end
	if ver < 3 then
		data.rng = data.rng or { collection = { Standard = true }, activeVariant = "Standard", shards = 0 }
		data.rng.collection = data.rng.collection or { Standard = true }
		data.rng.collection.WoodenSword = true
		data.rng.collection.LeatherArmor = true
		data.rng.equipped = data.rng.equipped or { Weapon = "WoodenSword", Armor = "LeatherArmor" }
		data.schemaVersion = 3
	end
	if ver < 4 then
		data.civilizationSkills = data.civilizationSkills or {}
		data.schemaVersion = 4
	end
	if ver < 5 then
		if type(data.resources) == "table" and type(data.resources.Gold) ~= "number" then
			data.resources.Gold = 0
		end
		data.passiveIncome = data.passiveIncome or { fractionalGold = 0 }
		data.schemaVersion = 5
	end
	if ver < 6 then
		data.defenses = data.defenses or {}
		data.schemaVersion = 6
	end
	if ver < 7 then
		-- W6.1: Logical separation into persistentProfile + activeCivilization inside the single atomic record
		local existingProf = if type(data.persistentProfile) == "table" then data.persistentProfile else {}
		if existingProf.rng == nil and type(data.rng) == "table" then
			existingProf.rng = data.rng
		end
		data.persistentProfile = ensureProfileDefaults(existingProf)

		local hasLegacyCiv = (data.resources ~= nil or data.buildings ~= nil or data.age ~= nil or data.workers ~= nil)
		if type(data.activeCivilization) == "table" then
			data.activeCivilization = ensureCivDefaults(data.activeCivilization, "LegacyWorld_1", tonumber(data.lastSavedAt) or os.time())
		elseif hasLegacyCiv then
			data.activeCivilization = ensureCivDefaults({
				worldRunId = "LegacyWorld_1",
				civilizationRunId = "Civ_" .. HttpService:GenerateGUID(false),
				plotId = nil,
				age = data.age or 1,
				resources = data.resources,
				passiveIncome = data.passiveIncome,
				buildings = data.buildings,
				camps = data.camps,
				defenses = data.defenses,
				civilizationSkills = data.civilizationSkills,
				workers = data.workers,
				combat = data.combat,
				worldBonuses = {},
				lastSavedAt = tonumber(data.lastSavedAt) or os.time(),
				lastOfflineRewardedAt = 0,
				lastOfflineCivRunId = nil,
			}, "LegacyWorld_1", tonumber(data.lastSavedAt) or os.time())
		end

		-- Clean legacy top-level duplicates after wrapping
		data.age = nil
		data.resources = nil
		data.passiveIncome = nil
		data.buildings = nil
		data.camps = nil
		data.defenses = nil
		data.civilizationSkills = nil
		data.workers = nil
		data.rng = nil
		data.combat = nil
		data.schemaVersion = 7
	else
		-- Already v7: fill missing optional defaults without mutating existing Merge/RNG/IDs
		if type(data.persistentProfile) == "table" then
			data.persistentProfile = ensureProfileDefaults(data.persistentProfile)
		end
		if type(data.activeCivilization) == "table" then
			data.activeCivilization = ensureCivDefaults(data.activeCivilization, serverWorldRunId, tonumber(data.lastSavedAt) or os.time())
		end
	end

	return data, nil
end

function PlayerStateService.MigrateSavePreview(rawData: any): (any?, string?)
	return migrateSave(deepCopy(rawData))
end

local function computeOfflineGain(savedData: any): { seconds: number, Wood: number, Stone: number, Food: number }
	local zero = { seconds = 0, Wood = 0, Stone = 0, Food = 0 }
	if type(savedData) ~= "table" then
		return zero
	end

	local civ = if type(savedData.activeCivilization) == "table" then savedData.activeCivilization else savedData
	local savedAt = tonumber(civ.lastSavedAt) or tonumber(savedData.lastSavedAt)
	if not savedAt or type(civ.workers) ~= "table" then
		return zero
	end

	-- W6 Section 16: Never reward the same offline period twice or leak previous civilization offline gains
	local lastRewardedAt = tonumber(civ.lastOfflineRewardedAt) or 0
	if lastRewardedAt >= savedAt and (civ.civilizationRunId == nil or civ.lastOfflineCivRunId == civ.civilizationRunId) then
		return zero
	end

	local elapsed = math.max(0, os.time() - savedAt)
	if elapsed < 15 then
		return zero
	end

	local capped = math.min(elapsed, Config.OFFLINE.MAX_SECONDS)
	local minutes = capped / 60
	local eff = Config.OFFLINE.EFFICIENCY

	local rngData = (type(savedData.persistentProfile) == "table" and savedData.persistentProfile.rng) or savedData.rng
	local activeVarId = rngData and rngData.activeVariant or "Standard"
	local varDef = Config.RNG.KEEP_VARIANTS[activeVarId] or Config.RNG.KEEP_VARIANTS.Standard
	local prodMult = varDef.modifiers.productionMult or 1.0

	local wood, stone, food = 0, 0, 0
	for _, w in ipairs(civ.workers) do
		local resType = w.assignedResourceType
		if not resType and w.targetResourceId and Config.RESOURCE_NODES[w.targetResourceId] then
			resType = Config.RESOURCE_NODES[w.targetResourceId].resourceType
		end
		if resType then
			local isDepletable = (resType == "Wood" or resType == "Stone")
			if isDepletable and not Config.OFFLINE.ALLOW_DEPLETABLE then
				continue
			end
			local rate = Config.OFFLINE.RATES_PER_MIN[resType] or 0
			local gained = math.floor(minutes * rate * eff * prodMult)
			if resType == "Wood" then
				wood += gained
			elseif resType == "Stone" then
				stone += gained
			elseif resType == "Food" then
				food += gained
			end
		end
	end

	-- Offline Gold is explicitly disabled in W6 (never returned)
	return { seconds = capped, Wood = wood, Stone = stone, Food = food }
end

function PlayerStateService.ComputeOfflineGain(savedData: any): { seconds: number, Wood: number, Stone: number, Food: number }
	return computeOfflineGain(savedData)
end

function PlayerStateService.SetServerWorldRunId(worldRunId: string)
	if type(worldRunId) == "string" and worldRunId ~= "" then
		serverWorldRunId = worldRunId
	end
end

function PlayerStateService.GetServerWorldRunId(): string
	return serverWorldRunId
end

function PlayerStateService.SetStudioFaultInjector(fn: ((string, number) -> (boolean, string?))?)
	if not RunService:IsStudio() then
		return
	end
	studioFaultInjector = fn
end

local function checkFault(phase: string, userId: number): (boolean, string?)
	if RunService:IsStudio() and studioFaultInjector then
		return studioFaultInjector(phase, userId)
	end
	return false, nil
end

function PlayerStateService.SetOnSessionLost(cb: (Player, string) -> ())
	onSessionLostCallback = cb
end

function PlayerStateService.SetOnPlayerLevelChanged(cb: ((Player, number) -> ())?)
	onPlayerLevelChangedCallback = cb
end

function PlayerStateService.AddOnSaveSucceededListener(cb: (Player) -> ())
	table.insert(onSaveSucceededListeners, cb)
end

function PlayerStateService.IsSaveInProgress(player: Player): boolean
	return saveInProgress[player.UserId] == true
end

function PlayerStateService.GetXpRequiredForNextLevel(level: number): number
	return getXpRequiredForLevel(level)
end

function PlayerStateService.GetPlayerLevel(player: Player): number
	local prof = persistentProfiles[player.UserId]
	return if prof then prof.playerLevel else 1
end

function PlayerStateService.GetPlayerXP(player: Player): number
	local prof = persistentProfiles[player.UserId]
	return if prof then prof.playerXP else 0
end

function PlayerStateService.GetHighestTowerFloor(player: Player): number
	local prof = persistentProfiles[player.UserId]
	return if prof then (prof.highestTowerFloor or 0) else 0
end

-- G8.0 / G8.2 Backward-compatible persistent PvP duel statistics (wins / losses / draws; zero economic payout)
function PlayerStateService.GetDuelStats(player: Player): DuelStats
	local prof = persistentProfiles[player.UserId]
	return sanitizeDuelStats(prof and prof.duelStats or nil)
end

-- G9.4-C Backward-compatible persistent CollectionArena competitive statistics (zero economic payout)
function PlayerStateService.GetArenaStats(player: Player): ArenaStats
	local prof = persistentProfiles[player.UserId]
	return sanitizeArenaStats(prof and prof.arenaStats or nil)
end

local function makeModeScopedDuelKey(duelRunId: string, gameMode: string?): string
	if type(gameMode) == "string" and gameMode ~= "" then
		return gameMode .. ":" .. duelRunId
	end
	return duelRunId
end

function PlayerStateService.HasProcessedDuelId(player: Player, duelRunId: string, gameMode: string?): boolean
	if type(duelRunId) ~= "string" or duelRunId == "" then
		return false
	end
	local prof = persistentProfiles[player.UserId]
	if not prof or type(prof.recentDuelIds) ~= "table" then
		return false
	end
	local scoped = if type(gameMode) == "string" and gameMode ~= "" then makeModeScopedDuelKey(duelRunId, gameMode) else nil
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
	local key = makeModeScopedDuelKey(duelRunId, gameMode)
	if type(duelRunId) ~= "string" or duelRunId == "" or #key > 96 then
		return false
	end
	local prof = persistentProfiles[player.UserId]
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
	while #prof.recentDuelIds > MAX_RECENT_DUEL_IDS do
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
	local prof = persistentProfiles[player.UserId]
	if not prof then
		return false
	end
	if PlayerStateService.HasProcessedDuelId(player, duelRunId, "CollectionArena") then
		return false
	end
	if not PlayerStateService.RecordProcessedDuelId(player, duelRunId, "CollectionArena") then
		return false
	end
	prof.arenaStats = sanitizeArenaStats(prof.arenaStats)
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
	local prof = persistentProfiles[player.UserId]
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
	prof.duelStats = sanitizeDuelStats(prof.duelStats)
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
	local prof = persistentProfiles[player.UserId]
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
	local prof = persistentProfiles[player.UserId]
	return prof ~= nil and type(milestoneId) == "string" and prof.encounterFirstClears ~= nil and prof.encounterFirstClears[milestoneId] == true
end

function PlayerStateService.MarkEncounterFirstClear(player: Player, milestoneId: string): boolean
	if not PlayerStateService.IsSessionActive(player) or PlayerStateService.IsTransitionUnknown(player) then
		return false
	end
	if type(milestoneId) ~= "string" or milestoneId == "" then
		return false
	end
	local prof = persistentProfiles[player.UserId]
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
	local prof = persistentProfiles[player.UserId]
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
	local prof = persistentProfiles[player.UserId]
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
	while #prof.recentRewardIds > MAX_RECENT_REWARD_IDS do
		table.remove(prof.recentRewardIds, 1)
	end
	return true
end

function PlayerStateService.GetEncounterCooldownRemaining(player: Player, encounterId: string): number
	local prof = persistentProfiles[player.UserId]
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
	local prof = persistentProfiles[player.UserId]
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
	local prof = persistentProfiles[player.UserId]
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
	local prof = persistentProfiles[userId]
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
		persistentProfiles[userId] = prof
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
		local req = getXpRequiredForLevel(prof.playerLevel)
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
	if levelsGained > 0 and onPlayerLevelChangedCallback then
		onPlayerLevelChangedCallback(player, prof.playerLevel)
	end

	return true, nil, {
		xpGained = gained,
		levelsGained = levelsGained,
		playerLevel = prof.playerLevel,
		playerXP = prof.playerXP,
		nextLevelXP = getXpRequiredForLevel(prof.playerLevel),
	}
end

function PlayerStateService.GetDataStoreName(): string
	return DATASTORE_NAME
end

function PlayerStateService.GetSchemaVersion(): number
	return SCHEMA_VERSION
end

function PlayerStateService.IsSessionActive(player: Player): boolean
	local st = loadStatus[player.UserId]
	return (st == "Loaded" or st == "NewPlayer") and sessionIds[player.UserId] ~= nil
end

function PlayerStateService.MarkInitialized(player: Player)
	playerInitialized[player.UserId] = true
end

function PlayerStateService.IsInitialized(player: Player): boolean
	return playerInitialized[player.UserId] == true
end

function PlayerStateService.GetLoadStatus(player: Player): (string, string?)
	return loadStatus[player.UserId] or "Unloaded", loadErrors[player.UserId]
end

function PlayerStateService.GetPersistentProfile(player: Player): PersistentProfile
	local prof = persistentProfiles[player.UserId]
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
		encounterFirstClears = sanitizeFirstClears(prof.encounterFirstClears),
		recentRewardIds = normalizeRecentRewardIds(prof.recentRewardIds),
		recentDuelIds = normalizeRecentDuelIds(prof.recentDuelIds),
		encounterCooldowns = sanitizeEncounterCooldowns(prof.encounterCooldowns),
		duelStats = sanitizeDuelStats(prof.duelStats),
		arenaStats = sanitizeArenaStats(prof.arenaStats),
		permanentUnlocks = unlocksCopy,
	}
end

function PlayerStateService.GetMergeCount(player: Player): number
	local prof = persistentProfiles[player.UserId]
	return if prof then prof.mergeCount else 0
end

function PlayerStateService.GetActiveCivilizationMeta(player: Player): ActiveCivMeta?
	local meta = activeCivMeta[player.UserId]
	if not meta then
		return nil
	end
	return {
		worldRunId = meta.worldRunId,
		civilizationRunId = meta.civilizationRunId,
		plotId = meta.plotId,
		worldBonuses = deepCopy(meta.worldBonuses),
		lastOfflineRewardedAt = meta.lastOfflineRewardedAt,
		lastOfflineCivRunId = meta.lastOfflineCivRunId,
	}
end

function PlayerStateService.GetLastTransitionId(player: Player): string?
	local tr = lastTransitions[player.UserId]
	return tr and tr.id or nil
end

function PlayerStateService.HasProcessedTransitionId(player: Player, transitionId: string): boolean
	if type(transitionId) ~= "string" or transitionId == "" then
		return false
	end
	local tr = lastTransitions[player.UserId]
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
	return sessionRevisions[player.UserId] or 0
end

function PlayerStateService.GetCivGeneration(player: Player): number
	return civGenerations[player.UserId] or 0
end

function PlayerStateService.IsTransitionUnknown(player: Player): boolean
	return transitionUnknownUsers[player.UserId] == true
end

function PlayerStateService.ClearTransitionUnknown(player: Player)
	transitionUnknownUsers[player.UserId] = nil
end

-- Mark a Studio test session so seeded test resources never overwrite real/Studio DataStore saves (G0.1 / P1.1)
function PlayerStateService.MarkTestSession(player: Player)
	testSeededUsers[player.UserId] = true
end

function PlayerStateService.IsTestSession(player: Player): boolean
	return testSeededUsers[player.UserId] == true
end

-- G6.4 Snapshot/Restore persistent profile fields for transactional rollback on partial reward failure
function PlayerStateService.SnapshotPersistentProfile(player: Player): any?
	local prof = persistentProfiles[player.UserId]
	return if prof then deepCopy(prof) else nil
end

function PlayerStateService.RestorePersistentProfileSnapshot(player: Player, snap: any?)
	if type(snap) == "table" then
		persistentProfiles[player.UserId] = deepCopy(snap)
	end
end

function PlayerStateService.LoadPlayer(player: Player, maxRetries: number?): (string, any?, any?, string?)
	local userId = player.UserId
	playerAges[userId] = 1
	loadStatus[userId] = "Loading"
	loadErrors[userId] = nil
	playerInitialized[userId] = nil
	testSeededUsers[userId] = nil
	persistentProfiles[userId] = nil
	activeCivMeta[userId] = nil
	lastTransitions[userId] = nil
	transitionUnknownUsers[userId] = nil
	civGenerations[userId] = (civGenerations[userId] or 0) + 1
	sessionIds[userId] = HttpService:GenerateGUID(false)

	if not dataStore then
		loadStatus[userId] = "LoadFailed"
		loadErrors[userId] = "DataStore erişilemiyor"
		return "LoadFailed", nil, nil, loadErrors[userId]
	end

	local mySession = sessionIds[userId]
	local retries = if type(maxRetries) == "number" then math.max(0, math.floor(maxRetries)) else 2
	local loadedData: any = nil
	local computedOfflineGain: any = nil
	local hadExisting = false
	local lockConflict = false
	local migrationErr: string? = nil
	local lastErr: string? = nil

	for attempt = 0, retries do
		loadedData = nil
		computedOfflineGain = nil
		hadExisting = false
		lockConflict = false
		migrationErr = nil
		local now = os.time()

		local faultHit, faultMsg = checkFault("LoadError", userId)
		local ok, result
		if faultHit then
			ok, result = false, faultMsg or "Enjekte DataStore yükleme hatası"
		else
			ok, result = pcall(function()
				return dataStore:UpdateAsync(getKey(userId), function(oldData)
					if type(oldData) == "table" and oldData.sessionId and oldData.sessionId ~= mySession then
						if (tonumber(oldData.sessionLockExpiresAt) or 0) > now then
							lockConflict = true
							return nil -- Another live session owns this player's save
						end
					end

					local migFault, migFaultMsg = checkFault("MigrationError", userId)
					if migFault then
						migrationErr = migFaultMsg or "Enjekte migration hatası"
						return nil -- Abort without touching stored record
					end

					local migrated, mErr = migrateSave(oldData)
					if mErr then
						migrationErr = mErr
						return nil -- Unsupported future schema or corrupt format: preserve existing record untouched
					end

					local nextRev = (type(migrated) == "table" and tonumber(migrated.saveRevision) or 0) + 1
					sessionRevisions[userId] = nextRev

					if type(migrated) == "table" and type(migrated.activeCivilization) == "table"
						and (migrated.activeCivilization.resources ~= nil or migrated.activeCivilization.buildings ~= nil or migrated.activeCivilization.age ~= nil)
					then
						hadExisting = true
						-- W6.3 Section 4: Compute & atomically stamp offline Food award inside UpdateAsync so a crash before autosave can NEVER double-grant
						local offGain = computeOfflineGain(migrated)
						computedOfflineGain = offGain
						if offGain.Wood > 0 or offGain.Stone > 0 or offGain.Food > 0 then
							local civ = migrated.activeCivilization
							civ.lastOfflineRewardedAt = tonumber(civ.lastSavedAt) or now
							civ.lastOfflineCivRunId = civ.civilizationRunId
						end
						loadedData = migrated
						migrated.sessionId = mySession
						migrated.sessionLockExpiresAt = now + SESSION_LOCK_TTL
						migrated.saveRevision = nextRev
						return migrated
					else
						hadExisting = false
						local freshProf = if type(migrated) == "table" and type(migrated.persistentProfile) == "table"
							then ensureProfileDefaults(migrated.persistentProfile)
							else ensureProfileDefaults({})
						local freshRecord = {
							schemaVersion = SCHEMA_VERSION,
							sessionId = mySession,
							sessionLockExpiresAt = now + SESSION_LOCK_TTL,
							saveRevision = nextRev,
							lastSavedAt = now,
							lastTransitionId = if type(migrated) == "table" then migrated.lastTransitionId else nil,
							lastTransitionReason = if type(migrated) == "table" then migrated.lastTransitionReason else nil,
							recentTransitionIds = if type(migrated) == "table" then normalizeRecentTransitionIds(migrated.recentTransitionIds, migrated.lastTransitionId) else {},
							persistentProfile = freshProf,
						}
						loadedData = freshRecord
						return freshRecord
					end
				end)
			end)
		end

		if ok and not lockConflict and not migrationErr and result ~= nil then
			if hadExisting and type(loadedData) == "table" then
				local prof = ensureProfileDefaults(loadedData.persistentProfile)
				local civ = loadedData.activeCivilization
				persistentProfiles[userId] = {
					mergeCount = prof.mergeCount,
					playerLevel = prof.playerLevel,
					playerXP = prof.playerXP,
					highestTowerFloor = prof.highestTowerFloor or 0,
					encounterFirstClears = sanitizeFirstClears(prof.encounterFirstClears),
					recentRewardIds = normalizeRecentRewardIds(prof.recentRewardIds),
					recentDuelIds = normalizeRecentDuelIds(prof.recentDuelIds),
					encounterCooldowns = sanitizeEncounterCooldowns(prof.encounterCooldowns),
					duelStats = sanitizeDuelStats(prof.duelStats),
					arenaStats = sanitizeArenaStats(prof.arenaStats),
					permanentUnlocks = deepCopy(prof.permanentUnlocks),
				}
				local offlineGain = computedOfflineGain or { seconds = 0, Wood = 0, Stone = 0, Food = 0 }
				activeCivMeta[userId] = {
					worldRunId = civ.worldRunId,
					civilizationRunId = civ.civilizationRunId,
					plotId = tonumber(civ.plotId),
					worldBonuses = deepCopy(civ.worldBonuses or {}),
					lastOfflineRewardedAt = tonumber(civ.lastOfflineRewardedAt) or 0,
					lastOfflineCivRunId = civ.lastOfflineCivRunId,
				}
				lastTransitions[userId] = {
					id = loadedData.lastTransitionId,
					reason = loadedData.lastTransitionReason,
					recentIds = normalizeRecentTransitionIds(loadedData.recentTransitionIds, loadedData.lastTransitionId),
				}
				loadStatus[userId] = "Loaded"
				playerAges[userId] = math.clamp(tonumber(civ.age) or 1, 1, #Config.AGES)
				return "Loaded", loadedData, offlineGain, nil
			else
				local prof = if type(loadedData) == "table" and type(loadedData.persistentProfile) == "table"
					then ensureProfileDefaults(loadedData.persistentProfile)
					else ensureProfileDefaults({})
				persistentProfiles[userId] = {
					mergeCount = prof.mergeCount,
					playerLevel = prof.playerLevel,
					playerXP = prof.playerXP,
					highestTowerFloor = prof.highestTowerFloor or 0,
					encounterFirstClears = sanitizeFirstClears(prof.encounterFirstClears),
					recentRewardIds = normalizeRecentRewardIds(prof.recentRewardIds),
					recentDuelIds = normalizeRecentDuelIds(prof.recentDuelIds),
					encounterCooldowns = sanitizeEncounterCooldowns(prof.encounterCooldowns),
					duelStats = sanitizeDuelStats(prof.duelStats),
					arenaStats = sanitizeArenaStats(prof.arenaStats),
					permanentUnlocks = deepCopy(prof.permanentUnlocks),
				}
				local newCivId = "Civ_" .. HttpService:GenerateGUID(false)
				activeCivMeta[userId] = {
					worldRunId = serverWorldRunId,
					civilizationRunId = newCivId,
					plotId = nil,
					worldBonuses = {},
					lastOfflineRewardedAt = now,
					lastOfflineCivRunId = newCivId,
				}
				lastTransitions[userId] = {
					id = if type(loadedData) == "table" then loadedData.lastTransitionId else nil,
					reason = if type(loadedData) == "table" then loadedData.lastTransitionReason else nil,
					recentIds = if type(loadedData) == "table" then normalizeRecentTransitionIds(loadedData.recentTransitionIds, loadedData.lastTransitionId) else {},
				}
				loadStatus[userId] = "NewPlayer"
				return "NewPlayer", nil, nil, nil
			end
		end

		if migrationErr then
			lastErr = migrationErr
			break -- Deterministic migration/schema error: do not retry
		end
		lastErr = if lockConflict then "Kayıt başka bir aktif oturum tarafından kilitli" else tostring(result or "Veri yükleme başarısız")
		if attempt < retries then
			task.wait(1.0)
		end
	end

	local finalStatus = if lockConflict then "LockConflict" else "LoadFailed"
	loadStatus[userId] = finalStatus
	loadErrors[userId] = lastErr
	sessionIds[userId] = nil
	warn("[IdleKingdoms] DataStore load/lock failed for", player.Name, finalStatus, lastErr)
	return finalStatus, nil, nil, lastErr
end

-- P2.1: Safely release ONLY the DataStore session lock without touching any saved progression data
function PlayerStateService.ReleaseSessionLockOnly(player: Player): (boolean, string?)
	local userId = player.UserId
	if not dataStore then
		return false, "DataStore erişilemiyor"
	end
	local mySession = sessionIds[userId]
	local myRev = sessionRevisions[userId]
	if not mySession or not myRev then
		return false, "Bırakılacak aktif oturum kilidi yok"
	end
	if saveInProgress[userId] then
		local waited = 0
		while saveInProgress[userId] and waited < 5 do
			task.wait(0.1)
			waited += 0.1
		end
		if saveInProgress[userId] then
			return false, "Devam eden kayıt zaman aşımına uğradı"
		end
	end

	saveInProgress[userId] = true
	local abortedByConflict = false
	local ok, result = pcall(function()
		return dataStore:UpdateAsync(getKey(userId), function(oldData)
			if type(oldData) ~= "table" then
				return nil
			end
			local oldRev = tonumber(oldData.saveRevision) or 0
			if oldRev > myRev or oldData.sessionId ~= mySession then
				abortedByConflict = true
				return nil
			end
			oldData.sessionId = nil
			oldData.sessionLockExpiresAt = 0
			return oldData
		end)
	end)
	saveInProgress[userId] = nil

	if abortedByConflict then
		return false, "Oturum sahipliği uyuşmuyor; kilit bırakılmadı"
	end
	if not ok or result == nil then
		local errMsg = tostring(result or "Kilit bırakma UpdateAsync başarısız")
		warn("[IdleKingdoms] ReleaseSessionLockOnly failed for", player.Name, errMsg)
		return false, errMsg
	end
	-- Once lock is released, this session can never write snapshots again (W6 Section 14)
	sessionIds[userId] = nil
	return true, nil
end

local function buildPersistentProfilePayload(player: Player)
	local prof = persistentProfiles[player.UserId] or {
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
	return {
		mergeCount = prof.mergeCount,
		playerLevel = prof.playerLevel,
		playerXP = prof.playerXP or 0,
		highestTowerFloor = prof.highestTowerFloor or 0,
		encounterFirstClears = sanitizeFirstClears(prof.encounterFirstClears),
		recentRewardIds = normalizeRecentRewardIds(prof.recentRewardIds),
		recentDuelIds = normalizeRecentDuelIds(prof.recentDuelIds),
		encounterCooldowns = sanitizeEncounterCooldowns(prof.encounterCooldowns),
		duelStats = sanitizeDuelStats(prof.duelStats),
		arenaStats = sanitizeArenaStats(prof.arenaStats),
		rng = RNGService.Serialize(player) or defaultRNGData(),
		permanentUnlocks = deepCopy(prof.permanentUnlocks),
	}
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
	local meta = activeCivMeta[userId]
	if not meta then
		local newCid = "Civ_" .. HttpService:GenerateGUID(false)
		meta = {
			worldRunId = serverWorldRunId,
			civilizationRunId = newCid,
			plotId = plot and plot.plotId or nil,
			worldBonuses = {},
			lastOfflineRewardedAt = 0,
			lastOfflineCivRunId = nil,
		}
		activeCivMeta[userId] = meta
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
		age = playerAges[userId] or 1,
		resources = resPayload,
		passiveIncome = PassiveIncomeService.Serialize(player),
		buildings = BuildingService.SerializeBuildings(player),
		camps = BuildingService.SerializeCamps(player),
		defenses = BuildingService.SerializeDefenses(player),
		civilizationSkills = SkillService.Serialize(player),
		productionJobs = ProductionService.Serialize(player),
		workers = savedWorkers,
		combat = CombatService.Serialize(player),
		worldBonuses = deepCopy(meta.worldBonuses or {}),
		lastSavedAt = now,
		lastOfflineRewardedAt = meta.lastOfflineRewardedAt,
		lastOfflineCivRunId = meta.lastOfflineCivRunId,
	}
end

function PlayerStateService.SavePlayer(player: Player, releaseLock: boolean?): (boolean, string?)
	local userId = player.UserId
	if not dataStore then
		return false, "DataStore erişilemiyor"
	end
	if not PlayerStateService.IsSessionActive(player) then
		return false, "Aktif kayıt oturumu yok"
	end
	if not playerInitialized[userId] then
		return false, "Oyuncu servisleri başlatılmadığı için ilerleme kaydı engellendi"
	end
	if transitionUnknownUsers[userId] then
		return false, "Belirsiz geçiş durumu doğrulanmadan kayıt yapılamaz"
	end
	if testSeededUsers[userId] then
		if releaseLock then
			PlayerStateService.ReleaseSessionLockOnly(player)
		end
		return false, "Test oturumu kaydedilmez"
	end

	-- Serialize overlapping autosave vs exit save (P1.1)
	if saveInProgress[userId] then
		if not releaseLock then
			return false, "Kayıt işlemi zaten devam ediyor"
		end
		local waited = 0
		while saveInProgress[userId] and waited < 5 do
			task.wait(0.1)
			waited += 0.1
		end
		if saveInProgress[userId] then
			return false, "Önceki kayıt zaman aşımına uğradı"
		end
	end

	local timeoutFault, timeoutMsg = checkFault("SaveTimeout", userId)
	if timeoutFault then
		return false, timeoutMsg or "Önceki kayıt zaman aşımına uğradı (simüle)"
	end

	if not PlayerStateService.IsSessionActive(player) then
		return false, "Oturum sahipliği kaybedildi"
	end

	saveInProgress[userId] = true

	local mySession = sessionIds[userId]
	local myRev = sessionRevisions[userId] or 1
	local now = os.time()
	local tr = lastTransitions[userId]
	local payload = {
		schemaVersion = SCHEMA_VERSION,
		sessionId = if releaseLock then nil else mySession,
		sessionLockExpiresAt = if releaseLock then 0 else (now + SESSION_LOCK_TTL),
		saveRevision = myRev,
		lastSavedAt = now,
		lastTransitionId = tr and tr.id or nil,
		lastTransitionReason = tr and tr.reason or nil,
		recentTransitionIds = tr and tr.recentIds or {},
		persistentProfile = buildPersistentProfilePayload(player),
		activeCivilization = buildActiveCivilizationPayload(player, now),
	}

	local abortedByConflict = false
	local saveFault, saveFaultMsg = checkFault("SaveError", userId)
	local ok, result
	if saveFault then
		ok, result = false, saveFaultMsg or "Enjekte DataStore kayıt hatası"
	else
		ok, result = pcall(function()
			return dataStore:UpdateAsync(getKey(userId), function(oldData)
				if type(oldData) == "table" then
					local oldRev = tonumber(oldData.saveRevision) or 0
					if oldRev > myRev then
						abortedByConflict = true
						return nil
					end
					if oldData.sessionId and oldData.sessionId ~= mySession and (tonumber(oldData.sessionLockExpiresAt) or 0) > now then
						abortedByConflict = true
						return nil
					end
					if oldData.sessionId == nil and releaseLock ~= true and oldRev == myRev then
						-- Lock already released by another path
						abortedByConflict = true
						return nil
					end
				end
				return payload
			end)
		end)
	end
	saveInProgress[userId] = nil

	if abortedByConflict then
		loadStatus[userId] = "SessionLost"
		loadErrors[userId] = "Oturum sahipliği kaybedildi"
		sessionIds[userId] = nil
		EconomyService.LockPlayer(player)
		warn("[IdleKingdoms] Session ownership lost during save for", player.Name)
		if onSessionLostCallback then
			onSessionLostCallback(player, loadErrors[userId])
		end
		return false, loadErrors[userId]
	end

	if not ok or result == nil then
		local errMsg = tostring(result or "UpdateAsync boş döndü")
		warn("[IdleKingdoms] DataStore save failed for", player.Name, errMsg)
		return false, errMsg
	end

	if releaseLock then
		sessionIds[userId] = nil
	end

	for _, cb in ipairs(onSaveSucceededListeners) do
		pcall(cb, player)
	end

	return true, nil
end

-- W6.3 / M1: Single atomic UpdateAsync committing a civilization transition (NewWorld or Merge)
-- Returns outcome ("Committed" | "DefinitiveFailure" | "Unknown"), reason, isDuplicate
function PlayerStateService.CommitCivilizationTransition(
	player: Player,
	newCivPayload: any,
	transitionId: string,
	reason: string,
	profilePatch: { mergeDelta: number?, unlocks: { [string]: boolean }? }?,
	expectedSourceCivId: string?,
	expectedMergeCount: number?
): (string, string?, boolean?)
	local userId = player.UserId
	if not dataStore then
		return "DefinitiveFailure", "DataStore erişilemiyor", false
	end
	if not PlayerStateService.IsSessionActive(player) or not playerInitialized[userId] then
		return "DefinitiveFailure", "Geçiş için aktif ve başlatılmış oturum gerekli", false
	end
	if transitionUnknownUsers[userId] then
		return "Unknown", "Önceki belirsiz geçiş doğrulanmadı", false
	end
	if type(transitionId) ~= "string" or transitionId == "" or #transitionId > 64 then
		return "DefinitiveFailure", "Geçersiz transitionId", false
	end
	if saveInProgress[userId] then
		local waited = 0
		while saveInProgress[userId] and waited < 5 do
			task.wait(0.1)
			waited += 0.1
		end
		if saveInProgress[userId] then
			return "DefinitiveFailure", "Kayıt işlemi zaman aşımına uğradı", false
		end
	end
	if not PlayerStateService.IsSessionActive(player) then
		return "DefinitiveFailure", "Oturum sahipliği kaybedildi", false
	end

	saveInProgress[userId] = true
	local mySession = sessionIds[userId]
	local myRev = sessionRevisions[userId] or 1
	local nextRev = myRev + 1
	local now = os.time()

	local profPayload = buildPersistentProfilePayload(player)
	if expectedMergeCount ~= nil and profPayload.mergeCount ~= expectedMergeCount then
		saveInProgress[userId] = nil
		return "DefinitiveFailure", "Beklenen Merge seviyesi uyuşmuyor", false
	end
	if reason == "Merge" and type(profilePatch) == "table" then
		if type(profilePatch.mergeDelta) == "number" and profilePatch.mergeDelta > 0 then
			profPayload.mergeCount += math.floor(profilePatch.mergeDelta)
		end
		if type(profilePatch.unlocks) == "table" then
			for k, v in pairs(profilePatch.unlocks) do
				if v then profPayload.permanentUnlocks[k] = true end
			end
		end
	end

	local curTr = lastTransitions[userId]
	local nextRecentIds = appendRecentTransitionId(curTr and curTr.recentIds or nil, transitionId)
	local payload = {
		schemaVersion = SCHEMA_VERSION,
		sessionId = mySession,
		sessionLockExpiresAt = now + SESSION_LOCK_TTL,
		saveRevision = nextRev,
		lastSavedAt = now,
		lastTransitionId = transitionId,
		lastTransitionReason = reason,
		recentTransitionIds = nextRecentIds,
		persistentProfile = profPayload,
		activeCivilization = newCivPayload,
	}

	local abortedByConflict = false
	local duplicateTransition = false
	local mismatchReason: string? = nil
	local trFault, trFaultMsg = checkFault("TransitionError", userId)
	local postTimeoutFault, postTimeoutMsg = checkFault("TransitionPostWriteTimeout", userId)
	local ok, result
	if trFault then
		ok, result = false, trFaultMsg or "Enjekte geçiş DataStore hatası"
	else
		ok, result = pcall(function()
			return dataStore:UpdateAsync(getKey(userId), function(oldData)
				if type(oldData) == "table" then
					local oldVer = tonumber(oldData.schemaVersion) or 1
					if oldVer > SCHEMA_VERSION then
						mismatchReason = "Desteklenmeyen gelecek kayıt sürümü"
						return nil
					end
					local oldRev = tonumber(oldData.saveRevision) or 0
					if oldRev ~= myRev then
						abortedByConflict = true
						return nil
					end
					if oldData.sessionId ~= mySession then
						abortedByConflict = true
						return nil
					end
					if oldData.lastTransitionId == transitionId then
						duplicateTransition = true
						return nil
					end
					if type(oldData.recentTransitionIds) == "table" then
						for _, oldTrId in ipairs(oldData.recentTransitionIds) do
							if oldTrId == transitionId then
								duplicateTransition = true
								return nil
							end
						end
					end
					local oldCiv = oldData.activeCivilization
					if expectedSourceCivId ~= nil and type(oldCiv) == "table" and oldCiv.civilizationRunId ~= nil and oldCiv.civilizationRunId ~= expectedSourceCivId then
						mismatchReason = "Kaynak medeniyet kimliği (CivilizationRunId) değişmiş; eski onay geçersiz"
						return nil
					end
					local oldProf = oldData.persistentProfile
					if expectedMergeCount ~= nil and type(oldProf) == "table" and tonumber(oldProf.mergeCount) ~= expectedMergeCount then
						mismatchReason = "Kalıcı Merge seviyesi değişmiş; eski onay geçersiz"
						return nil
					end
				end
				return payload
			end)
		end)
	end
	saveInProgress[userId] = nil

	if duplicateTransition then
		return "DefinitiveFailure", "Bu geçiş kimliği zaten işlendi", true
	end
	if mismatchReason then
		return "DefinitiveFailure", mismatchReason, false
	end
	if abortedByConflict then
		loadStatus[userId] = "SessionLost"
		loadErrors[userId] = "Oturum sahipliği kaybedildi"
		sessionIds[userId] = nil
		EconomyService.LockPlayer(player)
		if onSessionLostCallback then
			onSessionLostCallback(player, loadErrors[userId])
		end
		return "DefinitiveFailure", loadErrors[userId], false
	end

	-- Simulate a real post-write network timeout (DataStore write succeeded, caller received uncertain timeout — M1-T16)
	if ok and result ~= nil and postTimeoutFault then
		transitionUnknownUsers[userId] = true
		return "Unknown", postTimeoutMsg or "Yazma sonrası zaman aşımı (sonuç belirsiz)", false
	end

	if not ok or result == nil then
		if trFault then
			-- Pre-write fault or uncertain DataStore failure: mark Unknown so caller MUST verify authoritative record
			transitionUnknownUsers[userId] = true
			return "Unknown", tostring(result or "Geçiş sonucu belirsiz"), false
		end
		transitionUnknownUsers[userId] = true
		return "Unknown", tostring(result or "Geçiş kaydı belirsiz hata"), false
	end

	-- Commit definitively succeeded: synchronize in-memory revision, profile, activeCivMeta & civGeneration
	sessionRevisions[userId] = nextRev
	persistentProfiles[userId] = {
		mergeCount = profPayload.mergeCount,
		playerLevel = profPayload.playerLevel,
		playerXP = profPayload.playerXP or 0,
		highestTowerFloor = profPayload.highestTowerFloor or 0,
		encounterFirstClears = sanitizeFirstClears(profPayload.encounterFirstClears),
		recentRewardIds = normalizeRecentRewardIds(profPayload.recentRewardIds),
		encounterCooldowns = sanitizeEncounterCooldowns(profPayload.encounterCooldowns),
		permanentUnlocks = deepCopy(profPayload.permanentUnlocks),
	}
	activeCivMeta[userId] = {
		worldRunId = newCivPayload.worldRunId,
		civilizationRunId = newCivPayload.civilizationRunId,
		plotId = newCivPayload.plotId,
		worldBonuses = deepCopy(newCivPayload.worldBonuses or {}),
		lastOfflineRewardedAt = newCivPayload.lastOfflineRewardedAt or now,
		lastOfflineCivRunId = newCivPayload.civilizationRunId,
	}
	lastTransitions[userId] = { id = transitionId, reason = reason, recentIds = nextRecentIds }
	playerAges[userId] = newCivPayload.age or 1
	civGenerations[userId] = (civGenerations[userId] or 0) + 1
	transitionUnknownUsers[userId] = nil
	return "Committed", nil, false
end

-- Cache-bypassing authoritative read via read-only UpdateAsync (returns nil -> zero write, bypasses GetAsync cache — W6.3 Section 2)
function PlayerStateService.VerifyAuthoritativeRecord(player: Player): (boolean, any?)
	if not dataStore then
		return false, nil
	end
	local verifyFault = checkFault("VerifyError", player.UserId)
	if verifyFault then
		return false, nil
	end
	local captured: any = nil
	local ok = pcall(function()
		dataStore:UpdateAsync(getKey(player.UserId), function(oldData)
			captured = deepCopy(oldData)
			return nil -- Read-only probe: abort write
		end)
	end)
	if not ok then
		return false, nil
	end
	return true, captured
end

-- Synchronize in-memory PlayerStateService fields from an authoritative DataStore record after Unknown recovery
function PlayerStateService.SyncFromAuthoritativeRecord(player: Player, record: any): boolean
	if type(record) ~= "table" then
		return false
	end
	local userId = player.UserId
	local prof = ensureProfileDefaults(record.persistentProfile)
	local civ = record.activeCivilization
	if type(civ) ~= "table" then
		return false
	end
	sessionRevisions[userId] = tonumber(record.saveRevision) or (sessionRevisions[userId] or 1)
	persistentProfiles[userId] = {
		mergeCount = prof.mergeCount,
		playerLevel = prof.playerLevel,
		playerXP = prof.playerXP or 0,
		highestTowerFloor = prof.highestTowerFloor or 0,
		encounterFirstClears = sanitizeFirstClears(prof.encounterFirstClears),
		recentRewardIds = normalizeRecentRewardIds(prof.recentRewardIds),
		recentDuelIds = normalizeRecentDuelIds(prof.recentDuelIds),
		encounterCooldowns = sanitizeEncounterCooldowns(prof.encounterCooldowns),
		duelStats = sanitizeDuelStats(prof.duelStats),
		arenaStats = sanitizeArenaStats(prof.arenaStats),
		permanentUnlocks = deepCopy(prof.permanentUnlocks),
	}
	activeCivMeta[userId] = {
		worldRunId = civ.worldRunId,
		civilizationRunId = civ.civilizationRunId,
		plotId = tonumber(civ.plotId),
		worldBonuses = deepCopy(civ.worldBonuses or {}),
		lastOfflineRewardedAt = tonumber(civ.lastOfflineRewardedAt) or 0,
		lastOfflineCivRunId = civ.lastOfflineCivRunId,
	}
	lastTransitions[userId] = {
		id = record.lastTransitionId,
		reason = record.lastTransitionReason,
		recentIds = normalizeRecentTransitionIds(record.recentTransitionIds, record.lastTransitionId),
	}
	playerAges[userId] = math.clamp(tonumber(civ.age) or 1, 1, #Config.AGES)
	civGenerations[userId] = (civGenerations[userId] or 0) + 1
	transitionUnknownUsers[userId] = nil
	return true
end

-- Verify persisted lastTransitionId on DataStore after an uncertain write failure (W6 Section 13)
function PlayerStateService.QueryPersistedTransitionId(player: Player): (boolean, string?)
	local ok, rec = PlayerStateService.VerifyAuthoritativeRecord(player)
	if not ok or type(rec) ~= "table" then
		return false, nil
	end
	return true, rec.lastTransitionId
end

function PlayerStateService.GetAge(player: Player): number
	return playerAges[player.UserId] or 1
end

function PlayerStateService.CleanupPlayer(player: Player)
	playerAges[player.UserId] = nil
	loadStatus[player.UserId] = nil
	loadErrors[player.UserId] = nil
	playerInitialized[player.UserId] = nil
	sessionIds[player.UserId] = nil
	sessionRevisions[player.UserId] = nil
	persistentProfiles[player.UserId] = nil
	activeCivMeta[player.UserId] = nil
	lastTransitions[player.UserId] = nil
	transitionUnknownUsers[player.UserId] = nil
	civGenerations[player.UserId] = nil
	testSeededUsers[player.UserId] = nil
	saveInProgress[player.UserId] = nil
end

-- G7.0 Data-Driven Next Age Evaluation (checks current age, buildings/levels, placed camps, skills, optional minMerge & cost)
function PlayerStateService.EvaluateNextAge(player: Player)
	local currentAge = PlayerStateService.GetAge(player)
	local nextAgeDef = Config.AGES[currentAge + 1]
	local meta = activeCivMeta[player.UserId]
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
		local meta = activeCivMeta[player.UserId]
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

	playerAges[player.UserId] = nextAgeDef.id
	local plot = PlotService.GetPlotForPlayer(player)
	if plot then
		PlotService.ApplyKeepAgeVisual(plot.plotId, nextAgeDef.id)
	end
	return true, nil
end

return PlayerStateService
