--!strict
-- DesignTokens.luau
-- R21.4 Crownwood Front-Page Hybrid Design Tokens (Bright Medieval Fantasy x Stylized Roblox Tycoon).
-- Pure Luau module (offline testable in Lune VM as well as Roblox Client).

local DesignTokens = {}

DesignTokens.STYLE_NAME = "Crownwood — Krallık El İşçiliği"
DesignTokens.VERSION = "R21.8-SculptedKit"

-- R21.7 Default Layered Surface Texture & Glow Presets (swappable at runtime via LayeredSurface)
DesignTokens.SURFACE_PRESETS = {
	ModalTrayDot = { texture = "tex_dot_grid", hex = "#7DA8F0", transparency = 0.78, tileSize = 36 },
	ModalTrayBlueprint = { texture = "tex_blueprint_grid", hex = "#4EE3FF", transparency = 0.82, tileSize = 44 },
	OuterArmor = { texture = "tex_hex_armor", hex = "#5C82C4", transparency = 0.84, tileSize = 44 },
	SideTab = { texture = "tex_diagonal_stripe", hex = "#FFFFFF", transparency = 0.82, tileSize = 24 },
	CardCollector = { texture = "tex_diamond_mesh", hex = "#FFFFFF", transparency = 0.82, tileSize = 36 },
	CardBuild = { texture = "tex_diagonal_stripe", hex = "#FFFFFF", transparency = 0.84, tileSize = 26 },
	QuickRail = { texture = "tex_hex_armor", hex = "#FFFFFF", transparency = 0.78, tileSize = 26 },
	NavDock = { texture = "tex_hex_armor", hex = "#6F94D6", transparency = 0.84, tileSize = 34 },
	FooterBlueprint = { texture = "tex_blueprint_grid", hex = "#4CF2FF", transparency = 0.80, tileSize = 34 },
}

-- R21.6 Royal Obsidian-Gold Citadel palette (legacy key names preserved for full 19-screen compatibility)
DesignTokens.HEX = {
	-- Layer 1: Obsidian-Navy Outer Chassis & Stepped Bezel
	WalnutDark = "#0A0F1D",
	WalnutMid = "#131C31",
	WalnutLight = "#1E2D4C",
	WoodOuterTop = "#1C2944",
	WoodOuterBot = "#0B1120",
	WoodOutline = "#050810",

	-- Layer 2–3: Deep Recessed Midnight Tray & Dark Card Surfaces
	Parchment = "#0C1222",
	ParchmentDark = "#070B15",
	ParchmentCard = "#131C30",
	ParchmentBorder = "#2A3E63",
	ParchmentInnerShadow = "#04070E",

	-- Clean Semantic Aliases (R21.6 Citadel)
	ObsidianOuter = "#141E33",
	ObsidianTray = "#090E1A",
	CitadelBezel = "#243656",
	AntiqueGold = "#D9A441",
	IceCyan = "#3CE6FF",
	TextPrimary = "#F2F6FF",
	TextSecondary = "#95AAD0",

	-- Radiant Forged Gold & Royal Tactical Accents
	AgedGold = "#D9A441",
	AgedGoldBright = "#FFD86B",
	GoldLip = "#8A5B14",
	ForgedIron = "#3A475C",
	ForgedIronLight = "#5D708E",
	RoyalBlue = "#1D56A8",
	RoyalBlueBright = "#3D9BFF",
	RoyalBlueLip = "#103266",
	ForestGreen = "#2EB84A",
	ForestGreenBright = "#5BE86C",
	ForestGreenLip = "#156327",
	Crimson = "#D9363E",
	CrimsonBright = "#FF5C66",
	CrimsonLip = "#7A161C",
	Shadow = "#04060C",

	-- High-Contrast Dark-Mode Typography
	TextLight = "#FFFFFF",
	TextCream = "#F2F6FF",
	TextMuted = "#9DB1D4",
	TextDark = "#F2F6FF",
	TextDarkMuted = "#95AAD0",

	-- Semantic
	Success = "#3BE06E",
	Warning = "#FFCA3A",
	Danger = "#FF5C66",
	Info = "#3CE6FF",
}

-- 6 Vivid Jewel-Dark Rarities (deep dark card chambers + luminous borders + non-color ornament cues)
DesignTokens.RARITIES = {
	Common = {
		hex = "#94A3B8",
		accentHex = "#CBD5E1",
		cardTintHex = "#161D2B",
		label = "Sıradan",
		shapeCue = "Perçinli Düz Demir",
		frameAssetId = "rarity_common_iron",
		kitFrameAssetId = "kit_card_common_iron",
		order = 1,
	},
	Uncommon = {
		hex = "#3BE06E",
		accentHex = "#86EFAC",
		cardTintHex = "#10241A",
		label = "Sıra Dışı",
		shapeCue = "Pahlı Yeşil Mine",
		frameAssetId = "rarity_uncommon_forest",
		kitFrameAssetId = "kit_card_uncommon_emerald",
		order = 2,
	},
	Rare = {
		hex = "#3B9EFF",
		accentHex = "#93C5FD",
		cardTintHex = "#101E36",
		label = "Nadir",
		shapeCue = "Safir Kristal Kalkan",
		frameAssetId = "rarity_rare_cobalt",
		kitFrameAssetId = "kit_card_rare_sapphire",
		order = 3,
	},
	Epic = {
		hex = "#B85CFF",
		accentHex = "#E9D5FF",
		cardTintHex = "#1E1333",
		label = "Destansı",
		shapeCue = "Gotik Ametist Kemer",
		frameAssetId = "rarity_epic_amethyst",
		kitFrameAssetId = "kit_card_epic_amethyst",
		order = 4,
	},
	Legendary = {
		hex = "#FFCA3A",
		accentHex = "#FDE68A",
		cardTintHex = "#291E0B",
		label = "Efsanevi",
		shapeCue = "Altın Taç Filigranı",
		frameAssetId = "rarity_legendary_gold",
		kitFrameAssetId = "kit_card_legendary_gold",
		crestAssetId = "rarity_legendary_crown_crest",
		order = 5,
	},
	Mythic = {
		hex = "#2EF2E6",
		accentHex = "#A5F3FC",
		cardTintHex = "#0D242E",
		label = "Mitik",
		shapeCue = "Prizmatik Astral Kanat",
		frameAssetId = "rarity_mythic_astral",
		kitFrameAssetId = "kit_card_mythic_astral",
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
