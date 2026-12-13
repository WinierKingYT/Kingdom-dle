--!strict
-- KingConfigV05.luau
-- R14 (A36-A37): King 5 base abilities, rare king special ability contract,
-- XP curve, aura range, open-world lossless respawn, and 3-component Gear Score
-- (U17 provisional, isolated).

local KingConfigV05 = {}

KingConfigV05.PROVISIONAL_UNAPPROVED = true
KingConfigV05.ENABLED_IN_PRODUCTION = false
KingConfigV05.SCHEMA_TARGET = 8

KingConfigV05.MAX_KING_LEVEL = 50
KingConfigV05.BASE_HP = 300
KingConfigV05.HP_PER_LEVEL = 25
KingConfigV05.BASE_ATTACK = 32
KingConfigV05.ATTACK_PER_LEVEL = 4
KingConfigV05.BASE_DEFENSE = 18
KingConfigV05.DEFENSE_PER_LEVEL = 2

KingConfigV05.AURA_RANGE_STUDS = 24
KingConfigV05.OPEN_WORLD_RESPAWN_SECONDS = 15

-- 5 base abilities (server-authoritative cooldown & range)
KingConfigV05.BASE_ABILITIES = {
	NormalAttack = { id = "NormalAttack", cooldown = 0.9, range = 8, damageMult = 1.0, aoeRadius = 0 },
	HeavyAttack = { id = "HeavyAttack", cooldown = 4.0, range = 9, damageMult = 1.8, aoeRadius = 0 },
	Dash = { id = "Dash", cooldown = 6.0, range = 20, damageMult = 0.0, aoeRadius = 0, isMovement = true },
	AreaStrike = { id = "AreaStrike", cooldown = 8.0, range = 10, damageMult = 1.4, aoeRadius = 12 },
	Guard = { id = "Guard", cooldown = 7.0, range = 0, damageMult = 0.0, aoeRadius = 0, damageReduction = 0.45, duration = 3.0 },
}

-- Rare king special ability contract (U17 provisional)
KingConfigV05.RARE_SPECIAL_ABILITIES = {
	King_Mythic_Aurelius = {
		id = "SolarCommand",
		cooldown = 18.0,
		range = 18,
		damageMult = 2.0,
		aoeRadius = 14,
	},
}

-- 3-component GS weights (U17 provisional; NEVER includes resources, unused collection, or temp buffs)
KingConfigV05.GS_WEIGHTS = {
	soldierBase = { Infantry = 25, Cavalry = 32, Archer = 28, Mage = 35 },
	wallLevelWeight = 40,
	defenseTowerWeight = 35,
	kingLevelWeight = 30,
	kingStageWeight = 25,
	equipmentStageWeight = 15,
}

function KingConfigV05.XPForNextLevel(level: number): number
	local lv = math.max(1, math.floor(level))
	return 100 + (lv - 1) * 75 + (lv - 1) * (lv - 1) * 15
end

return KingConfigV05
