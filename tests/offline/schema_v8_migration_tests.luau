-- tests/offline/schema_v8_migration_tests.luau
-- R3.2-G: Comprehensive deterministic v1..v7 -> Schema v8 migration, manifest accounting, idempotence, and compensation tests.
-- Loads REAL SchemaV8Migration, SchemaV8, Config, ContentCatalog, RecipeCatalog, and SkillService in Lune Luau VM.
-- Uses independent expected values (NOT derived from MigrateToV8 output) and never touches DataStore.
-- Usage: lune run tests/offline/schema_v8_migration_tests.luau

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

local baseEnv: { [string]: any } = {
	Vector3 = roblox.Vector3,
	Color3 = roblox.Color3,
	bit32 = bit32,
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
	print = print,
}

local function loadPure(path: string, name: string, extra: { [string]: any }?)
	local env = table.clone(baseEnv)
	if extra then
		for k, v in pairs(extra) do
			env[k] = v
		end
	end
	return luau.load(luau.compile(fs.readFile(path)), { debugName = name, environment = env })()
end

local ContentCatalog = loadPure("src/ReplicatedStorage/Shared/ContentCatalog.luau", "ContentCatalog")
local Config = loadPure("src/ReplicatedStorage/Shared/Config.luau", "Config", {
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
local RecipeCatalog = loadPure("src/ReplicatedStorage/Shared/RecipeCatalog.luau", "RecipeCatalog")
local SchemaV8 = loadPure("src/ServerScriptService/Services/Persistence/SchemaV8.luau", "SchemaV8")
local SchemaV8Migration = loadPure("src/ServerScriptService/Services/Persistence/SchemaV8Migration.luau", "SchemaV8Migration")
local Fixtures = loadPure("tests/offline/fixtures/schema_v1_v7_fixtures.luau", "Fixtures")

-- Load REAL SkillService.luau to independently cross-check SkillService.GetCost(skillId, nextLevel)
local SkillService = loadPure("src/ServerScriptService/Services/SkillService.luau", "SkillService", {
	game = {
		GetService = function(_s, svc)
			if svc == "ReplicatedStorage" then
				return {
					WaitForChild = function(_r, k)
						if k == "Shared" then
							return {
								WaitForChild = function(_sh, sk)
									return if sk == "Config" then "CFG" else nil
								end,
							}
						end
						return nil
					end,
				}
			end
			return {}
		end,
	},
	script = {
		Parent = {
			EconomyService = "ECON",
			PlayerStateService = "PS",
		},
	},
	require = function(m)
		if m == "CFG" then
			return Config
		end
		return {}
	end,
})

local function makeCtx(uid: number, extra: { [string]: any }?)
	local ctx: { [string]: any } = {
		SchemaV8 = SchemaV8,
		Config = Config,
		ContentCatalog = ContentCatalog,
		RecipeCatalog = RecipeCatalog,
		userId = uid,
		migratedAt = Fixtures.FIXED_NOW,
	}
	if extra then
		for k, v in pairs(extra) do
			ctx[k] = v
		end
	end
	return ctx
end

local function findPendingByPrefix(v8: any, prefix: string)
	local found = {}
	for _, e in ipairs(v8.kingdom.pendingRewards.normal) do
		if string.sub(e.rewardId, 1, #prefix) == prefix then
			table.insert(found, e)
		end
	end
	return found
end

-- ============================================================================
-- 1. All 13 synthetic fixtures (10 valid v1..v7 migrated + 3 expected rejected)
-- ============================================================================
local allFixtures = Fixtures.BuildAll()
local validNames = {
	"v1_new_player",
	"v1_advanced_player",
	"v2_combat_and_rng",
	"v3_equipment",
	"v4_skills",
	"v5_gold_passive",
	"v6_defenses_and_camps",
	"v7_g94_arena_full_collection",
	"v7_iron_smelter_pending_outputs",
	"v7_missing_f10_starters",
}

for i, fname in ipairs(validNames) do
	local raw = allFixtures[fname]
	local rawBefore = SchemaV8Migration.ComputeCanonicalChecksum(raw)
	local ctx = makeCtx(2000 + i)
	local v8, man, err = SchemaV8Migration.MigrateToV8(raw, ctx)
	local rawAfter = SchemaV8Migration.ComputeCanonicalChecksum(raw)
	check("01_fix_" .. fname .. "_migrated", v8 ~= nil and err == nil and man.status == "Migrated", tostring(err))
	check("01_fix_" .. fname .. "_input_immutable", rawBefore == rawAfter)
	check("01_fix_" .. fname .. "_zero_loss", man.unaccountedLossCount == 0)
	if v8 then
		local valOk, valErrs = SchemaV8Migration.ValidateMigrationResult(raw, v8, man, ctx)
		check("01_fix_" .. fname .. "_validated", valOk, table.concat(valErrs, "; "))
		-- Determinism: second fresh run on raw produces exact identical checksum
		local v8Det, manDet = SchemaV8Migration.MigrateToV8(raw, ctx)
		check("01_fix_" .. fname .. "_deterministic", v8Det ~= nil and manDet.outputChecksum == man.outputChecksum and deepEquals(v8, v8Det))
		-- Idempotence: Migrate(Migrate(x)) == Migrate(x) with zero double refunds/outputs
		local v8Idem, manIdem, errIdem = SchemaV8Migration.MigrateToV8(v8, ctx)
		check("01_fix_" .. fname .. "_idempotent", v8Idem ~= nil and errIdem == nil and manIdem.status == "AlreadyV8" and manIdem.outputChecksum == man.outputChecksum and deepEquals(v8, v8Idem))
	end
end

-- 3 invalid fixtures MUST be rejected (and never mutated)
for _, badName in ipairs({ "v7_corrupt_and_missing_fields", "v99_unsupported_future", "corrupt_non_table" }) do
	local raw = allFixtures[badName]
	local rawBefore = SchemaV8Migration.ComputeCanonicalChecksum(raw)
	local v8, man, err = SchemaV8Migration.MigrateToV8(raw, makeCtx(9999))
	local rawAfter = SchemaV8Migration.ComputeCanonicalChecksum(raw)
	check("01_reject_" .. badName, v8 == nil and man.status == "Rejected" and type(err) == "string")
	check("01_reject_" .. badName .. "_immutable", rawBefore == rawAfter)
end

-- v9 future schema rejection
local v9Rec = { schemaVersion = 9, profile = {}, kingdom = {}, operations = {}, legacyMeta = {} }
local v9Out, v9Man = SchemaV8Migration.MigrateToV8(v9Rec, makeCtx(9009))
check("01_reject_v9", v9Out == nil and v9Man.status == "Rejected")

-- Missing timestamp in context MUST fail-closed (no os.time)
local noTsOut, noTsMan = SchemaV8Migration.MigrateToV8(allFixtures.v1_new_player, {
	SchemaV8 = SchemaV8,
	Config = Config,
	ContentCatalog = ContentCatalog,
	RecipeCatalog = RecipeCatalog,
	userId = 1,
} :: any)
check("01_reject_missing_migratedAt", noTsOut == nil and noTsMan.status == "Rejected")

-- ============================================================================
-- 2. Detailed independent verification of v7_g94_arena_full_collection
-- ============================================================================
local v8Arena, manArena = SchemaV8Migration.MigrateToV8(allFixtures.v7_g94_arena_full_collection, makeCtx(3001))
check("02_arena_age3_keep5_ironEntitlement", v8Arena.kingdom.keepLevel == 5 and v8Arena.profile.legacyEntitlements.ironAccessFromAge3 == true and v8Arena.profile.mergeCount == 3)
-- IronOre = 95 -> ceil(95/3) = 32; existing Iron = 28 -> 60 Iron; Wood = 500 untouched (0 Wood deducted!)
check("02_arena_ironOre_95_to_32_plus_28_equals_60", v8Arena.kingdom.resources.Iron == 60 and v8Arena.kingdom.resources.Wood == 500 and v8Arena.legacyMeta.v03IronOre == 95)
-- Duel & Arena stats + dedup receipts preserved with historicalBoundedRingOnly = true
check("02_arena_duel_arena_stats", v8Arena.profile.duelStats.wins == 7 and v8Arena.profile.duelStats.losses == 2 and v8Arena.profile.duelStats.draws == 1 and v8Arena.profile.arenaStats.arenaWins == 11 and v8Arena.profile.arenaStats.arenaMatchesPlayed == 17)
check("02_arena_receipts_tagged_bounded", v8Arena.operations.rewardReceipts.ENC_1 ~= nil and v8Arena.operations.rewardReceipts.ENC_1.metadata.historicalBoundedRingOnly == true and v8Arena.operations.duelReceipts["CollectionArena:A_2"] ~= nil)
-- Keep -> Race migration (Standard->Human, Economy->Dwarf, Military->Orc wasActive=true; activeRaceId = nil until R8)
local krm = v8Arena.profile.legacyEntitlements.keepRaceMigrations
check("02_arena_keep_race_mapping", krm.Standard.targetRaceKey == "Human" and krm.Economy.targetRaceKey == "Dwarf" and krm.Military.targetRaceKey == "Orc" and krm.Military.wasActive == true and v8Arena.profile.activeRaceId == nil)
-- Active king, equipment, shards preserved
check("02_arena_king_equip_shards", v8Arena.profile.activeKingId == "RoyalKing" and v8Arena.profile.equipment.Weapon == "RoyalSword" and v8Arena.profile.equipment.Armor == "RoyalArmor" and v8Arena.profile.shards == 420)
-- BattleTower 5 -> Dungeon 5, equivalenceVerifiedInR16 = false, encounterCooldowns preserved
check("02_arena_tower_dungeon", v8Arena.profile.dungeon.highestFloor == 5 and v8Arena.profile.dungeon.firstClears.BattleTower_Floor5 == true and v8Arena.profile.legacyEntitlements.battleTowerLegacyMapping.equivalenceVerifiedInR16 == false and v8Arena.legacyMeta.unmappedFields["profile.v03EncounterCooldowns"] ~= nil)
-- Removed skills: SmeltingEfficiency Lv.3 (300S, 30I, 240G) + SmelterCapacity Lv.1 (100W, 100S, 10I) = 100W, 400S, 40I, 240G; IronExtraction=2 kept!
check("02_arena_skills_kept_and_removed", v8Arena.kingdom.skillTree.IronExtraction == 2 and v8Arena.kingdom.skillTree.SmeltingEfficiency == nil and v8Arena.kingdom.skillTree.SmelterCapacity == nil)
local arenaSkillRewards = findPendingByPrefix(v8Arena, "MigV8_SkillRefund_")
check("02_arena_skill_refund_exact", #arenaSkillRewards == 1 and arenaSkillRewards[1].items.resources.Wood == 100 and arenaSkillRewards[1].items.resources.Stone == 400 and arenaSkillRewards[1].items.resources.Iron == 40 and arenaSkillRewards[1].items.resources.Gold == 240 and arenaSkillRewards[1].category == "ProtectedMigrationCompensation")
-- Unplaced legacy Market_1 preserved with pendingPlacement = true (no fake coords), worker & soldier preserved
check("02_arena_entities_preserved", #v8Arena.kingdom.buildings == 1 and v8Arena.kingdom.buildings[1].definitionId == "Market" and v8Arena.kingdom.buildings[1].pendingPlacement == true and #v8Arena.kingdom.workers == 1 and #v8Arena.kingdom.soldiers == 1)

-- ============================================================================
-- 3. Detailed independent verification of v7_iron_smelter_pending_outputs
-- ============================================================================
local v8Smelt, manSmelt = SchemaV8Migration.MigrateToV8(allFixtures.v7_iron_smelter_pending_outputs, makeCtx(3002))
-- IronOre = 42 -> ceil(42/3) = 14; Iron = 7 + 14 = 21
check("03_smelt_ironOre_42_to_14_plus_7_equals_21", v8Smelt.kingdom.resources.Iron == 21 and v8Smelt.kingdom.resources.Wood == 120)
-- 2x IronSmelter removed -> active buildings = 0, v03Smelters = 2, refund = 240W + 200S + 100G
check("03_smelt_2_smelters_removed", #v8Smelt.kingdom.buildings == 0 and #v8Smelt.legacyMeta.v03Smelters == 2)
local smeltRefunds = findPendingByPrefix(v8Smelt, "MigV8_SmelterRefund_")
check("03_smelt_refund_exact_2x", #smeltRefunds == 1 and smeltRefunds[1].items.resources.Wood == 240 and smeltRefunds[1].items.resources.Stone == 200 and smeltRefunds[1].items.resources.Gold == 100)
-- Smelter_1 (OutputPending, seq 5 > 4) + Smelter_2 (Running, seq 3 > 2) -> 2 granted cycles (1 Iron each), deliveredJobIds :1..:4 NOT re-granted
local prodRewards = findPendingByPrefix(v8Smelt, "MigV8_Prod_")
check("03_smelt_2_prod_outputs_granted", #prodRewards == 2 and manSmelt.productionOutputs.totalGrantedResources.Iron == 2)

-- ============================================================================
-- 4. Detailed verification of v7_missing_f10_starters (unknown collection quarantined + 14 starters present)
-- ============================================================================
local v8F10 = SchemaV8Migration.MigrateToV8(allFixtures.v7_missing_f10_starters, makeCtx(3003))
check("04_f10_missing_4_starters_restored", v8F10.profile.collection.StandardArcher ~= nil and v8F10.profile.collection.StandardMage ~= nil and v8F10.profile.collection.StandardArcherTower ~= nil and v8F10.profile.collection.StandardMageTower ~= nil)
check("04_f10_unknown_item_quarantined_not_active", v8F10.profile.collection.UnknownFutureItem_X == nil and v8F10.legacyMeta.unknownCollectionIds.UnknownFutureItem_X ~= nil)
check("04_f10_royal_knight_preserved", v8F10.profile.collection.RoyalKnight ~= nil and v8F10.profile.collection.RoyalKnight.stage == 1)

-- ============================================================================
-- 5. Age 1/2/3 & IronOre 0, 1, 2, 3, 4, 7 exact matrix
-- ============================================================================
for _, tc in ipairs({
	{ age = 1, keep = 1, ironEnt = false },
	{ age = 2, keep = 3, ironEnt = false },
	{ age = 3, keep = 5, ironEnt = true },
}) do
	local r = {
		schemaVersion = 7,
		persistentProfile = { mergeCount = 0, playerLevel = 1, playerXP = 0 },
		activeCivilization = { age = tc.age, resources = { Wood = 100, Stone = 0, Food = 0, Gold = 0, IronOre = 0, Iron = 0 } },
	}
	local out = SchemaV8Migration.MigrateToV8(r, makeCtx(4000 + tc.age))
	check("05_age_" .. tc.age .. "_keep_" .. tc.keep, out.kingdom.keepLevel == tc.keep and out.profile.legacyEntitlements.ironAccessFromAge3 == tc.ironEnt and out.profile.mergeCount == 0)
end

for _, tc in ipairs({
	{ ore = 0, add = 0 },
	{ ore = 1, add = 1 },
	{ ore = 2, add = 1 },
	{ ore = 3, add = 1 },
	{ ore = 4, add = 2 },
	{ ore = 7, add = 3 },
}) do
	local r = {
		schemaVersion = 7,
		persistentProfile = { mergeCount = 0, playerLevel = 1, playerXP = 0 },
		activeCivilization = { age = 3, resources = { Wood = 50, Stone = 0, Food = 0, Gold = 0, IronOre = tc.ore, Iron = 5 } },
	}
	local out = SchemaV8Migration.MigrateToV8(r, makeCtx(4100 + tc.ore))
	check("05_ironOre_" .. tc.ore .. "_adds_" .. tc.add, out.kingdom.resources.Iron == 5 + tc.add and out.kingdom.resources.Wood == 50)
end

-- ============================================================================
-- 6. ALL valid SmeltingEfficiency (1..5) & SmelterCapacity (1..2) levels cross-checked against REAL SkillService.GetCost
-- ============================================================================
for lv = 1, 5 do
	local expS, expI, expG = 0, 0, 0
	for k = 1, lv do
		local c = SkillService.GetCost("SmeltingEfficiency", k)
		expS += c.Stone or 0
		expI += c.Iron or 0
		expG += c.Gold or 0
	end
	local r = {
		schemaVersion = 7,
		persistentProfile = { mergeCount = 0, playerLevel = 1, playerXP = 0 },
		activeCivilization = { age = 3, resources = { Wood = 0, Stone = 0, Food = 0, Gold = 0, IronOre = 0, Iron = 0 }, civilizationSkills = { SmeltingEfficiency = lv } },
	}
	local out = SchemaV8Migration.MigrateToV8(r, makeCtx(5000 + lv))
	local sr = findPendingByPrefix(out, "MigV8_SkillRefund_")
	check("06_SmeltingEff_lv" .. lv .. "_matches_SkillService", #sr == 1 and sr[1].items.resources.Stone == expS and sr[1].items.resources.Iron == expI and sr[1].items.resources.Gold == expG)
	if lv == 5 then
		check("06_SmeltingEff_lv5_exact_750S_75I_600G", expS == 750 and expI == 75 and expG == 600)
	end
end

for lv = 1, 2 do
	local expW, expS, expI = 0, 0, 0
	for k = 1, lv do
		local c = SkillService.GetCost("SmelterCapacity", k)
		expW += c.Wood or 0
		expS += c.Stone or 0
		expI += c.Iron or 0
	end
	local r = {
		schemaVersion = 7,
		persistentProfile = { mergeCount = 0, playerLevel = 1, playerXP = 0 },
		activeCivilization = { age = 3, resources = { Wood = 0, Stone = 0, Food = 0, Gold = 0, IronOre = 0, Iron = 0 }, civilizationSkills = { SmelterCapacity = lv } },
	}
	local out = SchemaV8Migration.MigrateToV8(r, makeCtx(5100 + lv))
	local sr = findPendingByPrefix(out, "MigV8_SkillRefund_")
	check("06_SmelterCap_lv" .. lv .. "_matches_SkillService", #sr == 1 and sr[1].items.resources.Wood == expW and sr[1].items.resources.Stone == expS and sr[1].items.resources.Iron == expI)
	if lv == 2 then
		check("06_SmelterCap_lv2_exact_300W_300S_30I", expW == 300 and expS == 300 and expI == 30)
	end
end

-- Unverifiable skill level (> maxLevel) MUST be rejected
local badSkillRec = {
	schemaVersion = 7,
	persistentProfile = { mergeCount = 0, playerLevel = 1, playerXP = 0 },
	activeCivilization = { age = 3, resources = { Wood = 0, Stone = 0, Food = 0, Gold = 0, IronOre = 0, Iron = 0 }, civilizationSkills = { SmelterCapacity = 9 } },
}
local badSkillOut = SchemaV8Migration.MigrateToV8(badSkillRec, makeCtx(5200))
check("06_reject_unverifiable_skill_level", badSkillOut == nil)

-- ============================================================================
-- 7. ProductionService.Serialize array format: WaitingForInputs, Processing, Paused (consumed vs unconsumed),
--    OutputPending, Completed, previously delivered, AND same jobId with different jobSeq!
-- ============================================================================
local prodStatesRec = {
	schemaVersion = 7,
	persistentProfile = { mergeCount = 1, playerLevel = 5, playerXP = 0 },
	activeCivilization = {
		age = 3,
		resources = { Wood = 100, Stone = 100, Food = 100, Gold = 100, IronOre = 0, Iron = 0 },
		productionJobs = {
			-- WaitingForInputs -> 0
			{ buildingId = "S1", recipeId = "SmeltIron", jobId = "J_Wait", state = "WaitingForInputs", inputsConsumed = false, outputPending = false, jobSeq = 1, lastDeliveredJobSeq = 0 },
			-- Processing (inputsConsumed=true) -> +1 Iron
			{ buildingId = "S2", recipeId = "SmeltIron", jobId = "J_Proc", state = "Processing", inputsConsumed = true, outputPending = false, jobSeq = 2, lastDeliveredJobSeq = 1 },
			-- Paused with inputsConsumed=true -> +1 Iron
			{ buildingId = "S3", recipeId = "SmeltIron", jobId = "J_PauseYes", state = "Paused", paused = true, inputsConsumed = true, outputPending = false, jobSeq = 3, lastDeliveredJobSeq = 2 },
			-- Paused with inputsConsumed=false -> 0
			{ buildingId = "S4", recipeId = "SmeltIron", jobId = "J_PauseNo", state = "Paused", paused = true, inputsConsumed = false, outputPending = false, jobSeq = 4, lastDeliveredJobSeq = 3 },
			-- OutputPending -> +1 Iron
			{ buildingId = "S5", recipeId = "SmeltIron", jobId = "J_Pend", state = "OutputPending", inputsConsumed = false, outputPending = true, pendingOutputs = { Iron = 1 }, jobSeq = 5, lastDeliveredJobSeq = 4 },
			-- Completed -> 0
			{ buildingId = "S6", recipeId = "SmeltIron", jobId = "J_Done", state = "Completed", inputsConsumed = false, outputPending = false, jobSeq = 6, lastDeliveredJobSeq = 6, lastDeliveredJobId = "J_Done" },
			-- Previously delivered (jobSeq <= lastDeliveredJobSeq) -> 0
			{ buildingId = "S7", recipeId = "SmeltIron", jobId = "J_Already", state = "OutputPending", inputsConsumed = false, outputPending = true, pendingOutputs = { Iron = 1 }, jobSeq = 4, lastDeliveredJobSeq = 4, lastDeliveredJobId = "J_Already" },
			-- SAME jobId "J_Shared" with DIFFERENT jobSeq: seq 1 delivered (0), seq 2 Processing (+1 Iron)
			{ buildingId = "S8", recipeId = "SmeltIron", jobId = "J_Shared", state = "OutputPending", outputPending = true, pendingOutputs = { Iron = 1 }, jobSeq = 1, lastDeliveredJobSeq = 1, lastDeliveredJobId = "J_Shared" },
			{ buildingId = "S8", recipeId = "SmeltIron", jobId = "J_Shared", state = "Processing", inputsConsumed = true, outputPending = false, jobSeq = 2, lastDeliveredJobSeq = 1, lastDeliveredJobId = "J_Shared" },
		},
	},
}
local v8Prod, manProd = SchemaV8Migration.MigrateToV8(prodStatesRec, makeCtx(6001))
local pRews = findPendingByPrefix(v8Prod, "MigV8_Prod_")
-- Expected granted cycles: S2, S3, S5, S8(Seq2) = 4 cycles, total 4 Iron, zero input refund!
check("07_prod_exact_4_cycles_granted", #pRews == 4 and manProd.productionOutputs.totalGrantedResources.Iron == 4)
check("07_prod_zero_wood_or_ore_input_refund", pRews[1].items.resources.Wood == nil and pRews[1].items.resources.Iron == 1)
check("07_prod_skipped_already_delivered_3", manProd.productionOutputs.skippedAlreadyDelivered == 3)
-- Re-migrating v8Prod produces ZERO additional production rewards
local v8ProdAgain = SchemaV8Migration.MigrateToV8(v8Prod, makeCtx(6001))
check("07_prod_no_double_output_on_remigrate", #findPendingByPrefix(v8ProdAgain, "MigV8_Prod_") == 4)

-- ============================================================================
-- 8. External NPC assignments suspended, nested unknowns, quarantine overflow, large unclipped balances
-- ============================================================================
local extNpcRec = {
	schemaVersion = 7,
	persistentProfile = {
		mergeCount = 6,
		playerLevel = 75,
		playerXP = 99999,
		duelStats = { wins = 10, losses = 2, draws = 1, nestedDuelExtra = "keep_duel" },
		rng = {
			collection = { Standard = true, Economy = true },
			activeVariant = "Economy",
			shards = 500000,
			nestedRngExtra = "keep_rng",
		},
		extraProfileUnknown = { tag = "p_unk" },
	},
	activeCivilization = {
		age = 2,
		resources = { Wood = 9999999, Stone = 1000, Food = 500, Gold = 250000, IronOre = 0, Iron = 1234 },
		workers = {
			{ workerVariantId = "StandardWorker", assignedResourceType = "Wood", assignedRegionId = "SharedForest", assignedCampId = "Camp_9" },
			{ workerVariantId = "MasterWorker", assignedResourceType = "Food" },
		},
		combat = {
			campConquered = false,
			soldiers = {
				{ id = "Sol_1", unitType = "Cavalry", squadId = 2, assignedGuardCampId = "Camp_9" },
			},
			extraCombatTag = "keep_combat",
		},
		extraCivUnknown = "c_unk",
	},
	extraRootUnknown = "r_unk",
}
local v8Ext, manExt = SchemaV8Migration.MigrateToV8(extNpcRec, makeCtx(7001))
check("08_large_balances_not_clipped", v8Ext.profile.mergeCount == 6 and v8Ext.profile.kingLevel == 75 and v8Ext.profile.shards == 500000 and v8Ext.kingdom.resources.Wood == 9999999)
check("08_external_worker_and_guard_suspended", v8Ext.kingdom.assignmentTemplates[1].resolutionState == "SuspendedExternal" and v8Ext.kingdom.assignmentTemplates[2].resolutionState == "Active" and v8Ext.kingdom.assignmentTemplates[3].resolutionState == "SuspendedExternal")
check("08_nested_unknowns_quarantined_losslessly",
	v8Ext.legacyMeta.unmappedFields["root.extraRootUnknown"] == "r_unk"
	and v8Ext.legacyMeta.unmappedFields["persistentProfile.extraProfileUnknown"] ~= nil
	and v8Ext.legacyMeta.unmappedFields["activeCivilization.extraCivUnknown"] == "c_unk"
	and v8Ext.legacyMeta.unmappedFields["persistentProfile.duelStats.nestedDuelExtra"] == "keep_duel"
	and v8Ext.legacyMeta.unmappedFields["persistentProfile.rng.nestedRngExtra"] == "keep_rng"
	and v8Ext.legacyMeta.unmappedFields["activeCivilization.combat.extraCombatTag"] == "keep_combat"
)
check("08_zero_unaccounted_loss", manExt.unaccountedLossCount == 0)

-- Quarantine overflow during migration MUST fail closed!
local bigQRec = {
	schemaVersion = 7,
	persistentProfile = { mergeCount = 0, playerLevel = 1, playerXP = 0 },
	activeCivilization = { age = 1, resources = { Wood = 10, Stone = 0, Food = 0, Gold = 0, IronOre = 0, Iron = 0 } },
	giantLegacyBlob = string.rep("Z", 4000),
}
local bigQOut, bigQMan, bigQErr = SchemaV8Migration.MigrateToV8(bigQRec, makeCtx(7002, { quarantineSoftByteLimit = 256 }))
check("08_quarantine_overflow_blocks_migration", bigQOut == nil and bigQMan.status == "Rejected" and type(bigQErr) == "string" and string.find(bigQErr, "QuarantineLimitExceeded", 1, true) ~= nil, tostring(bigQErr))

-- ============================================================================
-- 9. Real computed unaccountedLossCount negative test (proves it is NOT hardcoded to 0!)
-- ============================================================================
local fakeLossManifest = SchemaV8Migration.BuildMigrationManifest({
	status = "Migrated",
	sourceSchemaVersion = 7,
	inputChecksum = "aaa",
	outputChecksum = "bbb",
	rawPaths = { ["root.schemaVersion"] = true, ["root.forgottenField"] = true },
	accountedBuckets = {
		preserved = { "root.schemaVersion" },
		transformed = {},
		legacyPreserved = {},
		quarantined = {},
		approvedRemoved = {},
		blocked = {},
	},
})
check("09_unaccountedLossCount_is_real_not_hardcoded", fakeLossManifest.unaccountedLossCount == 1 and fakeLossManifest.unaccountedPaths[1] == "root.forgottenField")

-- ============================================================================
-- 10. R3.2.1 Targeted Reliability Regression Tests (R3.2-F01 .. R3.2-F04)
-- ============================================================================

-- 10.1 R3.2-F02: autoEnabled = false / true and worker targetResourceId preservation
local autoRec = {
	schemaVersion = 7,
	persistentProfile = { mergeCount = 1, playerLevel = 4, playerXP = 80, rng = { collection = { Standard = true }, shards = 5 } },
	activeCivilization = {
		age = 2,
		resources = { Wood = 50, Stone = 40, Food = 30, Gold = 20, IronOre = 0, Iron = 0 },
		workers = {
			{ workerVariantId = "StandardWorker", assignedResourceType = "Wood", targetResourceId = "Node_Wood_3" },
		},
		combat = {
			campConquered = false,
			soldiers = {
				{ id = "S_AutoOff", unitType = "Infantry", soldierVariantId = "StandardInfantry", squadId = 1, assignedGuardCampId = "Camp_1", autoEnabled = false },
				{ id = "S_AutoOn", unitType = "Archer", soldierVariantId = "StandardArcher", squadId = 1, autoEnabled = true },
			},
		},
	},
}
local v8Auto, manAuto, errAuto = SchemaV8Migration.MigrateToV8(autoRec, makeCtx(8001))
check("10_F02_autoEnabled_migrates_ok", v8Auto ~= nil and errAuto == nil, tostring(errAuto))
if v8Auto then
	check("10_F02_soldier_autoEnabled_false_and_true_preserved", v8Auto.kingdom.soldiers[1].autoEnabled == false and v8Auto.kingdom.soldiers[2].autoEnabled == true)
	check("10_F02_worker_targetResourceId_preserved", v8Auto.kingdom.assignmentTemplates[1].targetResourceId == "Node_Wood_3")
end

-- 10.2 R3.2-F01 & R3.2-F02: Unknown subfields in building/worker/soldier quarantined losslessly; invalid building/soldier defs rejected
local subUnkRec = {
	schemaVersion = 7,
	persistentProfile = { mergeCount = 0, playerLevel = 2, playerXP = 10, rng = { collection = { Standard = true }, shards = 0 } },
	activeCivilization = {
		age = 1,
		resources = { Wood = 10, Stone = 10, Food = 10, Gold = 10, IronOre = 0, Iron = 0 },
		buildings = {
			{ id = "H1", definitionId = "House", level = 1, gx = 2, gz = 2, customBuildNote = "keep_b" },
		},
		workers = {
			{ workerVariantId = "StandardWorker", assignedResourceType = "Food", customWorkNote = "keep_w" },
		},
		combat = {
			campConquered = false,
			soldiers = {
				{ id = "Sol1", unitType = "Infantry", autoEnabled = true, customSolNote = "keep_s" },
			},
		},
	},
}
local v8SubUnk, manSubUnk, errSubUnk = SchemaV8Migration.MigrateToV8(subUnkRec, makeCtx(8002))
check("10_F01_entity_subfields_migrated_ok", v8SubUnk ~= nil and errSubUnk == nil and manSubUnk.unaccountedLossCount == 0, tostring(errSubUnk))
if v8SubUnk then
	local u = v8SubUnk.legacyMeta.unmappedFields
	local foundB, foundW, foundS = false, false, false
	for _, val in pairs(u) do
		if val == "keep_b" then foundB = true end
		if val == "keep_w" then foundW = true end
		if val == "keep_s" then foundS = true end
	end
	check("10_F01_entity_unknown_subfields_quarantined", foundB and foundW and foundS)
end

local badDefBuilding = {
	schemaVersion = 7,
	persistentProfile = { mergeCount = 0, playerLevel = 1, playerXP = 0, rng = { collection = { Standard = true }, shards = 0 } },
	activeCivilization = {
		age = 1,
		resources = { Wood = 10, Stone = 10, Food = 10, Gold = 10, IronOre = 0, Iron = 0 },
		buildings = { { id = "X1", definitionId = "NotARealBuilding", level = 1, gx = 2, gz = 2 } },
	},
}
local badBOut = SchemaV8Migration.MigrateToV8(badDefBuilding, makeCtx(8003))
check("10_F02_invalid_building_def_rejected_not_House", badBOut == nil)

local badDefSoldier = {
	schemaVersion = 7,
	persistentProfile = { mergeCount = 0, playerLevel = 1, playerXP = 0, rng = { collection = { Standard = true }, shards = 0 } },
	activeCivilization = {
		age = 1,
		resources = { Wood = 10, Stone = 10, Food = 10, Gold = 10, IronOre = 0, Iron = 0 },
		combat = { campConquered = false, soldiers = { { id = "S_Bad", unitType = "SpaceMarine" } } },
	},
}
local badSOut = SchemaV8Migration.MigrateToV8(badDefSoldier, makeCtx(8004))
check("10_F02_invalid_soldier_type_rejected_not_Infantry", badSOut == nil)

-- 10.3 R3.2-F04: Independent verification catches tampered target EVEN AFTER recomputing outputChecksum!
local tamperCtx = makeCtx(3001)
local tamperRaw = allFixtures.v7_g94_arena_full_collection
local tamperV8, tamperMan = SchemaV8Migration.MigrateToV8(tamperRaw, tamperCtx)
if tamperV8 then
	local t1 = SchemaV8.CloneRecord(tamperV8)
	t1.profile.shards = 1 -- tampered from 420 -> 1
	local m1 = SchemaV8.CloneRecord(tamperMan)
	m1.outputChecksum = SchemaV8Migration.ComputeCanonicalChecksum(t1)
	local okT1 = SchemaV8Migration.ValidateMigrationResult(tamperRaw, t1, m1, tamperCtx)
	check("10_F04_tampered_shards_caught_despite_checksum", not okT1)

	local t2 = SchemaV8.CloneRecord(tamperV8)
	t2.kingdom.resources.Iron = 28 -- tampered (dropped IronOre->Iron conversion)
	local m2 = SchemaV8.CloneRecord(tamperMan)
	m2.outputChecksum = SchemaV8Migration.ComputeCanonicalChecksum(t2)
	local okT2 = SchemaV8Migration.ValidateMigrationResult(tamperRaw, t2, m2, tamperCtx)
	check("10_F04_tampered_iron_conversion_caught_despite_checksum", not okT2)

	local t3 = SchemaV8.CloneRecord(tamperV8)
	t3.kingdom.pendingRewards.normal[1].items.resources.Stone = 10 -- tampered skill refund
	t3.kingdom.pendingRewards.normal[1].remaining.resources.Stone = 10
	local m3 = SchemaV8.CloneRecord(tamperMan)
	m3.outputChecksum = SchemaV8Migration.ComputeCanonicalChecksum(t3)
	local okT3 = SchemaV8Migration.ValidateMigrationResult(tamperRaw, t3, m3, tamperCtx)
	check("10_F04_tampered_skill_refund_caught_despite_checksum", not okT3)
end

-- 10.4 R3.2-F02: Sparse / corrupt arrays MUST be rejected (never silently skipped by ipairs)
local sparseB = {
	schemaVersion = 7,
	persistentProfile = { mergeCount = 0, playerLevel = 1, playerXP = 0, rng = { collection = { Standard = true }, shards = 0 } },
	activeCivilization = {
		age = 1,
		resources = { Wood = 10, Stone = 10, Food = 10, Gold = 10, IronOre = 0, Iron = 0 },
		buildings = { [1] = { id = "H1", definitionId = "House", level = 1, gx = 2, gz = 2 }, [3] = { id = "H2", definitionId = "House", level = 1, gx = 5, gz = 2 } },
	},
}
check("10_F02_sparse_buildings_rejected", SchemaV8Migration.MigrateToV8(sparseB, makeCtx(8005)) == nil)

local mixedArr = {
	schemaVersion = 7,
	persistentProfile = { mergeCount = 0, playerLevel = 1, playerXP = 0, rng = { collection = { Standard = true }, shards = 0 } },
	activeCivilization = {
		age = 1,
		resources = { Wood = 10, Stone = 10, Food = 10, Gold = 10, IronOre = 0, Iron = 0 },
		workers = { [1] = { workerVariantId = "StandardWorker" }, stray = "oops" } :: any,
	},
}
check("10_F02_mixed_key_array_rejected", SchemaV8Migration.MigrateToV8(mixedArr, makeCtx(8006)) == nil)

-- 10.5 R3.2-F03: Valid v7 profile-only record vs corrupt/incomplete v7 records
local validProfileOnlyV7 = {
	schemaVersion = 7,
	sessionId = nil,
	sessionLockExpiresAt = 0,
	saveRevision = 1,
	lastSavedAt = Fixtures.FIXED_NOW - 10,
	recentTransitionIds = {},
	persistentProfile = {
		mergeCount = 0,
		playerLevel = 1,
		playerXP = 0,
		rng = { collection = { Standard = true }, activeVariant = "Standard", activeKing = "VillageKing", equipped = { Weapon = "WoodenSword", Armor = "LeatherArmor" }, shards = 0 },
	},
	-- activeCivilization intentionally nil (matches SessionLockStore.LoadPlayer NewPlayer record)
}
local v8ProfOnly, manProfOnly, errProfOnly = SchemaV8Migration.MigrateToV8(validProfileOnlyV7, makeCtx(8007))
check("10_F03_valid_profile_only_v7_migrates", v8ProfOnly ~= nil and errProfOnly == nil and manProfOnly.recordKind == "ProfileOnlyV7" and manProfOnly.unaccountedLossCount == 0, tostring(errProfOnly))

local missingResV7 = {
	schemaVersion = 7,
	persistentProfile = { mergeCount = 1, playerLevel = 3, playerXP = 10, rng = { collection = { Standard = true }, shards = 5 } },
	activeCivilization = { age = 2, resources = { Wood = 50, Stone = 20, Food = 10 } }, -- missing Gold on existing v7 civ!
}
check("10_F03_v7_civ_missing_gold_rejected", SchemaV8Migration.MigrateToV8(missingResV7, makeCtx(8008)) == nil)

local missingProfV7 = {
	schemaVersion = 7,
	activeCivilization = { age = 1, resources = { Wood = 10, Stone = 10, Food = 10, Gold = 10, IronOre = 0, Iron = 0 } },
}
check("10_F03_v7_missing_profile_rejected", SchemaV8Migration.MigrateToV8(missingProfV7, makeCtx(8009)) == nil)

local emptyProfOnlyV7 = {
	schemaVersion = 7,
	persistentProfile = {},
}
check("10_F03_v7_empty_profile_only_rejected", SchemaV8Migration.MigrateToV8(emptyProfOnlyV7, makeCtx(8010)) == nil)

-- 10.6 R3.2-F03: Unknown / ambiguous production jobs MUST block migration (never lose earned rights)
local function makeProdTest(jobs: any)
	return {
		schemaVersion = 7,
		persistentProfile = { mergeCount = 1, playerLevel = 5, playerXP = 0, rng = { collection = { Standard = true }, shards = 0 } },
		activeCivilization = {
			age = 3,
			resources = { Wood = 50, Stone = 50, Food = 50, Gold = 50, IronOre = 0, Iron = 0 },
			productionJobs = jobs,
		},
	}
end
check("10_F03_unknown_recipe_blocks", SchemaV8Migration.MigrateToV8(makeProdTest({ { buildingId = "S1", recipeId = "UnknownRecipe_99", state = "Processing", inputsConsumed = true, jobId = "J1", jobSeq = 1 } }), makeCtx(8011)) == nil)
check("10_F03_ambiguous_paused_without_inputsConsumed_blocks", SchemaV8Migration.MigrateToV8(makeProdTest({ { buildingId = "S1", recipeId = "SmeltIron", state = "Paused", jobId = "J1", jobSeq = 1 } }), makeCtx(8012)) == nil)
check("10_F03_contradictory_completed_and_outputPending_blocks", SchemaV8Migration.MigrateToV8(makeProdTest({ { buildingId = "S1", recipeId = "SmeltIron", state = "Completed", outputPending = true, jobId = "J1", jobSeq = 1 } }), makeCtx(8013)) == nil)
check("10_F03_conflicting_duplicate_job_cycle_blocks", SchemaV8Migration.MigrateToV8(makeProdTest({
	{ buildingId = "S1", recipeId = "SmeltIron", state = "Processing", inputsConsumed = true, jobId = "J_DUP", jobSeq = 2, lastDeliveredJobSeq = 1 },
	{ buildingId = "S1", recipeId = "SmeltIron", state = "OutputPending", outputPending = true, jobId = "J_DUP", jobSeq = 2, lastDeliveredJobSeq = 1 },
}), makeCtx(8014)) == nil)
check("10_F03_corrupt_prod_format_blocks", SchemaV8Migration.MigrateToV8(makeProdTest({ weird = 123 }), makeCtx(8015)) == nil)

-- 10.7 R3.2-F01: Collision-free path escaping & nested entity quarantine overflow fail-closed
local colPathRec = {
	schemaVersion = 7,
	persistentProfile = {
		mergeCount = 0,
		playerLevel = 1,
		playerXP = 0,
		rng = { collection = { Standard = true }, shards = 10 },
		["rng.shards"] = 99, -- would collide with persistentProfile.rng.shards if unescaped!
	},
	activeCivilization = {
		age = 1,
		resources = { Wood = 10, Stone = 10, Food = 10, Gold = 10, IronOre = 0, Iron = 0 },
	},
}
local v8ColPath, manColPath, errColPath = SchemaV8Migration.MigrateToV8(colPathRec, makeCtx(8016))
check("10_F01_escaped_paths_no_collision", v8ColPath ~= nil and errColPath == nil and manColPath.unaccountedLossCount == 0 and v8ColPath.profile.shards == 10, tostring(errColPath))

local nestedQOv = SchemaV8.CloneRecord(subUnkRec)
nestedQOv.activeCivilization.buildings[1].hugeBuildingBlob = string.rep("B", 2000)
local ovOut, ovMan, ovErr = SchemaV8Migration.MigrateToV8(nestedQOv, makeCtx(8017, { quarantineSoftByteLimit = 256 }))
check("10_F01_nested_entity_quarantine_overflow_blocks", ovOut == nil and ovMan.status == "Rejected" and type(ovErr) == "string" and string.find(ovErr, "QuarantineLimitExceeded", 1, true) ~= nil, tostring(ovErr))

print(string.format("LUNE_SCHEMA_V8_MIGRATION_TESTS: passed=%d failed=%d", passed, failed))
if failed > 0 then
	process.exit(1)
end
