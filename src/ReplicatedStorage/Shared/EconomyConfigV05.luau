-- ReplicatedStorage/Shared/EconomyConfigV05.luau
-- R5 (Tasks A, C, E, F, H): Versioned, provisional V0.5 Economy, Storage Capacity, Offline & Food Config.
-- Pure standalone module: zero require(), zero DataStore calls, never modifies active Schema v7 Config.
-- CRITICAL: U04/U06 numerical curves below are PROVISIONAL_UNAPPROVED = true and ENABLED_IN_PRODUCTION = false.

local EconomyConfigV05 = {}

EconomyConfigV05.CONFIG_VERSION = "V0.5-R5-PROVISIONAL-U04-U06"
EconomyConfigV05.PROVISIONAL_UNAPPROVED = true
EconomyConfigV05.ENABLED_IN_PRODUCTION = false

-- Task A: 6-Resource Economy Contract (5 normal in kingdom.resources + 1 permanent Shard in profile.shards)
EconomyConfigV05.NORMAL_RESOURCES = { "Wood", "Stone", "Food", "Gold", "Iron" }
EconomyConfigV05.PERMANENT_RESOURCES = { "Shard" }
EconomyConfigV05.ALL_RESOURCES = { "Wood", "Stone", "Food", "Gold", "Iron", "Shard" }
EconomyConfigV05.FORBIDDEN_V05_RESOURCES = {
	IronOre = true,
}

-- Central precision & rounding contract (Task A)
EconomyConfigV05.PRECISION = {
	storageRounding = "floor",
	spendRounding = "ceil",
	allowFractionalProductionCarry = true,
	maxSingleAmount = 1e12,
}

-- Provisional U04 capacity reduction policy: NEVER delete/clip existing valid high balance!
-- New normal production sees max(0, capacity - balance) = 0; spending remains allowed.
EconomyConfigV05.CAPACITY_REDUCTION_POLICY = "PreserveExistingBlockNewOverflow"

-- Provisional U04 per-resource storage capacity definitions (ALL 6 resources including Gold & Shard)
EconomyConfigV05.STORAGE_CAPS = {
	Wood = {
		buildingId = "WoodStorage",
		base = 600,
		perKeepLevel = 200,
		buildingBase = 400,
		buildingGrowth = 1.18,
		skillId = "WoodStorageCap",
		skillPctPerLevel = 0.10,
		provisional = true,
	},
	Stone = {
		buildingId = "StoneStorage",
		base = 600,
		perKeepLevel = 200,
		buildingBase = 400,
		buildingGrowth = 1.18,
		skillId = "StoneStorageCap",
		skillPctPerLevel = 0.10,
		provisional = true,
	},
	Food = {
		buildingId = "FoodStorage",
		base = 600,
		perKeepLevel = 200,
		buildingBase = 400,
		buildingGrowth = 1.18,
		skillId = "FoodStorageCap",
		skillPctPerLevel = 0.10,
		provisional = true,
	},
	Gold = {
		buildingId = "GoldVault",
		base = 2000,
		perKeepLevel = 2000,
		buildingBase = 3000,
		buildingGrowth = 1.19,
		skillId = "GoldStorageCap",
		skillPctPerLevel = 0.10,
		provisional = true,
	},
	Iron = {
		buildingId = "IronVault",
		base = 300,
		perKeepLevel = 100,
		buildingBase = 250,
		buildingGrowth = 1.18,
		skillId = "IronStorageCap",
		skillPctPerLevel = 0.10,
		provisional = true,
	},
	Shard = {
		buildingId = nil, -- Profile-scoped permanent resource (no village building required)
		base = 500,
		perMerge = 500,
		perKeepLevel = 50,
		skillId = "ShardStorageCap",
		skillFlatPerLevel = 100,
		provisional = true,
	},
}

-- Provisional U04 storage building upgrade cost curve (strictly below lv-1 accessible capacity -> zero softlock)
function EconomyConfigV05.GetStorageUpgradeCost(targetLevel: number): { [string]: number }
	local lv = math.max(1, math.floor(tonumber(targetLevel) or 1))
	local mult = math.pow(1.15, lv - 1)
	return {
		Wood = math.floor(80 * mult),
		Stone = math.floor(60 * mult),
		Gold = math.floor(40 * mult),
	}
end

-- Task E: V0.5 Offline Production Rules (R03-02..05, R10-05..06, U06 provisional)
EconomyConfigV05.OFFLINE = {
	BASE_CAP_SECONDS = 4 * 3600, -- 4 hours (approved R03-03)
	MAX_CAP_SECONDS = 8 * 3600, -- 8 hours with Skill Tree (approved R03-03)
	SKILL_CAP_ID = "OfflineCap",
	SKILL_CAP_STEP_SECONDS = 3600, -- +1h per level (up to +4h)

	BASE_EFFICIENCY = 0.50, -- 50% base (approved R03-04)
	MAX_EFFICIENCY = 0.75, -- 75% with Skill Tree (approved R03-04)
	SKILL_EFFICIENCY_ID = "OfflineEfficiency",
	SKILL_EFFICIENCY_STEP = 0.05, -- +5% per level (up to +25%)

	ELIGIBLE_RESOURCES = {
		Wood = true,
		Stone = true,
		Food = true,
		Gold = true,
		Iron = true,
	},
	ALLOWED_BONUS_CATEGORIES = {
		VillageBuilding = true,
		SkillTree = true,
		KeepRace = true,
		EconomicGamePass = true,
	},
	EXCLUDED_BONUS_CATEGORIES = {
		TimedPotion = true,
		ExternalCamp = true,
		ExternalTerritory = true,
		AncientCitadel = true,
		KingPositionalAura = true,
	},
	-- Provisional U06 deterministic threshold policy when Food starts at 0
	FOOD_THRESHOLD_POLICY = "PiecewiseDeterministicSegment",
	MIN_ACCOUNTABLE_SECONDS = 1,
}

-- Task F: Food Speed Penalty Rules (R03-06, DEFERRED_FEATURES rejected army upkeep)
EconomyConfigV05.FOOD = {
	NORMAL_SPEED_MULT = 1.00,
	ZERO_SPEED_MULT = 0.75,
	EXEMPT_RESOURCE = "Food",
	ARMY_FOOD_UPKEEP_ENABLED = false,
	SINGLE_APPLICATION_TAG = "FoodPenaltyApplied",
}

-- Provisional Task H simulation reference rates (development/testing only, NOT final balance)
EconomyConfigV05.SIMULATION_BASE_RATES_PER_MIN = {
	Food = 18,
	Wood = 16,
	Stone = 14,
	Gold = 12,
	Iron = 8,
}

EconomyConfigV05.SIMULATION_SHARD_COSTS = {
	unlock = 100,
	stage2 = 150,
	stage3 = 300,
	stage4 = 600,
}

return EconomyConfigV05
