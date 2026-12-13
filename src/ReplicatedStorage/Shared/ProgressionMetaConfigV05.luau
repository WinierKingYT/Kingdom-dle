--!strict
-- ProgressionMetaConfigV05.luau
-- R18 (A49-A50 + A22): 7-day non-resetting daily login cycle, multi-stage
-- permanent Monuments, event-driven Achievements, and Leaderboard/Weekly
-- Ranking contracts (U24/U25 provisional, ZERO live OrderedDataStore).

local ProgressionMetaConfigV05 = {}

ProgressionMetaConfigV05.PROVISIONAL_UNAPPROVED = true
ProgressionMetaConfigV05.ENABLED_IN_PRODUCTION = false
ProgressionMetaConfigV05.SCHEMA_TARGET = 8
ProgressionMetaConfigV05.LIVE_ORDERED_DATASTORE_ENABLED = false

-- 7-day login cycle (skipped day NEVER resets progress!)
ProgressionMetaConfigV05.DAILY_CYCLE_DAYS = 7
ProgressionMetaConfigV05.DAILY_REWARDS = {
	[1] = { Gold = 120, Shards = 10 },
	[2] = { Gold = 180, Shards = 15 },
	[3] = { Gold = 250, Shards = 20 },
	[4] = { Gold = 320, Shards = 25 },
	[5] = { Gold = 400, Shards = 35 },
	[6] = { Gold = 500, Shards = 45 },
	[7] = { Gold = 800, Shards = 80, RoyalSpins = 1 },
}

-- Multi-stage permanent Monuments (preserved on Merge, feeds R9 monumentBonuses once)
ProgressionMetaConfigV05.MONUMENTS = {
	Monument_GrandObelisk = {
		monumentId = "Monument_GrandObelisk",
		maxStage = 3,
		stages = {
			[1] = { cost = { Wood = 150, Stone = 200, Gold = 150 }, durationSeconds = 40, bonuses = { productionRate = 0.05 } },
			[2] = { cost = { Wood = 250, Stone = 350, Gold = 300 }, durationSeconds = 60, bonuses = { productionRate = 0.10, soldierHp = 0.05 } },
			[3] = { cost = { Wood = 400, Stone = 500, Gold = 500 }, durationSeconds = 90, bonuses = { productionRate = 0.15, soldierHp = 0.10 } },
		},
	},
}

-- Event-driven Achievements (server-verified mechanical events only)
ProgressionMetaConfigV05.ACHIEVEMENTS = {
	Ach_KeepLv3 = { id = "Ach_KeepLv3", eventKind = "KeepLevel", requiredValue = 3, rewardShards = 30, rewardRoyalSpins = 0 },
	Ach_FirstConquest = { id = "Ach_FirstConquest", eventKind = "TerritoryConquest", requiredValue = 1, rewardShards = 35, rewardRoyalSpins = 1 },
	Ach_BossContributor = { id = "Ach_BossContributor", eventKind = "WorldBossContribution", requiredValue = 1, rewardShards = 40, rewardRoyalSpins = 1 },
	Ach_DungeonFloor5 = { id = "Ach_DungeonFloor5", eventKind = "DungeonFloor", requiredValue = 5, rewardShards = 50, rewardRoyalSpins = 1 },
}

-- Ranking categories & weekly reward tiers (cosmetic/title/royalSpin/capped Shard)
ProgressionMetaConfigV05.RANKING_CATEGORIES = {
	Server = true,
	GlobalPermanent = true,
	GlobalWeekly = true,
	DungeonFloor = true,
	DungeonSpeed = true,
	WeeklyPerformance = true,
}

ProgressionMetaConfigV05.WEEKLY_REWARD_TIERS = {
	{ maxRank = 1, title = "WeeklyChampion", royalSpins = 2, shards = 80 },
	{ maxRank = 10, title = "WeeklyVanguard", royalSpins = 1, shards = 40 },
	{ maxRank = 100, title = "WeeklyChallenger", royalSpins = 0, shards = 15 },
}

ProgressionMetaConfigV05.MAX_DUEL_FARM_SAME_OPPONENT_PER_WEEK = 3 -- Anti-farm guard (U25)

return ProgressionMetaConfigV05
