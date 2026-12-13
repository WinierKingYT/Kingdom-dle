--!strict
-- DefenseConfigV05.luau
-- R13 (A33-A35): Walls, gates, wall tower slots, and NPC Raid lifecycle
-- parameters (U16 provisional, isolated).

local DefenseConfigV05 = {}

DefenseConfigV05.PROVISIONAL_UNAPPROVED = true
DefenseConfigV05.ENABLED_IN_PRODUCTION = false
DefenseConfigV05.SCHEMA_TARGET = 8

-- Wall material stages (whole-wall upgrade, never exceeds Keep level)
DefenseConfigV05.WALL_TIERS = {
	{ name = "Wood", minLevel = 1, maxLevel = 5, baseHp = 400, hpPerLevel = 150, towerSlots = 2 },
	{ name = "Stone", minLevel = 6, maxLevel = 12, baseHp = 1400, hpPerLevel = 280, towerSlots = 4 },
	{ name = "Castle", minLevel = 13, maxLevel = 20, baseHp = 3800, hpPerLevel = 450, towerSlots = 6 },
}

DefenseConfigV05.GATE_PERMISSIONS = {
	OwnerOnly = true,
	Allies = true,
	Open = true,
}

DefenseConfigV05.REPAIR_WOOD_PER_100_HP = 12
DefenseConfigV05.REPAIR_STONE_PER_100_HP = 8

-- NPC Raid lifecycle (U16 provisional)
DefenseConfigV05.RAID_STATES = {
	Scheduled = "Scheduled",
	Warning = "Warning",
	Active = "Active",
	Won = "Won",
	Lost = "Lost",
	Cancelled = "Cancelled",
}

DefenseConfigV05.RAID_TARGETS = {
	MainVillage = true,
	ExternalCamp = true,
	ConqueredTerritory = true,
}

DefenseConfigV05.WARNING_SECONDS = 30
DefenseConfigV05.MERGE_PROTECTION_SECONDS = 600 -- Never extended on rejoin (A35)
DefenseConfigV05.MAIN_VILLAGE_RESOURCE_LOSS_CAP_RATIO = 0.15 -- Max 15% of normal resources on loss
DefenseConfigV05.MAIN_VILLAGE_WALL_DAMAGE_CAP_RATIO = 0.35 -- Max 35% of wall maxHp on loss
DefenseConfigV05.MAIN_VILLAGE_CAN_BE_LOST = false -- Main village NEVER lost (A33)
DefenseConfigV05.NIGHT_RAID_CHANCE_MULTIPLIER = 1.35 -- U16 provisional
DefenseConfigV05.ACTIVE_RAID_DISCONNECT_POLICY = "AutoDefendThenResolve" -- U16 provisional

function DefenseConfigV05.GetWallTierForLevel(level: number): { [string]: any }
	local lv = math.max(1, math.floor(level))
	for _, tier in ipairs(DefenseConfigV05.WALL_TIERS) do
		if lv >= tier.minLevel and lv <= tier.maxLevel then
			return tier
		end
	end
	return DefenseConfigV05.WALL_TIERS[#DefenseConfigV05.WALL_TIERS]
end

function DefenseConfigV05.GetWallMaxHp(level: number): number
	if level <= 0 then
		return 0
	end
	local tier = DefenseConfigV05.GetWallTierForLevel(level)
	return tier.baseHp + (level - tier.minLevel) * tier.hpPerLevel
end

function DefenseConfigV05.GetWallUpgradeCost(targetLevel: number): { [string]: number }
	local lv = math.max(1, math.floor(targetLevel))
	return {
		Wood = 60 + lv * 35,
		Stone = 45 + lv * 30,
		Gold = 25 + lv * 20,
	}
end

function DefenseConfigV05.GetWallUpgradeDuration(targetLevel: number): number
	return 20 + math.max(1, math.floor(targetLevel)) * 10
end

return DefenseConfigV05
