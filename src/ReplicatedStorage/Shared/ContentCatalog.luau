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
}

function ContentCatalog.GetContentDef(contentId: string): any?
	if type(contentId) ~= "string" then
		return nil
	end
	return ContentCatalog.KEEP_VARIANTS[contentId]
		or ContentCatalog.EQUIPMENT[contentId]
		or ContentCatalog.KINGS[contentId]
		or ContentCatalog.WORKER_VARIANTS[contentId]
end

function ContentCatalog.GetRarityDef(rarityId: string): any
	return ContentCatalog.RARITIES[rarityId] or ContentCatalog.RARITIES.Common
end

function ContentCatalog.IsContentEligible(def: any, playerContext: { mergeCount: number? }?): boolean
	if type(def) ~= "table" or def.enabled == false then
		return false
	end
	if type(playerContext) == "table" then
		local req = def.unlockRequirements
		if type(req) == "table" and type(req.minMerge) == "number" and req.minMerge > 0 then
			local mc = tonumber(playerContext.mergeCount) or 0
			if mc < req.minMerge then
				return false
			end
		end
	end
	return true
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

return ContentCatalog
