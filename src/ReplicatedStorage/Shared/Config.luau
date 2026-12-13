-- ReplicatedStorage/Shared/Config.luau
-- Shared configuration for world, plots, grid, camera, buildings, workers, resources, and ages (S4)

local ContentCatalog = require(script.Parent:WaitForChild("ContentCatalog"))

local Config = {}

Config.GRID_SIZE = 12
Config.CELL_SIZE = 6
Config.PLOT_SIZE = Config.GRID_SIZE * Config.CELL_SIZE

local OFFSET = 58
Config.PLOT_ORIGINS = {
	Vector3.new(-OFFSET, 0, -OFFSET),
	Vector3.new(OFFSET, 0, -OFFSET),
	Vector3.new(-OFFSET, 0, OFFSET),
	Vector3.new(OFFSET, 0, OFFSET),
}

Config.WORLD_BOUNDS = {
	MinX = -180,
	MaxX = 180,
	MinZ = -180,
	MaxZ = 180,
}

Config.CAMERA = {
	FOV = 26,
	YAW_DEG = 45,
	PITCH_DEG = 45,
	DEFAULT_DISTANCE = 200,
	MIN_DISTANCE = 100,
	MAX_DISTANCE = 340,
	ZOOM_STEP = 18,
	PAN_SPEED = 95,
	SMOOTHNESS = 12,
	PAN_BOUNDS = Config.WORLD_BOUNDS,
}

-- G7.0 Data-Driven Resource Catalog (all new resources belong to ActiveCivilization; offline Gold/depletable/processed OFF)
Config.RESOURCES = {
	Wood = {
		ResourceId = "Wood",
		DisplayName = "Odun",
		Category = "Raw",
		Gatherable = true,
		Tradeable = true,
		UnlockRequirements = { minAge = 1 },
		StartingAmount = 60,
		OfflinePolicy = "DepletableDisabled",
		order = 1,
	},
	Stone = {
		ResourceId = "Stone",
		DisplayName = "Taş",
		Category = "Raw",
		Gatherable = true,
		Tradeable = true,
		UnlockRequirements = { minAge = 1 },
		StartingAmount = 20,
		OfflinePolicy = "DepletableDisabled",
		order = 2,
	},
	Food = {
		ResourceId = "Food",
		DisplayName = "Gıda",
		Category = "Raw",
		Gatherable = true,
		Tradeable = true,
		UnlockRequirements = { minAge = 1 },
		StartingAmount = 40,
		OfflinePolicy = "NonDepletableAllowed",
		order = 3,
	},
	Gold = {
		ResourceId = "Gold",
		DisplayName = "Altın",
		Category = "Currency",
		Gatherable = false,
		Tradeable = false,
		UnlockRequirements = { minAge = 1 },
		StartingAmount = 0,
		OfflinePolicy = "Disabled",
		order = 4,
	},
	IronOre = {
		ResourceId = "IronOre",
		DisplayName = "Demir Cevheri",
		Category = "Raw",
		Gatherable = true,
		Tradeable = true,
		UnlockRequirements = { minAge = 3 },
		StartingAmount = 0,
		OfflinePolicy = "DepletableDisabled",
		order = 5,
		provisional = true,
	},
	Iron = {
		ResourceId = "Iron",
		DisplayName = "Demir",
		Category = "Processed",
		Gatherable = false,
		Tradeable = true,
		UnlockRequirements = { minAge = 3 },
		StartingAmount = 0,
		OfflinePolicy = "Disabled",
		order = 6,
		provisional = true,
	},
}

Config.CURRENCIES = { "Wood", "Stone", "Food", "Gold", "IronOre", "Iron" }

Config.STARTING_RESOURCES = {
	Wood = 60,
	Stone = 20,
	Food = 40,
	Gold = 0,
	IronOre = 0,
	Iron = 0,
}

Config.PASSIVE_INCOME = {
	TICK_INTERVAL = 1.0, -- Centralized server economy tick interval (seconds)
}

-- G7.1 NPC Trade Center Fixed Bundle Rates (all values provisional; buyGold = 2x sellGold -> zero infinite Gold arbitrage)
Config.TRADE = {
	BUNDLE_SIZE = 10,
	MAX_BUNDLES_PER_TX = 20,
	RATES = {
		Wood = { resourceId = "Wood", displayName = "Odun", sellGold = 4, buyGold = 8, minAge = 2, order = 1 },
		Stone = { resourceId = "Stone", displayName = "Taş", sellGold = 5, buyGold = 10, minAge = 2, order = 2 },
		Food = { resourceId = "Food", displayName = "Gıda", sellGold = 3, buyGold = 6, minAge = 2, order = 3 },
		IronOre = { resourceId = "IronOre", displayName = "Demir Cevheri", sellGold = 8, buyGold = 16, minAge = 3, order = 4 },
		Iron = { resourceId = "Iron", displayName = "Demir", sellGold = 20, buyGold = 40, minAge = 3, order = 5 },
	},
	provisional = true,
}

Config.BUILDINGS = {
	Keep = {
		id = "Keep",
		name = "Ana Kale",
		sizeX = 2,
		sizeZ = 2,
		populationBonus = 2,
		cost = { Wood = 0, Stone = 0, Food = 0 },
		buildable = false,
	},
	House = {
		id = "House",
		name = "Ev",
		sizeX = 1,
		sizeZ = 1,
		populationBonus = 2,
		cost = { Wood = 40, Stone = 10, Food = 0 },
		upgradeCost = { Wood = 60, Stone = 25, Food = 0 },
		upgradeCosts = {
			[2] = { Wood = 60, Stone = 25, Food = 0 },
			[3] = { Wood = 100, Stone = 50, Food = 0 },
		},
		maxLevel = 3,
		maxCount = 3, -- P1 starting building limit (expanded by HouseCapacity skill)
		passiveIncome = {
			currency = "Gold",
			requiresSkill = "Taxation",
			villageOnly = true,
			ratesPerMinByLevel = { [1] = 5, [2] = 10, [3] = 15 }, -- P2 provisional rates
		},
		buildable = true,
	},
	Barracks = {
		id = "Barracks",
		name = "Kışla",
		sizeX = 1,
		sizeZ = 1,
		populationBonus = 0,
		armyCapacityBonus = 5,
		cost = { Wood = 50, Stone = 30, Food = 0 },
		maxCount = 1, -- P1 starting building limit
		buildable = true,
	},
	-- M1 Merge 1 Military Building (provisional balance values)
	Stable = {
		id = "Stable",
		name = "Ahır",
		sizeX = 2,
		sizeZ = 2,
		populationBonus = 0,
		armyCapacityBonus = 3,
		cost = { Wood = 100, Stone = 60, Food = 0, Gold = 0 },
		maxCount = 1,
		unlockRequirements = { minMerge = 1 },
		buildable = true,
	},
	-- M2.1 Merge 2 Military Building (provisional balance values)
	ArcheryRange = {
		id = "ArcheryRange",
		name = "Okçu Eğitim Merkezi",
		sizeX = 2,
		sizeZ = 2,
		populationBonus = 0,
		armyCapacityBonus = 4,
		cost = { Wood = 120, Stone = 80, Food = 0, Gold = 0 },
		maxCount = 1,
		unlockRequirements = { minMerge = 2 },
		buildable = true,
		provisional = true,
	},
	-- M3.1 Merge 3 Military Building (provisional balance values)
	MageAcademy = {
		id = "MageAcademy",
		name = "Büyücü Akademisi",
		sizeX = 2,
		sizeZ = 2,
		populationBonus = 0,
		armyCapacityBonus = 3,
		cost = { Wood = 180, Stone = 120, Food = 0, Gold = 100 },
		maxCount = 1,
		unlockRequirements = { minMerge = 3 },
		buildable = true,
		provisional = true,
	},
	-- G7.1 Trade Center (NPC buy/sell access, Age 2, Merge 0, provisional)
	Market = {
		id = "Market",
		name = "Ticaret Merkezi",
		sizeX = 2,
		sizeZ = 2,
		populationBonus = 0,
		cost = { Wood = 100, Stone = 60, Food = 0, Gold = 0 },
		maxCount = 1,
		unlockRequirements = { minAge = 2, minMerge = 0 },
		buildable = true,
		provisional = true,
	},
	-- G7.2 Iron Smelter (Age 3 village production building, provisional)
	IronSmelter = {
		id = "IronSmelter",
		name = "Demir Eritme Tesisi",
		structureCategory = "ProductionBuilding",
		sizeX = 2,
		sizeZ = 2,
		populationBonus = 0,
		cost = { Wood = 120, Stone = 100, Food = 0, Gold = 50 },
		maxCount = 2, -- Expanded by SmelterCapacity technology (2 -> 3 -> 4)
		unlockRequirements = { minAge = 3 },
		defaultRecipeId = "SmeltIron",
		buildable = true,
		provisional = true,
	},
	-- W3 Production Camps (provisional balance values)
	LumberCamp = {
		id = "LumberCamp",
		name = "Oduncu Kampı",
		structureCategory = "ProductionCamp",
		sizeX = 2,
		sizeZ = 2,
		populationBonus = 0,
		worldPlacement = true,
		allowedRegions = { SharedForest = true },
		resourceType = "Wood",
		cost = { Wood = 40, Stone = 15, Food = 0 },
		maxCount = 1,
		workerCapacity = 3,
		guardCapacity = 5, -- W4 provisional guard cap
		searchRadius = 30,
		navigationBlocking = true,
		maxLevel = 1,
		buildable = true,
	},
	MiningCamp = {
		id = "MiningCamp",
		name = "Madenci Kampı",
		structureCategory = "ProductionCamp",
		sizeX = 2,
		sizeZ = 2,
		populationBonus = 0,
		worldPlacement = true,
		allowedRegions = { SharedQuarry = true },
		resourceType = "Stone",
		cost = { Wood = 50, Stone = 20, Food = 0 },
		maxCount = 1,
		workerCapacity = 3,
		guardCapacity = 5, -- W4 provisional guard cap
		searchRadius = 30,
		navigationBlocking = true,
		maxLevel = 1,
		buildable = true,
	},
	-- G7.2 Iron Mining Camp (Age 3 open-world production camp, provisional)
	IronMiningCamp = {
		id = "IronMiningCamp",
		name = "Demir Madeni Kampı",
		structureCategory = "ProductionCamp",
		sizeX = 2,
		sizeZ = 2,
		populationBonus = 0,
		worldPlacement = true,
		allowedRegions = { IronMine = true },
		resourceType = "IronOre",
		cost = { Wood = 100, Stone = 80, Food = 0, Gold = 40 },
		maxCount = 1,
		workerCapacity = 3,
		guardCapacity = 5,
		searchRadius = 30,
		navigationBlocking = true,
		maxLevel = 1,
		unlockRequirements = { minAge = 3 },
		buildable = true,
		provisional = true,
	},
	-- W5 / M2.1 Defense Structure (real Merge 2 server unlock; provisional values)
	ArcherTower = {
		id = "ArcherTower",
		name = "Okçu Kulesi",
		structureCategory = "DefenseStructure",
		sizeX = 1,
		sizeZ = 1,
		populationBonus = 0,
		worldPlacement = true,
		allowedRegions = { SharedForest = true, SharedQuarry = true },
		cost = { Wood = 80, Stone = 60, Food = 0, Gold = 0 },
		maxCount = 2,
		maxLevel = 1,
		towerDamage = 12,
		towerAttackInterval = 1.5,
		towerRange = 24,
		maxDistanceFromOwnCamp = 42, -- Covers own camp & approach corridor in same region
		unlockRequirements = { minMerge = 2 },
		navigationBlocking = true,
		buildable = true,
		provisional = true,
	},
	-- M3.1 Merge 3 AoE Magic Defense Structure (provisional balance values)
	MageTower = {
		id = "MageTower",
		name = "Büyü Kulesi",
		structureCategory = "DefenseStructure",
		sizeX = 1,
		sizeZ = 1,
		populationBonus = 0,
		worldPlacement = true,
		allowedRegions = { SharedForest = true, SharedQuarry = true },
		cost = { Wood = 150, Stone = 120, Food = 0, Gold = 80 },
		maxCount = 2,
		maxLevel = 1,
		towerDamage = 18,
		towerAttackInterval = 2.5,
		towerRange = 22,
		splashRadius = 6,
		maxTargets = 4,
		secondaryDamageMultiplier = 0.60,
		maxDistanceFromOwnCamp = 42,
		unlockRequirements = { minMerge = 3 },
		navigationBlocking = true,
		buildable = true,
		provisional = true,
	},
}

-- Server-side prototype access policy (production bypass strictly OFF — M1 Section 13 & 23)
Config.PROTOTYPE_ACCESS = {
	ALLOW_ARCHER_TOWER = false,
	STUDIO_TEST_UNLOCK_BYPASS = false, -- Studio-only isolated regression helper; ignored outside RunService:IsStudio()
}

-- W6 / M1 / G6.4 / G8.2 World Session, Merge, Encounter & PvP Prod Policy (all disabled in production until live verification & approval)
Config.WORLD_SESSION = {
	ALLOW_NEW_WORLD_IN_PROD = false,
	ALLOW_MERGE_IN_PROD = false,
	ALLOW_ENCOUNTERS_IN_PROD = false, -- G6.4 explicit server-side Encounter production gate
	ALLOW_PVP_IN_PROD = false, -- G8.2 explicit server-side PvP Duel production gate
	ALLOW_RNG_ARENA_IN_PROD = false, -- G9.4 explicit server-side Collection-Based RNG Arena production gate
	ALLOW_WORLD_BOSSES_IN_PROD = false, -- G8.3 explicit server-side World Boss production gate
	MAP_DEFINITION_ID = "DefaultKingdoms",
	MAP_VERSION = 1,
}

-- G8.2 Consensual Isolated Army Duel Configuration (non-overlapping arena slots at Z = 200; all values provisional)
Config.DUEL = {
	MAX_ARENA_SLOTS = 4,
	ARENA_BASE_X = 480,
	ARENA_SLOT_SPACING_X = 120,
	ARENA_BASE_Z = 200, -- Separated by 148+ studs from EncounterArenas (Z=0) and completely outside open world [-180, 180]
	ARENA_HALF_SIZE = 26,
	ARENA_WALL_OFFSET = 28,
	MIN_SOLDIERS = 1,
	MAX_SOLDIERS = 8,
	DURATION_LIMIT = 180, -- Provisional 180s match timer
	PREP_TIMEOUT = 45, -- Provisional 45s army selection timeout
	TICK_INTERVAL = 0.1,
	DEFAULT_MODE = "ArmyDuel",
	MODES = {
		ArmyDuel = {
			id = "ArmyDuel",
			displayName = "Ordu Düellosu",
			minSoldiers = 1,
			maxSoldiers = 8,
			maxBudget = nil,
			requiresRealArmy = true,
			usesCollectionBudget = false,
			normalizedStats = false,
			minAge = 1,
			minMerge = 0,
			provisional = true,
		},
		CollectionArena = {
			id = "CollectionArena",
			displayName = "RNG Koleksiyon Arenası",
			minSoldiers = 1,
			maxSoldiers = 8,
			maxBudget = 100,
			requiresRealArmy = false,
			usesCollectionBudget = true,
			normalizedStats = true,
			minAge = 1,
			minMerge = 0,
			provisional = true,
		},
	},
	ARENA_BUDGET = {
		MAX_POINTS = 100,
		BASE_CLASS_POINTS = {
			Infantry = 10,
			Archer = 10,
			Cavalry = 14,
			Mage = 12,
		},
		RARITY_MULTIPLIERS = {
			Common = 1.00,
			Uncommon = 1.10,
			Rare = 1.20,
			Epic = 1.35,
			Legendary = 1.50,
		},
		provisional = true,
	},
	provisional = true,
}

-- G8.3 Shared Open-World Bosses (south center corridor; zero overlap with plots, roads, territories, resources & arenas; all values provisional)
Config.WORLD_BOSSES = {
	StoneGolem = {
		id = "StoneGolem",
		displayName = "Taş Golem (Dünya Bossu)",
		maxHp = 2500,
		damage = 18,
		attackInterval = 2.5,
		range = 7.5,
		aggroRange = 22,
		leashRange = 26,
		moveSpeed = 7.5,
		respawnTime = 600, -- Provisional 600s respawn
		spawnPos = Vector3.new(0, 0.5, 144), -- South center corridor (Z: 118..170 within [-180, 180]; 24+ studs clear of plots/roads)
		bossAbilities = { "GolemQuake" },
		aoeRadius = 8.0,
		aoeDamage = 25,
		aoeTelegraphDuration = 1.5,
		aoeCooldown = 10.0,
		resetIdleTimeout = 20.0, -- Documented reset policy: 20s out-of-combat -> heal to full & clear contribution ledger
		minContributionRatio = 0.05, -- Minimum 5% of total valid damage required to qualify for rewards
		rewardPool = {
			Wood = 300,
			Stone = 200,
			Food = 150,
			Gold = 100,
			Shards = 30,
			XP = 200, -- XP distributed strictly from ActiveKingDamage ratio (zero XP for soldier-only damage)
		},
		bodyColor = Color3.fromRGB(112, 108, 102),
		size = Vector3.new(5.5, 6.5, 4.8),
		provisional = true,
	},
}

-- G8.0 Social & Duel Invite Configuration (all numeric values provisional)
Config.SOCIAL = {
	DUEL_INVITE_TIMEOUT = 30, -- Provisional 30s duel invite expiration
	INVITE_COOLDOWN = 5, -- Provisional 5s per-sender anti-spam cooldown
	MAX_ACTIVE_OUTGOING_INVITES = 3, -- Provisional max concurrent pending invites per sender
	provisional = true,
}

-- M1 / M2 / M3 Data-Driven Merge Tiers (provisional balance values — Merge 0 -> 1 -> 2 -> 3 active; Merge 4 not yet active)
Config.MERGE_TIERS = {
	[1] = {
		targetMerge = 1,
		requiredCurrentMerge = 0,
		displayName = "Birinci Merge (Süvari Çağı)",
		provisional = true,
		requirements = {
			minAge = 2,
			minHouses = 3,
			requiredSkills = { { id = "Taxation", minLevel = 1 } },
			minPlacedCamps = 1, -- Physically placed camp (pendingPlacement excluded)
			enemyCampConquered = true,
			minGold = 100, -- Qualification threshold only; not separately deducted
		},
		unlocks = {
			buildings = { "Stable" },
			soldiers = { "Cavalry" },
			skills = { "MiningSpeed" },
			banners = { "CavalryBanner" },
		},
		permanentUnlockIds = { "Stable", "Cavalry", "MiningSpeed" },
	},
	[2] = {
		targetMerge = 2,
		requiredCurrentMerge = 1,
		displayName = "İkinci Merge (Menzilli Savaş Çağı)",
		provisional = true,
		requirements = {
			minAge = 2,
			minHouses = 5, -- All built House variants count toward base House requirement
			minPlacedCampsByType = {
				{ id = "LumberCamp", minCount = 1 },
				{ id = "MiningCamp", minCount = 1 },
			}, -- Physically placed camps ONLY (pendingPlacement excluded)
			requiredBuildings = {
				{ id = "Stable", minCount = 1 },
			},
			requiredLivingSoldiers = {
				{ unitType = "Cavalry", minCount = 1 }, -- All living Cavalry variants count
			},
			requiredSkills = {
				{ id = "MiningSpeed", minLevel = 2 },
				{ id = "Taxation", minLevel = 1 },
			},
			enemyCampConquered = true,
			minGold = 250, -- Qualification threshold only; not separately deducted
		},
		unlocks = {
			buildings = { "ArcheryRange", "ArcherTower" },
			soldiers = { "Archer" },
			skills = { "ArcheryDamage", "TowerEngineering" },
			banners = { "ArcherBanner", "ArcherTowerBanner" },
		},
		permanentUnlockIds = {
			"Archer",
			"ArcheryRange",
			"ArcherTower",
			"ArcherBanner",
			"ArcherTowerBanner",
			"ArcheryDamage",
			"TowerEngineering",
		},
	},
	[3] = {
		targetMerge = 3,
		requiredCurrentMerge = 2,
		displayName = "Üçüncü Merge (Büyü Çağı)",
		provisional = true,
		requirements = {
			minAge = 2,
			minHouses = 8, -- All built House variants count toward base House requirement
			minPlacedCampsByType = {
				{ id = "LumberCamp", minCount = 1 },
				{ id = "MiningCamp", minCount = 1 },
			}, -- Physically placed camps ONLY (pendingPlacement excluded)
			requiredBuildings = {
				{ id = "Stable", minCount = 1 },
				{ id = "ArcheryRange", minCount = 1 },
			},
			minPlacedDefensesByType = {
				{ id = "ArcherTower", minCount = 1 },
			}, -- Physically placed defenses ONLY (all ArcherTower variants count, pendingPlacement excluded)
			requiredLivingSoldiers = {
				{ unitType = "Archer", minCount = 2 }, -- All living Archer variants count
			},
			requiredSkills = {
				{ id = "ArcheryDamage", minLevel = 2 },
				{ id = "TowerEngineering", minLevel = 2 },
			},
			enemyCampConquered = true,
			minGold = 500, -- Qualification threshold only; not separately deducted
		},
		unlocks = {
			buildings = { "MageAcademy", "MageTower" },
			soldiers = { "Mage" },
			skills = { "MagicMastery", "ArcaneEngineering" },
			banners = { "MageBanner", "MageTowerBanner" },
		},
		permanentUnlockIds = {
			"Mage",
			"MageAcademy",
			"MageTower",
			"MageBanner",
			"MageTowerBanner",
			"MagicMastery",
			"ArcaneEngineering",
		},
	},
}

-- W5 Camp Threat & Recovery Rules (provisional values)
Config.CAMP_THREAT = {
	THREAT_RADIUS = 26,
	ATTACK_RADIUS = 14,
	RECOVER_DURATION = 3.0,
	SCAN_INTERVAL = 0.5,
	MAX_RAIDERS_PER_CAMP = 2,
}

-- W4 Military Automation & Camp Guards (provisional balance values)
Config.CAMP_GUARD = {
	MAX_GUARDS = 5,
	GUARD_RADIUS = 24,
	MAX_CHASE_DISTANCE = 36,
	SCAN_INTERVAL = 0.5,
	REPATH_INTERVAL = 0.75,
	REPATH_MOVE_THRESHOLD = 4.0,
	UNREACHABLE_RETRY_INTERVAL = 2.0,
}

Config.WORKER = {
	STARTING_COUNT = 2,
	RECRUIT_COST = { Wood = 0, Stone = 0, Food = 20 },
	RECRUIT_TIME = 5,
	MOVE_SPEED = 12,
	WOOD_GATHER_TIME = 3.0,
	WOOD_CARRY_AMOUNT = 4,
	STONE_GATHER_TIME = 4.0,
	STONE_CARRY_AMOUNT = 3,
	FOOD_GATHER_TIME = 3.0,
	FOOD_CARRY_AMOUNT = 4,
	IRON_ORE_GATHER_TIME = 5.0,
	IRON_ORE_CARRY_AMOUNT = 3,
}

Config.RESOURCE_NODES = {
	Tree_1 = { id = "Tree_1", resourceType = "Wood", gx = 2, gz = 2 },
	Tree_2 = { id = "Tree_2", resourceType = "Wood", gx = 3, gz = 2 },
	Rock_1 = { id = "Rock_1", resourceType = "Stone", gx = 11, gz = 2 },
	Rock_2 = { id = "Rock_2", resourceType = "Stone", gx = 11, gz = 11 },
	Farm_1 = { id = "Farm_1", resourceType = "Food", gx = 2, gz = 11 },
}

Config.RESOURCE_TYPES = {
	Tree = { id = "Tree", resourceType = "Wood", label = "Ağaç", maxCapacity = 50, depletable = true, respawnMin = 60, respawnMax = 120 },
	Rock = { id = "Rock", resourceType = "Stone", label = "Kaya", maxCapacity = 60, depletable = true, respawnMin = 75, respawnMax = 120 },
	Farm = { id = "Farm", resourceType = "Food", label = "Tarla", maxCapacity = 0, depletable = false, respawnMin = 0, respawnMax = 0 },
	IronVein = { id = "IronVein", resourceType = "IronOre", label = "Demir Damarı", maxCapacity = 40, depletable = true, respawnMin = 90, respawnMax = 150, unlockRequirements = { minAge = 3 }, provisional = true },
}

-- Data-driven Shared World Regions (W2)
Config.REGIONS = {
	SharedForest = {
		RegionId = "SharedForest",
		RegionType = "Forest",
		Label = "Ortak Orman",
		WorldBounds = { MinX = -168, MaxX = -108, MinZ = -54, MaxZ = 54 },
		AllowedResourceTypes = { "Tree" },
		MaximumActiveNodes = 8,
		AccessPolicy = "Shared",
		BuildingPermissions = { LumberCamp = true, ArcherTower = true, MageTower = true, Tower = true },
		DangerLevel = 0,
		GroundColor = Color3.fromRGB(64, 122, 62),
	},
	SharedQuarry = {
		RegionId = "SharedQuarry",
		RegionType = "Mine",
		Label = "Ortak Maden",
		WorldBounds = { MinX = 108, MaxX = 168, MinZ = -54, MaxZ = 54 },
		AllowedResourceTypes = { "Rock" },
		MaximumActiveNodes = 6,
		AccessPolicy = "Shared",
		BuildingPermissions = { MiningCamp = true, ArcherTower = true, MageTower = true, Tower = true },
		DangerLevel = 1,
		GroundColor = Color3.fromRGB(118, 120, 126),
	},
	-- G7.2 Iron Mine shared open-world region (non-overlapping north corridor inside [-180, 180], MinAge = 3, provisional)
	IronMine = {
		RegionId = "IronMine",
		RegionType = "Mine",
		Label = "Demir Madeni (Çağ 3)",
		WorldBounds = { MinX = -72, MaxX = 72, MinZ = -168, MaxZ = -114 },
		AllowedResourceTypes = { "IronVein" },
		MaximumActiveNodes = 6,
		AccessPolicy = "Shared",
		unlockRequirements = { minAge = 3 },
		BuildingPermissions = { IronMiningCamp = true, ArcherTower = true, MageTower = true, Tower = true },
		DangerLevel = 1,
		GroundColor = Color3.fromRGB(98, 86, 82),
		provisional = true,
	},
}

-- Protected main roads: resources and buildings may never block these corridors (W2)
Config.PROTECTED_ROADS = {
	{ MinX = -168, MaxX = 168, MinZ = -9, MaxZ = 9 },
	{ MinX = -9, MaxX = 9, MinZ = -96, MaxZ = 96 },
}

Config.AGES = {
	[1] = {
		id = 1,
		name = "Yerleşim Çağı",
	},
	[2] = {
		id = 2,
		name = "Krallık Çağı",
		requiredCurrentAge = 1,
		cost = { Wood = 120, Stone = 60, Food = 60 },
		minHouses = 2,
		requirements = {
			minCurrentAge = 1,
			minHouses = 2,
		},
	},
	-- G7.2 Age 3: Iron Age (independent of Merge; never requires Iron/IronOre to unlock; provisional)
	[3] = {
		id = 3,
		name = "Demir Çağı",
		requiredCurrentAge = 2,
		cost = { Wood = 250, Stone = 200, Food = 150, Gold = 150 },
		requirements = {
			minCurrentAge = 2,
			minHouses = 3,
			requiredBuildings = {
				{ id = "Market", minCount = 1 },
			},
			minPlacedCampsByType = {
				{ id = "MiningCamp", minCount = 1 },
			},
			requiredSkills = {
				{ id = "WorkerCarryCapacity", minLevel = 2 },
				{ id = "Taxation", minLevel = 1 },
			},
		},
		unlocks = { "IronOre", "IronMine", "IronMiningCamp", "IronSmelter", "IronExtraction", "SmeltingEfficiency", "SmelterCapacity" },
		provisional = true,
	},
}

Config.OFFLINE = {
	MAX_SECONDS = 8 * 3600, -- 8 hours cap
	EFFICIENCY = 0.5,       -- 50% offline efficiency
	ALLOW_DEPLETABLE = false, -- W1.1: Depletable Wood/Stone offline gain paused until WorldRunId/Outpost policy
	RATES_PER_MIN = {
		Wood = 12,
		Stone = 8,
		Food = 12,
	},
}

Config.SOLDIER = {
	RECRUIT_COST = { Wood = 10, Stone = 0, Food = 25 },
	MAX_HP = 60,
	DAMAGE = 15,
	ATTACK_INTERVAL = 1.0,
	RANGE = 8,
	MOVE_SPEED = 14,
}

Config.SOLDIER_TYPES = {
	Infantry = {
		id = "Infantry",
		name = "Piyade",
		order = 1,
		defaultSquad = 1,
		requiredBuilding = "Barracks",
		unlockRequirements = { minMerge = 0 },
		cost = { Wood = 10, Stone = 0, Food = 25, Gold = 0 },
		maxHp = 70,
		damage = 14,
		attackInterval = 1.0,
		range = 8,
		moveSpeed = 14,
		armorColor = Color3.fromRGB(196, 52, 52),
	},
	-- M1 Merge 1 Cavalry unit (provisional values: faster & tankier melee bruiser, higher cost, not strictly higher DPS/cost)
	Cavalry = {
		id = "Cavalry",
		name = "Süvari",
		order = 2,
		defaultSquad = 1,
		requiredBuilding = "Stable",
		unlockRequirements = { minMerge = 1 },
		cost = { Wood = 60, Stone = 0, Food = 60, Gold = 0 },
		maxHp = 140,
		damage = 20,
		attackInterval = 1.5,
		range = 8,
		moveSpeed = 16,
		armorColor = Color3.fromRGB(204, 152, 52),
	},
	Archer = {
		id = "Archer",
		name = "Okçu",
		order = 3,
		defaultSquad = 2,
		requiredBuilding = "ArcheryRange", -- M2.1 Merge 2 ArcheryRange (legacy saved Archers preserved)
		unlockRequirements = { minMerge = 2 },
		cost = { Wood = 20, Stone = 0, Food = 20, Gold = 0 },
		maxHp = 40,
		damage = 12,
		attackInterval = 0.85,
		range = 22,
		moveSpeed = 15,
		armorColor = Color3.fromRGB(54, 148, 86),
	},
	-- M3.1 Merge 3 AoE Magic Soldier (provisional balance values: AoE specialist, weaker single-target DPS/cost than dedicated melee/archer)
	Mage = {
		id = "Mage",
		name = "Büyücü",
		order = 4,
		defaultSquad = 2,
		requiredBuilding = "MageAcademy",
		unlockRequirements = { minMerge = 3 },
		cost = { Wood = 40, Stone = 0, Food = 40, Gold = 30 },
		maxHp = 55,
		damage = 16,
		attackInterval = 2.0,
		range = 20,
		moveSpeed = 8,
		splashRadius = 7,
		maxTargets = 4,
		secondaryDamageMultiplier = 0.60,
		armorColor = Color3.fromRGB(136, 72, 212),
		provisional = true,
	},
}

Config.ENEMY_CAMP = {
	POSITION = Vector3.new(0, 0.5, 0),
	MAX_HP = 120,
	DAMAGE = 8,
	ATTACK_INTERVAL = 1.2,
	REWARD = { Wood = 80, Stone = 50, Food = 50 },
}

Config.ENEMIES = {
	Slime = {
		id = "Slime",
		name = "Yeşil Slime",
		maxHp = 60,
		damage = 7,
		attackInterval = 1.2,
		range = 6,
		aggroRange = 22,
		leashRange = 36,
		moveSpeed = 9,
		respawnTime = 12,
		spawnPos = Vector3.new(-18, 0.5, -18),
		reward = { Wood = 15, Stone = 10, Food = 15, Shards = 5 },
		equipDropChance = 0.35,
		equipDropTable = "EquipmentBanner",
	},
	ForestSlime = {
		id = "ForestSlime",
		name = "Orman Slime",
		maxHp = 75,
		damage = 8,
		attackInterval = 1.2,
		range = 6,
		aggroRange = 22,
		leashRange = 36,
		moveSpeed = 9,
		respawnTime = 15,
		spawnPos = Vector3.new(-132, 0.5, 24),
		reward = { Wood = 20, Stone = 10, Food = 15, Shards = 6 },
		equipDropChance = 0.35,
		equipDropTable = "EquipmentBanner",
	},
	QuarrySlime = {
		id = "QuarrySlime",
		name = "Maden Slime",
		maxHp = 85,
		damage = 9,
		attackInterval = 1.25,
		range = 6,
		aggroRange = 22,
		leashRange = 36,
		moveSpeed = 8.5,
		respawnTime = 15,
		spawnPos = Vector3.new(132, 0.5, 24),
		reward = { Wood = 15, Stone = 20, Food = 15, Shards = 6 },
		equipDropChance = 0.35,
		equipDropTable = "EquipmentBanner",
	},
	-- W5 Camp Raiders (data-driven, threat-capable, separated from exploration Shard/equip drops)
	CampRaiderForest = {
		id = "CampRaiderForest",
		name = "Orman Yağmacısı",
		enemyRole = "CampRaider",
		regionId = "SharedForest",
		canThreatenCamps = true,
		maxHp = 80,
		damage = 8,
		attackInterval = 1.3,
		range = 6,
		aggroRange = 26,
		campThreatRange = 42,
		leashRange = 54,
		moveSpeed = 9.5,
		respawnTime = 20,
		spawnPos = Vector3.new(-144, 0.5, -36),
		reward = { Wood = 12, Stone = 8, Food = 10, Shards = 0 },
		equipDropChance = 0,
	},
	CampRaiderQuarry = {
		id = "CampRaiderQuarry",
		name = "Maden Yağmacısı",
		enemyRole = "CampRaider",
		regionId = "SharedQuarry",
		canThreatenCamps = true,
		maxHp = 85,
		damage = 9,
		attackInterval = 1.3,
		range = 6,
		aggroRange = 26,
		campThreatRange = 42,
		leashRange = 54,
		moveSpeed = 9.5,
		respawnTime = 20,
		spawnPos = Vector3.new(144, 0.5, -36),
		reward = { Wood = 10, Stone = 12, Food = 10, Shards = 0 },
		equipDropChance = 0,
	},
	-- G8.1 Strategic Territory Neutral PvE Guard (manual respawn controlled exclusively by TerritoryService; provisional)
	TerritoryGuard = {
		id = "TerritoryGuard",
		name = "Karakol Muhafızı",
		enemyRole = "TerritoryGuard",
		canThreatenCamps = false,
		manualRespawnOnly = true,
		maxHp = 90,
		damage = 9,
		attackInterval = 1.3,
		range = 6,
		aggroRange = 18,
		leashRange = 24,
		moveSpeed = 9,
		respawnTime = 0,
		spawnPos = Vector3.new(-138, 0.5, -114),
		reward = { Wood = 10, Stone = 10, Food = 10, Shards = 0 },
		equipDropChance = 0,
		provisional = true,
	},
}

-- G8.1 Strategic Open-World Territories (all positions non-overlapping inside [-180, 180]; all values provisional)
Config.TERRITORY_RULES = {
	CAPTURE_RADIUS = 18,
	CAPTURE_DURATION = 20, -- Constant 20s capture duration once >= MIN_CAPTURE_SOLDIERS present (no speed scaling exploit)
	MIN_CAPTURE_SOLDIERS = 2,
	MAX_TERRITORIES_PER_PLAYER = 2,
	MIN_GUARD_SOLDIERS = 1,
	ABANDONMENT_DURATION = 30, -- 30s abandonment countdown when 0 living assigned guards remain
	TICK_INTERVAL = 0.5, -- Single centralized low-frequency loop
	GUARD_RADIUS = 20,
	PROGRESS_RESET_ON_LEAVE = true, -- Documented policy: leaving resets uncommitted capture progress cleanly to 0
	provisional = true,
}

Config.TERRITORIES = {
	ForestOutpost = {
		TerritoryId = "ForestOutpost",
		TerritoryType = "Forest",
		DisplayName = "Orman Karakolu",
		WorldPosition = Vector3.new(-138, 0.5, -114), -- NW open corner; zero overlap with Plot 1, SharedForest, IronMine, roads
		CaptureRadius = 18,
		BannerColor = Color3.fromRGB(52, 168, 86),
		BonusDefinition = {
			stat = "woodGatherSpeed",
			amount = 0.10, -- +10% NPC Wood gather speed ONLY
			label = "+%10 Odun Toplama Hızı",
		},
		GuardWaveDefinition = {
			{ defId = "TerritoryGuard", offset = Vector3.new(-6, 0, -5) },
			{ defId = "TerritoryGuard", offset = Vector3.new(6, 0, 5) },
		},
		order = 1,
		provisional = true,
	},
	MiningOutpost = {
		TerritoryId = "MiningOutpost",
		TerritoryType = "Mining",
		DisplayName = "Maden Karakolu",
		WorldPosition = Vector3.new(138, 0.5, -114), -- NE open corner; zero overlap with Plot 2, SharedQuarry, IronMine, roads
		CaptureRadius = 18,
		BannerColor = Color3.fromRGB(132, 144, 162),
		BonusDefinition = {
			stat = "miningGatherSpeed",
			amount = 0.10, -- +10% Stone & IronOre gather speed ONLY
			label = "+%10 Madencilik Hızı (Taş & Demir)",
		},
		GuardWaveDefinition = {
			{ defId = "TerritoryGuard", offset = Vector3.new(-6, 0, -5) },
			{ defId = "TerritoryGuard", offset = Vector3.new(6, 0, 5) },
		},
		order = 2,
		provisional = true,
	},
	TradeOutpost = {
		TerritoryId = "TradeOutpost",
		TerritoryType = "Trade",
		DisplayName = "Ticaret Karakolu",
		WorldPosition = Vector3.new(-138, 0.5, 114), -- SW open corner; zero overlap with Plot 3, SharedForest, roads
		CaptureRadius = 18,
		BannerColor = Color3.fromRGB(228, 182, 48),
		BonusDefinition = {
			stat = "passiveGoldBonus",
			amount = 0.10, -- +10% Passive Gold when Taxation is unlocked
			label = "+%10 Pasif Altın (Vergi ile)",
		},
		GuardWaveDefinition = {
			{ defId = "TerritoryGuard", offset = Vector3.new(-6, 0, -5) },
			{ defId = "TerritoryGuard", offset = Vector3.new(6, 0, 5) },
		},
		order = 3,
		provisional = true,
	},
	MilitaryOutpost = {
		TerritoryId = "MilitaryOutpost",
		TerritoryType = "Military",
		DisplayName = "Askeri Karakol",
		WorldPosition = Vector3.new(138, 0.5, 114), -- SE open corner; zero overlap with Plot 4, SharedQuarry, roads
		CaptureRadius = 18,
		BannerColor = Color3.fromRGB(198, 62, 62),
		BonusDefinition = {
			stat = "soldierDamageBonus",
			amount = 0.10, -- +10% Open-world NPC soldier damage ONLY (excluded from Dungeon & PvP arenas)
			label = "+%10 Açık Dünya Asker Hasarı",
		},
		GuardWaveDefinition = {
			{ defId = "TerritoryGuard", offset = Vector3.new(-6, 0, -5) },
			{ defId = "TerritoryGuard", offset = Vector3.new(6, 0, 5) },
		},
		order = 4,
		provisional = true,
	},
}

Config.KING_COMBAT = {
	MAX_HP = 100,
	DAMAGE = 18,
	ATTACK_RANGE = 10,
	ATTACK_COOLDOWN = 0.8,
	SAFE_VILLAGE_REGEN_PER_SEC = 5, -- G6.0 limited data-driven safe-zone recovery (outside Encounter only, provisional)
	provisional = true,
}

-- G6.0 Data-Driven Active King Combat Abilities (all values provisional, server-authoritative cooldowns)
Config.KING_ABILITIES = {
	BasicAttack = {
		id = "BasicAttack",
		displayName = "Normal Saldırı",
		damageMult = 1.0,
		usesWeaponInterval = true,
		cooldown = 0,
		range = 10,
		singleTarget = true,
		provisional = true,
	},
	HeavyAttack = {
		id = "HeavyAttack",
		displayName = "Ağır Darbe",
		damageMult = 1.8,
		cooldown = 6.0,
		range = 10,
		singleTarget = true,
		provisional = true,
	},
	Dash = {
		id = "Dash",
		displayName = "Atılma",
		distance = 8,
		cooldown = 5.0,
		grantsImmunity = false,
		provisional = true,
	},
	AreaStrike = {
		id = "AreaStrike",
		displayName = "Alan Vuruşu",
		damageMult = 1.0,
		secondaryDamageMultiplier = 0.60,
		splashRadius = 6,
		maxTargets = 4,
		cooldown = 10.0,
		range = 10,
		provisional = true,
	},
	Guard = {
		id = "Guard",
		displayName = "Siper",
		damageReduction = 0.50,
		duration = 3.0,
		cooldown = 15.0,
		stackable = false,
		provisional = true,
	},
}

-- G6.0 Persistent Player Level & XP Progression (preserved across Merge/NewWorld; all values provisional)
Config.PLAYER_LEVEL = {
	MIN_LEVEL = 1,
	MAX_LEVEL = 50,
	XP_BASE = 100,
	XP_STEP = 50, -- Next level requirement: 100 + 50 * (currentLevel - 1)
	DAMAGE_BONUS_PER_LEVEL = 0.005, -- +0.5% base King damage per gained level
	MAX_HP_BONUS_PER_LEVEL = 0.005, -- +0.5% base King maxHp per gained level
	MAX_STAT_BONUS = 0.25, -- Cumulative cap: +25%
	WORLD_KING_KILL_XP = 15, -- Active King open-world mob kill XP (soldiers/towers grant 0)
	provisional = true,
}

Config.RNG = {
	ROLL_COST = { Wood = 30, Stone = 15, Food = 0 },
	DUPLICATE_SHARDS = 10,
	RARITIES = ContentCatalog.RARITIES,
	KEEP_VARIANTS = ContentCatalog.KEEP_VARIANTS,
	EQUIPMENT = ContentCatalog.EQUIPMENT,
	KINGS = ContentCatalog.KINGS,
	WORKER_VARIANTS = ContentCatalog.WORKER_VARIANTS,
	SOLDIER_VARIANTS = ContentCatalog.SOLDIER_VARIANTS,
	BUILDING_VARIANTS = ContentCatalog.BUILDING_VARIANTS,
	TABLES = ContentCatalog.TABLES,
	GetStarterCollection = ContentCatalog.GetStarterCollection,
}

function Config.GetContentDef(contentId: string): any?
	return ContentCatalog.GetContentDef(contentId)
end

function Config.ComputeTableOdds(tableId: string, playerContext: { mergeCount: number? }?)
	return ContentCatalog.ComputeTableOdds(tableId, playerContext)
end

-- P1 Civilization Skill Tree (provisional balance values)
Config.SKILL_CATEGORIES = { "Production", "Construction", "Economy", "Military", "Luck" }
Config.SKILL_CATEGORY_LABELS = {
	Production = "Üretim",
	Construction = "İnşaat",
	Economy = "Ekonomi",
	Military = "Askeri",
	Luck = "Şans",
}

Config.SKILLS = {
	WoodGatherSpeed = {
		id = "WoodGatherSpeed",
		category = "Production",
		order = 1,
		displayName = "Hızlı Oduncular",
		description = "İşçilerin daha hızlı odun toplamasını sağlar.",
		maxLevel = 5,
		prerequisites = {},
		unlockRequirements = { minMerge = nil, minAge = nil, requiredBuilding = nil },
		costPerLevel = { Wood = 30, Stone = 15, Food = 0 },
		bonusPerLevel = 0.10, -- +10% wood gather speed per level
		minGatherTime = 0.8,
		bonusDisplay = { kind = "percent", label = "Odun Hızı" },
		modifiers = { { scope = "Worker", stat = "WoodGatherSpeed", op = "Add", valuePerLevel = 0.10 } },
	},
	-- M1 Merge 1 Production Skill (provisional values)
	MiningSpeed = {
		id = "MiningSpeed",
		category = "Production",
		order = 2,
		displayName = "Madencilik Hızı",
		description = "Köy ve kamp madencilerinin taş toplama hızını her seviyede +%10 artırır.",
		maxLevel = 5,
		prerequisites = {},
		unlockRequirements = { minMerge = 1, minAge = nil, requiredBuilding = nil },
		costPerLevel = { Wood = 40, Stone = 20, Food = 0, Gold = 0 },
		bonusPerLevel = 0.10, -- +10% mining speed per level
		minGatherTime = 1.0,
		bonusDisplay = { kind = "percent", label = "Taş Hızı" },
		modifiers = { { scope = "Worker", stat = "MiningSpeed", op = "Add", valuePerLevel = 0.10 } },
	},
	WorkerCarryCapacity = {
		id = "WorkerCarryCapacity",
		category = "Production",
		order = 3,
		displayName = "Güçlü Taşıyıcılar",
		description = "İşçilerin her seferde daha fazla kaynak taşımasını sağlar.",
		maxLevel = 5,
		prerequisites = {},
		unlockRequirements = { minMerge = nil, minAge = nil, requiredBuilding = nil },
		costPerLevel = { Wood = 40, Stone = 20, Food = 0 },
		bonusPerLevel = 1, -- +1 base carry capacity per level
		bonusDisplay = { kind = "flat", label = "Taşıma" },
		modifiers = { { scope = "Worker", stat = "WorkerCarryCapacity", op = "Add", valuePerLevel = 1 } },
	},
	HouseCapacity = {
		id = "HouseCapacity",
		category = "Construction",
		order = 1,
		displayName = "Geniş Yerleşim",
		description = "Daha fazla ev inşa etmene izin verir.",
		maxLevel = 3,
		prerequisites = {},
		unlockRequirements = { minMerge = nil, minAge = nil, requiredBuilding = nil },
		costPerLevel = { Wood = 60, Stone = 30, Food = 0 },
		capacityTable = { [0] = 3, [1] = 5, [2] = 8, [3] = 12 },
		bonusDisplay = { kind = "table", prefix = "Maks ", suffix = " Ev" },
		modifiers = { { scope = "Building", stat = "HouseCapacity", op = "Table" } },
	},
	-- P2 Economy Skill Tree (provisional balance values)
	Taxation = {
		id = "Taxation",
		category = "Economy",
		order = 1,
		displayName = "Vergi Sistemi",
		description = "Ana köydeki evlerinden pasif altın kazan.",
		maxLevel = 1,
		prerequisites = {},
		unlockRequirements = { minMerge = nil, minAge = nil, requiredBuilding = nil },
		costPerLevel = { Wood = 60, Stone = 40, Food = 0, Gold = 0 },
		bonusDisplay = { kind = "unlock", lockedText = "Kapalı", unlockedText = "Açık" },
		modifiers = { { scope = "Economy", stat = "PassiveGoldUnlock", op = "Unlock", valuePerLevel = 1 } },
	},
	TaxEfficiency = {
		id = "TaxEfficiency",
		category = "Economy",
		order = 2,
		displayName = "Vergi Verimliliği",
		description = "Pasif altın üretimini her seviyede +%10 artırır.",
		maxLevel = 5,
		prerequisites = { { id = "Taxation", minLevel = 1 } },
		unlockRequirements = { minMerge = nil, minAge = nil, requiredBuilding = nil },
		costPerLevel = { Wood = 0, Stone = 0, Food = 0, Gold = 100 }, -- Lv.N = 100 * N Gold
		bonusPerLevel = 0.10, -- +10% per level, max +50%
		bonusDisplay = { kind = "percent", label = "Pasif Altın" },
		modifiers = { { scope = "Economy", stat = "GoldIncomeBonus", op = "Add", valuePerLevel = 0.10 } },
	},
	-- M2.2 Military Skill Tree (MinMerge = 2, provisional balance values)
	ArcheryDamage = {
		id = "ArcheryDamage",
		category = "Military",
		order = 1,
		displayName = "Okçuluk",
		description = "Tüm okçu birimlerinin saldırı hasarını her seviyede +%10 artırır.",
		maxLevel = 5,
		prerequisites = {},
		unlockRequirements = { minMerge = 2, minAge = nil, requiredBuilding = nil },
		costPerLevel = { Wood = 60, Stone = 0, Food = 40, Gold = 50 }, -- Lv.N = base * N
		bonusPerLevel = 0.10, -- +10% Archer damage per level, max +50%
		bonusDisplay = { kind = "percent", label = "Okçu Hasarı" },
		modifiers = { { scope = "Soldier", unitType = "Archer", stat = "ArcherDamage", op = "Add", valuePerLevel = 0.10 } },
		provisional = true,
	},
	TowerEngineering = {
		id = "TowerEngineering",
		category = "Military",
		order = 2,
		displayName = "Kule Mühendisliği",
		description = "Savunma kulelerinin saldırı hasarını her seviyede +%10 artırır.",
		maxLevel = 5,
		prerequisites = {},
		unlockRequirements = { minMerge = 2, minAge = nil, requiredBuilding = nil },
		costPerLevel = { Wood = 50, Stone = 50, Food = 0, Gold = 75 }, -- Lv.N = base * N
		bonusPerLevel = 0.10, -- +10% Defense Tower damage per level, max +50%
		bonusDisplay = { kind = "percent", label = "Kule Hasarı" },
		modifiers = { { scope = "DefenseStructure", stat = "TowerDamage", op = "Add", valuePerLevel = 0.10 } },
		provisional = true,
	},
	-- M3.2 Military Skill Tree (MinMerge = 3, provisional balance values)
	MagicMastery = {
		id = "MagicMastery",
		category = "Military",
		order = 3,
		displayName = "Büyü Ustalığı",
		description = "Tüm büyücü birimlerinin saldırı hasarını her seviyede +%10 artırır.",
		maxLevel = 5,
		prerequisites = {},
		unlockRequirements = { minMerge = 3, minAge = nil, requiredBuilding = nil },
		costPerLevel = { Wood = 60, Stone = 0, Food = 60, Gold = 100 }, -- Lv.N = base * N
		bonusPerLevel = 0.10, -- +10% Mage damage per level, max +50%
		bonusDisplay = { kind = "percent", label = "Büyücü Hasarı" },
		modifiers = { { scope = "Soldier", unitType = "Mage", stat = "MageDamage", op = "Add", valuePerLevel = 0.10 } },
		provisional = true,
	},
	ArcaneEngineering = {
		id = "ArcaneEngineering",
		category = "Military",
		order = 4,
		displayName = "Büyü Mühendisliği",
		description = "Yalnızca Büyü Kulelerinin saldırı hasarını her seviyede +%10 artırır.",
		maxLevel = 5,
		prerequisites = {},
		unlockRequirements = { minMerge = 3, minAge = nil, requiredBuilding = nil },
		costPerLevel = { Wood = 60, Stone = 80, Food = 0, Gold = 100 }, -- Lv.N = base * N
		bonusPerLevel = 0.10, -- +10% MageTower damage per level, max +50%
		bonusDisplay = { kind = "percent", label = "Büyü Kulesi Hasarı" },
		modifiers = { { scope = "DefenseStructure", definitionId = "MageTower", stat = "MageTowerDamage", op = "Add", valuePerLevel = 0.10 } },
		provisional = true,
	},
	-- G7.3 Age 3 Technologies (reusing SkillService & ModifierService; all values provisional)
	IronExtraction = {
		id = "IronExtraction",
		category = "Production",
		order = 4,
		displayName = "Demir Çıkarma",
		description = "İşçilerin demir cevheri toplama hızını her seviyede +%10 artırır.",
		maxLevel = 5,
		prerequisites = {},
		unlockRequirements = { minAge = 3 },
		costPerLevel = { Wood = 60, Stone = 40, Gold = 30 },
		bonusPerLevel = 0.10,
		bonusDisplay = { kind = "percent", label = "Demir Hızı" },
		modifiers = { { scope = "Worker", stat = "IronExtraction", op = "Add", valuePerLevel = 0.10 } },
		provisional = true,
	},
	SmeltingEfficiency = {
		id = "SmeltingEfficiency",
		category = "Production",
		order = 5,
		displayName = "Eritme Verimliliği",
		description = "Demir Eritme Tesislerinin üretim hızını her seviyede +%10 artırır.",
		maxLevel = 5,
		prerequisites = {},
		unlockRequirements = { minAge = 3 },
		costPerLevel = { Stone = 50, Iron = 5, Gold = 40 },
		bonusPerLevel = 0.10,
		bonusDisplay = { kind = "percent", label = "Eritme Hızı" },
		modifiers = { { scope = "Production", stat = "SmeltingEfficiency", op = "Add", valuePerLevel = 0.10 } },
		provisional = true,
	},
	SmelterCapacity = {
		id = "SmelterCapacity",
		category = "Construction",
		order = 2,
		displayName = "Geniş Eritme Kapasitesi",
		description = "İnşa edilebilecek Demir Eritme Tesisi sınırını artırır (2 → 3 → 4).",
		maxLevel = 2,
		prerequisites = {},
		unlockRequirements = { minAge = 3 },
		costPerLevel = { Wood = 100, Stone = 100, Iron = 10 },
		capacityTable = { [0] = 2, [1] = 3, [2] = 4 },
		bonusDisplay = { kind = "table", prefix = "Maks ", suffix = " Tesis" },
		modifiers = { { scope = "Building", stat = "SmelterCapacity", op = "Table" } },
		provisional = true,
	},
}

return Config
