--!strict
-- MainHudView.luau
-- R21.4 Golden Slice: Breathable Front-Page Roblox Tycoon x Medieval Fantasy HUD.
-- Zero empty side boxes: Top-Left Kingdom Crest + dynamic active-only task pills,
-- Top-Center floating 3D resource capsules with oversized painted PNG icons,
-- Right vertical quick-icon rail, and Bottom-Center chunky 3D 5-tab navigation dock.

local TweenService = game:GetService("TweenService")

local CrownwoodUI = script.Parent.Parent
local Tokens = require(CrownwoodUI:WaitForChild("DesignTokens"))
local Theme = require(CrownwoodUI:WaitForChild("Theme"))
local Components = require(CrownwoodUI:WaitForChild("Components"))

local MainHudView = {}

local function createQuickRailButton(opts: {
	name: string,
	label: string,
	iconAssetId: string,
	variant: string,
	onClick: () -> (),
	parent: Instance,
}): (TextButton, TextLabel)
	local v = Theme.BUTTON_VARIANTS[opts.variant] or Theme.BUTTON_VARIANTS.Secondary
	local btn = Instance.new("TextButton")
	btn.Name = opts.name
	btn.Size = UDim2.fromOffset(62, 62)
	btn.BackgroundTransparency = 1
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.ZIndex = 6
	btn.Parent = opts.parent

	local lip = Instance.new("Frame")
	lip.Size = UDim2.fromScale(1, 1)
	lip.BackgroundColor3 = Theme.Color(v.lipHex)
	lip.BorderSizePixel = 0
	lip.Active = false
	lip.ZIndex = 6
	lip.Parent = btn
	local lc = Instance.new("UICorner")
	lc.CornerRadius = UDim.new(0, 14)
	lc.Parent = lip
	local ls = Instance.new("UIStroke")
	ls.Color = Theme.Color(v.border)
	ls.Thickness = 2.5
	ls.Parent = lip

	local face = Instance.new("Frame")
	face.Size = UDim2.new(1, 0, 1, -4)
	face.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	face.BorderSizePixel = 0
	face.Active = false
	face.ZIndex = 7
	face.Parent = btn
	local fc = Instance.new("UICorner")
	fc.CornerRadius = UDim.new(0, 13)
	fc.Parent = face
	local fg = Instance.new("UIGradient")
	fg.Rotation = 90
	fg.Color = ColorSequence.new(Theme.Color(v.topHex), Theme.Color(v.botHex))
	fg.Parent = face

	local gloss = Instance.new("Frame")
	gloss.Size = UDim2.new(1, -10, 0, 7)
	gloss.Position = UDim2.fromOffset(5, 3)
	gloss.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	gloss.BackgroundTransparency = 0.72
	gloss.BorderSizePixel = 0
	gloss.Active = false
	gloss.ZIndex = 8
	gloss.Parent = face
	local gc = Instance.new("UICorner")
	gc.CornerRadius = UDim.new(0, 4)
	gc.Parent = gloss

	Components.CreateIconImage(face, opts.iconAssetId, UDim2.fromOffset(32, 32), UDim2.new(0.5, 0, 0, 6), 9, Vector2.new(0.5, 0))

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -4, 0, 16)
	lbl.Position = UDim2.new(0, 2, 1, -18)
	lbl.BackgroundTransparency = 1
	lbl.FontFace = Components.GetFont("ExtraBold")
	lbl.TextSize = 11
	lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	lbl.Text = opts.label
	lbl.Active = false
	lbl.ZIndex = 9
	lbl.Parent = face
	Components.ApplyTextStroke(lbl, v.textStrokeHex, 1.6)

	local badge = Instance.new("TextLabel")
	badge.Name = "CountBadge"
	badge.Size = UDim2.fromOffset(22, 22)
	badge.Position = UDim2.new(1, -14, 0, -6)
	badge.BackgroundColor3 = Theme.Color(Tokens.HEX.Crimson)
	badge.FontFace = Components.GetFont("ExtraBold")
	badge.TextSize = 11
	badge.TextColor3 = Color3.fromRGB(255, 255, 255)
	badge.Text = ""
	badge.Visible = false
	badge.Active = false
	badge.ZIndex = 11
	badge.Parent = btn
	local bc = Instance.new("UICorner")
	bc.CornerRadius = UDim.new(1, 0)
	bc.Parent = badge
	local bs = Instance.new("UIStroke")
	bs.Color = Theme.Color("#4A0D0A")
	bs.Thickness = 2
	bs.Parent = badge

	btn.Activated:Connect(opts.onClick)
	return btn, badge
end

function MainHudView.Mount(
	layers: { [string]: ScreenGui },
	controller: any,
	callbacks: {
		onToggleWindow: (string, string?) -> (),
		onDispatch: (string, { [string]: any }) -> (),
	}
)
	local persistent = layers.PersistentHud
	local nav = layers.Navigation
	local contextual = layers.ContextualPanels

	-- 1. TOP-LEFT KINGDOM CREST PILL (Keep Lv, Merge, GS — compact & regal with gold rivets)
	local kingdomPill = Instance.new("Frame")
	kingdomPill.Name = "KingdomCrestPill"
	kingdomPill.Size = UDim2.fromOffset(244, 64)
	kingdomPill.Position = UDim2.fromOffset(16, 12)
	kingdomPill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	kingdomPill.BorderSizePixel = 0
	kingdomPill.ZIndex = 5
	kingdomPill.Parent = persistent
	local kpc = Instance.new("UICorner")
	kpc.CornerRadius = UDim.new(0, 14)
	kpc.Parent = kingdomPill
	local kpg = Instance.new("UIGradient")
	kpg.Rotation = 90
	kpg.Color = ColorSequence.new(Theme.Color(Tokens.HEX.RoyalBlueBright), Theme.Color(Tokens.HEX.RoyalBlue))
	kpg.Parent = kingdomPill
	local kps = Instance.new("UIStroke")
	kps.Color = Theme.Color(Tokens.HEX.AgedGoldBright)
	kps.Thickness = 3.2
	kps.Parent = kingdomPill
	Components.AddInnerBevelAndShadow(kingdomPill, 14, 5)

	Components.CreateIconImage(kingdomPill, "bldg_keep", UDim2.fromOffset(48, 48), UDim2.fromOffset(8, 8), 7)
	Components.CreateIconImage(kingdomPill, "orn_rivet_gold", UDim2.fromOffset(12, 12), UDim2.new(1, -16, 0, 5), 8)
	Components.CreateIconImage(kingdomPill, "orn_rivet_gold", UDim2.fromOffset(12, 12), UDim2.new(1, -16, 1, -17), 8)

	local keepTitleLbl = Instance.new("TextLabel")
	keepTitleLbl.Name = "KeepLevel"
	keepTitleLbl.Size = UDim2.new(1, -78, 0, 26)
	keepTitleLbl.Position = UDim2.fromOffset(62, 6)
	keepTitleLbl.BackgroundTransparency = 1
	keepTitleLbl.FontFace = Components.GetFont("ExtraBold")
	keepTitleLbl.TextSize = 20
	keepTitleLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	keepTitleLbl.TextXAlignment = Enum.TextXAlignment.Left
	keepTitleLbl.Text = "Kale Lv.1"
	keepTitleLbl.ZIndex = 7
	keepTitleLbl.Parent = kingdomPill
	Components.ApplyTextStroke(keepTitleLbl, "#112440", 2.2)

	local keepSubLbl = Instance.new("TextLabel")
	keepSubLbl.Name = "MergeAndGS"
	keepSubLbl.Size = UDim2.new(1, -78, 0, 20)
	keepSubLbl.Position = UDim2.fromOffset(62, 34)
	keepSubLbl.BackgroundTransparency = 1
	keepSubLbl.FontFace = Components.GetFont("Bold")
	keepSubLbl.TextSize = 14
	keepSubLbl.TextColor3 = Theme.Color(Tokens.HEX.AgedGoldBright)
	keepSubLbl.TextXAlignment = Enum.TextXAlignment.Left
	keepSubLbl.Text = "Merge M0  ·  GS 0"
	keepSubLbl.ZIndex = 7
	keepSubLbl.Parent = kingdomPill
	Components.ApplyTextStroke(keepSubLbl, "#112440", 1.6)

	-- Dynamic Compact Status Pills below Kingdom Crest (HIDDEN when idle — ZERO empty side boxes!)
	local dynamicStack = Instance.new("Frame")
	dynamicStack.Name = "ActiveStatusPills"
	dynamicStack.Size = UDim2.fromOffset(232, 120)
	dynamicStack.Position = UDim2.fromOffset(16, 78)
	dynamicStack.BackgroundTransparency = 1
	dynamicStack.Active = false
	dynamicStack.Parent = persistent
	local dsl = Instance.new("UIListLayout")
	dsl.Padding = UDim.new(0, 6)
	dsl.SortOrder = Enum.SortOrder.LayoutOrder
	dsl.Parent = dynamicStack

	local buildJobPill = Instance.new("Frame")
	buildJobPill.Name = "ActiveBuildPill"
	buildJobPill.Size = UDim2.fromOffset(244, 40)
	buildJobPill.BackgroundColor3 = Theme.Color("#3B2212")
	buildJobPill.BorderSizePixel = 0
	buildJobPill.Visible = false
	buildJobPill.ZIndex = 6
	buildJobPill.Parent = dynamicStack
	local bjpc = Instance.new("UICorner")
	bjpc.CornerRadius = UDim.new(0, 12)
	bjpc.Parent = buildJobPill
	local bjps = Instance.new("UIStroke")
	bjps.Color = Theme.Color(Tokens.HEX.AgedGold)
	bjps.Thickness = 2
	bjps.Parent = buildJobPill
	Components.CreateIconImage(buildJobPill, "unit_worker", UDim2.fromOffset(26, 26), UDim2.fromOffset(8, 7), 8)
	local buildJobText = Instance.new("TextLabel")
	buildJobText.Name = "Text"
	buildJobText.Size = UDim2.new(1, -46, 0, 18)
	buildJobText.Position = UDim2.fromOffset(40, 4)
	buildJobText.BackgroundTransparency = 1
	buildJobText.FontFace = Components.GetFont("ExtraBold")
	buildJobText.TextSize = 12
	buildJobText.TextColor3 = Color3.fromRGB(255, 255, 255)
	buildJobText.TextXAlignment = Enum.TextXAlignment.Left
	buildJobText.TextTruncate = Enum.TextTruncate.AtEnd
	buildJobText.Text = "İnşaat: 0"
	buildJobText.ZIndex = 8
	buildJobText.Parent = buildJobPill
	Components.ApplyTextStroke(buildJobText, "#1A0F08", 1.5)
	local buildMiniTrack = Instance.new("Frame")
	buildMiniTrack.Name = "MiniProgressTrack"
	buildMiniTrack.Size = UDim2.new(1, -50, 0, 6)
	buildMiniTrack.Position = UDim2.new(0, 40, 1, -11)
	buildMiniTrack.BackgroundColor3 = Theme.Color("#1A0D05")
	buildMiniTrack.BorderSizePixel = 0
	buildMiniTrack.ZIndex = 8
	buildMiniTrack.Parent = buildJobPill
	local bmtc = Instance.new("UICorner")
	bmtc.CornerRadius = UDim.new(1, 0)
	bmtc.Parent = buildMiniTrack
	local buildMiniFill = Instance.new("Frame")
	buildMiniFill.Name = "Fill"
	buildMiniFill.Size = UDim2.fromScale(0, 1)
	buildMiniFill.BackgroundColor3 = Theme.Color(Tokens.HEX.AgedGoldBright)
	buildMiniFill.BorderSizePixel = 0
	buildMiniFill.ZIndex = 9
	buildMiniFill.Parent = buildMiniTrack
	local bmfc = Instance.new("UICorner")
	bmfc.CornerRadius = UDim.new(1, 0)
	bmfc.Parent = buildMiniFill

	local raidAlertPill = Components.CreateIconPill({
		name = "RaidAlertPill",
		iconAssetId = "sys_boss",
		text = "Raid Uyarısı",
		bgHex = Tokens.HEX.Crimson,
		borderHex = "#FFD95C",
		textHex = "#FFFFFF",
		textStrokeHex = "#4A0D0A",
		height = 30,
		parent = dynamicStack,
	})
	raidAlertPill.Visible = false

	-- 2. TOP-CENTER FLOATING 3D RESOURCE CAPSULES (Larger readable text, wood-grain & value pop!)
	local resWidgets: { [string]: { valueLbl: TextLabel, subLbl: TextLabel, setFill: (number, string?) -> (), frame: Frame, popScale: UIScale, lastVal: number } } = {}
	local resStrip = Instance.new("Frame")
	resStrip.Name = "FloatingResourceStrip"
	resStrip.Size = UDim2.fromOffset(936, 56)
	resStrip.Position = UDim2.new(0.5, 68, 0, 14)
	resStrip.AnchorPoint = Vector2.new(0.5, 0)
	resStrip.BackgroundTransparency = 1
	resStrip.ClipsDescendants = false
	resStrip.Parent = persistent
	local rLayout = Instance.new("UIListLayout")
	rLayout.FillDirection = Enum.FillDirection.Horizontal
	rLayout.Padding = UDim.new(0, 12)
	rLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	rLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rLayout.Parent = resStrip

	for rIdx, rDef in ipairs(Tokens.RESOURCES) do
		local cell = Instance.new("Frame")
		cell.Name = "Res_" .. rDef.id
		cell.LayoutOrder = rIdx
		cell.Size = UDim2.fromOffset(144, 52)
		cell.BackgroundColor3 = Theme.Color("#362012")
		cell.BorderSizePixel = 0
		cell.ClipsDescendants = false
		cell.ZIndex = 5
		cell.Parent = resStrip
		local cc = Instance.new("UICorner")
		cc.CornerRadius = UDim.new(0, 12)
		cc.Parent = cell
		local cs = Instance.new("UIStroke")
		cs.Color = Theme.Color(rDef.hex)
		cs.Thickness = 2.8
		cs.Parent = cell
		Components.AddInnerBevelAndShadow(cell, 12, 5)
		local popScale = Instance.new("UIScale")
		popScale.Scale = 1
		popScale.Parent = cell

		local woodClip = Instance.new("Frame")
		woodClip.Size = UDim2.fromScale(1, 1)
		woodClip.BackgroundTransparency = 1
		woodClip.ClipsDescendants = true
		woodClip.ZIndex = 5
		woodClip.Parent = cell
		local wcc = Instance.new("UICorner")
		wcc.CornerRadius = UDim.new(0, 12)
		wcc.Parent = woodClip
		Components.CreateTiledTexture(woodClip, "tex_wood_grain_tile", 128, 0.56, 5)

		-- Oversized painted PNG icon popping slightly over left edge
		Components.CreateIconImage(cell, rDef.iconAssetId, UDim2.fromOffset(44, 44), UDim2.fromOffset(-10, 4), 8)

		local valLbl = Instance.new("TextLabel")
		valLbl.Size = UDim2.new(1, -40, 0, 22)
		valLbl.Position = UDim2.fromOffset(36, 2)
		valLbl.BackgroundTransparency = 1
		valLbl.FontFace = Components.GetFont("ExtraBold")
		valLbl.TextSize = 16
		valLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
		valLbl.TextXAlignment = Enum.TextXAlignment.Left
		valLbl.TextTruncate = Enum.TextTruncate.AtEnd
		valLbl.Text = "0"
		valLbl.ZIndex = 7
		valLbl.Parent = cell
		Components.ApplyTextStroke(valLbl, "#1A0F08", 2)

		local subLbl = Instance.new("TextLabel")
		subLbl.Size = UDim2.new(1, -40, 0, 14)
		subLbl.Position = UDim2.fromOffset(36, 23)
		subLbl.BackgroundTransparency = 1
		subLbl.FontFace = Components.GetFont("Bold")
		subLbl.TextSize = 12
		subLbl.TextColor3 = Theme.Color("#A8F09C")
		subLbl.TextXAlignment = Enum.TextXAlignment.Left
		subLbl.Text = "+0/dk"
		subLbl.ZIndex = 7
		subLbl.Parent = cell
		Components.ApplyTextStroke(subLbl, "#140A04", 1.2)

		local _, setFill = Components.CreateProgressBar({
			size = UDim2.new(1, -42, 0, 8),
			position = UDim2.new(0, 36, 1, -11),
			fillHex = rDef.hex,
			parent = cell,
		})

		resWidgets[rDef.id] = { valueLbl = valLbl, subLbl = subLbl, setFill = setFill, frame = cell, popScale = popScale, lastVal = -1 }
	end

	-- Food-0 penalty banner (hidden unless food == 0)
	local foodWarn = Instance.new("TextLabel")
	foodWarn.Name = "FoodPenaltyBanner"
	foodWarn.Size = UDim2.fromOffset(380, 28)
	foodWarn.Position = UDim2.new(0.5, 0, 0, 74)
	foodWarn.AnchorPoint = Vector2.new(0.5, 0)
	foodWarn.BackgroundColor3 = Theme.Color(Tokens.HEX.Danger)
	foodWarn.FontFace = Components.GetFont("ExtraBold")
	foodWarn.TextSize = 13
	foodWarn.TextColor3 = Color3.fromRGB(255, 255, 255)
	foodWarn.Text = "Gıda 0 — İşçiler %25 yavaş (Gıda üretimi etkilenmez)"
	foodWarn.Visible = false
	foodWarn.ZIndex = 8
	foodWarn.Parent = persistent
	local fwc = Instance.new("UICorner")
	fwc.CornerRadius = UDim.new(0, 8)
	fwc.Parent = foodWarn
	local fws = Instance.new("UIStroke")
	fws.Color = Theme.Color("#FFD95C")
	fws.Thickness = 2
	fws.Parent = foodWarn

	-- 3. RIGHT-SIDE VERTICAL QUICK ICON RAIL (Floating 3D icon buttons — zero bulky side panels!)
	local quickRail = Instance.new("Frame")
	quickRail.Name = "RightQuickIconRail"
	quickRail.Size = UDim2.fromOffset(66, 424)
	quickRail.Position = UDim2.new(1, -16, 0.5, 16)
	quickRail.AnchorPoint = Vector2.new(1, 0.5)
	quickRail.BackgroundTransparency = 1
	quickRail.Active = false
	quickRail.Parent = persistent
	local ql = Instance.new("UIListLayout")
	ql.FillDirection = Enum.FillDirection.Vertical
	ql.Padding = UDim.new(0, 10)
	ql.HorizontalAlignment = Enum.HorizontalAlignment.Center
	ql.SortOrder = Enum.SortOrder.LayoutOrder
	ql.Parent = quickRail

	local qBtn1, pendingBadge = createQuickRailButton({
		name = "Quick_Pending",
		label = "Ödül",
		iconAssetId = "sys_pending_chest",
		variant = "Primary",
		onClick = function() callbacks.onToggleWindow("Market", "Pending") end,
		parent = quickRail,
	})
	qBtn1.LayoutOrder = 1
	local qBtn2 = createQuickRailButton({
		name = "Quick_Daily",
		label = "Günlük",
		iconAssetId = "sys_daily",
		variant = "Confirm",
		onClick = function() callbacks.onToggleWindow("Meta", "Daily") end,
		parent = quickRail,
	})
	qBtn2.LayoutOrder = 2
	local qBtn3 = createQuickRailButton({
		name = "Quick_Market",
		label = "Pazar",
		iconAssetId = "sys_market",
		variant = "Secondary",
		onClick = function() callbacks.onToggleWindow("Market", "Market") end,
		parent = quickRail,
	})
	qBtn3.LayoutOrder = 3
	local qBtn4 = createQuickRailButton({
		name = "Quick_Map",
		label = "Harita",
		iconAssetId = "sys_citadel",
		variant = "Tab",
		onClick = function() callbacks.onToggleWindow("WorldMap", "Map") end,
		parent = quickRail,
	})
	qBtn4.LayoutOrder = 4
	local qBtn5 = createQuickRailButton({
		name = "Quick_Dungeon",
		label = "Zindan",
		iconAssetId = "sys_dungeon",
		variant = "Danger",
		onClick = function() callbacks.onToggleWindow("WorldMap", "Dungeon") end,
		parent = quickRail,
	})
	qBtn5.LayoutOrder = 5
	local qBtn6 = createQuickRailButton({
		name = "Quick_Arena",
		label = "Arena",
		iconAssetId = "sys_arena",
		variant = "Tab",
		onClick = function() callbacks.onToggleWindow("Meta", "Arena") end,
		parent = quickRail,
	})
	qBtn6.LayoutOrder = 6

	-- 4. BOTTOM-CENTER CLASH-STYLE 5-TAB NAVIGATION DOCK (Icon-Above-Label + Rising Gold Active Tab!)
	local navBar = Instance.new("Frame")
	navBar.Name = "BottomNavBar"
	navBar.Size = UDim2.fromOffset(704, 82)
	navBar.Position = UDim2.new(0.5, 0, 1, -12)
	navBar.AnchorPoint = Vector2.new(0.5, 1)
	navBar.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	navBar.BorderSizePixel = 0
	navBar.ClipsDescendants = false
	navBar.ZIndex = 5
	navBar.Parent = nav
	local nbc = Instance.new("UICorner")
	nbc.CornerRadius = UDim.new(0, 16)
	nbc.Parent = navBar
	local nbg = Instance.new("UIGradient")
	nbg.Rotation = 90
	nbg.Color = ColorSequence.new(Theme.Color(Tokens.HEX.WoodOuterTop), Theme.Color(Tokens.HEX.WoodOuterBot))
	nbg.Parent = navBar
	local nbs = Instance.new("UIStroke")
	nbs.Color = Theme.Color(Tokens.HEX.AgedGoldBright)
	nbs.Thickness = 3.2
	nbs.Parent = navBar

	local navWoodClip = Instance.new("Frame")
	navWoodClip.Size = UDim2.fromScale(1, 1)
	navWoodClip.BackgroundTransparency = 1
	navWoodClip.ClipsDescendants = true
	navWoodClip.ZIndex = 5
	navWoodClip.Parent = navBar
	local nwcc = Instance.new("UICorner")
	nwcc.CornerRadius = UDim.new(0, 16)
	nwcc.Parent = navWoodClip
	Components.CreateTiledTexture(navWoodClip, "tex_wood_grain_tile", 160, 0.50, 5)

	Components.CreateIconImage(navBar, "orn_rivet_gold", UDim2.fromOffset(14, 14), UDim2.fromOffset(6, 6), 8)
	Components.CreateIconImage(navBar, "orn_rivet_gold", UDim2.fromOffset(14, 14), UDim2.new(1, -20, 0, 6), 8)

	local tabButtons: { [string]: { btn: TextButton, face: Frame, lip: Frame, grad: UIGradient } } = {}
	local slotW = 126
	local gap = 10
	local totalW = #Tokens.MAIN_TABS * slotW + (#Tokens.MAIN_TABS - 1) * gap
	local startX = math.floor((704 - totalW) / 2)

	for tabIdx, tabDef in ipairs(Tokens.MAIN_TABS) do
		local v = Theme.BUTTON_VARIANTS.Tab
		local xPos = startX + (tabIdx - 1) * (slotW + gap)

		local btn = Instance.new("TextButton")
		btn.Name = "Tab_" .. tabDef.id
		btn.Size = UDim2.fromOffset(slotW, 66)
		btn.Position = UDim2.fromOffset(xPos, 8)
		btn.BackgroundTransparency = 1
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.ZIndex = 6
		btn.Parent = navBar

		local lip = Instance.new("Frame")
		lip.Name = "BaseLip"
		lip.Size = UDim2.fromScale(1, 1)
		lip.BackgroundColor3 = Theme.Color(v.lipHex)
		lip.BorderSizePixel = 0
		lip.Active = false
		lip.ZIndex = 6
		lip.Parent = btn
		local lc = Instance.new("UICorner")
		lc.CornerRadius = UDim.new(0, 12)
		lc.Parent = lip
		local ls = Instance.new("UIStroke")
		ls.Color = Theme.Color(v.border)
		ls.Thickness = 2.5
		ls.Parent = lip

		local face = Instance.new("Frame")
		face.Name = "Face"
		face.Size = UDim2.new(1, 0, 1, -5)
		face.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		face.BorderSizePixel = 0
		face.Active = false
		face.ZIndex = 7
		face.Parent = btn
		local fc = Instance.new("UICorner")
		fc.CornerRadius = UDim.new(0, 11)
		fc.Parent = face
		local fg = Instance.new("UIGradient")
		fg.Rotation = 90
		fg.Color = ColorSequence.new(Theme.Color(v.topHex), Theme.Color(v.botHex))
		fg.Parent = face

		local gloss = Instance.new("Frame")
		gloss.Size = UDim2.new(1, -12, 0, 7)
		gloss.Position = UDim2.fromOffset(6, 3)
		gloss.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		gloss.BackgroundTransparency = 0.72
		gloss.BorderSizePixel = 0
		gloss.Active = false
		gloss.ZIndex = 8
		gloss.Parent = face
		local gc = Instance.new("UICorner")
		gc.CornerRadius = UDim.new(0, 4)
		gc.Parent = gloss

		Components.CreateIconImage(face, tabDef.iconAssetId, UDim2.fromOffset(36, 36), UDim2.new(0.5, 0, 0, 4), 9, Vector2.new(0.5, 0))

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -6, 0, 18)
		lbl.Position = UDim2.new(0, 3, 1, -20)
		lbl.BackgroundTransparency = 1
		lbl.FontFace = Components.GetFont("ExtraBold")
		lbl.TextSize = 13
		lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
		lbl.Text = tabDef.label
		lbl.Active = false
		lbl.ZIndex = 9
		lbl.Parent = face
		Components.ApplyTextStroke(lbl, "#142642", 1.8)

		btn.Activated:Connect(function()
			callbacks.onToggleWindow(tabDef.id, nil)
		end)

		tabButtons[tabDef.id] = { btn = btn, face = face, lip = lip, grad = fg }
	end

	-- 5. CONTEXTUAL SELECTION DOCK (§18, hidden until selection)
	local ctxPanel, ctxBody = Components.CreatePanel({
		name = "ContextualDock",
		material = "ParchmentInner",
		size = UDim2.fromOffset(320, 108),
		position = UDim2.new(0.5, 0, 1, -98),
		anchorPoint = Vector2.new(0.5, 1),
		parent = contextual,
	})
	ctxPanel.Visible = false
	local ctxLbl = Instance.new("TextLabel")
	ctxLbl.Size = UDim2.new(1, -8, 0, 48)
	ctxLbl.BackgroundTransparency = 1
	ctxLbl.FontFace = Components.GetFont("Bold")
	ctxLbl.TextSize = 14
	ctxLbl.TextColor3 = Theme.Color(Tokens.HEX.TextDark)
	ctxLbl.TextWrapped = true
	ctxLbl.TextXAlignment = Enum.TextXAlignment.Left
	ctxLbl.Text = ""
	ctxLbl.ZIndex = 6
	ctxLbl.Parent = ctxBody

	local view = {}

	function view.Update(snap: { [string]: any })
		local keepLv = tonumber(snap.keepLevel) or 1
		local mergeCount = tonumber(snap.mergeCount) or 0
		local totalGs = if type(snap.king) == "table" then (tonumber(snap.king.totalGearScore) or 0) else 0
		keepTitleLbl.Text = string.format("Kale Lv.%d", keepLv)
		keepSubLbl.Text = string.format("Merge M%d  ·  GS %s", mergeCount, Theme.FormatNumber(totalGs))

		local res = snap.resources or {}
		local econ = snap.economy or {}
		local caps = econ.capacities or {}
		local rates = econ.ratesPerMin or {}

		for _, rDef in ipairs(Tokens.RESOURCES) do
			local w = resWidgets[rDef.id]
			if w then
				local val = if rDef.id == "Shard" then (tonumber(snap.shards) or 0) else (tonumber(res[rDef.id]) or 0)
				local cap = tonumber(caps[rDef.id]) or (if rDef.id == "Gold" then 4000 elseif rDef.id == "Shard" then 10000 else 800)
				local ratio = if cap > 0 then math.clamp(val / cap, 0, 1) else 0
				local locked = (rDef.id == "Iron" and mergeCount < 1 and not (econ.ironUnlocked == true))
				w.valueLbl.Text = if locked then "Kilitli" else string.format("%s/%s", Theme.FormatNumber(val), Theme.FormatNumber(cap))
				w.subLbl.Text = if locked then "Merge 1" elseif ratio >= 0.99 then "DOLU" else Theme.FormatRatePerMin(rates[rDef.id] or 0)
				w.subLbl.TextColor3 = Theme.Color(if locked then "#B8C4D0" elseif ratio >= 0.99 then "#FFD95C" else "#A8F09C")
				w.setFill(if locked then 0 else ratio, nil)
				if w.lastVal >= 0 and val > w.lastVal and Components.GetAnimationIntensity() ~= "Off" then
					w.popScale.Scale = 1.12
					TweenService:Create(w.popScale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
				end
				w.lastVal = val
			end
		end

		local foodBal = tonumber(res.Food) or 0
		foodWarn.Visible = (foodBal <= 0 and snap.resources ~= nil)

		local pendingCount = tonumber(snap.pendingRewardCount) or 0
		pendingBadge.Visible = pendingCount > 0
		pendingBadge.Text = tostring(pendingCount)

		-- Show dynamic status pills ONLY when active work or raid exists
		local cons = snap.construction or {}
		local jobs = if type(cons.activeJobs) == "table" then cons.activeJobs else {}
		local activeJobs = #jobs
		buildJobPill.Visible = activeJobs > 0
		local bTxt = buildJobPill:FindFirstChild("Text") :: TextLabel?
		if bTxt and activeJobs > 0 then
			local j1 = jobs[1]
			local jName = if type(j1) == "table" and j1.name then tostring(j1.name) else string.format("%d iş", activeJobs)
			local pct = if type(j1) == "table" and tonumber(j1.progress) then math.clamp(tonumber(j1.progress) :: number, 0, 1) else 0.5
			bTxt.Text = string.format("%s · %%%d", jName, math.floor(pct * 100))
			buildMiniFill.Size = UDim2.fromScale(pct, 1)
		end

		local def = snap.defense or {}
		local raidActive = def.activeRaidState ~= nil and def.activeRaidState ~= "Güvenli" and def.activeRaidState ~= "Barış"
		raidAlertPill.Visible = raidActive
		local rTxt = raidAlertPill:FindFirstChild("Text") :: TextLabel?
		if rTxt and raidActive then
			rTxt.Text = "Raid: " .. tostring(def.activeRaidState)
		end

		-- Clash-style rising gold active tab with smooth Back.Out tween
		local active = controller.state.openWindow
		local anim = Components.GetAnimationIntensity()
		for id, info in pairs(tabButtons) do
			local isActive = (active == id)
			local v = if isActive then Theme.BUTTON_VARIANTS.Primary else Theme.BUTTON_VARIANTS.Tab
			info.grad.Color = ColorSequence.new(Theme.Color(v.topHex), Theme.Color(v.botHex))
			info.lip.BackgroundColor3 = Theme.Color(v.lipHex)
			local targetSize = if isActive then UDim2.fromOffset(126, 76) else UDim2.fromOffset(126, 66)
			local targetPos = UDim2.fromOffset(info.btn.Position.X.Offset, if isActive then -4 else 8)
			if anim ~= "Off" then
				TweenService:Create(info.btn, TweenInfo.new(Tokens.ANIM.TabSwitch, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
					Size = targetSize,
					Position = targetPos,
				}):Play()
			else
				info.btn.Size = targetSize
				info.btn.Position = targetPos
			end
		end

		local ctx = controller.state.contextualTarget
		ctxPanel.Visible = (ctx ~= nil)
		if ctx then
			ctxLbl.Text = string.format("Seçili: %s (%s)", tostring(ctx.kind), tostring(ctx.id))
		end
	end

	return view
end

return MainHudView
