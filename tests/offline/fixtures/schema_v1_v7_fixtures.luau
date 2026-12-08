-- tests/offline/fixtures/schema_v1_v7_fixtures.luau
-- Synthetic, version-controlled Schema v1..v7 + edge-case fixture library for R3.0-F (zero real player data).
-- Used to lock v1->v7 migration invariants before R3.1/R3.2 Schema v8 work.

local FIXED_NOW = 1700000000

local Fixtures = {}
Fixtures.FIXED_NOW = FIXED_NOW

function Fixtures.BuildAll()
	return {
		v1_new_player = {
			schemaVersion = 1,
			age = 1,
			resources = { Wood = 50, Stone = 20, Food = 30 },
			buildings = {},
			workers = { { assignedResourceType = "Wood" } },
			lastSavedAt = FIXED_NOW - 120,
		},
		v1_advanced_player = {
			schemaVersion = 1,
			age = 2,
			resources = { Wood = 450, Stone = 320, Food = 280 },
			buildings = {
				{ id = "House_1", definitionId = "House", level = 2, gx = 2, gz = 2 },
				{ id = "Barracks_1", definitionId = "Barracks", level = 1, gx = 5, gz = 2 },
			},
			workers = {
				{ assignedResourceType = "Wood" },
				{ assignedResourceType = "Stone" },
				{ assignedResourceType = "Food" },
			},
			lastSavedAt = FIXED_NOW - 3600,
		},
		v2_combat_and_rng = {
			schemaVersion = 2,
			age = 2,
			resources = { Wood = 200, Stone = 150, Food = 120 },
			buildings = { { id = "House_1", definitionId = "House", level = 1 } },
			workers = {},
			combat = {
				campConquered = true,
				soldiers = { { id = "S_1", unitType = "Infantry", squadId = 1 } },
			},
			rng = {
				collection = { Standard = true, Economy = true },
				activeVariant = "Economy",
				shards = 35,
			},
			lastSavedAt = FIXED_NOW - 300,
		},
		v3_equipment = {
			schemaVersion = 3,
			age = 2,
			resources = { Wood = 180, Stone = 90, Food = 100 },
			rng = {
				collection = { Standard = true, WoodenSword = true, LeatherArmor = true, IronSword = true, IronArmor = true },
				activeVariant = "Standard",
				equipped = { Weapon = "IronSword", Armor = "IronArmor" },
				shards = 20,
			},
			lastSavedAt = FIXED_NOW - 180,
		},
		v4_skills = {
			schemaVersion = 4,
			age = 2,
			resources = { Wood = 220, Stone = 160, Food = 140 },
			civilizationSkills = { WoodGatherSpeed = 3, HouseCapacity = 1 },
			rng = {
				collection = { Standard = true, Military = true },
				activeVariant = "Military",
				shards = 45,
			},
			lastSavedAt = FIXED_NOW - 240,
		},
		v5_gold_passive = {
			schemaVersion = 5,
			age = 2,
			resources = { Wood = 300, Stone = 200, Food = 150, Gold = 85 },
			passiveIncome = { fractionalGold = 0.75 },
			civilizationSkills = { Taxation = 1, TaxEfficiency = 2 },
			lastSavedAt = FIXED_NOW - 100,
		},
		v6_defenses_and_camps = {
			schemaVersion = 6,
			age = 2,
			resources = { Wood = 400, Stone = 300, Food = 200, Gold = 120 },
			passiveIncome = { fractionalGold = 0.25 },
			camps = { { id = "Camp_1", definitionId = "LumberCamp", regionId = "SharedForest", active = true } },
			defenses = { { id = "Def_1", definitionId = "ArcherTower", regionId = "SharedForest" } },
			combat = { campConquered = true, soldiers = { { id = "S_2", unitType = "Archer", soldierVariantId = "StandardArcher" } } },
			lastSavedAt = FIXED_NOW - 90,
		},
		v7_g94_arena_full_collection = {
			schemaVersion = 7,
			saveRevision = 9,
			lastSavedAt = FIXED_NOW - 45,
			lastTransitionId = "MG_100",
			lastTransitionReason = "Merge",
			recentTransitionIds = { "NW_99", "MG_100" },
			persistentProfile = {
				mergeCount = 3,
				playerLevel = 14,
				playerXP = 320,
				highestTowerFloor = 5,
				encounterFirstClears = { BanditHideout = true, BattleTower_Floor5 = true },
				recentRewardIds = { "ENC_1", "WB_1" },
				recentDuelIds = { "ArmyDuel:D_1", "CollectionArena:A_1", "CollectionArena:A_2" },
				encounterCooldowns = { BanditHideout = FIXED_NOW + 60 },
				duelStats = { wins = 7, losses = 2, draws = 1 },
				arenaStats = { arenaWins = 11, arenaLosses = 4, arenaDraws = 2, arenaMatchesPlayed = 17 },
				permanentUnlocks = { Cavalry = true, Archer = true, Mage = true },
				rng = {
					collection = {
						Standard = true, Economy = true, Military = true,
						WoodenSword = true, LeatherArmor = true, RoyalSword = true, RoyalArmor = true,
						VillageKing = true, WarKing = true, RoyalKing = true,
						StandardWorker = true, MasterWorker = true,
						StandardInfantry = true, RoyalKnight = true,
						StandardCavalry = true, RoyalCavalry = true,
						StandardArcher = true, RoyalArcher = true,
						StandardMage = true, RoyalMage = true,
						StandardHouse = true, RoyalHouse = true,
						StandardLumberCamp = true, StandardMiningCamp = true,
						StandardArcherTower = true, RoyalArcherTower = true,
						StandardMageTower = true, RoyalMageTower = true,
					},
					activeVariant = "Military",
					activeKing = "RoyalKing",
					equipped = { Weapon = "RoyalSword", Armor = "RoyalArmor" },
					shards = 420,
				},
			},
			activeCivilization = {
				worldRunId = "World_F7",
				civilizationRunId = "Civ_F7",
				plotId = 2,
				age = 3,
				resources = { Wood = 500, Stone = 400, Food = 350, Gold = 250, IronOre = 95, Iron = 28 },
				passiveIncome = { fractionalGold = 0.5 },
				buildings = { { id = "Market_1", definitionId = "Market", level = 1 } },
				camps = { { id = "IronCamp_1", definitionId = "IronMiningCamp", regionId = "IronMine", active = true } },
				defenses = { { id = "MT_1", definitionId = "MageTower", buildingVariantId = "RoyalMageTower" } },
				civilizationSkills = { IronExtraction = 2, SmeltingEfficiency = 3, SmelterCapacity = 1 },
				productionJobs = {},
				workers = { { workerVariantId = "MasterWorker", assignedResourceType = "Food" } },
				combat = { campConquered = true, soldiers = { { id = "S_M1", unitType = "Mage", soldierVariantId = "RoyalMage" } } },
				worldBonuses = {},
				lastSavedAt = FIXED_NOW - 45,
				lastOfflineRewardedAt = 0,
				lastOfflineCivRunId = nil,
			},
		},
		v7_iron_smelter_pending_outputs = {
			schemaVersion = 7,
			saveRevision = 4,
			lastSavedAt = FIXED_NOW - 20,
			persistentProfile = {
				mergeCount = 1,
				playerLevel = 6,
				playerXP = 50,
				rng = {
					collection = { Standard = true, WoodenSword = true, LeatherArmor = true, VillageKing = true },
					activeVariant = "Standard",
					activeKing = "VillageKing",
					equipped = { Weapon = "WoodenSword", Armor = "LeatherArmor" },
					shards = 10,
				},
			},
			activeCivilization = {
				worldRunId = "World_Iron",
				civilizationRunId = "Civ_Iron",
				plotId = 1,
				age = 3,
				resources = { Wood = 120, Stone = 80, Food = 90, Gold = 60, IronOre = 42, Iron = 7 },
				buildings = {
					{ id = "Smelter_1", definitionId = "IronSmelter", level = 1, gx = 3, gz = 3 },
					{ id = "Smelter_2", definitionId = "IronSmelter", level = 1, gx = 6, gz = 3 },
				},
				productionJobs = {
					buildings = {
						Smelter_1 = {
							recipeId = "SmeltIron",
							state = "OutputPending",
							remainingDuration = 0,
							completedCount = 4,
							pendingJobId = "Civ_Iron:Smelter_1:5",
							pendingOutputs = { Iron = 1 },
							lastDeliveredJobId = "Civ_Iron:Smelter_1:4",
							jobSeq = 5,
						},
						Smelter_2 = {
							recipeId = "SmeltIron",
							state = "Running",
							remainingDuration = 6.5,
							completedCount = 2,
							jobSeq = 3,
						},
					},
					deliveredJobIds = { "Civ_Iron:Smelter_1:1", "Civ_Iron:Smelter_1:2", "Civ_Iron:Smelter_1:3", "Civ_Iron:Smelter_1:4" },
				},
				workers = {},
				combat = { campConquered = false, soldiers = {} },
				lastSavedAt = FIXED_NOW - 20,
				lastOfflineRewardedAt = 0,
			},
		},
		v7_missing_f10_starters = {
			schemaVersion = 7,
			lastSavedAt = FIXED_NOW - 30,
			persistentProfile = {
				mergeCount = 2,
				playerLevel = 3,
				playerXP = 15,
				rng = {
					-- Intentionally omits StandardArcher, StandardMage, StandardArcherTower, StandardMageTower (F10 fixture)
					collection = {
						Standard = true, WoodenSword = true, LeatherArmor = true, VillageKing = true,
						StandardWorker = true, StandardInfantry = true, StandardCavalry = true,
						StandardHouse = true, StandardLumberCamp = true, StandardMiningCamp = true,
						RoyalKnight = true, UnknownFutureItem_X = true,
					},
					activeVariant = "Standard",
					activeKing = "VillageKing",
					equipped = { Weapon = "WoodenSword", Armor = "LeatherArmor" },
					shards = 55,
				},
			},
			activeCivilization = {
				worldRunId = "W_F10",
				civilizationRunId = "C_F10",
				age = 2,
				resources = { Wood = 10, Stone = 10, Food = 10, Gold = 10, IronOre = 0, Iron = 0 },
				workers = {},
				lastSavedAt = FIXED_NOW - 30,
			},
		},
		v7_corrupt_and_missing_fields = {
			schemaVersion = 7,
			lastSavedAt = FIXED_NOW - 10,
			persistentProfile = {
				mergeCount = -9,
				playerLevel = 999,
				playerXP = 400,
				highestTowerFloor = -2,
				encounterFirstClears = { BanditHideout = true, badBool = false, [""] = true },
				recentRewardIds = (function()
					local t = {}
					for i = 1, 40 do table.insert(t, "R_" .. tostring(i)) end
					return t
				end)(),
				recentDuelIds = { "ArmyDuel:D1", "ArmyDuel:D1", "", "CollectionArena:A1" },
				encounterCooldowns = { BanditHideout = FIXED_NOW + 30.8, neg = -10, nan = 0 / 0 },
				duelStats = { wins = -1, losses = 0 / 0, draws = 3.7 },
				arenaStats = { arenaWins = 2, arenaLosses = 3, arenaDraws = 1, arenaMatchesPlayed = 1 },
				permanentUnlocks = { Cavalry = true, badUnlock = false },
				rng = {
					collection = { LegacyEventSkin_01 = true, FakeFalse = false },
					activeVariant = "UnownedEconomy",
					activeKing = "NonExistentKing",
					equipped = { Weapon = "RoyalSword", Armor = "FakeArmor" }, -- RoyalSword not in collection -> must fallback
					shards = -100,
				},
			},
			activeCivilization = {
				age = 99, -- clamped to #Config.AGES (3)
				resources = { Wood = "bad", Stone = 15 },
				lastSavedAt = FIXED_NOW - 10,
			},
		},
		v99_unsupported_future = {
			schemaVersion = 99,
			futurePayload = { kingdomId = "K_FUTURE" },
		},
		corrupt_non_table = "not_a_valid_save_table",
	}
end

return Fixtures
