--!strict
-- MarketWheelConfigV05.luau
-- R17 (A44-A48): Hourly resource market, 5-minute RNG shop & personal quota,
-- workerless Special Production Buildings, Gold & Royal Wheels with separate
-- pity counters, and 10-minute online-only Potions/Buffs (U21-U23 provisional).

local MarketWheelConfigV05 = {}

MarketWheelConfigV05.PROVISIONAL_UNAPPROVED = true
MarketWheelConfigV05.ENABLED_IN_PRODUCTION = false
MarketWheelConfigV05.SCHEMA_TARGET = 8
MarketWheelConfigV05.ROBUX_GOLD_OR_SHARD_SALES_FORBIDDEN = true

-- Resource Market (U22 provisional)
MarketWheelConfigV05.PRICE_EPOCH_SECONDS = 3600 -- Hourly
MarketWheelConfigV05.BUY_SELL_SPREAD = 0.15 -- Limits arbitrage (buy > sell always)
MarketWheelConfigV05.MAX_PRICE_DRIFT = 0.25 -- Bounded oscillation +/-25%
MarketWheelConfigV05.BASE_PRICES_GOLD = {
	Wood = 10,
	Stone = 12,
	Food = 8,
	Iron = 28,
}

-- 5-Minute RNG Shop (U22 provisional)
MarketWheelConfigV05.STOCK_EPOCH_SECONDS = 300
MarketWheelConfigV05.ANNOUNCE_MIN_RARITY = "Epic"
MarketWheelConfigV05.PAID_STOCK_REFRESH_ENABLED_IN_PROD = false -- Closed future contract

MarketWheelConfigV05.RNG_SHOP_ITEMS = {
	Potion_Damage_T1 = { itemId = "Potion_Damage_T1", kind = "Potion", rarity = "Uncommon", goldCost = 150, personalQuota = 3 },
	Potion_Damage_T2 = { itemId = "Potion_Damage_T2", kind = "Potion", rarity = "Epic", goldCost = 350, personalQuota = 2 },
	Potion_Prod_T1 = { itemId = "Potion_Prod_T1", kind = "Potion", rarity = "Rare", goldCost = 200, personalQuota = 3 },
	Special_AutoSawmill = { itemId = "Special_AutoSawmill", kind = "SpecialBuilding", rarity = "Epic", goldCost = 600, personalQuota = 1 },
	Special_AutoQuarry = { itemId = "Special_AutoQuarry", kind = "SpecialBuilding", rarity = "Legendary", goldCost = 900, personalQuota = 1 },
}

-- Workerless Special Production Buildings (U10/U22 provisional; blueprint ownership != collection variant)
MarketWheelConfigV05.SPECIAL_BUILDINGS = {
	Special_AutoSawmill = {
		blueprintId = "Special_AutoSawmill",
		definitionId = "AutoSawmill",
		resource = "Wood",
		workerlessRatePerMin = 24,
		placeCost = { Wood = 120, Stone = 80 },
		buildDurationSeconds = 30,
	},
	Special_AutoQuarry = {
		blueprintId = "Special_AutoQuarry",
		definitionId = "AutoQuarry",
		resource = "Stone",
		workerlessRatePerMin = 20,
		placeCost = { Wood = 100, Stone = 120 },
		buildDurationSeconds = 35,
	},
}

function MarketWheelConfigV05.GetSpecialBuildingCap(keepLevel: number, skillTree: { [string]: any }?): number
	local base = 1 + math.floor(math.max(0, (keepLevel or 1) - 1) / 5)
	local skillBonus = (skillTree and tonumber(skillTree.ExtraSpecialBuilding)) or 0
	return base + math.max(0, math.floor(skillBonus))
end

-- Wheels & Separate Pity (U21 provisional; weights MUST sum to 10000 bps = 100%)
MarketWheelConfigV05.GOLD_WHEEL_COST = 250
MarketWheelConfigV05.GOLD_WHEEL_PITY_THRESHOLD = 20
MarketWheelConfigV05.ROYAL_WHEEL_PITY_THRESHOLD = 10
MarketWheelConfigV05.ROYAL_DAILY_FREE_SPINS = 1

MarketWheelConfigV05.GOLD_WHEEL_POOL = {
	{ rewardId = "gw_wood", kind = "Resource", resource = "Wood", amount = 120, rarity = "Common", weightBps = 4500 },
	{ rewardId = "gw_shards", kind = "Shards", amount = 20, rarity = "Uncommon", weightBps = 2500 },
	{ rewardId = "gw_potion", kind = "Potion", itemId = "Potion_Prod_T1", rarity = "Rare", weightBps = 2000 },
	{ rewardId = "gw_race_dwarf", kind = "Collection", itemId = "Race_Dwarf", rarity = "Rare", weightBps = 800 },
	{ rewardId = "gw_mason", kind = "Collection", itemId = "Worker_Epic_Mason", rarity = "Epic", weightBps = 200, isPityTarget = true },
}

MarketWheelConfigV05.ROYAL_WHEEL_POOL = {
	{ rewardId = "rw_shards", kind = "Shards", amount = 50, rarity = "Rare", weightBps = 5000 },
	{ rewardId = "rw_race_orc", kind = "Collection", itemId = "Race_Orc", rarity = "Rare", weightBps = 2500 },
	{ rewardId = "rw_paladin", kind = "Collection", itemId = "Infantry_Legendary_Paladin", rarity = "Legendary", weightBps = 1800, isPityTarget = true },
	{ rewardId = "rw_aurelius", kind = "Collection", itemId = "King_Mythic_Aurelius", rarity = "Mythic", weightBps = 700, isPityTarget = true },
}

-- 10-Minute Online-Only Potions (U23 provisional)
MarketWheelConfigV05.POTION_ONLINE_DURATION_SEC = 600
MarketWheelConfigV05.POTIONS = {
	Potion_Damage_T1 = { buffId = "Potion_Damage_T1", category = "Damage", stat = "soldierDamage", value = 0.15, duration = 600, isPaid = false },
	Potion_Damage_T2 = { buffId = "Potion_Damage_T2", category = "Damage", stat = "soldierDamage", value = 0.30, duration = 600, isPaid = false },
	Potion_Prod_T1 = { buffId = "Potion_Prod_T1", category = "Production", stat = "productionRate", value = 0.25, duration = 600, isPaid = false },
}

return MarketWheelConfigV05
