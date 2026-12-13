-- ServerScriptService/Services/Persistence/SchemaV8.luau
-- R3.1 / R3.1.1: Isolated Schema v8 data contract, pending-reward contract, fail-closed lossless normalization,
-- nested unknown field quarantine, validation, and deterministic size estimation.
-- Pure module: zero require() calls, zero DataStore calls, zero mutable module state, zero hardcoded starter collection lists.
-- IMPORTANT (R3.1-F): Schema v8 is DEFINED here only and MUST NOT be activated in PlayerStateService/SchemaMigrations/SessionLockStore yet.
-- Active runtime persistence remains SchemaMigrations.SCHEMA_VERSION = 7 until R3.2-R3.4 gates pass.

local SchemaV8 = {}

SchemaV8.SCHEMA_VERSION = 8
SchemaV8.ACTIVE_RUNTIME_SCHEMA_VERSION = 7
SchemaV8.MIN_COLLECTION_STAGE = 1
SchemaV8.MAX_COLLECTION_STAGE = 4
SchemaV8.PENDING_REWARD_QUOTA_NORMAL = 50
SchemaV8.POLICY_VERSION = "V0.5-R3.1-U02-U03-U05"
SchemaV8.LEGACY_QUARANTINE_SOFT_BYTE_LIMIT = 65536 -- 64 KiB diagnostic soft cap for quarantine/legacyMeta
SchemaV8.DATASTORE_VALUE_WARN_BYTE_LIMIT = 262144 -- 256 KiB warning threshold per player record
SchemaV8.DATASTORE_VALUE_HARD_BYTE_LIMIT = 4194304 -- 4 MiB Roblox DataStore single-value limit reference

-- Strictly 5 normal resources (IronOre removed in V0.5; Shard lives exclusively in profile.shards)
SchemaV8.NORMAL_RESOURCES = { "Wood", "Stone", "Food", "Gold", "Iron" }
local NORMAL_RESOURCE_SET: { [string]: boolean } = {
	Wood = true,
	Stone = true,
	Food = true,
	Gold = true,
	Iron = true,
}

-- U03 #12: Post-Merge NPC assignment refill priority
SchemaV8.REFILL_PRIORITY = { "Food", "Wood", "Stone", "Iron", "OtherSaved" }

-- R3.1-C: 4 explicit pending reward categories
SchemaV8.PENDING_REWARD_CATEGORIES = {
	NormalResource = "NormalResource",
	ShardOrCollection = "ShardOrCollection",
	PaidEntitlement = "PaidEntitlement",
	ProtectedMigrationCompensation = "ProtectedMigrationCompensation",
}

local VALID_PENDING_CATEGORIES: { [string]: boolean } = {
	NormalResource = true,
	ShardOrCollection = true,
	PaidEntitlement = true,
	ProtectedMigrationCompensation = true,
}

local VALID_MERGE_POLICIES: { [string]: boolean } = {
	ResetOnMerge = true,
	PreserveOnMerge = true,
	SplitOnMerge = true,
}

local VALID_DELIVERY_STATES: { [string]: boolean } = {
	Unclaimed = true,
	PartiallyDelivered = true,
	FullyDelivered = true,
}

local ALLOWED_REWARD_GRANT_KEYS: { [string]: boolean } = {
	resources = true,
	shards = true,
	collectionIds = true,
	entitlements = true,
}

local VALID_TEMPLATE_RESOLUTION_STATES: { [string]: boolean } = {
	Active = true,
	SuspendedExternal = true,
	Unresolved = true,
}

local TOP_LEVEL_KEYS: { [string]: boolean } = {
	schemaVersion = true,
	profile = true,
	kingdom = true,
	operations = true,
	legacyMeta = true,
}

local PROFILE_KEYS: { [string]: boolean } = {
	mergeCount = true,
	kingLevel = true,
	kingXP = true,
	collection = true,
	activeRaceId = true,
	activeKingId = true,
	equipment = true,
	shards = true,
	pity = true,
	royalSpinEntitlements = true,
	dungeon = true,
	achievements = true,
	claimedCollectionSets = true,
	duelStats = true,
	arenaStats = true,
	daily = true,
	rankingCounters = true,
	permanentUnlocks = true,
	legacyEntitlements = true,
}

local KINGDOM_KEYS: { [string]: boolean } = {
	kingdomId = true,
	generation = true,
	keepLevel = true,
	plotSize = true,
	buildings = true,
	wall = true,
	skillTree = true,
	resources = true,
	workers = true,
	soldiers = true,
	assignmentTemplates = true,
	armyGroups = true,
	constructionJobs = true,
	trainingJobs = true,
	monuments = true,
	buffInventory = true,
	activeBuffs = true,
	offlineSnapshot = true,
	lastAccountedAt = true,
	pendingRewards = true,
	marketQuota = true,
	mergeProtectionUntil = true,
}

local OPERATIONS_KEYS: { [string]: boolean } = {
	sessionFence = true,
	saveRevision = true,
	recentTransitions = true,
	rewardReceipts = true,
	duelReceipts = true,
	purchaseReceipts = true,
	pendingIntents = true,
	receiptRetention = true,
	lastSaveOperationId = true,
}

local RECEIPT_RETENTION_KEYS: { [string]: boolean } = {
	rewardReceiptCap = true,
	duelReceiptCap = true,
	purchaseReceiptCap = true,
	archivedRewardEpoch = true,
	archivedDuelEpoch = true,
	archivedCounts = true,
}

local ARCHIVED_COUNTS_KEYS: { [string]: boolean } = {
	reward = true,
	duel = true,
	purchase = true,
}

-- R3.1-F03: Known key sets for EVERY reconstructed nested subtable so zero nested unknown keys are silently lost
local COLLECTION_ENTRY_KEYS: { [string]: boolean } = { stage = true }
local PITY_KEYS: { [string]: boolean } = { goldWheel = true, royalWheel = true }
local ROYAL_SPIN_KEYS: { [string]: boolean } = { freeDaily = true, earned = true, paid = true, lastDailyGrantKey = true }
local DUNGEON_KEYS: { [string]: boolean } = { highestFloor = true, firstClears = true, bestTimes = true }
local DUEL_STATS_KEYS: { [string]: boolean } = { wins = true, losses = true, draws = true }
local ARENA_STATS_KEYS: { [string]: boolean } = { arenaWins = true, arenaLosses = true, arenaDraws = true, arenaMatchesPlayed = true }
local DAILY_KEYS: { [string]: boolean } = { loginStreakDay = true, lastClaimDayKey = true, claimedDays = true }
local LEGACY_ENTITLEMENTS_KEYS: { [string]: boolean } = { ironAccessFromAge3 = true, keepRaceMigrations = true, battleTowerLegacyMapping = true }
local BATTLE_TOWER_MAP_KEYS: { [string]: boolean } = { v03HighestTowerFloor = true, v03FirstClears = true, equivalenceVerifiedInR16 = true }
local WALL_KEYS: { [string]: boolean } = { level = true, hp = true, maxHp = true, gates = true }
local OFFLINE_SNAPSHOT_KEYS: { [string]: boolean } = { capturedAt = true, ratesPerMin = true, passiveGoldPerMin = true, keepLevel = true, foodWasZero = true }
local MARKET_QUOTA_KEYS: { [string]: boolean } = { priceEpoch = true, stockEpoch = true, stockVersion = true, personalRefreshId = true, purchasedCounts = true }
local PENDING_REWARDS_KEYS: { [string]: boolean } = { normal = true, paid = true }
local SESSION_FENCE_KEYS: { [string]: boolean } = { sessionId = true, sessionLockExpiresAt = true, serverWorldRunId = true, fenceGeneration = true }
local LEGACY_META_KEYS: { [string]: boolean } = {
	migrationSourceVersion = true,
	migrationPolicyVersion = true,
	migratedAt = true,
	v03Age = true,
	v03IronOre = true,
	v03Smelters = true,
	v03PendingOutputs = true,
	v03KeepVariants = true,
	v03ActiveKeepVariant = true,
	v03HighestTowerFloor = true,
	v03EncounterFirstClears = true,
	v03RemovedSkills = true,
	v03WorldRunId = true,
	v03CivilizationRunId = true,
	unknownCollectionIds = true,
	unmappedFields = true,
	quarantineReport = true,
}
local QUARANTINE_REPORT_KEYS: { [string]: boolean } = {
	preservedFieldCount = true,
	unknownCollectionCount = true,
	estimatedBytes = true,
	truncated = true,
	softByteLimit = true,
}

export type ValidationIssue = {
	code: string,
	path: string,
	detail: string,
}

-- ============================================================================
-- Internal pure helpers
-- ============================================================================

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and math.abs(v) ~= math.huge
end

local function isNonNegInt(v: any): boolean
	return isFiniteNumber(v) and v >= 0 and math.floor(v) == v
end

local function isPosInt(v: any): boolean
	return isFiniteNumber(v) and v >= 1 and math.floor(v) == v
end

local function isNonNegNumber(v: any): boolean
	return isFiniteNumber(v) and v >= 0
end

local function sanitizeNonNegInt(v: any, defaultVal: number?): number
	if not isFiniteNumber(v) or v < 0 then
		return defaultVal or 0
	end
	return math.floor(v)
end

local function sanitizePosInt(v: any, defaultVal: number?): number
	if not isFiniteNumber(v) or v < 1 then
		return defaultVal or 1
	end
	return math.floor(v)
end

local function sanitizeNonNegNum(v: any, defaultVal: number?): number
	if not isFiniteNumber(v) or v < 0 then
		return defaultVal or 0
	end
	return v
end

local function sanitizeOptionalString(v: any): string?
	if type(v) == "string" and v ~= "" then
		return v
	end
	return nil
end

local function deepCopy(val: any, seen: { [any]: any }?): any
	if type(val) ~= "table" then
		return val
	end
	local visited = seen or {}
	if visited[val] ~= nil then
		return visited[val]
	end
	local out = {}
	visited[val] = out
	for k, v in pairs(val) do
		out[deepCopy(k, visited)] = deepCopy(v, visited)
	end
	return out
end

local function deepEquals(a: any, b: any): boolean
	if type(a) ~= type(b) then
		return false
	end
	if type(a) ~= "table" then
		return a == b
	end
	for k, v in pairs(a) do
		if not deepEquals(v, b[k]) then
			return false
		end
	end
	for k in pairs(b) do
		if a[k] == nil then
			return false
		end
	end
	return true
end

local function isArrayTable(t: any): boolean
	if type(t) ~= "table" then
		return false
	end
	local count = 0
	for k in pairs(t) do
		if type(k) ~= "number" or k < 1 or math.floor(k) ~= k then
			return false
		end
		count += 1
	end
	return count == #t
end

-- Deterministic JSON-equivalent UTF-8 byte estimator (zero HttpService dependency, cycle-safe)
local function estimateJsonBytes(val: any, seen: { [any]: boolean }?): number
	local tv = type(val)
	if val == nil then
		return 4 -- null
	elseif tv == "boolean" then
		return if val then 4 else 5
	elseif tv == "number" then
		if not isFiniteNumber(val) then
			return 4 -- null in JSON
		end
		return #tostring(val)
	elseif tv == "string" then
		local extra = 2
		for i = 1, #val do
			local b = string.byte(val, i)
			if b == 34 or b == 92 or b < 32 then
				extra += 1
			end
		end
		return #val + extra
	elseif tv ~= "table" then
		return 4
	end

	local visited = seen or {}
	if visited[val] then
		return 4 -- cycle guard
	end
	visited[val] = true

	local bytes = 2 -- {} or []
	local first = true
	if isArrayTable(val) then
		for i = 1, #val do
			if not first then
				bytes += 1
			end
			first = false
			bytes += estimateJsonBytes(val[i], visited)
		end
	else
		for k, v in pairs(val) do
			if v ~= nil then
				if not first then
					bytes += 1
				end
				first = false
				bytes += estimateJsonBytes(tostring(k), visited) + 1 + estimateJsonBytes(v, visited)
			end
		end
	end

	visited[val] = nil
	return bytes
end

local function hasNonEmptyTable(t: any): boolean
	return type(t) == "table" and next(t) ~= nil
end

local function hasPositiveResourceMap(t: any): boolean
	if type(t) ~= "table" then
		return false
	end
	for _, v in pairs(t) do
		if isFiniteNumber(v) and v > 0 then
			return true
		end
	end
	return false
end

local function hasPositiveNumericValue(v: any): boolean
	return isFiniteNumber(v) and v > 0
end

local function addIssue(list: { ValidationIssue }, code: string, path: string, detail: string)
	table.insert(list, {
		code = code,
		path = path,
		detail = detail,
	})
end

-- ============================================================================
-- Public pure helpers (R3.1-D)
-- ============================================================================

function SchemaV8.CloneRecord(record: any): any
	return deepCopy(record)
end

function SchemaV8.GetSchemaVersion(record: any): number?
	if type(record) ~= "table" then
		return nil
	end
	local ver = record.schemaVersion
	if isFiniteNumber(ver) then
		return ver
	end
	return nil
end

function SchemaV8.ClassifyRecordVersion(record: any): {
	kind: string,
	version: number?,
	canMigrate: boolean,
	reason: string?,
}
	if type(record) ~= "table" then
		return {
			kind = "Corrupt",
			version = nil,
			canMigrate = false,
			reason = "Kayıt tablo biçiminde değil",
		}
	end
	local ver = record.schemaVersion
	if not isFiniteNumber(ver) or math.floor(ver) ~= ver or ver < 1 then
		return {
			kind = "InvalidVersion",
			version = nil,
			canMigrate = false,
			reason = "Geçersiz veya eksik schemaVersion",
		}
	end
	if ver > SchemaV8.SCHEMA_VERSION then
		return {
			kind = "UnsupportedFuture",
			version = ver,
			canMigrate = false,
			reason = string.format("Desteklenmeyen gelecek şema sürümü (v%d > v%d)", ver, SchemaV8.SCHEMA_VERSION),
		}
	end
	if ver < SchemaV8.SCHEMA_VERSION then
		return {
			kind = "LegacyV1ToV7",
			version = ver,
			canMigrate = true,
			reason = string.format("Eski şema sürümü (v%d); R3.2 migrasyon motoru gerektirir", ver),
		}
	end
	return {
		kind = "CurrentV8",
		version = ver,
		canMigrate = false,
		reason = nil,
	}
end

function SchemaV8.EstimateSerializedSize(record: any): {
	bytes: number,
	bySection: {
		profile: number,
		kingdom: number,
		operations: number,
		legacyMeta: number,
		overhead: number,
	},
	overWarnLimit: boolean,
	overHardLimit: boolean,
	quarantineOverSoftLimit: boolean,
}
	local totalBytes = estimateJsonBytes(record)
	local pBytes = if type(record) == "table" and record.profile ~= nil then estimateJsonBytes(record.profile) else 0
	local kBytes = if type(record) == "table" and record.kingdom ~= nil then estimateJsonBytes(record.kingdom) else 0
	local oBytes = if type(record) == "table" and record.operations ~= nil then estimateJsonBytes(record.operations) else 0
	local lBytes = if type(record) == "table" and record.legacyMeta ~= nil then estimateJsonBytes(record.legacyMeta) else 0
	local overhead = math.max(0, totalBytes - (pBytes + kBytes + oBytes + lBytes))
	local quarantineBytes = 0
	if type(record) == "table" and type(record.legacyMeta) == "table" then
		quarantineBytes = estimateJsonBytes(record.legacyMeta.unmappedFields)
			+ estimateJsonBytes(record.legacyMeta.unknownCollectionIds)
	end
	return {
		bytes = totalBytes,
		bySection = {
			profile = pBytes,
			kingdom = kBytes,
			operations = oBytes,
			legacyMeta = lBytes,
			overhead = overhead,
		},
		overWarnLimit = totalBytes > SchemaV8.DATASTORE_VALUE_WARN_BYTE_LIMIT,
		overHardLimit = totalBytes > SchemaV8.DATASTORE_VALUE_HARD_BYTE_LIMIT,
		quarantineOverSoftLimit = quarantineBytes > SchemaV8.LEGACY_QUARANTINE_SOFT_BYTE_LIMIT,
	}
end

-- ============================================================================
-- Pending Reward Contract Helpers (R3.1-C + R3.1-F04 + U03 #9 + U05 #13)
-- ============================================================================

function SchemaV8.ComputePendingRewardDeliveryState(entry: any): string
	if type(entry) ~= "table" or type(entry.items) ~= "table" or type(entry.remaining) ~= "table" then
		return "Unclaimed"
	end
	local items = entry.items
	local rem = entry.remaining
	local anyRemaining = false
	local allEqualFull = true

	if type(items.resources) == "table" then
		local remRes = if type(rem.resources) == "table" then rem.resources else {}
		for k, totalAmt in pairs(items.resources) do
			if isFiniteNumber(totalAmt) and totalAmt > 0 then
				local rAmt = tonumber(remRes[k]) or 0
				if rAmt > 0 then
					anyRemaining = true
				end
				if rAmt ~= totalAmt then
					allEqualFull = false
				end
			end
		end
	end
	if isFiniteNumber(items.shards) and items.shards > 0 then
		local rShards = tonumber(rem.shards) or 0
		if rShards > 0 then
			anyRemaining = true
		end
		if rShards ~= items.shards then
			allEqualFull = false
		end
	end
	if type(items.collectionIds) == "table" and #items.collectionIds > 0 then
		local remCols = if type(rem.collectionIds) == "table" then rem.collectionIds else {}
		if #remCols > 0 then
			anyRemaining = true
		end
		if #remCols ~= #items.collectionIds then
			allEqualFull = false
		end
	end
	if type(items.entitlements) == "table" then
		local remEnt = if type(rem.entitlements) == "table" then rem.entitlements else {}
		for k, totalCnt in pairs(items.entitlements) do
			if isFiniteNumber(totalCnt) and totalCnt > 0 then
				local rCnt = tonumber(remEnt[k]) or 0
				if rCnt > 0 then
					anyRemaining = true
				end
				if rCnt ~= totalCnt then
					allEqualFull = false
				end
			end
		end
	end

	if not anyRemaining then
		return "FullyDelivered"
	elseif allEqualFull then
		return "Unclaimed"
	else
		return "PartiallyDelivered"
	end
end

function SchemaV8.ClassifyPendingReward(entry: any): {
	valid: boolean,
	category: string?,
	channel: string?,
	countsAgainstNormalQuota: boolean,
	protected: boolean,
	exemptFromEviction: boolean,
	mergePolicy: string?,
	isMixed: boolean,
	normalResetKeys: { string },
	protectedPreserveKeys: { string },
	reason: string?,
}
	if type(entry) ~= "table" then
		return {
			valid = false,
			category = nil,
			channel = nil,
			countsAgainstNormalQuota = false,
			protected = false,
			exemptFromEviction = false,
			mergePolicy = nil,
			isMixed = false,
			normalResetKeys = {},
			protectedPreserveKeys = {},
			reason = "Bekleyen ödül kaydı tablo değil",
		}
	end

	local cat = entry.category
	if type(cat) ~= "string" or not VALID_PENDING_CATEGORIES[cat] then
		return {
			valid = false,
			category = nil,
			channel = nil,
			countsAgainstNormalQuota = false,
			protected = false,
			exemptFromEviction = false,
			mergePolicy = nil,
			isMixed = false,
			normalResetKeys = {},
			protectedPreserveKeys = {},
			reason = "Geçersiz bekleyen ödül kategorisi",
		}
	end

	local items = if type(entry.items) == "table" then entry.items else {}
	local hasNormalRes = hasPositiveResourceMap(items.resources)
	local hasProtectedPart = hasPositiveNumericValue(items.shards)
		or hasNonEmptyTable(items.collectionIds)
		or hasNonEmptyTable(items.entitlements)

	local isPaid = (cat == SchemaV8.PENDING_REWARD_CATEGORIES.PaidEntitlement)
	local isMigrationComp = (cat == SchemaV8.PENDING_REWARD_CATEGORIES.ProtectedMigrationCompensation)
	local isMixed = (not isPaid) and (not isMigrationComp) and hasNormalRes and hasProtectedPart

	local channel = if isPaid then "paid" else "normal"
	-- R3.1.1 / R3.2-D: PaidEntitlement (separate channel) and ProtectedMigrationCompensation are NEVER blocked/lost by the 50 normal special-reward quota
	local countsAgainstNormalQuota = (not isPaid) and (not isMigrationComp)
	local isProtected = (cat ~= SchemaV8.PENDING_REWARD_CATEGORIES.NormalResource) or hasProtectedPart
	local exemptFromEviction = isPaid or isMigrationComp

	local mergePolicy: string
	local normalResetKeys: { string } = {}
	local protectedPreserveKeys: { string } = {}

	if isPaid or isMigrationComp then
		mergePolicy = "PreserveOnMerge"
		protectedPreserveKeys = { "resources", "shards", "collectionIds", "entitlements" }
	elseif isMixed then
		mergePolicy = "SplitOnMerge"
		normalResetKeys = { "resources" }
		protectedPreserveKeys = { "shards", "collectionIds", "entitlements" }
	elseif cat == SchemaV8.PENDING_REWARD_CATEGORIES.ShardOrCollection then
		mergePolicy = "PreserveOnMerge"
		protectedPreserveKeys = { "shards", "collectionIds", "entitlements" }
	else
		mergePolicy = "ResetOnMerge"
		normalResetKeys = { "resources" }
	end

	return {
		valid = true,
		category = cat,
		channel = channel,
		countsAgainstNormalQuota = countsAgainstNormalQuota,
		protected = isProtected,
		exemptFromEviction = exemptFromEviction,
		mergePolicy = mergePolicy,
		isMixed = isMixed,
		normalResetKeys = normalResetKeys,
		protectedPreserveKeys = protectedPreserveKeys,
		reason = nil,
	}
end

local function countNormalQuotaUsed(normalList: { any }): number
	local count = 0
	for _, entry in ipairs(normalList) do
		if type(entry) == "table" and entry.category ~= SchemaV8.PENDING_REWARD_CATEGORIES.ProtectedMigrationCompensation then
			count += 1
		end
	end
	return count
end

function SchemaV8.CheckPendingRewardQuota(record: any, entry: any): (boolean, string?, {
	channel: string,
	used: number,
	limit: number?,
})
	local cls = SchemaV8.ClassifyPendingReward(entry)
	if not cls.valid or not cls.channel then
		return false, cls.reason or "Geçersiz ödül kaydı", { channel = "unknown", used = 0, limit = nil }
	end
	if type(record) ~= "table" or type(record.kingdom) ~= "table" or type(record.kingdom.pendingRewards) ~= "table" then
		return false, "Geçersiz kayıt veya pendingRewards yapısı", { channel = cls.channel, used = 0, limit = nil }
	end

	local pr = record.kingdom.pendingRewards
	if cls.channel == "paid" then
		local paidList = if type(pr.paid) == "table" then pr.paid else {}
		return true, nil, {
			channel = "paid",
			used = #paidList,
			limit = nil,
		}
	end

	local normalList = if type(pr.normal) == "table" then pr.normal else {}
	local used = countNormalQuotaUsed(normalList)
	if not cls.countsAgainstNormalQuota then
		-- ProtectedMigrationCompensation: exempt from the 50 normal special-reward cap so migration rights are never dropped
		return true, nil, {
			channel = "normal",
			used = used,
			limit = nil,
		}
	end

	local limit = SchemaV8.PENDING_REWARD_QUOTA_NORMAL
	if used >= limit then
		return false, string.format("Normal bekleyen ödül kotası dolu (%d/%d); mevcut ödül silinmez", used, limit), {
			channel = "normal",
			used = used,
			limit = limit,
		}
	end

	return true, nil, {
		channel = "normal",
		used = used,
		limit = limit,
	}
end

-- ============================================================================
-- Default Record Factory (R3.1-B / R3.1-D / R3.1-H)
-- ============================================================================

local function buildEmptyLegacyMeta()
	return {
		migrationSourceVersion = nil,
		migrationPolicyVersion = nil,
		migratedAt = nil,
		v03Age = nil,
		v03IronOre = nil,
		v03Smelters = {},
		v03PendingOutputs = {},
		v03KeepVariants = {},
		v03ActiveKeepVariant = nil,
		v03HighestTowerFloor = nil,
		v03EncounterFirstClears = {},
		v03RemovedSkills = {},
		v03WorldRunId = nil,
		v03CivilizationRunId = nil,
		unknownCollectionIds = {},
		unmappedFields = {},
		quarantineReport = {
			preservedFieldCount = 0,
			unknownCollectionCount = 0,
			estimatedBytes = 0,
			truncated = false,
			softByteLimit = SchemaV8.LEGACY_QUARANTINE_SOFT_BYTE_LIMIT,
		},
	}
end

-- Creates a fresh, completely independent Schema v8 record.
-- Never hardcodes a 3rd starter collection list (R3.1-H): uses opts.starterCollection or opts.Config.RNG.GetStarterCollection() if supplied.
function SchemaV8.CreateDefaultRecord(opts: {
	kingdomId: string?,
	idGenerator: (() -> string)?,
	Config: any?,
	starterCollection: { [string]: boolean }?,
	serverWorldRunId: string?,
}?)
	local options = if type(opts) == "table" then opts else {}
	local kingdomId: string? = sanitizeOptionalString(options.kingdomId)
	if not kingdomId and type(options.idGenerator) == "function" then
		kingdomId = sanitizeOptionalString(options.idGenerator())
	end

	local initialCollection: { [string]: { stage: number } } = {}
	local starterSource: { [string]: boolean }? = nil
	if type(options.starterCollection) == "table" then
		starterSource = options.starterCollection
	elseif type(options.Config) == "table"
		and type(options.Config.RNG) == "table"
		and type(options.Config.RNG.GetStarterCollection) == "function"
	then
		starterSource = options.Config.RNG.GetStarterCollection()
	end
	if starterSource then
		for itemId, owned in pairs(starterSource) do
			if type(itemId) == "string" and itemId ~= "" and owned == true then
				initialCollection[itemId] = { stage = SchemaV8.MIN_COLLECTION_STAGE }
			end
		end
	end

	return {
		schemaVersion = SchemaV8.SCHEMA_VERSION,
		profile = {
			mergeCount = 0,
			kingLevel = 1,
			kingXP = 0,
			collection = initialCollection,
			activeRaceId = nil,
			activeKingId = nil,
			equipment = {},
			shards = 0,
			pity = {
				goldWheel = 0,
				royalWheel = 0,
			},
			royalSpinEntitlements = {
				freeDaily = 0,
				earned = 0,
				paid = 0,
				lastDailyGrantKey = nil,
			},
			dungeon = {
				highestFloor = 0,
				firstClears = {},
				bestTimes = {},
			},
			achievements = {},
			claimedCollectionSets = {},
			duelStats = {
				wins = 0,
				losses = 0,
				draws = 0,
			},
			arenaStats = {
				arenaWins = 0,
				arenaLosses = 0,
				arenaDraws = 0,
				arenaMatchesPlayed = 0,
			},
			daily = {
				loginStreakDay = 0,
				lastClaimDayKey = nil,
				claimedDays = {},
			},
			rankingCounters = {},
			permanentUnlocks = {},
			legacyEntitlements = {
				ironAccessFromAge3 = false,
				keepRaceMigrations = {},
				battleTowerLegacyMapping = {
					v03HighestTowerFloor = 0,
					v03FirstClears = {},
					equivalenceVerifiedInR16 = false,
				},
			},
		},
		kingdom = {
			kingdomId = kingdomId,
			generation = 1,
			keepLevel = 1,
			plotSize = 12,
			buildings = {},
			wall = {
				level = 0,
				hp = 0,
				maxHp = 0,
				gates = {},
			},
			skillTree = {},
			resources = {
				Wood = 0,
				Stone = 0,
				Food = 0,
				Gold = 0,
				Iron = 0,
			},
			workers = {},
			soldiers = {},
			assignmentTemplates = {},
			armyGroups = {},
			constructionJobs = {},
			trainingJobs = {},
			monuments = {},
			buffInventory = {},
			activeBuffs = {},
			offlineSnapshot = {
				capturedAt = 0,
				ratesPerMin = {
					Wood = 0,
					Stone = 0,
					Food = 0,
					Gold = 0,
					Iron = 0,
				},
				passiveGoldPerMin = 0,
				keepLevel = 1,
				foodWasZero = false,
			},
			lastAccountedAt = 0,
			pendingRewards = {
				normal = {},
				paid = {},
			},
			marketQuota = {
				priceEpoch = 0,
				stockEpoch = 0,
				stockVersion = 0,
				personalRefreshId = nil,
				purchasedCounts = {},
			},
			mergeProtectionUntil = 0,
		},
		operations = {
			sessionFence = {
				sessionId = nil,
				sessionLockExpiresAt = 0,
				serverWorldRunId = sanitizeOptionalString(options.serverWorldRunId),
				fenceGeneration = 0,
			},
			saveRevision = 0,
			recentTransitions = {},
			rewardReceipts = {},
			duelReceipts = {},
			purchaseReceipts = {},
			pendingIntents = {},
			lastSaveOperationId = nil,
			receiptRetention = {
				rewardReceiptCap = 200,
				duelReceiptCap = 200,
				purchaseReceiptCap = 500,
				archivedRewardEpoch = 0,
				archivedDuelEpoch = 0,
				archivedCounts = {
					reward = 0,
					duel = 0,
					purchase = 0,
				},
			},
		},
		legacyMeta = buildEmptyLegacyMeta(),
	}
end

-- ============================================================================
-- Validation (R3.1-B / R3.1-C / R3.1-D / R3.1-F01 / R3.1-F04)
-- ============================================================================

local function validatePendingRewardEntry(
	entry: any,
	path: string,
	expectedChannel: string,
	seenRewardIds: { [string]: string },
	errors: { ValidationIssue }
)
	if type(entry) ~= "table" then
		addIssue(errors, "INVALID_TYPE", path, "Bekleyen ödül girdisi tablo olmalı")
		return
	end
	if type(entry.rewardId) ~= "string" or entry.rewardId == "" then
		addIssue(errors, "MISSING_FIELD", path .. ".rewardId", "Kararlı rewardId gerekli")
	else
		if seenRewardIds[entry.rewardId] ~= nil then
			addIssue(errors, "DUPLICATE_REWARD_ID", path .. ".rewardId", string.format("Mükerrer rewardId '%s' (önceki: %s)", entry.rewardId, seenRewardIds[entry.rewardId]))
		else
			seenRewardIds[entry.rewardId] = path
		end
	end
	if type(entry.source) ~= "string" or entry.source == "" then
		addIssue(errors, "MISSING_FIELD", path .. ".source", "Ödül kaynağı gerekli")
	end
	if type(entry.rewardType) ~= "string" or entry.rewardType == "" then
		addIssue(errors, "MISSING_FIELD", path .. ".rewardType", "Ödül türü gerekli")
	end
	if type(entry.operationId) ~= "string" or entry.operationId == "" then
		addIssue(errors, "MISSING_FIELD", path .. ".operationId", "İlgili operationId gerekli")
	end
	if not isNonNegNumber(entry.createdAt) then
		addIssue(errors, "INVALID_NUMBER", path .. ".createdAt", "createdAt negatif olmayan sonlu sayı olmalı")
	end
	if entry.expiresAt ~= nil then
		addIssue(errors, "UNSUPPORTED_EXPIRY", path .. ".expiresAt", "U05 politikası gereği bekleyen ödüllerde süre aşımı (expiresAt) bulunmaz")
	end

	local cls = SchemaV8.ClassifyPendingReward(entry)
	if not cls.valid then
		addIssue(errors, "INVALID_CATEGORY", path .. ".category", cls.reason or "Geçersiz kategori")
		return
	end
	if cls.channel ~= expectedChannel then
		addIssue(errors, "CHANNEL_MISMATCH", path .. ".category", string.format("Kategori '%s' '%s' kanalına aittir, '%s' değil", tostring(entry.category), tostring(cls.channel), expectedChannel))
	end
	if type(entry.protected) ~= "boolean" then
		addIssue(errors, "INVALID_TYPE", path .. ".protected", "protected boolean olmalı")
	elseif entry.protected ~= cls.protected then
		addIssue(errors, "POLICY_MISMATCH", path .. ".protected", "protected bayrağı kategori sınıflandırmasıyla uyuşmuyor")
	end
	if type(entry.mergePolicy) ~= "string" or not VALID_MERGE_POLICIES[entry.mergePolicy] then
		addIssue(errors, "INVALID_MERGE_POLICY", path .. ".mergePolicy", "Geçersiz mergePolicy")
	elseif entry.mergePolicy ~= cls.mergePolicy then
		addIssue(errors, "POLICY_MISMATCH", path .. ".mergePolicy", string.format("Beklenen mergePolicy '%s', gelen '%s'", tostring(cls.mergePolicy), tostring(entry.mergePolicy)))
	end

	if type(entry.items) ~= "table" then
		addIssue(errors, "INVALID_TYPE", path .. ".items", "items tablo olmalı")
		return
	end
	if type(entry.remaining) ~= "table" then
		addIssue(errors, "INVALID_TYPE", path .. ".remaining", "remaining tablo olmalı")
		return
	end

	-- Reject unknown top-level grant keys inside items or remaining (R3.1-F04)
	for k in pairs(entry.items) do
		if not ALLOWED_REWARD_GRANT_KEYS[k] then
			addIssue(errors, "INVALID_GRANT_KEY", path .. ".items." .. tostring(k), "Desteklenmeyen ödül içeriği anahtarı")
		end
	end
	for k in pairs(entry.remaining) do
		if not ALLOWED_REWARD_GRANT_KEYS[k] then
			addIssue(errors, "INVALID_GRANT_KEY", path .. ".remaining." .. tostring(k), "Desteklenmeyen kalan ödül anahtarı")
		elseif entry.items[k] == nil then
			addIssue(errors, "REMAINING_UNDECLARED_GRANT", path .. ".remaining." .. tostring(k), "remaining içinde items'ta bulunmayan hak türü var")
		end
	end

	-- 1. resources (R3.1-F04: check both items.resources AND remaining.resources for undeclared/invalid/overflow)
	if entry.items.resources ~= nil then
		if type(entry.items.resources) ~= "table" then
			addIssue(errors, "INVALID_TYPE", path .. ".items.resources", "items.resources tablo olmalı")
		else
			for resId, totalAmt in pairs(entry.items.resources) do
				if not NORMAL_RESOURCE_SET[resId] then
					addIssue(errors, "FORBIDDEN_RESOURCE_KEY", path .. ".items.resources." .. tostring(resId), "Yalnız 5 normal kaynak (W/S/F/G/Iron) izinli")
				elseif not isNonNegNumber(totalAmt) then
					addIssue(errors, "INVALID_NUMBER", path .. ".items.resources." .. tostring(resId), "Kaynak miktarı sonlu ve >= 0 olmalı")
				end
			end
		end
	end
	if entry.remaining.resources ~= nil then
		if type(entry.remaining.resources) ~= "table" then
			addIssue(errors, "INVALID_TYPE", path .. ".remaining.resources", "remaining.resources tablo olmalı")
		else
			local itemRes = if type(entry.items.resources) == "table" then entry.items.resources else {}
			for resId, remAmt in pairs(entry.remaining.resources) do
				if not NORMAL_RESOURCE_SET[resId] then
					addIssue(errors, "FORBIDDEN_RESOURCE_KEY", path .. ".remaining.resources." .. tostring(resId), "Yalnız 5 normal kaynak izinli")
				elseif itemRes[resId] == nil then
					addIssue(errors, "REMAINING_UNDECLARED_GRANT", path .. ".remaining.resources." .. tostring(resId), "remaining.resources içinde items.resources'ta olmayan kaynak var")
				elseif not isNonNegNumber(remAmt) then
					addIssue(errors, "INVALID_NUMBER", path .. ".remaining.resources." .. tostring(resId), "Kalan kaynak miktarı sonlu ve >= 0 olmalı")
				elseif isNonNegNumber(itemRes[resId]) and remAmt > itemRes[resId] then
					addIssue(errors, "PARTIAL_OVERFLOW", path .. ".remaining.resources." .. tostring(resId), "Kalan miktar toplam miktarı aşamaz")
				end
			end
		end
	end

	-- 2. shards (R3.1-F04)
	if entry.items.shards ~= nil and not isNonNegInt(entry.items.shards) then
		addIssue(errors, "INVALID_NUMBER", path .. ".items.shards", "items.shards negatif olmayan tam sayı olmalı")
	end
	if entry.remaining.shards ~= nil then
		if entry.items.shards == nil then
			addIssue(errors, "REMAINING_UNDECLARED_GRANT", path .. ".remaining.shards", "remaining.shards için items.shards tanımlı değil")
		elseif not isNonNegInt(entry.remaining.shards) then
			addIssue(errors, "INVALID_NUMBER", path .. ".remaining.shards", "remaining.shards negatif olmayan tam sayı olmalı")
		elseif isNonNegInt(entry.items.shards) and entry.remaining.shards > entry.items.shards then
			addIssue(errors, "PARTIAL_OVERFLOW", path .. ".remaining.shards", "remaining.shards items.shards değerini aşamaz")
		end
	end

	-- 3. collectionIds (R3.1-F04: must be array of unique strings; remaining must be subset of items)
	local itemColSet: { [string]: boolean } = {}
	if entry.items.collectionIds ~= nil then
		if not isArrayTable(entry.items.collectionIds) then
			addIssue(errors, "INVALID_TYPE", path .. ".items.collectionIds", "items.collectionIds dizi olmalı")
		else
			for i, cid in ipairs(entry.items.collectionIds) do
				if type(cid) ~= "string" or cid == "" then
					addIssue(errors, "INVALID_TYPE", path .. ".items.collectionIds[" .. tostring(i) .. "]", "Koleksiyon kimliği boş olmayan string olmalı")
				else
					itemColSet[cid] = true
				end
			end
		end
	end
	if entry.remaining.collectionIds ~= nil then
		if not isArrayTable(entry.remaining.collectionIds) then
			addIssue(errors, "INVALID_TYPE", path .. ".remaining.collectionIds", "remaining.collectionIds dizi olmalı")
		else
			local seenRemCol: { [string]: boolean } = {}
			for i, cid in ipairs(entry.remaining.collectionIds) do
				if type(cid) ~= "string" or cid == "" then
					addIssue(errors, "INVALID_TYPE", path .. ".remaining.collectionIds[" .. tostring(i) .. "]", "Koleksiyon kimliği boş olmayan string olmalı")
				elseif not itemColSet[cid] then
					addIssue(errors, "REMAINING_UNDECLARED_GRANT", path .. ".remaining.collectionIds[" .. tostring(i) .. "]", "remaining.collectionIds içinde items'ta olmayan koleksiyon var: " .. cid)
				elseif seenRemCol[cid] then
					addIssue(errors, "DUPLICATE_COLLECTION_GRANT", path .. ".remaining.collectionIds[" .. tostring(i) .. "]", "Mükerrer koleksiyon kimliği: " .. cid)
				else
					seenRemCol[cid] = true
				end
			end
		end
	end

	-- 4. entitlements (R3.1-F04: map of string -> nonNegInt; remaining keys must exist in items and <= items)
	if entry.items.entitlements ~= nil then
		if type(entry.items.entitlements) ~= "table" then
			addIssue(errors, "INVALID_TYPE", path .. ".items.entitlements", "items.entitlements tablo olmalı")
		else
			for entKey, totalCnt in pairs(entry.items.entitlements) do
				if type(entKey) ~= "string" or entKey == "" then
					addIssue(errors, "INVALID_KEY", path .. ".items.entitlements", "Hak anahtarı boş olmayan string olmalı")
				elseif not isNonNegInt(totalCnt) then
					addIssue(errors, "INVALID_NUMBER", path .. ".items.entitlements." .. entKey, "Hak miktarı >= 0 tam sayı olmalı")
				end
			end
		end
	end
	if entry.remaining.entitlements ~= nil then
		if type(entry.remaining.entitlements) ~= "table" then
			addIssue(errors, "INVALID_TYPE", path .. ".remaining.entitlements", "remaining.entitlements tablo olmalı")
		else
			local itemEnt = if type(entry.items.entitlements) == "table" then entry.items.entitlements else {}
			for entKey, remCnt in pairs(entry.remaining.entitlements) do
				if type(entKey) ~= "string" or entKey == "" then
					addIssue(errors, "INVALID_KEY", path .. ".remaining.entitlements", "Hak anahtarı boş olmayan string olmalı")
				elseif itemEnt[entKey] == nil then
					addIssue(errors, "REMAINING_UNDECLARED_GRANT", path .. ".remaining.entitlements." .. entKey, "remaining.entitlements içinde items'ta olmayan hak var")
				elseif not isNonNegInt(remCnt) then
					addIssue(errors, "INVALID_NUMBER", path .. ".remaining.entitlements." .. entKey, "Kalan hak miktarı >= 0 tam sayı olmalı")
				elseif isNonNegInt(itemEnt[entKey]) and remCnt > itemEnt[entKey] then
					addIssue(errors, "PARTIAL_OVERFLOW", path .. ".remaining.entitlements." .. entKey, "Kalan hak miktarı toplam miktarı aşamaz")
				end
			end
		end
	end

	-- 5. Explicit deliveryState consistency (R3.1-F04)
	if entry.deliveryState ~= nil then
		if type(entry.deliveryState) ~= "string" or not VALID_DELIVERY_STATES[entry.deliveryState] then
			addIssue(errors, "INVALID_ENUM", path .. ".deliveryState", "deliveryState Unclaimed|PartiallyDelivered|FullyDelivered olmalı")
		else
			local computedState = SchemaV8.ComputePendingRewardDeliveryState(entry)
			if entry.deliveryState ~= computedState then
				addIssue(errors, "DELIVERY_STATE_MISMATCH", path .. ".deliveryState", string.format("deliveryState '%s' mevcut remaining/items durumuyla ('%s') uyuşmuyor", entry.deliveryState, computedState))
			end
		end
	end

	if entry.partialDelivery ~= nil then
		if type(entry.partialDelivery) ~= "table" then
			addIssue(errors, "INVALID_TYPE", path .. ".partialDelivery", "partialDelivery tablo olmalı")
		elseif entry.partialDelivery.claimCount ~= nil and not isNonNegInt(entry.partialDelivery.claimCount) then
			addIssue(errors, "INVALID_NUMBER", path .. ".partialDelivery.claimCount", "claimCount negatif olmayan tam sayı olmalı")
		end
	end
end

local function validateReceiptMap(mapVal: any, path: string, errors: { ValidationIssue })
	if type(mapVal) ~= "table" then
		addIssue(errors, "INVALID_TYPE", path, "Receipt haritası tablo olmalı")
		return
	end
	for k, rec in pairs(mapVal) do
		if type(k) ~= "string" or k == "" then
			addIssue(errors, "INVALID_KEY", path, "Receipt anahtarı boş olmayan string olmalı")
		elseif type(rec) ~= "table" then
			addIssue(errors, "INVALID_TYPE", path .. "." .. k, "Receipt kaydı tablo olmalı")
		else
			if type(rec.operationId) ~= "string" or rec.operationId == "" then
				addIssue(errors, "MISSING_FIELD", path .. "." .. k .. ".operationId", "operationId gerekli")
			end
			if type(rec.kind) ~= "string" or rec.kind == "" then
				addIssue(errors, "MISSING_FIELD", path .. "." .. k .. ".kind", "kind gerekli")
			end
			if type(rec.status) ~= "string" or rec.status == "" then
				addIssue(errors, "MISSING_FIELD", path .. "." .. k .. ".status", "status gerekli")
			end
		end
	end
end

function SchemaV8.ValidateRecord(
	record: any,
	opts: {
		knownItemIds: { [string]: boolean }?,
		requireKingdomId: boolean?,
	}?
): (boolean, { ValidationIssue }, { ValidationIssue })
	local errors: { ValidationIssue } = {}
	local warnings: { ValidationIssue } = {}
	local options = if type(opts) == "table" then opts else {}

	local verCls = SchemaV8.ClassifyRecordVersion(record)
	if verCls.kind ~= "CurrentV8" then
		addIssue(errors, "INVALID_SCHEMA_VERSION", "schemaVersion", verCls.reason or "Schema v8 gerekli")
		return false, errors, warnings
	end

	-- Required top-level sections
	for _, sec in ipairs({ "profile", "kingdom", "operations", "legacyMeta" }) do
		if type(record[sec]) ~= "table" then
			addIssue(errors, "MISSING_SECTION", sec, "Zorunlu üst bölüm eksik veya tablo değil")
		end
	end
	if #errors > 0 then
		return false, errors, warnings
	end

	-- R3.1-F01: Previously truncated quarantine records MUST NOT be certified lossless
	if type(record.legacyMeta.quarantineReport) == "table" and record.legacyMeta.quarantineReport.truncated == true then
		addIssue(errors, "QUARANTINE_PREVIOUSLY_TRUNCATED", "legacyMeta.quarantineReport.truncated", "Daha önce kesilmiş karantina kaydı kayıpsız olarak doğrulanamaz")
	end

	-- Profile checks
	local p = record.profile
	if not isNonNegInt(p.mergeCount) then
		addIssue(errors, "INVALID_NUMBER", "profile.mergeCount", "mergeCount negatif olmayan tam sayı olmalı")
	end
	if not isPosInt(p.kingLevel) then
		addIssue(errors, "INVALID_NUMBER", "profile.kingLevel", "kingLevel >= 1 tam sayı olmalı")
	end
	if not isNonNegInt(p.kingXP) then
		addIssue(errors, "INVALID_NUMBER", "profile.kingXP", "kingXP negatif olmayan tam sayı olmalı")
	end
	if not isNonNegInt(p.shards) then
		addIssue(errors, "INVALID_NUMBER", "profile.shards", "shards negatif olmayan tam sayı olmalı")
	end

	if type(p.collection) ~= "table" then
		addIssue(errors, "INVALID_TYPE", "profile.collection", "collection tablo olmalı")
	else
		for itemId, entry in pairs(p.collection) do
			if type(itemId) ~= "string" or itemId == "" then
				addIssue(errors, "INVALID_KEY", "profile.collection", "collection anahtarı boş olmayan string olmalı")
			elseif type(entry) ~= "table" then
				addIssue(errors, "INVALID_TYPE", "profile.collection." .. itemId, "Koleksiyon girdisi { stage = 1..4 } tablosu olmalı")
			else
				local st = entry.stage
				if not isFiniteNumber(st) or math.floor(st) ~= st or st < SchemaV8.MIN_COLLECTION_STAGE or st > SchemaV8.MAX_COLLECTION_STAGE then
					addIssue(errors, "INVALID_COLLECTION_STAGE", "profile.collection." .. itemId .. ".stage", "Koleksiyon çağı 1..4 tam sayı aralığında olmalı")
				end
				if options.knownItemIds and not options.knownItemIds[itemId] then
					addIssue(errors, "UNKNOWN_COLLECTION_ITEM", "profile.collection." .. itemId, "Bilinmeyen koleksiyon öğesi aktif koleksiyonda değil legacyMeta.unknownCollectionIds içinde tutulmalı")
				end
			end
		end
	end

	if type(p.pity) ~= "table" then
		addIssue(errors, "INVALID_TYPE", "profile.pity", "pity tablo olmalı")
	else
		if not isNonNegInt(p.pity.goldWheel) then
			addIssue(errors, "INVALID_NUMBER", "profile.pity.goldWheel", "pity.goldWheel >= 0 tam sayı olmalı")
		end
		if not isNonNegInt(p.pity.royalWheel) then
			addIssue(errors, "INVALID_NUMBER", "profile.pity.royalWheel", "pity.royalWheel >= 0 tam sayı olmalı")
		end
	end

	if type(p.royalSpinEntitlements) ~= "table" then
		addIssue(errors, "INVALID_TYPE", "profile.royalSpinEntitlements", "royalSpinEntitlements tablo olmalı")
	else
		for _, k in ipairs({ "freeDaily", "earned", "paid" }) do
			if not isNonNegInt(p.royalSpinEntitlements[k]) then
				addIssue(errors, "INVALID_NUMBER", "profile.royalSpinEntitlements." .. k, k .. " >= 0 tam sayı olmalı")
			end
		end
	end

	if type(p.dungeon) ~= "table" then
		addIssue(errors, "INVALID_TYPE", "profile.dungeon", "dungeon tablo olmalı")
	else
		if not isNonNegInt(p.dungeon.highestFloor) then
			addIssue(errors, "INVALID_NUMBER", "profile.dungeon.highestFloor", "highestFloor >= 0 tam sayı olmalı")
		end
		if type(p.dungeon.firstClears) ~= "table" then
			addIssue(errors, "INVALID_TYPE", "profile.dungeon.firstClears", "firstClears tablo olmalı")
		end
		if type(p.dungeon.bestTimes) ~= "table" then
			addIssue(errors, "INVALID_TYPE", "profile.dungeon.bestTimes", "bestTimes tablo olmalı")
		end
	end

	if type(p.duelStats) ~= "table" then
		addIssue(errors, "INVALID_TYPE", "profile.duelStats", "duelStats tablo olmalı")
	else
		for _, k in ipairs({ "wins", "losses", "draws" }) do
			if not isNonNegInt(p.duelStats[k]) then
				addIssue(errors, "INVALID_NUMBER", "profile.duelStats." .. k, k .. " >= 0 tam sayı olmalı")
			end
		end
	end

	if type(p.arenaStats) ~= "table" then
		addIssue(errors, "INVALID_TYPE", "profile.arenaStats", "arenaStats tablo olmalı")
	else
		for _, k in ipairs({ "arenaWins", "arenaLosses", "arenaDraws", "arenaMatchesPlayed" }) do
			if not isNonNegInt(p.arenaStats[k]) then
				addIssue(errors, "INVALID_NUMBER", "profile.arenaStats." .. k, k .. " >= 0 tam sayı olmalı")
			end
		end
	end

	for _, tblField in ipairs({ "equipment", "achievements", "claimedCollectionSets", "daily", "rankingCounters", "permanentUnlocks", "legacyEntitlements" }) do
		if type(p[tblField]) ~= "table" then
			addIssue(errors, "INVALID_TYPE", "profile." .. tblField, tblField .. " tablo olmalı")
		end
	end

	if type(p.legacyEntitlements) == "table" then
		if type(p.legacyEntitlements.ironAccessFromAge3) ~= "boolean" then
			addIssue(errors, "INVALID_TYPE", "profile.legacyEntitlements.ironAccessFromAge3", "ironAccessFromAge3 boolean olmalı")
		end
		if type(p.legacyEntitlements.keepRaceMigrations) ~= "table" then
			addIssue(errors, "INVALID_TYPE", "profile.legacyEntitlements.keepRaceMigrations", "keepRaceMigrations tablo olmalı")
		end
		if type(p.legacyEntitlements.battleTowerLegacyMapping) ~= "table" then
			addIssue(errors, "INVALID_TYPE", "profile.legacyEntitlements.battleTowerLegacyMapping", "battleTowerLegacyMapping tablo olmalı")
		end
	end

	-- Kingdom checks
	local k = record.kingdom
	if options.requireKingdomId ~= false then
		if type(k.kingdomId) ~= "string" or k.kingdomId == "" then
			addIssue(errors, "MISSING_FIELD", "kingdom.kingdomId", "Kararlı kingdomId gerekli")
		end
	elseif k.kingdomId ~= nil and (type(k.kingdomId) ~= "string" or k.kingdomId == "") then
		addIssue(errors, "INVALID_TYPE", "kingdom.kingdomId", "kingdomId boş olmayan string veya nil olmalı")
	end
	if not isPosInt(k.generation) then
		addIssue(errors, "INVALID_NUMBER", "kingdom.generation", "generation >= 1 tam sayı olmalı")
	end
	if not isPosInt(k.keepLevel) then
		addIssue(errors, "INVALID_NUMBER", "kingdom.keepLevel", "keepLevel >= 1 tam sayı olmalı")
	end
	if not isPosInt(k.plotSize) then
		addIssue(errors, "INVALID_NUMBER", "kingdom.plotSize", "plotSize >= 1 tam sayı olmalı")
	end
	if not isNonNegNumber(k.lastAccountedAt) then
		addIssue(errors, "INVALID_NUMBER", "kingdom.lastAccountedAt", "lastAccountedAt >= 0 sonlu sayı olmalı")
	end
	if not isNonNegNumber(k.mergeProtectionUntil) then
		addIssue(errors, "INVALID_NUMBER", "kingdom.mergeProtectionUntil", "mergeProtectionUntil >= 0 sonlu sayı olmalı")
	end

	-- Normal resources ONLY (Wood, Stone, Food, Gold, Iron — NO IronOre, NO Shard)
	if type(k.resources) ~= "table" then
		addIssue(errors, "INVALID_TYPE", "kingdom.resources", "resources tablo olmalı")
	else
		for _, resId in ipairs(SchemaV8.NORMAL_RESOURCES) do
			if not isNonNegNumber(k.resources[resId]) then
				addIssue(errors, "INVALID_NUMBER", "kingdom.resources." .. resId, resId .. " sonlu ve >= 0 olmalı")
			end
		end
		for resKey in pairs(k.resources) do
			if not NORMAL_RESOURCE_SET[resKey] then
				addIssue(errors, "FORBIDDEN_RESOURCE_KEY", "kingdom.resources." .. tostring(resKey), "Normal kaynak cüzdanında izin verilmeyen anahtar (Shard profile.shards içindedir; IronOre V0.5'te kaldırılmıştır)")
			end
		end
	end

	for _, arrField in ipairs({ "buildings", "workers", "soldiers", "assignmentTemplates", "armyGroups", "constructionJobs", "trainingJobs", "monuments", "activeBuffs" }) do
		if type(k[arrField]) ~= "table" then
			addIssue(errors, "INVALID_TYPE", "kingdom." .. arrField, arrField .. " tablo olmalı")
		end
	end

	if type(k.soldiers) == "table" then
		for idx, s in ipairs(k.soldiers) do
			if type(s) == "table" and s.autoEnabled ~= nil and type(s.autoEnabled) ~= "boolean" then
				addIssue(errors, "INVALID_TYPE", "kingdom.soldiers[" .. tostring(idx) .. "].autoEnabled", "autoEnabled boolean veya nil olmalı")
			end
		end
	end

	if type(k.buildings) == "table" then
		for idx, b in ipairs(k.buildings) do
			local bp = "kingdom.buildings[" .. tostring(idx) .. "]"
			if type(b) ~= "table" then
				addIssue(errors, "INVALID_TYPE", bp, "Bina kaydı tablo olmalı")
			else
				if type(b.buildingId) ~= "string" or b.buildingId == "" then
					addIssue(errors, "MISSING_FIELD", bp .. ".buildingId", "Kararlı buildingId gerekli")
				end
				if type(b.definitionId) ~= "string" or b.definitionId == "" then
					addIssue(errors, "MISSING_FIELD", bp .. ".definitionId", "definitionId gerekli")
				end
				-- Legacy unplaced buildings (pendingPlacement == true) may omit gx/gz without fabricating fake coordinates
				if b.pendingPlacement == true then
					if b.gx ~= nil and not isFiniteNumber(b.gx) then
						addIssue(errors, "INVALID_COORDS", bp .. ".gx", "gx sonlu sayı veya nil olmalı")
					end
					if b.gz ~= nil and not isFiniteNumber(b.gz) then
						addIssue(errors, "INVALID_COORDS", bp .. ".gz", "gz sonlu sayı veya nil olmalı")
					end
				elseif not isFiniteNumber(b.gx) or not isFiniteNumber(b.gz) then
					addIssue(errors, "INVALID_COORDS", bp, "Yerel köy koordinatları (gx, gz) sonlu sayı olmalı")
				end
				if not isPosInt(b.level) then
					addIssue(errors, "INVALID_NUMBER", bp .. ".level", "Bina seviyesi >= 1 tam sayı olmalı")
				end
			end
		end
	end

	if type(k.assignmentTemplates) == "table" then
		for idx, tpl in ipairs(k.assignmentTemplates) do
			local tp = "kingdom.assignmentTemplates[" .. tostring(idx) .. "]"
			if type(tpl) ~= "table" then
				addIssue(errors, "INVALID_TYPE", tp, "Görev şablonu tablo olmalı")
			else
				if type(tpl.templateId) ~= "string" or tpl.templateId == "" then
					addIssue(errors, "MISSING_FIELD", tp .. ".templateId", "Kararlı templateId gerekli")
				end
				if type(tpl.role) ~= "string" or tpl.role == "" then
					addIssue(errors, "MISSING_FIELD", tp .. ".role", "role gerekli")
				end
				if tpl.resolutionState ~= nil and not VALID_TEMPLATE_RESOLUTION_STATES[tpl.resolutionState] then
					addIssue(errors, "INVALID_ENUM", tp .. ".resolutionState", "resolutionState Active|SuspendedExternal|Unresolved olmalı")
				end
			end
		end
	end

	if type(k.constructionJobs) == "table" then
		for idx, job in ipairs(k.constructionJobs) do
			local jp = "kingdom.constructionJobs[" .. tostring(idx) .. "]"
			if type(job) ~= "table" then
				addIssue(errors, "INVALID_TYPE", jp, "İnşaat işi tablo olmalı")
			else
				if type(job.jobId) ~= "string" or job.jobId == "" then
					addIssue(errors, "MISSING_FIELD", jp .. ".jobId", "jobId gerekli")
				end
				if type(job.jobType) ~= "string" or job.jobType == "" then
					addIssue(errors, "MISSING_FIELD", jp .. ".jobType", "jobType gerekli")
				end
				if type(job.targetBuildingId) ~= "string" or job.targetBuildingId == "" then
					addIssue(errors, "MISSING_FIELD", jp .. ".targetBuildingId", "targetBuildingId gerekli")
				end
				if type(job.status) ~= "string" or job.status == "" then
					addIssue(errors, "MISSING_FIELD", jp .. ".status", "status gerekli")
				end
				if not isNonNegNumber(job.remainingWork) or not isNonNegNumber(job.totalWork) then
					addIssue(errors, "INVALID_NUMBER", jp, "remainingWork ve totalWork >= 0 sonlu sayı olmalı")
				end
			end
		end
	end

	if type(k.trainingJobs) == "table" then
		for idx, job in ipairs(k.trainingJobs) do
			local jp = "kingdom.trainingJobs[" .. tostring(idx) .. "]"
			if type(job) ~= "table" then
				addIssue(errors, "INVALID_TYPE", jp, "Eğitim işi tablo olmalı")
			else
				if type(job.jobId) ~= "string" or job.jobId == "" then
					addIssue(errors, "MISSING_FIELD", jp .. ".jobId", "jobId gerekli")
				end
				if type(job.jobType) ~= "string" or job.jobType == "" then
					addIssue(errors, "MISSING_FIELD", jp .. ".jobType", "jobType gerekli")
				end
				if type(job.status) ~= "string" or job.status == "" then
					addIssue(errors, "MISSING_FIELD", jp .. ".status", "status gerekli")
				end
				if not isNonNegNumber(job.remainingDuration) or not isNonNegNumber(job.totalDuration) then
					addIssue(errors, "INVALID_NUMBER", jp, "remainingDuration ve totalDuration >= 0 sonlu sayı olmalı")
				end
			end
		end
	end

	if type(k.buffInventory) ~= "table" then
		addIssue(errors, "INVALID_TYPE", "kingdom.buffInventory", "buffInventory tablo olmalı")
	else
		for buffId, qty in pairs(k.buffInventory) do
			if not isNonNegInt(qty) then
				addIssue(errors, "INVALID_NUMBER", "kingdom.buffInventory." .. tostring(buffId), "İksir adedi >= 0 tam sayı olmalı")
			end
		end
	end

	if type(k.activeBuffs) == "table" then
		for idx, ab in ipairs(k.activeBuffs) do
			local ap = "kingdom.activeBuffs[" .. tostring(idx) .. "]"
			if type(ab) ~= "table" then
				addIssue(errors, "INVALID_TYPE", ap, "Aktif buff tablo olmalı")
			else
				if type(ab.buffId) ~= "string" or ab.buffId == "" then
					addIssue(errors, "MISSING_FIELD", ap .. ".buffId", "buffId gerekli")
				end
				if not isNonNegNumber(ab.remainingOnlineSeconds) then
					addIssue(errors, "INVALID_NUMBER", ap .. ".remainingOnlineSeconds", "remainingOnlineSeconds >= 0 sonlu sayı olmalı")
				end
			end
		end
	end

	for _, tblField in ipairs({ "wall", "skillTree", "offlineSnapshot", "marketQuota" }) do
		if type(k[tblField]) ~= "table" then
			addIssue(errors, "INVALID_TYPE", "kingdom." .. tblField, tblField .. " tablo olmalı")
		end
	end

	-- Pending rewards validation (R3.1-C + R3.1-F04 + U05 #13)
	if type(k.pendingRewards) ~= "table" then
		addIssue(errors, "INVALID_TYPE", "kingdom.pendingRewards", "pendingRewards tablo olmalı")
	else
		local seenRewardIds: { [string]: string } = {}
		if type(k.pendingRewards.normal) ~= "table" then
			addIssue(errors, "INVALID_TYPE", "kingdom.pendingRewards.normal", "pendingRewards.normal tablo olmalı")
		else
			local normalQuotaUsed = countNormalQuotaUsed(k.pendingRewards.normal)
			if normalQuotaUsed > SchemaV8.PENDING_REWARD_QUOTA_NORMAL then
				addIssue(errors, "QUOTA_EXCEEDED", "kingdom.pendingRewards.normal", string.format("Normal bekleyen ödül kotası aşıldı (%d > %d)", normalQuotaUsed, SchemaV8.PENDING_REWARD_QUOTA_NORMAL))
			end
			for idx, entry in ipairs(k.pendingRewards.normal) do
				validatePendingRewardEntry(entry, "kingdom.pendingRewards.normal[" .. tostring(idx) .. "]", "normal", seenRewardIds, errors)
			end
		end
		if type(k.pendingRewards.paid) ~= "table" then
			addIssue(errors, "INVALID_TYPE", "kingdom.pendingRewards.paid", "pendingRewards.paid tablo olmalı")
		else
			for idx, entry in ipairs(k.pendingRewards.paid) do
				validatePendingRewardEntry(entry, "kingdom.pendingRewards.paid[" .. tostring(idx) .. "]", "paid", seenRewardIds, errors)
			end
		end
	end

	-- Operations checks
	local op = record.operations
	if type(op.sessionFence) ~= "table" then
		addIssue(errors, "INVALID_TYPE", "operations.sessionFence", "sessionFence tablo olmalı")
	else
		if not isNonNegNumber(op.sessionFence.sessionLockExpiresAt) then
			addIssue(errors, "INVALID_NUMBER", "operations.sessionFence.sessionLockExpiresAt", "sessionLockExpiresAt >= 0 sonlu sayı olmalı")
		end
		if not isNonNegInt(op.sessionFence.fenceGeneration) then
			addIssue(errors, "INVALID_NUMBER", "operations.sessionFence.fenceGeneration", "fenceGeneration >= 0 tam sayı olmalı")
		end
	end
	if not isNonNegInt(op.saveRevision) then
		addIssue(errors, "INVALID_NUMBER", "operations.saveRevision", "saveRevision >= 0 tam sayı olmalı")
	end
	if type(op.recentTransitions) ~= "table" then
		addIssue(errors, "INVALID_TYPE", "operations.recentTransitions", "recentTransitions tablo olmalı")
	end
	validateReceiptMap(op.rewardReceipts, "operations.rewardReceipts", errors)
	validateReceiptMap(op.duelReceipts, "operations.duelReceipts", errors)
	validateReceiptMap(op.purchaseReceipts, "operations.purchaseReceipts", errors)
	if op.lastSaveOperationId ~= nil and (type(op.lastSaveOperationId) ~= "string" or op.lastSaveOperationId == "") then
		addIssue(errors, "INVALID_TYPE", "operations.lastSaveOperationId", "lastSaveOperationId boş olmayan string olmalı")
	end
	if op.pendingIntents ~= nil then
		if type(op.pendingIntents) ~= "table" then
			addIssue(errors, "INVALID_TYPE", "operations.pendingIntents", "pendingIntents tablo olmalı")
		else
			for opId, intent in pairs(op.pendingIntents) do
				local ipath = "operations.pendingIntents." .. tostring(opId)
				if type(opId) ~= "string" or opId == "" then
					addIssue(errors, "INVALID_KEY", ipath, "pendingIntents anahtarı boş olmayan string olmalı")
				elseif type(intent) ~= "table" then
					addIssue(errors, "INVALID_TYPE", ipath, "pendingIntent girdisi tablo olmalı")
				else
					if type(intent.operationId) ~= "string" or intent.operationId ~= opId then
						addIssue(errors, "INVALID_FIELD", ipath .. ".operationId", "intent.operationId anahtarla eşleşmeli")
					end
					if type(intent.operationKind) ~= "string" or intent.operationKind == "" then
						addIssue(errors, "MISSING_FIELD", ipath .. ".operationKind", "intent.operationKind gerekli")
					end
					if not isNonNegNumber(intent.createdAt) then
						addIssue(errors, "INVALID_NUMBER", ipath .. ".createdAt", "intent.createdAt >= 0 sonlu sayı olmalı")
					end
				end
			end
		end
	end
	if op.receiptRetention ~= nil then
		if type(op.receiptRetention) ~= "table" then
			addIssue(errors, "INVALID_TYPE", "operations.receiptRetention", "receiptRetention tablo olmalı")
		else
			local rr = op.receiptRetention
			for _, capKey in ipairs({ "rewardReceiptCap", "duelReceiptCap", "purchaseReceiptCap" }) do
				if not isPosInt(rr[capKey]) then
					addIssue(errors, "INVALID_NUMBER", "operations.receiptRetention." .. capKey, capKey .. " >= 1 tam sayı olmalı")
				end
			end
			for _, epKey in ipairs({ "archivedRewardEpoch", "archivedDuelEpoch" }) do
				if not isNonNegInt(rr[epKey]) then
					addIssue(errors, "INVALID_NUMBER", "operations.receiptRetention." .. epKey, epKey .. " >= 0 tam sayı olmalı")
				end
			end
			if type(rr.archivedCounts) ~= "table" then
				addIssue(errors, "INVALID_TYPE", "operations.receiptRetention.archivedCounts", "archivedCounts tablo olmalı")
			else
				for _, ck in ipairs({ "reward", "duel", "purchase" }) do
					if not isNonNegInt(rr.archivedCounts[ck]) then
						addIssue(errors, "INVALID_NUMBER", "operations.receiptRetention.archivedCounts." .. ck, ck .. " >= 0 tam sayı olmalı")
					end
				end
			end
		end
	end

	-- Size & quarantine diagnostics
	local sizeInfo = SchemaV8.EstimateSerializedSize(record)
	if sizeInfo.overWarnLimit then
		addIssue(warnings, "RECORD_SIZE_WARN", "record", string.format("Kayıt boyutu uyarı eşiğini aştı (%d > %d bayt)", sizeInfo.bytes, SchemaV8.DATASTORE_VALUE_WARN_BYTE_LIMIT))
	end
	if sizeInfo.overHardLimit then
		addIssue(errors, "RECORD_SIZE_HARD_LIMIT", "record", string.format("Kayıt boyutu DataStore tavanını aştı (%d > %d bayt)", sizeInfo.bytes, SchemaV8.DATASTORE_VALUE_HARD_BYTE_LIMIT))
	end
	if sizeInfo.quarantineOverSoftLimit then
		addIssue(errors, "QUARANTINE_LIMIT_EXCEEDED", "legacyMeta", "Karantina boyutu 64 KiB yumuşak sınırını aştı")
	end

	return #errors == 0, errors, warnings
end

-- ============================================================================
-- Fail-Closed, Lossless, Idempotent Normalization (R3.1-F01 / F02 / F03)
-- ============================================================================

type QuarantineState = {
	bytes: number,
	limitExceeded: boolean,
	overflowFields: { { path: string, bytes: number } },
	collisionFields: { string },
}

local function quarantineField(
	unmapped: { [string]: any },
	pathKey: string,
	rawValue: any,
	softLimit: number,
	qState: QuarantineState
)
	if unmapped[pathKey] ~= nil then
		if deepEquals(unmapped[pathKey], rawValue) then
			return -- Idempotent identical value already quarantined
		end
		-- R3.1-F01: Never silently swallow a colliding quarantine key with different content
		table.insert(qState.collisionFields, pathKey)
		return
	end
	local copyVal = deepCopy(rawValue)
	local addedBytes = estimateJsonBytes(pathKey) + 2 + estimateJsonBytes(copyVal)
	if qState.bytes + addedBytes > softLimit then
		-- R3.1-F01: Fail-closed — record overflowing path instead of dropping silently
		qState.limitExceeded = true
		table.insert(qState.overflowFields, { path = pathKey, bytes = addedBytes })
		return
	end
	unmapped[pathKey] = copyVal
	qState.bytes += addedBytes
end

local function captureUnknownSubkeys(
	rawTbl: any,
	allowedKeys: { [string]: boolean },
	prefix: string,
	unmapped: { [string]: any },
	softLimit: number,
	qState: QuarantineState,
	diag: { quarantinedFields: number }
)
	if type(rawTbl) ~= "table" then
		return
	end
	for k, v in pairs(rawTbl) do
		if not allowedKeys[k] then
			quarantineField(unmapped, prefix .. "." .. tostring(k), v, softLimit, qState)
			diag.quarantinedFields += 1
		end
	end
end

-- Normalizes an existing Schema v8 record idempotently WITHOUT generating random IDs,
-- WITHOUT migrating v1..v7 records, WITHOUT converting missing/corrupt records into zero players (R3.1-F02),
-- WITHOUT clipping valid high legacy numbers, WITHOUT dropping nested unknown fields (R3.1-F03),
-- and failing closed on quarantine overflow or key collisions (R3.1-F01).
function SchemaV8.NormalizeRecord(
	rawRecord: any,
	opts: {
		knownItemIds: { [string]: boolean }?,
		quarantineSoftByteLimit: number?,
	}?
): (
	any?,
	string?,
	{
		sanitizedNumbers: number,
		sanitizedPaths: { string },
		quarantinedFields: number,
		quarantinedCollections: number,
		blockedFields: { { path: string, bytes: number } },
		collisionFields: { string },
	}?
)
	local verCls = SchemaV8.ClassifyRecordVersion(rawRecord)
	if verCls.kind ~= "CurrentV8" then
		return nil, verCls.reason or "Schema v8 kaydı gerekli", nil
	end

	-- R3.1-F02: Fail-closed if ANY mandatory top-level section is missing or non-table
	for _, sec in ipairs({ "profile", "kingdom", "operations", "legacyMeta" }) do
		if rawRecord[sec] == nil then
			return nil, string.format("MissingMandatorySection: zorunlu '%s' bölümü eksik", sec), nil
		end
		if type(rawRecord[sec]) ~= "table" then
			return nil, string.format("CorruptSection: '%s' tablo biçiminde değil", sec), nil
		end
	end

	local rawP = rawRecord.profile
	local rawK = rawRecord.kingdom
	local rawO = rawRecord.operations
	local rawLegacy = rawRecord.legacyMeta

	-- R3.1-F01: Refuse to certify previously truncated records as lossless
	if type(rawLegacy.quarantineReport) == "table" and rawLegacy.quarantineReport.truncated == true then
		return nil, "QuarantinePreviouslyTruncated: daha önce kesilmiş kayıt kayıpsız olarak normalize edilemez", nil
	end

	-- R3.1-F02: Fail-closed if critical core fields are missing or wrong type (never zero out a corrupt existing player!)
	if type(rawP.collection) ~= "table" then
		return nil, "MissingCriticalField: profile.collection eksik veya tablo değil", nil
	end
	for _, numField in ipairs({ "shards", "mergeCount", "kingLevel", "kingXP" }) do
		if type(rawP[numField]) ~= "number" then
			return nil, string.format("MissingCriticalField: profile.%s eksik veya sayı değil", numField), nil
		end
	end
	if type(rawK.resources) ~= "table" then
		return nil, "MissingCriticalField: kingdom.resources eksik veya tablo değil", nil
	end
	for _, resId in ipairs(SchemaV8.NORMAL_RESOURCES) do
		if type(rawK.resources[resId]) ~= "number" then
			return nil, string.format("CorruptCriticalField: kingdom.resources.%s eksik veya sayı değil", resId), nil
		end
	end
	if type(rawK.buildings) ~= "table" then
		return nil, "MissingCriticalField: kingdom.buildings eksik veya tablo değil", nil
	end
	for _, numField in ipairs({ "keepLevel", "generation" }) do
		if type(rawK[numField]) ~= "number" then
			return nil, string.format("MissingCriticalField: kingdom.%s eksik veya sayı değil", numField), nil
		end
	end
	if type(rawO.saveRevision) ~= "number" then
		return nil, "MissingCriticalField: operations.saveRevision eksik veya sayı değil", nil
	end

	-- R3.1-F02: Optional table fields, if present, MUST be tables (never wipe corrupt non-table sections to {})
	for _, optField in ipairs({
		"equipment", "pity", "royalSpinEntitlements", "dungeon", "achievements", "claimedCollectionSets",
		"duelStats", "arenaStats", "daily", "rankingCounters", "permanentUnlocks", "legacyEntitlements",
	}) do
		if rawP[optField] ~= nil and type(rawP[optField]) ~= "table" then
			return nil, string.format("CorruptField: profile.%s tablo değil", optField), nil
		end
	end
	for _, optField in ipairs({
		"wall", "skillTree", "workers", "soldiers", "assignmentTemplates", "armyGroups",
		"constructionJobs", "trainingJobs", "monuments", "buffInventory", "activeBuffs",
		"offlineSnapshot", "pendingRewards", "marketQuota",
	}) do
		if rawK[optField] ~= nil and type(rawK[optField]) ~= "table" then
			return nil, string.format("CorruptField: kingdom.%s tablo değil", optField), nil
		end
	end
	for _, optField in ipairs({ "sessionFence", "recentTransitions", "rewardReceipts", "duelReceipts", "purchaseReceipts", "pendingIntents", "receiptRetention" }) do
		if rawO[optField] ~= nil and type(rawO[optField]) ~= "table" then
			return nil, string.format("CorruptField: operations.%s tablo değil", optField), nil
		end
	end

	local options = if type(opts) == "table" then opts else {}
	local softLimit = if isPosInt(options.quarantineSoftByteLimit)
		then options.quarantineSoftByteLimit :: number
		else SchemaV8.LEGACY_QUARANTINE_SOFT_BYTE_LIMIT

	local out = SchemaV8.CreateDefaultRecord(nil)
	local diag = {
		sanitizedNumbers = 0,
		sanitizedPaths = {} :: { string },
		quarantinedFields = 0,
		quarantinedCollections = 0,
		blockedFields = {} :: { { path: string, bytes: number } },
		collisionFields = {} :: { string },
	}

	-- STEP 1: Preserve existing legacyMeta & capture ALL unknown top-level, section, AND nested fields BEFORE any reconstruction
	local unmapped: { [string]: any } = if type(rawLegacy.unmappedFields) == "table"
		then deepCopy(rawLegacy.unmappedFields)
		else {}
	local unknownCol: { [string]: any } = if type(rawLegacy.unknownCollectionIds) == "table"
		then deepCopy(rawLegacy.unknownCollectionIds)
		else {}
	local qState: QuarantineState = {
		bytes = estimateJsonBytes(unmapped) + estimateJsonBytes(unknownCol),
		limitExceeded = false,
		overflowFields = {},
		collisionFields = {},
	}

	-- Unknown top-level & section keys
	captureUnknownSubkeys(rawRecord, TOP_LEVEL_KEYS, "root", unmapped, softLimit, qState, diag)
	captureUnknownSubkeys(rawP, PROFILE_KEYS, "profile", unmapped, softLimit, qState, diag)
	captureUnknownSubkeys(rawK, KINGDOM_KEYS, "kingdom", unmapped, softLimit, qState, diag)
	captureUnknownSubkeys(rawO, OPERATIONS_KEYS, "operations", unmapped, softLimit, qState, diag)

	-- R3.1-F03: Capture unknown nested subkeys across EVERY reconstructed subtable
	captureUnknownSubkeys(rawP.pity, PITY_KEYS, "profile.pity", unmapped, softLimit, qState, diag)
	captureUnknownSubkeys(rawP.royalSpinEntitlements, ROYAL_SPIN_KEYS, "profile.royalSpinEntitlements", unmapped, softLimit, qState, diag)
	captureUnknownSubkeys(rawP.dungeon, DUNGEON_KEYS, "profile.dungeon", unmapped, softLimit, qState, diag)
	captureUnknownSubkeys(rawP.duelStats, DUEL_STATS_KEYS, "profile.duelStats", unmapped, softLimit, qState, diag)
	captureUnknownSubkeys(rawP.arenaStats, ARENA_STATS_KEYS, "profile.arenaStats", unmapped, softLimit, qState, diag)
	captureUnknownSubkeys(rawP.daily, DAILY_KEYS, "profile.daily", unmapped, softLimit, qState, diag)
	captureUnknownSubkeys(rawP.legacyEntitlements, LEGACY_ENTITLEMENTS_KEYS, "profile.legacyEntitlements", unmapped, softLimit, qState, diag)
	if type(rawP.legacyEntitlements) == "table" then
		captureUnknownSubkeys(
			rawP.legacyEntitlements.battleTowerLegacyMapping,
			BATTLE_TOWER_MAP_KEYS,
			"profile.legacyEntitlements.battleTowerLegacyMapping",
			unmapped,
			softLimit,
			qState,
			diag
		)
	end
	captureUnknownSubkeys(rawK.wall, WALL_KEYS, "kingdom.wall", unmapped, softLimit, qState, diag)
	captureUnknownSubkeys(rawK.offlineSnapshot, OFFLINE_SNAPSHOT_KEYS, "kingdom.offlineSnapshot", unmapped, softLimit, qState, diag)
	if type(rawK.offlineSnapshot) == "table" then
		captureUnknownSubkeys(rawK.offlineSnapshot.ratesPerMin, NORMAL_RESOURCE_SET, "kingdom.offlineSnapshot.ratesPerMin", unmapped, softLimit, qState, diag)
	end
	captureUnknownSubkeys(rawK.marketQuota, MARKET_QUOTA_KEYS, "kingdom.marketQuota", unmapped, softLimit, qState, diag)
	captureUnknownSubkeys(rawK.pendingRewards, PENDING_REWARDS_KEYS, "kingdom.pendingRewards", unmapped, softLimit, qState, diag)
	captureUnknownSubkeys(rawO.sessionFence, SESSION_FENCE_KEYS, "operations.sessionFence", unmapped, softLimit, qState, diag)
	captureUnknownSubkeys(rawO.receiptRetention, RECEIPT_RETENTION_KEYS, "operations.receiptRetention", unmapped, softLimit, qState, diag)
	if type(rawO.receiptRetention) == "table" then
		captureUnknownSubkeys(rawO.receiptRetention.archivedCounts, ARCHIVED_COUNTS_KEYS, "operations.receiptRetention.archivedCounts", unmapped, softLimit, qState, diag)
	end
	captureUnknownSubkeys(rawLegacy, LEGACY_META_KEYS, "legacyMeta", unmapped, softLimit, qState, diag)
	captureUnknownSubkeys(rawLegacy.quarantineReport, QUARANTINE_REPORT_KEYS, "legacyMeta.quarantineReport", unmapped, softLimit, qState, diag)

	-- Helper to track sanitized invalid numbers without clipping valid large legacy values
	local function normNonNegInt(v: any, defaultVal: number, path: string): number
		if v ~= nil and (not isFiniteNumber(v) or v < 0) then
			diag.sanitizedNumbers += 1
			table.insert(diag.sanitizedPaths, path)
		end
		return sanitizeNonNegInt(v, defaultVal)
	end
	local function normPosInt(v: any, defaultVal: number, path: string): number
		if v ~= nil and (not isFiniteNumber(v) or v < 1) then
			diag.sanitizedNumbers += 1
			table.insert(diag.sanitizedPaths, path)
		end
		return sanitizePosInt(v, defaultVal)
	end
	local function normNonNegNum(v: any, defaultVal: number, path: string): number
		if v ~= nil and (not isFiniteNumber(v) or v < 0) then
			diag.sanitizedNumbers += 1
			table.insert(diag.sanitizedPaths, path)
		end
		return sanitizeNonNegNum(v, defaultVal)
	end

	-- STEP 2: Profile normalization (no upper-cap clipping of valid legacy progress)
	out.profile.mergeCount = normNonNegInt(rawP.mergeCount, 0, "profile.mergeCount")
	out.profile.kingLevel = normPosInt(rawP.kingLevel, 1, "profile.kingLevel")
	out.profile.kingXP = normNonNegInt(rawP.kingXP, 0, "profile.kingXP")
	out.profile.activeRaceId = sanitizeOptionalString(rawP.activeRaceId)
	out.profile.activeKingId = sanitizeOptionalString(rawP.activeKingId)
	out.profile.equipment = if type(rawP.equipment) == "table" then deepCopy(rawP.equipment) else {}
	out.profile.shards = normNonNegInt(rawP.shards, 0, "profile.shards")

	for itemId, entry in pairs(rawP.collection) do
		if type(itemId) == "string" and itemId ~= "" then
			local isUnknown = (options.knownItemIds ~= nil and not options.knownItemIds[itemId])
			if isUnknown then
				quarantineField(unknownCol, itemId, entry, softLimit, qState)
				diag.quarantinedCollections += 1
			elseif type(entry) == "table" and isFiniteNumber(entry.stage) and math.floor(entry.stage) == entry.stage
				and entry.stage >= SchemaV8.MIN_COLLECTION_STAGE and entry.stage <= SchemaV8.MAX_COLLECTION_STAGE
			then
				-- R3.1-F03: Capture any unknown metadata fields inside valid collection entries
				captureUnknownSubkeys(entry, COLLECTION_ENTRY_KEYS, "profile.collection." .. itemId, unmapped, softLimit, qState, diag)
				out.profile.collection[itemId] = { stage = entry.stage }
			else
				quarantineField(unknownCol, itemId, entry, softLimit, qState)
				diag.quarantinedCollections += 1
			end
		end
	end

	if type(rawP.pity) == "table" then
		out.profile.pity.goldWheel = normNonNegInt(rawP.pity.goldWheel, 0, "profile.pity.goldWheel")
		out.profile.pity.royalWheel = normNonNegInt(rawP.pity.royalWheel, 0, "profile.pity.royalWheel")
	end
	if type(rawP.royalSpinEntitlements) == "table" then
		out.profile.royalSpinEntitlements.freeDaily = normNonNegInt(rawP.royalSpinEntitlements.freeDaily, 0, "profile.royalSpinEntitlements.freeDaily")
		out.profile.royalSpinEntitlements.earned = normNonNegInt(rawP.royalSpinEntitlements.earned, 0, "profile.royalSpinEntitlements.earned")
		out.profile.royalSpinEntitlements.paid = normNonNegInt(rawP.royalSpinEntitlements.paid, 0, "profile.royalSpinEntitlements.paid")
		out.profile.royalSpinEntitlements.lastDailyGrantKey = sanitizeOptionalString(rawP.royalSpinEntitlements.lastDailyGrantKey)
	end
	if type(rawP.dungeon) == "table" then
		out.profile.dungeon.highestFloor = normNonNegInt(rawP.dungeon.highestFloor, 0, "profile.dungeon.highestFloor")
		out.profile.dungeon.firstClears = if type(rawP.dungeon.firstClears) == "table" then deepCopy(rawP.dungeon.firstClears) else {}
		out.profile.dungeon.bestTimes = if type(rawP.dungeon.bestTimes) == "table" then deepCopy(rawP.dungeon.bestTimes) else {}
	end
	out.profile.achievements = if type(rawP.achievements) == "table" then deepCopy(rawP.achievements) else {}
	out.profile.claimedCollectionSets = if type(rawP.claimedCollectionSets) == "table" then deepCopy(rawP.claimedCollectionSets) else {}

	if type(rawP.duelStats) == "table" then
		out.profile.duelStats.wins = normNonNegInt(rawP.duelStats.wins, 0, "profile.duelStats.wins")
		out.profile.duelStats.losses = normNonNegInt(rawP.duelStats.losses, 0, "profile.duelStats.losses")
		out.profile.duelStats.draws = normNonNegInt(rawP.duelStats.draws, 0, "profile.duelStats.draws")
	end
	if type(rawP.arenaStats) == "table" then
		local aw = normNonNegInt(rawP.arenaStats.arenaWins, 0, "profile.arenaStats.arenaWins")
		local al = normNonNegInt(rawP.arenaStats.arenaLosses, 0, "profile.arenaStats.arenaLosses")
		local ad = normNonNegInt(rawP.arenaStats.arenaDraws, 0, "profile.arenaStats.arenaDraws")
		local amp = math.max(normNonNegInt(rawP.arenaStats.arenaMatchesPlayed, 0, "profile.arenaStats.arenaMatchesPlayed"), aw + al + ad)
		out.profile.arenaStats.arenaWins = aw
		out.profile.arenaStats.arenaLosses = al
		out.profile.arenaStats.arenaDraws = ad
		out.profile.arenaStats.arenaMatchesPlayed = amp
	end
	if type(rawP.daily) == "table" then
		out.profile.daily.loginStreakDay = normNonNegInt(rawP.daily.loginStreakDay, 0, "profile.daily.loginStreakDay")
		out.profile.daily.lastClaimDayKey = sanitizeOptionalString(rawP.daily.lastClaimDayKey)
		out.profile.daily.claimedDays = if type(rawP.daily.claimedDays) == "table" then deepCopy(rawP.daily.claimedDays) else {}
	end
	out.profile.rankingCounters = if type(rawP.rankingCounters) == "table" then deepCopy(rawP.rankingCounters) else {}
	out.profile.permanentUnlocks = if type(rawP.permanentUnlocks) == "table" then deepCopy(rawP.permanentUnlocks) else {}

	if type(rawP.legacyEntitlements) == "table" then
		local le = rawP.legacyEntitlements
		out.profile.legacyEntitlements.ironAccessFromAge3 = le.ironAccessFromAge3 == true
		out.profile.legacyEntitlements.keepRaceMigrations = if type(le.keepRaceMigrations) == "table" then deepCopy(le.keepRaceMigrations) else {}
		if type(le.battleTowerLegacyMapping) == "table" then
			out.profile.legacyEntitlements.battleTowerLegacyMapping = {
				v03HighestTowerFloor = normNonNegInt(le.battleTowerLegacyMapping.v03HighestTowerFloor, 0, "profile.legacyEntitlements.battleTowerLegacyMapping.v03HighestTowerFloor"),
				v03FirstClears = if type(le.battleTowerLegacyMapping.v03FirstClears) == "table" then deepCopy(le.battleTowerLegacyMapping.v03FirstClears) else {},
				equivalenceVerifiedInR16 = le.battleTowerLegacyMapping.equivalenceVerifiedInR16 == true,
			}
		end
	end

	-- STEP 3: Kingdom normalization (never invents random kingdomId; quarantines unexpected resource keys)
	out.kingdom.kingdomId = sanitizeOptionalString(rawK.kingdomId)
	out.kingdom.generation = normPosInt(rawK.generation, 1, "kingdom.generation")
	out.kingdom.keepLevel = normPosInt(rawK.keepLevel, 1, "kingdom.keepLevel")
	out.kingdom.plotSize = normPosInt(rawK.plotSize, 12, "kingdom.plotSize")
	out.kingdom.buildings = deepCopy(rawK.buildings)
	if type(rawK.wall) == "table" then
		out.kingdom.wall = {
			level = normNonNegInt(rawK.wall.level, 0, "kingdom.wall.level"),
			hp = normNonNegNum(rawK.wall.hp, 0, "kingdom.wall.hp"),
			maxHp = normNonNegNum(rawK.wall.maxHp, 0, "kingdom.wall.maxHp"),
			gates = if type(rawK.wall.gates) == "table" then deepCopy(rawK.wall.gates) else {},
		}
	end
	out.kingdom.skillTree = if type(rawK.skillTree) == "table" then deepCopy(rawK.skillTree) else {}

	for _, resId in ipairs(SchemaV8.NORMAL_RESOURCES) do
		out.kingdom.resources[resId] = normNonNegNum(rawK.resources[resId], 0, "kingdom.resources." .. resId)
	end
	for resKey, resVal in pairs(rawK.resources) do
		if not NORMAL_RESOURCE_SET[resKey] then
			quarantineField(unmapped, "kingdom.resources." .. tostring(resKey), resVal, softLimit, qState)
			diag.quarantinedFields += 1
		end
	end

	out.kingdom.workers = if type(rawK.workers) == "table" then deepCopy(rawK.workers) else {}
	out.kingdom.soldiers = if type(rawK.soldiers) == "table" then deepCopy(rawK.soldiers) else {}
	out.kingdom.assignmentTemplates = if type(rawK.assignmentTemplates) == "table" then deepCopy(rawK.assignmentTemplates) else {}
	out.kingdom.armyGroups = if type(rawK.armyGroups) == "table" then deepCopy(rawK.armyGroups) else {}
	out.kingdom.constructionJobs = if type(rawK.constructionJobs) == "table" then deepCopy(rawK.constructionJobs) else {}
	out.kingdom.trainingJobs = if type(rawK.trainingJobs) == "table" then deepCopy(rawK.trainingJobs) else {}
	out.kingdom.monuments = if type(rawK.monuments) == "table" then deepCopy(rawK.monuments) else {}
	if type(rawK.buffInventory) == "table" then
		for buffId, qty in pairs(rawK.buffInventory) do
			if type(buffId) == "string" and buffId ~= "" then
				out.kingdom.buffInventory[buffId] = normNonNegInt(qty, 0, "kingdom.buffInventory." .. buffId)
			end
		end
	end
	out.kingdom.activeBuffs = if type(rawK.activeBuffs) == "table" then deepCopy(rawK.activeBuffs) else {}
	if type(rawK.offlineSnapshot) == "table" then
		local osnap = rawK.offlineSnapshot
		out.kingdom.offlineSnapshot.capturedAt = normNonNegNum(osnap.capturedAt, 0, "kingdom.offlineSnapshot.capturedAt")
		out.kingdom.offlineSnapshot.passiveGoldPerMin = normNonNegNum(osnap.passiveGoldPerMin, 0, "kingdom.offlineSnapshot.passiveGoldPerMin")
		out.kingdom.offlineSnapshot.keepLevel = normPosInt(osnap.keepLevel, out.kingdom.keepLevel, "kingdom.offlineSnapshot.keepLevel")
		out.kingdom.offlineSnapshot.foodWasZero = osnap.foodWasZero == true
		if type(osnap.ratesPerMin) == "table" then
			for _, resId in ipairs(SchemaV8.NORMAL_RESOURCES) do
				out.kingdom.offlineSnapshot.ratesPerMin[resId] = normNonNegNum(osnap.ratesPerMin[resId], 0, "kingdom.offlineSnapshot.ratesPerMin." .. resId)
			end
		end
	end
	out.kingdom.lastAccountedAt = normNonNegNum(rawK.lastAccountedAt, 0, "kingdom.lastAccountedAt")
	if type(rawK.pendingRewards) == "table" then
		out.kingdom.pendingRewards.normal = if type(rawK.pendingRewards.normal) == "table" then deepCopy(rawK.pendingRewards.normal) else {}
		out.kingdom.pendingRewards.paid = if type(rawK.pendingRewards.paid) == "table" then deepCopy(rawK.pendingRewards.paid) else {}
	end
	if type(rawK.marketQuota) == "table" then
		out.kingdom.marketQuota = {
			priceEpoch = normNonNegInt(rawK.marketQuota.priceEpoch, 0, "kingdom.marketQuota.priceEpoch"),
			stockEpoch = normNonNegInt(rawK.marketQuota.stockEpoch, 0, "kingdom.marketQuota.stockEpoch"),
			stockVersion = normNonNegInt(rawK.marketQuota.stockVersion, 0, "kingdom.marketQuota.stockVersion"),
			personalRefreshId = sanitizeOptionalString(rawK.marketQuota.personalRefreshId),
			purchasedCounts = if type(rawK.marketQuota.purchasedCounts) == "table" then deepCopy(rawK.marketQuota.purchasedCounts) else {},
		}
	end
	out.kingdom.mergeProtectionUntil = normNonNegNum(rawK.mergeProtectionUntil, 0, "kingdom.mergeProtectionUntil")

	-- STEP 4: Operations normalization
	if type(rawO.sessionFence) == "table" then
		out.operations.sessionFence = {
			sessionId = sanitizeOptionalString(rawO.sessionFence.sessionId),
			sessionLockExpiresAt = normNonNegNum(rawO.sessionFence.sessionLockExpiresAt, 0, "operations.sessionFence.sessionLockExpiresAt"),
			serverWorldRunId = sanitizeOptionalString(rawO.sessionFence.serverWorldRunId),
			fenceGeneration = normNonNegInt(rawO.sessionFence.fenceGeneration, 0, "operations.sessionFence.fenceGeneration"),
		}
	end
	out.operations.saveRevision = normNonNegInt(rawO.saveRevision, 0, "operations.saveRevision")
	out.operations.recentTransitions = if type(rawO.recentTransitions) == "table" then deepCopy(rawO.recentTransitions) else {}
	out.operations.rewardReceipts = if type(rawO.rewardReceipts) == "table" then deepCopy(rawO.rewardReceipts) else {}
	out.operations.duelReceipts = if type(rawO.duelReceipts) == "table" then deepCopy(rawO.duelReceipts) else {}
	out.operations.purchaseReceipts = if type(rawO.purchaseReceipts) == "table" then deepCopy(rawO.purchaseReceipts) else {}
	out.operations.pendingIntents = if type(rawO.pendingIntents) == "table" then deepCopy(rawO.pendingIntents) else {}
	out.operations.lastSaveOperationId = sanitizeOptionalString(rawO.lastSaveOperationId)
	if type(rawO.receiptRetention) == "table" then
		local rr = rawO.receiptRetention
		out.operations.receiptRetention = {
			rewardReceiptCap = normPosInt(rr.rewardReceiptCap, 200, "operations.receiptRetention.rewardReceiptCap"),
			duelReceiptCap = normPosInt(rr.duelReceiptCap, 200, "operations.receiptRetention.duelReceiptCap"),
			purchaseReceiptCap = normPosInt(rr.purchaseReceiptCap, 500, "operations.receiptRetention.purchaseReceiptCap"),
			archivedRewardEpoch = normNonNegInt(rr.archivedRewardEpoch, 0, "operations.receiptRetention.archivedRewardEpoch"),
			archivedDuelEpoch = normNonNegInt(rr.archivedDuelEpoch, 0, "operations.receiptRetention.archivedDuelEpoch"),
			archivedCounts = {
				reward = if type(rr.archivedCounts) == "table" then normNonNegInt(rr.archivedCounts.reward, 0, "operations.receiptRetention.archivedCounts.reward") else 0,
				duel = if type(rr.archivedCounts) == "table" then normNonNegInt(rr.archivedCounts.duel, 0, "operations.receiptRetention.archivedCounts.duel") else 0,
				purchase = if type(rr.archivedCounts) == "table" then normNonNegInt(rr.archivedCounts.purchase, 0, "operations.receiptRetention.archivedCounts.purchase") else 0,
			},
		}
	end

	-- STEP 5: R3.1-F01 Fail-closed quarantine collision & overflow gates (original rawRecord is untouched!)
	if #qState.collisionFields > 0 then
		diag.collisionFields = qState.collisionFields
		return nil, "QuarantineKeyCollision: çakışan karantina anahtarları: " .. table.concat(qState.collisionFields, ", "), diag
	end
	if qState.limitExceeded then
		diag.blockedFields = qState.overflowFields
		local paths: { string } = {}
		for _, item in ipairs(qState.overflowFields) do
			table.insert(paths, string.format("%s (%dB)", item.path, item.bytes))
		end
		return nil, "QuarantineLimitExceeded: karantina sınırı aşıldı; kaybolacak alanlar: " .. table.concat(paths, ", "), diag
	end

	-- STEP 6: LegacyMeta & Quarantine finalization (idempotent lossless report)
	out.legacyMeta.migrationSourceVersion = if isPosInt(rawLegacy.migrationSourceVersion) then rawLegacy.migrationSourceVersion else nil
	out.legacyMeta.migrationPolicyVersion = sanitizeOptionalString(rawLegacy.migrationPolicyVersion)
	out.legacyMeta.migratedAt = if isNonNegNumber(rawLegacy.migratedAt) then rawLegacy.migratedAt else nil
	out.legacyMeta.v03Age = if isPosInt(rawLegacy.v03Age) then rawLegacy.v03Age else nil
	out.legacyMeta.v03IronOre = if isNonNegNumber(rawLegacy.v03IronOre) then rawLegacy.v03IronOre else nil
	out.legacyMeta.v03Smelters = if type(rawLegacy.v03Smelters) == "table" then deepCopy(rawLegacy.v03Smelters) else {}
	out.legacyMeta.v03PendingOutputs = if type(rawLegacy.v03PendingOutputs) == "table" then deepCopy(rawLegacy.v03PendingOutputs) else {}
	out.legacyMeta.v03KeepVariants = if type(rawLegacy.v03KeepVariants) == "table" then deepCopy(rawLegacy.v03KeepVariants) else {}
	out.legacyMeta.v03ActiveKeepVariant = sanitizeOptionalString(rawLegacy.v03ActiveKeepVariant)
	out.legacyMeta.v03HighestTowerFloor = if isNonNegInt(rawLegacy.v03HighestTowerFloor) then rawLegacy.v03HighestTowerFloor else nil
	out.legacyMeta.v03EncounterFirstClears = if type(rawLegacy.v03EncounterFirstClears) == "table" then deepCopy(rawLegacy.v03EncounterFirstClears) else {}
	out.legacyMeta.v03RemovedSkills = if type(rawLegacy.v03RemovedSkills) == "table" then deepCopy(rawLegacy.v03RemovedSkills) else {}
	out.legacyMeta.v03WorldRunId = sanitizeOptionalString(rawLegacy.v03WorldRunId)
	out.legacyMeta.v03CivilizationRunId = sanitizeOptionalString(rawLegacy.v03CivilizationRunId)
	out.legacyMeta.unknownCollectionIds = unknownCol
	out.legacyMeta.unmappedFields = unmapped

	local unmappedCount = 0
	for _ in pairs(unmapped) do
		unmappedCount += 1
	end
	local unknownColCount = 0
	for _ in pairs(unknownCol) do
		unknownColCount += 1
	end
	out.legacyMeta.quarantineReport = {
		preservedFieldCount = unmappedCount,
		unknownCollectionCount = unknownColCount,
		estimatedBytes = estimateJsonBytes(unmapped) + estimateJsonBytes(unknownCol),
		truncated = false,
		softByteLimit = softLimit,
	}

	return out, nil, diag
end

return SchemaV8
