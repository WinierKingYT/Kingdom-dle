-- ReplicatedStorage/Shared/ProgressionConfigV05.luau
-- R4: Versioned, centralized V0.5 Keep progression, Merge tier (M0-M3), and Age-free content access table.
-- Pure data module: zero require() calls, zero mutable runtime state.
-- IMPORTANT (U01): All Keep caps, upgrade costs, build times, and Merge Gold fees below are PROVISIONAL
-- development/test values and MUST NOT be treated as final approved balance or enabled in production.

local ProgressionConfigV05 = {}

ProgressionConfigV05.CONFIG_VERSION = "V0.5-R4-PROVISIONAL-U01"
ProgressionConfigV05.PROVISIONAL_UNAPPROVED = true
ProgressionConfigV05.ENABLED_IN_PRODUCTION = false

-- Approved design constants (R01-03, R07-10, U03 #12)
ProgressionConfigV05.MAX_MERGE = 3 -- M0..M3 only; Merge 4 is explicitly forbidden
ProgressionConfigV05.MERGE_PROTECTION_SECONDS = 600 -- 10 minutes persistent timestamp (R07-10)
ProgressionConfigV05.POST_MERGE_STARTER_WORKERS = 2 -- Exact starter workers after Merge (R01-03)
ProgressionConfigV05.POST_MERGE_SOLDIERS = 0 -- Zero soldiers after Merge (R01-03)
ProgressionConfigV05.ASSIGNMENT_REFILL_PRIORITY = { "Food", "Wood", "Stone", "Iron", "OtherSaved" } -- U03 #12

-- Provisional U01 Merge Tiers (M0..M3)
ProgressionConfigV05.MERGE_TIERS = {
	[0] = {
		mergeLevel = 0,
		provisional = true,
		keepLevelCap = 5,
		unlockedClasses = { "Infantry" },
		ironAccess = false,
		constructionSlots = 1,
		plotMaxSize = 14,
		mergeCostGold = 0,
		requiredKeepLevel = 1,
		displayName = "Başlangıç Krallığı (M0)",
	},
	[1] = {
		mergeLevel = 1,
		provisional = true,
		keepLevelCap = 10,
		unlockedClasses = { "Infantry", "Cavalry" },
		ironAccess = true,
		constructionSlots = 1,
		plotMaxSize = 16,
		mergeCostGold = 10000, -- V0.4 example / U01 provisional
		requiredKeepLevel = 5, -- Must reach M0 Keep cap
		displayName = "1. Birleşme (M1 — Süvari & Demir)",
	},
	[2] = {
		mergeLevel = 2,
		provisional = true,
		keepLevelCap = 15,
		unlockedClasses = { "Infantry", "Cavalry", "Archer" },
		ironAccess = true,
		constructionSlots = 2,
		plotMaxSize = 18,
		mergeCostGold = 25000, -- U01 provisional
		requiredKeepLevel = 10, -- Must reach M1 Keep cap
		displayName = "2. Birleşme (M2 — Okçu & 2. İnşaat Slotu)",
	},
	[3] = {
		mergeLevel = 3,
		provisional = true,
		keepLevelCap = 20,
		unlockedClasses = { "Infantry", "Cavalry", "Archer", "Mage" },
		ironAccess = true,
		constructionSlots = 2,
		plotMaxSize = 20,
		mergeCostGold = 60000, -- U01 provisional
		requiredKeepLevel = 15, -- Must reach M2 Keep cap
		displayName = "3. Birleşme (M3 — Büyücü & Tam 20×20)",
	},
}

-- Provisional U01 Keep Level Curve (Lv.1..Lv.20, soft <=18% growth per level per R03-12)
local function buildKeepLevels()
	local levels = {}
	for lv = 1, 20 do
		local mult = math.pow(1.16, lv - 1)
		local plotSize = if lv >= 20
			then 20
			elseif lv >= 15 then 18
			elseif lv >= 10 then 16
			elseif lv >= 5 then 14
			else 12
		local cost: { [string]: number } = if lv == 1
			then { Wood = 0, Stone = 0, Food = 0, Gold = 0 }
			else {
				Wood = math.floor(120 * mult + 0.5),
				Stone = math.floor(90 * mult + 0.5),
				Food = math.floor(80 * mult + 0.5),
				Gold = math.floor(60 * mult + 0.5),
				Iron = if lv >= 6 then math.floor(25 * math.pow(1.15, lv - 6) + 0.5) else nil,
			}
		levels[lv] = {
			level = lv,
			provisional = true,
			cost = cost,
			baseWorkSeconds = if lv == 1 then 0 else math.floor(30 * math.pow(1.15, lv - 2) + 0.5),
			plotMaxSize = plotSize,
			buildingCountCapBase = 6 + (lv * 2),
			territoryCapBase = 1 + math.floor(lv / 4),
			specialBuildingCapBase = math.floor(lv / 5),
			maxBuildingLevel = lv,
			maxWallLevel = lv,
		}
	end
	return levels
end

ProgressionConfigV05.KEEP_LEVELS = buildKeepLevels()

-- Age-Free V0.5 Content Access Table (ZERO minAge fields; Merge + Keep + LegacyEntitlements only)
ProgressionConfigV05.CONTENT_ACCESS = {
	-- Soldier Classes (M0: Infantry, M1: Cavalry, M2: Archer, M3: Mage)
	Infantry = { category = "SoldierClass", minMerge = 0, minKeepLevel = 1 },
	Cavalry = { category = "SoldierClass", minMerge = 1, minKeepLevel = 1 },
	Archer = { category = "SoldierClass", minMerge = 2, minKeepLevel = 1 },
	Mage = { category = "SoldierClass", minMerge = 3, minKeepLevel = 1 },

	-- Resources (Iron unlocks at Merge 1 OR legacy Age 3 entitlement per U02 #2)
	Wood = { category = "Resource", minMerge = 0, minKeepLevel = 1 },
	Stone = { category = "Resource", minMerge = 0, minKeepLevel = 1 },
	Food = { category = "Resource", minMerge = 0, minKeepLevel = 1 },
	Gold = { category = "Resource", minMerge = 0, minKeepLevel = 1 },
	Iron = { category = "Resource", minMerge = 1, minKeepLevel = 1, allowLegacyIronEntitlement = true },

	-- Core Village & Military Buildings (all bounded by buildingLevel <= keepLevel)
	Keep = { category = "Building", minMerge = 0, minKeepLevel = 1, immutable = true },
	House = { category = "Building", minMerge = 0, minKeepLevel = 1, maxLevelRule = "KeepLevel" },
	Barracks = { category = "Building", minMerge = 0, minKeepLevel = 1, maxLevelRule = "KeepLevel" },
	Farm = { category = "Building", minMerge = 0, minKeepLevel = 1, maxLevelRule = "KeepLevel" },
	LumberYard = { category = "Building", minMerge = 0, minKeepLevel = 1, maxLevelRule = "KeepLevel" },
	Quarry = { category = "Building", minMerge = 0, minKeepLevel = 1, maxLevelRule = "KeepLevel" },
	Wall = { category = "Defense", minMerge = 0, minKeepLevel = 1, maxLevelRule = "KeepLevel" },
	Stable = { category = "Building", minMerge = 1, minKeepLevel = 1, maxLevelRule = "KeepLevel" },
	IronMine = { category = "Building", minMerge = 1, minKeepLevel = 1, allowLegacyIronEntitlement = true, maxLevelRule = "KeepLevel" },
	ArcheryRange = { category = "Building", minMerge = 2, minKeepLevel = 1, maxLevelRule = "KeepLevel" },
	ArcherTower = { category = "Defense", minMerge = 2, minKeepLevel = 1, maxLevelRule = "KeepLevel" },
	MageAcademy = { category = "Building", minMerge = 3, minKeepLevel = 1, maxLevelRule = "KeepLevel" },
	MageTower = { category = "Defense", minMerge = 3, minKeepLevel = 1, maxLevelRule = "KeepLevel" },

	-- Plot Expansion Tiers (Keep-gated per R02-01 / R02-08)
	PlotSize14 = { category = "PlotExpansion", minMerge = 0, minKeepLevel = 5 },
	PlotSize16 = { category = "PlotExpansion", minMerge = 1, minKeepLevel = 10 },
	PlotSize18 = { category = "PlotExpansion", minMerge = 2, minKeepLevel = 15 },
	PlotSize20 = { category = "PlotExpansion", minMerge = 3, minKeepLevel = 20 },

	-- Modes / Encounters (Age-free)
	Dungeon = { category = "Encounter", minMerge = 0, minKeepLevel = 1 },
	WorldBoss = { category = "Encounter", minMerge = 0, minKeepLevel = 3 },
	ArmyDuel = { category = "PvP", minMerge = 0, minKeepLevel = 1 },
	CollectionArena = { category = "PvP", minMerge = 0, minKeepLevel = 1 },
}

-- Task A Audit Map: Legacy V0.3/v7 Age dependencies vs V0.5 Target Replacement
ProgressionConfigV05.LEGACY_V7_AGE_DEPENDENCY_MAP = {
	{ legacySystem = "PlayerStateService (TryAdvanceAge / GetAge)", legacyRole = "Civilization Age 1..3 gate", v05Replacement = "Keep level (kingdom.keepLevel) + Merge (profile.mergeCount)", v7CompatStatus = "KeptInActiveV7Only" },
	{ legacySystem = "BuildingService / Config.BUILDINGS.minAge", legacyRole = "Building Age unlock", v05Replacement = "ProgressionResolver.EvaluateAccess (Merge + Keep)", v7CompatStatus = "KeptInActiveV7Only" },
	{ legacySystem = "MergeService.evaluateTier (req.minAge)", legacyRole = "Merge requires Age 2/3", v05Replacement = "KingdomMergeService.BuildMergePreview (keepLevel >= keepLevelCap)", v7CompatStatus = "KeptInActiveV7Only" },
	{ legacySystem = "ResourceService / TradeService / ProductionService (Age 3 Iron)", legacyRole = "Age 3 IronOre & IronSmelter", v05Replacement = "Merge 1 Iron OR legacyEntitlements.ironAccessFromAge3 (IronOre/Smelter removed)", v7CompatStatus = "KeptInActiveV7Only" },
	{ legacySystem = "SkillService / RNGService / EncounterService / DuelService (minAge)", legacyRole = "Age-based skill/banner/mode unlock", v05Replacement = "ProgressionResolver.EvaluateAccess (Merge + Keep; collectionStage 1-4 independent)", v7CompatStatus = "KeptInActiveV7Only" },
}

return ProgressionConfigV05
