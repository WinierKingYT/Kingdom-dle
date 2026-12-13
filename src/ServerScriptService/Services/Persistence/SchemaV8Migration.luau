-- ServerScriptService/Services/Persistence/SchemaV8Migration.luau
-- R3.2 / R3.2.1: Deterministic, lossless, idempotent v1..v7 -> Schema v8 migration engine, recursive leaf-path accounting,
-- entity integrity, fail-closed ambiguous record/production handling, and independent source-vs-target result verification.
-- Pure module: zero require() calls, zero DataStore calls, zero os.time(), zero GenerateGUID(), zero input mutation.
-- IMPORTANT: NEVER imported by runtime services; active runtime persistence remains SchemaMigrations.SCHEMA_VERSION = 7.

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

local VALID_PRODUCTION_STATES: { [string]: boolean } = {
	Idle = true,
	WaitingForInputs = true,
	Processing = true,
	Running = true,
	OutputPending = true,
	Paused = true,
	Completed = true,
}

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

local RAW_EQUIPPED_KEYS: { [string]: boolean } = {
	Weapon = true,
	Armor = true,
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

local RAW_SOLDIER_KEYS: { [string]: boolean } = {
	id = true,
	unitType = true,
	soldierVariantId = true,
	squadId = true,
	assignedGuardCampId = true,
	autoEnabled = true,
}

local RAW_WORKER_KEYS: { [string]: boolean } = {
	workerVariantId = true,
	assignedResourceType = true,
	assignedRegionId = true,
	assignedCampId = true,
	targetResourceId = true,
}

local RAW_BUILDING_KEYS: { [string]: boolean } = {
	id = true,
	definitionId = true,
	buildingVariantId = true,
	gx = true,
	gz = true,
	level = true,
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

-- R3.2-F02: Reject sparse or mixed-key arrays so ipairs NEVER silently skips records
local function validateDenseArray(tbl: any, path: string): (boolean, string?)
	if type(tbl) ~= "table" then
		return false, string.format("CorruptOrSparseArray: %s tablo değil", path)
	end
	local maxIdx = 0
	local count = 0
	for k in pairs(tbl) do
		if type(k) ~= "number" or k < 1 or math.floor(k) ~= k then
			return false, string.format("CorruptOrSparseArray: %s içinde geçersiz dizi anahtarı (%s)", path, tostring(k))
		end
		if k > maxIdx then
			maxIdx = k
		end
		count += 1
	end
	if count ~= maxIdx then
		return false, string.format("CorruptOrSparseArray: %s seyrek dizi (eleman=%d, maxIndex=%d)", path, count, maxIdx)
	end
	return true, nil
end

-- R3.2-F01: Collision-free canonical path segment escaping
local function escapePathSegment(seg: string): string
	local s = string.gsub(seg, "%%", "%%25")
	s = string.gsub(s, "%.", "%%2E")
	s = string.gsub(s, "%[", "%%5B")
	s = string.gsub(s, "%]", "%%5D")
	return s
end

local function joinKeyPath(prefix: string, key: any): string
	local seg = escapePathSegment(tostring(key))
	if prefix == "" then
		return seg
	end
	return prefix .. "." .. seg
end

local function joinIndexPath(prefix: string, idx: number): string
	return prefix .. "[" .. tostring(idx) .. "]"
end

-- R3.2-F01: Recursive full-tree leaf path collector (tables & array elements, collision-free)
local function collectAllLeafPaths(val: any, prefix: string, outPaths: { [string]: boolean }, seen: { [any]: boolean }?)
	if type(val) ~= "table" then
		if prefix ~= "" then
			outPaths[prefix] = true
		end
		return
	end
	local visited = seen or {}
	if visited[val] then
		if prefix ~= "" then
			outPaths[prefix] = true
		end
		return
	end
	visited[val] = true

	local hasAny = false
	if isArrayTable(val) then
		for i = 1, #val do
			hasAny = true
			collectAllLeafPaths(val[i], joinIndexPath(prefix, i), outPaths, visited)
		end
	else
		for k, v in pairs(val) do
			hasAny = true
			collectAllLeafPaths(v, joinKeyPath(prefix, k), outPaths, visited)
		end
	end
	if not hasAny and prefix ~= "" then
		outPaths[prefix] = true
	end
	visited[val] = nil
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

-- Non-cryptographic deterministic dual-32-bit FNV-1a equality fingerprint (NOT a cryptographic security guarantee)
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

-- Shared fail-closed production job analyzer (used by both MigrateToV8 and independent ValidateMigrationResult)
local function analyzeProductionJobs(rawProdJobs: any, RecipeCatalog: any): (
	boolean,
	string?,
	{
		grantedCycles: { { buildingId: string, jobId: string, jobSeq: number, rewardId: string, outputs: { [string]: number } } },
		totalGrantedResources: { [string]: number },
		skippedAlreadyDelivered: number,
		deliveredIds: { string },
	}?
)
	local result = {
		grantedCycles = {} :: { { buildingId: string, jobId: string, jobSeq: number, rewardId: string, outputs: { [string]: number } } },
		totalGrantedResources = {} :: { [string]: number },
		skippedAlreadyDelivered = 0,
		deliveredIds = {} :: { string },
	}
	if rawProdJobs == nil then
		return true, nil, result
	end
	if type(rawProdJobs) ~= "table" then
		return false, "CorruptProductionJobsFormat: productionJobs tablo değil", nil
	end
	if next(rawProdJobs) == nil then
		return true, nil, result
	end

	local deliveredSet: { [string]: boolean } = {}
	local normalizedJobs: { { buildingId: string, entry: any } } = {}

	if type(rawProdJobs.buildings) == "table" then
		-- Map format (e.g. fixture): validate deliveredJobIds if present
		for k in pairs(rawProdJobs) do
			if k ~= "buildings" and k ~= "deliveredJobIds" then
				return false, "CorruptProductionJobsFormat: bilinmeyen productionJobs üst anahtarı: " .. tostring(k), nil
			end
		end
		if rawProdJobs.deliveredJobIds ~= nil then
			local dOk, dErr = validateDenseArray(rawProdJobs.deliveredJobIds, "productionJobs.deliveredJobIds")
			if not dOk then
				return false, dErr, nil
			end
			for _, dId in ipairs(rawProdJobs.deliveredJobIds) do
				if type(dId) == "string" and dId ~= "" then
					deliveredSet[dId] = true
					table.insert(result.deliveredIds, dId)
				end
			end
		end
		local bKeys = sortedKeys(rawProdJobs.buildings)
		for _, bId in ipairs(bKeys) do
			local entry = rawProdJobs.buildings[bId]
			if type(entry) ~= "table" then
				return false, "CorruptProductionJobsFormat: productionJobs.buildings." .. tostring(bId) .. " tablo değil", nil
			end
			table.insert(normalizedJobs, { buildingId = tostring(bId), entry = entry })
		end
	else
		local arrOk, arrErr = validateDenseArray(rawProdJobs, "productionJobs")
		if not arrOk then
			return false, "CorruptProductionJobsFormat: " .. tostring(arrErr), nil
		end
		for idx, entry in ipairs(rawProdJobs) do
			if type(entry) ~= "table" then
				return false, "CorruptProductionJobsFormat: productionJobs[" .. tostring(idx) .. "] tablo değil", nil
			end
			local bId = if type(entry.buildingId) == "string" and entry.buildingId ~= "" then entry.buildingId else ("SmelterIdx_" .. tostring(idx))
			table.insert(normalizedJobs, { buildingId = bId, entry = entry })
		end
	end

	local seenCycleKeys: { [string]: boolean } = {}
	for idx, item in ipairs(normalizedJobs) do
		local bId = item.buildingId
		local entry = item.entry

		-- R3.2-F03: Unknown recipe MUST block migration instead of silently losing earned rights
		local recipe = RecipeCatalog.GetRecipe(entry.recipeId)
		if not recipe then
			return false, string.format("UnknownProductionRecipe: bilinmeyen tarif '%s' (%s)", tostring(entry.recipeId), bId), nil
		end

		local stateStr = tostring(entry.state or "Idle")
		if not VALID_PRODUCTION_STATES[stateStr] then
			return false, string.format("AmbiguousProductionState: geçersiz üretim durumu '%s' (%s)", stateStr, bId), nil
		end

		-- R3.2-F03: Contradictory or ambiguous delivery / consumed-input states MUST block migration
		if stateStr == "Completed" and entry.outputPending == true then
			return false, string.format("AmbiguousProductionDelivery: Completed ve outputPending aynı anda true (%s)", bId), nil
		end
		if stateStr == "Processing" and entry.inputsConsumed == false then
			return false, string.format("AmbiguousConsumedInputs: Processing durumunda inputsConsumed=false (%s)", bId), nil
		end
		if stateStr == "Paused" and entry.inputsConsumed == nil and entry.outputPending ~= true then
			return false, string.format("AmbiguousConsumedInputs: Paused durumunda inputsConsumed belirsiz (%s)", bId), nil
		end
		if entry.outputPending == true and entry.pendingOutputs ~= nil and type(entry.pendingOutputs) ~= "table" then
			return false, string.format("AmbiguousProductionDelivery: outputPending=true ancak pendingOutputs geçersiz (%s)", bId), nil
		end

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

		local isOutputPending = (entry.outputPending == true or stateStr == "OutputPending")
		local isConsumedActive = (entry.inputsConsumed == true)
			or ((stateStr == "Processing" or stateStr == "Running") and entry.inputsConsumed ~= false)
		local isWaitingOrUnconsumed = (stateStr == "WaitingForInputs" or stateStr == "Idle")
			or (stateStr == "Paused" and entry.inputsConsumed ~= true and not isOutputPending)

		if alreadyDelivered then
			result.skippedAlreadyDelivered += 1
		elseif (isOutputPending or isConsumedActive) and not isWaitingOrUnconsumed then
			local cycleKey = string.format("%s|%s|Seq%d", bId, effJobId, jobSeq)
			if seenCycleKeys[cycleKey] then
				-- R3.2-F03: Conflicting duplicate cycle identity blocks migration
				return false, string.format("ConflictingProductionJobId: çakışan üretim döngüsü (%s)", cycleKey), nil
			end
			seenCycleKeys[cycleKey] = true
			local grantOut: { [string]: number } = {}
			if isOutputPending and type(entry.pendingOutputs) == "table" and hasPositiveEntries(entry.pendingOutputs) then
				addResourceMap(grantOut, entry.pendingOutputs)
			else
				addResourceMap(grantOut, recipe.Outputs)
			end
			if hasPositiveEntries(grantOut) then
				local rewardId = string.format("MigV8_Prod_%s_%s_Seq%d", bId, effJobId, jobSeq)
				addResourceMap(result.totalGrantedResources, grantOut)
				table.insert(result.grantedCycles, {
					buildingId = bId,
					jobId = effJobId,
					jobSeq = jobSeq,
					rewardId = rewardId,
					outputs = grantOut,
				})
			end
		end
	end

	return true, nil, result
end

-- ============================================================================
-- Manifest Builder & Independent Result Validator (R3.2-E + R3.2-F04)
-- ============================================================================

function SchemaV8Migration.BuildMigrationManifest(params: {
	status: string,
	recordKind: string?,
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
		recordKind = params.recordKind or "Unknown",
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

local function findPendingEntryByPrefix(v8: any, prefix: string): { any }
	local out = {}
	if type(v8) == "table" and type(v8.kingdom) == "table" and type(v8.kingdom.pendingRewards) == "table" and type(v8.kingdom.pendingRewards.normal) == "table" then
		for _, e in ipairs(v8.kingdom.pendingRewards.normal) do
			if type(e) == "table" and type(e.rewardId) == "string" and string.sub(e.rewardId, 1, #prefix) == prefix then
				table.insert(out, e)
			end
		end
	end
	return out
end

-- R3.2-F04: Independently verifies ALL critical invariants directly from rawRecord vs v8Record
-- (catches tampered v8 values even if manifest.outputChecksum was recomputed!)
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
	local Config = context and context.Config
	local ContentCatalog = context and context.ContentCatalog
	local RecipeCatalog = context and context.RecipeCatalog
	if SchemaV8 then
		local knownIds = buildKnownCatalogIds(ContentCatalog, Config)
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

	-- Independent source-vs-target verification for v1..v7 -> v8 migrations (R3.2-F04)
	if manifest.status == "Migrated" and type(rawRecord) == "table" and Config and ContentCatalog and RecipeCatalog then
		local srcVer = tonumber(rawRecord.schemaVersion) or 1
		local isV7 = (srcVer == 7)
		local rawProf: { [string]: any } = if type(rawRecord.persistentProfile) == "table" then rawRecord.persistentProfile else {}
		local rawCiv: { [string]: any } = if type(rawRecord.activeCivilization) == "table" then rawRecord.activeCivilization else {}
		local hasCiv = (not isV7) or (type(rawRecord.activeCivilization) == "table")
		local rawRng: { [string]: any } = if isV7 and type(rawProf.rng) == "table"
			then rawProf.rng
			elseif type(rawProf.rng) == "table" then rawProf.rng
			elseif type(rawRecord.rng) == "table" then rawRecord.rng
			else {}
		local rawRes: { [string]: any } = if isV7 and type(rawCiv.resources) == "table"
			then rawCiv.resources
			elseif (not isV7) and type(rawRecord.resources) == "table" then rawRecord.resources
			else {}

		-- 1. Merge count, King level & XP, Shards
		if v8Record.profile.mergeCount ~= (rawProf.mergeCount or 0) then
			table.insert(errs, "IndependentCheck[mergeCount]: kaynak ve hedef uyuşmuyor")
		end
		if v8Record.profile.kingLevel ~= (rawProf.playerLevel or 1) then
			table.insert(errs, "IndependentCheck[kingLevel]: kaynak ve hedef uyuşmuyor")
		end
		if v8Record.profile.kingXP ~= (rawProf.playerXP or 0) then
			table.insert(errs, "IndependentCheck[kingXP]: kaynak ve hedef uyuşmuyor")
		end
		if v8Record.profile.shards ~= (rawRng.shards or 0) then
			table.insert(errs, "IndependentCheck[shards]: kaynak ve hedef uyuşmuyor")
		end

		-- 2. Normal resources & IronOre conversion + Age->Keep
		local rawAge = if hasCiv then (if isV7 then rawCiv.age else rawRecord.age) else 1
		local effAge = rawAge or 1
		if v8Record.kingdom.keepLevel ~= AGE_TO_KEEP_LEVEL[effAge] then
			table.insert(errs, "IndependentCheck[keepLevel]: Age->Keep eşlemesi uyuşmuyor")
		end
		if v8Record.profile.legacyEntitlements.ironAccessFromAge3 ~= (effAge == 3) then
			table.insert(errs, "IndependentCheck[ironAccessFromAge3]: Age 3 entitlement uyuşmuyor")
		end
		for _, resId in ipairs({ "Wood", "Stone", "Food", "Gold" }) do
			local expectedVal = if hasCiv and rawRes[resId] ~= nil then rawRes[resId] else 0
			if v8Record.kingdom.resources[resId] ~= expectedVal then
				table.insert(errs, "IndependentCheck[resources." .. resId .. "]: kaynak ve hedef uyuşmuyor")
			end
		end
		local rawIronOre = if hasCiv and rawRes.IronOre ~= nil then rawRes.IronOre else 0
		local rawIron = if hasCiv and rawRes.Iron ~= nil then rawRes.Iron else 0
		local expectedIron = rawIron + (if rawIronOre > 0 then math.ceil(rawIronOre / 3) else 0)
		if v8Record.kingdom.resources.Iron ~= expectedIron then
			table.insert(errs, string.format("IndependentCheck[resources.Iron]: beklenen=%s hedef=%s", tostring(expectedIron), tostring(v8Record.kingdom.resources.Iron)))
		end

		-- 3. IronSmelter refund & building count
		local rawB = if isV7 then rawCiv.buildings else rawRecord.buildings
		local expectedSmelterCount = 0
		local expectedNonSmelterCount = 0
		if type(rawB) == "table" then
			for _, b in ipairs(rawB) do
				if b.definitionId == "IronSmelter" then
					expectedSmelterCount += 1
				else
					expectedNonSmelterCount += 1
				end
			end
		end
		if #v8Record.kingdom.buildings ~= expectedNonSmelterCount or #v8Record.legacyMeta.v03Smelters ~= expectedSmelterCount then
			table.insert(errs, "IndependentCheck[buildings]: bina/smelter sayıları uyuşmuyor")
		end
		local smelterUnitCost = (Config.BUILDINGS and Config.BUILDINGS.IronSmelter and Config.BUILDINGS.IronSmelter.cost) or { Wood = 120, Stone = 100, Gold = 50 }
		local expectedSmelterRefund: { [string]: number } = {}
		for _ = 1, expectedSmelterCount do
			addResourceMap(expectedSmelterRefund, smelterUnitCost)
		end
		local actualSmelterRews = findPendingEntryByPrefix(v8Record, "MigV8_SmelterRefund_")
		if expectedSmelterCount > 0 then
			if #actualSmelterRews ~= 1 or not deepEquals(actualSmelterRews[1].items.resources, expectedSmelterRefund) then
				table.insert(errs, "IndependentCheck[smelterRefund]: beklenen tazminat tutarı uyuşmuyor")
			end
		elseif #actualSmelterRews ~= 0 then
			table.insert(errs, "IndependentCheck[smelterRefund]: beklenmeyen fazla smelter tazminatı")
		end

		-- 4. Skill refunds & kept skills
		local rawSk = if isV7 then rawCiv.civilizationSkills else rawRecord.civilizationSkills
		local expectedSkillRefund: { [string]: number } = {}
		if type(rawSk) == "table" then
			for skillId, lv in pairs(rawSk) do
				if REMOVED_SKILL_IDS[skillId] then
					for stepLv = 1, lv do
						addResourceMap(expectedSkillRefund, computeSkillStepCost(Config, skillId, stepLv, context.getSkillCost))
					end
				else
					if v8Record.kingdom.skillTree[skillId] ~= lv then
						table.insert(errs, "IndependentCheck[skillTree." .. tostring(skillId) .. "]: yetenek seviyesi uyuşmuyor")
					end
				end
			end
		end
		local actualSkillRews = findPendingEntryByPrefix(v8Record, "MigV8_SkillRefund_")
		if hasPositiveEntries(expectedSkillRefund) then
			if #actualSkillRews ~= 1 or not deepEquals(actualSkillRews[1].items.resources, expectedSkillRefund) then
				table.insert(errs, "IndependentCheck[skillRefund]: beklenen yetenek tazminatı uyuşmuyor")
			end
		elseif #actualSkillRews ~= 0 then
			table.insert(errs, "IndependentCheck[skillRefund]: beklenmeyen fazla yetenek tazminatı")
		end

		-- 5. Production output grants
		local rawProd = if isV7 then rawCiv.productionJobs else rawRecord.productionJobs
		local pOk, _, pRes = analyzeProductionJobs(rawProd, RecipeCatalog)
		if not pOk or not pRes then
			table.insert(errs, "IndependentCheck[productionJobs]: yeniden analiz başarısız")
		else
			local actualProdRews = findPendingEntryByPrefix(v8Record, "MigV8_Prod_")
			if #actualProdRews ~= #pRes.grantedCycles then
				table.insert(errs, "IndependentCheck[productionOutputs]: teslim edilen döngü sayısı uyuşmuyor")
			else
				local actualTotals: { [string]: number } = {}
				for _, e in ipairs(actualProdRews) do
					addResourceMap(actualTotals, e.items.resources)
				end
				if not deepEquals(actualTotals, pRes.totalGrantedResources) then
					table.insert(errs, "IndependentCheck[productionOutputs]: toplam üretim çıktısı uyuşmuyor")
				end
			end
			if rawProd ~= nil and not deepEquals(rawProd, v8Record.legacyMeta.v03PendingOutputs) then
				table.insert(errs, "IndependentCheck[v03PendingOutputs]: ham üretim kaydı birebir korunmamış")
			end
		end

		-- 6. Collection ownership (starters + owned known + quarantined unknown)
		local knownIds = buildKnownCatalogIds(ContentCatalog, Config)
		if type(rawRng.collection) == "table" then
			for id, owned in pairs(rawRng.collection) do
				if type(id) == "string" and id ~= "" and owned == true then
					if knownIds[id] then
						if v8Record.profile.collection[id] == nil then
							table.insert(errs, "IndependentCheck[collection." .. id .. "]: sahip olunan öğe kayıp")
						end
					else
						if v8Record.legacyMeta.unknownCollectionIds[id] == nil then
							table.insert(errs, "IndependentCheck[unknownCollection." .. id .. "]: bilinmeyen öğe karantinada yok")
						end
					end
				end
			end
		end

		-- 7. Duel & Arena stats
		if type(rawProf.duelStats) == "table" then
			for _, k in ipairs({ "wins", "losses", "draws" }) do
				if v8Record.profile.duelStats[k] ~= (rawProf.duelStats[k] or 0) then
					table.insert(errs, "IndependentCheck[duelStats." .. k .. "]: uyuşmuyor")
				end
			end
		end
		if type(rawProf.arenaStats) == "table" then
			local aw = rawProf.arenaStats.arenaWins or 0
			local al = rawProf.arenaStats.arenaLosses or 0
			local ad = rawProf.arenaStats.arenaDraws or 0
			local amp = math.max(rawProf.arenaStats.arenaMatchesPlayed or 0, aw + al + ad)
			if v8Record.profile.arenaStats.arenaWins ~= aw
				or v8Record.profile.arenaStats.arenaLosses ~= al
				or v8Record.profile.arenaStats.arenaDraws ~= ad
				or v8Record.profile.arenaStats.arenaMatchesPlayed ~= amp
			then
				table.insert(errs, "IndependentCheck[arenaStats]: uyuşmuyor")
			end
		end

		-- 8. Legacy operation IDs
		if type(rawProf.recentRewardIds) == "table" then
			for _, rid in ipairs(rawProf.recentRewardIds) do
				if type(rid) == "string" and rid ~= "" and v8Record.operations.rewardReceipts[rid] == nil then
					table.insert(errs, "IndependentCheck[rewardReceipt." .. rid .. "]: kayıp")
				end
			end
		end
		if type(rawProf.recentDuelIds) == "table" then
			for _, did in ipairs(rawProf.recentDuelIds) do
				if type(did) == "string" and did ~= "" and v8Record.operations.duelReceipts[did] == nil then
					table.insert(errs, "IndependentCheck[duelReceipt." .. did .. "]: kayıp")
				end
			end
		end

		-- 9. Workers, Soldiers & autoEnabled integrity
		local rawW = if isV7 then rawCiv.workers else rawRecord.workers
		local expectedW = if type(rawW) == "table" then #rawW else 0
		if #v8Record.kingdom.workers ~= expectedW then
			table.insert(errs, "IndependentCheck[workers]: işçi sayısı uyuşmuyor")
		end
		local rawC = if isV7 then rawCiv.combat else rawRecord.combat
		local rawS = if type(rawC) == "table" and type(rawC.soldiers) == "table" then rawC.soldiers else {}
		if #v8Record.kingdom.soldiers ~= #rawS then
			table.insert(errs, "IndependentCheck[soldiers]: asker sayısı uyuşmuyor")
		else
			for idx, s in ipairs(rawS) do
				if v8Record.kingdom.soldiers[idx].autoEnabled ~= s.autoEnabled then
					table.insert(errs, "IndependentCheck[soldiers[" .. tostring(idx) .. "].autoEnabled]: uyuşmuyor")
				end
			end
		end
	end

	return #errs == 0, errs
end

-- ============================================================================
-- Main Deterministic Migration Entry Point (R3.2-B / C / D / E + R3.2-F01..F04)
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

	local function reject(srcVer: number?, errMsg: string, rawPaths: { [string]: boolean }?, blocked: { string }?, recordKind: string?)
		local manifest = SchemaV8Migration.BuildMigrationManifest({
			status = "Rejected",
			recordKind = recordKind or "Rejected",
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

	local verCls = SchemaV8.ClassifyRecordVersion(rawRecord)
	if verCls.kind == "Corrupt" then
		return reject(nil, "CorruptRecord: " .. tostring(verCls.reason), nil, { "root" })
	elseif verCls.kind == "InvalidVersion" then
		return reject(nil, "InvalidSchemaVersion: " .. tostring(verCls.reason), nil, { "root.schemaVersion" })
	elseif verCls.kind == "UnsupportedFuture" then
		return reject(verCls.version, "UnsupportedFutureSchema: " .. tostring(verCls.reason), nil, { "root.schemaVersion" })
	end

	-- Idempotence path: record is ALREADY Schema v8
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
			recordKind = "AlreadyV8",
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
	-- v1..v7 -> v8 Deterministic Migration with Full Recursive Leaf Accounting
	-- ========================================================================
	local srcVer = verCls.version :: number
	local rawPaths: { [string]: boolean } = {}
	collectAllLeafPaths(rawRecord, "root", rawPaths, nil)

	local buckets = {
		preserved = {} :: { string },
		transformed = {} :: { string },
		legacyPreserved = {} :: { string },
		quarantined = {} :: { string },
		approvedRemoved = {} :: { string },
		blocked = {} :: { string },
	}
	local function markLeaf(bucketName: string, path: string)
		if rawPaths[path] then
			table.insert((buckets :: any)[bucketName], path)
		end
	end
	local function markAllLeavesUnder(bucketName: string, prefix: string, rawSub: any)
		local subPaths: { [string]: boolean } = {}
		collectAllLeafPaths(rawSub, prefix, subPaths, nil)
		for p in pairs(subPaths) do
			if rawPaths[p] then
				table.insert((buckets :: any)[bucketName], p)
			end
		end
	end
	-- R3.2-F01: Whole-subtree accounting ONLY succeeds if deepEquals(rawSub, targetSub) holds!
	local function markSubtreeAccounted(bucketName: string, prefix: string, rawSub: any, targetSub: any)
		if deepEquals(rawSub, targetSub) then
			markAllLeavesUnder(bucketName, prefix, rawSub)
		end
	end

	-- STEP 1: R3.2-F03 Valid v7 Profile-Only vs Full Civilization vs Corrupt/Incomplete checks
	local isV7 = (srcVer == 7)
	local recordKind = "LegacyV" .. tostring(srcVer)
	if isV7 then
		if rawRecord.persistentProfile == nil then
			return reject(srcVer, "MissingMandatoryProfile: v7 kaydında persistentProfile eksik", rawPaths, { "root.persistentProfile" })
		end
		if type(rawRecord.persistentProfile) ~= "table" then
			return reject(srcVer, "CorruptSection: persistentProfile tablo değil", rawPaths, { "root.persistentProfile" })
		end
		if rawRecord.activeCivilization ~= nil and type(rawRecord.activeCivilization) ~= "table" then
			return reject(srcVer, "CorruptSection: activeCivilization tablo değil", rawPaths, { "root.activeCivilization" })
		end
		if rawRecord.activeCivilization == nil then
			-- Valid SessionLockStore.LoadPlayer NewPlayer profile-only record MUST have real profile structure (not empty {})
			local rp = rawRecord.persistentProfile
			if rp.rng == nil and rp.mergeCount == nil and rp.playerLevel == nil then
				return reject(srcVer, "IncompleteOrCorruptProfile: boş persistentProfile yeni oyuncu kaydına dönüştürülemez", rawPaths, { "root.persistentProfile" })
			end
			recordKind = "ProfileOnlyV7"
		else
			recordKind = "FullCivilizationV7"
		end
	end

	local rawProf: { [string]: any } = if type(rawRecord.persistentProfile) == "table" then rawRecord.persistentProfile else {}
	local rawCiv: { [string]: any } = if type(rawRecord.activeCivilization) == "table" then rawRecord.activeCivilization else {}
	local hasCiv = (not isV7) or (recordKind == "FullCivilizationV7")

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

	-- Validate Age
	if hasCiv and rawAge ~= nil then
		if not isPosInt(rawAge) or AGE_TO_KEEP_LEVEL[rawAge] == nil then
			return reject(srcVer, string.format("AmbiguousAge: geçersiz veya bilinmeyen eski Age değeri (%s); yalnızca 1..3 desteklenir", tostring(rawAge)), rawPaths, { "age" }, recordKind)
		end
	end
	local effectiveAge = if hasCiv and rawAge ~= nil then rawAge else 1

	-- R3.2-F03: Validate required economic balances per documented schema version (never silently zero missing balances!)
	if hasCiv then
		if type(rawResources) ~= "table" then
			return reject(srcVer, "MissingCriticalResources: mevcut medeniyette resources tablosu eksik veya bozuk", rawPaths, { "resources" }, recordKind)
		end
		local requiredRes: { string } = if srcVer <= 4 then { "Wood", "Stone", "Food" } else { "Wood", "Stone", "Food", "Gold" }
		for _, reqKey in ipairs(requiredRes) do
			if rawResources[reqKey] == nil then
				return reject(srcVer, string.format("MissingCriticalResources: v%d kaydında resources.%s eksik", srcVer, reqKey), rawPaths, { "resources." .. reqKey }, recordKind)
			end
		end
		if isV7 and effectiveAge == 3 then
			if rawResources.Iron == nil or rawResources.IronOre == nil then
				return reject(srcVer, "MissingCriticalResources: v7 Age 3 kaydında Iron/IronOre eksik", rawPaths, { "resources.Iron" }, recordKind)
			end
		end
		for rk, rv in pairs(rawResources) do
			if V7_KNOWN_RESOURCES[rk] and not isNonNegNum(rv) then
				return reject(srcVer, string.format("CorruptResourceValue: resources.%s geçersiz (%s)", tostring(rk), tostring(rv)), rawPaths, { "resources." .. tostring(rk) }, recordKind)
			end
		end
	end

	-- Profile numeric/stats validation
	if rawProf.mergeCount ~= nil and not isNonNegInt(rawProf.mergeCount) then
		return reject(srcVer, "CorruptProfileField: mergeCount geçersiz", rawPaths, { "persistentProfile.mergeCount" }, recordKind)
	end
	if rawProf.playerLevel ~= nil and not isPosInt(rawProf.playerLevel) then
		return reject(srcVer, "CorruptProfileField: playerLevel geçersiz", rawPaths, { "persistentProfile.playerLevel" }, recordKind)
	end
	if rawProf.playerXP ~= nil and not isNonNegInt(rawProf.playerXP) then
		return reject(srcVer, "CorruptProfileField: playerXP geçersiz", rawPaths, { "persistentProfile.playerXP" }, recordKind)
	end
	if rawProf.highestTowerFloor ~= nil and not isNonNegInt(rawProf.highestTowerFloor) then
		return reject(srcVer, "CorruptProfileField: highestTowerFloor geçersiz", rawPaths, { "persistentProfile.highestTowerFloor" }, recordKind)
	end
	if rawProf.duelStats ~= nil then
		if type(rawProf.duelStats) ~= "table" then
			return reject(srcVer, "CorruptProfileField: duelStats tablo değil", rawPaths, { "persistentProfile.duelStats" }, recordKind)
		end
		for _, k in ipairs({ "wins", "losses", "draws" }) do
			if rawProf.duelStats[k] ~= nil and not isNonNegInt(rawProf.duelStats[k]) then
				return reject(srcVer, "CorruptStatsField: duelStats." .. k .. " geçersiz", rawPaths, { "persistentProfile.duelStats." .. k }, recordKind)
			end
		end
	end
	if rawProf.arenaStats ~= nil then
		if type(rawProf.arenaStats) ~= "table" then
			return reject(srcVer, "CorruptProfileField: arenaStats tablo değil", rawPaths, { "persistentProfile.arenaStats" }, recordKind)
		end
		for _, k in ipairs({ "arenaWins", "arenaLosses", "arenaDraws", "arenaMatchesPlayed" }) do
			if rawProf.arenaStats[k] ~= nil and not isNonNegInt(rawProf.arenaStats[k]) then
				return reject(srcVer, "CorruptStatsField: arenaStats." .. k .. " geçersiz", rawPaths, { "persistentProfile.arenaStats." .. k }, recordKind)
			end
		end
	end
	if rawRng ~= nil then
		if type(rawRng) ~= "table" then
			return reject(srcVer, "CorruptSection: rng tablo değil", rawPaths, { "rng" }, recordKind)
		end
		if rawRng.shards ~= nil and not isNonNegInt(rawRng.shards) then
			return reject(srcVer, "CorruptShards: rng.shards geçersiz", rawPaths, { "rng.shards" }, recordKind)
		end
	end

	-- R3.2-F02: Dense array checks on ALL list fields (never allow ipairs to skip sparse elements!)
	for _, pair in ipairs({
		{ tbl = rawRecord.recentTransitionIds, path = "root.recentTransitionIds" },
		{ tbl = rawProf.recentRewardIds, path = "root.persistentProfile.recentRewardIds" },
		{ tbl = rawProf.recentDuelIds, path = "root.persistentProfile.recentDuelIds" },
		{ tbl = rawBuildings, path = if isV7 then "root.activeCivilization.buildings" else "root.buildings" },
		{ tbl = rawWorkers, path = if isV7 then "root.activeCivilization.workers" else "root.workers" },
		{ tbl = rawCamps, path = if isV7 then "root.activeCivilization.camps" else "root.camps" },
		{ tbl = rawDefenses, path = if isV7 then "root.activeCivilization.defenses" else "root.defenses" },
	}) do
		if pair.tbl ~= nil then
			local dOk, dErr = validateDenseArray(pair.tbl, pair.path)
			if not dOk then
				return reject(srcVer, tostring(dErr), rawPaths, { pair.path }, recordKind)
			end
		end
	end
	if rawCombat ~= nil then
		if type(rawCombat) ~= "table" then
			return reject(srcVer, "CorruptSection: combat tablo değil", rawPaths, { "combat" }, recordKind)
		end
		if rawCombat.soldiers ~= nil then
			local sOk, sErr = validateDenseArray(rawCombat.soldiers, "combat.soldiers")
			if not sOk then
				return reject(srcVer, tostring(sErr), rawPaths, { "combat.soldiers" }, recordKind)
			end
		end
	end

	-- Validate skills
	if rawSkills ~= nil then
		if type(rawSkills) ~= "table" then
			return reject(srcVer, "CorruptSection: civilizationSkills tablo değil", rawPaths, { "civilizationSkills" }, recordKind)
		end
		for skillId, lv in pairs(rawSkills) do
			if not isNonNegInt(lv) then
				return reject(srcVer, string.format("CorruptSkillLevel: %s=%s", tostring(skillId), tostring(lv)), rawPaths, { "skill." .. tostring(skillId) }, recordKind)
			end
			if REMOVED_SKILL_IDS[skillId] then
				local sDef = Config.SKILLS and Config.SKILLS[skillId]
				local maxLv = if sDef then (sDef.maxLevel or 0) else 0
				if lv > maxLv then
					return reject(srcVer, string.format("UnverifiableSkillLevel: %s=%d > maxLevel(%d)", skillId, lv, maxLv), rawPaths, { "skill." .. skillId }, recordKind)
				end
			end
		end
	end

	-- R3.2-F02: Validate buildings strictly against Config.BUILDINGS (NEVER coerce unknown building to House!)
	if rawBuildings ~= nil then
		local smelterMaxLv = (Config.BUILDINGS and Config.BUILDINGS.IronSmelter and Config.BUILDINGS.IronSmelter.maxLevel) or 1
		for idx, b in ipairs(rawBuildings) do
			if type(b) ~= "table" then
				return reject(srcVer, "CorruptBuilding: buildings[" .. tostring(idx) .. "] tablo değil", rawPaths, { "buildings[" .. tostring(idx) .. "]" }, recordKind)
			end
			if type(b.definitionId) ~= "string" or not (Config.BUILDINGS and Config.BUILDINGS[b.definitionId]) then
				return reject(srcVer, string.format("InvalidBuildingDefinition: geçersiz bina tanımı '%s' (buildings[%d])", tostring(b.definitionId), idx), rawPaths, { "buildings[" .. tostring(idx) .. "]" }, recordKind)
			end
			if b.level ~= nil and not isPosInt(b.level) then
				return reject(srcVer, string.format("CorruptBuilding: geçersiz seviye '%s' (buildings[%d])", tostring(b.level), idx), rawPaths, { "buildings[" .. tostring(idx) .. "]" }, recordKind)
			end
			if b.definitionId == "IronSmelter" then
				local bLv = if b.level ~= nil then b.level else 1
				if bLv > smelterMaxLv then
					return reject(srcVer, string.format("UnverifiableBuildingInvestment: IronSmelter level=%d > maxLevel(%d)", bLv, smelterMaxLv), rawPaths, { "buildings[" .. tostring(idx) .. "]" }, recordKind)
				end
			end
		end
	end

	-- R3.2-F02: Validate soldiers strictly against Config.SOLDIER_TYPES (NEVER coerce unknown soldier to Infantry!)
	if type(rawCombat) == "table" and type(rawCombat.soldiers) == "table" then
		for idx, s in ipairs(rawCombat.soldiers) do
			if type(s) ~= "table" then
				return reject(srcVer, "CorruptSoldier: soldiers[" .. tostring(idx) .. "] tablo değil", rawPaths, { "soldiers[" .. tostring(idx) .. "]" }, recordKind)
			end
			if type(s.unitType) ~= "string" or not (Config.SOLDIER_TYPES and Config.SOLDIER_TYPES[s.unitType]) then
				return reject(srcVer, string.format("InvalidSoldierType: geçersiz asker sınıfı '%s' (soldiers[%d])", tostring(s.unitType), idx), rawPaths, { "soldiers[" .. tostring(idx) .. "]" }, recordKind)
			end
			if s.autoEnabled ~= nil and type(s.autoEnabled) ~= "boolean" then
				return reject(srcVer, string.format("CorruptSoldier: autoEnabled boolean değil (soldiers[%d])", idx), rawPaths, { "soldiers[" .. tostring(idx) .. "]" }, recordKind)
			end
		end
	end

	-- R3.2-F03: Pre-validate productionJobs fail-closed BEFORE building target record
	local prodOk, prodErr, prodAnalysis = analyzeProductionJobs(rawProdJobs, RecipeCatalog)
	if not prodOk or not prodAnalysis then
		return reject(srcVer, tostring(prodErr), rawPaths, { "productionJobs" }, recordKind)
	end

	-- STEP 2: Deterministic kingdomId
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

	local v8 = SchemaV8.CreateDefaultRecord({
		kingdomId = kingdomId,
		Config = Config,
		serverWorldRunId = if type(rawCiv.worldRunId) == "string" and rawCiv.worldRunId ~= "" then rawCiv.worldRunId else nil,
	})

	-- Quarantine writer with collision-free escaped key & fail-closed collision check
	local quarantineCollisions: { string } = {}
	local function putQuarantine(escapedKey: string, val: any, bucketPath: string)
		if v8.legacyMeta.unmappedFields[escapedKey] ~= nil then
			if not deepEquals(v8.legacyMeta.unmappedFields[escapedKey], val) then
				table.insert(quarantineCollisions, escapedKey)
				return
			end
		else
			v8.legacyMeta.unmappedFields[escapedKey] = deepCopy(val)
		end
		markSubtreeAccounted("quarantined", bucketPath, val, v8.legacyMeta.unmappedFields[escapedKey])
	end

	v8.legacyMeta.migrationSourceVersion = srcVer
	v8.legacyMeta.migrationPolicyVersion = SchemaV8Migration.POLICY_VERSION
	v8.legacyMeta.migratedAt = context.migratedAt
	v8.legacyMeta.v03Age = effectiveAge
	v8.legacyMeta.v03WorldRunId = if type(rawCiv.worldRunId) == "string" and rawCiv.worldRunId ~= "" then rawCiv.worldRunId else nil
	v8.legacyMeta.v03CivilizationRunId = if type(rawCiv.civilizationRunId) == "string" and rawCiv.civilizationRunId ~= "" then rawCiv.civilizationRunId else nil

	markLeaf("transformed", "root.schemaVersion")
	markLeaf("preserved", "root.sessionId")
	markLeaf("preserved", "root.sessionLockExpiresAt")
	markLeaf("preserved", "root.saveRevision")
	markLeaf("preserved", "root.lastSavedAt")
	markLeaf("transformed", "root.lastTransitionId")
	markLeaf("transformed", "root.lastTransitionReason")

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
		for idx, trId in ipairs(rawRecord.recentTransitionIds) do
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
			markLeaf("transformed", joinIndexPath("root.recentTransitionIds", idx))
		end
		if #rawRecord.recentTransitionIds == 0 then
			markLeaf("transformed", "root.recentTransitionIds")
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

	-- STEP 3: Profile fields
	local profPrefix = "root.persistentProfile"
	v8.profile.mergeCount = if rawProf.mergeCount ~= nil then rawProf.mergeCount else 0
	v8.profile.kingLevel = if rawProf.playerLevel ~= nil then rawProf.playerLevel else 1
	v8.profile.kingXP = if rawProf.playerXP ~= nil then rawProf.playerXP else 0
	markLeaf("preserved", profPrefix .. ".mergeCount")
	markLeaf("preserved", profPrefix .. ".playerLevel")
	markLeaf("preserved", profPrefix .. ".playerXP")

	-- U02 #1 & #2: Age -> Keep & Age 3 Iron Legacy Entitlement
	local targetKeepLv = AGE_TO_KEEP_LEVEL[effectiveAge]
	v8.kingdom.keepLevel = targetKeepLv
	local grantedIronAccess = (effectiveAge == 3)
	v8.profile.legacyEntitlements.ironAccessFromAge3 = grantedIronAccess
	markLeaf("transformed", if isV7 then "root.activeCivilization.age" else "root.age")

	-- U02 #8: BattleTower -> Dungeon
	local rawTowerFloor = if rawProf.highestTowerFloor ~= nil then rawProf.highestTowerFloor else 0
	local rawFirstClears: { [string]: boolean } = {}
	if type(rawProf.encounterFirstClears) == "table" then
		for k, v in pairs(rawProf.encounterFirstClears) do
			if type(k) == "string" and k ~= "" and v == true then
				rawFirstClears[k] = true
			end
		end
		markSubtreeAccounted("preserved", profPrefix .. ".encounterFirstClears", rawProf.encounterFirstClears, rawFirstClears)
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
	markLeaf("transformed", profPrefix .. ".highestTowerFloor")

	if type(rawProf.encounterCooldowns) == "table" then
		v8.legacyMeta.unmappedFields["profile.v03EncounterCooldowns"] = deepCopy(rawProf.encounterCooldowns)
		markSubtreeAccounted("legacyPreserved", profPrefix .. ".encounterCooldowns", rawProf.encounterCooldowns, v8.legacyMeta.unmappedFields["profile.v03EncounterCooldowns"])
	end

	if type(rawProf.duelStats) == "table" then
		v8.profile.duelStats = {
			wins = rawProf.duelStats.wins or 0,
			losses = rawProf.duelStats.losses or 0,
			draws = rawProf.duelStats.draws or 0,
		}
		for sk, sv in pairs(rawProf.duelStats) do
			local p = joinKeyPath(profPrefix .. ".duelStats", sk)
			if RAW_DUEL_STATS_KEYS[sk] then
				markLeaf("preserved", p)
			else
				putQuarantine(joinKeyPath("persistentProfile.duelStats", sk), sv, p)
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
		for sk, sv in pairs(rawProf.arenaStats) do
			local p = joinKeyPath(profPrefix .. ".arenaStats", sk)
			if RAW_ARENA_STATS_KEYS[sk] then
				markLeaf("preserved", p)
			else
				putQuarantine(joinKeyPath("persistentProfile.arenaStats", sk), sv, p)
			end
		end
	end

	if type(rawProf.permanentUnlocks) == "table" then
		for k, v in pairs(rawProf.permanentUnlocks) do
			if type(k) == "string" and k ~= "" and v == true then
				v8.profile.permanentUnlocks[k] = true
			end
		end
		markSubtreeAccounted("preserved", profPrefix .. ".permanentUnlocks", rawProf.permanentUnlocks, v8.profile.permanentUnlocks)
	end

	if type(rawProf.recentRewardIds) == "table" then
		for idx, rid in ipairs(rawProf.recentRewardIds) do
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
			markLeaf("transformed", joinIndexPath(profPrefix .. ".recentRewardIds", idx))
		end
		if #rawProf.recentRewardIds == 0 then
			markLeaf("transformed", profPrefix .. ".recentRewardIds")
		end
	end
	if type(rawProf.recentDuelIds) == "table" then
		for idx, did in ipairs(rawProf.recentDuelIds) do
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
			markLeaf("transformed", joinIndexPath(profPrefix .. ".recentDuelIds", idx))
		end
		if #rawProf.recentDuelIds == 0 then
			markLeaf("transformed", profPrefix .. ".recentDuelIds")
		end
	end

	-- STEP 4: RNG Collection, Keep -> Race (U02 #7), King, Equipment, Shards
	local rngPathPrefix = if isV7 then (profPrefix .. ".rng") else "root.rng"
	local rngQPrefix = if isV7 then "persistentProfile.rng" else "root.rng"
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
			for ek, ev in pairs(rawRng.equipped) do
				local ep = joinKeyPath(rngPathPrefix .. ".equipped", ek)
				if RAW_EQUIPPED_KEYS[ek] then
					markLeaf("preserved", ep)
				else
					putQuarantine(joinKeyPath(rngQPrefix .. ".equipped", ek), ev, ep)
				end
			end
		else
			v8.profile.equipment = { Weapon = "WoodenSword", Armor = "LeatherArmor" }
		end

		if type(rawRng.collection) == "table" then
			for itemId, owned in pairs(rawRng.collection) do
				local cp = joinKeyPath(rngPathPrefix .. ".collection", itemId)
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
						markLeaf("transformed", cp)
					elseif knownIds[itemId] then
						v8.profile.collection[itemId] = { stage = 1 }
						knownOwnedCount += 1
						markLeaf("transformed", cp)
					else
						v8.legacyMeta.unknownCollectionIds[itemId] = {
							legacyOwned = true,
							sourceSchema = srcVer,
						}
						unknownOwnedCount += 1
						markLeaf("quarantined", cp)
					end
				else
					putQuarantine(joinKeyPath(rngQPrefix .. ".collection", itemId), owned, cp)
				end
			end
			if next(rawRng.collection) == nil then
				markLeaf("transformed", rngPathPrefix .. ".collection")
			end
		end

		if mappedKeeps.Standard == nil then
			v8.legacyMeta.v03KeepVariants.Standard = true
			mappedKeeps.Standard = {
				targetRaceKey = KEEP_TO_RACE_KEY.Standard,
				initialStage = 1,
				owned = true,
				wasActive = (rawKeepActive == "Standard"),
			}
		end

		markLeaf("transformed", rngPathPrefix .. ".activeVariant")
		markLeaf("preserved", rngPathPrefix .. ".activeKing")
		markLeaf("preserved", rngPathPrefix .. ".shards")
		for rk, rv in pairs(rawRng) do
			if not RAW_RNG_KEYS[rk] then
				putQuarantine(joinKeyPath(rngQPrefix, rk), rv, joinKeyPath(rngPathPrefix, rk))
			end
		end
	else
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
	v8.profile.activeRaceId = nil

	-- STEP 5: Normal Resources & U02 #3 IronOre -> Iron (3:1 ceil, zero Wood deducted)
	local civPathPrefix = if isV7 then "root.activeCivilization" else "root"
	local civQPrefix = if isV7 then "activeCivilization" else "root"
	local resPathPrefix = civPathPrefix .. ".resources"
	local rawIronOre = 0
	local rawIron = 0
	if hasCiv and type(rawResources) == "table" then
		for _, resId in ipairs({ "Wood", "Stone", "Food", "Gold" }) do
			if rawResources[resId] ~= nil then
				v8.kingdom.resources[resId] = rawResources[resId]
				markLeaf("preserved", resPathPrefix .. "." .. resId)
			end
		end
		if rawResources.Iron ~= nil then
			rawIron = rawResources.Iron
			markLeaf("preserved", resPathPrefix .. ".Iron")
		end
		if rawResources.IronOre ~= nil then
			rawIronOre = rawResources.IronOre
			markLeaf("transformed", resPathPrefix .. ".IronOre")
		end
		for rk, rv in pairs(rawResources) do
			if not V7_KNOWN_RESOURCES[rk] then
				putQuarantine(joinKeyPath(civQPrefix .. ".resources", rk), rv, joinKeyPath(resPathPrefix, rk))
			end
		end
	end
	local convertedIron = if rawIronOre > 0 then math.ceil(rawIronOre / 3) else 0
	v8.kingdom.resources.Iron = rawIron + convertedIron
	v8.legacyMeta.v03IronOre = rawIronOre

	local function addProtectedMigrationReward(rewardId: string, opId: string, sourceTag: string, resGrant: { [string]: number })
		if not hasPositiveEntries(resGrant) then
			return
		end
		table.insert(v8.kingdom.pendingRewards.normal, {
			rewardId = rewardId,
			source = sourceTag,
			rewardType = "Resource",
			category = SchemaV8.PENDING_REWARD_CATEGORIES.ProtectedMigrationCompensation,
			protected = true,
			mergePolicy = "PreserveOnMerge",
			deliveryState = "Unclaimed",
			items = { resources = deepCopy(resGrant) },
			remaining = { resources = deepCopy(resGrant) },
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

	-- STEP 6: Buildings & U02 #4 IronSmelter Removal + Verifiable Cost Refund (leaf-level accounting!)
	local bPathPrefix = civPathPrefix .. ".buildings"
	local smelterRefundTotals: { [string]: number } = {}
	local removedSmelterCount = 0
	local smelterDef = Config.BUILDINGS and Config.BUILDINGS.IronSmelter
	local smelterUnitCost = if smelterDef and type(smelterDef.cost) == "table" then smelterDef.cost else { Wood = 120, Stone = 100, Gold = 50 }

	if type(rawBuildings) == "table" then
		for idx, b in ipairs(rawBuildings) do
			local elemPath = joinIndexPath(bPathPrefix, idx)
			if b.definitionId == "IronSmelter" then
				removedSmelterCount += 1
				local copied = deepCopy(b)
				table.insert(v8.legacyMeta.v03Smelters, copied)
				addResourceMap(smelterRefundTotals, smelterUnitCost)
				markSubtreeAccounted("approvedRemoved", elemPath, b, copied)
			else
				local bId = if type(b.id) == "string" and b.id ~= ""
					then b.id
					else string.format("B_%d_%s", idx, b.definitionId)
				local hasCoords = isFiniteNumber(b.gx) and isFiniteNumber(b.gz)
				table.insert(v8.kingdom.buildings, {
					buildingId = bId,
					definitionId = b.definitionId,
					gx = if hasCoords then b.gx else nil,
					gz = if hasCoords then b.gz else nil,
					level = if isPosInt(b.level) then b.level else 1,
					variantId = if type(b.buildingVariantId) == "string" and b.buildingVariantId ~= "" then b.buildingVariantId else nil,
					pendingPlacement = if not hasCoords then true else nil,
				})
				for bk, bv in pairs(b) do
					local bp = joinKeyPath(elemPath, bk)
					if RAW_BUILDING_KEYS[bk] then
						markLeaf("preserved", bp)
					else
						putQuarantine(joinKeyPath(joinIndexPath(civQPrefix .. ".buildings", idx), bk), bv, bp)
					end
				end
			end
		end
		if #rawBuildings == 0 then
			markLeaf("preserved", bPathPrefix)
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

	-- STEP 7: U02 #5 Production Jobs (whole-subtree copy proof + pre-validated cycle grants)
	local prodPathPrefix = civPathPrefix .. ".productionJobs"
	if type(rawProdJobs) == "table" then
		v8.legacyMeta.v03PendingOutputs = deepCopy(rawProdJobs)
		markSubtreeAccounted("transformed", prodPathPrefix, rawProdJobs, v8.legacyMeta.v03PendingOutputs)
		for _, dId in ipairs(prodAnalysis.deliveredIds) do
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
		for _, cyc in ipairs(prodAnalysis.grantedCycles) do
			addProtectedMigrationReward(cyc.rewardId, "Op_" .. cyc.rewardId, "MigrationProductionOutput", cyc.outputs)
		end
	end

	-- STEP 8: Skill Tree & U02 #6 Removed Skill Cumulative Refunds (leaf-level accounting!)
	local skillPathPrefix = civPathPrefix .. ".civilizationSkills"
	local skillRefundTotals: { [string]: number } = {}
	local removedSkillSummary: { [string]: number } = {}
	if type(rawSkills) == "table" then
		local sKeys = sortedKeys(rawSkills)
		for _, skillId in ipairs(sKeys) do
			local lv = rawSkills[skillId]
			local sp = joinKeyPath(skillPathPrefix, skillId)
			if REMOVED_SKILL_IDS[skillId] then
				if lv > 0 then
					v8.legacyMeta.v03RemovedSkills[skillId] = lv
					removedSkillSummary[skillId] = lv
					for stepLv = 1, lv do
						addResourceMap(skillRefundTotals, computeSkillStepCost(Config, skillId, stepLv, context.getSkillCost))
					end
				end
				markLeaf("approvedRemoved", sp)
			else
				v8.kingdom.skillTree[skillId] = lv
				markLeaf("preserved", sp)
			end
		end
		if next(rawSkills) == nil then
			markLeaf("preserved", skillPathPrefix)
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

	-- STEP 9: Workers, Soldiers, ArmyGroups & AssignmentTemplates (R3.2-F02: autoEnabled + targetResourceId + leaf accounting!)
	local wPathPrefix = civPathPrefix .. ".workers"
	if type(rawWorkers) == "table" then
		for idx, w in ipairs(rawWorkers) do
			local elemPath = joinIndexPath(wPathPrefix, idx)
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
					targetResourceId = if type(w.targetResourceId) == "string" and w.targetResourceId ~= "" then w.targetResourceId else nil,
					externalTargetRef = if isExternal then { regionId = w.assignedRegionId, campId = w.assignedCampId } else nil,
					targetCount = 1,
					resolutionState = resState,
				})
				for wk, wv in pairs(w) do
					local wp = joinKeyPath(elemPath, wk)
					if RAW_WORKER_KEYS[wk] then
						markLeaf("transformed", wp)
					else
						putQuarantine(joinKeyPath(joinIndexPath(civQPrefix .. ".workers", idx), wk), wv, wp)
					end
				end
			end
		end
		if #rawWorkers == 0 then
			markLeaf("preserved", wPathPrefix)
		end
	end

	local cPathPrefix = civPathPrefix .. ".combat"
	local squadGroups: { [number]: { string } } = {}
	if type(rawCombat) == "table" then
		if rawCombat.campConquered ~= nil then
			v8.legacyMeta.unmappedFields[civQPrefix .. ".combat.campConquered"] = rawCombat.campConquered == true
			markLeaf("legacyPreserved", cPathPrefix .. ".campConquered")
		end
		if type(rawCombat.soldiers) == "table" then
			local sPathPrefix = cPathPrefix .. ".soldiers"
			for idx, s in ipairs(rawCombat.soldiers) do
				local elemPath = joinIndexPath(sPathPrefix, idx)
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
						unitType = s.unitType,
						autoEnabled = s.autoEnabled,
						targetCount = 1,
						resolutionState = "SuspendedExternal",
					})
				end
				table.insert(v8.kingdom.soldiers, {
					soldierId = sId,
					unitType = s.unitType,
					variantId = if type(s.soldierVariantId) == "string" and s.soldierVariantId ~= "" then s.soldierVariantId else nil,
					groupId = groupId,
					templateId = tplId,
					autoEnabled = s.autoEnabled,
				})
				for sk, sv in pairs(s) do
					local sp = joinKeyPath(elemPath, sk)
					if RAW_SOLDIER_KEYS[sk] then
						markLeaf("transformed", sp)
					else
						putQuarantine(joinKeyPath(joinIndexPath(civQPrefix .. ".combat.soldiers", idx), sk), sv, sp)
					end
				end
			end
			if #rawCombat.soldiers == 0 then
				markLeaf("preserved", sPathPrefix)
			end
		end
		for cbk, cbv in pairs(rawCombat) do
			if not RAW_COMBAT_KEYS[cbk] then
				putQuarantine(joinKeyPath(civQPrefix .. ".combat", cbk), cbv, joinKeyPath(cPathPrefix, cbk))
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

	-- STEP 10: Preserve external/runtime v0.3 subtrees with deepEquals proof
	v8.kingdom.lastAccountedAt = if isNonNegNum(rawLastSavedAt) then rawLastSavedAt else 0
	if isV7 and hasCiv then
		markLeaf("legacyPreserved", "root.activeCivilization.worldRunId")
		markLeaf("legacyPreserved", "root.activeCivilization.civilizationRunId")
		markLeaf("preserved", "root.activeCivilization.lastSavedAt")
		if rawCiv.plotId ~= nil then
			v8.legacyMeta.unmappedFields["activeCivilization.plotId"] = rawCiv.plotId
			markLeaf("legacyPreserved", "root.activeCivilization.plotId")
		end
		if rawCiv.worldBonuses ~= nil then
			v8.legacyMeta.unmappedFields["activeCivilization.worldBonuses"] = deepCopy(rawCiv.worldBonuses)
			markSubtreeAccounted("legacyPreserved", "root.activeCivilization.worldBonuses", rawCiv.worldBonuses, v8.legacyMeta.unmappedFields["activeCivilization.worldBonuses"])
		end
		if rawCiv.lastOfflineRewardedAt ~= nil then
			v8.legacyMeta.unmappedFields["activeCivilization.lastOfflineRewardedAt"] = rawCiv.lastOfflineRewardedAt
			markLeaf("legacyPreserved", "root.activeCivilization.lastOfflineRewardedAt")
		end
		if rawCiv.lastOfflineCivRunId ~= nil then
			v8.legacyMeta.unmappedFields["activeCivilization.lastOfflineCivRunId"] = rawCiv.lastOfflineCivRunId
			markLeaf("legacyPreserved", "root.activeCivilization.lastOfflineCivRunId")
		end
	end

	if rawCamps ~= nil then
		local qk = civQPrefix .. ".camps"
		v8.legacyMeta.unmappedFields[qk] = deepCopy(rawCamps)
		markSubtreeAccounted("legacyPreserved", civPathPrefix .. ".camps", rawCamps, v8.legacyMeta.unmappedFields[qk])
	end
	if rawDefenses ~= nil then
		local qk = civQPrefix .. ".defenses"
		v8.legacyMeta.unmappedFields[qk] = deepCopy(rawDefenses)
		markSubtreeAccounted("legacyPreserved", civPathPrefix .. ".defenses", rawDefenses, v8.legacyMeta.unmappedFields[qk])
	end
	if rawPassive ~= nil then
		local qk = civQPrefix .. ".passiveIncome"
		v8.legacyMeta.unmappedFields[qk] = deepCopy(rawPassive)
		markSubtreeAccounted("legacyPreserved", civPathPrefix .. ".passiveIncome", rawPassive, v8.legacyMeta.unmappedFields[qk])
	end

	-- STEP 11: Capture ALL unknown top-level, profile, and civilization fields with collision-free escaped keys
	for k, v in pairs(rawRecord) do
		if not RAW_TOP_KEYS[k] then
			putQuarantine(joinKeyPath("root", k), v, joinKeyPath("root", k))
		end
	end
	if isV7 then
		for k, v in pairs(rawProf) do
			if not RAW_PROFILE_KEYS[k] then
				putQuarantine(joinKeyPath("persistentProfile", k), v, joinKeyPath(profPrefix, k))
			end
		end
		if hasCiv then
			for k, v in pairs(rawCiv) do
				if not RAW_CIV_KEYS[k] then
					putQuarantine(joinKeyPath("activeCivilization", k), v, joinKeyPath("root.activeCivilization", k))
				end
			end
		end
	end

	if #quarantineCollisions > 0 then
		return reject(srcVer, "QuarantineKeyCollision: " .. table.concat(quarantineCollisions, ", "), rawPaths, quarantineCollisions, recordKind)
	end

	-- STEP 12: Finalize via SchemaV8.NormalizeRecord (enforces R3.1-F01 quarantine soft limit & lossless report)
	local finalV8, normErr = SchemaV8.NormalizeRecord(v8, {
		knownItemIds = knownIds,
		quarantineSoftByteLimit = softLimit,
	})
	if not finalV8 then
		return reject(srcVer, "PostMigrationNormalizeFailed: " .. tostring(normErr), rawPaths, { "postNormalize" }, recordKind)
	end
	if finalV8.legacyMeta.quarantineReport.estimatedBytes > softLimit then
		return reject(srcVer, string.format("QuarantineLimitExceeded: karantina boyutu (%dB > %dB)", finalV8.legacyMeta.quarantineReport.estimatedBytes, softLimit), rawPaths, { "legacyMeta.unmappedFields" }, recordKind)
	end

	local outChecksum = SchemaV8Migration.ComputeCanonicalChecksum(finalV8)
	local manifest = SchemaV8Migration.BuildMigrationManifest({
		status = "Migrated",
		recordKind = recordKind,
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
			grantedCycles = prodAnalysis.grantedCycles,
			totalGrantedResources = prodAnalysis.totalGrantedResources,
			skippedAlreadyDelivered = prodAnalysis.skippedAlreadyDelivered,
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

	-- STEP 13: Independent source-vs-target verification (R3.2-F04)
	local resOk, resErrs = SchemaV8Migration.ValidateMigrationResult(rawRecord, finalV8, manifest, context)
	if not resOk then
		manifest.status = "Rejected"
		manifest.errors = resErrs
		return nil, manifest, table.concat(resErrs, "; ")
	end

	return finalV8, manifest, nil
end

return SchemaV8Migration
