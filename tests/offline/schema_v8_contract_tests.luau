-- tests/offline/schema_v8_contract_tests.luau
-- R3.1-G: Offline Schema v8 data contract, pending-reward contract, lossless normalization, size estimation,
-- and active Schema v7 isolation tests (25 required scenarios).
-- Loads REAL production SchemaV8, Config, ContentCatalog, ProfileSanitizer, and SchemaMigrations in Lune Luau VM.
-- NOTE: These are DATA CONTRACT tests ONLY; they do NOT certify unimplemented V0.5 runtime mechanics (Merge, Dungeon, Market, DurableSettlement).
-- Usage: lune run tests/offline/schema_v8_contract_tests.luau

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local passed = 0
local failed = 0

local function check(name: string, cond: boolean, detail: string?)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL [" .. name .. "]: " .. tostring(detail or "assertion failed"))
	end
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

local function hasErrorCode(errs: { any }, code: string): boolean
	for _, e in ipairs(errs) do
		if e.code == code then
			return true
		end
	end
	return false
end

local baseEnv: { [string]: any } = {
	Vector3 = roblox.Vector3,
	Color3 = roblox.Color3,
	math = math,
	table = table,
	string = string,
	pairs = pairs,
	ipairs = ipairs,
	type = type,
	tonumber = tonumber,
	tostring = tostring,
	next = next,
	pcall = pcall,
	error = error,
	os = os,
	print = print,
}

local function loadPureModule(path: string, name: string, extraEnv: { [string]: any }?)
	local env = table.clone(baseEnv)
	if extraEnv then
		for k, v in pairs(extraEnv) do
			env[k] = v
		end
	end
	return luau.load(luau.compile(fs.readFile(path)), { debugName = name, environment = env })()
end

local ContentCatalog = loadPureModule("src/ReplicatedStorage/Shared/ContentCatalog.luau", "ContentCatalog")
local Config = loadPureModule("src/ReplicatedStorage/Shared/Config.luau", "Config", {
	script = {
		Parent = {
			ContentCatalog = "CC",
			WaitForChild = function(_s, k)
				return if k == "ContentCatalog" then "CC" else nil
			end,
		},
	},
	require = function(m)
		return if m == "CC" then ContentCatalog else {}
	end,
})
local ProfileSanitizer = loadPureModule("src/ServerScriptService/Services/Persistence/ProfileSanitizer.luau", "ProfileSanitizer")
local SchemaMigrations = loadPureModule("src/ServerScriptService/Services/Persistence/SchemaMigrations.luau", "SchemaMigrations")
local SchemaV8 = loadPureModule("src/ServerScriptService/Services/Persistence/SchemaV8.luau", "SchemaV8")

-- ============================================================================
-- 1. Default v8 record creation
-- ============================================================================
local defRec = SchemaV8.CreateDefaultRecord({
	kingdomId = "Kingdom_Test_001",
	Config = Config,
	serverWorldRunId = "World_Test_A",
})
check("01_default_schemaVersion_8", SchemaV8.GetSchemaVersion(defRec) == 8)
check("01_default_kingdomId", defRec.kingdom.kingdomId == "Kingdom_Test_001")
check("01_default_starter_stage_1", defRec.profile.collection.StandardInfantry ~= nil and defRec.profile.collection.StandardInfantry.stage == 1)
check("01_default_starter_count_matches_catalog", (function()
	local n = 0
	for _ in pairs(defRec.profile.collection) do
		n += 1
	end
	return n == 14
end)())
local okDef, errsDef = SchemaV8.ValidateRecord(defRec)
check("01_default_validates", okDef, if #errsDef > 0 then errsDef[1].code .. ":" .. errsDef[1].detail else nil)

-- Deterministic idGenerator injection
local seq = 0
local genRec = SchemaV8.CreateDefaultRecord({
	idGenerator = function()
		seq += 1
		return "Kingdom_Gen_" .. tostring(seq)
	end,
})
check("01_idGenerator_used", genRec.kingdom.kingdomId == "Kingdom_Gen_1")
check("01_no_config_no_hardcoded_starters", next(genRec.profile.collection) == nil)

-- ============================================================================
-- 2. Two default records are deeply independent
-- ============================================================================
local recA = SchemaV8.CreateDefaultRecord({ kingdomId = "K_A", Config = Config })
local recB = SchemaV8.CreateDefaultRecord({ kingdomId = "K_B", Config = Config })
recA.profile.mergeCount = 2
recA.profile.collection.StandardInfantry.stage = 4
recA.profile.pity.goldWheel = 15
recA.profile.duelStats.wins = 9
recA.profile.arenaStats.arenaWins = 7
recA.kingdom.resources.Wood = 999
table.insert(recA.kingdom.buildings, { buildingId = "B1", definitionId = "House", gx = 2, gz = 3, level = 1 })
table.insert(recA.kingdom.pendingRewards.normal, { rewardId = "R1" })
recA.operations.rewardReceipts.op1 = { operationId = "op1", kind = "Reward", status = "Committed" }
recA.legacyMeta.unmappedFields["root.x"] = 1

check("02_indep_profile_merge", recB.profile.mergeCount == 0)
check("02_indep_collection_stage", recB.profile.collection.StandardInfantry.stage == 1)
check("02_indep_pity", recB.profile.pity.goldWheel == 0)
check("02_indep_duel_arena", recB.profile.duelStats.wins == 0 and recB.profile.arenaStats.arenaWins == 0)
check("02_indep_resources", recB.kingdom.resources.Wood == 0)
check("02_indep_buildings", #recB.kingdom.buildings == 0)
check("02_indep_pending", #recB.kingdom.pendingRewards.normal == 0)
check("02_indep_receipts", recB.operations.rewardReceipts.op1 == nil)
check("02_indep_legacy", recB.legacyMeta.unmappedFields["root.x"] == nil)

-- ============================================================================
-- 3. All mandatory fields exist across all 4 sections
-- ============================================================================
for _, field in ipairs({
	"mergeCount", "kingLevel", "kingXP", "collection", "equipment", "shards",
	"pity", "royalSpinEntitlements", "dungeon", "achievements", "claimedCollectionSets",
	"duelStats", "arenaStats", "daily", "rankingCounters", "permanentUnlocks", "legacyEntitlements",
}) do
	check("03_profile_has_" .. field, defRec.profile[field] ~= nil)
end
for _, field in ipairs({
	"kingdomId", "generation", "keepLevel", "plotSize", "buildings", "wall",
	"skillTree", "resources", "workers", "soldiers", "assignmentTemplates", "armyGroups",
	"constructionJobs", "trainingJobs", "monuments", "buffInventory", "activeBuffs",
	"offlineSnapshot", "lastAccountedAt", "pendingRewards", "marketQuota", "mergeProtectionUntil",
}) do
	check("03_kingdom_has_" .. field, defRec.kingdom[field] ~= nil)
end
for _, field in ipairs({
	"sessionFence", "saveRevision", "recentTransitions", "rewardReceipts", "duelReceipts", "purchaseReceipts",
}) do
	check("03_operations_has_" .. field, defRec.operations[field] ~= nil)
end
for _, field in ipairs({
	"v03Smelters", "v03PendingOutputs", "v03KeepVariants", "v03EncounterFirstClears",
	"v03RemovedSkills", "unknownCollectionIds", "unmappedFields", "quarantineReport",
}) do
	check("03_legacyMeta_has_" .. field, defRec.legacyMeta[field] ~= nil)
end

-- ============================================================================
-- 4. Exact data type validation
-- ============================================================================
local badTypes = SchemaV8.CloneRecord(defRec)
badTypes.profile.mergeCount = "2" :: any
badTypes.kingdom.generation = 0
badTypes.kingdom.buildings = "not_a_table" :: any
badTypes.operations.saveRevision = -5
local okBad, errsBad = SchemaV8.ValidateRecord(badTypes)
check("04_bad_types_rejected", not okBad)
check("04_bad_types_multiple_errors", #errsBad >= 4)

-- ============================================================================
-- 5. Missing mandatory fields & corrupt record never auto-zeroed
-- ============================================================================
local missingKingdomId = SchemaV8.CreateDefaultRecord(nil)
local okNoKid, errsNoKid = SchemaV8.ValidateRecord(missingKingdomId)
check("05_missing_kingdomId_flagged", not okNoKid and hasErrorCode(errsNoKid, "MISSING_FIELD"))

local corruptNonTable, corruptErr = SchemaV8.NormalizeRecord("corrupt_blob")
check("05_corrupt_non_table_rejected", corruptNonTable == nil and type(corruptErr) == "string")

local corruptSection = { schemaVersion = 8, profile = "broken", kingdom = {}, operations = {}, legacyMeta = {} }
local normCorruptSec, secErr = SchemaV8.NormalizeRecord(corruptSection)
check("05_corrupt_section_rejected_not_zeroed", normCorruptSec == nil and type(secErr) == "string")

-- ============================================================================
-- 6. Invalid schemaVersion rejection
-- ============================================================================
for _, badVer in ipairs({ nil, "8", 0, -1, 7.5, 0 / 0, math.huge, -math.huge } :: { any }) do
	local r = { schemaVersion = badVer, profile = {}, kingdom = {}, operations = {}, legacyMeta = {} }
	local cls = SchemaV8.ClassifyRecordVersion(r)
	check("06_invalid_ver_" .. tostring(badVer), cls.kind == "InvalidVersion" and cls.canMigrate == false)
	local okV = SchemaV8.ValidateRecord(r)
	check("06_validate_rejects_" .. tostring(badVer), not okV)
	local normV = SchemaV8.NormalizeRecord(r)
	check("06_normalize_rejects_" .. tostring(badVer), normV == nil)
end

-- ============================================================================
-- 7. Future schema version rejection (v9, v99)
-- ============================================================================
for _, futVer in ipairs({ 9, 99 }) do
	local fut = SchemaV8.CloneRecord(defRec)
	fut.schemaVersion = futVer
	local cls = SchemaV8.ClassifyRecordVersion(fut)
	check("07_future_v" .. futVer .. "_classified", cls.kind == "UnsupportedFuture" and cls.canMigrate == false)
	local okF, errsF = SchemaV8.ValidateRecord(fut)
	check("07_future_v" .. futVer .. "_validate_rejected", not okF and hasErrorCode(errsF, "INVALID_SCHEMA_VERSION"))
	local normF, errF = SchemaV8.NormalizeRecord(fut)
	check("07_future_v" .. futVer .. "_normalize_rejected", normF == nil and type(errF) == "string")
end

-- ============================================================================
-- 8. Normalization idempotence & zero hidden random IDs
-- ============================================================================
local partialV8 = {
	schemaVersion = 8,
	profile = {
		mergeCount = 3,
		kingLevel = 22,
		kingXP = 4100,
		shards = 350,
		collection = {
			StandardInfantry = { stage = 2 },
		},
	},
	kingdom = {
		-- Intentionally omit kingdomId to prove NormalizeRecord does NOT invent random IDs
		generation = 4,
		keepLevel = 5,
		buildings = {},
		resources = { Wood = 1200, Stone = 800, Food = 500, Gold = 2500, Iron = 90 },
	},
	operations = { saveRevision = 12 },
	legacyMeta = {},
	extraRootUnknown = { note = "keep_me" },
}
local norm1, nErr1 = SchemaV8.NormalizeRecord(partialV8)
check("08_norm1_ok", norm1 ~= nil and nErr1 == nil, tostring(nErr1))
check("08_no_random_kingdomId_invented", norm1 ~= nil and norm1.kingdom.kingdomId == nil)
local norm2, nErr2 = SchemaV8.NormalizeRecord(norm1)
check("08_norm2_ok", norm2 ~= nil and nErr2 == nil, tostring(nErr2))
check("08_idempotent_deep_equal", norm1 ~= nil and norm2 ~= nil and deepEquals(norm1, norm2))

-- ============================================================================
-- 9. NaN / Infinity / negative handling & non-clipping of valid high legacy values
-- ============================================================================
local numTest = SchemaV8.CloneRecord(defRec)
numTest.profile.shards = 0 / 0
numTest.profile.kingXP = math.huge
numTest.kingdom.resources.Wood = -50
numTest.kingdom.resources.Gold = -math.huge
-- High valid legacy values must NOT be clipped to unapproved balance caps
numTest.profile.kingLevel = 75
numTest.profile.mergeCount = 5
numTest.kingdom.resources.Stone = 9876543
numTest.kingdom.keepLevel = 15

local okNum, errsNum = SchemaV8.ValidateRecord(numTest)
check("09_validate_flags_nan_inf_neg", not okNum and hasErrorCode(errsNum, "INVALID_NUMBER"))

local normNum, nnErr, nnDiag = SchemaV8.NormalizeRecord(numTest)
check("09_norm_ok", normNum ~= nil and nnErr == nil)
check("09_nan_inf_neg_sanitized", normNum.profile.shards == 0 and normNum.profile.kingXP == 0 and normNum.kingdom.resources.Wood == 0 and normNum.kingdom.resources.Gold == 0)
check("09_diag_counted_invalid_numbers", nnDiag ~= nil and nnDiag.sanitizedNumbers >= 4)
check("09_high_legacy_values_not_clipped", normNum.profile.kingLevel == 75 and normNum.profile.mergeCount == 5 and normNum.kingdom.resources.Stone == 9876543 and normNum.kingdom.keepLevel == 15)
local okNormNum = SchemaV8.ValidateRecord(normNum)
check("09_normalized_validates_cleanly", okNormNum)

-- ============================================================================
-- 10. Collection stages 1..4 validation (unowned omitted)
-- ============================================================================
local colTest = SchemaV8.CloneRecord(defRec)
colTest.profile.collection.RoyalKnight = { stage = 4 }
colTest.profile.collection.BadStage0 = { stage = 0 }
colTest.profile.collection.BadStage5 = { stage = 5 }
colTest.profile.collection.BadStageFrac = { stage = 2.5 }
local okCol, errsCol = SchemaV8.ValidateRecord(colTest)
check("10_invalid_stages_rejected", not okCol and hasErrorCode(errsCol, "INVALID_COLLECTION_STAGE"))

local colValid = SchemaV8.CloneRecord(defRec)
colValid.profile.collection.RoyalKnight = { stage = 4 }
colValid.profile.collection.FireMage = { stage = 2 }
check("10_valid_stages_1_to_4_pass", SchemaV8.ValidateRecord(colValid))

-- ============================================================================
-- 11. Unknown collection IDs preserved losslessly in legacyMeta.unknownCollectionIds
-- ============================================================================
local knownIds = ContentCatalog.GetStarterCollection()
knownIds.RoyalKnight = true
local unkColRec = SchemaV8.CloneRecord(defRec)
unkColRec.profile.collection.RoyalKnight = { stage = 3 }
unkColRec.profile.collection.LegacyEventSkin_2025 = { stage = 2 }
local okUnkActive, errsUnkActive = SchemaV8.ValidateRecord(unkColRec, { knownItemIds = knownIds })
check("11_unknown_in_active_flagged", not okUnkActive and hasErrorCode(errsUnkActive, "UNKNOWN_COLLECTION_ITEM"))

local normUnkCol, _, diagUnkCol = SchemaV8.NormalizeRecord(unkColRec, { knownItemIds = knownIds })
check("11_unknown_quarantined_not_active", normUnkCol.profile.collection.LegacyEventSkin_2025 == nil and normUnkCol.legacyMeta.unknownCollectionIds.LegacyEventSkin_2025 ~= nil and normUnkCol.legacyMeta.unknownCollectionIds.LegacyEventSkin_2025.stage == 2)
check("11_known_preserved", normUnkCol.profile.collection.RoyalKnight ~= nil and normUnkCol.profile.collection.RoyalKnight.stage == 3)
check("11_quarantine_report_updated", diagUnkCol.quarantinedCollections == 1 and normUnkCol.legacyMeta.quarantineReport.unknownCollectionCount == 1)
check("11_normalized_validates_with_knownIds", SchemaV8.ValidateRecord(normUnkCol, { knownItemIds = knownIds }))

-- ============================================================================
-- 12. Resource (5 normal) vs Shard (profile.shards) separation
-- ============================================================================
local resSep = SchemaV8.CloneRecord(defRec)
resSep.kingdom.resources.Shard = 50 :: any
resSep.kingdom.resources.IronOre = 120 :: any
local okResSep, errsResSep = SchemaV8.ValidateRecord(resSep)
check("12_shard_and_ironore_forbidden_in_resources", not okResSep and hasErrorCode(errsResSep, "FORBIDDEN_RESOURCE_KEY"))

local normResSep = SchemaV8.NormalizeRecord(resSep)
check("12_forbidden_resources_removed_from_wallet", normResSep.kingdom.resources.Shard == nil and normResSep.kingdom.resources.IronOre == nil)
check("12_forbidden_resources_quarantined_losslessly", normResSep.legacyMeta.unmappedFields["kingdom.resources.Shard"] == 50 and normResSep.legacyMeta.unmappedFields["kingdom.resources.IronOre"] == 120)
check("12_shard_remains_in_profile_only", normResSep.profile.shards == 0)

-- ============================================================================
-- 13. kingdomId vs generation vs serverWorldRunId separation
-- ============================================================================
local idSep = SchemaV8.CreateDefaultRecord({ kingdomId = "Kingdom_Stable_42", serverWorldRunId = "World_Srv_9" })
idSep.kingdom.generation = 3
check("13_ids_distinct", idSep.kingdom.kingdomId ~= idSep.operations.sessionFence.serverWorldRunId and type(idSep.kingdom.generation) == "number")
check("13_validates", SchemaV8.ValidateRecord(idSep))

-- ============================================================================
-- 14. Assignment templates preserved with zero physical NPCs + unresolved external target
-- ============================================================================
local tplRec = SchemaV8.CloneRecord(defRec)
tplRec.kingdom.workers = {}
tplRec.kingdom.soldiers = {}
tplRec.kingdom.assignmentTemplates = {
	{
		templateId = "TPL_FOOD_1",
		role = "Gather",
		resourceType = "Food",
		targetBuildingId = "Farm_1",
		targetCount = 2,
		resolutionState = "Active",
	},
	{
		templateId = "TPL_EXT_CAMP_1",
		role = "ExternalGather",
		resourceType = "Iron",
		externalTargetRef = { regionId = "OldServer_IronMine", campId = "Camp_99" },
		targetCount = 2,
		resolutionState = "SuspendedExternal",
	},
}
check("14_templates_valid_without_npcs", #tplRec.kingdom.workers == 0 and #tplRec.kingdom.soldiers == 0 and SchemaV8.ValidateRecord(tplRec))
check("14_external_template_suspended", tplRec.kingdom.assignmentTemplates[2].resolutionState == "SuspendedExternal")

-- ============================================================================
-- 15. Construction jobs and training jobs representation
-- ============================================================================
local jobRec = SchemaV8.CloneRecord(defRec)
jobRec.kingdom.buildings = {
	{ buildingId = "B_House_1", definitionId = "House", gx = 4, gz = 5, level = 2, variantId = "StandardHouse", constructionJobId = "CJob_1" },
}
jobRec.kingdom.constructionJobs = {
	{
		jobId = "CJob_1",
		jobType = "Upgrade",
		targetBuildingId = "B_House_1",
		definitionId = "House",
		targetLevel = 3,
		createdAt = 1700000000,
		startedAt = 1700000000,
		remainingWork = 45,
		totalWork = 90,
		paidCost = { Wood = 100, Stone = 60 },
		status = "Building",
		completionId = "Comp_CJob_1",
	},
}
jobRec.kingdom.trainingJobs = {
	{
		jobId = "TJob_1",
		jobType = "TrainSoldier",
		targetId = "B_Barracks_1",
		unitType = "Infantry",
		variantId = "StandardInfantry",
		createdAt = 1700000010,
		startedAt = 1700000010,
		remainingDuration = 12,
		totalDuration = 20,
		paidCost = { Food = 30, Wood = 15 },
		status = "Training",
		completionId = "Comp_TJob_1",
	},
}
check("15_jobs_validate", SchemaV8.ValidateRecord(jobRec))

-- ============================================================================
-- 16. Buff inventory and activeBuffs remainingOnlineSeconds separation
-- ============================================================================
local buffRec = SchemaV8.CloneRecord(defRec)
buffRec.kingdom.buffInventory = { WoodPotion_10m = 3, GoldPotion_10m = 1 }
buffRec.kingdom.activeBuffs = {
	{
		buffId = "WoodPotion_10m",
		category = "Production",
		source = "Free",
		strength = 0.25,
		remainingOnlineSeconds = 420,
		totalOnlineSeconds = 600,
	},
}
check("16_buffs_validate", SchemaV8.ValidateRecord(buffRec))
local normBuff = SchemaV8.NormalizeRecord(buffRec)
check("16_buff_remaining_online_seconds_preserved_verbatim", normBuff.kingdom.activeBuffs[1].remainingOnlineSeconds == 420 and normBuff.kingdom.buffInventory.WoodPotion_10m == 3)

-- ============================================================================
-- 17. Separate goldWheel and royalWheel pity counters
-- ============================================================================
local pityRec = SchemaV8.CloneRecord(defRec)
pityRec.profile.pity.goldWheel = 27
pityRec.profile.pity.royalWheel = 4
check("17_pity_independent", pityRec.profile.pity.goldWheel == 27 and pityRec.profile.pity.royalWheel == 4 and SchemaV8.ValidateRecord(pityRec))

-- ============================================================================
-- 18. Pending rewards normal / protected / mixed classification
-- ============================================================================
local prNormalRes = {
	rewardId = "RW_NORM_1",
	source = "Dungeon",
	rewardType = "Resource",
	category = SchemaV8.PENDING_REWARD_CATEGORIES.NormalResource,
	protected = false,
	mergePolicy = "ResetOnMerge",
	items = { resources = { Wood = 500 } },
	remaining = { resources = { Wood = 500 } },
	partialDelivery = { delivered = {}, claimCount = 0, lastClaimedAt = nil },
	operationId = "OP_NORM_1",
	createdAt = 1700000000,
	expiresAt = nil,
}
local prShard = {
	rewardId = "RW_SHARD_1",
	source = "WorldBoss",
	rewardType = "Shard",
	category = SchemaV8.PENDING_REWARD_CATEGORIES.ShardOrCollection,
	protected = true,
	mergePolicy = "PreserveOnMerge",
	items = { shards = 40 },
	remaining = { shards = 40 },
	partialDelivery = { delivered = {}, claimCount = 0, lastClaimedAt = nil },
	operationId = "OP_SHARD_1",
	createdAt = 1700000001,
	expiresAt = nil,
}
local prMixed = {
	rewardId = "RW_MIX_1",
	source = "WorldBoss",
	rewardType = "Mixed",
	category = SchemaV8.PENDING_REWARD_CATEGORIES.NormalResource,
	protected = true,
	mergePolicy = "SplitOnMerge",
	items = { resources = { Wood = 300 }, shards = 25 },
	remaining = { resources = { Wood = 300 }, shards = 25 },
	partialDelivery = { delivered = {}, claimCount = 0, lastClaimedAt = nil },
	operationId = "OP_MIX_1",
	createdAt = 1700000002,
	expiresAt = nil,
}
local prMigComp = {
	rewardId = "RW_MIG_1",
	source = "Migration",
	rewardType = "Resource",
	category = SchemaV8.PENDING_REWARD_CATEGORIES.ProtectedMigrationCompensation,
	protected = true,
	mergePolicy = "PreserveOnMerge",
	items = { resources = { Wood = 240, Stone = 200, Gold = 100 } },
	remaining = { resources = { Wood = 240, Stone = 200, Gold = 100 } },
	partialDelivery = { delivered = {}, claimCount = 0, lastClaimedAt = nil },
	operationId = "OP_MIG_1",
	createdAt = 1700000003,
	expiresAt = nil,
}
local prPaid = {
	rewardId = "RW_PAID_1",
	source = "Purchase",
	rewardType = "Entitlement",
	category = SchemaV8.PENDING_REWARD_CATEGORIES.PaidEntitlement,
	protected = true,
	mergePolicy = "PreserveOnMerge",
	items = { entitlements = { RoyalSpinPack = 5 } },
	remaining = { entitlements = { RoyalSpinPack = 5 } },
	partialDelivery = { delivered = {}, claimCount = 0, lastClaimedAt = nil },
	operationId = "OP_PAID_1",
	createdAt = 1700000004,
	expiresAt = nil,
}

local cNorm = SchemaV8.ClassifyPendingReward(prNormalRes)
local cShard = SchemaV8.ClassifyPendingReward(prShard)
local cMix = SchemaV8.ClassifyPendingReward(prMixed)
local cMig = SchemaV8.ClassifyPendingReward(prMigComp)
local cPaid = SchemaV8.ClassifyPendingReward(prPaid)
check("18_cls_normal", cNorm.valid and cNorm.mergePolicy == "ResetOnMerge" and not cNorm.protected and cNorm.channel == "normal")
check("18_cls_shard", cShard.valid and cShard.mergePolicy == "PreserveOnMerge" and cShard.protected and cShard.channel == "normal")
check("18_cls_mixed_split", cMix.valid and cMix.isMixed and cMix.mergePolicy == "SplitOnMerge" and cMix.protected)
check("18_cls_migration_protected", cMig.valid and cMig.mergePolicy == "PreserveOnMerge" and cMig.protected and cMig.exemptFromEviction)
check("18_cls_paid_separate", cPaid.valid and cPaid.channel == "paid" and not cPaid.countsAgainstNormalQuota and cPaid.exemptFromEviction)

-- ============================================================================
-- 19. 50-record normal pending reward quota contract
-- ============================================================================
local quotaRec = SchemaV8.CloneRecord(defRec)
for i = 1, 50 do
	local e = SchemaV8.CloneRecord(prNormalRes)
	e.rewardId = "RW_Q_" .. tostring(i)
	e.operationId = "OP_Q_" .. tostring(i)
	local qOk = SchemaV8.CheckPendingRewardQuota(quotaRec, e)
	if i == 50 then
		check("19_50th_allowed", qOk)
	end
	table.insert(quotaRec.kingdom.pendingRewards.normal, e)
end
local okQuota50 = SchemaV8.ValidateRecord(quotaRec)
check("19_50_records_valid", okQuota50)

local e51 = SchemaV8.CloneRecord(prNormalRes)
e51.rewardId = "RW_Q_51"
e51.operationId = "OP_Q_51"
local qOk51, qErr51 = SchemaV8.CheckPendingRewardQuota(quotaRec, e51)
check("19_51st_rejected_no_eviction", (not qOk51) and type(qErr51) == "string" and #quotaRec.kingdom.pendingRewards.normal == 50 and quotaRec.kingdom.pendingRewards.normal[1].rewardId == "RW_Q_1")

table.insert(quotaRec.kingdom.pendingRewards.normal, e51)
local okQuota51, errsQuota51 = SchemaV8.ValidateRecord(quotaRec)
check("19_validate_rejects_51_normal", not okQuota51 and hasErrorCode(errsQuota51, "QUOTA_EXCEEDED"))
table.remove(quotaRec.kingdom.pendingRewards.normal)

-- ============================================================================
-- 20. Paid entitlements channel independent from 50 normal quota
-- ============================================================================
local paidOkWhenFull, _, paidInfo = SchemaV8.CheckPendingRewardQuota(quotaRec, prPaid)
check("20_paid_allowed_when_normal_full", paidOkWhenFull and paidInfo.channel == "paid" and paidInfo.limit == nil)
table.insert(quotaRec.kingdom.pendingRewards.paid, SchemaV8.CloneRecord(prPaid))
check("20_record_with_50_normal_and_paid_valid", SchemaV8.ValidateRecord(quotaRec))

-- ============================================================================
-- 21. Partial delivery verification (stable rewardId, remaining <= items, no expiry)
-- ============================================================================
local partialRec = SchemaV8.CloneRecord(defRec)
local partialEntry = SchemaV8.CloneRecord(prMixed)
partialEntry.remaining = { resources = { Wood = 120 }, shards = 25 }
partialEntry.partialDelivery = { delivered = { resources = { Wood = 180 } }, claimCount = 1, lastClaimedAt = 1700000100 }
table.insert(partialRec.kingdom.pendingRewards.normal, partialEntry)
check("21_partial_delivery_valid", SchemaV8.ValidateRecord(partialRec))

local overPartial = SchemaV8.CloneRecord(partialRec)
overPartial.kingdom.pendingRewards.normal[1].remaining.resources.Wood = 999 -- exceeds items.resources.Wood (300)
local okOverP, errsOverP = SchemaV8.ValidateRecord(overPartial)
check("21_partial_overflow_rejected", not okOverP and hasErrorCode(errsOverP, "PARTIAL_OVERFLOW"))

local expiryTest = SchemaV8.CloneRecord(partialRec)
expiryTest.kingdom.pendingRewards.normal[1].expiresAt = 1700099999
local okExp, errsExp = SchemaV8.ValidateRecord(expiryTest)
check("21_expiry_rejected_per_U05", not okExp and hasErrorCode(errsExp, "UNSUPPORTED_EXPIRY"))

-- ============================================================================
-- 22. Legacy entitlements data structure (U02 #2, #7, #8)
-- ============================================================================
local legEntRec = SchemaV8.CloneRecord(defRec)
legEntRec.profile.mergeCount = 0
legEntRec.profile.legacyEntitlements = {
	ironAccessFromAge3 = true,
	keepRaceMigrations = {
		Standard = { targetRaceKey = "Human", initialStage = 1, owned = true, wasActive = false },
		Economy = { targetRaceKey = "Dwarf", initialStage = 1, owned = true, wasActive = true },
		Military = { targetRaceKey = "Orc", initialStage = 1, owned = false, wasActive = false },
	},
	battleTowerLegacyMapping = {
		v03HighestTowerFloor = 5,
		v03FirstClears = { BattleTower_Floor5 = true },
		equivalenceVerifiedInR16 = false,
	},
}
check("22_legacy_entitlements_valid", SchemaV8.ValidateRecord(legEntRec) and legEntRec.profile.mergeCount == 0 and legEntRec.profile.legacyEntitlements.ironAccessFromAge3 == true)

-- ============================================================================
-- 23. Raw unknown fields preserved BEFORE lossy sanitization + quarantine soft limit
-- ============================================================================
local rawUnknown = SchemaV8.CloneRecord(defRec)
rawUnknown.futureTopFlag = { enabled = true, tag = "v04_draft" }
rawUnknown.profile.customBadge = "founder"
rawUnknown.kingdom.customPlotNote = "north_edge"
rawUnknown.operations.customTrace = "trace_77"
local normUnk, unkErr, unkDiag = SchemaV8.NormalizeRecord(rawUnknown)
check("23_unknowns_preserved", normUnk ~= nil and unkErr == nil
	and normUnk.legacyMeta.unmappedFields["root.futureTopFlag"] ~= nil
	and normUnk.legacyMeta.unmappedFields["profile.customBadge"] == "founder"
	and normUnk.legacyMeta.unmappedFields["kingdom.customPlotNote"] == "north_edge"
	and normUnk.legacyMeta.unmappedFields["operations.customTrace"] == "trace_77")
check("23_quarantine_report_counts", unkDiag.quarantinedFields == 4 and normUnk.legacyMeta.quarantineReport.preservedFieldCount == 4 and normUnk.legacyMeta.quarantineReport.truncated == false)

-- Quarantine soft byte limit guard (R3.1-F01: MUST fail-closed with QuarantineLimitExceeded, NEVER silently drop!)
local hugeUnknown = SchemaV8.CloneRecord(defRec)
hugeUnknown.hugeBlob = string.rep("A", 5000)
local hugeBefore = SchemaV8.CloneRecord(hugeUnknown)
local normTrunc, truncErr, truncDiag = SchemaV8.NormalizeRecord(hugeUnknown, { quarantineSoftByteLimit = 512 })
check("23_R31_F01_quarantine_overflow_fails_closed", normTrunc == nil and type(truncErr) == "string" and string.find(truncErr, "QuarantineLimitExceeded", 1, true) ~= nil, tostring(truncErr))
check("23_R31_F01_quarantine_overflow_reports_blocked_path", truncDiag ~= nil and type(truncDiag.blockedFields) == "table" and #truncDiag.blockedFields >= 1 and truncDiag.blockedFields[1].path == "root.hugeBlob")
check("23_R31_F01_input_unmodified_on_overflow", deepEquals(hugeUnknown, hugeBefore))

-- R3.1-F01: Quarantine key collision with different content MUST fail-closed; identical content succeeds idempotently
local colDiff = SchemaV8.CloneRecord(defRec)
colDiff.legacyMeta.unmappedFields["root.x"] = 1
colDiff.x = 2
local normColDiff, colDiffErr = SchemaV8.NormalizeRecord(colDiff)
check("23_R31_F01_quarantine_collision_fails_closed", normColDiff == nil and type(colDiffErr) == "string" and string.find(colDiffErr, "QuarantineKeyCollision", 1, true) ~= nil, tostring(colDiffErr))

local colSame = SchemaV8.CloneRecord(defRec)
colSame.legacyMeta.unmappedFields["root.x"] = 1
colSame.x = 1
local normColSame, colSameErr = SchemaV8.NormalizeRecord(colSame)
check("23_R31_F01_quarantine_identical_key_idempotent", normColSame ~= nil and colSameErr == nil and normColSame.legacyMeta.unmappedFields["root.x"] == 1)

-- R3.1-F01: Previously truncated record MUST NOT be certified lossless
local prevTrunc = SchemaV8.CloneRecord(defRec)
prevTrunc.legacyMeta.quarantineReport.truncated = true
local okPrevTrunc, errsPrevTrunc = SchemaV8.ValidateRecord(prevTrunc)
check("23_R31_F01_validate_rejects_previously_truncated", not okPrevTrunc and hasErrorCode(errsPrevTrunc, "QUARANTINE_PREVIOUSLY_TRUNCATED"))
local normPrevTrunc, errPrevTrunc = SchemaV8.NormalizeRecord(prevTrunc)
check("23_R31_F01_normalize_rejects_previously_truncated", normPrevTrunc == nil and type(errPrevTrunc) == "string" and string.find(errPrevTrunc, "QuarantinePreviouslyTruncated", 1, true) ~= nil)

-- ============================================================================
-- R3.1-F02: Missing mandatory sections / critical fields MUST fail-closed (never auto-zero player)
-- ============================================================================
local missingSections = { schemaVersion = 8, profile = SchemaV8.CloneRecord(defRec.profile) }
local nMissSec, eMissSec = SchemaV8.NormalizeRecord(missingSections)
check("R31_F02_missing_section_fails_closed", nMissSec == nil and type(eMissSec) == "string" and string.find(eMissSec, "MissingMandatorySection", 1, true) ~= nil, tostring(eMissSec))

local missingRes = SchemaV8.CloneRecord(defRec)
missingRes.kingdom.resources = nil
local nMissRes, eMissRes = SchemaV8.NormalizeRecord(missingRes)
check("R31_F02_missing_resources_fails_closed", nMissRes == nil and type(eMissRes) == "string")

local missingCol = SchemaV8.CloneRecord(defRec)
missingCol.profile.collection = nil
local nMissCol, eMissCol = SchemaV8.NormalizeRecord(missingCol)
check("R31_F02_missing_collection_fails_closed", nMissCol == nil and type(eMissCol) == "string")

local corruptResType = SchemaV8.CloneRecord(defRec)
corruptResType.kingdom.resources.Wood = "bad_number" :: any
local nBadRes, eBadRes = SchemaV8.NormalizeRecord(corruptResType)
check("R31_F02_corrupt_resource_type_fails_closed", nBadRes == nil and type(eBadRes) == "string")

local corruptOptTable = SchemaV8.CloneRecord(defRec)
corruptOptTable.kingdom.wall = "broken_wall" :: any
local nBadWall, eBadWall = SchemaV8.NormalizeRecord(corruptOptTable)
check("R31_F02_corrupt_optional_section_fails_closed", nBadWall == nil and type(eBadWall) == "string")

-- ============================================================================
-- R3.1-F03: Unknown nested fields across ALL subtables preserved losslessly (zero silent loss)
-- ============================================================================
local nestedRec = SchemaV8.CloneRecord(defRec)
nestedRec.profile.collection.StandardInfantry.extraColTag = "col_meta"
nestedRec.profile.pity.extraPity = 9
nestedRec.profile.royalSpinEntitlements.extraSpin = "bonus"
nestedRec.profile.dungeon.extraDung = true
nestedRec.profile.duelStats.extraDuel = 4
nestedRec.profile.arenaStats.extraArena = 5
nestedRec.profile.daily.extraDaily = "d7"
nestedRec.profile.legacyEntitlements.extraLeg = "ent"
nestedRec.profile.legacyEntitlements.battleTowerLegacyMapping.extraTower = 11
nestedRec.kingdom.wall.extraWall = "stone_trim"
nestedRec.kingdom.offlineSnapshot.extraOff = 33
nestedRec.kingdom.offlineSnapshot.ratesPerMin.ExtraResRate = 7
nestedRec.kingdom.marketQuota.extraMarket = "m1"
nestedRec.kingdom.pendingRewards.extraChannel = { "raw" }
nestedRec.operations.sessionFence.extraFence = "f1"
nestedRec.legacyMeta.extraLegacyKey = "lm1"
nestedRec.legacyMeta.quarantineReport.extraQKey = "q1"

local normNested, errNested = SchemaV8.NormalizeRecord(nestedRec)
check("R31_F03_nested_normalize_ok", normNested ~= nil and errNested == nil, tostring(errNested))
if normNested then
	local u = normNested.legacyMeta.unmappedFields
	check("R31_F03_nested_collection_preserved", u["profile.collection.StandardInfantry.extraColTag"] == "col_meta")
	check("R31_F03_nested_pity_preserved", u["profile.pity.extraPity"] == 9)
	check("R31_F03_nested_royalSpin_preserved", u["profile.royalSpinEntitlements.extraSpin"] == "bonus")
	check("R31_F03_nested_dungeon_preserved", u["profile.dungeon.extraDung"] == true)
	check("R31_F03_nested_duel_arena_preserved", u["profile.duelStats.extraDuel"] == 4 and u["profile.arenaStats.extraArena"] == 5)
	check("R31_F03_nested_daily_legacyEnt_preserved", u["profile.daily.extraDaily"] == "d7" and u["profile.legacyEntitlements.extraLeg"] == "ent" and u["profile.legacyEntitlements.battleTowerLegacyMapping.extraTower"] == 11)
	check("R31_F03_nested_wall_offline_market_preserved", u["kingdom.wall.extraWall"] == "stone_trim" and u["kingdom.offlineSnapshot.extraOff"] == 33 and u["kingdom.offlineSnapshot.ratesPerMin.ExtraResRate"] == 7 and u["kingdom.marketQuota.extraMarket"] == "m1")
	check("R31_F03_nested_pending_fence_legacyMeta_preserved", u["kingdom.pendingRewards.extraChannel"] ~= nil and u["operations.sessionFence.extraFence"] == "f1" and u["legacyMeta.extraLegacyKey"] == "lm1" and u["legacyMeta.quarantineReport.extraQKey"] == "q1")
	local normNested2, errNested2 = SchemaV8.NormalizeRecord(normNested)
	check("R31_F03_nested_idempotent", normNested2 ~= nil and errNested2 == nil and deepEquals(normNested, normNested2))
end

local nestedOverflow = SchemaV8.CloneRecord(defRec)
nestedOverflow.kingdom.wall.hugeWallMeta = string.rep("W", 2000)
local nNestOv, eNestOv = SchemaV8.NormalizeRecord(nestedOverflow, { quarantineSoftByteLimit = 256 })
check("R31_F03_nested_overflow_fails_closed", nNestOv == nil and type(eNestOv) == "string" and string.find(eNestOv, "QuarantineLimitExceeded", 1, true) ~= nil)

-- ============================================================================
-- R3.1-F04: Pending reward remaining undeclared grant, collection/entitlement, duplicate rewardId, deliveryState, migration quota exemption
-- ============================================================================
local f04Undeclared = SchemaV8.CloneRecord(defRec)
local badRemEntry = SchemaV8.CloneRecord(prNormalRes)
badRemEntry.remaining = { resources = { Wood = 500, Gold = 999 }, shards = 50 } -- Gold & shards NOT in items!
table.insert(f04Undeclared.kingdom.pendingRewards.normal, badRemEntry)
local okUndecl, errsUndecl = SchemaV8.ValidateRecord(f04Undeclared)
check("R31_F04_undeclared_remaining_rejected", not okUndecl and hasErrorCode(errsUndecl, "REMAINING_UNDECLARED_GRANT"))

local f04ColEnt = SchemaV8.CloneRecord(defRec)
local colEntEntry = {
	rewardId = "RW_COL_ENT_1",
	source = "Purchase",
	rewardType = "Entitlement",
	category = SchemaV8.PENDING_REWARD_CATEGORIES.PaidEntitlement,
	protected = true,
	mergePolicy = "PreserveOnMerge",
	deliveryState = "PartiallyDelivered",
	items = { collectionIds = { "RoyalKnight" }, entitlements = { RoyalSpinPack = 5 } },
	remaining = { collectionIds = { "RoyalKnight" }, entitlements = { RoyalSpinPack = 2 } },
	partialDelivery = { delivered = { entitlements = { RoyalSpinPack = 3 } }, claimCount = 1, lastClaimedAt = 1700000100 },
	operationId = "OP_COL_ENT_1",
	createdAt = 1700000005,
	expiresAt = nil,
}
table.insert(f04ColEnt.kingdom.pendingRewards.paid, colEntEntry)
check("R31_F04_valid_collection_entitlement_partial_passes", SchemaV8.ValidateRecord(f04ColEnt))

local f04BadCol = SchemaV8.CloneRecord(f04ColEnt)
f04BadCol.kingdom.pendingRewards.paid[1].remaining.collectionIds = { "UnownedFakeSkin" }
local okBadCol, errsBadCol = SchemaV8.ValidateRecord(f04BadCol)
check("R31_F04_undeclared_collection_remaining_rejected", not okBadCol and hasErrorCode(errsBadCol, "REMAINING_UNDECLARED_GRANT"))

local f04BadEntOver = SchemaV8.CloneRecord(f04ColEnt)
f04BadEntOver.kingdom.pendingRewards.paid[1].remaining.entitlements.RoyalSpinPack = 9
local okBadEnt, errsBadEnt = SchemaV8.ValidateRecord(f04BadEntOver)
check("R31_F04_entitlement_overflow_rejected", not okBadEnt and hasErrorCode(errsBadEnt, "PARTIAL_OVERFLOW"))

local f04BadState = SchemaV8.CloneRecord(f04ColEnt)
f04BadState.kingdom.pendingRewards.paid[1].deliveryState = "FullyDelivered" -- still has remaining!
local okBadSt, errsBadSt = SchemaV8.ValidateRecord(f04BadState)
check("R31_F04_deliveryState_mismatch_rejected", not okBadSt and hasErrorCode(errsBadSt, "DELIVERY_STATE_MISMATCH"))

local f04DupId = SchemaV8.CloneRecord(defRec)
table.insert(f04DupId.kingdom.pendingRewards.normal, SchemaV8.CloneRecord(prNormalRes))
local dupPaid = SchemaV8.CloneRecord(prPaid)
dupPaid.rewardId = prNormalRes.rewardId -- collision across normal & paid!
table.insert(f04DupId.kingdom.pendingRewards.paid, dupPaid)
local okDupId, errsDupId = SchemaV8.ValidateRecord(f04DupId)
check("R31_F04_duplicate_rewardId_across_channels_rejected", not okDupId and hasErrorCode(errsDupId, "DUPLICATE_REWARD_ID"))

-- ProtectedMigrationCompensation MUST NOT be blocked by a full 50-record normal special-reward quota
local migOkWhenFull = SchemaV8.CheckPendingRewardQuota(quotaRec, prMigComp)
check("R31_F04_migration_comp_exempt_from_50_normal_quota", migOkWhenFull)
local migQuotaTest = SchemaV8.CloneRecord(quotaRec)
table.insert(migQuotaTest.kingdom.pendingRewards.normal, SchemaV8.CloneRecord(prMigComp))
check("R31_F04_50_normal_plus_migration_comp_validates", SchemaV8.ValidateRecord(migQuotaTest))

-- ============================================================================
-- 24. Serialized record size measurements (default, mid-progression, heavy/quarantine)
-- ============================================================================
local szDefault = SchemaV8.EstimateSerializedSize(defRec)
check("24_size_default_positive_and_under_warn", szDefault.bytes > 0 and not szDefault.overWarnLimit and not szDefault.overHardLimit)

-- Mid-progression record
local midRec = SchemaV8.CloneRecord(defRec)
midRec.profile.mergeCount = 2
midRec.profile.kingLevel = 18
midRec.profile.shards = 420
midRec.kingdom.keepLevel = 5
midRec.kingdom.plotSize = 16
for i = 1, 12 do
	table.insert(midRec.kingdom.buildings, {
		buildingId = "B_" .. tostring(i),
		definitionId = if i <= 6 then "House" else "Barracks",
		gx = (i % 10) + 1,
		gz = math.floor(i / 10) + 2,
		level = 3,
		variantId = "StandardHouse",
	})
end
for i = 1, 10 do
	table.insert(midRec.kingdom.workers, { workerId = "W_" .. tostring(i), variantId = "StandardWorker", templateId = "TPL_" .. tostring(i) })
	table.insert(midRec.kingdom.assignmentTemplates, { templateId = "TPL_" .. tostring(i), role = "Gather", resourceType = "Wood", targetBuildingId = "B_1", targetCount = 1, resolutionState = "Active" })
end
for i = 1, 8 do
	table.insert(midRec.kingdom.soldiers, { soldierId = "S_" .. tostring(i), unitType = "Infantry", variantId = "StandardInfantry", groupId = "G_1", hp = 100 })
end
for i = 1, 10 do
	local opId = "OP_MID_" .. tostring(i)
	midRec.operations.rewardReceipts[opId] = { operationId = opId, kind = "Reward", source = "Dungeon", outcome = "Granted", status = "Committed", processedAt = 1700000000 + i }
end
local szMid = SchemaV8.EstimateSerializedSize(midRec)
check("24_size_mid_gt_default", szMid.bytes > szDefault.bytes and not szMid.overWarnLimit)

-- Heavy record (50 normal pending + 5 paid pending + 50 receipts + quarantine)
local heavyRec = SchemaV8.CloneRecord(quotaRec)
for i = 1, 5 do
	local pe = SchemaV8.CloneRecord(prPaid)
	pe.rewardId = "RW_PAID_H_" .. tostring(i)
	pe.operationId = "OP_PAID_H_" .. tostring(i)
	table.insert(heavyRec.kingdom.pendingRewards.paid, pe)
end
for i = 1, 50 do
	local opId = "OP_HEAVY_" .. tostring(i)
	heavyRec.operations.rewardReceipts[opId] = { operationId = opId, kind = "Reward", source = "WorldBoss", outcome = "Granted", status = "Committed", processedAt = 1700000000 + i }
end
heavyRec.legacyMeta.unmappedFields["legacy.blob"] = string.rep("X", 2048)
local szHeavy = SchemaV8.EstimateSerializedSize(heavyRec)
check("24_size_heavy_gt_mid_under_hard", szHeavy.bytes > szMid.bytes and not szHeavy.overHardLimit)

print(string.format(
	"SCHEMA_V8_SIZE_MEASUREMENTS: default=%dB (profile=%d,kingdom=%d,ops=%d,legacy=%d) | mid=%dB | heavy=%dB",
	szDefault.bytes, szDefault.bySection.profile, szDefault.bySection.kingdom, szDefault.bySection.operations, szDefault.bySection.legacyMeta,
	szMid.bytes, szHeavy.bytes
))

-- ============================================================================
-- 25. Active Schema v7 runtime isolation & R3.1-H canonical starter resolver
-- ============================================================================
check("25_active_schema_still_v7", SchemaMigrations.SCHEMA_VERSION == 7)
local v7MigResult, v7MigErr = SchemaMigrations.MigrateSave(SchemaV8.CloneRecord(defRec), {
	Config = Config,
	ProfileSanitizer = ProfileSanitizer,
	serverWorldRunId = "World_Iso_1",
	generateGuid = function()
		return "GUID_ISO"
	end,
})
check("25_v7_migrator_rejects_v8_without_overwrite", v7MigResult == nil and type(v7MigErr) == "string")

local v7Sample = { schemaVersion = 7, persistentProfile = {}, activeCivilization = { age = 1 } }
local v8ClsV7 = SchemaV8.ClassifyRecordVersion(v7Sample)
local v8NormV7, v8NormV7Err = SchemaV8.NormalizeRecord(v7Sample)
check("25_v8_normalizer_rejects_v7_migration_required", v8ClsV7.kind == "LegacyV1ToV7" and v8ClsV7.canMigrate == true and v8NormV7 == nil and type(v8NormV7Err) == "string")

-- R3.1-H: ProfileSanitizer delegates directly to Config.RNG.GetStarterCollection == ContentCatalog.GetStarterCollection
check("25_config_exposes_canonical_starter_fn", Config.RNG.GetStarterCollection == ContentCatalog.GetStarterCollection)
check("25_ps_starter_matches_catalog", deepEquals(ProfileSanitizer.GetStarterCollection(Config), ContentCatalog.GetStarterCollection()))

print(string.format("LUNE_SCHEMA_V8_CONTRACT_TESTS: passed=%d failed=%d", passed, failed))
if failed > 0 then
	process.exit(1)
end
