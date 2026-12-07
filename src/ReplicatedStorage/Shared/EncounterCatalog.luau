-- ReplicatedStorage/Shared/EncounterCatalog.luau
-- G6.1 Data-Driven Encounter Definitions: Arenas, Enemies, Dungeons (all values provisional)

local EncounterCatalog = {}

-- Physically separated combat arenas outside open-world [-180, 180] bounds (zero uncontrolled world expansion)
EncounterCatalog.ARENA = {
	MAX_SLOTS = 4,
	BASE_X = 480,
	SLOT_SPACING_X = 120,
	BASE_Z = 0,
	HALF_SIZE = 22, -- Walkable interior half-size (44x44 inside 48x48 walled platform)
	WALL_OFFSET = 24,
	KING_SPAWN_OFFSET = Vector3.new(0, 0.5, 14),
	provisional = true,
}

-- Shared Boss Abilities registry (populated in G6.2)
EncounterCatalog.BOSS_ABILITIES = {}

-- Encounter-only enemies (logically separated from open-world Config.ENEMIES; zero open-world loot/respawn)
EncounterCatalog.ENEMIES = {
	Bandit = {
		id = "Bandit",
		name = "Haydut",
		maxHp = 50,
		damage = 6,
		attackInterval = 1.8,
		range = 5.5,
		moveSpeed = 9.0,
		isBoss = false,
		bodyColor = Color3.fromRGB(168, 72, 58),
		size = Vector3.new(2.2, 2.8, 1.8),
		provisional = true,
	},
	EliteBandit = {
		id = "EliteBandit",
		name = "Elit Haydut",
		maxHp = 100,
		damage = 10,
		attackInterval = 2.0,
		range = 6.0,
		moveSpeed = 9.5,
		isBoss = false,
		bodyColor = Color3.fromRGB(132, 38, 42),
		size = Vector3.new(2.6, 3.2, 2.2),
		provisional = true,
	},
	BanditLeader = {
		id = "BanditLeader",
		name = "Haydut Lideri",
		maxHp = 240,
		damage = 12,
		attackInterval = 2.2,
		range = 6.5,
		moveSpeed = 8.5,
		isBoss = true,
		bossAbilities = {}, -- Wired in G6.2
		bodyColor = Color3.fromRGB(98, 24, 34),
		size = Vector3.new(3.4, 4.2, 3.0),
		provisional = true,
	},
}

EncounterCatalog.ENCOUNTERS = {
	BanditHideout = {
		id = "BanditHideout",
		kind = "Dungeon",
		displayName = "Haydut Sığınağı",
		description = "3 aşamalı ilk zindan. Kral ile haydutları ve Haydut Lideri'ni yen.",
		requirements = {
			minAge = 2,
			minMerge = 0,
		},
		reentryCooldown = 120, -- Provisional 120s re-entry cooldown
		autoAdvanceStages = true,
		stageAdvanceDelay = 1.0,
		stages = {
			[1] = {
				name = "Aşama 1 · Haydut Nöbetçileri",
				spawns = {
					{ defId = "Bandit", offset = Vector3.new(-10, 0.5, -10) },
					{ defId = "Bandit", offset = Vector3.new(0, 0.5, -14) },
					{ defId = "Bandit", offset = Vector3.new(10, 0.5, -10) },
				},
			},
			[2] = {
				name = "Aşama 2 · Elit Muhafızlar",
				spawns = {
					{ defId = "Bandit", offset = Vector3.new(-12, 0.5, -10) },
					{ defId = "Bandit", offset = Vector3.new(12, 0.5, -10) },
					{ defId = "Bandit", offset = Vector3.new(-5, 0.5, -15) },
					{ defId = "EliteBandit", offset = Vector3.new(5, 0.5, -15) },
				},
			},
			[3] = {
				name = "Aşama 3 · Haydut Lideri",
				spawns = {
					{ defId = "BanditLeader", offset = Vector3.new(0, 0.5, -12) },
				},
			},
		},
		completionReward = {
			Wood = 60,
			Stone = 40,
			Food = 30,
			Gold = 25,
			Shards = 15,
			XP = 100,
			equipDropChance = 0.25,
			equipDropTable = "EquipmentBanner",
			provisional = true,
		},
		provisional = true,
	},
}

return EncounterCatalog
