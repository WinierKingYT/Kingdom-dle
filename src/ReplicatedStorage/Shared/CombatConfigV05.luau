--!strict
-- CombatConfigV05.luau
-- R12: 4-class combat stats, +25% counter triangle, Mage AoE, 4 purely
-- positional formations (zero hidden damage multipliers), 7 combat contexts,
-- and 8 RTS army commands (U14/U15 provisional).

local CombatConfigV05 = {}

CombatConfigV05.PROVISIONAL_UNAPPROVED = true
CombatConfigV05.ENABLED_IN_PRODUCTION = false
CombatConfigV05.SCHEMA_TARGET = 8

CombatConfigV05.MIN_DAMAGE = 1
CombatConfigV05.COUNTER_BONUS = 0.25 -- +25% counter advantage
CombatConfigV05.AUTO_REPLENISH_DEFAULT_ENABLED = false

CombatConfigV05.CLASSES = {
	Infantry = {
		id = "Infantry",
		hp = 120,
		attack = 18,
		defense = 12,
		attackRange = 6,
		attackCooldown = 1.0,
		moveSpeed = 14,
		isRanged = false,
		aoeRadius = 0,
		aoeMaxTargets = 0,
		aoeDamageRatio = 0,
		counters = "Cavalry",
	},
	Cavalry = {
		id = "Cavalry",
		hp = 140,
		attack = 22,
		defense = 10,
		attackRange = 7,
		attackCooldown = 1.1,
		moveSpeed = 22,
		isRanged = false,
		aoeRadius = 0,
		aoeMaxTargets = 0,
		aoeDamageRatio = 0,
		counters = "Archer",
	},
	Archer = {
		id = "Archer",
		hp = 85,
		attack = 20,
		defense = 6,
		attackRange = 28,
		attackCooldown = 1.2,
		moveSpeed = 15,
		isRanged = true,
		aoeRadius = 0,
		aoeMaxTargets = 0,
		aoeDamageRatio = 0,
		counters = "Infantry",
	},
	Mage = {
		id = "Mage",
		hp = 75,
		attack = 24,
		defense = 5,
		attackRange = 26,
		attackCooldown = 1.5,
		moveSpeed = 13,
		isRanged = true,
		aoeRadius = 10,
		aoeMaxTargets = 3,
		aoeDamageRatio = 0.50,
		counters = nil,
	},
}

-- 4 strictly positional formations: ZERO hidden damage/defense multipliers
CombatConfigV05.FORMATIONS = {
	Balanced = {
		id = "Balanced",
		spacing = 4.0,
		frontlineDepth = 4.0,
		rangedDepth = -4.0,
		damageMultiplier = 1.0,
		defenseMultiplier = 1.0,
	},
	Defensive = {
		id = "Defensive",
		spacing = 3.0,
		frontlineDepth = 2.0,
		rangedDepth = -6.0,
		damageMultiplier = 1.0,
		defenseMultiplier = 1.0,
	},
	Offensive = {
		id = "Offensive",
		spacing = 4.5,
		frontlineDepth = 7.0,
		rangedDepth = -2.0,
		damageMultiplier = 1.0,
		defenseMultiplier = 1.0,
	},
	Scattered = {
		id = "Scattered",
		spacing = 8.0,
		frontlineDepth = 5.0,
		rangedDepth = -5.0,
		damageMultiplier = 1.0,
		defenseMultiplier = 1.0,
	},
}

-- 7 combat contexts
CombatConfigV05.COMBAT_CONTEXTS = {
	WorldCombat = { realUnitLoss = true, allowAutoReplenish = true },
	WorldBoss = { realUnitLoss = true, allowAutoReplenish = true },
	Conquest = { realUnitLoss = true, allowAutoReplenish = true },
	AncientCitadel = { realUnitLoss = true, allowAutoReplenish = true },
	Encounter = { realUnitLoss = false, allowAutoReplenish = false },
	ArmyDuel = { realUnitLoss = false, allowAutoReplenish = false },
	CollectionArena = { realUnitLoss = false, allowAutoReplenish = false },
}

-- 8 RTS army commands
CombatConfigV05.COMMANDS = {
	Move = { id = "Move", resetsAttackOrder = false },
	AttackMove = { id = "AttackMove", resetsAttackOrder = false },
	FocusTarget = { id = "FocusTarget", resetsAttackOrder = false },
	FollowKing = { id = "FollowKing", resetsAttackOrder = false },
	Hold = { id = "Hold", resetsAttackOrder = true },
	Stop = { id = "Stop", resetsAttackOrder = true },
	Guard = { id = "Guard", resetsAttackOrder = false },
	Return = { id = "Return", resetsAttackOrder = true },
}

function CombatConfigV05.GetCounterMultiplier(attackerClass: string, defenderClass: string): number
	local def = CombatConfigV05.CLASSES[attackerClass]
	if def and def.counters == defenderClass then
		return 1.0 + CombatConfigV05.COUNTER_BONUS
	end
	return 1.0
end

return CombatConfigV05
