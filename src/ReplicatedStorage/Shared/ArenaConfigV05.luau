--!strict
-- ArenaConfigV05.luau
-- R19 (A51-A53 + A40): Revised ArmyDuel and CollectionArena rules, 100-point /
-- 1-8 unit reference budget, dual production safety flags (both FALSE until
-- F05 closes), and 180s match timer (U26 provisional, isolated).

local ArenaConfigV05 = {}

ArenaConfigV05.PROVISIONAL_UNAPPROVED = true
ArenaConfigV05.ENABLED_IN_PRODUCTION = false
ArenaConfigV05.SCHEMA_TARGET = 8

-- Dual production safety flags (MUST remain false until F05 closes!)
ArenaConfigV05.ALLOW_PVP_IN_PROD = false
ArenaConfigV05.ALLOW_RNG_ARENA_IN_PROD = false

ArenaConfigV05.MODES = {
	ArmyDuel = "ArmyDuel",
	CollectionArena = "CollectionArena",
}

ArenaConfigV05.DEFAULT_BUDGET_POINTS = 100
ArenaConfigV05.MIN_UNITS = 1
ArenaConfigV05.MAX_UNITS = 8
ArenaConfigV05.MATCH_DURATION_SECONDS = 180

-- Provisional U26 unit point costs by rarity & stage
ArenaConfigV05.RARITY_BASE_COST = {
	Common = 10,
	Uncommon = 14,
	Rare = 18,
	Epic = 24,
	Legendary = 30,
	Mythic = 38,
}

ArenaConfigV05.STAGE_EXTRA_COST = {
	[1] = 0,
	[2] = 2,
	[3] = 5,
	[4] = 8,
}

function ArenaConfigV05.ComputeUnitPointCost(rarity: string, stage: number): number
	local base = ArenaConfigV05.RARITY_BASE_COST[rarity] or 10
	local extra = ArenaConfigV05.STAGE_EXTRA_COST[math.clamp(math.floor(stage or 1), 1, 4)] or 0
	return base + extra
end

return ArenaConfigV05
