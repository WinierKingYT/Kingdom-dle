--!strict
-- TerritoryConfigV05.luau
-- R11: Territory conquest, ownership, external structures, bandit counterattack
-- loss policy, and 5-minute rejoin reservation constants (U13 provisional).

local TerritoryConfigV05 = {}

TerritoryConfigV05.PROVISIONAL_UNAPPROVED = true
TerritoryConfigV05.ENABLED_IN_PRODUCTION = false
TerritoryConfigV05.SCHEMA_TARGET = 8

-- Conquest and PvP rules
TerritoryConfigV05.PVP_TERRITORY_ATTACK_ALLOWED = false
TerritoryConfigV05.CONQUEST_TIE_POLICY = "FirstValidContributorWins"
TerritoryConfigV05.AUTO_LOSE_ON_ZERO_GUARDS = false
TerritoryConfigV05.REJOIN_RESERVE_SECONDS = 300 -- 5 minutes (R3.4 contract)

-- Territory cap defaults (overridden by ProgressionResolver when available)
TerritoryConfigV05.BASE_TERRITORY_CAP = 2
TerritoryConfigV05.TERRITORY_CAP_PER_MERGE = 2

-- Allowed external structures (all offlineEligible = false in V0.5)
TerritoryConfigV05.EXTERNAL_BUILDINGS = {
	ProductionCamp = {
		id = "ProductionCamp",
		allowedExternal = true,
		offlineEligible = false,
		maxPerChunk = 1,
		cost = { Wood = 80, Stone = 60 },
		productionBonus = 0.25,
	},
	DefenseTower = {
		id = "DefenseTower",
		allowedExternal = true,
		offlineEligible = false,
		maxPerChunk = 2,
		cost = { Wood = 60, Stone = 100 },
		defensePower = 120,
	},
	ForwardBarracks = {
		id = "ForwardBarracks",
		allowedExternal = true,
		offlineEligible = false,
		maxPerChunk = 1,
		cost = { Wood = 100, Stone = 120, Gold = 50 },
		soldierCapBonus = 4,
		allowedClasses = {
			Infantry = true,
			Cavalry = true,
			Archer = true,
			Mage = true,
		},
	},
}

-- Explicitly forbidden on external territories
TerritoryConfigV05.FORBIDDEN_EXTERNAL_BUILDINGS = {
	Keep = true,
	House = true,
	Monument = true,
	Storage = true,
	Market = true,
	Barracks = true,
	Stable = true,
	ArcheryRange = true,
	MageAcademy = true,
}

return TerritoryConfigV05
