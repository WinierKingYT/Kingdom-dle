--!strict
-- DungeonConfigV05.luau
-- R16 (A41-A43): Single 10-floor Dungeon catalog (floor 5 mini-boss, floor 10
-- main boss), King/Army encounter types, fixed difficulties, free unlimited
-- attempts, firstClear vs repeat rewards, and daily Sweep limit (U20 provisional).

local DungeonConfigV05 = {}

DungeonConfigV05.PROVISIONAL_UNAPPROVED = true
DungeonConfigV05.ENABLED_IN_PRODUCTION = false
DungeonConfigV05.SCHEMA_TARGET = 8

DungeonConfigV05.TOTAL_FLOORS = 10
DungeonConfigV05.FREE_ATTEMPTS = true
DungeonConfigV05.DAILY_SWEEP_LIMIT = 5

DungeonConfigV05.RUN_STATES = {
	Preparing = "Preparing",
	Active = "Active",
	RewardPending = "RewardPending",
	Completed = "Completed",
	Failed = "Failed",
	Cancelled = "Cancelled",
}

DungeonConfigV05.FLOORS = {
	[1] = { floor = 1, encounterType = "Army", isMiniBoss = false, isMainBoss = false, difficultyPower = 120, firstClear = { Gold = 200, Shards = 20 }, repeatReward = { Gold = 60, Shards = 4 } },
	[2] = { floor = 2, encounterType = "King", isMiniBoss = false, isMainBoss = false, difficultyPower = 180, firstClear = { Gold = 260, Shards = 25 }, repeatReward = { Gold = 75, Shards = 5 } },
	[3] = { floor = 3, encounterType = "Army", isMiniBoss = false, isMainBoss = false, difficultyPower = 260, firstClear = { Gold = 340, Shards = 30 }, repeatReward = { Gold = 95, Shards = 6 } },
	[4] = { floor = 4, encounterType = "Army", isMiniBoss = false, isMainBoss = false, difficultyPower = 360, firstClear = { Gold = 440, Shards = 35 }, repeatReward = { Gold = 120, Shards = 7 } },
	[5] = { floor = 5, encounterType = "Army", isMiniBoss = true, isMainBoss = false, difficultyPower = 520, firstClear = { Gold = 700, Shards = 60, RoyalSpins = 1 }, repeatReward = { Gold = 170, Shards = 12 } },
	[6] = { floor = 6, encounterType = "King", isMiniBoss = false, isMainBoss = false, difficultyPower = 680, firstClear = { Gold = 820, Shards = 65 }, repeatReward = { Gold = 200, Shards = 14 } },
	[7] = { floor = 7, encounterType = "Army", isMiniBoss = false, isMainBoss = false, difficultyPower = 860, firstClear = { Gold = 960, Shards = 75 }, repeatReward = { Gold = 230, Shards = 16 } },
	[8] = { floor = 8, encounterType = "Army", isMiniBoss = false, isMainBoss = false, difficultyPower = 1080, firstClear = { Gold = 1150, Shards = 85 }, repeatReward = { Gold = 270, Shards = 18 } },
	[9] = { floor = 9, encounterType = "King", isMiniBoss = false, isMainBoss = false, difficultyPower = 1350, firstClear = { Gold = 1400, Shards = 100 }, repeatReward = { Gold = 320, Shards = 22 } },
	[10] = { floor = 10, encounterType = "Army", isMiniBoss = false, isMainBoss = true, difficultyPower = 1800, firstClear = { Gold = 2500, Shards = 180, RoyalSpins = 2 }, repeatReward = { Gold = 480, Shards = 35 } },
}

return DungeonConfigV05
