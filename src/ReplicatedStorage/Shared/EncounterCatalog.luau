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

-- Shared Boss Abilities registry (G6.2: common & extensible across BanditLeader, TowerGuardian, future bosses; provisional)
EncounterCatalog.BOSS_ABILITIES = {
	GroundSlam = {
		id = "GroundSlam",
		displayName = "Yer Sarsıntısı",
		kind = "TelegraphedAoE",
		telegraphDuration = 1.0, -- 1s visual pre-warning; player can dodge out of 6-stud radius
		radius = 6.0,
		triggerRange = 10.0,
		damage = 18,
		cooldown = 8.0,
		provisional = true,
	},
	Enrage50 = {
		id = "Enrage50",
		displayName = "Öfke Fazı",
		kind = "HealthThresholdPhase",
		hpThresholdRatio = 0.50, -- Triggers strictly once below 50% HP
		damageMult = 1.25,
		attackSpeedBonus = 0.15,
		provisional = true,
	},
	-- G8.3 Shared World Boss telegraphed AoE ability (reuses G6 BossAbility schema; provisional)
	GolemQuake = {
		id = "GolemQuake",
		displayName = "Taş Sarsıntısı",
		kind = "TelegraphedAoE",
		telegraphDuration = 1.5, -- 1.5s pre-warning ring; players can dodge out of 8-stud radius
		radius = 8.0,
		triggerRange = 12.0,
		damage = 25,
		cooldown = 10.0,
		provisional = true,
	},
}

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
		bossAbilities = { "GroundSlam", "Enrage50" },
		bodyColor = Color3.fromRGB(98, 24, 34),
		size = Vector3.new(3.4, 4.2, 3.0),
		provisional = true,
	},
	TowerGuardian = {
		id = "TowerGuardian",
		name = "Kule Muhafızı",
		maxHp = 320,
		damage = 14,
		attackInterval = 2.2,
		range = 7.0,
		moveSpeed = 8.5,
		isBoss = true,
		bossAbilities = { "GroundSlam", "Enrage50" },
		bodyColor = Color3.fromRGB(72, 42, 118),
		size = Vector3.new(3.8, 4.6, 3.4),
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
					{ defId = "Bandit", offset = Vector3.new(-10, 0.5, -6) },
					{ defId = "Bandit", offset = Vector3.new(10, 0.5, -12) },
					{ defId = "Bandit", offset = Vector3.new(0, 0.5, -18) },
				},
			},
			[2] = {
				name = "Aşama 2 · Elit Muhafızlar",
				spawns = {
					{ defId = "Bandit", offset = Vector3.new(-11, 0.5, -6) },
					{ defId = "Bandit", offset = Vector3.new(11, 0.5, -10) },
					{ defId = "Bandit", offset = Vector3.new(-6, 0.5, -16) },
					{ defId = "EliteBandit", offset = Vector3.new(6, 0.5, -20) },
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
	-- G6.2 Battle Tower (5 data-driven floors; extensible by appending to stages; all values provisional)
	BattleTower = {
		id = "BattleTower",
		kind = "BattleTower",
		displayName = "Savaş Kulesi",
		description = "5 katlı Savaş Kulesi. Her kattan sonra sonraki kata geç veya güvenle çık.",
		requirements = {
			minAge = 2,
			minMerge = 1,
		},
		reentryCooldown = 120,
		autoAdvanceStages = false, -- Explicit player choice per floor: AdvanceStage or LeaveEncounter
		stages = {
			[1] = {
				name = "Kat 1 · Kule Girişi",
				spawns = {
					{ defId = "Bandit", offset = Vector3.new(-8, 0.5, -10) },
					{ defId = "Bandit", offset = Vector3.new(8, 0.5, -10) },
				},
				floorReward = { Wood = 20, Stone = 15, Food = 15, Gold = 10, XP = 35, provisional = true },
			},
			[2] = {
				name = "Kat 2 · Haydut Devriyesi",
				spawns = {
					{ defId = "Bandit", offset = Vector3.new(-10, 0.5, -10) },
					{ defId = "Bandit", offset = Vector3.new(0, 0.5, -14) },
					{ defId = "Bandit", offset = Vector3.new(10, 0.5, -10) },
				},
				floorReward = { Wood = 25, Stone = 20, Food = 20, Gold = 15, XP = 45, provisional = true },
			},
			[3] = {
				name = "Kat 3 · Elit Savunma",
				spawns = {
					{ defId = "Bandit", offset = Vector3.new(-10, 0.5, -10) },
					{ defId = "Bandit", offset = Vector3.new(10, 0.5, -10) },
					{ defId = "EliteBandit", offset = Vector3.new(0, 0.5, -15) },
				},
				floorReward = { Wood = 30, Stone = 25, Food = 25, Gold = 20, XP = 55, provisional = true },
			},
			[4] = {
				name = "Kat 4 · İkiz Elitler",
				spawns = {
					{ defId = "EliteBandit", offset = Vector3.new(-8, 0.5, -12) },
					{ defId = "EliteBandit", offset = Vector3.new(8, 0.5, -12) },
				},
				floorReward = { Wood = 35, Stone = 30, Food = 30, Gold = 25, XP = 65, provisional = true },
			},
			[5] = {
				name = "Kat 5 · Kule Muhafızı",
				spawns = {
					{ defId = "TowerGuardian", offset = Vector3.new(0, 0.5, -12) },
				},
				floorReward = { Wood = 40, Stone = 35, Food = 35, Gold = 30, XP = 75, provisional = true },
			},
		},
		repeatFloorRewardMult = 0.50, -- Lower repeat floor reward on subsequent clears
		firstClearMilestone = {
			id = "BattleTower_Floor5",
			stageIndex = 5,
			Shards = 40,
			guaranteedEquip = true,
			equipDropTable = "EquipmentBanner",
			provisional = true,
		},
		repeatCompletionReward = {
			Shards = 5,
			equipDropChance = 0.15,
			equipDropTable = "EquipmentBanner",
			provisional = true,
		},
		provisional = true,
	},
}

return EncounterCatalog
