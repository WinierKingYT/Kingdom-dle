-- tests/offline/schema_v1_v7_fixture_tests.luau
-- Schema v1..v7 fixture lock test suite (R3.0-F).
-- Loads REAL production Config, ContentCatalog, ProfileSanitizer, and SchemaMigrations in Lune Luau VM.
-- Verifies migration contracts, idempotence, IronOre/IronSmelter/OutputPending preservation, F10 starter completeness, corrupt handling, and v99 rejection.
-- Usage: lune run tests/offline/schema_v1_v7_fixture_tests.luau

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

local function loadLua(path: string, extraEnv: { [string]: any }?)
	local env = table.clone(baseEnv)
	if extraEnv then
		for k, v in pairs(extraEnv) do
			env[k] = v
		end
	end
	return luau.load(luau.compile(fs.readFile(path)), { debugName = path, environment = env })()
end

local ContentCatalog = loadLua("src/ReplicatedStorage/Shared/ContentCatalog.luau")
local Config = loadLua("src/ReplicatedStorage/Shared/Config.luau", {
	script = { Parent = { ContentCatalog = "CC", WaitForChild = function(_s, k) return if k == "ContentCatalog" then "CC" else nil end } },
	require = function(m) return if m == "CC" then ContentCatalog else {} end,
})
local ProfileSanitizer = loadLua("src/ServerScriptService/Services/Persistence/ProfileSanitizer.luau")
local SchemaMigrations = loadLua("src/ServerScriptService/Services/Persistence/SchemaMigrations.luau")
local Fixtures = loadLua("tests/offline/fixtures/schema_v1_v7_fixtures.luau")

local FIXED_NOW = Fixtures.FIXED_NOW
local allFixtures = Fixtures.BuildAll()

local function migrateFixture(raw: any)
	local guidSeq = 0
	local copy = ProfileSanitizer.DeepCopy(raw)
	return SchemaMigrations.MigrateSave(copy, {
		Config = Config,
		ProfileSanitizer = ProfileSanitizer,
		serverWorldRunId = "World_FixtureTest",
		generateGuid = function()
			guidSeq += 1
			return "FIXGUID_" .. tostring(guidSeq)
		end,
		nowFn = function() return FIXED_NOW end,
	})
end

local function assertIdempotent(name: string, migrated: any)
	local again, errAgain = migrateFixture(migrated)
	check(name .. ".idempotentOk", errAgain == nil and again ~= nil)
	check(name .. ".idempotentDeepEqual", deepEquals(migrated, again))
end

local function assertHasAll14Starters(name: string, col: { [string]: boolean })
	for sid in pairs(ContentCatalog.GetStarterCollection()) do
		check(name .. ".starter_" .. sid, col[sid] == true)
	end
end

-- 1. v1_new_player
do
	local out, err = migrateFixture(allFixtures.v1_new_player)
	check("Fix.v1New.ok", err == nil and out ~= nil and out.schemaVersion == 7)
	check("Fix.v1New.civWrapped", out.activeCivilization.age == 1 and out.activeCivilization.resources.Wood == 50 and out.activeCivilization.resources.Gold == 0 and out.activeCivilization.resources.IronOre == 0 and out.activeCivilization.resources.Iron == 0)
	check("Fix.v1New.legacyCleaned", out.resources == nil and out.buildings == nil and out.workers == nil and out.age == nil and out.rng == nil)
	assertHasAll14Starters("Fix.v1New", out.persistentProfile.rng.collection)
	assertIdempotent("Fix.v1New", out)
end

-- 2. v1_advanced_player
do
	local out, err = migrateFixture(allFixtures.v1_advanced_player)
	check("Fix.v1Adv.ok", err == nil and out ~= nil and out.schemaVersion == 7)
	check("Fix.v1Adv.buildingsAndWorkersPreserved", out.activeCivilization.age == 2 and #out.activeCivilization.buildings == 2 and #out.activeCivilization.workers == 3 and out.activeCivilization.worldRunId == "LegacyWorld_1")
	assertIdempotent("Fix.v1Adv", out)
end

-- 3. v2_combat_and_rng
do
	local out, err = migrateFixture(allFixtures.v2_combat_and_rng)
	check("Fix.v2.ok", err == nil and out ~= nil and out.schemaVersion == 7)
	check("Fix.v2.combatAndRng", out.activeCivilization.combat.campConquered == true and #out.activeCivilization.combat.soldiers == 1 and out.persistentProfile.rng.activeVariant == "Economy" and out.persistentProfile.rng.shards == 35)
	assertHasAll14Starters("Fix.v2", out.persistentProfile.rng.collection)
	assertIdempotent("Fix.v2", out)
end

-- 4. v3_equipment
do
	local out, err = migrateFixture(allFixtures.v3_equipment)
	check("Fix.v3.ok", err == nil and out ~= nil and out.schemaVersion == 7)
	check("Fix.v3.equippedPreserved", out.persistentProfile.rng.equipped.Weapon == "IronSword" and out.persistentProfile.rng.equipped.Armor == "IronArmor" and out.persistentProfile.rng.shards == 20)
	assertIdempotent("Fix.v3", out)
end

-- 5. v4_skills
do
	local out, err = migrateFixture(allFixtures.v4_skills)
	check("Fix.v4.ok", err == nil and out ~= nil and out.schemaVersion == 7)
	check("Fix.v4.skillsAndMilitaryKeep", out.activeCivilization.civilizationSkills.WoodGatherSpeed == 3 and out.activeCivilization.civilizationSkills.HouseCapacity == 1 and out.persistentProfile.rng.activeVariant == "Military")
	assertIdempotent("Fix.v4", out)
end

-- 6. v5_gold_passive
do
	local out, err = migrateFixture(allFixtures.v5_gold_passive)
	check("Fix.v5.ok", err == nil and out ~= nil and out.schemaVersion == 7)
	check("Fix.v5.goldAndPassive", out.activeCivilization.resources.Gold == 85 and out.activeCivilization.passiveIncome.fractionalGold == 0.75)
	assertIdempotent("Fix.v5", out)
end

-- 7. v6_defenses_and_camps
do
	local out, err = migrateFixture(allFixtures.v6_defenses_and_camps)
	check("Fix.v6.ok", err == nil and out ~= nil and out.schemaVersion == 7)
	check("Fix.v6.campsAndDefenses", #out.activeCivilization.camps == 1 and #out.activeCivilization.defenses == 1 and out.activeCivilization.defenses[1].definitionId == "ArcherTower")
	assertIdempotent("Fix.v6", out)
end

-- 8. v7_g94_arena_full_collection
do
	local out, err = migrateFixture(allFixtures.v7_g94_arena_full_collection)
	check("Fix.v7G94.ok", err == nil and out ~= nil and out.schemaVersion == 7)
	local p = out.persistentProfile
	local c = out.activeCivilization
	check("Fix.v7G94.arenaAndDuel", p.duelStats.wins == 7 and p.arenaStats.arenaWins == 11 and p.arenaStats.arenaMatchesPlayed == 17 and #p.recentDuelIds == 3 and #p.recentRewardIds == 2)
	check("Fix.v7G94.fullCollection", p.rng.activeKing == "RoyalKing" and p.rng.equipped.Weapon == "RoyalSword" and p.rng.shards == 420 and p.rng.collection.RoyalMageTower == true)
	check("Fix.v7G94.ironAge", c.age == 3 and c.resources.IronOre == 95 and c.resources.Iron == 28 and c.civilizationSkills.SmeltingEfficiency == 3)
	assertIdempotent("Fix.v7G94", out)
end

-- 9. v7_iron_smelter_pending_outputs
do
	local out, err = migrateFixture(allFixtures.v7_iron_smelter_pending_outputs)
	check("Fix.v7Iron.ok", err == nil and out ~= nil and out.schemaVersion == 7)
	local pj = out.activeCivilization.productionJobs
	check("Fix.v7Iron.pendingOutputPreserved", pj.buildings.Smelter_1.state == "OutputPending"
		and pj.buildings.Smelter_1.pendingJobId == "Civ_Iron:Smelter_1:5"
		and pj.buildings.Smelter_1.pendingOutputs.Iron == 1
		and pj.buildings.Smelter_2.state == "Running"
		and #pj.deliveredJobIds == 4)
	check("Fix.v7Iron.ironResourcesPreserved", out.activeCivilization.resources.IronOre == 42 and out.activeCivilization.resources.Iron == 7)
	assertHasAll14Starters("Fix.v7Iron", out.persistentProfile.rng.collection)
	assertIdempotent("Fix.v7Iron", out)
end

-- 10. v7_missing_f10_starters (verifies intentional F10 fix adds the 4 M2/M3 starters while preserving rare & unknown IDs and NOT adding non-starter Commons)
do
	local out, err = migrateFixture(allFixtures.v7_missing_f10_starters)
	check("Fix.v7F10.ok", err == nil and out ~= nil and out.schemaVersion == 7)
	local col = out.persistentProfile.rng.collection
	assertHasAll14Starters("Fix.v7F10", col)
	check("Fix.v7F10.preservesRareAndUnknown", col.RoyalKnight == true and col.UnknownFutureItem_X == true and out.persistentProfile.rng.shards == 55)
	check("Fix.v7F10.noFreeNonStarterCommons", col.SwiftArcher == nil and col.FireMage == nil and col.WatchTower == nil)
	assertIdempotent("Fix.v7F10", out)
end

-- 11. v7_corrupt_and_missing_fields
do
	local out, err = migrateFixture(allFixtures.v7_corrupt_and_missing_fields)
	check("Fix.v7Corrupt.ok", err == nil and out ~= nil and out.schemaVersion == 7)
	local p = out.persistentProfile
	local c = out.activeCivilization
	check("Fix.v7Corrupt.profileSanitized", p.mergeCount == 0 and p.playerLevel == 50 and p.playerXP == 0 and p.highestTowerFloor == 0)
	check("Fix.v7Corrupt.statsAndRings", p.duelStats.wins == 0 and p.duelStats.losses == 0 and p.duelStats.draws == 3 and p.arenaStats.arenaMatchesPlayed == 6 and #p.recentRewardIds == 32 and p.recentRewardIds[1] == "R_9" and #p.recentDuelIds == 2)
	check("Fix.v7Corrupt.rngSanitized", p.rng.activeVariant == "Standard" and p.rng.activeKing == "VillageKing" and p.rng.equipped.Weapon == "WoodenSword" and p.rng.equipped.Armor == "LeatherArmor" and p.rng.shards == 0 and p.rng.collection.LegacyEventSkin_01 == true and p.rng.collection.FakeFalse == nil)
	check("Fix.v7Corrupt.civSanitized", c.age == 3 and c.resources.Wood == 0 and c.resources.Stone == 15 and c.resources.Iron == 0)
	assertIdempotent("Fix.v7Corrupt", out)
end

-- 12. v99_unsupported_future & corrupt_non_table
do
	local rawFuture = ProfileSanitizer.DeepCopy(allFixtures.v99_unsupported_future)
	local fOut, fErr = migrateFixture(rawFuture)
	check("Fix.v99.rejected", fOut == nil and fErr == "Desteklenmeyen gelecek kayıt sürümü (v99 > v7)")
	check("Fix.v99.inputUntouched", rawFuture.schemaVersion == 99 and rawFuture.futurePayload.kingdomId == "K_FUTURE")

	local cOut, cErr = migrateFixture(allFixtures.corrupt_non_table)
	check("Fix.corruptNonTable.rejected", cOut == nil and cErr == "Geçersiz kayıt biçimi")
end

print(string.format("LUNE_SCHEMA_V1_V7_FIXTURE_TESTS: passed=%d failed=%d", passed, failed))
if failed > 0 then
	process.exit(1)
end
