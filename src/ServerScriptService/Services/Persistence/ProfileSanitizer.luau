-- ServerScriptService/Services/Persistence/ProfileSanitizer.luau
-- R2.3-B: Pure profile defaults, sanitization, dedup rings, deepCopy, and payload normalization helpers.
-- Preserves exact Schema v7 defaults & quirks verbatim (F10 default collection scope kept untouched until R3.0).
-- Zero DataStore calls, zero mutable state, never requires PlayerStateService.

local ProfileSanitizer = {}

ProfileSanitizer.MAX_RECENT_TRANSITION_IDS = 12
ProfileSanitizer.MAX_RECENT_REWARD_IDS = 32
ProfileSanitizer.MAX_RECENT_DUEL_IDS = 32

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
			if type(k) == "string" and k ~= "" and ts and ts == ts and ts > 0 then
				out[k] = math.floor(ts)
			end
		end
	end
	return out
end

function ProfileSanitizer.SanitizeDuelStats(raw: any): { wins: number, losses: number, draws: number }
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

function ProfileSanitizer.SanitizeArenaStats(raw: any): { arenaWins: number, arenaLosses: number, arenaDraws: number, arenaMatchesPlayed: number }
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

function ProfileSanitizer.DefaultRNGData()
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

function ProfileSanitizer.EnsureProfileDefaults(prof: any, Config: any)
	if type(prof) ~= "table" then
		prof = {}
	end
	local maxLv = (Config.PLAYER_LEVEL and Config.PLAYER_LEVEL.MAX_LEVEL) or 50
	prof.mergeCount = math.max(0, math.floor(tonumber(prof.mergeCount) or 0))
	prof.playerLevel = math.clamp(math.floor(tonumber(prof.playerLevel) or 1), 1, maxLv)
	prof.playerXP = if prof.playerLevel >= maxLv then 0 else math.max(0, math.floor(tonumber(prof.playerXP) or 0))
	prof.highestTowerFloor = math.max(0, math.floor(tonumber(prof.highestTowerFloor) or 0))
	prof.encounterFirstClears = ProfileSanitizer.SanitizeFirstClears(prof.encounterFirstClears)
	prof.recentRewardIds = ProfileSanitizer.NormalizeRecentRewardIds(prof.recentRewardIds)
	prof.recentDuelIds = ProfileSanitizer.NormalizeRecentDuelIds(prof.recentDuelIds)
	prof.encounterCooldowns = ProfileSanitizer.SanitizeEncounterCooldowns(prof.encounterCooldowns)
	prof.duelStats = ProfileSanitizer.SanitizeDuelStats(prof.duelStats)
	prof.arenaStats = ProfileSanitizer.SanitizeArenaStats(prof.arenaStats)
	if type(prof.permanentUnlocks) ~= "table" then
		prof.permanentUnlocks = {}
	end
	if type(prof.rng) ~= "table" then
		prof.rng = ProfileSanitizer.DefaultRNGData()
	else
		-- Preserves exact v0.3/F10 collection normalization scope verbatim (R3.0 handles F10)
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

function ProfileSanitizer.BuildPersistentProfilePayload(prof: any?, serializedRng: any?)
	local src = prof or {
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
		mergeCount = src.mergeCount,
		playerLevel = src.playerLevel,
		playerXP = src.playerXP or 0,
		highestTowerFloor = src.highestTowerFloor or 0,
		encounterFirstClears = ProfileSanitizer.SanitizeFirstClears(src.encounterFirstClears),
		recentRewardIds = ProfileSanitizer.NormalizeRecentRewardIds(src.recentRewardIds),
		recentDuelIds = ProfileSanitizer.NormalizeRecentDuelIds(src.recentDuelIds),
		encounterCooldowns = ProfileSanitizer.SanitizeEncounterCooldowns(src.encounterCooldowns),
		duelStats = ProfileSanitizer.SanitizeDuelStats(src.duelStats),
		arenaStats = ProfileSanitizer.SanitizeArenaStats(src.arenaStats),
		rng = serializedRng or ProfileSanitizer.DefaultRNGData(),
		permanentUnlocks = ProfileSanitizer.DeepCopy(src.permanentUnlocks),
	}
end

return ProfileSanitizer
