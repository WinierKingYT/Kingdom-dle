--!strict
-- DesignTokens.luau
-- R21.4 Crownwood Front-Page Hybrid Design Tokens (Bright Medieval Fantasy x Stylized Roblox Tycoon).
-- Pure Luau module (offline testable in Lune VM as well as Roblox Client).

local DesignTokens = {}

DesignTokens.STYLE_NAME = "Crownwood — Krallık El İşçiliği"
DesignTokens.VERSION = "R21.4b-AAA"

-- Vibrant high-contrast warm parchment + chunky chestnut wood + radiant gold palette
DesignTokens.HEX = {
	-- Wood & Window Frame
	WalnutDark = "#3B2212",
	WalnutMid = "#5E381F",
	WalnutLight = "#8A5632",
	WoodOuterTop = "#945E36",
	WoodOuterBot = "#452510",
	WoodOutline = "#1A0D05",

	-- Bright Warm Parchment Interior
	Parchment = "#FAF0DA",
	ParchmentDark = "#E6D2AB",
	ParchmentCard = "#FFFBF0",
	ParchmentBorder = "#C4A16A",
	ParchmentInnerShadow = "#A8844E",

	-- Radiant Gold & Royal Accents
	AgedGold = "#E5A324",
	AgedGoldBright = "#FFD95C",
	GoldLip = "#9E630B",
	ForgedIron = "#4A545E",
	ForgedIronLight = "#6E7B88",
	RoyalBlue = "#2C6BB3",
	RoyalBlueBright = "#4C98EB",
	RoyalBlueLip = "#194075",
	ForestGreen = "#38A336",
	ForestGreenBright = "#62D65A",
	ForestGreenLip = "#1D661C",
	Crimson = "#D43831",
	CrimsonBright = "#F5625A",
	CrimsonLip = "#821A16",
	Shadow = "#160D06",

	-- High-Contrast Typography
	TextLight = "#FFFFFF",
	TextCream = "#FFF7E6",
	TextMuted = "#D9CCBA",
	TextDark = "#2B190E",
	TextDarkMuted = "#6E5239",

	-- Semantic
	Success = "#45BD42",
	Warning = "#F0A429",
	Danger = "#E3423B",
	Info = "#3E8EE0",
}

-- 6 Vivid Rarities (distinct color + tint + non-color ornament cue)
DesignTokens.RARITIES = {
	Common = {
		hex = "#8E9AA6",
		accentHex = "#5A6570",
		cardTintHex = "#F4F6F8",
		label = "Sıradan",
		shapeCue = "Perçinli Düz Demir",
		frameAssetId = "rarity_common_iron",
		order = 1,
	},
	Uncommon = {
		hex = "#42B84A",
		accentHex = "#247A2B",
		cardTintHex = "#EFFAF0",
		label = "Sıra Dışı",
		shapeCue = "Pahlı Yeşil Mine",
		frameAssetId = "rarity_uncommon_forest",
		order = 2,
	},
	Rare = {
		hex = "#368CE6",
		accentHex = "#1B5CA8",
		cardTintHex = "#EDF5FF",
		label = "Nadir",
		shapeCue = "Çift Oluklu Kalkan",
		frameAssetId = "rarity_rare_cobalt",
		order = 3,
	},
	Epic = {
		hex = "#9E4CE0",
		accentHex = "#63229C",
		cardTintHex = "#F7EEFF",
		label = "Destansı",
		shapeCue = "Gotik Sivri Kemer",
		frameAssetId = "rarity_epic_amethyst",
		order = 4,
	},
	Legendary = {
		hex = "#F0AF24",
		accentHex = "#A86808",
		cardTintHex = "#FFF8E1",
		label = "Efsanevi",
		shapeCue = "Altın Taç Filigranı",
		frameAssetId = "rarity_legendary_gold",
		crestAssetId = "rarity_legendary_crown_crest",
		order = 5,
	},
	Mythic = {
		hex = "#1FC4B8",
		accentHex = "#0E7A78",
		cardTintHex = "#E8FDFB",
		label = "Mitik",
		shapeCue = "Ay-Taşı Yıldız Arması",
		frameAssetId = "rarity_mythic_astral",
		order = 6,
	},
}

-- 4 Collection Stages (independent from Rarity!)
DesignTokens.STAGES = {
	[1] = { label = "Çağ I", badgeAssetId = "stage_1_bronze", hex = "#C27D44" },
	[2] = { label = "Çağ II", badgeAssetId = "stage_2_silver", hex = "#BFC8D1" },
	[3] = { label = "Çağ III", badgeAssetId = "stage_3_gold", hex = "#F0B429" },
	[4] = { label = "Çağ IV", badgeAssetId = "stage_4_crown", hex = "#FFE066" },
}

-- 4px Spacing System
DesignTokens.SPACE = {
	XS = 4,
	SM = 8,
	MD = 12,
	LG = 16,
	XL = 24,
}

-- Border & Corner Specs (chunky front-page feel)
DesignTokens.STROKE = {
	Thin = 1.5,
	Standard = 2.5,
	Heavy = 3.5,
}

DesignTokens.RADIUS = {
	Badge = 6,
	Button = 10,
	Card = 12,
	Panel = 14,
}

-- Typography (Verified Roblox BuilderSans/GothamBold — full Turkish ÇĞİÖŞÜçğıöşü support)
DesignTokens.TEXT_SIZE = {
	Title = 24,
	Subtitle = 18,
	CardTitle = 16,
	Body = 14,
	Caption = 12,
	Badge = 11,
}

-- Animation timings (seconds)
DesignTokens.ANIM = {
	Hover = 0.08,
	Press = 0.05,
	PanelOpen = 0.16,
	TabSwitch = 0.12,
	ProgressFill = 0.20,
	WheelSpin = 2.40,
}

-- 10-Layer ScreenGui DisplayOrder Hierarchy (§16)
DesignTokens.DISPLAY_ORDER = {
	WorldHud = 10,
	PersistentHud = 20,
	Navigation = 30,
	ContextualPanels = 40,
	MainWindows = 50,
	Tooltips = 60,
	Notifications = 70,
	ModalDimmer = 80,
	ModalWindows = 90,
	CriticalAlerts = 100,
}

-- Desktop Breakpoints (PC-first; §41 — NO mobile layout/joystick)
DesignTokens.DESKTOP_BREAKPOINTS = {
	{ name = "HD_1366x768", minWidth = 0, maxWidth = 1440, scale = 0.78 },
	{ name = "HDPlus_1600x900", minWidth = 1441, maxWidth = 1760, scale = 0.88 },
	{ name = "FHD_1920x1080", minWidth = 1761, maxWidth = 2200, scale = 1.00 },
	{ name = "QHD_2560x1440", minWidth = 2201, maxWidth = 9999, scale = 1.18 },
}

-- 5 Approved Main Bottom Navigation Tabs (§18)
DesignTokens.MAIN_TABS = {
	{ id = "Village", label = "Köy", iconAssetId = "bldg_keep" },
	{ id = "Build", label = "İnşa", iconAssetId = "unit_worker" },
	{ id = "Army", label = "Ordu", iconAssetId = "unit_infantry" },
	{ id = "Progress", label = "Gelişim", iconAssetId = "sys_skill_tree" },
	{ id = "Collection", label = "Koleksiyon", iconAssetId = "sys_collection" },
}

-- 6 Canonical V0.5 Resources (§19)
DesignTokens.RESOURCES = {
	{ id = "Wood", label = "Odun", iconAssetId = "res_wood", hex = "#C27E3E" },
	{ id = "Stone", label = "Taş", iconAssetId = "res_stone", hex = "#9BA8B5" },
	{ id = "Food", label = "Gıda", iconAssetId = "res_food", hex = "#E8B738" },
	{ id = "Gold", label = "Altın", iconAssetId = "res_gold", hex = "#FFD147" },
	{ id = "Iron", label = "Demir", iconAssetId = "res_iron", hex = "#7FA1C4" },
	{ id = "Shard", label = "Shard", iconAssetId = "res_shard", hex = "#B975F5" },
}

return DesignTokens
