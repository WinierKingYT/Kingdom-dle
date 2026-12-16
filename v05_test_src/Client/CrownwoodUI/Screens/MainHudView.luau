--!strict
-- MainHudView.luau
-- R21.6 Obsidian-Gold Citadel Golden Master HUD:
-- 1. Top-Left: Borderless floating outlined resources directly over the 3D sky (+ glossy "+" buttons).
-- 2. Top-Center: Compact double-beveled dark-steel Keep Avatar + Level + glowing cyan progress pill.
-- 3. Right Rail: Chamfered dark-navy & antique-gold double-beveled quick-action tiles.
-- 4. Bottom Dock: Gold-trimmed obsidian-navy bridge bar with cyan-lit active tab & breakout icon.

local TweenService = game:GetService("TweenService")

local CrownwoodUI = script.Parent.Parent
local Tokens = require(CrownwoodUI:WaitForChild("DesignTokens"))
local Theme = require(CrownwoodUI:WaitForChild("Theme"))
local AssetRegistry = require(CrownwoodUI:WaitForChild("AssetRegistry"))
local Components = require(CrownwoodUI:WaitForChild("Components"))
local LayeredSurface = require(CrownwoodUI:WaitForChild("LayeredSurface"))

local MainHudView = {}

local function createQuickRailButton(opts: {
	name: string,
	label: string,
	iconAssetId: string,
	accentHex: string?,
	onClick: () -> (),
	parent: Instance,
}): (TextButton, TextLabel)
	local accent = opts.accentHex or Tokens.HEX.AgedGold

	local btn = Instance.new("TextButton")
	btn.Name = opts.name
	btn.Size = UDim2.fromOffset(62, 62)
	btn.BackgroundTransparency = 1
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.ZIndex = 6
	btn.Parent = opts.parent

	-- Outer dark armored shadow base
	local outer = Instance.new("Frame")
	outer.Name = "OuterBevel"
	outer.Size = UDim2.fromScale(1, 1)
	outer.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	outer.BorderSizePixel = 0
	outer.Active = false
	outer.ZIndex = 6
	outer.Parent = btn
	local oc = Instance.new("UICorner")
	oc.CornerRadius = UDim.new(0, 14)
	oc.Parent = outer
	local og = Instance.new("UIGradient")
	og.Rotation = 90
	og.Color = ColorSequence.new(Theme.Color("#223254"), Theme.Color("#0D1526"))
	og.Parent = outer
	local os = Instance.new("UIStroke")
	os.Color = Theme.Color("#050810")
	os.Thickness = 2.6
	os.Parent = outer

	-- Inner antique-gold stepped bevel frame (Image 3 style)
	local inner = Instance.new("Frame")
	inner.Name = "InnerGoldFrame"
	inner.Size = UDim2.new(1, -6, 1, -6)
	inner.Position = UDim2.fromOffset(3, 3)
	inner.BackgroundColor3 = Theme.Color("#131D34")
	inner.BorderSizePixel = 0
	inner.Active = false
	inner.ZIndex = 7
	inner.Parent = btn
	local ic = Instance.new("UICorner")
	ic.CornerRadius = UDim.new(0, 11)
	ic.Parent = inner
	local is = Instance.new("UIStroke")
	is.Color = Theme.Color(accent)
	is.Thickness = 2.0
	is.Parent = inner

	-- R21.8 Hand-Painted Sculpted Octagonal Antique-Gold Frame on Right Quick-Rail Tiles
	local octProps = AssetRegistry.GetImageProps("kit_quick_rail_octagon")
	if octProps.hasUploadedAsset then
		outer.Visible = false
		is.Enabled = false
		inner.BackgroundTransparency = 0.25
		local octArt = Instance.new("ImageLabel")
		octArt.Name = "SculptedOctagonFrame"
		octArt.Size = UDim2.new(1, 8, 1, 8)
		octArt.Position = UDim2.fromOffset(-4, -4)
		octArt.BackgroundTransparency = 1
		octArt.Image = octProps.image
		octArt.ScaleType = Enum.ScaleType.Fit
		octArt.Active = false
		octArt.ZIndex = 7
		octArt.Parent = btn
		AssetRegistry.WatchImageLoad(octArt, "kit_quick_rail_octagon", function()
			if octArt.Parent then octArt.Visible = false end
			outer.Visible = true
			is.Enabled = true
			inner.BackgroundTransparency = 0
		end)
	end
	local tileSurf = LayeredSurface.Attach(inner, { cornerRadius = 11, zBase = 7, topGloss = true })
	tileSurf:SetTexture("tex_hex_armor", {
		colorHex = accent,
		transparency = 0.72,
		tileSize = 24,
	})
	tileSurf:SetEffect("RadialGlow", {
		colorHex = accent,
		transparency = 0.52,
		position = UDim2.fromScale(0.5, 0.42),
	})
	tileSurf:SetUnderlayIcon(opts.iconAssetId, {
		colorHex = accent,
		transparency = 0.84,
		size = UDim2.fromOffset(48, 48),
		position = UDim2.fromScale(0.5, 0.46),
	})

	Components.CreateIconImage(inner, opts.iconAssetId, UDim2.fromOffset(30, 30), UDim2.new(0.5, 0, 0, 4), 9, Vector2.new(0.5, 0))

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -4, 0, 16)
	lbl.Position = UDim2.new(0, 2, 1, -17)
	lbl.BackgroundTransparency = 1
	lbl.FontFace = Components.GetFont("ExtraBold")
	lbl.TextSize = 11
	lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	lbl.Text = opts.label
	lbl.Active = false
	lbl.ZIndex = 9
	lbl.Parent = inner
	Components.ApplyTextStroke(lbl, "#060912", 1.8)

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
	bs.Color = Theme.Color("#3D080B")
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

	-- 1. TOP-LEFT BORDERLESS FLOATING RESOURCES (Image 0 style — zero heavy dark pill boxes!)
	local resWidgets: { [string]: { valueLbl: TextLabel, subLbl: TextLabel, fillBar: Frame, frame: Frame, popScale: UIScale, lastVal: number } } = {}
	local resCluster = Instance.new("Frame")
	resCluster.Name = "FloatingResourceStrip"
	resCluster.Size = UDim2.fromOffset(440, 76)
	resCluster.Position = UDim2.fromOffset(16, 10)
	resCluster.BackgroundTransparency = 1
	resCluster.ClipsDescendants = false
	resCluster.Parent = persistent

	local ORDERED_RES = { "Gold", "Wood", "Stone", "Food", "Iron", "Shard" }
	local resDefById: { [string]: any } = {}
	for _, rDef in ipairs(Tokens.RESOURCES) do
		resDefById[rDef.id] = rDef
	end

	for idx, resId in ipairs(ORDERED_RES) do
		local rDef = resDefById[resId]
		if rDef then
			local row = math.floor((idx - 1) / 3)
			local col = (idx - 1) % 3

			local cell = Instance.new("Frame")
			cell.Name = "Res_" .. rDef.id
			cell.Size = UDim2.fromOffset(142, 34)
			cell.Position = UDim2.fromOffset(col * 146, row * 38)
			cell.BackgroundTransparency = 1
			cell.ClipsDescendants = false
			cell.ZIndex = 6
			cell.Parent = resCluster

			local popScale = Instance.new("UIScale")
			popScale.Scale = 1
			popScale.Parent = cell

			-- Chunky bright floating painted resource icon
			Components.CreateIconImage(cell, rDef.iconAssetId, UDim2.fromOffset(32, 32), UDim2.fromOffset(0, 1), 8)

			-- Bold pure-white thick-black-stroked number directly over sky
			local valLbl = Instance.new("TextLabel")
			valLbl.Size = UDim2.fromOffset(82, 20)
			valLbl.Position = UDim2.fromOffset(36, 0)
			valLbl.BackgroundTransparency = 1
			valLbl.FontFace = Components.GetFont("ExtraBold")
			valLbl.TextSize = 17
			valLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
			valLbl.TextXAlignment = Enum.TextXAlignment.Left
			valLbl.TextTruncate = Enum.TextTruncate.AtEnd
			valLbl.Text = "0"
			valLbl.ZIndex = 8
			valLbl.Parent = cell
			Components.ApplyTextStroke(valLbl, "#060912", 2.6)

			-- Compact luminous rate tag beneath value
			local subLbl = Instance.new("TextLabel")
			subLbl.Size = UDim2.fromOffset(82, 12)
			subLbl.Position = UDim2.fromOffset(36, 19)
			subLbl.BackgroundTransparency = 1
			subLbl.FontFace = Components.GetFont("Bold")
			subLbl.TextSize = 11
			subLbl.TextColor3 = Theme.Color("#7BF588")
			subLbl.TextXAlignment = Enum.TextXAlignment.Left
			subLbl.Text = "+0/dk"
			subLbl.ZIndex = 8
			subLbl.Parent = cell
			Components.ApplyTextStroke(subLbl, "#060912", 1.6)

			-- Ultra-slim 3px micro capacity bar cleanly under value
			local track = Instance.new("Frame")
			track.Size = UDim2.fromOffset(76, 3)
			track.Position = UDim2.fromOffset(36, 32)
			track.BackgroundColor3 = Color3.fromRGB(8, 12, 22)
			track.BackgroundTransparency = 0.35
			track.BorderSizePixel = 0
			track.ZIndex = 7
			track.Parent = cell
			local tc = Instance.new("UICorner")
			tc.CornerRadius = UDim.new(1, 0)
			tc.Parent = track
			local fillBar = Instance.new("Frame")
			fillBar.Size = UDim2.fromScale(0, 1)
			fillBar.BackgroundColor3 = Theme.Color(rDef.hex)
			fillBar.BorderSizePixel = 0
			fillBar.ZIndex = 8
			fillBar.Parent = track
			local fc = Instance.new("UICorner")
			fc.CornerRadius = UDim.new(1, 0)
			fc.Parent = fillBar

			-- Glossy "+" quick button on Gold & Shard (Image 0 signature detail)
			if rDef.id == "Gold" or rDef.id == "Shard" then
				local plusBtn = Instance.new("TextButton")
				plusBtn.Name = "Plus_" .. rDef.id
				plusBtn.Size = UDim2.fromOffset(20, 20)
				plusBtn.Position = UDim2.fromOffset(118, 4)
				plusBtn.BackgroundColor3 = Theme.Color(if rDef.id == "Gold" then "#F2B632" else "#36C24E")
				plusBtn.FontFace = Components.GetFont("ExtraBold")
				plusBtn.TextSize = 15
				plusBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
				plusBtn.Text = "+"
				plusBtn.AutoButtonColor = false
				plusBtn.ZIndex = 9
				plusBtn.Parent = cell
				local pc = Instance.new("UICorner")
				pc.CornerRadius = UDim.new(0, 6)
				pc.Parent = plusBtn
				local ps = Instance.new("UIStroke")
				ps.Color = Color3.fromRGB(8, 12, 22)
				ps.Thickness = 1.8
				ps.Parent = plusBtn
				Components.ApplyTextStroke(plusBtn, "#08120B", 1.4)
				plusBtn.Activated:Connect(function()
					callbacks.onToggleWindow("Market", if rDef.id == "Shard" then "Wheels" else "Market")
				end)
			end

			resWidgets[rDef.id] = { valueLbl = valLbl, subLbl = subLbl, fillBar = fillBar, frame = cell, popScale = popScale, lastVal = -1 }
		end
	end

	-- 2. TOP-CENTER COMPACT DOUBLE-BEVELED KEEP AVATAR + LEVEL/XP PILL (Image 1 exact style!)
	local kingdomPill = Instance.new("Frame")
	kingdomPill.Name = "KingdomCrestPill"
	kingdomPill.Size = UDim2.fromOffset(252, 56)
	kingdomPill.AnchorPoint = Vector2.new(0.5, 0)
	kingdomPill.Position = UDim2.new(0.5, 0, 0, 10)
	kingdomPill.BackgroundTransparency = 1
	kingdomPill.ZIndex = 6
	kingdomPill.Parent = persistent

	-- Right joined rounded dark-steel XP pill
	local xpPill = Instance.new("Frame")
	xpPill.Name = "LevelXpPill"
	xpPill.Size = UDim2.fromOffset(206, 46)
	xpPill.Position = UDim2.fromOffset(44, 5)
	xpPill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	xpPill.BorderSizePixel = 0
	xpPill.ZIndex = 6
	xpPill.Parent = kingdomPill
	local xpc = Instance.new("UICorner")
	xpc.CornerRadius = UDim.new(0, 12)
	xpc.Parent = xpPill
	local xpg = Instance.new("UIGradient")
	xpg.Rotation = 90
	xpg.Color = ColorSequence.new(Theme.Color("#22314F"), Theme.Color("#11192B"))
	xpg.Parent = xpPill
	local xps = Instance.new("UIStroke")
	xps.Color = Theme.Color("#060A14")
	xps.Thickness = 2.6
	xps.Parent = xpPill
	local xpRim = Instance.new("Frame")
	xpRim.Size = UDim2.new(1, -4, 1, -4)
	xpRim.Position = UDim2.fromOffset(2, 2)
	xpRim.BackgroundTransparency = 1
	xpRim.ZIndex = 6
	xpRim.Parent = xpPill
	local xprc = Instance.new("UICorner")
	xprc.CornerRadius = UDim.new(0, 10)
	xprc.Parent = xpRim
	local xprs = Instance.new("UIStroke")
	xprs.Color = Theme.Color("#4B6491")
	xprs.Thickness = 1.4
	xprs.Parent = xpRim
	local xpSurf = LayeredSurface.Attach(xpPill, { cornerRadius = 12, zBase = 6, topGloss = true })
	xpSurf:SetTexture("tex_diagonal_stripe", { colorHex = "#6F94D6", transparency = 0.82, tileSize = 22 })
	xpSurf:SetEffect("RadialGlow", { colorHex = "#3CE6FF", transparency = 0.76, position = UDim2.fromScale(0.25, 0.5) })

	-- Left double-beveled dark-steel avatar square sitting proud in front
	local avBox = Instance.new("Frame")
	avBox.Name = "AvatarSocket"
	avBox.Size = UDim2.fromOffset(54, 54)
	avBox.Position = UDim2.fromOffset(0, 1)
	avBox.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	avBox.BorderSizePixel = 0
	avBox.ZIndex = 8
	avBox.Parent = kingdomPill
	local avc = Instance.new("UICorner")
	avc.CornerRadius = UDim.new(0, 12)
	avc.Parent = avBox
	local avg = Instance.new("UIGradient")
	avg.Rotation = 90
	avg.Color = ColorSequence.new(Theme.Color("#2D3F63"), Theme.Color("#121B2E"))
	avg.Parent = avBox
	local avs = Instance.new("UIStroke")
	avs.Color = Theme.Color("#060A14")
	avs.Thickness = 2.8
	avs.Parent = avBox
	local avInner = Instance.new("Frame")
	avInner.Size = UDim2.new(1, -6, 1, -6)
	avInner.Position = UDim2.fromOffset(3, 3)
	avInner.BackgroundColor3 = Theme.Color("#0C1322")
	avInner.BorderSizePixel = 0
	avInner.ZIndex = 8
	avInner.Parent = avBox
	local avic = Instance.new("UICorner")
	avic.CornerRadius = UDim.new(0, 9)
	avic.Parent = avInner
	local avis = Instance.new("UIStroke")
	avis.Color = Theme.Color("#5D78A8")
	avis.Thickness = 1.4
	avis.Parent = avInner
	Components.CreateIconImage(avInner, "bldg_keep", UDim2.fromOffset(38, 38), UDim2.fromScale(0.5, 0.5), 9, Vector2.new(0.5, 0.5))

	local keepTitleLbl = Instance.new("TextLabel")
	keepTitleLbl.Name = "KeepLevel"
	keepTitleLbl.Size = UDim2.new(1, -24, 0, 20)
	keepTitleLbl.Position = UDim2.fromOffset(18, 4)
	keepTitleLbl.BackgroundTransparency = 1
	keepTitleLbl.FontFace = Components.GetFont("ExtraBold")
	keepTitleLbl.TextSize = 15
	keepTitleLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	keepTitleLbl.TextXAlignment = Enum.TextXAlignment.Left
	keepTitleLbl.Text = "Kale Lv.1 · M0"
	keepTitleLbl.ZIndex = 8
	keepTitleLbl.Parent = xpPill
	Components.ApplyTextStroke(keepTitleLbl, "#060912", 1.8)

	local keepSubLbl = Instance.new("TextLabel")
	keepSubLbl.Name = "MergeAndGS"
	keepSubLbl.Size = UDim2.fromOffset(74, 16)
	keepSubLbl.Position = UDim2.new(1, -80, 0, 6)
	keepSubLbl.BackgroundTransparency = 1
	keepSubLbl.FontFace = Components.GetFont("ExtraBold")
	keepSubLbl.TextSize = 12
	keepSubLbl.TextColor3 = Theme.Color(Tokens.HEX.AgedGoldBright)
	keepSubLbl.TextXAlignment = Enum.TextXAlignment.Right
	keepSubLbl.Text = "GS 0"
	keepSubLbl.ZIndex = 8
	keepSubLbl.Parent = xpPill
	Components.ApplyTextStroke(keepSubLbl, "#060912", 1.5)

	-- Glowing cyan-blue XP / Keep Progress Bar inside pill
	local xpTrack = Instance.new("Frame")
	xpTrack.Name = "CyanXpTrack"
	xpTrack.Size = UDim2.new(1, -28, 0, 11)
	xpTrack.Position = UDim2.fromOffset(18, 28)
	xpTrack.BackgroundColor3 = Theme.Color("#070B15")
	xpTrack.BorderSizePixel = 0
	xpTrack.ZIndex = 7
	xpTrack.Parent = xpPill
	local xtc = Instance.new("UICorner")
	xtc.CornerRadius = UDim.new(1, 0)
	xtc.Parent = xpTrack
	local xts = Instance.new("UIStroke")
	xts.Color = Theme.Color("#223254")
	xts.Thickness = 1.2
	xts.Parent = xpTrack
	local xpFill = Instance.new("Frame")
	xpFill.Name = "Fill"
	xpFill.Size = UDim2.fromScale(0.35, 1)
	xpFill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	xpFill.BorderSizePixel = 0
	xpFill.ZIndex = 8
	xpFill.Parent = xpTrack
	local xfc = Instance.new("UICorner")
	xfc.CornerRadius = UDim.new(1, 0)
	xfc.Parent = xpFill
	local xfg = Instance.new("UIGradient")
	xfg.Color = ColorSequence.new(Theme.Color("#1E7BFF"), Theme.Color("#4CF2FF"))
	xfg.Parent = xpFill

	-- Dynamic Compact Status Pills below Top-Left resources (HIDDEN when idle — ZERO empty side boxes!)
	local dynamicStack = Instance.new("Frame")
	dynamicStack.Name = "ActiveStatusPills"
	dynamicStack.Size = UDim2.fromOffset(244, 96)
	dynamicStack.Position = UDim2.fromOffset(16, 90)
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
	buildJobPill.BackgroundColor3 = Theme.Color("#10172A")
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
	Components.ApplyTextStroke(buildJobText, "#060912", 1.5)
	local buildMiniTrack = Instance.new("Frame")
	buildMiniTrack.Name = "MiniProgressTrack"
	buildMiniTrack.Size = UDim2.new(1, -50, 0, 6)
	buildMiniTrack.Position = UDim2.new(0, 40, 1, -11)
	buildMiniTrack.BackgroundColor3 = Theme.Color("#070B15")
	buildMiniTrack.BorderSizePixel = 0
	buildMiniTrack.ZIndex = 8
	buildMiniTrack.Parent = buildJobPill
	local bmtc = Instance.new("UICorner")
	bmtc.CornerRadius = UDim.new(1, 0)
	bmtc.Parent = buildMiniTrack
	local buildMiniFill = Instance.new("Frame")
	buildMiniFill.Name = "Fill"
	buildMiniFill.Size = UDim2.fromScale(0, 1)
	buildMiniFill.BackgroundColor3 = Theme.Color(Tokens.HEX.IceCyan)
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
		borderHex = Tokens.HEX.AgedGoldBright,
		textHex = "#FFFFFF",
		textStrokeHex = "#3D080B",
		height = 30,
		parent = dynamicStack,
	})
	raidAlertPill.Visible = false

	-- Food-0 penalty banner (hidden unless food == 0)
	local foodWarn = Instance.new("TextLabel")
	foodWarn.Name = "FoodPenaltyBanner"
	foodWarn.Size = UDim2.fromOffset(380, 28)
	foodWarn.Position = UDim2.new(0.5, 0, 0, 72)
	foodWarn.AnchorPoint = Vector2.new(0.5, 0)
	foodWarn.BackgroundColor3 = Theme.Color(Tokens.HEX.Crimson)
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
	fws.Color = Theme.Color(Tokens.HEX.AgedGoldBright)
	fws.Thickness = 2
	fws.Parent = foodWarn

	-- 3. RIGHT-SIDE VERTICAL QUICK ICON RAIL (Image 3 style — double-beveled obsidian & antique gold tiles)
	local quickRail = Instance.new("Frame")
	quickRail.Name = "RightQuickIconRail"
	quickRail.Size = UDim2.fromOffset(66, 424)
	quickRail.Position = UDim2.new(1, -16, 0.5, 10)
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
		accentHex = "#FFD86B",
		onClick = function() callbacks.onToggleWindow("Market", "Pending") end,
		parent = quickRail,
	})
	qBtn1.LayoutOrder = 1
	local qBtn2 = createQuickRailButton({
		name = "Quick_Daily",
		label = "Günlük",
		iconAssetId = "sys_daily",
		accentHex = "#C99A3B",
		onClick = function() callbacks.onToggleWindow("Meta", "Daily") end,
		parent = quickRail,
	})
	qBtn2.LayoutOrder = 2
	local qBtn3 = createQuickRailButton({
		name = "Quick_Market",
		label = "Pazar",
		iconAssetId = "sys_market",
		accentHex = "#C99A3B",
		onClick = function() callbacks.onToggleWindow("Market", "Market") end,
		parent = quickRail,
	})
	qBtn3.LayoutOrder = 3
	local qBtn4 = createQuickRailButton({
		name = "Quick_Map",
		label = "Harita",
		iconAssetId = "sys_citadel",
		accentHex = "#5A89C7",
		onClick = function() callbacks.onToggleWindow("WorldMap", "Map") end,
		parent = quickRail,
	})
	qBtn4.LayoutOrder = 4
	local qBtn5 = createQuickRailButton({
		name = "Quick_Dungeon",
		label = "Zindan",
		iconAssetId = "sys_dungeon",
		accentHex = "#D95B66",
		onClick = function() callbacks.onToggleWindow("WorldMap", "Dungeon") end,
		parent = quickRail,
	})
	qBtn5.LayoutOrder = 5
	local qBtn6 = createQuickRailButton({
		name = "Quick_Arena",
		label = "Arena",
		iconAssetId = "sys_arena",
		accentHex = "#C99A3B",
		onClick = function() callbacks.onToggleWindow("Meta", "Arena") end,
		parent = quickRail,
	})
	qBtn6.LayoutOrder = 6

	-- 4. BOTTOM-CENTER GOLD-TRIMMED OBSIDIAN BRIDGE DOCK (Image 2 style — cyan bottom glow + breakout active icon!)
	local navBar = Instance.new("Frame")
	navBar.Name = "BottomNavBar"
	navBar.Size = UDim2.fromOffset(684, 72)
	navBar.Position = UDim2.new(0.5, 0, 1, -10)
	navBar.AnchorPoint = Vector2.new(0.5, 1)
	navBar.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	navBar.BorderSizePixel = 0
	navBar.ClipsDescendants = false
	navBar.ZIndex = 5
	navBar.Parent = nav
	local nbc = Instance.new("UICorner")
	nbc.CornerRadius = UDim.new(0, 14)
	nbc.Parent = navBar
	local nbg = Instance.new("UIGradient")
	nbg.Rotation = 90
	nbg.Color = ColorSequence.new(Theme.Color("#1E2C47"), Theme.Color("#0C1322"))
	nbg.Parent = navBar
	local nbs = Instance.new("UIStroke")
	nbs.Color = Theme.Color(Tokens.HEX.AgedGold)
	nbs.Thickness = 2.8
	nbs.Parent = navBar

	-- Dark outer shadow around bottom dock
	local navShadow = Instance.new("Frame")
	navShadow.Size = UDim2.new(1, 8, 1, 8)
	navShadow.Position = UDim2.fromOffset(-4, 3)
	navShadow.BackgroundColor3 = Theme.Color("#04060C")
	navShadow.BackgroundTransparency = 0.40
	navShadow.BorderSizePixel = 0
	navShadow.ZIndex = 4
	navShadow.Parent = navBar
	local nsc = Instance.new("UICorner")
	nsc.CornerRadius = UDim.new(0, 16)
	nsc.Parent = navShadow

	-- R21.8 Hand-Painted Sculpted Trapezoid Gold-Trimmed Bridge Dock (when uploaded!)
	local dockKitProps = AssetRegistry.GetImageProps("kit_bottom_dock_bridge")
	if dockKitProps.hasUploadedAsset then
		navBar.BackgroundTransparency = 1
		nbs.Enabled = false
		navShadow.Visible = false
		local dockArt = Instance.new("ImageLabel")
		dockArt.Name = "SculptedTrapezoidDock"
		dockArt.Size = UDim2.new(1, 56, 1, 16)
		dockArt.AnchorPoint = Vector2.new(0.5, 0.5)
		dockArt.Position = UDim2.fromScale(0.5, 0.5)
		dockArt.BackgroundTransparency = 1
		dockArt.Image = dockKitProps.image
		dockArt.ScaleType = Enum.ScaleType.Stretch
		dockArt.Active = false
		dockArt.ZIndex = 5
		dockArt.Parent = navBar
		AssetRegistry.WatchImageLoad(dockArt, "kit_bottom_dock_bridge", function()
			if dockArt.Parent then dockArt.Visible = false end
			navBar.BackgroundTransparency = 0
			nbs.Enabled = true
			navShadow.Visible = true
		end)
	end

	-- R21.7 Layered Hex-Armor texture inside Bottom Navigation Dock
	local dockSurf = LayeredSurface.Attach(navBar, { cornerRadius = 14, zBase = 5, topGloss = true })
	dockSurf:SetTexture("tex_hex_armor", { colorHex = "#6F94D6", transparency = 0.80, tileSize = 34 })

	local tabButtons: { [string]: { btn: TextButton, glow: Frame, bottomBar: Frame, iconImg: ImageLabel?, lbl: TextLabel } } = {}
	local slotW = 132
	local gap = 4
	local totalW = #Tokens.MAIN_TABS * slotW + (#Tokens.MAIN_TABS - 1) * gap
	local startX = math.floor((684 - totalW) / 2)

	for tabIdx, tabDef in ipairs(Tokens.MAIN_TABS) do
		local xPos = startX + (tabIdx - 1) * (slotW + gap)

		-- Subtle vertical hairline divider between tabs
		if tabIdx > 1 then
			local div = Instance.new("Frame")
			div.Size = UDim2.new(0, 1, 1, -18)
			div.Position = UDim2.fromOffset(xPos - 2, 9)
			div.BackgroundColor3 = Theme.Color("#334B75")
			div.BackgroundTransparency = 0.45
			div.BorderSizePixel = 0
			div.ZIndex = 6
			div.Parent = navBar
		end

		local btn = Instance.new("TextButton")
		btn.Name = "Tab_" .. tabDef.id
		btn.Size = UDim2.fromOffset(slotW, 68)
		btn.Position = UDim2.fromOffset(xPos, 2)
		btn.BackgroundTransparency = 1
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.ClipsDescendants = false
		btn.ZIndex = 7
		btn.Parent = navBar

		-- Translucent cyan-blue active illumination wash inside tab
		local glow = Instance.new("Frame")
		glow.Name = "ActiveGlow"
		glow.Size = UDim2.new(1, -4, 1, -4)
		glow.Position = UDim2.fromOffset(2, 2)
		glow.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		glow.BorderSizePixel = 0
		glow.Visible = false
		glow.Active = false
		glow.ZIndex = 6
		glow.Parent = btn
		local gc = Instance.new("UICorner")
		gc.CornerRadius = UDim.new(0, 10)
		gc.Parent = glow
		local gg = Instance.new("UIGradient")
		gg.Rotation = 90
		gg.Color = ColorSequence.new(Theme.Color("#1A3D6E"), Theme.Color("#2CB8E8"))
		gg.Transparency = NumberSequence.new(0.55, 0.20)
		gg.Parent = glow
		local tabGlowSurf = LayeredSurface.Attach(glow, { cornerRadius = 10, zBase = 6 })
		tabGlowSurf:SetTexture("tex_diagonal_stripe", { colorHex = "#6BF4FF", transparency = 0.76, tileSize = 20 })
		tabGlowSurf:SetEffect("RadialGlow", { colorHex = "#3CE6FF", transparency = 0.48, position = UDim2.fromScale(0.5, 0.75) })

		-- Bright glowing cyan bottom accent strip (Image 2 exact detail!)
		local bottomBar = Instance.new("Frame")
		bottomBar.Name = "ActiveCyanBar"
		bottomBar.Size = UDim2.new(1, -10, 0, 3)
		bottomBar.Position = UDim2.new(0, 5, 1, -4)
		bottomBar.BackgroundColor3 = Theme.Color(Tokens.HEX.IceCyan)
		bottomBar.BorderSizePixel = 0
		bottomBar.Visible = false
		bottomBar.Active = false
		bottomBar.ZIndex = 9
		bottomBar.Parent = btn
		local bbc = Instance.new("UICorner")
		bbc.CornerRadius = UDim.new(1, 0)
		bbc.Parent = bottomBar

		local iconImg = Components.CreateIconImage(btn, tabDef.iconAssetId, UDim2.fromOffset(38, 38), UDim2.new(0.5, 0, 0, 4), 10, Vector2.new(0.5, 0))

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -6, 0, 18)
		lbl.Position = UDim2.new(0, 3, 1, -21)
		lbl.BackgroundTransparency = 1
		lbl.FontFace = Components.GetFont("ExtraBold")
		lbl.TextSize = 13
		lbl.TextColor3 = Theme.Color("#C7D6F0")
		lbl.Text = tabDef.label
		lbl.Active = false
		lbl.ZIndex = 10
		lbl.Parent = btn
		Components.ApplyTextStroke(lbl, "#060912", 1.8)

		btn.Activated:Connect(function()
			callbacks.onToggleWindow(tabDef.id, nil)
		end)

		tabButtons[tabDef.id] = { btn = btn, glow = glow, bottomBar = bottomBar, iconImg = iconImg, lbl = lbl }
	end

	-- 5. CONTEXTUAL SELECTION DOCK (§18, hidden until selection)
	local ctxPanel, ctxBody = Components.CreatePanel({
		name = "ContextualDock",
		material = "ParchmentInner",
		size = UDim2.fromOffset(320, 108),
		position = UDim2.new(0.5, 0, 1, -92),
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
		keepTitleLbl.Text = string.format("Kale Lv.%d · M%d", keepLv, mergeCount)
		keepSubLbl.Text = string.format("GS %s", Theme.FormatNumber(totalGs))
		local keepMax = math.max(5, (mergeCount + 1) * 5)
		xpFill.Size = UDim2.fromScale(math.clamp(keepLv / keepMax, 0.12, 1), 1)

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
				w.valueLbl.Text = if locked then "Kilitli" else Theme.FormatNumber(val)
				w.subLbl.Text = if locked then "Merge 1" elseif ratio >= 0.99 then "DOLU" else Theme.FormatRatePerMin(rates[rDef.id] or 0)
				w.subLbl.TextColor3 = Theme.Color(if locked then "#95AAD0" elseif ratio >= 0.99 then "#FFD86B" else "#7BF588")
				w.fillBar.Size = UDim2.fromScale(if locked then 0 else ratio, 1)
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

		-- Image 2 style: active tab gets cyan bottom glow + icon breaks upward above gold rim!
		local active = controller.state.openWindow
		local anim = Components.GetAnimationIntensity()
		for id, info in pairs(tabButtons) do
			local isActive = (active == id)
			info.glow.Visible = isActive
			info.bottomBar.Visible = isActive
			info.lbl.TextColor3 = if isActive then Color3.fromRGB(255, 255, 255) else Theme.Color("#B8C9E8")
			if info.iconImg then
				local targetPos = if isActive then UDim2.new(0.5, 0, 0, -10) else UDim2.new(0.5, 0, 0, 4)
				local targetSize = if isActive then UDim2.fromOffset(48, 48) else UDim2.fromOffset(38, 38)
				if anim ~= "Off" then
					TweenService:Create(info.iconImg, TweenInfo.new(Tokens.ANIM.TabSwitch, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
						Size = targetSize,
						Position = targetPos,
					}):Play()
				else
					info.iconImg.Size = targetSize
					info.iconImg.Position = targetPos
				end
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
