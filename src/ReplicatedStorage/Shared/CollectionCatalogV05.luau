-- ReplicatedStorage/Shared/CollectionCatalogV05.luau
-- R8 (A20–A22): Versioned V0.5 6-Rarity, 6-Category, 4-Stage Collection & Race Catalog.
-- Pure standalone module: zero require(), zero DataStore calls, never modifies active Schema v7 ContentCatalog.
-- CRITICAL: U09/U10 numerical curves below are PROVISIONAL_UNAPPROVED = true and ENABLED_IN_PRODUCTION = false.

local CollectionCatalogV05 = {}

CollectionCatalogV05.CONFIG_VERSION = "V0.5-R8-PROVISIONAL-U09-U10"
CollectionCatalogV05.PROVISIONAL_UNAPPROVED = true
CollectionCatalogV05.ENABLED_IN_PRODUCTION = false

CollectionCatalogV05.RARITIES = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic" }
CollectionCatalogV05.CATEGORIES = { "Race", "King", "Worker", "Soldier", "BuildingVariant", "Equipment" }

-- U10: Special production building ownership is strictly separate from collection variant ownership
CollectionCatalogV05.SPECIAL_BUILDING_SEPARATE_OWNERSHIP = true

-- Four-stage progression curve applied ONLY to variant's maximum extra bonus (R04-11, provisional U09)
CollectionCatalogV05.MAX_STAGE = 4
CollectionCatalogV05.STAGE_BONUS_CURVE = {
	[1] = 0.25,
	[2] = 0.50,
	[3] = 0.75,
	[4] = 1.00,
}

-- Approved R04-12 race bonus ceiling reference (Mythic provides specialization, NEVER uncontrolled power above caps!)
CollectionCatalogV05.MAX_RACE_ECONOMY_BONUS = 0.30
CollectionCatalogV05.MAX_RACE_COMBAT_BONUS = 0.20

-- Approved U02 #7 Keep -> Race migration mapping (legacy Keep bonuses merged into Race -> zero double-application!)
CollectionCatalogV05.KEEP_TO_RACE_MIGRATION = {
	Standard = "Race_Human",
	Economy = "Race_Dwarf",
	Military = "Race_Orc",
}
CollectionCatalogV05.KEEP_LEGACY_BONUSES_MERGED_INTO_RACE = true

-- Versioned catalog items across all 6 categories & 6 rarities (ZERO legacy minAge fields!)
CollectionCatalogV05.ITEMS = {
	-- RACES (Keep variants unified into Race)
	Race_Human = {
		itemId = "Race_Human",
		category = "Race",
		rarity = "Common",
		minMerge = 0,
		isStarter = true,
		maxBonuses = { productionRate = 0.10, constructionSpeed = 0.10 },
		shardUnlockCost = 0,
		shardUpgradeCosts = { [2] = 60, [3] = 120, [4] = 240 },
		duplicateShardValue = 25,
		visualRef = "RaceModel_Human",
	},
	Race_Dwarf = {
		itemId = "Race_Dwarf",
		category = "Race",
		rarity = "Rare",
		minMerge = 0,
		maxBonuses = { productionRate = 0.28, storageCapacity = 0.20 },
		shardUnlockCost = 120,
		shardUpgradeCosts = { [2] = 100, [3] = 200, [4] = 350 },
		duplicateShardValue = 50,
		visualRef = "RaceModel_Dwarf",
	},
	Race_Orc = {
		itemId = "Race_Orc",
		category = "Race",
		rarity = "Rare",
		minMerge = 0,
		maxBonuses = { soldierDamage = 0.18, soldierHp = 0.16 },
		shardUnlockCost = 120,
		shardUpgradeCosts = { [2] = 100, [3] = 200, [4] = 350 },
		duplicateShardValue = 50,
		visualRef = "RaceModel_Orc",
	},
	Race_HighElf = {
		itemId = "Race_HighElf",
		category = "Race",
		rarity = "Mythic",
		minMerge = 2,
		specialization = "RangedAndArcanePrecision",
		maxBonuses = { productionRate = 0.25, soldierDamage = 0.20, attackSpeed = 0.15 }, -- strictly <= 30% eco / 20% combat cap!
		shardUnlockCost = 400,
		shardUpgradeCosts = { [2] = 200, [3] = 350, [4] = 550 },
		duplicateShardValue = 120,
		visualRef = "RaceModel_HighElf",
	},

	-- KINGS (independent of Race)
	King_Starter = {
		itemId = "King_Starter",
		category = "King",
		rarity = "Common",
		minMerge = 0,
		isStarter = true,
		maxBonuses = { kingDamage = 0.10, auraDamage = 0.08 },
		shardUnlockCost = 0,
		shardUpgradeCosts = { [2] = 50, [3] = 100, [4] = 200 },
		duplicateShardValue = 20,
		visualRef = "KingModel_Starter",
	},
	King_Mythic_Aurelius = {
		itemId = "King_Mythic_Aurelius",
		category = "King",
		rarity = "Mythic",
		minMerge = 1,
		specialization = "AuraTactician",
		maxBonuses = { kingDamage = 0.20, auraDamage = 0.15, xpGain = 0.15 },
		shardUnlockCost = 350,
		shardUpgradeCosts = { [2] = 180, [3] = 320, [4] = 500 },
		duplicateShardValue = 110,
		visualRef = "KingModel_Aurelius",
	},

	-- WORKERS
	StandardWorker = {
		itemId = "StandardWorker",
		category = "Worker",
		rarity = "Common",
		minMerge = 0,
		isStarter = true,
		maxBonuses = { gatherSpeed = 0.10 },
		shardUnlockCost = 0,
		shardUpgradeCosts = { [2] = 40, [3] = 80, [4] = 160 },
		duplicateShardValue = 15,
		visualRef = "WorkerModel_Standard",
	},
	Worker_Epic_Mason = {
		itemId = "Worker_Epic_Mason",
		category = "Worker",
		rarity = "Epic",
		minMerge = 1,
		maxBonuses = { constructionSpeed = 0.24, carryCapacity = 0.20 },
		shardUnlockCost = 180,
		shardUpgradeCosts = { [2] = 120, [3] = 220, [4] = 360 },
		duplicateShardValue = 65,
		visualRef = "WorkerModel_Mason",
	},

	-- SOLDIERS
	StandardInfantry = {
		itemId = "StandardInfantry",
		category = "Soldier",
		unitClass = "Infantry",
		rarity = "Common",
		minMerge = 0,
		isStarter = true,
		maxBonuses = { soldierHp = 0.10, soldierDamage = 0.08 },
		shardUnlockCost = 0,
		shardUpgradeCosts = { [2] = 40, [3] = 80, [4] = 160 },
		duplicateShardValue = 15,
		visualRef = "SoldierModel_Infantry",
	},
	Infantry_Legendary_Paladin = {
		itemId = "Infantry_Legendary_Paladin",
		category = "Soldier",
		unitClass = "Infantry",
		rarity = "Legendary",
		minMerge = 0,
		maxBonuses = { soldierHp = 0.24, soldierDefense = 0.20, soldierDamage = 0.16 },
		shardUnlockCost = 260,
		shardUpgradeCosts = { [2] = 150, [3] = 260, [4] = 420 },
		duplicateShardValue = 85,
		visualRef = "SoldierModel_Paladin",
	},
	StandardCavalry = {
		itemId = "StandardCavalry",
		category = "Soldier",
		unitClass = "Cavalry",
		rarity = "Uncommon",
		minMerge = 1,
		isStarter = true,
		maxBonuses = { moveSpeed = 0.12, soldierDamage = 0.10 },
		shardUnlockCost = 0,
		shardUpgradeCosts = { [2] = 50, [3] = 100, [4] = 200 },
		duplicateShardValue = 20,
		visualRef = "SoldierModel_Cavalry",
	},
	StandardArcher = {
		itemId = "StandardArcher",
		category = "Soldier",
		unitClass = "Archer",
		rarity = "Uncommon",
		minMerge = 2,
		isStarter = true,
		maxBonuses = { attackSpeed = 0.12, soldierDamage = 0.10 },
		shardUnlockCost = 0,
		shardUpgradeCosts = { [2] = 50, [3] = 100, [4] = 200 },
		duplicateShardValue = 20,
		visualRef = "SoldierModel_Archer",
	},
	StandardMage = {
		itemId = "StandardMage",
		category = "Soldier",
		unitClass = "Mage",
		rarity = "Rare",
		minMerge = 3,
		isStarter = true,
		maxBonuses = { soldierDamage = 0.16 },
		shardUnlockCost = 0,
		shardUpgradeCosts = { [2] = 70, [3] = 140, [4] = 260 },
		duplicateShardValue = 30,
		visualRef = "SoldierModel_Mage",
	},

	-- BUILDING VARIANTS (strictly separate from Special Production Buildings per U10!)
	Building_RoyalGranary = {
		itemId = "Building_RoyalGranary",
		category = "BuildingVariant",
		rarity = "Epic",
		minMerge = 0,
		maxBonuses = { storageCapacity = 0.16 },
		shardUnlockCost = 160,
		shardUpgradeCosts = { [2] = 100, [3] = 180, [4] = 300 },
		duplicateShardValue = 55,
		visualRef = "BuildingModel_RoyalGranary",
	},

	-- EQUIPMENT (4-stage progression only; no separate enchant/gem system per DEFERRED_FEATURES)
	Equip_IronSword = {
		itemId = "Equip_IronSword",
		category = "Equipment",
		slot = "Weapon",
		rarity = "Uncommon",
		minMerge = 0,
		maxBonuses = { kingDamage = 0.16, soldierDamage = 0.08 },
		shardUnlockCost = 80,
		shardUpgradeCosts = { [2] = 60, [3] = 120, [4] = 220 },
		duplicateShardValue = 30,
		visualRef = "EquipModel_IronSword",
	},
	Equip_MythicCrown = {
		itemId = "Equip_MythicCrown",
		category = "Equipment",
		slot = "Armor",
		rarity = "Mythic",
		minMerge = 1,
		specialization = "RoyalProsperity",
		maxBonuses = { luck = 0.12, productionRate = 0.12 },
		shardUnlockCost = 320,
		shardUpgradeCosts = { [2] = 160, [3] = 280, [4] = 460 },
		duplicateShardValue = 100,
		visualRef = "EquipModel_MythicCrown",
	},
}

-- Versioned Collection Sets (one-time claim, survives Merge & catalog expansion!)
CollectionCatalogV05.COLLECTION_SETS = {
	Set_FoundingRaces = {
		setId = "Set_FoundingRaces",
		version = 1,
		requiredItemIds = { "Race_Human", "Race_Dwarf", "Race_Orc" },
		cosmeticRewardId = "Title_FoundingSovereign",
		permanentBonus = { productionRate = 0.05 },
	},
	Set_VanguardCore = {
		setId = "Set_VanguardCore",
		version = 1,
		requiredItemIds = { "StandardInfantry", "Infantry_Legendary_Paladin" },
		cosmeticRewardId = "Banner_Vanguard",
		permanentBonus = { soldierHp = 0.05 },
	},
}

return CollectionCatalogV05
