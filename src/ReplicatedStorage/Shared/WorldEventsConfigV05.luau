--!strict
-- WorldEventsConfigV05.luau
-- R15 (A38-A40): Ancient Citadel 30-minute contest & World Boss 10-minute RNG
-- + guaranteed pity spawn parameters (U18/U19 provisional, isolated).

local WorldEventsConfigV05 = {}

WorldEventsConfigV05.PROVISIONAL_UNAPPROVED = true
WorldEventsConfigV05.ENABLED_IN_PRODUCTION = false
WorldEventsConfigV05.SCHEMA_TARGET = 8

-- Ancient Citadel (U18 provisional)
WorldEventsConfigV05.CITADEL_CONTEST_INTERVAL_SEC = 1800 -- 30 minutes
WorldEventsConfigV05.CITADEL_CONTEST_DURATION_SEC = 300
WorldEventsConfigV05.CROWN_ECONOMY_BONUS = 0.15 -- Economy & cosmetic ONLY
WorldEventsConfigV05.CROWN_COMBAT_BONUS = 0 -- NEVER grants combat bonus (A38)
WorldEventsConfigV05.CITADEL_PAID_DAMAGE_ALLOWED = false -- 0 paid damage (A40)
WorldEventsConfigV05.CITADEL_TIE_POLICY = "FirstValidContributorWins" -- U18 provisional
WorldEventsConfigV05.CITADEL_EMPTY_ROUND_POLICY = "RetainPreviousOwner" -- U18 provisional

-- World Boss (U19 provisional)
WorldEventsConfigV05.BOSS_ROLL_INTERVAL_SEC = 600 -- 10 minutes
WorldEventsConfigV05.BOSS_BASE_SPAWN_CHANCE = 0.25
WorldEventsConfigV05.BOSS_GUARANTEED_AFTER_MISSES = 5 -- Pity guaranteed spawn
WorldEventsConfigV05.BOSS_MIN_VALID_CONTRIBUTION_RATIO = 0.01
WorldEventsConfigV05.BOSS_PAID_DAMAGE_CAP = 0.20 -- U19 provisional
WorldEventsConfigV05.BOSS_SCALING_PER_EXTRA_PLAYER = 0.35 -- Locked once combat starts!
WorldEventsConfigV05.BOSS_BASE_HP = 5000
WorldEventsConfigV05.BOSS_BASE_REWARD_GOLD = 800
WorldEventsConfigV05.BOSS_BASE_REWARD_SHARDS = 40
WorldEventsConfigV05.BOSS_TOP_CONTRIBUTOR_BONUS_SHARDS = 25

WorldEventsConfigV05.BOSS_TYPES = {
	"ObsidianColossus",
	"CrimsonWyrm",
	"VoidWarlord",
}

return WorldEventsConfigV05
