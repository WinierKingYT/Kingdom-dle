--!strict
-- DesignTokens.luau
-- R21 Crownwood (Krallık El İşçiliği) centralized design tokens.
-- Pure Luau module (offline testable in Lune VM as well as Roblox Client).

local DesignTokens = {}

DesignTokens.STYLE_NAME = "Crownwood — Krallık El İşçiliği"
DesignTokens.VERSION = "R21-V1"

-- Hex palette (canonical source of truth; converted to Color3 in Theme.luau)
DesignTokens.HEX = {
	WalnutDark = "#30231D",
	WalnutMid = "#463228",
	WalnutLight = "#654632",
	Parchment = "#E7D7B6",
	ParchmentDark = "#CFC09C",
	AgedGold = "#C5A05F",
	AgedGoldBright = "#E2C27D",
	ForgedIron = "#343B41",
	ForgedIronLight = "#525C66",
	RoyalBlue = "#34566A",
	RoyalBlueBright = "#477591",
	ForestGreen = "#526B43",
	ForestGreenBright = "#6A8C56",
	Crimson = "#A34A3F",
	CrimsonBright = "#C45B4E",
	Shadow = "#160F0C",

	TextLight = "#F5EBD8",
	TextMuted = "#C7B8A0",
	TextDark = "#2B1F19",
	TextDarkMuted = "#5E4D3E",

	Success = "#5E9A54",
	Warning = "#C98B36",
	Danger = "#A34A3F",
	Info = "#4F84A8",
}

-- 6 Rarities: color + distinct non-color shape/ornament cue (NO rainbow neon)
DesignTokens.RARITIES = {
	Common = {
		hex = "#8E959C",
		accentHex = "#5A6168",
		label = "Sıradan",
		shapeCue = "Perçinli Düz Demir",
		frameAssetId = "rarity_common_iron",
		order = 1,
	},
	Uncommon = {
		hex = "#528C57",
		accentHex = "#3A663E",
		label = "Sıra Dışı",
		shapeCue = "Pahlı Yeşil Mine",
		frameAssetId = "rarity_uncommon_forest",
		order = 2,
	},
	Rare = {
		hex = "#3B7CB8",
		accentHex = "#285785",
		label = "Nadir",
		shapeCue = "Çift Oluklu Kalkan",
		frameAssetId = "rarity_rare_cobalt",
		order = 3,
	},
	Epic = {
		hex = "#8B54B8",
		accentHex = "#5D3480",
		label = "Destansı",
		shapeCue = "Gotik Sivri Kemer",
		frameAssetId = "rarity_epic_amethyst",
		order = 4,
	},
	Legendary = {
		hex = "#D4A64A",
		accentHex = "#8C6825",
		label = "Efsanevi",
		shapeCue = "Altın Taç Filigranı",
		frameAssetId = "rarity_legendary_gold",
		crestAssetId = "rarity_legendary_crown_crest",
		order = 5,
	},
	Mythic = {
		hex = "#3DA8A0",
		accentHex = "#E0C070",
		label = "Mitik",
		shapeCue = "Ay-Taşı Yıldız Arması",
		frameAssetId = "rarity_mythic_astral",
		order = 6,
	},
}

-- 4 Collection Stages (independent from Rarity!)
DesignTokens.STAGES = {
	[1] = { label = "Çağ I", badgeAssetId = "stage_1_bronze", hex = "#A87449" },
	[2] = { label = "Çağ II", badgeAssetId = "stage_2_silver", hex = "#BFC6CE" },
	[3] = { label = "Çağ III", badgeAssetId = "stage_3_gold", hex = "#D4A64A" },
	[4] = { label = "Çağ IV", badgeAssetId = "stage_4_crown", hex = "#E8CE82" },
}

-- 4px Spacing System
DesignTokens.SPACE = {
	XS = 4,
	SM = 8,
	MD = 12,
	LG = 16,
	XL = 24,
}

-- Border & Corner Specs
DesignTokens.STROKE = {
	Thin = 1.5,
	Standard = 2,
	Heavy = 3,
}

DesignTokens.RADIUS = {
	Badge = 4,
	Button = 6,
	Card = 6,
	Panel = 8,
}

-- Typography (Verified Roblox fonts with full Turkish UTF-8 glyph support)
DesignTokens.TEXT_SIZE = {
	Title = 22,
	Subtitle = 17,
	CardTitle = 15,
	Body = 14,
	Caption = 12,
	Badge = 11,
}

-- Animation timings (seconds)
DesignTokens.ANIM = {
	Hover = 0.10,
	Press = 0.06,
	PanelOpen = 0.18,
	TabSwitch = 0.14,
	ProgressFill = 0.22,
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
	{ id = "Wood", label = "Odun", iconAssetId = "res_wood", hex = "#9B6D43" },
	{ id = "Stone", label = "Taş", iconAssetId = "res_stone", hex = "#9BA2AA" },
	{ id = "Food", label = "Gıda", iconAssetId = "res_food", hex = "#D9B24C" },
	{ id = "Gold", label = "Altın", iconAssetId = "res_gold", hex = "#E2BE58" },
	{ id = "Iron", label = "Demir", iconAssetId = "res_iron", hex = "#7F94AD" },
	{ id = "Shard", label = "Shard", iconAssetId = "res_shard", hex = "#9E6BD4" },
}

return DesignTokens
