-- tools/migrate_v8_dryrun.luau
-- R3.2-F: Offline Schema v1..v7 -> v8 dry-run migration tool (zero DataStore access, zero fixture mutation).
-- Usage: lune run tools/migrate_v8_dryrun.luau

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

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

local EXPECTED_REJECT: { [string]: boolean } = {
	v7_corrupt_and_missing_fields = true,
	v99_unsupported_future = true,
	corrupt_non_table = true,
}

local all = Fixtures.BuildAll()
local names: { string } = {}
for name in pairs(all) do
	table.insert(names, name)
end
table.sort(names)

local migratedOk = 0
local expectedRejected = 0
local unexpectedFailures = 0

print("========================================================================")
print("IDLE KINGDOMS V0.5 — R3.2 OFFLINE SCHEMA V8 MIGRATION DRY-RUN REPORT")
print("Policy: " .. SchemaV8Migration.POLICY_VERSION .. " | Target: v8 | DataStore: NONE")
print("========================================================================")

for idx, name in ipairs(names) do
	local raw = all[name]
	local beforeChecksum = SchemaV8Migration.ComputeCanonicalChecksum(raw)
	local ctx = {
		SchemaV8 = SchemaV8,
		Config = Config,
		ContentCatalog = ContentCatalog,
		RecipeCatalog = RecipeCatalog,
		userId = 1000 + idx,
		migratedAt = Fixtures.FIXED_NOW,
	}

	local v8, manifest, errMsg = SchemaV8Migration.MigrateToV8(raw, ctx)
	local afterChecksum = SchemaV8Migration.ComputeCanonicalChecksum(raw)
	local mutated = (beforeChecksum ~= afterChecksum)

	if EXPECTED_REJECT[name] then
		if v8 == nil and manifest.status == "Rejected" and not mutated then
			expectedRejected += 1
			print(string.format(
				"[EXPECTED_REJECT] %-32s | src=%-4s | in=%s | reason=%s",
				name, tostring(manifest.sourceSchemaVersion or "nil"), beforeChecksum, tostring(errMsg)
			))
		else
			unexpectedFailures += 1
			print(string.format("[UNEXPECTED_PASS] %-32s | should have been rejected! mutated=%s", name, tostring(mutated)))
		end
	else
		if v8 ~= nil and manifest.status == "Migrated" and not mutated then
			local valOk, valErrs = SchemaV8Migration.ValidateMigrationResult(raw, v8, manifest, ctx)
			local v8Again, manAgain, errAgain = SchemaV8Migration.MigrateToV8(v8, ctx)
			local idempotent = (v8Again ~= nil and errAgain == nil and manAgain.status == "AlreadyV8" and manAgain.outputChecksum == manifest.outputChecksum)

			if valOk and idempotent and manifest.unaccountedLossCount == 0 then
				migratedOk += 1
				print(string.format(
					"[MIGRATED_OK]     %-32s | v%d->v8 | keep=Lv%d | ore=%d->+%dI | sm=%d | prod=%d | loss=%d | qB=%d | sz=%dB | in=%s -> out=%s | idem=PASS",
					name,
					manifest.sourceSchemaVersion or 0,
					manifest.ageToKeep.targetKeepLevel,
					manifest.ironOreConversion.rawIronOre,
					manifest.ironOreConversion.convertedIron,
					manifest.smelterRefunds.removedCount,
					#manifest.productionOutputs.grantedCycles,
					manifest.unaccountedLossCount,
					manifest.quarantineSummary.estimatedBytes,
					manifest.recordSize.bytes,
					manifest.inputChecksum,
					manifest.outputChecksum
				))
			else
				unexpectedFailures += 1
				print(string.format(
					"[FAIL_VERIFY]     %-32s | valOk=%s | idem=%s | loss=%d | errs=%s",
					name, tostring(valOk), tostring(idempotent), manifest.unaccountedLossCount, table.concat(valErrs, "; ")
				))
			end
		else
			unexpectedFailures += 1
			print(string.format(
				"[UNEXPECTED_FAIL] %-32s | status=%s | mutated=%s | err=%s",
				name, tostring(manifest and manifest.status), tostring(mutated), tostring(errMsg)
			))
		end
	end
end

print("------------------------------------------------------------------------")
print(string.format(
	"DRY_RUN_SUMMARY: total=%d migrated_ok=%d expected_rejected=%d unexpected_failures=%d",
	#names, migratedOk, expectedRejected, unexpectedFailures
))

if unexpectedFailures > 0 then
	process.exit(1)
end
