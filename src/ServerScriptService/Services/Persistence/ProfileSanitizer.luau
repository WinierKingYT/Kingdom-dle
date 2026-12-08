-- ServerScriptService/Services/Persistence/ProfileSanitizer.luau
-- R3.0: Single authoritative PersistentProfile contract (R1-F01 root fix) and unified starter collection normalization (F10 fix).
-- Keeps Schema v7 contract verbatim; zero DataStore calls, zero mutable state, never requires PlayerStateService.

local ProfileSanitizer = {}

ProfileSanitizer.MAX_RECENT_TRANSITION_IDS = 12
ProfileSanitizer.MAX_RECENT_REWARD_IDS = 32
ProfileSanitizer.MAX_RECENT_DUEL_IDS = 32

local BASE_STARTER_IDS: { string } = {
	"Standard",
	"WoodenSword",
	"LeatherArmor",
	"VillageKing",
	"StandardWorker",
}

local FALLBACK_DEFAULT_VARIANT_IDS: { string } = {
	"StandardInfantry",
	"StandardCavalry",
	"StandardArcher",
	"StandardMage",
	"StandardHouse",
	"StandardLumberCamp",
	"StandardMiningCamp",
	"StandardArcherTower",
	"StandardMageTower",
}

function ProfileSanitizer.DeepCopy(val: any): any
	if type(val) ~= "table" then
		return val
	end
	local copy = {}
	for k, v in pairs(val) do
		copy[k] = ProfileSanitizer.DeepCopy(v)
	end
	return copy
end

local function sanitizeNonNegInt(v: any): number
	local n = tonumber(v)
	if not n or n ~= n or math.abs(n) == math.huge or n < 0 then
		return 0
	end
	return math.floor(n)
end

function ProfileSanitizer.NormalizeBoundedIdList(rawList: any, cap: number): { string }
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

function ProfileSanitizer.NormalizeRecentRewardIds(rawList: any): { string }
	return ProfileSanitizer.NormalizeBoundedIdList(rawList, ProfileSanitizer.MAX_RECENT_REWARD_IDS)
end

function ProfileSanitizer.NormalizeRecentDuelIds(rawList: any): { string }
	return ProfileSanitizer.NormalizeBoundedIdList(rawList, ProfileSanitizer.MAX_RECENT_DUEL_IDS)
end

function ProfileSanitizer.SanitizeFirstClears(raw: any): { [string]: boolean }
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

function ProfileSanitizer.SanitizeEncounterCooldowns(raw: any): { [string]: number }
	local out: { [string]: number } = {}
	if type(raw) == "table" then
		for k, v in pairs(raw) do
			local ts = tonumber(v)
			if type(k) == "string" and k ~= "" and ts and ts == ts and math.abs(ts) ~= math.huge and ts > 0 then
				out[k] = math.floor(ts)
			end
		end
	end
	return out
end

function ProfileSanitizer.SanitizePermanentUnlocks(raw: any): { [string]: boolean }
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

function ProfileSanitizer.SanitizeDuelStats(raw: any): { wins: number, losses: number, draws: number }
	if type(raw) ~= "table" then
		return { wins = 0, losses = 0, draws = 0 }
	end
	return {
		wins = sanitizeNonNegInt(raw.wins),
		losses = sanitizeNonNegInt(raw.losses),
		draws = sanitizeNonNegInt(raw.draws),
	}
end

function ProfileSanitizer.SanitizeArenaStats(raw: any): { arenaWins: number, arenaLosses: number, arenaDraws: number, arenaMatchesPlayed: number }
	if type(raw) ~= "table" then
		return { arenaWins = 0, arenaLosses = 0, arenaDraws = 0, arenaMatchesPlayed = 0 }
	end
	local w = sanitizeNonNegInt(raw.arenaWins)
	local l = sanitizeNonNegInt(raw.arenaLosses)
	local d = sanitizeNonNegInt(raw.arenaDraws)
	local mp = math.max(sanitizeNonNegInt(raw.arenaMatchesPlayed), w + l + d)
	return {
		arenaWins = w,
		arenaLosses = l,
		arenaDraws = d,
		arenaMatchesPlayed = mp,
	}
end

function ProfileSanitizer.NormalizeRecentTransitionIds(rawList: any, lastId: string?): { string }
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
	while #out > ProfileSanitizer.MAX_RECENT_TRANSITION_IDS do
		table.remove(out, 1)
	end
	return out
end

function ProfileSanitizer.AppendRecentTransitionId(list: { string }?, trId: string): { string }
	local out = ProfileSanitizer.NormalizeRecentTransitionIds(list, nil)
	for _, v in ipairs(out) do
		if v == trId then
			return out
		end
	end
	table.insert(out, trId)
	while #out > ProfileSanitizer.MAX_RECENT_TRANSITION_IDS do
		table.remove(out, 1)
	end
	return out
end

-- R3.0-C (F10): Single starter collection builder derived from catalog isDefault entries (matches ContentCatalog.GetStarterCollection)
function ProfileSanitizer.GetStarterCollection(Config: any?): { [string]: boolean }
	local col: { [string]: boolean } = {}
	for _, id in ipairs(BASE_STARTER_IDS) do
		col[id] = true
	end
	local rngCfg = if type(Config) == "table" and type(Config.RNG) == "table" then Config.RNG else nil
	local foundCatalogDefaults = false
	if rngCfg then
		if type(rngCfg.SOLDIER_VARIANTS) == "table" then
			for id, vDef in pairs(rngCfg.SOLDIER_VARIANTS) do
				if type(vDef) == "table" and vDef.isDefault == true then
					col[id] = true
					foundCatalogDefaults = true
				end
			end
		end
		if type(rngCfg.BUILDING_VARIANTS) == "table" then
			for id, vDef in pairs(rngCfg.BUILDING_VARIANTS) do
				if type(vDef) == "table" and vDef.isDefault == true then
					col[id] = true
					foundCatalogDefaults = true
				end
			end
		end
	end
	if not foundCatalogDefaults then
		for _, id in ipairs(FALLBACK_DEFAULT_VARIANT_IDS) do
			col[id] = true
		end
	end
	return col
end

function ProfileSanitizer.DefaultRNGData(Config: any?)
	return {
		collection = ProfileSanitizer.GetStarterCollection(Config),
		activeVariant = "Standard",
		activeKing = "VillageKing",
		equipped = { Weapon = "WoodenSword", Armor = "LeatherArmor" },
		shards = 0,
	}
end

-- R3.0-C (F10): Idempotent RNG normalization; always seeds starter collection, preserves owned/rare/unknown IDs, validates active selections
function ProfileSanitizer.SanitizeRNGData(rawRng: any, Config: any?)
	if type(rawRng) ~= "table" then
		return ProfileSanitizer.DefaultRNGData(Config)
	end
	local col = ProfileSanitizer.GetStarterCollection(Config)
	if type(rawRng.collection) == "table" then
		for id, owned in pairs(rawRng.collection) do
			if type(id) == "string" and id ~= "" and owned == true then
				col[id] = true
			end
		end
	end

	local rngCfg = if type(Config) == "table" and type(Config.RNG) == "table" then Config.RNG else nil

	local activeVariant = "Standard"
	if type(rawRng.activeVariant) == "string" and rawRng.activeVariant ~= "" then
		local keepMap = rngCfg and rngCfg.KEEP_VARIANTS
		if (keepMap == nil or keepMap[rawRng.activeVariant] ~= nil) and col[rawRng.activeVariant] == true then
			activeVariant = rawRng.activeVariant
		end
	end

	local activeKing = "VillageKing"
	if type(rawRng.activeKing) == "string" and rawRng.activeKing ~= "" then
		local kingMap = rngCfg and rngCfg.KINGS
		if (kingMap == nil or kingMap[rawRng.activeKing] ~= nil) and col[rawRng.activeKing] == true then
			activeKing = rawRng.activeKing
		end
	end

	local weapon = "WoodenSword"
	local armor = "LeatherArmor"
	if type(rawRng.equipped) == "table" then
		local equipMap = rngCfg and rngCfg.EQUIPMENT
		if type(rawRng.equipped.Weapon) == "string" and rawRng.equipped.Weapon ~= "" then
			local wDef = equipMap and equipMap[rawRng.equipped.Weapon]
			if (equipMap == nil or (wDef ~= nil and wDef.category == "Weapon")) and col[rawRng.equipped.Weapon] == true then
				weapon = rawRng.equipped.Weapon
			end
		end
		if type(rawRng.equipped.Armor) == "string" and rawRng.equipped.Armor ~= "" then
			local aDef = equipMap and equipMap[rawRng.equipped.Armor]
			if (equipMap == nil or (aDef ~= nil and aDef.category == "Armor")) and col[rawRng.equipped.Armor] == true then
				armor = rawRng.equipped.Armor
			end
		end
	end

	return {
		collection = col,
		activeVariant = activeVariant,
		activeKing = activeKing,
		equipped = { Weapon = weapon, Armor = armor },
		shards = sanitizeNonNegInt(rawRng.shards),
	}
end

function ProfileSanitizer.GetXpRequiredForLevel(level: number, Config: any): number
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

-- R3.0-B (R1-F01 root fix): Single authoritative factory for in-memory RAM PersistentProfile (11 non-RNG fields; RNG owned by RNGService)
function ProfileSanitizer.BuildDefaultPersistentProfile()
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

-- R3.0-B (R1-F01 root fix): Single authoritative deep-cloning & sanitizing projection for RAM PersistentProfile across all lifecycle paths
function ProfileSanitizer.CloneAndSanitizePersistentProfile(raw: any, Config: any?)
	if type(raw) ~= "table" then
		return ProfileSanitizer.BuildDefaultPersistentProfile()
	end
	local maxLv = (type(Config) == "table" and Config.PLAYER_LEVEL and Config.PLAYER_LEVEL.MAX_LEVEL) or 50
	local rawLv = tonumber(raw.playerLevel)
	local clampedLv = if rawLv and rawLv == rawLv and math.abs(rawLv) ~= math.huge
		then math.clamp(math.floor(rawLv), 1, maxLv)
		else 1
	local clampedXp = if clampedLv >= maxLv then 0 else sanitizeNonNegInt(raw.playerXP)
	return {
		mergeCount = sanitizeNonNegInt(raw.mergeCount),
		playerLevel = clampedLv,
		playerXP = clampedXp,
		highestTowerFloor = sanitizeNonNegInt(raw.highestTowerFloor),
		encounterFirstClears = ProfileSanitizer.SanitizeFirstClears(raw.encounterFirstClears),
		recentRewardIds = ProfileSanitizer.NormalizeRecentRewardIds(raw.recentRewardIds),
		recentDuelIds = ProfileSanitizer.NormalizeRecentDuelIds(raw.recentDuelIds),
		encounterCooldowns = ProfileSanitizer.SanitizeEncounterCooldowns(raw.encounterCooldowns),
		duelStats = ProfileSanitizer.SanitizeDuelStats(raw.duelStats),
		arenaStats = ProfileSanitizer.SanitizeArenaStats(raw.arenaStats),
		permanentUnlocks = ProfileSanitizer.SanitizePermanentUnlocks(raw.permanentUnlocks),
	}
end

-- DataStore-level persistentProfile normalizer (11 RAM profile fields + sanitized RNG snapshot)
function ProfileSanitizer.EnsureProfileDefaults(prof: any, Config: any)
	local sanitized = ProfileSanitizer.CloneAndSanitizePersistentProfile(prof, Config)
	local rawRng = if type(prof) == "table" then prof.rng else nil
	sanitized.rng = ProfileSanitizer.SanitizeRNGData(rawRng, Config)
	return sanitized
end

-- DataStore-level persistentProfile serializer combining RAM profile + live RNGService.Serialize(player)
function ProfileSanitizer.BuildPersistentProfilePayload(prof: any?, serializedRng: any?, Config: any?)
	local payload = ProfileSanitizer.CloneAndSanitizePersistentProfile(prof, Config)
	payload.rng = if serializedRng ~= nil
		then ProfileSanitizer.SanitizeRNGData(serializedRng, Config)
		else ProfileSanitizer.DefaultRNGData(Config)
	return payload
end

function ProfileSanitizer.EnsureCivDefaults(
	civ: any,
	fallbackWorldId: string,
	fallbackSavedAt: number,
	Config: any,
	generateGuid: () -> string
)
	if type(civ) ~= "table" then
		civ = {}
	end
	if type(civ.worldRunId) ~= "string" or civ.worldRunId == "" then
		civ.worldRunId = fallbackWorldId
	end
	if type(civ.civilizationRunId) ~= "string" or civ.civilizationRunId == "" then
		civ.civilizationRunId = "Civ_" .. generateGuid()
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

function ProfileSanitizer.MakeModeScopedDuelKey(duelRunId: string, gameMode: string?): string
	if type(gameMode) == "string" and gameMode ~= "" then
		return gameMode .. ":" .. duelRunId
	end
	return duelRunId
end

return ProfileSanitizer
