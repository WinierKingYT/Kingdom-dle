-- tests/offline/hud_helpers_tests.luau
-- Offline pure-helper unit tests for R2.2 HUD sub-modules.
-- Loads REAL production modules under src/StarterPlayer/StarterPlayerScripts/HUD/*.luau in Lune Luau VM.
-- Usage: lune run tests/offline/hud_helpers_tests.luau

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local passed = 0
local failed = 0

local function check(name: string, cond: boolean, detail: string?)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL [" .. name .. "]: " .. tostring(detail or "assertion failed"))
	end
end

local function loadPureModule(path: string)
	local src = fs.readFile(path)
	local bytecode = luau.compile(src)
	local env: { [string]: any } = {
		math = math,
		table = table,
		string = string,
		pairs = pairs,
		ipairs = ipairs,
		type = type,
		tonumber = tonumber,
		tostring = tostring,
		next = next,
		pcall = pcall,
		error = error,
		assert = assert,
		select = select,
		print = print,
	}
	local fn = luau.load(bytecode, { debugName = path, environment = env })
	return fn()
end

local TopBarModule = loadPureModule("src/StarterPlayer/StarterPlayerScripts/HUD/TopBarModule.luau")
local BuildCampTowerPanels = loadPureModule("src/StarterPlayer/StarterPlayerScripts/HUD/BuildCampTowerPanels.luau")
local WorkerArmyPanels = loadPureModule("src/StarterPlayer/StarterPlayerScripts/HUD/WorkerArmyPanels.luau")
local MergeWorldRngPanels = loadPureModule("src/StarterPlayer/StarterPlayerScripts/HUD/MergeWorldRngPanels.luau")

-- 1. TopBarModule.FormatUpgradeCost & FormatTopBarText
check("HUD.FormatCost.multi", TopBarModule.FormatUpgradeCost({ Wood = 60, Stone = 25, Gold = 10 }) == "60O, 25T, 10 Altın")
check("HUD.FormatCost.nilEmpty", TopBarModule.FormatUpgradeCost(nil) == "")
check("HUD.FormatCost.zeroSkipped", TopBarModule.FormatUpgradeCost({ Wood = 0, Food = 15 }) == "15G")

do
	local mockConfig = {
		OFFLINE = { RATES_PER_MIN = { Wood = 12, Stone = 10, Food = 8 } },
	}
	local txtAge1 = TopBarModule.FormatTopBarText({
		age = 1,
		ageName = "Yerleşim Çağı",
		resources = { Wood = 50, Stone = 20, Food = 30, Gold = 5 },
		passiveGold = { ratePerMin = 10, taxationUnlocked = true },
		workers = { { resourceType = "Wood" }, { resourceType = "Wood" }, { resourceType = "Stone" } },
		popUsed = 3,
		popCap = 6,
	}, mockConfig)
	check("HUD.TopBar.age1Format", txtAge1 == "Yerleşim Çağı | Odun:50 (+24/dk) | Taş:20 (+10/dk) | Gıda:30 (+0/dk) | Altın:5 (+10/dk · Vergi: Açık) | Nüfus:3/6", txtAge1)

	local txtAge3 = TopBarModule.FormatTopBarText({
		age = 3,
		ageName = "Demir Çağı",
		resources = { Wood = 10, Stone = 10, Food = 10, Gold = 10, IronOre = 12, Iron = 4 },
		passiveGold = { ratePerMin = 7.5, taxationUnlocked = false },
		workers = {},
		popUsed = 2,
		popCap = 8,
	}, mockConfig)
	check("HUD.TopBar.age3IncludesIron", string.find(txtAge3, "| DC:12 | D:4", 1, true) ~= nil and string.find(txtAge3, "+7.5/dk · Vergi: Kapalı", 1, true) ~= nil, txtAge3)
end

-- 2. BuildCampTowerPanels.GetOwnedVariants & ComputeScaledBuildingCostStr
do
	local order = { "StandardHouse", "FamilyHouse", "RoyalHouse" }
	local owned = BuildCampTowerPanels.GetOwnedVariants({ RoyalHouse = true }, order, "StandardHouse")
	check("HUD.Variants.defaultAlwaysIncluded", #owned == 2 and owned[1] == "StandardHouse" and owned[2] == "RoyalHouse")

	local ownedNil = BuildCampTowerPanels.GetOwnedVariants(nil, order, "StandardHouse")
	check("HUD.Variants.nilCollectionFallback", #ownedNil == 1 and ownedNil[1] == "StandardHouse")

	local costStr = BuildCampTowerPanels.ComputeScaledBuildingCostStr(
		"House",
		"RoyalHouse",
		{ BUILDINGS = { House = { cost = { Wood = 50, Stone = 20 } } } },
		{ BUILDING_VARIANTS = { RoyalHouse = { costMultiplier = 1.5 } } },
		TopBarModule.FormatUpgradeCost
	)
	check("HUD.BuildCost.scaledRounding", costStr == "75O, 30T", costStr)
end

-- 3. WorkerArmyPanels.CountWorkersByResource & ComputeScaledSoldierCostText
do
	local idle, w, s, f = WorkerArmyPanels.CountWorkersByResource({
		{ resourceType = "Wood" },
		{ resourceType = "Stone" },
		{ resourceType = "Food" },
		{ resourceType = "Wood" },
		{ resourceType = nil },
	})
	check("HUD.WorkerCounts.exact", idle == 1 and w == 2 and s == 1 and f == 1)

	local solCost = WorkerArmyPanels.ComputeScaledSoldierCostText(
		"Infantry",
		"RoyalKnight",
		{ rng = { activeVariant = "Military" } },
		{
			SOLDIER_TYPES = { Infantry = { cost = { Wood = 10, Food = 25 } } },
			RNG = { KEEP_VARIANTS = { Standard = { modifiers = {} }, Military = { modifiers = { soldierCostMult = 0.8 } } } },
		},
		{ SOLDIER_VARIANTS = { RoyalKnight = { trainingCostMultiplier = 1.5 } } },
		TopBarModule.FormatUpgradeCost
	)
	check("HUD.SoldierCost.keepAndVariantMult", solCost == "12O, 30G", solCost)
end

-- 4. MergeWorldRngPanels.FormatBannerOdds
do
	local oddsStr = MergeWorldRngPanels.FormatBannerOdds(
		{ entries = { { contentId = "Standard", weight = 50 }, { contentId = "Economy", weight = 30 }, { contentId = "Military", weight = 20 } } },
		{ Standard = { name = "Standart" }, Economy = { name = "Ekonomi" }, Military = { name = "Askeri" } }
	)
	check("HUD.BannerOdds.exact", oddsStr == "Oranlar: Standart %50 · Ekonomi %30 · Askeri %20", oddsStr)
end

print(string.format("LUNE_HUD_HELPER_TESTS: passed=%d failed=%d", passed, failed))
if failed > 0 then
	process.exit(1)
end
