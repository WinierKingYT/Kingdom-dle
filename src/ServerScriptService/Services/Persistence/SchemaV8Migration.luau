-- ServerScriptService/Services/Persistence/SchemaV8Migration.luau
-- R3.2: Deterministic, lossless, idempotent v1..v7 -> Schema v8 migration engine, manifest builder, and result validator.
-- Pure module: zero require() calls, zero DataStore calls, zero os.time(), zero GenerateGUID(), zero input mutation.
-- IMPORTANT (R3.2 isolation): NEVER imported by runtime services; active runtime persistence remains SchemaMigrations.SCHEMA_VERSION = 7.

local SchemaV8Migration = {}

SchemaV8Migration.POLICY_VERSION = "V0.5-R3.1-U02-U03-U05"
SchemaV8Migration.TARGET_SCHEMA_VERSION = 8

local AGE_TO_KEEP_LEVEL: { [number]: number } = {
	[1] = 1,
	[2] = 3,
	[3] = 5,
}

local KEEP_TO_RACE_KEY: { [string]: string } = {
	Standard = "Human",
	Economy = "Dwarf",
	Military = "Orc",
}

local REMOVED_SKILL_IDS: { [string]: boolean } = {
	SmeltingEfficiency = true,
	SmelterCapacity = true,
}

local V7_KNOWN_RESOURCES: { [string]: boolean } = {
	Wood = true,
	Stone = true,
	Food = true,
	Gold = true,
	IronOre = true,
	Iron = true,
}

-- Known raw top-level keys across v1..v7
local RAW_TOP_KEYS: { [string]: boolean } = {
	schemaVersion = true,
	sessionId = true,
	sessionLockExpiresAt = true,
	saveRevision = true,
	lastSavedAt = true,
	lastTransitionId = true,
	lastTransitionReason = true,
	recentTransitionIds = true,
	persistentProfile = true,
	activeCivilization = true,
	-- Legacy v1..v6 top-level fields
	age = true,
	resources = true,
	passiveIncome = true,
	buildings = true,
	camps = true,
	defenses = true,
	civilizationSkills = true,
	productionJobs = true,
	workers = true,
	combat = true,
	rng = true,
}

local RAW_PROFILE_KEYS: { [string]: boolean } = {
	mergeCount = true,
	playerLevel = true,
	playerXP = true,
	highestTowerFloor = true,
	encounterFirstClears = true,
	recentRewardIds = true,
	recentDuelIds = true,
	encounterCooldowns = true,
	duelStats = true,
	arenaStats = true,
	permanentUnlocks = true,
	rng = true,
}

local RAW_RNG_KEYS: { [string]: boolean } = {
	collection = true,
	activeVariant = true,
	activeKing = true,
	equipped = true,
	shards = true,
}

local RAW_CIV_KEYS: { [string]: boolean } = {
	worldRunId = true,
	civilizationRunId = true,
	plotId = true,
	age = true,
	resources = true,
	passiveIncome = true,
	buildings = true,
	camps = true,
	defenses = true,
	civilizationSkills = true,
	productionJobs = true,
	workers = true,
	combat = true,
	worldBonuses = true,
	lastSavedAt = true,
	lastOfflineRewardedAt = true,
	lastOfflineCivRunId = true,
}

local RAW_COMBAT_KEYS: { [string]: boolean } = {
	campConquered = true,
	soldiers = true,
}

local RAW_DUEL_STATS_KEYS: { [string]: boolean } = {
	wins = true,
	losses = true,
	draws = true,
}

local RAW_ARENA_STATS_KEYS: { [string]: boolean } = {
	arenaWins = true,
	arenaLosses = true,
	arenaDraws = true,
	arenaMatchesPlayed = true,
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

local function isNonNegNum(v: any): boolean
	return isFiniteNumber(v) and v >= 0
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

local function sortedKeys(t: { [any]: any }): { any }
	local keys = {}
	for k in pairs(t) do
		table.insert(keys, k)
	end
	table.sort(keys, function(a, b)
		local ta, tb = type(a), type(b)
		if ta ~= tb then
			return ta < tb
		end
		if ta == "number" then
			return a < b
		end
		return tostring(a) < tostring(b)
	end)
	return keys
end

-- Canonical sorted-key serialization for deterministic checksums (order-independent across Luau tables)
local function canonicalSerialize(val: any, buf: { string }, seen: { [any]: boolean }?)
	local tv = type(val)
	if val == nil then
		table.insert(buf, "null")
	elseif tv == "boolean" then
		table.insert(buf, if val then "true" else "false")
	elseif tv == "number" then
		if val ~= val then
			table.insert(buf, "NaN")
		elseif val == math.huge then
			table.insert(buf, "Inf")
		elseif val == -math.huge then
			table.insert(buf, "-Inf")
		else
			table.insert(buf, string.format("%.14g", val))
		end
	elseif tv == "string" then
		table.insert(buf, string.format("%q", val))
	elseif tv == "table" then
		local visited = seen or {}
		if visited[val] then
			table.insert(buf, "<cycle>")
			return
		end
		visited[val] = true
		if isArrayTable(val) then
			table.insert(buf, "[")
			for i = 1, #val do
				if i > 1 then
					table.insert(buf, ",")
				end
				canonicalSerialize(val[i], buf, visited)
			end
			table.insert(buf, "]")
		else
			table.insert(buf, "{")
			local keys = sortedKeys(val)
			for i, k in ipairs(keys) do
				if i > 1 then
					table.insert(buf, ",")
				end
				table.insert(buf, string.format("%q:", tostring(k)))
				canonicalSerialize(val[k], buf, visited)
			end
			table.insert(buf, "}")
		end
		visited[val] = nil
	else
		table.insert(buf, "<" .. tv .. ">")
	end
end

-- Deterministic dual-32-bit FNV-1a hex digest (64-bit equivalent, zero external deps)
function SchemaV8Migration.ComputeCanonicalChecksum(val: any): string
	local buf: { string } = {}
	canonicalSerialize(val, buf, nil)
	local s = table.concat(buf)

	local h1 = 0x811c9dc5
	local h2 = 0x9e3779b9
	for i = 1, #s do
		local b = string.byte(s, i)
		h1 = bit32.bxor(h1, b)
		h1 = (h1 * 16777619) % 4294967296
		h2 = bit32.bxor(h2, b + (i % 251))
		h2 = (h2 * 2246822519) % 4294967296
	end
	return string.format("%08x%08x", h1, h2)
end

local function addResourceMap(dst: { [string]: number }, src: { [string]: number }?)
	if type(src) ~= "table" then
		return
	end
	for k, v in pairs(src) do
		if isFiniteNumber(v) and v > 0 then
			dst[k] = (dst[k] or 0) + v
		end
	end
end

local function hasPositiveEntries(t: { [string]: number }): boolean
	for _, v in pairs(t) do
		if isFiniteNumber(v) and v > 0 then
			return true
		end
	end
	return false
end

-- Mirrors SkillService.GetCost(skillId, nextLevel) exactly using Config.SKILLS
local function computeSkillStepCost(Config: any, skillId: string, nextLevel: number, customCostFn: ((string, number) -> { [string]: number }?)?): { [string]: number }?
	if customCostFn then
		return customCostFn(skillId, nextLevel)
	end
	local def = Config and Config.SKILLS and Config.SKILLS[skillId]
	if not def or not isPosInt(nextLevel) or nextLevel > (def.maxLevel or 0) then
		return nil
	end
	if type(def.costTable) == "table" and type(def.costTable[nextLevel]) == "table" then
		local out: { [string]: number } = {}
		for k, v in pairs(def.costTable[nextLevel]) do
			if isFiniteNumber(v) and v > 0 then
				out[k] = v
			end
		end
		return out
	end
	if type(def.costPerLevel) ~= "table" then
		return nil
	end
	local out: { [string]: number } = {}
	for k, v in pairs(def.costPerLevel) do
		if isFiniteNumber(v) and v > 0 then
			out[k] = v * nextLevel
		end
	end
	return out
end

-- Build full known ContentCatalog item ID set (no hardcoded list)
local function buildKnownCatalogIds(ContentCatalog: any, Config: any): { [string]: boolean }
	local known: { [string]: boolean } = {}
	if type(Config) == "table" and type(Config.RNG) == "table" and type(Config.RNG.GetStarterCollection) == "function" then
		for id in pairs(Config.RNG.GetStarterCollection()) do
			known[id] = true
		end
	end
	if type(ContentCatalog) == "table" then
		for _, sectionName in ipairs({
			"KEEP_VARIANTS",
			"EQUIPMENT",
			"KINGS",
			"WORKER_VARIANTS",
			"SOLDIER_VARIANTS",
			"BUILDING_VARIANTS",
		}) do
			local tbl = ContentCatalog[sectionName]
			if type(tbl) == "table" then
				for id in pairs(tbl) do
					if type(id) == "string" then
						known[id] = true
					end
				end
			end
		end
	end
	return known
end

-- ============================================================================
-- Raw Pre-Sanitization Field Inventory (for real unaccountedLossCount accounting)
-- ============================================================================

local function collectRawFieldPaths(raw: any): { [string]: boolean }
	local paths: { [string]: boolean } = {}
	if type(raw) ~= "table" then
		return paths
	end
	for k, v in pairs(raw) do
		local ks = tostring(k)
		paths["root." .. ks] = true
		if ks == "persistentProfile" and type(v) == "table" then
			for pk, pv in pairs(v) do
				local pks = tostring(pk)
				paths["persistentProfile." .. pks] = true
				if pks == "rng" and type(pv) == "table" then
					for rk in pairs(pv) do
						paths["persistentProfile.rng." .. tostring(rk)] = true
					end
				elseif (pks == "duelStats" or pks == "arenaStats") and type(pv) == "table" then
					for sk in pairs(pv) do
						paths["persistentProfile." .. pks .. "." .. tostring(sk)] = true
					end
				end
			end
		elseif ks == "activeCivilization" and type(v) == "table" then
			for ck, cv in pairs(v) do
				local cks = tostring(ck)
				paths["activeCivilization." .. cks] = true
				if cks == "resources" and type(cv) == "table" then
					for rk in pairs(cv) do
						paths["activeCivilization.resources." .. tostring(rk)] = true
					end
				elseif cks == "combat" and type(cv) == "table" then
					for cbk in pairs(cv) do
						paths["activeCivilization.combat." .. tostring(cbk)] = true
					end
				end
			end
		elseif ks == "rng" and type(v) == "table" then
			for rk in pairs(v) do
				paths["root.rng." .. tostring(rk)] = true
			end
		elseif ks == "resources" and type(v) == "table" then
			for rk in pairs(v) do
				paths["root.resources." .. tostring(rk)] = true
			end
		elseif ks == "combat" and type(v) == "table" then
			for cbk in pairs(v) do
				paths["root.combat." .. tostring(cbk)] = true
			end
		end
	end
	return paths
end

-- ============================================================================
-- Manifest Builder & Result Validator (R3.2-E)
-- ============================================================================

function SchemaV8Migration.BuildMigrationManifest(params: {
	status: string,
	sourceSchemaVersion: number?,
	inputChecksum: string,
	outputChecksum: string?,
	alreadyV8: boolean?,
	rawPaths: { [string]: boolean }?,
	accountedBuckets: {
		preserved: { string },
		transformed: { string },
		legacyPreserved: { string },
		quarantined: { string },
		approvedRemoved: { string },
		blocked: { string },
	}?,
	ageToKeep: any?,
	ironOreConversion: any?,
	smelterRefunds: any?,
	skillRefunds: any?,
	productionOutputs: any?,
	collectionMapping: any?,
	entityCounts: any?,
	preservedOperationIds: any?,
	quarantineSummary: any?,
	recordSize: any?,
	ambiguousOrUnmapped: { string }?,
	errors: { string }?,
})
	local buckets = params.accountedBuckets or {
		preserved = {},
		transformed = {},
		legacyPreserved = {},
		quarantined = {},
		approvedRemoved = {},
		blocked = {},
	}

	-- Compute unaccountedLossCount strictly from rawPaths minus accountedPaths (NEVER hardcoded to 0!)
	local accountedSet: { [string]: boolean } = {}
	for _, list in pairs(buckets) do
		for _, p in ipairs(list) do
			accountedSet[p] = true
		end
	end
	local unaccountedPaths: { string } = {}
	if type(params.rawPaths) == "table" then
		for p in pairs(params.rawPaths) do
			if not accountedSet[p] then
				table.insert(unaccountedPaths, p)
			end
		end
		table.sort(unaccountedPaths)
	end

	return {
		status = params.status,
		sourceSchemaVersion = params.sourceSchemaVersion,
		targetSchemaVersion = SchemaV8Migration.TARGET_SCHEMA_VERSION,
		policyVersion = SchemaV8Migration.POLICY_VERSION,
		alreadyV8 = params.alreadyV8 == true,
		inputChecksum = params.inputChecksum,
		outputChecksum = params.outputChecksum,
		fieldAccounting = {
			preservedCount = #buckets.preserved,
			transformedCount = #buckets.transformed,
			legacyPreservedCount = #buckets.legacyPreserved,
			quarantinedCount = #buckets.quarantined,
			approvedRemovedCount = #buckets.approvedRemoved,
			blockedCount = #buckets.blocked,
			buckets = buckets,
		},
		ageToKeep = params.ageToKeep,
		ironOreConversion = params.ironOreConversion,
		smelterRefunds = params.smelterRefunds,
		skillRefunds = params.skillRefunds,
		productionOutputs = params.productionOutputs,
		collectionMapping = params.collectionMapping,
		entityCounts = params.entityCounts,
		preservedOperationIds = params.preservedOperationIds,
		quarantineSummary = params.quarantineSummary,
		recordSize = params.recordSize,
		ambiguousOrUnmapped = params.ambiguousOrUnmapped or {},
		unaccountedPaths = unaccountedPaths,
		unaccountedLossCount = #unaccountedPaths,
		errors = params.errors or {},
	}
end

function SchemaV8Migration.ValidateMigrationResult(
	rawRecord: any,
	v8Record: any,
	manifest: any,
	context: any
): (boolean, { string })
	local errs: { string } = {}
	if type(manifest) ~= "table" then
		return false, { "Manifest tablo değil" }
	end
	-- Verify source input was never mutated
	local currentInputChecksum = SchemaV8Migration.ComputeCanonicalChecksum(rawRecord)
	if manifest.inputChecksum ~= currentInputChecksum then
		table.insert(errs, "SourceMutated: kaynak kayıt migrasyon sırasında değiştirildi")
	end
	if manifest.status ~= "Migrated" and manifest.status ~= "AlreadyV8" then
		table.insert(errs, "ManifestStatusNotSuccess: " .. tostring(manifest.status))
		return false, errs
	end
	if type(v8Record) ~= "table" then
		table.insert(errs, "TargetRecordMissing")
		return false, errs
	end
	if manifest.unaccountedLossCount ~= 0 then
		table.insert(errs, string.format("UnaccountedLossDetected: %d alan eşlenmeden kayboldu (%s)", manifest.unaccountedLossCount, table.concat(manifest.unaccountedPaths or {}, ", ")))
	end
	if type(manifest.ambiguousOrUnmapped) == "table" and #manifest.ambiguousOrUnmapped > 0 then
		table.insert(errs, "AmbiguousFieldsPresent: " .. table.concat(manifest.ambiguousOrUnmapped, ", "))
	end
	if type(v8Record.legacyMeta) == "table" and type(v8Record.legacyMeta.quarantineReport) == "table" and v8Record.legacyMeta.quarantineReport.truncated == true then
		table.insert(errs, "QuarantineTruncated")
	end

	local SchemaV8 = context and context.SchemaV8
	if SchemaV8 then
		local knownIds = buildKnownCatalogIds(context.ContentCatalog, context.Config)
		local vOk, vErrs = SchemaV8.ValidateRecord(v8Record, { knownItemIds = knownIds, requireKingdomId = true })
		if not vOk then
			for _, e in ipairs(vErrs) do
				table.insert(errs, string.format("SchemaV8Validation[%s@%s]: %s", tostring(e.code), tostring(e.path), tostring(e.detail)))
			end
		end
	end
	local currentOutChecksum = SchemaV8Migration.ComputeCanonicalChecksum(v8Record)
	if manifest.outputChecksum ~= currentOutChecksum then
		table.insert(errs, "OutputChecksumMismatch")
	end
	return #errs == 0, errs
end

-- ============================================================================
-- Main Deterministic Migration Entry Point (R3.2-B / C / D / E)
-- ============================================================================

function SchemaV8Migration.MigrateToV8(
	rawRecord: any,
	context: {
		SchemaV8: any,
		Config: any,
		ContentCatalog: any,
		RecipeCatalog: any,
		userId: number | string?,
		migratedAt: number,
		kingdomIdOverride: string?,
		quarantineSoftByteLimit: number?,
		getSkillCost: ((string, number) -> { [string]: number }?)?,
	}
): (any?, any, string?)
	local inputChecksum = SchemaV8Migration.ComputeCanonicalChecksum(rawRecord)

	local function reject(srcVer: number?, errMsg: string, rawPaths: { [string]: boolean }?, blocked: { string }?)
		local manifest = SchemaV8Migration.BuildMigrationManifest({
			status = "Rejected",
			sourceSchemaVersion = srcVer,
			inputChecksum = inputChecksum,
			outputChecksum = nil,
			rawPaths = rawPaths,
			accountedBuckets = {
				preserved = {},
				transformed = {},
				legacyPreserved = {},
				quarantined = {},
				approvedRemoved = {},
				blocked = blocked or {},
			},
			errors = { errMsg },
		})
		return nil, manifest, errMsg
	end

	-- Validate controlled context (zero os.time / GenerateGUID)
	if type(context) ~= "table" or not context.SchemaV8 or not context.Config or not context.ContentCatalog or not context.RecipeCatalog then
		return reject(nil, "InvalidMigrationContext: SchemaV8, Config, ContentCatalog ve RecipeCatalog gerekli", nil, { "context" })
	end
	if not isNonNegNum(context.migratedAt) then
		return reject(nil, "MissingMigrationTimestamp: context.migratedAt sonlu ve >= 0 olmalı (os.time kullanılamaz)", nil, { "context.migratedAt" })
	end

	local SchemaV8 = context.SchemaV8
	local Config = context.Config
	local ContentCatalog = context.ContentCatalog
	local RecipeCatalog = context.RecipeCatalog
	local knownIds = buildKnownCatalogIds(ContentCatalog, Config)
	local softLimit = if isPosInt(context.quarantineSoftByteLimit)
		then context.quarantineSoftByteLimit :: number
		else SchemaV8.LEGACY_QUARANTINE_SOFT_BYTE_LIMIT

	-- Classify input version
	local verCls = SchemaV8.ClassifyRecordVersion(rawRecord)
	if verCls.kind == "Corrupt" then
		return reject(nil, "CorruptRecord: " .. tostring(verCls.reason), nil, { "root" })
	elseif verCls.kind == "InvalidVersion" then
		return reject(nil, "InvalidSchemaVersion: " .. tostring(verCls.reason), nil, { "root.schemaVersion" })
	elseif verCls.kind == "UnsupportedFuture" then
		return reject(verCls.version, "UnsupportedFutureSchema: " .. tostring(verCls.reason), nil, { "root.schemaVersion" })
	end

	-- Idempotence path: record is ALREADY Schema v8 -> normalize & validate ONLY (zero double refunds/outputs)
	if verCls.kind == "CurrentV8" then
		local normV8, normErr = SchemaV8.NormalizeRecord(rawRecord, {
			knownItemIds = knownIds,
			quarantineSoftByteLimit = softLimit,
		})
		if not normV8 then
			return reject(8, "AlreadyV8NormalizeFailed: " .. tostring(normErr), nil, { "root" })
		end
		local vOk, vErrs = SchemaV8.ValidateRecord(normV8, { knownItemIds = knownIds, requireKingdomId = true })
		if not vOk then
			local first = vErrs[1]
			return reject(8, string.format("AlreadyV8ValidationFailed[%s@%s]: %s", first.code, first.path, first.detail), nil, { first.path })
		end
		local outChecksum = SchemaV8Migration.ComputeCanonicalChecksum(normV8)
		local manifest = SchemaV8Migration.BuildMigrationManifest({
			status = "AlreadyV8",
			sourceSchemaVersion = 8,
			inputChecksum = inputChecksum,
			outputChecksum = outChecksum,
			alreadyV8 = true,
			rawPaths = {},
			quarantineSummary = deepCopy(normV8.legacyMeta.quarantineReport),
			recordSize = SchemaV8.EstimateSerializedSize(normV8),
		})
		return normV8, manifest, nil
	end

	-- ========================================================================
	-- v1..v7 -> v8 Deterministic Migration
	-- ========================================================================
	local srcVer = verCls.version :: number
	local rawPaths = collectRawFieldPaths(rawRecord)

	local buckets = {
		preserved = {} :: { string },
		transformed = {} :: { string },
		legacyPreserved = {} :: { string },
		quarantined = {} :: { string },
		approvedRemoved = {} :: { string },
		blocked = {} :: { string },
	}
	local function markBucket(bucketName: string, path: string)
		if rawPaths[path] then
			table.insert((buckets :: any)[bucketName], path)
		end
	end

	-- STEP 1: Fail-closed pre-sanitization structural & corruption validation
	if srcVer == 7 then
		if rawRecord.persistentProfile == nil and rawRecord.activeCivilization == nil then
			return reject(srcVer, "MissingMandatorySections: v7 kaydında persistentProfile ve activeCivilization eksik", rawPaths, { "root.persistentProfile", "root.activeCivilization" })
		end
		if rawRecord.persistentProfile ~= nil and type(rawRecord.persistentProfile) ~= "table" then
			return reject(srcVer, "CorruptSection: persistentProfile tablo değil", rawPaths, { "root.persistentProfile" })
		end
		if rawRecord.activeCivilization ~= nil and type(rawRecord.activeCivilization) ~= "table" then
			return reject(srcVer, "CorruptSection: activeCivilization tablo değil", rawPaths, { "root.activeCivilization" })
		end
	end

	local rawProf: { [string]: any } = if type(rawRecord.persistentProfile) == "table" then rawRecord.persistentProfile else {}
	local rawCiv: { [string]: any } = if type(rawRecord.activeCivilization) == "table" then rawRecord.activeCivilization else {}
	local isV7 = (srcVer == 7)

	-- Resolve unified raw views (v7 nested vs v1..v6 top-level) WITHOUT mutating rawRecord
	local rawRng: { [string]: any }? = if isV7 then rawProf.rng else (if rawProf.rng ~= nil then rawProf.rng else rawRecord.rng)
	local rawAge: any = if isV7 then rawCiv.age else rawRecord.age
	local rawResources: any = if isV7 then rawCiv.resources else rawRecord.resources
	local rawBuildings: any = if isV7 then rawCiv.buildings else rawRecord.buildings
	local rawCamps: any = if isV7 then rawCiv.camps else rawRecord.camps
	local rawDefenses: any = if isV7 then rawCiv.defenses else rawRecord.defenses
	local rawSkills: any = if isV7 then rawCiv.civilizationSkills else rawRecord.civilizationSkills
	local rawProdJobs: any = if isV7 then rawCiv.productionJobs else rawRecord.productionJobs
	local rawWorkers: any = if isV7 then rawCiv.workers else rawRecord.workers
	local rawCombat: any = if isV7 then rawCiv.combat else rawRecord.combat
	local rawPassive: any = if isV7 then rawCiv.passiveIncome else rawRecord.passiveIncome
	local rawLastSavedAt: any = if isV7 and rawCiv.lastSavedAt ~= nil then rawCiv.lastSavedAt else rawRecord.lastSavedAt

	-- Fail-closed validation of critical legacy values (NEVER silently zero corrupt balances/stats/age!)
	if rawAge ~= nil then
		if not isPosInt(rawAge) or AGE_TO_KEEP_LEVEL[rawAge] == nil then
			return reject(srcVer, string.format("AmbiguousAge: geçersiz veya bilinmeyen eski Age değeri (%s); yalnızca 1..3 desteklenir", tostring(rawAge)), rawPaths, { if isV7 then "activeCivilization.age" else "root.age" })
		end
	end
	local effectiveAge = if rawAge ~= nil then rawAge else 1

	if rawResources ~= nil then
		if type(rawResources) ~= "table" then
			return reject(srcVer, "CorruptSection: resources tablo değil", rawPaths, { if isV7 then "activeCivilization.resources" else "root.resources" })
		end
		for rk, rv in pairs(rawResources) do
			if V7_KNOWN_RESOURCES[rk] and not isNonNegNum(rv) then
				return reject(srcVer, string.format("CorruptResourceValue: resources.%s geçersiz (%s)", tostring(rk), tostring(rv)), rawPaths, { (if isV7 then "activeCivilization.resources." else "root.resources.") .. tostring(rk) })
			end
		end
	end

	if rawProf.mergeCount ~= nil and not isNonNegInt(rawProf.mergeCount) then
		return reject(srcVer, "CorruptProfileField: mergeCount geçersiz (" .. tostring(rawProf.mergeCount) .. ")", rawPaths, { "persistentProfile.mergeCount" })
	end
	if rawProf.playerLevel ~= nil and not isPosInt(rawProf.playerLevel) then
		return reject(srcVer, "CorruptProfileField: playerLevel geçersiz (" .. tostring(rawProf.playerLevel) .. ")", rawPaths, { "persistentProfile.playerLevel" })
	end
	if rawProf.playerXP ~= nil and not isNonNegInt(rawProf.playerXP) then
		return reject(srcVer, "CorruptProfileField: playerXP geçersiz (" .. tostring(rawProf.playerXP) .. ")", rawPaths, { "persistentProfile.playerXP" })
	end
	if rawProf.highestTowerFloor ~= nil and not isNonNegInt(rawProf.highestTowerFloor) then
		return reject(srcVer, "CorruptProfileField: highestTowerFloor geçersiz (" .. tostring(rawProf.highestTowerFloor) .. ")", rawPaths, { "persistentProfile.highestTowerFloor" })
	end
	if rawProf.duelStats ~= nil then
		if type(rawProf.duelStats) ~= "table" then
			return reject(srcVer, "CorruptProfileField: duelStats tablo değil", rawPaths, { "persistentProfile.duelStats" })
		end
		for _, k in ipairs({ "wins", "losses", "draws" }) do
			if rawProf.duelStats[k] ~= nil and not isNonNegInt(rawProf.duelStats[k]) then
				return reject(srcVer, string.format("CorruptStatsField: duelStats.%s geçersiz (%s)", k, tostring(rawProf.duelStats[k])), rawPaths, { "persistentProfile.duelStats." .. k })
			end
		end
	end
	if rawProf.arenaStats ~= nil then
		if type(rawProf.arenaStats) ~= "table" then
			return reject(srcVer, "CorruptProfileField: arenaStats tablo değil", rawPaths, { "persistentProfile.arenaStats" })
		end
		for _, k in ipairs({ "arenaWins", "arenaLosses", "arenaDraws", "arenaMatchesPlayed" }) do
			if rawProf.arenaStats[k] ~= nil and not isNonNegInt(rawProf.arenaStats[k]) then
				return reject(srcVer, string.format("CorruptStatsField: arenaStats.%s geçersiz (%s)", k, tostring(rawProf.arenaStats[k])), rawPaths, { "persistentProfile.arenaStats." .. k })
			end
		end
	end
	if rawRng ~= nil then
		if type(rawRng) ~= "table" then
			return reject(srcVer, "CorruptSection: rng tablo değil", rawPaths, { if isV7 then "persistentProfile.rng" else "root.rng" })
		end
		if rawRng.shards ~= nil and not isNonNegInt(rawRng.shards) then
			return reject(srcVer, "CorruptShards: rng.shards geçersiz (" .. tostring(rawRng.shards) .. ")", rawPaths, { (if isV7 then "persistentProfile.rng.shards" else "root.rng.shards") })
		end
	end
	if rawSkills ~= nil then
		if type(rawSkills) ~= "table" then
			return reject(srcVer, "CorruptSection: civilizationSkills tablo değil", rawPaths, { if isV7 then "activeCivilization.civilizationSkills" else "root.civilizationSkills" })
		end
		for skillId, lv in pairs(rawSkills) do
			if not isNonNegInt(lv) then
				return reject(srcVer, string.format("CorruptSkillLevel: %s=%s", tostring(skillId), tostring(lv)), rawPaths, { "skill." .. tostring(skillId) })
			end
			if REMOVED_SKILL_IDS[skillId] then
				local sDef = Config.SKILLS and Config.SKILLS[skillId]
				local maxLv = if sDef then (sDef.maxLevel or 0) else 0
				if lv > maxLv then
					return reject(srcVer, string.format("UnverifiableSkillLevel: %s=%d > maxLevel(%d)", skillId, lv, maxLv), rawPaths, { "skill." .. skillId })
				end
			end
		end
	end
	if rawBuildings ~= nil then
		if type(rawBuildings) ~= "table" then
			return reject(srcVer, "CorruptSection: buildings tablo değil", rawPaths, { if isV7 then "activeCivilization.buildings" else "root.buildings" })
		end
		local smelterMaxLv = (Config.BUILDINGS and Config.BUILDINGS.IronSmelter and Config.BUILDINGS.IronSmelter.maxLevel) or 1
		for idx, b in ipairs(rawBuildings) do
			if type(b) ~= "table" then
				return reject(srcVer, "CorruptBuilding: buildings[" .. tostring(idx) .. "] tablo değil", rawPaths, { "buildings[" .. tostring(idx) .. "]" })
			end
			if b.definitionId == "IronSmelter" then
				local bLv = if b.level ~= nil then b.level else 1
				if not isPosInt(bLv) or bLv > smelterMaxLv then
					return reject(srcVer, string.format("UnverifiableBuildingInvestment: IronSmelter level=%s > maxLevel(%d)", tostring(bLv), smelterMaxLv), rawPaths, { "buildings[" .. tostring(idx) .. "]" })
				end
			end
		end
	end

	-- STEP 2: Deterministic kingdomId (zero GenerateGUID)
	local kingdomId: string
	if type(context.kingdomIdOverride) == "string" and context.kingdomIdOverride ~= "" then
		kingdomId = context.kingdomIdOverride
	else
		local idSeed = {
			userId = tostring(context.userId or "0"),
			civRunId = if type(rawCiv.civilizationRunId) == "string" then rawCiv.civilizationRunId else "",
			worldRunId = if type(rawCiv.worldRunId) == "string" then rawCiv.worldRunId else "",
			srcVer = srcVer,
		}
		local shortHash = string.sub(SchemaV8Migration.ComputeCanonicalChecksum(idSeed), 1, 12)
		kingdomId = string.format("Kingdom_U%s_%s", tostring(context.userId or "0"), shortHash)
	end

	-- Build target Schema v8 candidate seeded with canonical 14 starter items via Config.RNG.GetStarterCollection()
	local v8 = SchemaV8.CreateDefaultRecord({
		kingdomId = kingdomId,
		Config = Config,
		serverWorldRunId = if type(rawCiv.worldRunId) == "string" and rawCiv.worldRunId ~= "" then rawCiv.worldRunId else nil,
	})

	-- Migration metadata
	v8.legacyMeta.migrationSourceVersion = srcVer
	v8.legacyMeta.migrationPolicyVersion = SchemaV8Migration.POLICY_VERSION
	v8.legacyMeta.migratedAt = context.migratedAt
	v8.legacyMeta.v03Age = effectiveAge
	v8.legacyMeta.v03WorldRunId = if type(rawCiv.worldRunId) == "string" and rawCiv.worldRunId ~= "" then rawCiv.worldRunId else nil
	v8.legacyMeta.v03CivilizationRunId = if type(rawCiv.civilizationRunId) == "string" and rawCiv.civilizationRunId ~= "" then rawCiv.civilizationRunId else nil

	-- Account standard top-level fields
	markBucket("transformed", "root.schemaVersion")
	markBucket("preserved", "root.sessionId")
	markBucket("preserved", "root.sessionLockExpiresAt")
	markBucket("preserved", "root.saveRevision")
	markBucket("preserved", "root.lastSavedAt")
	markBucket("transformed", "root.lastTransitionId")
	markBucket("transformed", "root.lastTransitionReason")
	markBucket("transformed", "root.recentTransitionIds")
	markBucket("transformed", "root.persistentProfile")
	markBucket("transformed", "root.activeCivilization")

	-- Operations: sessionFence, saveRevision, recentTransitions
	v8.operations.sessionFence.sessionId = if type(rawRecord.sessionId) == "string" and rawRecord.sessionId ~= "" then rawRecord.sessionId else nil
	v8.operations.sessionFence.sessionLockExpiresAt = if isNonNegNum(rawRecord.sessionLockExpiresAt) then rawRecord.sessionLockExpiresAt else 0
	v8.operations.saveRevision = if isNonNegInt(rawRecord.saveRevision) then rawRecord.saveRevision else 0

	local preservedOpIds = {
		transitions = {} :: { string },
		rewards = {} :: { string },
		duels = {} :: { string },
	}
	local seenTr: { [string]: boolean } = {}
	if type(rawRecord.recentTransitionIds) == "table" then
		for _, trId in ipairs(rawRecord.recentTransitionIds) do
			if type(trId) == "string" and trId ~= "" and not seenTr[trId] then
				seenTr[trId] = true
				table.insert(preservedOpIds.transitions, trId)
				table.insert(v8.operations.recentTransitions, {
					operationId = trId,
					kind = if trId == rawRecord.lastTransitionId and type(rawRecord.lastTransitionReason) == "string" then rawRecord.lastTransitionReason else "LegacyTransition",
					status = "LegacyRingMigrated",
					timestamp = if isNonNegNum(rawLastSavedAt) then rawLastSavedAt else 0,
					historicalBoundedRingOnly = true,
				})
			end
		end
	end
	if type(rawRecord.lastTransitionId) == "string" and rawRecord.lastTransitionId ~= "" and not seenTr[rawRecord.lastTransitionId] then
		seenTr[rawRecord.lastTransitionId] = true
		table.insert(preservedOpIds.transitions, rawRecord.lastTransitionId)
		table.insert(v8.operations.recentTransitions, {
			operationId = rawRecord.lastTransitionId,
			kind = if type(rawRecord.lastTransitionReason) == "string" then rawRecord.lastTransitionReason else "LegacyTransition",
			status = "LegacyRingMigrated",
			timestamp = if isNonNegNum(rawLastSavedAt) then rawLastSavedAt else 0,
			historicalBoundedRingOnly = true,
		})
	end

	-- STEP 3: Profile fields (never clip valid high legacy values)
	v8.profile.mergeCount = if rawProf.mergeCount ~= nil then rawProf.mergeCount else 0
	v8.profile.kingLevel = if rawProf.playerLevel ~= nil then rawProf.playerLevel else 1
	v8.profile.kingXP = if rawProf.playerXP ~= nil then rawProf.playerXP else 0
	markBucket("preserved", "persistentProfile.mergeCount")
	markBucket("preserved", "persistentProfile.playerLevel")
	markBucket("preserved", "persistentProfile.playerXP")

	-- U02 #1 & #2: Age -> Keep & Age 3 Iron Legacy Entitlement (NEVER increments mergeCount)
	local targetKeepLv = AGE_TO_KEEP_LEVEL[effectiveAge]
	v8.kingdom.keepLevel = targetKeepLv
	local grantedIronAccess = (effectiveAge == 3)
	v8.profile.legacyEntitlements.ironAccessFromAge3 = grantedIronAccess
	markBucket("transformed", if isV7 then "activeCivilization.age" else "root.age")

	-- U02 #8: BattleTower -> Dungeon (1:1 target, equivalenceVerifiedInR16 = false)
	local rawTowerFloor = if rawProf.highestTowerFloor ~= nil then rawProf.highestTowerFloor else 0
	local rawFirstClears: { [string]: boolean } = {}
	if type(rawProf.encounterFirstClears) == "table" then
		for k, v in pairs(rawProf.encounterFirstClears) do
			if type(k) == "string" and k ~= "" and v == true then
				rawFirstClears[k] = true
			end
		end
	end
	v8.profile.dungeon.highestFloor = rawTowerFloor
	v8.profile.dungeon.firstClears = deepCopy(rawFirstClears)
	v8.profile.legacyEntitlements.battleTowerLegacyMapping = {
		v03HighestTowerFloor = rawTowerFloor,
		v03FirstClears = deepCopy(rawFirstClears),
		equivalenceVerifiedInR16 = false,
	}
	v8.legacyMeta.v03HighestTowerFloor = rawTowerFloor
	v8.legacyMeta.v03EncounterFirstClears = deepCopy(rawFirstClears)
	markBucket("transformed", "persistentProfile.highestTowerFloor")
	markBucket("preserved", "persistentProfile.encounterFirstClears")

	if type(rawProf.encounterCooldowns) == "table" then
		v8.legacyMeta.unmappedFields["profile.v03EncounterCooldowns"] = deepCopy(rawProf.encounterCooldowns)
		markBucket("legacyPreserved", "persistentProfile.encounterCooldowns")
	end

	if type(rawProf.duelStats) == "table" then
		v8.profile.duelStats = {
			wins = rawProf.duelStats.wins or 0,
			losses = rawProf.duelStats.losses or 0,
			draws = rawProf.duelStats.draws or 0,
		}
		markBucket("preserved", "persistentProfile.duelStats")
		for sk, sv in pairs(rawProf.duelStats) do
			if RAW_DUEL_STATS_KEYS[sk] then
				markBucket("preserved", "persistentProfile.duelStats." .. tostring(sk))
			else
				v8.legacyMeta.unmappedFields["persistentProfile.duelStats." .. tostring(sk)] = deepCopy(sv)
				markBucket("quarantined", "persistentProfile.duelStats." .. tostring(sk))
			end
		end
	end

	if type(rawProf.arenaStats) == "table" then
		local aw = rawProf.arenaStats.arenaWins or 0
		local al = rawProf.arenaStats.arenaLosses or 0
		local ad = rawProf.arenaStats.arenaDraws or 0
		local amp = math.max(rawProf.arenaStats.arenaMatchesPlayed or 0, aw + al + ad)
		v8.profile.arenaStats = {
			arenaWins = aw,
			arenaLosses = al,
			arenaDraws = ad,
			arenaMatchesPlayed = amp,
		}
		markBucket("preserved", "persistentProfile.arenaStats")
		for sk, sv in pairs(rawProf.arenaStats) do
			if RAW_ARENA_STATS_KEYS[sk] then
				markBucket("preserved", "persistentProfile.arenaStats." .. tostring(sk))
			else
				v8.legacyMeta.unmappedFields["persistentProfile.arenaStats." .. tostring(sk)] = deepCopy(sv)
				markBucket("quarantined", "persistentProfile.arenaStats." .. tostring(sk))
			end
		end
	end

	if type(rawProf.permanentUnlocks) == "table" then
		for k, v in pairs(rawProf.permanentUnlocks) do
			if type(k) == "string" and k ~= "" and v == true then
				v8.profile.permanentUnlocks[k] = true
			end
		end
		markBucket("preserved", "persistentProfile.permanentUnlocks")
	end

	-- Recent reward & duel dedup IDs (explicitly tagged historicalBoundedRingOnly = true)
	if type(rawProf.recentRewardIds) == "table" then
		for _, rid in ipairs(rawProf.recentRewardIds) do
			if type(rid) == "string" and rid ~= "" then
				table.insert(preservedOpIds.rewards, rid)
				v8.operations.rewardReceipts[rid] = {
					operationId = rid,
					kind = "LegacyRewardId",
					source = "V03BoundedRing",
					outcome = "PreviouslyProcessed",
					status = "LegacyRingMigrated",
					processedAt = if isNonNegNum(rawLastSavedAt) then rawLastSavedAt else 0,
					metadata = { historicalBoundedRingOnly = true },
				}
			end
		end
		markBucket("transformed", "persistentProfile.recentRewardIds")
	end
	if type(rawProf.recentDuelIds) == "table" then
		for _, did in ipairs(rawProf.recentDuelIds) do
			if type(did) == "string" and did ~= "" then
				table.insert(preservedOpIds.duels, did)
				v8.operations.duelReceipts[did] = {
					operationId = did,
					kind = "LegacyDuelId",
					source = "V03BoundedRing",
					outcome = "PreviouslyProcessed",
					status = "LegacyRingMigrated",
					processedAt = if isNonNegNum(rawLastSavedAt) then rawLastSavedAt else 0,
					metadata = { historicalBoundedRingOnly = true },
				}
			end
		end
		markBucket("transformed", "persistentProfile.recentDuelIds")
	end

	-- STEP 4: RNG Collection, Keep -> Race (U02 #7), King, Equipment, Shards
	local rngPrefix = if isV7 then "persistentProfile.rng" else "root.rng"
	markBucket("transformed", rngPrefix)
	local rawKeepActive = "Standard"
	local mappedKeeps: { [string]: any } = {}
	local knownOwnedCount = 0
	local unknownOwnedCount = 0

	if type(rawRng) == "table" then
		if type(rawRng.activeVariant) == "string" and rawRng.activeVariant ~= "" then
			rawKeepActive = rawRng.activeVariant
		end
		v8.legacyMeta.v03ActiveKeepVariant = rawKeepActive
		v8.profile.shards = if rawRng.shards ~= nil then rawRng.shards else 0
		v8.profile.activeKingId = if type(rawRng.activeKing) == "string" and rawRng.activeKing ~= "" then rawRng.activeKing else "VillageKing"
		if type(rawRng.equipped) == "table" then
			v8.profile.equipment = {
				Weapon = if type(rawRng.equipped.Weapon) == "string" and rawRng.equipped.Weapon ~= "" then rawRng.equipped.Weapon else "WoodenSword",
				Armor = if type(rawRng.equipped.Armor) == "string" and rawRng.equipped.Armor ~= "" then rawRng.equipped.Armor else "LeatherArmor",
			}
		else
			v8.profile.equipment = { Weapon = "WoodenSword", Armor = "LeatherArmor" }
		end

		-- Process owned collection items
		local rawCol = if type(rawRng.collection) == "table" then rawRng.collection else {}
		for itemId, owned in pairs(rawCol) do
			if type(itemId) == "string" and itemId ~= "" and owned == true then
				if KEEP_TO_RACE_KEY[itemId] ~= nil then
					v8.legacyMeta.v03KeepVariants[itemId] = true
					mappedKeeps[itemId] = {
						targetRaceKey = KEEP_TO_RACE_KEY[itemId],
						initialStage = 1,
						owned = true,
						wasActive = (rawKeepActive == itemId),
					}
					v8.profile.collection[itemId] = { stage = 1 }
					knownOwnedCount += 1
				elseif knownIds[itemId] then
					v8.profile.collection[itemId] = { stage = 1 }
					knownOwnedCount += 1
				else
					-- Unknown collection ID -> lossless quarantine (NEVER active!)
					v8.legacyMeta.unknownCollectionIds[itemId] = {
						legacyOwned = true,
						sourceSchema = srcVer,
					}
					unknownOwnedCount += 1
				end
			end
		end

		-- Ensure Standard keep starter migration entitlement is always present
		if mappedKeeps.Standard == nil then
			v8.legacyMeta.v03KeepVariants.Standard = true
			mappedKeeps.Standard = {
				targetRaceKey = KEEP_TO_RACE_KEY.Standard,
				initialStage = 1,
				owned = true,
				wasActive = (rawKeepActive == "Standard"),
			}
		end

		-- Account RNG subkeys & quarantine unknown ones
		for rk, rv in pairs(rawRng) do
			if RAW_RNG_KEYS[rk] then
				markBucket("transformed", rngPrefix .. "." .. tostring(rk))
			else
				v8.legacyMeta.unmappedFields[rngPrefix .. "." .. tostring(rk)] = deepCopy(rv)
				markBucket("quarantined", rngPrefix .. "." .. tostring(rk))
			end
		end
	else
		-- v1 record without rng table: default Standard keep -> Human migration entitlement, VillageKing, WoodenSword/LeatherArmor
		v8.legacyMeta.v03ActiveKeepVariant = "Standard"
		v8.legacyMeta.v03KeepVariants.Standard = true
		mappedKeeps.Standard = {
			targetRaceKey = "Human",
			initialStage = 1,
			owned = true,
			wasActive = true,
		}
		v8.profile.activeKingId = "VillageKing"
		v8.profile.equipment = { Weapon = "WoodenSword", Armor = "LeatherArmor" }
	end
	v8.profile.legacyEntitlements.keepRaceMigrations = mappedKeeps
	-- Do NOT fabricate R8 activeRaceId catalog IDs yet; keep activeRaceId = nil until R8
	v8.profile.activeRaceId = nil

	-- STEP 5: Normal Resources & U02 #3 IronOre -> Iron (3:1 ceil, zero Wood deducted)
	local resPrefix = if isV7 then "activeCivilization.resources" else "root.resources"
	markBucket("transformed", resPrefix)
	local rawIronOre = 0
	local rawIron = 0
	if type(rawResources) == "table" then
		for _, resId in ipairs({ "Wood", "Stone", "Food", "Gold" }) do
			if rawResources[resId] ~= nil then
				v8.kingdom.resources[resId] = rawResources[resId]
				markBucket("preserved", resPrefix .. "." .. resId)
			end
		end
		if rawResources.Iron ~= nil then
			rawIron = rawResources.Iron
			markBucket("preserved", resPrefix .. ".Iron")
		end
		if rawResources.IronOre ~= nil then
			rawIronOre = rawResources.IronOre
			markBucket("transformed", resPrefix .. ".IronOre")
		end
		for rk, rv in pairs(rawResources) do
			if not V7_KNOWN_RESOURCES[rk] then
				v8.legacyMeta.unmappedFields[resPrefix .. "." .. tostring(rk)] = deepCopy(rv)
				markBucket("quarantined", resPrefix .. "." .. tostring(rk))
			end
		end
	end
	local convertedIron = if rawIronOre > 0 then math.ceil(rawIronOre / 3) else 0
	v8.kingdom.resources.Iron = rawIron + convertedIron
	v8.legacyMeta.v03IronOre = rawIronOre

	-- Helper to append a ProtectedMigrationCompensation pending reward + receipt
	local function addProtectedMigrationReward(rewardId: string, opId: string, sourceTag: string, resGrant: { [string]: number })
		if not hasPositiveEntries(resGrant) then
			return
		end
		local items = { resources = deepCopy(resGrant) }
		local remaining = { resources = deepCopy(resGrant) }
		table.insert(v8.kingdom.pendingRewards.normal, {
			rewardId = rewardId,
			source = sourceTag,
			rewardType = "Resource",
			category = SchemaV8.PENDING_REWARD_CATEGORIES.ProtectedMigrationCompensation,
			protected = true,
			mergePolicy = "PreserveOnMerge",
			deliveryState = "Unclaimed",
			items = items,
			remaining = remaining,
			partialDelivery = { delivered = {}, claimCount = 0, lastClaimedAt = nil },
			operationId = opId,
			createdAt = context.migratedAt,
			expiresAt = nil,
		})
		v8.operations.rewardReceipts[opId] = {
			operationId = opId,
			kind = sourceTag,
			source = "SchemaV8Migration",
			outcome = "PendingProtectedClaim",
			status = "MigratedPendingClaim",
			processedAt = context.migratedAt,
			metadata = { rewardId = rewardId, policyVersion = SchemaV8Migration.POLICY_VERSION },
		}
	end

	-- STEP 6: Buildings & U02 #4 IronSmelter Removal + Verifiable Cost Refund
	local bPrefix = if isV7 then "activeCivilization.buildings" else "root.buildings"
	markBucket("transformed", bPrefix)
	local smelterRefundTotals: { [string]: number } = {}
	local removedSmelterCount = 0
	local smelterDef = Config.BUILDINGS and Config.BUILDINGS.IronSmelter
	local smelterUnitCost = if smelterDef and type(smelterDef.cost) == "table" then smelterDef.cost else { Wood = 120, Stone = 100, Gold = 50 }

	if type(rawBuildings) == "table" then
		for idx, b in ipairs(rawBuildings) do
			if b.definitionId == "IronSmelter" then
				removedSmelterCount += 1
				table.insert(v8.legacyMeta.v03Smelters, deepCopy(b))
				addResourceMap(smelterRefundTotals, smelterUnitCost)
			else
				local bId = if type(b.id) == "string" and b.id ~= ""
					then b.id
					else string.format("B_%d_%s", idx, tostring(b.definitionId or "Unknown"))
				local hasCoords = isFiniteNumber(b.gx) and isFiniteNumber(b.gz)
				local rec: { [string]: any } = {
					buildingId = bId,
					definitionId = tostring(b.definitionId or "House"),
					gx = if hasCoords then b.gx else nil,
					gz = if hasCoords then b.gz else nil,
					level = if isPosInt(b.level) then b.level else 1,
					variantId = if type(b.buildingVariantId) == "string" and b.buildingVariantId ~= "" then b.buildingVariantId else nil,
					pendingPlacement = if not hasCoords then true else nil,
				}
				table.insert(v8.kingdom.buildings, rec)
			end
		end
	end
	if removedSmelterCount > 0 then
		addProtectedMigrationReward(
			"MigV8_SmelterRefund_" .. kingdomId,
			"Op_MigV8_SmelterRefund_" .. kingdomId,
			"MigrationSmelterRefund",
			smelterRefundTotals
		)
	end

	-- STEP 7: U02 #5 Production Jobs (supports BOTH ProductionService.Serialize array & fixture map format)
	local prodPrefix = if isV7 then "activeCivilization.productionJobs" else "root.productionJobs"
	markBucket("transformed", prodPrefix)
	local prodOutputsGranted: { { buildingId: string, jobId: string, jobSeq: number, rewardId: string, outputs: { [string]: number } } } = {}
	local prodTotalOutputs: { [string]: number } = {}
	local prodSkippedDelivered = 0

	if type(rawProdJobs) == "table" then
		v8.legacyMeta.v03PendingOutputs = deepCopy(rawProdJobs)

		-- Collect delivered job IDs from map format if present
		local deliveredSet: { [string]: boolean } = {}
		if type(rawProdJobs.deliveredJobIds) == "table" then
			for _, dId in ipairs(rawProdJobs.deliveredJobIds) do
				if type(dId) == "string" and dId ~= "" then
					deliveredSet[dId] = true
					v8.operations.rewardReceipts["LegacyProd_" .. dId] = {
						operationId = "LegacyProd_" .. dId,
						kind = "LegacyProductionDelivered",
						source = "V03ProductionJobs",
						outcome = "PreviouslyDelivered",
						status = "LegacyRingMigrated",
						processedAt = if isNonNegNum(rawLastSavedAt) then rawLastSavedAt else 0,
						metadata = { historicalBoundedRingOnly = true },
					}
				end
			end
		end

		-- Normalize entries into deterministic sorted list of (buildingId, jobEntry)
		local normalizedJobs: { { buildingId: string, entry: any } } = {}
		if type(rawProdJobs.buildings) == "table" then
			local bKeys = sortedKeys(rawProdJobs.buildings)
			for _, bId in ipairs(bKeys) do
				local entry = rawProdJobs.buildings[bId]
				if type(entry) == "table" then
					table.insert(normalizedJobs, { buildingId = tostring(bId), entry = entry })
				end
			end
		elseif isArrayTable(rawProdJobs) then
			for idx, entry in ipairs(rawProdJobs) do
				if type(entry) == "table" then
					local bId = if type(entry.buildingId) == "string" and entry.buildingId ~= "" then entry.buildingId else ("SmelterIdx_" .. tostring(idx))
					table.insert(normalizedJobs, { buildingId = bId, entry = entry })
				end
			end
		end

		local seenCycleKeys: { [string]: boolean } = {}
		for idx, item in ipairs(normalizedJobs) do
			local bId = item.buildingId
			local entry = item.entry
			local recipe = RecipeCatalog.GetRecipe(entry.recipeId)
			if recipe then
				local stateStr = tostring(entry.state or "Idle")
				local effJobId = if type(entry.jobId) == "string" and entry.jobId ~= ""
					then entry.jobId
					elseif type(entry.pendingJobId) == "string" and entry.pendingJobId ~= "" then entry.pendingJobId
					else (bId .. "_Cycle_" .. tostring(idx))
				local jobSeq = if isPosInt(entry.jobSeq) then entry.jobSeq else 0
				local lastDelSeq: number? = if isNonNegInt(entry.lastDeliveredJobSeq)
					then entry.lastDeliveredJobSeq
					elseif isNonNegInt(entry.completedCount) then entry.completedCount
					else nil
				local lastDelId = if type(entry.lastDeliveredJobId) == "string" and entry.lastDeliveredJobId ~= "" then entry.lastDeliveredJobId else nil

				-- Evaluate delivery status combining jobSeq + lastDeliveredJobSeq + jobId + lastDeliveredJobId + deliveredSet
				local alreadyDelivered = false
				if stateStr == "Completed" and entry.outputPending ~= true then
					alreadyDelivered = true
				elseif jobSeq > 0 and lastDelSeq ~= nil then
					if jobSeq <= lastDelSeq then
						alreadyDelivered = true
					elseif deliveredSet[effJobId] == true and lastDelId == effJobId then
						alreadyDelivered = true
					end
				else
					if lastDelId == effJobId or deliveredSet[effJobId] == true then
						alreadyDelivered = true
					end
				end

				-- Determine if earned recipe output is owed (never refund inputs + grant output!)
				local isOutputPending = (entry.outputPending == true or stateStr == "OutputPending")
				local isConsumedActive = (entry.inputsConsumed == true)
					or ((stateStr == "Processing" or stateStr == "Running") and entry.inputsConsumed ~= false)
				local isWaitingOrUnconsumed = (stateStr == "WaitingForInputs" or stateStr == "Idle")
					or (stateStr == "Paused" and entry.inputsConsumed ~= true and not isOutputPending)

				if alreadyDelivered then
					prodSkippedDelivered += 1
				elseif (isOutputPending or isConsumedActive) and not isWaitingOrUnconsumed then
					local cycleKey = string.format("%s|%s|Seq%d", bId, effJobId, jobSeq)
					if not seenCycleKeys[cycleKey] then
						seenCycleKeys[cycleKey] = true
						local grantOut: { [string]: number } = {}
						if isOutputPending and type(entry.pendingOutputs) == "table" and hasPositiveEntries(entry.pendingOutputs) then
							addResourceMap(grantOut, entry.pendingOutputs)
						else
							addResourceMap(grantOut, recipe.Outputs)
						end
						if hasPositiveEntries(grantOut) then
							local rewardId = string.format("MigV8_Prod_%s_%s_Seq%d", bId, effJobId, jobSeq)
							local opId = "Op_" .. rewardId
							addProtectedMigrationReward(rewardId, opId, "MigrationProductionOutput", grantOut)
							addResourceMap(prodTotalOutputs, grantOut)
							table.insert(prodOutputsGranted, {
								buildingId = bId,
								jobId = effJobId,
								jobSeq = jobSeq,
								rewardId = rewardId,
								outputs = grantOut,
							})
						end
					end
				end
			end
		end
	end

	-- STEP 8: Skill Tree & U02 #6 Removed Skill Cumulative Refunds (SmeltingEfficiency & SmelterCapacity)
	local skillPrefix = if isV7 then "activeCivilization.civilizationSkills" else "root.civilizationSkills"
	markBucket("transformed", skillPrefix)
	local skillRefundTotals: { [string]: number } = {}
	local removedSkillSummary: { [string]: number } = {}
	if type(rawSkills) == "table" then
		local sKeys = sortedKeys(rawSkills)
		for _, skillId in ipairs(sKeys) do
			local lv = rawSkills[skillId]
			if REMOVED_SKILL_IDS[skillId] then
				if lv > 0 then
					v8.legacyMeta.v03RemovedSkills[skillId] = lv
					removedSkillSummary[skillId] = lv
					for stepLv = 1, lv do
						local stepCost = computeSkillStepCost(Config, skillId, stepLv, context.getSkillCost)
						addResourceMap(skillRefundTotals, stepCost)
					end
				end
			else
				v8.kingdom.skillTree[skillId] = lv
			end
		end
	end
	if hasPositiveEntries(skillRefundTotals) then
		addProtectedMigrationReward(
			"MigV8_SkillRefund_" .. kingdomId,
			"Op_MigV8_SkillRefund_" .. kingdomId,
			"MigrationSkillRefund",
			skillRefundTotals
		)
	end

	-- STEP 9: Workers, Soldiers, ArmyGroups & AssignmentTemplates (Normal migration is NOT Merge!)
	local wPrefix = if isV7 then "activeCivilization.workers" else "root.workers"
	markBucket("transformed", wPrefix)
	if type(rawWorkers) == "table" then
		for idx, w in ipairs(rawWorkers) do
			if type(w) == "table" then
				local workerId = "W_" .. tostring(idx)
				local tplId = "TPL_W_" .. tostring(idx)
				table.insert(v8.kingdom.workers, {
					workerId = workerId,
					variantId = if type(w.workerVariantId) == "string" and w.workerVariantId ~= "" then w.workerVariantId else "StandardWorker",
					templateId = tplId,
				})
				local isExternal = (type(w.assignedCampId) == "string" and w.assignedCampId ~= "")
					or (type(w.assignedRegionId) == "string" and w.assignedRegionId ~= "")
				local resState = if isExternal
					then "SuspendedExternal"
					elseif type(w.assignedResourceType) == "string" and w.assignedResourceType ~= "" then "Active"
					else "Unresolved"
				table.insert(v8.kingdom.assignmentTemplates, {
					templateId = tplId,
					role = if isExternal then "ExternalGather" else "Gather",
					resourceType = if type(w.assignedResourceType) == "string" and w.assignedResourceType ~= "" then w.assignedResourceType else nil,
					externalTargetRef = if isExternal then { regionId = w.assignedRegionId, campId = w.assignedCampId } else nil,
					targetCount = 1,
					resolutionState = resState,
				})
			end
		end
	end

	local cPrefix = if isV7 then "activeCivilization.combat" else "root.combat"
	markBucket("transformed", cPrefix)
	local squadGroups: { [number]: { string } } = {}
	if type(rawCombat) == "table" then
		if rawCombat.campConquered ~= nil then
			v8.legacyMeta.unmappedFields[cPrefix .. ".campConquered"] = rawCombat.campConquered == true
			markBucket("legacyPreserved", cPrefix .. ".campConquered")
		end
		if type(rawCombat.soldiers) == "table" then
			markBucket("transformed", cPrefix .. ".soldiers")
			for idx, s in ipairs(rawCombat.soldiers) do
				if type(s) == "table" then
					local sId = if type(s.id) == "string" and s.id ~= "" then s.id else ("S_" .. tostring(idx))
					local squadNum = if isPosInt(s.squadId) then s.squadId else nil
					local groupId = if squadNum then ("Squad_" .. tostring(squadNum)) else nil
					if squadNum then
						if not squadGroups[squadNum] then
							squadGroups[squadNum] = {}
						end
						table.insert(squadGroups[squadNum], sId)
					end
					local tplId: string? = nil
					if type(s.assignedGuardCampId) == "string" and s.assignedGuardCampId ~= "" then
						tplId = "TPL_GUARD_" .. sId
						table.insert(v8.kingdom.assignmentTemplates, {
							templateId = tplId,
							role = "ExternalGuard",
							externalTargetRef = { campId = s.assignedGuardCampId },
							unitType = tostring(s.unitType or "Infantry"),
							targetCount = 1,
							resolutionState = "SuspendedExternal",
						})
					end
					table.insert(v8.kingdom.soldiers, {
						soldierId = sId,
						unitType = tostring(s.unitType or "Infantry"),
						variantId = if type(s.soldierVariantId) == "string" and s.soldierVariantId ~= "" then s.soldierVariantId else nil,
						groupId = groupId,
						templateId = tplId,
					})
				end
			end
		end
		for cbk, cbv in pairs(rawCombat) do
			if not RAW_COMBAT_KEYS[cbk] then
				v8.legacyMeta.unmappedFields[cPrefix .. "." .. tostring(cbk)] = deepCopy(cbv)
				markBucket("quarantined", cPrefix .. "." .. tostring(cbk))
			end
		end
	end
	local sqKeys = sortedKeys(squadGroups)
	for _, sqNum in ipairs(sqKeys) do
		table.insert(v8.kingdom.armyGroups, {
			groupId = "Squad_" .. tostring(sqNum),
			name = "Squad " .. tostring(sqNum),
			formation = "Balanced",
			soldierIds = squadGroups[sqNum],
		})
	end

	-- STEP 10: Preserve external/runtime v0.3 fields losslessly in legacyMeta.unmappedFields
	v8.kingdom.lastAccountedAt = if isNonNegNum(rawLastSavedAt) then rawLastSavedAt else 0
	if isV7 then
		markBucket("legacyPreserved", "activeCivilization.worldRunId")
		markBucket("legacyPreserved", "activeCivilization.civilizationRunId")
		markBucket("preserved", "activeCivilization.lastSavedAt")
		if rawCiv.plotId ~= nil then
			v8.legacyMeta.unmappedFields["activeCivilization.plotId"] = rawCiv.plotId
			markBucket("legacyPreserved", "activeCivilization.plotId")
		end
		if rawCiv.worldBonuses ~= nil then
			v8.legacyMeta.unmappedFields["activeCivilization.worldBonuses"] = deepCopy(rawCiv.worldBonuses)
			markBucket("legacyPreserved", "activeCivilization.worldBonuses")
		end
		if rawCiv.lastOfflineRewardedAt ~= nil then
			v8.legacyMeta.unmappedFields["activeCivilization.lastOfflineRewardedAt"] = rawCiv.lastOfflineRewardedAt
			markBucket("legacyPreserved", "activeCivilization.lastOfflineRewardedAt")
		end
		if rawCiv.lastOfflineCivRunId ~= nil then
			v8.legacyMeta.unmappedFields["activeCivilization.lastOfflineCivRunId"] = rawCiv.lastOfflineCivRunId
			markBucket("legacyPreserved", "activeCivilization.lastOfflineCivRunId")
		end
	end

	local campPrefix = if isV7 then "activeCivilization.camps" else "root.camps"
	if rawCamps ~= nil then
		v8.legacyMeta.unmappedFields[campPrefix] = deepCopy(rawCamps)
		markBucket("legacyPreserved", campPrefix)
	end
	local defPrefix = if isV7 then "activeCivilization.defenses" else "root.defenses"
	if rawDefenses ~= nil then
		v8.legacyMeta.unmappedFields[defPrefix] = deepCopy(rawDefenses)
		markBucket("legacyPreserved", defPrefix)
	end
	local passPrefix = if isV7 then "activeCivilization.passiveIncome" else "root.passiveIncome"
	if rawPassive ~= nil then
		v8.legacyMeta.unmappedFields[passPrefix] = deepCopy(rawPassive)
		markBucket("legacyPreserved", passPrefix)
	end

	-- STEP 11: Capture ALL unknown top-level, profile, and civilization fields into legacyMeta.unmappedFields
	for k, v in pairs(rawRecord) do
		if not RAW_TOP_KEYS[k] then
			v8.legacyMeta.unmappedFields["root." .. tostring(k)] = deepCopy(v)
			markBucket("quarantined", "root." .. tostring(k))
		end
	end
	if isV7 then
		for k, v in pairs(rawProf) do
			if not RAW_PROFILE_KEYS[k] then
				v8.legacyMeta.unmappedFields["persistentProfile." .. tostring(k)] = deepCopy(v)
				markBucket("quarantined", "persistentProfile." .. tostring(k))
			end
		end
		for k, v in pairs(rawCiv) do
			if not RAW_CIV_KEYS[k] then
				v8.legacyMeta.unmappedFields["activeCivilization." .. tostring(k)] = deepCopy(v)
				markBucket("quarantined", "activeCivilization." .. tostring(k))
			end
		end
	end

	-- STEP 12: Finalize via SchemaV8.NormalizeRecord (enforces R3.1-F01 quarantine limit/collision & lossless report!)
	local finalV8, normErr = SchemaV8.NormalizeRecord(v8, {
		knownItemIds = knownIds,
		quarantineSoftByteLimit = softLimit,
	})
	if not finalV8 then
		return reject(srcVer, "PostMigrationNormalizeFailed: " .. tostring(normErr), rawPaths, { "postNormalize" })
	end

	-- Verify quarantine size didn't exceed softLimit (NormalizeRecord checks on added fields; check total quarantined bytes too)
	if finalV8.legacyMeta.quarantineReport.estimatedBytes > softLimit then
		return reject(srcVer, string.format("QuarantineLimitExceeded: karantina boyutu (%dB > %dB)", finalV8.legacyMeta.quarantineReport.estimatedBytes, softLimit), rawPaths, { "legacyMeta.unmappedFields" })
	end

	local outChecksum = SchemaV8Migration.ComputeCanonicalChecksum(finalV8)
	local manifest = SchemaV8Migration.BuildMigrationManifest({
		status = "Migrated",
		sourceSchemaVersion = srcVer,
		inputChecksum = inputChecksum,
		outputChecksum = outChecksum,
		alreadyV8 = false,
		rawPaths = rawPaths,
		accountedBuckets = buckets,
		ageToKeep = {
			v03Age = effectiveAge,
			targetKeepLevel = targetKeepLv,
			ironAccessFromAge3 = grantedIronAccess,
			mergeCountPreserved = finalV8.profile.mergeCount,
		},
		ironOreConversion = {
			rawIronOre = rawIronOre,
			convertedIron = convertedIron,
			woodDeducted = 0,
			finalIron = finalV8.kingdom.resources.Iron,
		},
		smelterRefunds = {
			removedCount = removedSmelterCount,
			refundedResources = smelterRefundTotals,
		},
		skillRefunds = {
			removedSkills = removedSkillSummary,
			refundedResources = skillRefundTotals,
		},
		productionOutputs = {
			grantedCycles = prodOutputsGranted,
			totalGrantedResources = prodTotalOutputs,
			skippedAlreadyDelivered = prodSkippedDelivered,
		},
		collectionMapping = {
			keepRaceMigrations = deepCopy(mappedKeeps),
			knownOwnedCount = knownOwnedCount,
			unknownQuarantinedCount = unknownOwnedCount,
		},
		entityCounts = {
			buildings = #finalV8.kingdom.buildings,
			removedSmelters = removedSmelterCount,
			workers = #finalV8.kingdom.workers,
			soldiers = #finalV8.kingdom.soldiers,
			assignmentTemplates = #finalV8.kingdom.assignmentTemplates,
			armyGroups = #finalV8.kingdom.armyGroups,
		},
		preservedOperationIds = preservedOpIds,
		quarantineSummary = deepCopy(finalV8.legacyMeta.quarantineReport),
		recordSize = SchemaV8.EstimateSerializedSize(finalV8),
		ambiguousOrUnmapped = {},
	})

	-- STEP 13: Independent result validation (unaccountedLossCount == 0, SchemaV8.ValidateRecord == true, input untouched)
	local resOk, resErrs = SchemaV8Migration.ValidateMigrationResult(rawRecord, finalV8, manifest, context)
	if not resOk then
		manifest.status = "Rejected"
		manifest.errors = resErrs
		return nil, manifest, table.concat(resErrs, "; ")
	end

	return finalV8, manifest, nil
end

return SchemaV8Migration
