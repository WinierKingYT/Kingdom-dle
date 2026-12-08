-- ReplicatedStorage/Shared/ContentCatalog.luau
-- G5.0 Unified Data-Driven Content Catalog, Rarity Definitions & RNG Table Registry
-- Categories: KeepVariant, King, WorkerVariant, Weapon, Armor (SoldierVariant & BuildingVariant reserved for G5.3/G5.4)

local ContentCatalog = {}

ContentCatalog.RARITIES = {
	Common = { id = "Common", displayName = "Yaygın", color = Color3.fromRGB(168, 178, 192), order = 1 },
	Uncommon = { id = "Uncommon", displayName = "Sıradışı", color = Color3.fromRGB(78, 196, 108), order = 2 },
	Rare = { id = "Rare", displayName = "Nadir", color = Color3.fromRGB(72, 146, 236), order = 3 },
	Epic = { id = "Epic", displayName = "Destansı", color = Color3.fromRGB(172, 82, 232), order = 4 },
	Legendary = { id = "Legendary", displayName = "Efsanevi", color = Color3.fromRGB(246, 184, 52), order = 5 },
	Mythic = { id = "Mythic", displayName = "Efsunlu", color = Color3.fromRGB(242, 74, 118), order = 6 },
	Secret = { id = "Secret", displayName = "Gizli", color = Color3.fromRGB(72, 236, 224), order = 7 },
}

-- Existing Keep Variants (IDs & modifiers strictly preserved)
ContentCatalog.KEEP_VARIANTS = {
	Standard = {
		id = "Standard",
		category = "KeepVariant",
		baseType = "Keep",
		name = "Standart Yerleşim",
		displayName = "Standart Yerleşim",
		description = "Dengeli başlangıç ana kalesi.",
		rarity = "Common",
		weight = 60,
		shardUnlockCost = 0,
		bonusText = "Standart",
		bannerColor = Color3.fromRGB(224, 72, 72),
		visualRef = { bannerColor = Color3.fromRGB(224, 72, 72) },
		modifiers = { productionMult = 1.0, soldierCostMult = 1.0 },
		unlockRequirements = {},
		enabled = true,
	},
	Economy = {
		id = "Economy",
		category = "KeepVariant",
		baseType = "Keep",
		name = "Ekonomi Yerleşimi",
		displayName = "Ekonomi Yerleşimi",
		description = "Doğal kaynak teslimatlarını +%25 artırır.",
		rarity = "Rare",
		weight = 25,
		shardUnlockCost = 100,
		bonusText = "+%25 Üretim",
		bannerColor = Color3.fromRGB(64, 198, 96),
		visualRef = { bannerColor = Color3.fromRGB(64, 198, 96) },
		modifiers = { productionMult = 1.25, soldierCostMult = 1.0 },
		unlockRequirements = {},
		enabled = true,
	},
	Military = {
		id = "Military",
		category = "KeepVariant",
		baseType = "Keep",
		name = "Askeri Yerleşim",
		displayName = "Askeri Yerleşim",
		description = "Asker eğitim maliyetini %20 azaltır.",
		rarity = "Epic",
		weight = 15,
		shardUnlockCost = 150,
		bonusText = "-%20 Asker Maliyeti",
		bannerColor = Color3.fromRGB(168, 64, 224),
		visualRef = { bannerColor = Color3.fromRGB(168, 64, 224) },
		modifiers = { productionMult = 1.0, soldierCostMult = 0.8 },
		unlockRequirements = {},
		enabled = true,
	},
}

-- Existing Equipment (IDs & combat bonuses strictly preserved)
ContentCatalog.EQUIPMENT = {
	WoodenSword = {
		id = "WoodenSword",
		category = "Weapon",
		baseType = "Weapon",
		name = "Tahta Kılıç",
		displayName = "Tahta Kılıç",
		description = "Başlangıç kral silahı.",
		rarity = "Common",
		bonusText = "+0 Hasar",
		kingDamageBonus = 0,
		modifiers = { kingDamageBonus = 0 },
		shardUnlockCost = 0,
		unlockRequirements = {},
		enabled = true,
	},
	IronSword = {
		id = "IronSword",
		category = "Weapon",
		baseType = "Weapon",
		name = "Demir Kılıç",
		displayName = "Demir Kılıç",
		description = "Kralın saldırı hasarını +8 artırır.",
		rarity = "Rare",
		bonusText = "+8 Hasar",
		kingDamageBonus = 8,
		modifiers = { kingDamageBonus = 8 },
		shardUnlockCost = 60,
		unlockRequirements = {},
		enabled = true,
	},
	RoyalSword = {
		id = "RoyalSword",
		category = "Weapon",
		baseType = "Weapon",
		name = "Kraliyet Kılıcı",
		displayName = "Kraliyet Kılıcı",
		description = "Kralın saldırı hasarını +18 artırır.",
		rarity = "Epic",
		bonusText = "+18 Hasar",
		kingDamageBonus = 18,
		modifiers = { kingDamageBonus = 18 },
		shardUnlockCost = 140,
		unlockRequirements = {},
		enabled = true,
	},
	LeatherArmor = {
		id = "LeatherArmor",
		category = "Armor",
		baseType = "Armor",
		name = "Deri Zırh",
		displayName = "Deri Zırh",
		description = "Başlangıç kral zırhı.",
		rarity = "Common",
		bonusText = "+0 Can · 0 Sav",
		kingMaxHpBonus = 0,
		kingDefense = 0,
		modifiers = { kingMaxHpBonus = 0, kingDefense = 0 },
		shardUnlockCost = 0,
		unlockRequirements = {},
		enabled = true,
	},
	IronArmor = {
		id = "IronArmor",
		category = "Armor",
		baseType = "Armor",
		name = "Demir Zırh",
		displayName = "Demir Zırh",
		description = "Kralın canını +30, savunmasını +2 artırır.",
		rarity = "Rare",
		bonusText = "+30 Can · 2 Sav",
		kingMaxHpBonus = 30,
		kingDefense = 2,
		modifiers = { kingMaxHpBonus = 30, kingDefense = 2 },
		shardUnlockCost = 60,
		unlockRequirements = {},
		enabled = true,
	},
	RoyalArmor = {
		id = "RoyalArmor",
		category = "Armor",
		baseType = "Armor",
		name = "Kraliyet Zırhı",
		displayName = "Kraliyet Zırhı",
		description = "Kralın canını +70, savunmasını +4 artırır.",
		rarity = "Epic",
		bonusText = "+70 Can · 4 Sav",
		kingMaxHpBonus = 70,
		kingDefense = 4,
		modifiers = { kingMaxHpBonus = 70, kingDefense = 4 },
		shardUnlockCost = 140,
		unlockRequirements = {},
		enabled = true,
	},
}

-- G5.1 King Collection (provisional balance values)
ContentCatalog.KINGS = {
	VillageKing = {
		id = "VillageKing",
		category = "King",
		baseType = "King",
		order = 1,
		name = "Köy Kralı",
		displayName = "Köy Kralı",
		description = "Her oyuncuya ücretsiz verilen başlangıç kralı.",
		rarity = "Common",
		bonusText = "Standart Kral",
		visualRef = { robeColor = Color3.fromRGB(118, 48, 178), crownColor = Color3.fromRGB(242, 198, 48) },
		modifiers = {},
		unlockRequirements = {},
		shardUnlockCost = 0,
		enabled = true,
		provisional = true,
	},
	ForestKing = {
		id = "ForestKing",
		category = "King",
		baseType = "King",
		order = 2,
		name = "Orman Kralı",
		displayName = "Orman Kralı",
		description = "NPC oduncularına +%10 odun toplama hızı kazandırır.",
		rarity = "Uncommon",
		bonusText = "+%10 Odun Hızı",
		visualRef = { robeColor = Color3.fromRGB(42, 136, 68), crownColor = Color3.fromRGB(178, 232, 118) },
		modifiers = { woodGatherSpeed = 0.10 },
		unlockRequirements = {},
		shardUnlockCost = 40,
		enabled = true,
		provisional = true,
	},
	MinerKing = {
		id = "MinerKing",
		category = "King",
		baseType = "King",
		order = 3,
		name = "Maden Kralı",
		displayName = "Maden Kralı",
		description = "NPC madencilerine +%15 taş toplama hızı kazandırır.",
		rarity = "Rare",
		bonusText = "+%15 Maden Hızı",
		visualRef = { robeColor = Color3.fromRGB(58, 98, 168), crownColor = Color3.fromRGB(168, 214, 255) },
		modifiers = { miningSpeed = 0.15 },
		unlockRequirements = {},
		shardUnlockCost = 80,
		enabled = true,
		provisional = true,
	},
	MerchantKing = {
		id = "MerchantKing",
		category = "King",
		baseType = "King",
		order = 4,
		name = "Tüccar Kral",
		displayName = "Tüccar Kral",
		description = "Vergi Sistemi açıldıktan sonra pasif Altın gelirini +%15 artırır.",
		rarity = "Epic",
		bonusText = "+%15 Pasif Altın",
		visualRef = { robeColor = Color3.fromRGB(186, 134, 38), crownColor = Color3.fromRGB(255, 228, 92) },
		modifiers = { passiveGoldBonus = 0.15 },
		unlockRequirements = {},
		shardUnlockCost = 140,
		enabled = true,
		provisional = true,
	},
	WarKing = {
		id = "WarKing",
		category = "King",
		baseType = "King",
		order = 5,
		name = "Savaş Kralı",
		displayName = "Savaş Kralı",
		description = "Tüm NPC askerlerinin hasarını +%15 artırır.",
		rarity = "Epic",
		bonusText = "+%15 Asker Hasarı",
		visualRef = { robeColor = Color3.fromRGB(178, 46, 46), crownColor = Color3.fromRGB(255, 146, 72) },
		modifiers = { soldierDamageBonus = 0.15 },
		unlockRequirements = {},
		shardUnlockCost = 140,
		enabled = true,
		provisional = true,
	},
	RoyalKing = {
		id = "RoyalKing",
		category = "King",
		baseType = "King",
		order = 6,
		name = "Kraliyet Hükümdarı",
		displayName = "Kraliyet Hükümdarı",
		description = "Tüm işçilere +%10 toplama hızı ve tüm askerlere +%10 hasar verir.",
		rarity = "Legendary",
		bonusText = "+%10 Tüm Toplama · +%10 Asker Hasarı",
		visualRef = { robeColor = Color3.fromRGB(142, 38, 186), crownColor = Color3.fromRGB(255, 238, 132) },
		modifiers = { allGatherSpeed = 0.10, soldierDamageBonus = 0.10 },
		unlockRequirements = {},
		shardUnlockCost = 240,
		enabled = true,
		provisional = true,
	},
}

-- G5.2 Worker Collection (provisional balance & recruit cost values)
ContentCatalog.WORKER_VARIANTS = {
	StandardWorker = {
		id = "StandardWorker",
		category = "WorkerVariant",
		baseType = "Worker",
		order = 1,
		name = "Standart İşçi",
		displayName = "Standart İşçi",
		shortName = "Standart",
		description = "Ücretsiz başlangıç işçisi.",
		rarity = "Common",
		bonusText = "Standart İşçi",
		visualRef = { accentColor = Color3.fromRGB(224, 178, 72) },
		modifiers = {},
		recruitCost = { Wood = 0, Stone = 0, Food = 20, Gold = 0 },
		unlockRequirements = {},
		shardUnlockCost = 0,
		enabled = true,
		provisional = true,
	},
	SwiftLumberjack = {
		id = "SwiftLumberjack",
		category = "WorkerVariant",
		baseType = "Worker",
		order = 2,
		name = "Hızlı Oduncu",
		displayName = "Hızlı Oduncu",
		shortName = "Oduncu+",
		description = "Yalnızca odun toplarken +%15 hız kazanır.",
		rarity = "Uncommon",
		bonusText = "+%15 Odun Hızı",
		preferredResource = "Wood",
		visualRef = { accentColor = Color3.fromRGB(78, 214, 112) },
		modifiers = { woodGatherSpeed = 0.15 },
		recruitCost = { Wood = 15, Stone = 0, Food = 25, Gold = 0 },
		unlockRequirements = {},
		shardUnlockCost = 40,
		enabled = true,
		provisional = true,
	},
	StrongCarrier = {
		id = "StrongCarrier",
		category = "WorkerVariant",
		baseType = "Worker",
		order = 3,
		name = "Güçlü Taşıyıcı",
		displayName = "Güçlü Taşıyıcı",
		shortName = "Taşıyıcı+",
		description = "Sefer başına +2 ek kaynak taşır.",
		rarity = "Rare",
		bonusText = "+2 Taşıma Kapasitesi",
		visualRef = { accentColor = Color3.fromRGB(92, 162, 242) },
		modifiers = { carryCapacityBonus = 2 },
		recruitCost = { Wood = 20, Stone = 10, Food = 30, Gold = 0 },
		unlockRequirements = {},
		shardUnlockCost = 75,
		enabled = true,
		provisional = true,
	},
	ExpertMiner = {
		id = "ExpertMiner",
		category = "WorkerVariant",
		baseType = "Worker",
		order = 4,
		name = "Uzman Madenci",
		displayName = "Uzman Madenci",
		shortName = "Madenci+",
		description = "Yalnızca taş/maden toplarken +%35 hız kazanır.",
		rarity = "Epic",
		bonusText = "+%35 Maden Hızı",
		preferredResource = "Stone",
		visualRef = { accentColor = Color3.fromRGB(178, 96, 242) },
		modifiers = { miningSpeed = 0.35 },
		recruitCost = { Wood = 25, Stone = 20, Food = 35, Gold = 0 },
		unlockRequirements = {},
		shardUnlockCost = 120,
		enabled = true,
		provisional = true,
	},
	MasterWorker = {
		id = "MasterWorker",
		category = "WorkerVariant",
		baseType = "Worker",
		order = 5,
		name = "Usta İşçi",
		displayName = "Usta İşçi",
		shortName = "Usta",
		description = "Tüm kaynaklarda +%20 toplama hızı ve +2 taşıma kapasitesi sağlar.",
		rarity = "Legendary",
		bonusText = "+%20 Genel Hız · +2 Taşıma",
		visualRef = { accentColor = Color3.fromRGB(252, 196, 56) },
		modifiers = { allGatherSpeed = 0.20, carryCapacityBonus = 2 },
		recruitCost = { Wood = 40, Stone = 30, Food = 45, Gold = 0 },
		unlockRequirements = {},
		shardUnlockCost = 200,
		enabled = true,
		provisional = true,
	},
}

-- G5.3 Soldier Variant Collection (Infantry & Cavalry provisional values; weights kept strictly separate in TABLES)
ContentCatalog.SOLDIER_VARIANTS = {
	-- Infantry Variants (BaseType = Infantry)
	StandardInfantry = {
		id = "StandardInfantry",
		category = "SoldierVariant",
		baseType = "Infantry",
		isDefault = true,
		order = 1,
		name = "Standart Piyade",
		displayName = "Standart Piyade",
		shortName = "Standart",
		description = "Ücretsiz başlangıç piyadesi.",
		rarity = "Common",
		bonusText = "Temel Piyade",
		modifiers = {},
		trainingCostMultiplier = 1.00,
		unlockRequirements = {},
		shardUnlockCost = 0,
		visualRef = { armorColor = Color3.fromRGB(186, 52, 52) },
		enabled = true,
		provisional = true,
	},
	ShieldGuard = {
		id = "ShieldGuard",
		category = "SoldierVariant",
		baseType = "Infantry",
		order = 2,
		name = "Kalkan Muhafızı",
		displayName = "Kalkan Muhafızı",
		shortName = "Kalkan+",
		description = "Ağır zırhlı savunma piyadesi (+%20 Can).",
		rarity = "Uncommon",
		bonusText = "+%20 Can",
		modifiers = { healthBonus = 0.20 },
		trainingCostMultiplier = 1.15,
		unlockRequirements = {},
		shardUnlockCost = 40,
		visualRef = { armorColor = Color3.fromRGB(68, 162, 102) },
		enabled = true,
		provisional = true,
	},
	Berserker = {
		id = "Berserker",
		category = "SoldierVariant",
		baseType = "Infantry",
		order = 3,
		name = "Vahşi Savaşçı",
		displayName = "Vahşi Savaşçı",
		shortName = "Berserker",
		description = "Yüksek saldırı, düşük savunma (+%25 Hasar, -%10 Can).",
		rarity = "Rare",
		bonusText = "+%25 Hasar · -%10 Can",
		modifiers = { damageBonus = 0.25, healthBonus = -0.10 },
		trainingCostMultiplier = 1.25,
		unlockRequirements = {},
		shardUnlockCost = 80,
		visualRef = { armorColor = Color3.fromRGB(224, 96, 46) },
		enabled = true,
		provisional = true,
	},
	EliteInfantry = {
		id = "EliteInfantry",
		category = "SoldierVariant",
		baseType = "Infantry",
		order = 4,
		name = "Seçkin Piyade",
		displayName = "Seçkin Piyade",
		shortName = "Seçkin",
		description = "Dengeli elit savaşçı (+%20 Can, +%20 Hasar).",
		rarity = "Epic",
		bonusText = "+%20 Can · +%20 Hasar",
		modifiers = { healthBonus = 0.20, damageBonus = 0.20 },
		trainingCostMultiplier = 1.50,
		unlockRequirements = {},
		shardUnlockCost = 140,
		visualRef = { armorColor = Color3.fromRGB(156, 72, 218) },
		enabled = true,
		provisional = true,
	},
	RoyalKnight = {
		id = "RoyalKnight",
		category = "SoldierVariant",
		baseType = "Infantry",
		order = 5,
		name = "Kraliyet Şövalyesi",
		displayName = "Kraliyet Şövalyesi",
		shortName = "Şövalye",
		description = "Efsanevi yakın dövüş şövalyesi (+%30 Can, +%25 Hasar).",
		rarity = "Legendary",
		bonusText = "+%30 Can · +%25 Hasar",
		modifiers = { healthBonus = 0.30, damageBonus = 0.25 },
		trainingCostMultiplier = 1.75,
		unlockRequirements = {},
		shardUnlockCost = 240,
		visualRef = { armorColor = Color3.fromRGB(244, 186, 52) },
		enabled = true,
		provisional = true,
	},

	-- Cavalry Variants (BaseType = Cavalry, MinMerge = 1)
	StandardCavalry = {
		id = "StandardCavalry",
		category = "SoldierVariant",
		baseType = "Cavalry",
		isDefault = true,
		order = 6,
		name = "Standart Süvari",
		displayName = "Standart Süvari",
		shortName = "Standart",
		description = "Ücretsiz temel süvari (Merge 1 ve Ahır gerektirir).",
		rarity = "Common",
		bonusText = "Temel Süvari",
		modifiers = {},
		trainingCostMultiplier = 1.00,
		unlockRequirements = { minMerge = 1 },
		shardUnlockCost = 0,
		visualRef = { armorColor = Color3.fromRGB(204, 152, 52) },
		enabled = true,
		provisional = true,
	},
	ScoutCavalry = {
		id = "ScoutCavalry",
		category = "SoldierVariant",
		baseType = "Cavalry",
		order = 7,
		name = "Öncü Süvari",
		displayName = "Öncü Süvari",
		shortName = "Öncü+",
		description = "Hızlı müdahale süvarisi (+%20 Hareket Hızı).",
		rarity = "Uncommon",
		bonusText = "+%20 Hareket Hızı",
		modifiers = { moveSpeedBonus = 0.20 },
		trainingCostMultiplier = 1.15,
		unlockRequirements = { minMerge = 1 },
		shardUnlockCost = 45,
		visualRef = { armorColor = Color3.fromRGB(72, 196, 128) },
		enabled = true,
		provisional = true,
	},
	HeavyCavalry = {
		id = "HeavyCavalry",
		category = "SoldierVariant",
		baseType = "Cavalry",
		order = 8,
		name = "Ağır Süvari",
		displayName = "Ağır Süvari",
		shortName = "Ağır",
		description = "Zırhlı ağır süvari (+%30 Can, -%10 Hareket Hızı).",
		rarity = "Rare",
		bonusText = "+%30 Can · -%10 Hız",
		modifiers = { healthBonus = 0.30, moveSpeedBonus = -0.10 },
		trainingCostMultiplier = 1.25,
		unlockRequirements = { minMerge = 1 },
		shardUnlockCost = 90,
		visualRef = { armorColor = Color3.fromRGB(76, 134, 214) },
		enabled = true,
		provisional = true,
	},
	AssaultCavalry = {
		id = "AssaultCavalry",
		category = "SoldierVariant",
		baseType = "Cavalry",
		order = 9,
		name = "Hücum Süvarisi",
		displayName = "Hücum Süvarisi",
		shortName = "Hücum",
		description = "Yüksek darbeli hücum süvarisi (+%30 Hasar).",
		rarity = "Epic",
		bonusText = "+%30 Hasar",
		modifiers = { damageBonus = 0.30 },
		trainingCostMultiplier = 1.50,
		unlockRequirements = { minMerge = 1 },
		shardUnlockCost = 150,
		visualRef = { armorColor = Color3.fromRGB(174, 72, 224) },
		enabled = true,
		provisional = true,
	},
	RoyalCavalry = {
		id = "RoyalCavalry",
		category = "SoldierVariant",
		baseType = "Cavalry",
		order = 10,
		name = "Kraliyet Süvarisi",
		displayName = "Kraliyet Süvarisi",
		shortName = "Kraliyet",
		description = "Efsanevi kraliyet süvarisi (+%25 Can, +%20 Hasar, +%10 Hız).",
		rarity = "Legendary",
		bonusText = "+%25 Can · +%20 Hasar · +%10 Hız",
		modifiers = { healthBonus = 0.25, damageBonus = 0.20, moveSpeedBonus = 0.10 },
		trainingCostMultiplier = 1.75,
		unlockRequirements = { minMerge = 1 },
		shardUnlockCost = 260,
		visualRef = { armorColor = Color3.fromRGB(252, 206, 68) },
		enabled = true,
		provisional = true,
	},

	-- M2.2 Archer Variants (BaseType = Archer, MinMerge = 2)
	StandardArcher = {
		id = "StandardArcher",
		category = "SoldierVariant",
		baseType = "Archer",
		isDefault = true,
		order = 11,
		name = "Standart Okçu",
		displayName = "Standart Okçu",
		shortName = "Standart",
		description = "Ücretsiz temel okçu (Merge 2 ve Okçu Eğitim Merkezi gerektirir).",
		rarity = "Common",
		bonusText = "Temel Okçu",
		modifiers = {},
		trainingCostMultiplier = 1.00,
		unlockRequirements = { minMerge = 2 },
		shardUnlockCost = 0,
		visualRef = { armorColor = Color3.fromRGB(54, 148, 86) },
		enabled = true,
		provisional = true,
	},
	SwiftArcher = {
		id = "SwiftArcher",
		category = "SoldierVariant",
		baseType = "Archer",
		order = 12,
		name = "Çevik Okçu",
		displayName = "Çevik Okçu",
		shortName = "Çevik+",
		description = "Hızlı atış yapan menzilli okçu (+%20 Saldırı Hızı).",
		rarity = "Uncommon",
		bonusText = "+%20 Saldırı Hızı",
		modifiers = { attackSpeedBonus = 0.20 },
		trainingCostMultiplier = 1.15,
		unlockRequirements = { minMerge = 2 },
		shardUnlockCost = 45,
		visualRef = { armorColor = Color3.fromRGB(76, 198, 124) },
		enabled = true,
		provisional = true,
	},
	LongbowArcher = {
		id = "LongbowArcher",
		category = "SoldierVariant",
		baseType = "Archer",
		order = 13,
		name = "Uzun Yaylı Okçu",
		displayName = "Uzun Yaylı Okçu",
		shortName = "Uzun Yay",
		description = "Uzak mesafeden destek sağlayan okçu (+%25 Menzil).",
		rarity = "Rare",
		bonusText = "+%25 Menzil",
		modifiers = { rangeBonus = 0.25 },
		trainingCostMultiplier = 1.25,
		unlockRequirements = { minMerge = 2 },
		shardUnlockCost = 90,
		visualRef = { armorColor = Color3.fromRGB(68, 142, 224) },
		enabled = true,
		provisional = true,
	},
	Sharpshooter = {
		id = "Sharpshooter",
		category = "SoldierVariant",
		baseType = "Archer",
		order = 14,
		name = "Keskin Nişancı",
		displayName = "Keskin Nişancı",
		shortName = "Nişancı",
		description = "Ağır vuruşlu nişancı (+%30 Hasar, -%10 Saldırı Hızı).",
		rarity = "Epic",
		bonusText = "+%30 Hasar · -%10 Saldırı Hızı",
		modifiers = { damageBonus = 0.30, attackSpeedBonus = -0.10 },
		trainingCostMultiplier = 1.50,
		unlockRequirements = { minMerge = 2 },
		shardUnlockCost = 150,
		visualRef = { armorColor = Color3.fromRGB(168, 76, 224) },
		enabled = true,
		provisional = true,
	},
	RoyalArcher = {
		id = "RoyalArcher",
		category = "SoldierVariant",
		baseType = "Archer",
		order = 15,
		name = "Kraliyet Okçusu",
		displayName = "Kraliyet Okçusu",
		shortName = "Kraliyet",
		description = "Efsanevi kraliyet okçusu (+%20 Hasar, +%20 Menzil).",
		rarity = "Legendary",
		bonusText = "+%20 Hasar · +%20 Menzil",
		modifiers = { damageBonus = 0.20, rangeBonus = 0.20 },
		trainingCostMultiplier = 1.75,
		unlockRequirements = { minMerge = 2 },
		shardUnlockCost = 260,
		visualRef = { armorColor = Color3.fromRGB(248, 198, 56) },
		enabled = true,
		provisional = true,
	},

	-- M3.2 Mage Variants (BaseType = Mage, MinMerge = 3; no status effect engines)
	StandardMage = {
		id = "StandardMage",
		category = "SoldierVariant",
		baseType = "Mage",
		isDefault = true,
		order = 16,
		name = "Standart Büyücü",
		displayName = "Standart Büyücü",
		shortName = "Standart",
		description = "Ücretsiz temel alan hasarı büyücüsü (Merge 3 ve Büyücü Akademisi gerektirir).",
		rarity = "Common",
		bonusText = "Temel Büyücü",
		modifiers = {},
		trainingCostMultiplier = 1.00,
		unlockRequirements = { minMerge = 3 },
		shardUnlockCost = 0,
		visualRef = { armorColor = Color3.fromRGB(136, 72, 212) },
		enabled = true,
		provisional = true,
	},
	FireMage = {
		id = "FireMage",
		category = "SoldierVariant",
		baseType = "Mage",
		order = 17,
		name = "Ateş Büyücüsü",
		displayName = "Ateş Büyücüsü",
		shortName = "Ateş+",
		description = "Daha geniş patlama yarıçapı (+%25 Alan Yarıçapı).",
		rarity = "Uncommon",
		bonusText = "+%25 Alan Yarıçapı",
		modifiers = { splashRadiusBonus = 0.25 },
		trainingCostMultiplier = 1.15,
		unlockRequirements = { minMerge = 3 },
		shardUnlockCost = 50,
		visualRef = { armorColor = Color3.fromRGB(224, 92, 46) },
		enabled = true,
		provisional = true,
	},
	FrostMage = {
		id = "FrostMage",
		category = "SoldierVariant",
		baseType = "Mage",
		order = 18,
		name = "Buz Büyücüsü",
		displayName = "Buz Büyücüsü",
		shortName = "Buz+",
		description = "Uzak mesafeden büyü desteği (+%20 Menzil).",
		rarity = "Rare",
		bonusText = "+%20 Menzil",
		modifiers = { rangeBonus = 0.20 },
		trainingCostMultiplier = 1.25,
		unlockRequirements = { minMerge = 3 },
		shardUnlockCost = 100,
		visualRef = { armorColor = Color3.fromRGB(72, 168, 236) },
		enabled = true,
		provisional = true,
	},
	LightningMage = {
		id = "LightningMage",
		category = "SoldierVariant",
		baseType = "Mage",
		order = 19,
		name = "Yıldırım Büyücüsü",
		displayName = "Yıldırım Büyücüsü",
		shortName = "Yıldırım",
		description = "Hızlı büyü atışı (+%25 Saldırı Hızı).",
		rarity = "Epic",
		bonusText = "+%25 Saldırı Hızı",
		modifiers = { attackSpeedBonus = 0.25 },
		trainingCostMultiplier = 1.50,
		unlockRequirements = { minMerge = 3 },
		shardUnlockCost = 160,
		visualRef = { armorColor = Color3.fromRGB(168, 108, 248) },
		enabled = true,
		provisional = true,
	},
	RoyalMage = {
		id = "RoyalMage",
		category = "SoldierVariant",
		baseType = "Mage",
		order = 20,
		name = "Kraliyet Büyücüsü",
		displayName = "Kraliyet Büyücüsü",
		shortName = "Kraliyet",
		description = "Efsanevi büyücü (+%20 Hasar, +%25 Alan Yarıçapı).",
		rarity = "Legendary",
		bonusText = "+%20 Hasar · +%25 Alan",
		modifiers = { damageBonus = 0.20, splashRadiusBonus = 0.25 },
		trainingCostMultiplier = 1.75,
		unlockRequirements = { minMerge = 3 },
		shardUnlockCost = 280,
		visualRef = { armorColor = Color3.fromRGB(252, 202, 64) },
		enabled = true,
		provisional = true,
	},
}

-- G5.4 Building Variant Collection (House, LumberCamp, MiningCamp provisional values; weights kept strictly separate in TABLES)
ContentCatalog.BUILDING_VARIANTS = {
	-- House Variants (BaseType = House; all share HouseCapacity)
	StandardHouse = {
		id = "StandardHouse",
		category = "BuildingVariant",
		baseType = "House",
		isDefault = true,
		order = 1,
		name = "Standart Ev",
		displayName = "Standart Ev",
		shortName = "Standart",
		description = "Ücretsiz temel köy evi.",
		rarity = "Common",
		bonusText = "Temel Ev",
		modifiers = {},
		costMultiplier = 1.00,
		unlockRequirements = {},
		shardUnlockCost = 0,
		visualRef = { roofTint = Color3.fromRGB(186, 78, 62) },
		enabled = true,
		provisional = true,
	},
	FamilyHouse = {
		id = "FamilyHouse",
		category = "BuildingVariant",
		baseType = "House",
		order = 2,
		name = "Aile Evi",
		displayName = "Aile Evi",
		shortName = "Aile+",
		description = "Geniş aile konutu (+1 Nüfus kapasitesi, bir kez eklenir).",
		rarity = "Uncommon",
		bonusText = "+1 Nüfus",
		modifiers = { populationBonus = 1 },
		costMultiplier = 1.15,
		unlockRequirements = {},
		shardUnlockCost = 40,
		visualRef = { roofTint = Color3.fromRGB(72, 168, 98) },
		enabled = true,
		provisional = true,
	},
	MerchantHouse = {
		id = "MerchantHouse",
		category = "BuildingVariant",
		baseType = "House",
		order = 3,
		name = "Tüccar Evi",
		displayName = "Tüccar Evi",
		shortName = "Tüccar+",
		description = "Yalnızca bu evin pasif Altın gelirini +%25 artırır.",
		rarity = "Rare",
		bonusText = "+%25 Pasif Altın (Bu Ev)",
		modifiers = { passiveGoldBonus = 0.25 },
		costMultiplier = 1.25,
		unlockRequirements = {},
		shardUnlockCost = 80,
		visualRef = { roofTint = Color3.fromRGB(68, 134, 214) },
		enabled = true,
		provisional = true,
	},
	NobleHouse = {
		id = "NobleHouse",
		category = "BuildingVariant",
		baseType = "House",
		order = 4,
		name = "Soylu Konağı",
		displayName = "Soylu Konağı",
		shortName = "Soylu",
		description = "+2 Nüfus ve bu evin pasif Altın gelirine +%15 bonus verir.",
		rarity = "Epic",
		bonusText = "+2 Nüfus · +%15 Pasif Altın",
		modifiers = { populationBonus = 2, passiveGoldBonus = 0.15 },
		costMultiplier = 1.50,
		unlockRequirements = {},
		shardUnlockCost = 140,
		visualRef = { roofTint = Color3.fromRGB(158, 76, 216) },
		enabled = true,
		provisional = true,
	},
	RoyalHouse = {
		id = "RoyalHouse",
		category = "BuildingVariant",
		baseType = "House",
		order = 5,
		name = "Kraliyet Malikanesi",
		displayName = "Kraliyet Malikanesi",
		shortName = "Kraliyet",
		description = "+3 Nüfus ve bu evin pasif Altın gelirine +%30 bonus verir.",
		rarity = "Legendary",
		bonusText = "+3 Nüfus · +%30 Pasif Altın",
		modifiers = { populationBonus = 3, passiveGoldBonus = 0.30 },
		costMultiplier = 1.75,
		unlockRequirements = {},
		shardUnlockCost = 240,
		visualRef = { roofTint = Color3.fromRGB(238, 184, 52) },
		enabled = true,
		provisional = true,
	},

	-- LumberCamp Variants (BaseType = LumberCamp)
	StandardLumberCamp = {
		id = "StandardLumberCamp",
		category = "BuildingVariant",
		baseType = "LumberCamp",
		isDefault = true,
		order = 6,
		name = "Standart Oduncu Kampı",
		displayName = "Standart Oduncu Kampı",
		shortName = "Standart",
		description = "Ücretsiz temel oduncu kampı.",
		rarity = "Common",
		bonusText = "Temel Kamp",
		modifiers = {},
		costMultiplier = 1.00,
		unlockRequirements = {},
		shardUnlockCost = 0,
		visualRef = { roofTint = Color3.fromRGB(56, 134, 68) },
		enabled = true,
		provisional = true,
	},
	ExpandedLumberCamp = {
		id = "ExpandedLumberCamp",
		category = "BuildingVariant",
		baseType = "LumberCamp",
		order = 7,
		name = "Geniş Oduncu Kampı",
		displayName = "Geniş Oduncu Kampı",
		shortName = "Geniş+",
		description = "Yalnızca bu kampın işçi kapasitesini +1 artırır.",
		rarity = "Rare",
		bonusText = "+1 Kamp İşçi Kapasitesi",
		modifiers = { workerCapacityBonus = 1 },
		costMultiplier = 1.25,
		unlockRequirements = {},
		shardUnlockCost = 75,
		visualRef = { roofTint = Color3.fromRGB(64, 158, 214) },
		enabled = true,
		provisional = true,
	},
	MasterLumberCamp = {
		id = "MasterLumberCamp",
		category = "BuildingVariant",
		baseType = "LumberCamp",
		order = 8,
		name = "Usta Oduncu Kampı",
		displayName = "Usta Oduncu Kampı",
		shortName = "Usta+",
		description = "Bu kampa bağlı odunculara +%15 odun toplama hızı sağlar.",
		rarity = "Epic",
		bonusText = "+%15 Odun Hızı (Bu Kamp)",
		modifiers = { woodGatherSpeed = 0.15 },
		costMultiplier = 1.50,
		unlockRequirements = {},
		shardUnlockCost = 140,
		visualRef = { roofTint = Color3.fromRGB(168, 78, 224) },
		enabled = true,
		provisional = true,
	},

	-- MiningCamp Variants (BaseType = MiningCamp)
	StandardMiningCamp = {
		id = "StandardMiningCamp",
		category = "BuildingVariant",
		baseType = "MiningCamp",
		isDefault = true,
		order = 9,
		name = "Standart Madenci Kampı",
		displayName = "Standart Madenci Kampı",
		shortName = "Standart",
		description = "Ücretsiz temel madenci kampı.",
		rarity = "Common",
		bonusText = "Temel Kamp",
		modifiers = {},
		costMultiplier = 1.00,
		unlockRequirements = {},
		shardUnlockCost = 0,
		visualRef = { roofTint = Color3.fromRGB(74, 104, 152) },
		enabled = true,
		provisional = true,
	},
	ExpandedMiningCamp = {
		id = "ExpandedMiningCamp",
		category = "BuildingVariant",
		baseType = "MiningCamp",
		order = 10,
		name = "Geniş Madenci Kampı",
		displayName = "Geniş Madenci Kampı",
		shortName = "Geniş+",
		description = "Yalnızca bu kampın işçi kapasitesini +1 artırır.",
		rarity = "Rare",
		bonusText = "+1 Kamp İşçi Kapasitesi",
		modifiers = { workerCapacityBonus = 1 },
		costMultiplier = 1.25,
		unlockRequirements = {},
		shardUnlockCost = 75,
		visualRef = { roofTint = Color3.fromRGB(76, 166, 224) },
		enabled = true,
		provisional = true,
	},
	MasterMiningCamp = {
		id = "MasterMiningCamp",
		category = "BuildingVariant",
		baseType = "MiningCamp",
		order = 11,
		name = "Usta Madenci Kampı",
		displayName = "Usta Madenci Kampı",
		shortName = "Usta+",
		description = "Bu kampa bağlı madencilere +%15 taş toplama hızı sağlar.",
		rarity = "Epic",
		bonusText = "+%15 Maden Hızı (Bu Kamp)",
		modifiers = { miningSpeed = 0.15 },
		costMultiplier = 1.50,
		unlockRequirements = {},
		shardUnlockCost = 140,
		visualRef = { roofTint = Color3.fromRGB(174, 86, 228) },
		enabled = true,
		provisional = true,
	},

	-- M2.2 ArcherTower Variants (BaseType = ArcherTower, MinMerge = 2; all share ArcherTower capacity)
	StandardArcherTower = {
		id = "StandardArcherTower",
		category = "BuildingVariant",
		baseType = "ArcherTower",
		isDefault = true,
		order = 12,
		name = "Standart Okçu Kulesi",
		displayName = "Standart Okçu Kulesi",
		shortName = "Standart",
		description = "Ücretsiz temel savunma kulesi (Merge 2 gerektirir).",
		rarity = "Common",
		bonusText = "Temel Kule",
		modifiers = {},
		costMultiplier = 1.00,
		unlockRequirements = { minMerge = 2 },
		shardUnlockCost = 0,
		visualRef = { roofTint = Color3.fromRGB(64, 138, 92) },
		enabled = true,
		provisional = true,
	},
	WatchTower = {
		id = "WatchTower",
		category = "BuildingVariant",
		baseType = "ArcherTower",
		order = 13,
		name = "Gözetleme Kulesi",
		displayName = "Gözetleme Kulesi",
		shortName = "Gözetleme",
		description = "Geniş görüş ve menzil (+%20 Menzil, yalnızca bu kule).",
		rarity = "Uncommon",
		bonusText = "+%20 Menzil",
		modifiers = { rangeBonus = 0.20 },
		costMultiplier = 1.15,
		unlockRequirements = { minMerge = 2 },
		shardUnlockCost = 45,
		visualRef = { roofTint = Color3.fromRGB(78, 194, 132) },
		enabled = true,
		provisional = true,
	},
	RapidFireTower = {
		id = "RapidFireTower",
		category = "BuildingVariant",
		baseType = "ArcherTower",
		order = 14,
		name = "Seri Atış Kulesi",
		displayName = "Seri Atış Kulesi",
		shortName = "Seri Atış",
		description = "Daha hızlı ok atışı (+%20 Saldırı Hızı, yalnızca bu kule).",
		rarity = "Rare",
		bonusText = "+%20 Saldırı Hızı",
		modifiers = { attackSpeedBonus = 0.20 },
		costMultiplier = 1.25,
		unlockRequirements = { minMerge = 2 },
		shardUnlockCost = 90,
		visualRef = { roofTint = Color3.fromRGB(72, 146, 228) },
		enabled = true,
		provisional = true,
	},
	HeavyArcherTower = {
		id = "HeavyArcherTower",
		category = "BuildingVariant",
		baseType = "ArcherTower",
		order = 15,
		name = "Ağır Okçu Kulesi",
		displayName = "Ağır Okçu Kulesi",
		shortName = "Ağır Kule",
		description = "Yüksek darbeli savunma kulesi (+%30 Hasar, yalnızca bu kule).",
		rarity = "Epic",
		bonusText = "+%30 Hasar",
		modifiers = { damageBonus = 0.30 },
		costMultiplier = 1.50,
		unlockRequirements = { minMerge = 2 },
		shardUnlockCost = 150,
		visualRef = { roofTint = Color3.fromRGB(168, 78, 224) },
		enabled = true,
		provisional = true,
	},
	RoyalArcherTower = {
		id = "RoyalArcherTower",
		category = "BuildingVariant",
		baseType = "ArcherTower",
		order = 16,
		name = "Kraliyet Okçu Kulesi",
		displayName = "Kraliyet Okçu Kulesi",
		shortName = "Kraliyet",
		description = "Efsanevi savunma kulesi (+%20 Hasar, +%20 Menzil, yalnızca bu kule).",
		rarity = "Legendary",
		bonusText = "+%20 Hasar · +%20 Menzil",
		modifiers = { damageBonus = 0.20, rangeBonus = 0.20 },
		costMultiplier = 1.75,
		unlockRequirements = { minMerge = 2 },
		shardUnlockCost = 260,
		visualRef = { roofTint = Color3.fromRGB(246, 192, 54) },
		enabled = true,
		provisional = true,
	},

	-- M3.2 MageTower Variants (BaseType = MageTower, MinMerge = 3; all share MageTower capacity)
	StandardMageTower = {
		id = "StandardMageTower",
		category = "BuildingVariant",
		baseType = "MageTower",
		isDefault = true,
		order = 17,
		name = "Standart Büyü Kulesi",
		displayName = "Standart Büyü Kulesi",
		shortName = "Standart",
		description = "Ücretsiz temel alan hasarı büyü kulesi (Merge 3 gerektirir).",
		rarity = "Common",
		bonusText = "Temel Büyü Kulesi",
		modifiers = {},
		costMultiplier = 1.00,
		unlockRequirements = { minMerge = 3 },
		shardUnlockCost = 0,
		visualRef = { roofTint = Color3.fromRGB(124, 68, 204) },
		enabled = true,
		provisional = true,
	},
	FireMageTower = {
		id = "FireMageTower",
		category = "BuildingVariant",
		baseType = "MageTower",
		order = 18,
		name = "Ateş Büyü Kulesi",
		displayName = "Ateş Büyü Kulesi",
		shortName = "Ateş Kule",
		description = "Daha geniş patlama yarıçapı (+%25 Alan Yarıçapı, yalnızca bu kule).",
		rarity = "Uncommon",
		bonusText = "+%25 Alan Yarıçapı",
		modifiers = { splashRadiusBonus = 0.25 },
		costMultiplier = 1.15,
		unlockRequirements = { minMerge = 3 },
		shardUnlockCost = 50,
		visualRef = { roofTint = Color3.fromRGB(224, 96, 48) },
		enabled = true,
		provisional = true,
	},
	FrostMageTower = {
		id = "FrostMageTower",
		category = "BuildingVariant",
		baseType = "MageTower",
		order = 19,
		name = "Buz Büyü Kulesi",
		displayName = "Buz Büyü Kulesi",
		shortName = "Buz Kule",
		description = "Geniş büyü menzili (+%20 Menzil, yalnızca bu kule).",
		rarity = "Rare",
		bonusText = "+%20 Menzil",
		modifiers = { rangeBonus = 0.20 },
		costMultiplier = 1.25,
		unlockRequirements = { minMerge = 3 },
		shardUnlockCost = 100,
		visualRef = { roofTint = Color3.fromRGB(76, 172, 238) },
		enabled = true,
		provisional = true,
	},
	LightningMageTower = {
		id = "LightningMageTower",
		category = "BuildingVariant",
		baseType = "MageTower",
		order = 20,
		name = "Yıldırım Büyü Kulesi",
		displayName = "Yıldırım Büyü Kulesi",
		shortName = "Yıldırım",
		description = "Hızlı büyü savunması (+%25 Saldırı Hızı, yalnızca bu kule).",
		rarity = "Epic",
		bonusText = "+%25 Saldırı Hızı",
		modifiers = { attackSpeedBonus = 0.25 },
		costMultiplier = 1.50,
		unlockRequirements = { minMerge = 3 },
		shardUnlockCost = 160,
		visualRef = { roofTint = Color3.fromRGB(172, 112, 248) },
		enabled = true,
		provisional = true,
	},
	RoyalMageTower = {
		id = "RoyalMageTower",
		category = "BuildingVariant",
		baseType = "MageTower",
		order = 21,
		name = "Kraliyet Büyü Kulesi",
		displayName = "Kraliyet Büyü Kulesi",
		shortName = "Kraliyet",
		description = "Efsanevi büyü kulesi (+%20 Hasar, +%25 Alan Yarıçapı, yalnızca bu kule).",
		rarity = "Legendary",
		bonusText = "+%20 Hasar · +%25 Alan",
		modifiers = { damageBonus = 0.20, splashRadiusBonus = 0.25 },
		costMultiplier = 1.75,
		unlockRequirements = { minMerge = 3 },
		shardUnlockCost = 280,
		visualRef = { roofTint = Color3.fromRGB(252, 206, 68) },
		enabled = true,
		provisional = true,
	},
}

-- Unified RNG Tables (KeepVariant & Equipment weights strictly preserved; KingBanner & WorkerBanner provisional)
ContentCatalog.TABLES = {
	KeepVariantBanner = {
		id = "KeepVariantBanner",
		displayName = "Ana Kale Varyantı",
		category = "KeepVariant",
		allowedCategories = { KeepVariant = true },
		source = "Roll",
		enabled = true,
		unlockRequirements = {},
		cost = { Wood = 30, Stone = 15, Food = 0 },
		duplicateShards = 10,
		entries = {
			{ contentId = "Standard", weight = 60 },
			{ contentId = "Economy", weight = 25 },
			{ contentId = "Military", weight = 15 },
		},
	},
	EquipmentBanner = {
		id = "EquipmentBanner",
		displayName = "Kral Ekipmanı",
		category = "Equipment",
		allowedCategories = { Weapon = true, Armor = true },
		source = "Both",
		enabled = true,
		unlockRequirements = {},
		cost = { Wood = 25, Stone = 20, Food = 0 },
		duplicateShards = 10,
		entries = {
			{ contentId = "WoodenSword", weight = 30 },
			{ contentId = "LeatherArmor", weight = 30 },
			{ contentId = "IronSword", weight = 15 },
			{ contentId = "IronArmor", weight = 15 },
			{ contentId = "RoyalSword", weight = 5 },
			{ contentId = "RoyalArmor", weight = 5 },
		},
	},
	KingBanner = {
		id = "KingBanner",
		displayName = "Kral Çekilişi",
		category = "King",
		allowedCategories = { King = true },
		source = "Roll",
		enabled = true,
		provisional = true,
		unlockRequirements = {},
		cost = { Wood = 40, Stone = 25, Food = 0 },
		duplicateShards = 10,
		entries = {
			{ contentId = "VillageKing", weight = 50 },
			{ contentId = "ForestKing", weight = 28 },
			{ contentId = "MinerKing", weight = 15 },
			{ contentId = "MerchantKing", weight = 3 },
			{ contentId = "WarKing", weight = 3 },
			{ contentId = "RoyalKing", weight = 1 },
		},
	},
	WorkerBanner = {
		id = "WorkerBanner",
		displayName = "İşçi Çekilişi",
		category = "WorkerVariant",
		allowedCategories = { WorkerVariant = true },
		source = "Roll",
		enabled = true,
		provisional = true,
		unlockRequirements = {},
		cost = { Wood = 35, Stone = 20, Food = 0 },
		duplicateShards = 10,
		entries = {
			{ contentId = "StandardWorker", weight = 50 },
			{ contentId = "SwiftLumberjack", weight = 28 },
			{ contentId = "StrongCarrier", weight = 15 },
			{ contentId = "ExpertMiner", weight = 6 },
			{ contentId = "MasterWorker", weight = 1 },
		},
	},
	InfantryBanner = {
		id = "InfantryBanner",
		displayName = "Piyade Çekilişi",
		category = "SoldierVariant",
		allowedCategories = { SoldierVariant = true },
		source = "Roll",
		enabled = true,
		provisional = true,
		unlockRequirements = {},
		cost = { Wood = 40, Stone = 30, Food = 0 },
		duplicateShards = 10,
		entries = {
			{ contentId = "StandardInfantry", weight = 50 },
			{ contentId = "ShieldGuard", weight = 28 },
			{ contentId = "Berserker", weight = 15 },
			{ contentId = "EliteInfantry", weight = 6 },
			{ contentId = "RoyalKnight", weight = 1 },
		},
	},
	CavalryBanner = {
		id = "CavalryBanner",
		displayName = "Süvari Çekilişi",
		category = "SoldierVariant",
		allowedCategories = { SoldierVariant = true },
		source = "Roll",
		enabled = true,
		provisional = true,
		unlockRequirements = { minMerge = 1 },
		cost = { Wood = 60, Stone = 40, Food = 0 },
		duplicateShards = 10,
		entries = {
			{ contentId = "StandardCavalry", weight = 50 },
			{ contentId = "ScoutCavalry", weight = 28 },
			{ contentId = "HeavyCavalry", weight = 15 },
			{ contentId = "AssaultCavalry", weight = 6 },
			{ contentId = "RoyalCavalry", weight = 1 },
		},
	},
	HouseBanner = {
		id = "HouseBanner",
		displayName = "Ev Çekilişi",
		category = "BuildingVariant",
		allowedCategories = { BuildingVariant = true },
		source = "Roll",
		enabled = true,
		provisional = true,
		unlockRequirements = {},
		cost = { Wood = 40, Stone = 30, Food = 0 },
		duplicateShards = 10,
		entries = {
			{ contentId = "StandardHouse", weight = 50 },
			{ contentId = "FamilyHouse", weight = 28 },
			{ contentId = "MerchantHouse", weight = 15 },
			{ contentId = "NobleHouse", weight = 6 },
			{ contentId = "RoyalHouse", weight = 1 },
		},
	},
	LumberCampBanner = {
		id = "LumberCampBanner",
		displayName = "Oduncu Kampı Çekilişi",
		category = "BuildingVariant",
		allowedCategories = { BuildingVariant = true },
		source = "Roll",
		enabled = true,
		provisional = true,
		unlockRequirements = {},
		cost = { Wood = 50, Stone = 30, Food = 0 },
		duplicateShards = 10,
		entries = {
			{ contentId = "StandardLumberCamp", weight = 65 },
			{ contentId = "ExpandedLumberCamp", weight = 25 },
			{ contentId = "MasterLumberCamp", weight = 10 },
		},
	},
	MiningCampBanner = {
		id = "MiningCampBanner",
		displayName = "Madenci Kampı Çekilişi",
		category = "BuildingVariant",
		allowedCategories = { BuildingVariant = true },
		source = "Roll",
		enabled = true,
		provisional = true,
		unlockRequirements = {},
		cost = { Wood = 50, Stone = 30, Food = 0 },
		duplicateShards = 10,
		entries = {
			{ contentId = "StandardMiningCamp", weight = 65 },
			{ contentId = "ExpandedMiningCamp", weight = 25 },
			{ contentId = "MasterMiningCamp", weight = 10 },
		},
	},
	ArcherBanner = {
		id = "ArcherBanner",
		displayName = "Okçu Çekilişi",
		category = "SoldierVariant",
		allowedCategories = { SoldierVariant = true },
		source = "Roll",
		enabled = true,
		provisional = true,
		unlockRequirements = { minMerge = 2 },
		cost = { Wood = 60, Stone = 40, Food = 0 },
		duplicateShards = 10,
		entries = {
			{ contentId = "StandardArcher", weight = 50 },
			{ contentId = "SwiftArcher", weight = 28 },
			{ contentId = "LongbowArcher", weight = 15 },
			{ contentId = "Sharpshooter", weight = 6 },
			{ contentId = "RoyalArcher", weight = 1 },
		},
	},
	ArcherTowerBanner = {
		id = "ArcherTowerBanner",
		displayName = "Okçu Kulesi Çekilişi",
		category = "BuildingVariant",
		allowedCategories = { BuildingVariant = true },
		source = "Roll",
		enabled = true,
		provisional = true,
		unlockRequirements = { minMerge = 2 },
		cost = { Wood = 70, Stone = 50, Food = 0 },
		duplicateShards = 10,
		entries = {
			{ contentId = "StandardArcherTower", weight = 50 },
			{ contentId = "WatchTower", weight = 28 },
			{ contentId = "RapidFireTower", weight = 15 },
			{ contentId = "HeavyArcherTower", weight = 6 },
			{ contentId = "RoyalArcherTower", weight = 1 },
		},
	},
	MageBanner = {
		id = "MageBanner",
		displayName = "Büyücü Çekilişi",
		category = "SoldierVariant",
		allowedCategories = { SoldierVariant = true },
		source = "Roll",
		enabled = true,
		provisional = true,
		unlockRequirements = { minMerge = 3 },
		cost = { Wood = 80, Stone = 50, Food = 0, Gold = 30 },
		duplicateShards = 10,
		entries = {
			{ contentId = "StandardMage", weight = 50 },
			{ contentId = "FireMage", weight = 28 },
			{ contentId = "FrostMage", weight = 15 },
			{ contentId = "LightningMage", weight = 6 },
			{ contentId = "RoyalMage", weight = 1 },
		},
	},
	MageTowerBanner = {
		id = "MageTowerBanner",
		displayName = "Büyü Kulesi Çekilişi",
		category = "BuildingVariant",
		allowedCategories = { BuildingVariant = true },
		source = "Roll",
		enabled = true,
		provisional = true,
		unlockRequirements = { minMerge = 3 },
		cost = { Wood = 90, Stone = 70, Food = 0, Gold = 40 },
		duplicateShards = 10,
		entries = {
			{ contentId = "StandardMageTower", weight = 50 },
			{ contentId = "FireMageTower", weight = 28 },
			{ contentId = "FrostMageTower", weight = 15 },
			{ contentId = "LightningMageTower", weight = 6 },
			{ contentId = "RoyalMageTower", weight = 1 },
		},
	},
}

function ContentCatalog.GetContentDef(contentId: string): any?
	if type(contentId) ~= "string" then
		return nil
	end
	return ContentCatalog.KEEP_VARIANTS[contentId]
		or ContentCatalog.EQUIPMENT[contentId]
		or ContentCatalog.KINGS[contentId]
		or ContentCatalog.WORKER_VARIANTS[contentId]
		or ContentCatalog.SOLDIER_VARIANTS[contentId]
		or ContentCatalog.BUILDING_VARIANTS[contentId]
end

-- Data-driven default variant lookup built from catalog isDefault entries (M2.2 Section 12)
local DEFAULT_SOLDIER_VARIANTS: { [string]: string } = {}
for id, vDef in pairs(ContentCatalog.SOLDIER_VARIANTS) do
	if vDef.isDefault == true and type(vDef.baseType) == "string" then
		DEFAULT_SOLDIER_VARIANTS[vDef.baseType] = id
	end
end

local DEFAULT_BUILDING_VARIANTS: { [string]: string } = {}
for id, vDef in pairs(ContentCatalog.BUILDING_VARIANTS) do
	if vDef.isDefault == true and type(vDef.baseType) == "string" then
		DEFAULT_BUILDING_VARIANTS[vDef.baseType] = id
	end
end

function ContentCatalog.GetDefaultSoldierVariant(unitType: string): string?
	return DEFAULT_SOLDIER_VARIANTS[unitType]
end

function ContentCatalog.GetDefaultBuildingVariant(definitionId: string): string?
	return DEFAULT_BUILDING_VARIANTS[definitionId]
end

-- R3.0-C (F10): Single authoritative starter collection list (base starters + catalog isDefault variants; never unlocks non-starter Commons)
local BASE_STARTER_COLLECTION_IDS: { string } = {
	"Standard",
	"WoodenSword",
	"LeatherArmor",
	"VillageKing",
	"StandardWorker",
}

function ContentCatalog.GetStarterCollection(): { [string]: boolean }
	local out: { [string]: boolean } = {}
	for _, id in ipairs(BASE_STARTER_COLLECTION_IDS) do
		out[id] = true
	end
	for id, vDef in pairs(ContentCatalog.SOLDIER_VARIANTS) do
		if vDef.isDefault == true then
			out[id] = true
		end
	end
	for id, vDef in pairs(ContentCatalog.BUILDING_VARIANTS) do
		if vDef.isDefault == true then
			out[id] = true
		end
	end
	return out
end

function ContentCatalog.GetRarityDef(rarityId: string): any
	return ContentCatalog.RARITIES[rarityId] or ContentCatalog.RARITIES.Common
end

function ContentCatalog.IsContentEligible(def: any, playerContext: { mergeCount: number?, age: number? }?): boolean
	if type(def) ~= "table" or def.enabled == false then
		return false
	end
	if type(playerContext) == "table" then
		local req = def.unlockRequirements
		if type(req) == "table" then
			if type(req.minMerge) == "number" and req.minMerge > 0 then
				local mc = tonumber(playerContext.mergeCount) or 0
				if mc < req.minMerge then
					return false
				end
			end
			if type(req.minAge) == "number" and req.minAge > 1 then
				local ag = tonumber(playerContext.age) or 1
				if ag < req.minAge then
					return false
				end
			end
		end
	end
	return true
end

-- G8.0 Explicit Collection Completion Rate (excludes disabled & locked items so neither numerator nor denominator is distorted)
-- Categories included: KeepVariant, Weapon, Armor, King, WorkerVariant, SoldierVariant, BuildingVariant.
function ContentCatalog.ComputeCollectionCompletion(
	ownedMap: { [string]: boolean }?,
	playerContext: { mergeCount: number?, age: number? }?
): { owned: number, total: number, percent: number, excludedLockedOrDisabled: number }
	local catalogs = {
		ContentCatalog.KEEP_VARIANTS,
		ContentCatalog.EQUIPMENT,
		ContentCatalog.KINGS,
		ContentCatalog.WORKER_VARIANTS,
		ContentCatalog.SOLDIER_VARIANTS,
		ContentCatalog.BUILDING_VARIANTS,
	}
	local ownedCount = 0
	local totalCount = 0
	local excluded = 0
	local owned = if type(ownedMap) == "table" then ownedMap else {}
	for _, cat in ipairs(catalogs) do
		for id, def in pairs(cat) do
			if ContentCatalog.IsContentEligible(def, playerContext) then
				totalCount += 1
				if owned[id] == true then
					ownedCount += 1
				end
			else
				excluded += 1
			end
		end
	end
	local pct = if totalCount > 0 then math.round((ownedCount / totalCount) * 1000) / 10 else 0
	return {
		owned = ownedCount,
		total = totalCount,
		percent = pct,
		excludedLockedOrDisabled = excluded,
	}
end

function ContentCatalog.GetEligibleTableEntries(tbl: any, playerContext: { mergeCount: number? }?): { { contentId: string, weight: number, def: any } }
	if type(tbl) ~= "table" or type(tbl.entries) ~= "table" then
		return {}
	end
	local allowed = tbl.allowedCategories
	local out = {}
	for _, e in ipairs(tbl.entries) do
		if type(e) == "table" and type(e.contentId) == "string" and type(e.weight) == "number" and e.weight == e.weight and e.weight ~= math.huge and e.weight > 0 then
			local def = ContentCatalog.GetContentDef(e.contentId)
			if def and ContentCatalog.IsContentEligible(def, playerContext) then
				if type(allowed) ~= "table" or allowed[def.category] then
					table.insert(out, { contentId = e.contentId, weight = e.weight, def = def })
				end
			end
		end
	end
	return out
end

function ContentCatalog.ComputeTableOdds(tableId: string, playerContext: { mergeCount: number? }?): { { contentId: string, name: string, rarity: string, weight: number, probability: number, percent: number } }
	local tbl = ContentCatalog.TABLES[tableId]
	if not tbl or type(tbl.entries) ~= "table" then
		return {}
	end
	local eligible = ContentCatalog.GetEligibleTableEntries(tbl, playerContext)
	local totalWeight = 0
	for _, e in ipairs(eligible) do
		totalWeight += e.weight
	end
	if totalWeight <= 0 then
		return {}
	end
	local out = {}
	for _, e in ipairs(eligible) do
		local def = e.def
		local prob = e.weight / totalWeight
		table.insert(out, {
			contentId = e.contentId,
			name = if def then (def.displayName or def.name or e.contentId) else e.contentId,
			rarity = if def then (def.rarity or "Common") else "Common",
			weight = e.weight,
			probability = prob,
			percent = math.round(prob * 1000) / 10,
		})
	end
	return out
end

-- Pure weighted pick used by both RNGService and statistical distribution verification (zero side effects)
function ContentCatalog.PickWeightedEntry(tbl: any, rngFn: (() -> number)?, playerContext: { mergeCount: number? }?): string?
	if type(tbl) ~= "table" or type(tbl.entries) ~= "table" or #tbl.entries == 0 then
		return nil
	end
	local pool = if playerContext ~= nil then ContentCatalog.GetEligibleTableEntries(tbl, playerContext) else tbl.entries
	if #pool == 0 then
		return nil
	end
	local totalWeight = 0
	for _, e in ipairs(pool) do
		if type(e.weight) ~= "number" or e.weight ~= e.weight or e.weight == math.huge or e.weight <= 0 then
			return nil
		end
		totalWeight += e.weight
	end
	if totalWeight <= 0 then
		return nil
	end
	local u = if rngFn then rngFn() else math.random()
	local target = u * totalWeight
	local acc = 0
	for _, e in ipairs(pool) do
		acc += e.weight
		if target <= acc then
			return e.contentId
		end
	end
	return pool[#pool].contentId
end

-- G9.4-B Provisional RNG Arena point cost calculation (server-authoritative; client cannot override)
local DEFAULT_ARENA_CLASS_POINTS: { [string]: number } = {
	Infantry = 10,
	Archer = 10,
	Cavalry = 14,
	Mage = 12,
}

local DEFAULT_ARENA_RARITY_MULTS: { [string]: number } = {
	Common = 1.00,
	Uncommon = 1.10,
	Rare = 1.20,
	Epic = 1.35,
	Legendary = 1.50,
}

function ContentCatalog.ComputeArenaCost(def: any, budgetCfg: any?): number?
	if type(def) ~= "table" or def.category ~= "SoldierVariant" or def.enabled == false then
		return nil
	end
	if type(def.arenaCostOverride) == "number"
		and def.arenaCostOverride == def.arenaCostOverride
		and def.arenaCostOverride ~= math.huge
		and def.arenaCostOverride >= 1
	then
		return math.max(1, math.ceil(def.arenaCostOverride))
	end
	local classMap = (type(budgetCfg) == "table" and type(budgetCfg.BASE_CLASS_POINTS) == "table" and budgetCfg.BASE_CLASS_POINTS)
		or DEFAULT_ARENA_CLASS_POINTS
	local rarityMap = (type(budgetCfg) == "table" and type(budgetCfg.RARITY_MULTIPLIERS) == "table" and budgetCfg.RARITY_MULTIPLIERS)
		or DEFAULT_ARENA_RARITY_MULTS
	local basePts = classMap[def.baseType]
	if type(basePts) ~= "number" or basePts <= 0 then
		return nil
	end
	local mult = rarityMap[def.rarity or "Common"]
	if type(mult) ~= "number" or mult <= 0 then
		mult = 1.0
	end
	return math.max(1, math.ceil(basePts * mult))
end

return ContentCatalog
