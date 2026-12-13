-- ReplicatedStorage/Shared/VillageConfigV05.luau
-- R7 (Tasks A–K): Versioned, provisional V0.5 Village Expansion, NPC/Class Capacity, Timed Training & Assignment Config.
-- Pure standalone module: zero require(), zero DataStore calls, never modifies active Schema v7 Config.
-- CRITICAL: U08/U14 numerical curves below are PROVISIONAL_UNAPPROVED = true and ENABLED_IN_PRODUCTION = false.

local VillageConfigV05 = {}

VillageConfigV05.CONFIG_VERSION = "V0.5-R7-PROVISIONAL-U08-U14"
VillageConfigV05.PROVISIONAL_UNAPPROVED = true
VillageConfigV05.ENABLED_IN_PRODUCTION = false

-- Tasks A & B: Plot boundaries, 20x20 initial reserve & expansion tiers (U08 provisional)
VillageConfigV05.MIN_PLOT_SIZE = 12
VillageConfigV05.MAX_PLOT_SIZE = 20
VillageConfigV05.RESERVE_FOOTPRINT_SIZE = 20
VillageConfigV05.EXPANSION_MODE = "Instant" -- Configurable ("Instant" | "TimedPlotExpansion")

VillageConfigV05.EXPANSION_TIERS = {
	[12] = { size = 12, nextSize = 14, contentId = nil, minKeepLevel = 1, minMerge = 0, cost = {} },
	[14] = { size = 14, nextSize = 16, contentId = "PlotSize14", minKeepLevel = 5, minMerge = 0, cost = { Wood = 400, Stone = 300, Gold = 500 }, provisional = true },
	[16] = { size = 16, nextSize = 18, contentId = "PlotSize16", minKeepLevel = 10, minMerge = 1, cost = { Wood = 900, Stone = 700, Gold = 1500, Iron = 60 }, provisional = true },
	[18] = { size = 18, nextSize = 20, contentId = "PlotSize18", minKeepLevel = 15, minMerge = 2, cost = { Wood = 1800, Stone = 1400, Gold = 4000, Iron = 150 }, provisional = true },
	[20] = { size = 20, nextSize = nil, contentId = "PlotSize20", minKeepLevel = 20, minMerge = 3, cost = { Wood = 3200, Stone = 2500, Gold = 8000, Iron = 300 }, provisional = true },
}

-- Task C: NPC & per-class military capacity rules (U08/U14 provisional)
VillageConfigV05.BASE_WORKER_CAPACITY = 2 -- Always accommodates 2 Merge starter workers with 0 Houses
VillageConfigV05.HOUSE_WORKER_CAP_BASE = 2
VillageConfigV05.HOUSE_WORKER_CAP_PER_LEVEL = 1

VillageConfigV05.SOLDIER_CLASSES = { "Infantry", "Cavalry", "Archer", "Mage" }

VillageConfigV05.MILITARY_BUILDINGS_BY_CLASS = {
	Infantry = { buildingId = "Barracks", minMerge = 0, baseCap = 4, perLevel = 2, provisional = true },
	Cavalry = { buildingId = "Stable", minMerge = 1, baseCap = 3, perLevel = 2, provisional = true },
	Archer = { buildingId = "ArcheryRange", minMerge = 2, baseCap = 4, perLevel = 2, provisional = true },
	Mage = { buildingId = "MageAcademy", minMerge = 3, baseCap = 3, perLevel = 1, provisional = true },
}

-- Production building worker slots, gather rate & carry capacity (R02-09, provisional U08)
VillageConfigV05.PRODUCTION_BUILDINGS = {
	Farm = { resourceType = "Food", baseSlots = 2, slotsPer2Levels = 1, baseGatherRatePerMin = 18, rateBonusPerLevel = 0.15, baseCarryCapacity = 10, carryPerLevel = 3 },
	LumberYard = { resourceType = "Wood", baseSlots = 2, slotsPer2Levels = 1, baseGatherRatePerMin = 16, rateBonusPerLevel = 0.15, baseCarryCapacity = 10, carryPerLevel = 3 },
	Quarry = { resourceType = "Stone", baseSlots = 2, slotsPer2Levels = 1, baseGatherRatePerMin = 14, rateBonusPerLevel = 0.15, baseCarryCapacity = 10, carryPerLevel = 3 },
	IronMine = { resourceType = "Iron", baseSlots = 2, slotsPer2Levels = 1, baseGatherRatePerMin = 8, rateBonusPerLevel = 0.15, baseCarryCapacity = 8, carryPerLevel = 2 },
}

-- Task D & E: Overcap & Timed Training Policies (U06/U14 provisional)
VillageConfigV05.OVERCAP_EXISTING_NPC_POLICY = "PreserveExistingBlockNewTraining"
VillageConfigV05.OVERCAP_IN_FLIGHT_TRAINING_POLICY = "CompleteAlreadyPaidTrainingNoSilentLoss"
VillageConfigV05.ALLOW_OFFLINE_TRAINING_COMPLETION = false -- Configurable U06 policy (online default)

VillageConfigV05.TRAINING_DEFS = {
	Worker = { unitClass = "Worker", requiredBuilding = nil, minMerge = 0, defaultVariantId = "StandardWorker", cost = { Food = 40, Gold = 15 }, trainSeconds = 15, provisional = true },
	Infantry = { unitClass = "Infantry", requiredBuilding = "Barracks", minMerge = 0, defaultVariantId = "StandardInfantry", cost = { Food = 50, Wood = 25, Gold = 20 }, trainSeconds = 20, provisional = true },
	Cavalry = { unitClass = "Cavalry", requiredBuilding = "Stable", minMerge = 1, defaultVariantId = "StandardCavalry", cost = { Food = 80, Gold = 45, Iron = 10 }, trainSeconds = 30, provisional = true },
	Archer = { unitClass = "Archer", requiredBuilding = "ArcheryRange", minMerge = 2, defaultVariantId = "StandardArcher", cost = { Food = 70, Wood = 50, Gold = 35 }, trainSeconds = 25, provisional = true },
	Mage = { unitClass = "Mage", requiredBuilding = "MageAcademy", minMerge = 3, defaultVariantId = "StandardMage", cost = { Food = 90, Gold = 70, Iron = 20 }, trainSeconds = 35, provisional = true },
}

-- Task H: Supported worker states
VillageConfigV05.WORKER_STATES = {
	Idle = "Idle",
	Moving = "Moving",
	Gathering = "Gathering",
	Carrying = "Carrying",
	Delivering = "Delivering",
	Building = "Building",
	Retreating = "Retreating", -- R13 Raid integration point
}

return VillageConfigV05
