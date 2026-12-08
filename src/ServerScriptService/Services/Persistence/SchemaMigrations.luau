-- ServerScriptService/Services/Persistence/SchemaMigrations.luau
-- R2.3-B: Pure Schema v1 -> v7 migration chain (SCHEMA_VERSION = 7 preserved verbatim; zero Schema v8 changes).
-- Never silently downgrades unsupported future schema versions.
-- Zero DataStore calls, zero mutable state, never requires PlayerStateService.

local SchemaMigrations = {}

SchemaMigrations.SCHEMA_VERSION = 7

-- Idempotent schema migration (v1 -> v7). NEVER silently downgrades a newer unsupported schema version.
function SchemaMigrations.MigrateSave(
	data: any,
	opts: {
		Config: any,
		ProfileSanitizer: any,
		serverWorldRunId: string,
		generateGuid: () -> string,
		nowFn: (() -> number)?,
	}
): (any?, string?)
	if data == nil then
		return nil, nil
	end
	if type(data) ~= "table" then
		return nil, "Geçersiz kayıt biçimi"
	end

	local SCHEMA_VERSION = SchemaMigrations.SCHEMA_VERSION
	local ver = tonumber(data.schemaVersion) or 1
	if ver > SCHEMA_VERSION then
		return nil, string.format("Desteklenmeyen gelecek kayıt sürümü (v%d > v%d)", ver, SCHEMA_VERSION)
	end

	local Config = opts.Config
	local ProfileSanitizer = opts.ProfileSanitizer
	local nowFn = opts.nowFn or os.time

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
		data.persistentProfile = ProfileSanitizer.EnsureProfileDefaults(existingProf, Config)

		local hasLegacyCiv = (data.resources ~= nil or data.buildings ~= nil or data.age ~= nil or data.workers ~= nil)
		if type(data.activeCivilization) == "table" then
			data.activeCivilization = ProfileSanitizer.EnsureCivDefaults(
				data.activeCivilization,
				"LegacyWorld_1",
				tonumber(data.lastSavedAt) or nowFn(),
				Config,
				opts.generateGuid
			)
		elseif hasLegacyCiv then
			data.activeCivilization = ProfileSanitizer.EnsureCivDefaults({
				worldRunId = "LegacyWorld_1",
				civilizationRunId = "Civ_" .. opts.generateGuid(),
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
				lastSavedAt = tonumber(data.lastSavedAt) or nowFn(),
				lastOfflineRewardedAt = 0,
				lastOfflineCivRunId = nil,
			}, "LegacyWorld_1", tonumber(data.lastSavedAt) or nowFn(), Config, opts.generateGuid)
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
			data.persistentProfile = ProfileSanitizer.EnsureProfileDefaults(data.persistentProfile, Config)
		end
		if type(data.activeCivilization) == "table" then
			data.activeCivilization = ProfileSanitizer.EnsureCivDefaults(
				data.activeCivilization,
				opts.serverWorldRunId,
				tonumber(data.lastSavedAt) or nowFn(),
				Config,
				opts.generateGuid
			)
		end
	end

	return data, nil
end

return SchemaMigrations
