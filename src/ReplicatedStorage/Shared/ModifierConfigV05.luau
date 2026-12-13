-- ReplicatedStorage/Shared/ModifierConfigV05.luau
-- R9 (A23): Versioned V0.5 Contextual Bonus Allowlist, Permanent/Temp Caps & Calculation Order Config.
-- Pure standalone module: zero require(), zero DataStore calls, never modifies active Schema v7 ModifierService.
-- CRITICAL: U11 numerical caps & stacking order below are PROVISIONAL_UNAPPROVED = true and ENABLED_IN_PRODUCTION = false.

local ModifierConfigV05 = {}

ModifierConfigV05.CONFIG_VERSION = "V0.5-R9-PROVISIONAL-U11"
ModifierConfigV05.PROVISIONAL_UNAPPROVED = true
ModifierConfigV05.ENABLED_IN_PRODUCTION = false

-- 9 Distinct Modifier Contexts (R9 §11)
ModifierConfigV05.CONTEXTS = {
	VillageEconomy = "VillageEconomy",
	OfflineEconomy = "OfflineEconomy",
	WorldCombat = "WorldCombat",
	WorldBoss = "WorldBoss",
	Conquest = "Conquest",
	AncientCitadel = "AncientCitadel",
	Encounter = "Encounter",
	ArmyDuel = "ArmyDuel",
	CollectionArena = "CollectionArena",
}

-- Strict Context Source Allowlists:
-- CollectionArena: ONLY Base + Variant + CollectionStage (zero Race/Skill/King/Equip/Buff/GamePass leak!)
-- OfflineEconomy: excludes TempBuff, ExternalCamp, Territory, AncientCitadel, KingAura; allows verified EconomicGamePass!
-- AncientCitadel / ArmyDuel / CollectionArena: PaidDamage = false!
ModifierConfigV05.CONTEXT_ALLOWLIST = {
	VillageEconomy = {
		Base = true, Variant = true, CollectionStage = true, Race = true, SkillTree = true,
		King = true, KingAura = true, Equipment = true, SetBonus = true, Monument = true,
		Territory = true, AncientCitadel = true, TempBuff = true, EconomicGamePass = true,
	},
	OfflineEconomy = {
		Base = true, Variant = true, CollectionStage = true, Race = true, SkillTree = true,
		SetBonus = true, Monument = true, EconomicGamePass = true,
	},
	WorldCombat = {
		Base = true, Variant = true, CollectionStage = true, Race = true, SkillTree = true,
		King = true, KingAura = true, Equipment = true, SetBonus = true, Monument = true,
		Territory = true, TempBuff = true, DamageGamePass = true,
	},
	WorldBoss = {
		Base = true, Variant = true, CollectionStage = true, Race = true, SkillTree = true,
		King = true, KingAura = true, Equipment = true, SetBonus = true, Monument = true,
		Territory = true, TempBuff = true, DamageGamePass = true, -- Paid damage capped separately below!
	},
	Conquest = {
		Base = true, Variant = true, CollectionStage = true, Race = true, SkillTree = true,
		King = true, KingAura = true, Equipment = true, SetBonus = true, Monument = true,
		Territory = true, TempBuff = true, DamageGamePass = true,
	},
	AncientCitadel = {
		Base = true, Variant = true, CollectionStage = true, Race = true, SkillTree = true,
		King = true, KingAura = true, Equipment = true, SetBonus = true, Monument = true,
		TempBuff = true, -- PaidDamageGamePass strictly EXCLUDED (R09-10)!
	},
	Encounter = {
		Base = true, Variant = true, CollectionStage = true, Race = true, SkillTree = true,
		King = true, KingAura = true, Equipment = true, SetBonus = true, Monument = true,
		TempBuff = true, DamageGamePass = true,
	},
	ArmyDuel = {
		Base = true, Variant = true, CollectionStage = true, Race = true, SkillTree = true,
		King = true, KingAura = true, Equipment = true, SetBonus = true, Monument = true,
		-- TempBuff & PaidDamage strictly EXCLUDED!
	},
	CollectionArena = {
		Base = true, Variant = true, CollectionStage = true,
		-- Race, SkillTree, King, KingAura, Equipment, SetBonus, Monument, Territory, TempBuff, GamePass ALL EXCLUDED!
	},
}

-- Provisional U11 Stacking Order & Caps
ModifierConfigV05.CALC_ORDER = "AdditivePermanent_Then_MultiplicativeTemp"
ModifierConfigV05.PERMANENT_COMBAT_CAP = 1.50 -- +150% max permanent combat bonus
ModifierConfigV05.PERMANENT_ECONOMY_CAP = 2.00 -- +200% max permanent economy bonus
ModifierConfigV05.TEMP_BUFF_CAP = 1.00 -- +100% max temporary buff multiplier
ModifierConfigV05.WORLD_BOSS_PAID_DAMAGE_CAP = 0.20 -- +20% max paid damage bonus vs World Boss (R09-10)
ModifierConfigV05.KING_AURA_RANGE_STUDS = 24

ModifierConfigV05.COMBAT_STATS = {
	soldierHp = true,
	soldierDamage = true,
	soldierDefense = true,
	attackSpeed = true,
	moveSpeed = true,
	kingDamage = true,
	auraDamage = true,
}

return ModifierConfigV05
