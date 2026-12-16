--!strict
-- Components.luau
-- R21.4 Crownwood Front-Page Hybrid Roblox UI component library.
-- Panels, buttons, tabs, and rarity card frames use crisp multi-layer native Roblox UI
-- (drop shadow + chunky dark UIStroke + top glossy highlight + 3D bottom lip + saturated UIGradient),
-- while real uploaded painted PNGs render as large crisp Icons, Portraits, Stage Badges, and Crests.

local TweenService = game:GetService("TweenService")

local CrownwoodUI = script.Parent
local Tokens = require(CrownwoodUI:WaitForChild("DesignTokens"))
local Theme = require(CrownwoodUI:WaitForChild("Theme"))
local AssetRegistry = require(CrownwoodUI:WaitForChild("AssetRegistry"))
local LayeredSurface = require(CrownwoodUI:WaitForChild("LayeredSurface"))

local Components = {}
Components.LayeredSurface = LayeredSurface

local FONT_EXTRABOLD = Font.fromEnum(Enum.Font.BuilderSansExtraBold)
local FONT_BOLD = Font.fromEnum(Enum.Font.BuilderSansBold)
local FONT_MEDIUM = Font.fromEnum(Enum.Font.BuilderSansMedium)

local animationIntensity = "Full" -- "Full" | "Reduced" | "Off"

function Components.SetAnimationIntensity(mode: string)
	if mode == "Full" or mode == "Reduced" or mode == "Off" then
		animationIntensity = mode
		LayeredSurface.SetAnimationIntensity(mode)
	end
end

function Components.GetAnimationIntensity(): string
	return animationIntensity
end

-- P0.1: Portable inner depth helper (subtle bottom bevel shade + crisp 1.4px white inner highlight rim)
-- Never covers card fill (in Sibling ZIndexBehavior, children always render above their parent!)
function Components.AddInnerBevelAndShadow(target: Frame, cornerRadius: number, zBase: number)
	local botShade = Instance.new("Frame")
	botShade.Name = "CardBottomShade"
	botShade.Size = UDim2.new(1, -6, 0, 4)
	botShade.Position = UDim2.new(0, 3, 1, -5)
	botShade.BackgroundColor3 = Theme.Color("#2A160A")
	botShade.BackgroundTransparency = 0.84
	botShade.BorderSizePixel = 0
	botShade.Active = false
	botShade.ZIndex = zBase + 1
	botShade.Parent = target
	local sc = Instance.new("UICorner")
	sc.CornerRadius = UDim.new(0, 3)
	sc.Parent = botShade

	local bevel = Instance.new("Frame")
	bevel.Name = "InnerHighlightBevel"
	bevel.Size = UDim2.new(1, -4, 1, -4)
	bevel.Position = UDim2.fromOffset(2, 2)
	bevel.BackgroundTransparency = 1
	bevel.Active = false
	bevel.ZIndex = zBase + 1
	bevel.Parent = target
	local bc = Instance.new("UICorner")
	bc.CornerRadius = UDim.new(0, math.max(2, cornerRadius - 2))
	bc.Parent = bevel
	local bs = Instance.new("UIStroke")
	bs.Color = Color3.fromRGB(255, 255, 255)
	bs.Transparency = 0.46
	bs.Thickness = 1.4
	bs.Parent = bevel
end

-- P1.6: Gentle staggered entrance for first 12 visible grid cards (respects animationIntensity)
function Components.AnimateGridStagger(grid: ScrollingFrame)
	if animationIntensity ~= "Full" then
		return
	end
	local idx = 0
	for _, child in ipairs(grid:GetChildren()) do
		if child:IsA("Frame") and idx < 12 then
			idx += 1
			local sc = Instance.new("UIScale")
			sc.Scale = 0.91
			sc.Parent = child
			local delaySec = (idx - 1) * 0.022
			task.delay(delaySec, function()
				if sc and sc.Parent then
					TweenService:Create(sc, TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
						Scale = 1.0,
					}):Play()
				end
			end)
		end
	end
end

function Components.GetFont(weight: string?): Font
	if weight == "ExtraBold" then
		return FONT_EXTRABOLD
	elseif weight == "Medium" then
		return FONT_MEDIUM
	end
	return FONT_BOLD
end

function Components.ApplyTextStroke(lbl: TextLabel | TextButton, colorHex: string?, thickness: number?): UIStroke
	local st = Instance.new("UIStroke")
	st.Color = Theme.Color(colorHex or "#1E1208")
	st.Thickness = thickness or 2
	st.LineJoinMode = Enum.LineJoinMode.Round
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	st.Parent = lbl
	return st
end

function Components.CreateIconImage(
	parent: Instance,
	assetId: string?,
	size: UDim2,
	position: UDim2,
	zIndex: number?,
	anchorPoint: Vector2?
): ImageLabel?
	if not assetId or assetId == "" then
		return nil
	end
	local props = AssetRegistry.GetImageProps(assetId)
	if not props.hasUploadedAsset then
		return nil
	end
	local img = Instance.new("ImageLabel")
	local ok, err = pcall(function()
		img.Name = "Icon_" .. assetId
		img.Size = size
		img.Position = position
		img.AnchorPoint = anchorPoint or Vector2.new(0, 0)
		img.BackgroundTransparency = 1
		img.Image = props.image
		img.ScaleType = Enum.ScaleType.Fit
		img.Active = false
		img.ZIndex = zIndex or 6
		img.Parent = parent
	end)
	if not ok then
		img:Destroy()
		AssetRegistry.MarkLoadFailed(assetId, tostring(err))
		return nil
	end
	AssetRegistry.WatchImageLoad(img, assetId)
	return img
end

-- Seamless tiled texture overlay (wood grain, parchment vellum)
function Components.CreateTiledTexture(
	parent: Instance,
	assetId: string,
	tileSize: number,
	transparency: number,
	zIndex: number?,
	colorHex: string?
): ImageLabel?
	local props = AssetRegistry.GetImageProps(assetId)
	if not props.hasUploadedAsset then
		return nil
	end
	local img = Instance.new("ImageLabel")
	local ok, err = pcall(function()
		img.Name = "Tile_" .. assetId
		img.Size = UDim2.fromScale(1, 1)
		img.BackgroundTransparency = 1
		img.Image = props.image
		img.ImageTransparency = transparency
		if colorHex then
			img.ImageColor3 = Theme.Color(colorHex)
		end
		img.ScaleType = Enum.ScaleType.Tile
		img.TileSize = UDim2.fromOffset(tileSize, tileSize)
		img.Active = false
		img.ZIndex = zIndex or 3
		img.Parent = parent
	end)
	if not ok then
		img:Destroy()
		AssetRegistry.MarkLoadFailed(assetId, tostring(err))
		return nil
	end
	AssetRegistry.WatchImageLoad(img, assetId)
	return img
end

-- Soft tinted radial sunburst halo behind Epic/Legendary/Mythic art & Day 7 grand reward
function Components.CreateSunburstBackdrop(
	parent: Instance,
	colorHex: string,
	sizePx: number,
	zIndex: number?,
	animate: boolean?
): ImageLabel?
	local props = AssetRegistry.GetImageProps("fx_sunburst_halo")
	if not props.hasUploadedAsset then
		return nil
	end
	local img = Instance.new("ImageLabel")
	local ok, err = pcall(function()
		img.Name = "SunburstHalo"
		img.Size = UDim2.fromOffset(sizePx, sizePx)
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.Position = UDim2.fromScale(0.5, 0.5)
		img.BackgroundTransparency = 1
		img.Image = props.image
		img.ImageColor3 = Theme.Color(colorHex)
		img.ImageTransparency = 0.22
		img.ScaleType = Enum.ScaleType.Fit
		img.Active = false
		img.ZIndex = zIndex or 7
		img.Parent = parent
	end)
	if not ok then
		img:Destroy()
		AssetRegistry.MarkLoadFailed("fx_sunburst_halo", tostring(err))
		return nil
	end
	AssetRegistry.WatchImageLoad(img, "fx_sunburst_halo")
	if animate and animationIntensity == "Full" then
		local tw = TweenService:Create(
			img,
			TweenInfo.new(18, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1, false),
			{ Rotation = 360 }
		)
		tw:Play()
		img.AncestryChanged:Connect(function(_, newParent)
			if newParent == nil then
				tw:Cancel()
			end
		end)
	end
	return img
end

-- Turkish-aware UTF-8 uppercase helper (Lua string.upper is ASCII-only and breaks İ/I/Ş/Ğ/Ö/Ü/Ç)
local function upperTR(s: string): string
	local out = string.gsub(s, "i", "İ")
	out = string.gsub(out, "ı", "I")
	out = string.gsub(out, "ş", "Ş")
	out = string.gsub(out, "ğ", "Ğ")
	out = string.gsub(out, "ü", "Ü")
	out = string.gsub(out, "ö", "Ö")
	out = string.gsub(out, "ç", "Ç")
	return string.upper(out)
end

-- Compact rounded pill with optional painted PNG icon + bold text (cost pills, status chips, counters)
function Components.CreateIconPill(opts: {
	name: string?,
	iconAssetId: string?,
	text: string,
	bgHex: string?,
	borderHex: string?,
	textHex: string?,
	textStrokeHex: string?,
	width: number?,
	height: number?,
	position: UDim2?,
	parent: Instance,
	zIndex: number?,
}): Frame
	local h = opts.height or 26
	local pill = Instance.new("Frame")
	pill.Name = opts.name or "IconPill"
	pill.Size = UDim2.fromOffset(opts.width or 0, h)
	if opts.position then
		pill.Position = opts.position
	end
	pill.AutomaticSize = if opts.width == nil then Enum.AutomaticSize.X else Enum.AutomaticSize.None
	pill.BackgroundColor3 = Theme.Color(opts.bgHex or "#16223A")
	pill.BorderSizePixel = 0
	pill.ZIndex = opts.zIndex or 6
	pill.Parent = opts.parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, math.floor(h / 2))
	corner.Parent = pill

	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.Color(opts.borderHex or "#3A5380")
	stroke.Thickness = 1.5
	stroke.Parent = pill

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 7)
	pad.PaddingRight = UDim.new(0, 8)
	pad.Parent = pill

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = pill

	if opts.iconAssetId then
		local ic = Components.CreateIconImage(pill, opts.iconAssetId, UDim2.fromOffset(h - 6, h - 6), UDim2.fromOffset(0, 0), (opts.zIndex or 6) + 1)
		if ic then
			ic.LayoutOrder = 1
		end
	end

	local lbl = Instance.new("TextLabel")
	lbl.Name = "Text"
	lbl.LayoutOrder = 2
	lbl.AutomaticSize = Enum.AutomaticSize.X
	lbl.Size = UDim2.new(0, 0, 1, 0)
	lbl.BackgroundTransparency = 1
	lbl.FontFace = FONT_BOLD
	lbl.TextSize = 13
	lbl.TextColor3 = Theme.Color(opts.textHex or Tokens.HEX.TextDark)
	lbl.Text = opts.text
	lbl.ZIndex = (opts.zIndex or 6) + 1
	lbl.Parent = pill
	if opts.textStrokeHex then
		Components.ApplyTextStroke(lbl, opts.textStrokeHex, 1.5)
	end

	return pill
end

-- Creates the 10-layer ScreenGui hierarchy (§16) with shared desktop UIScale
function Components.CreateLayeredScreenGuis(playerGui: Instance): ({ [string]: ScreenGui }, { [string]: UIScale })
	local layers: { [string]: ScreenGui } = {}
	local scales: { [string]: UIScale } = {}
	for name, order in pairs(Tokens.DISPLAY_ORDER) do
		local existing = playerGui:FindFirstChild("Crownwood_" .. name)
		if existing then
			existing:Destroy()
		end
		local sg = Instance.new("ScreenGui")
		sg.Name = "Crownwood_" .. name
		sg.DisplayOrder = order
		sg.ResetOnSpawn = false
		sg.IgnoreGuiInset = false
		sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		sg.Parent = playerGui

		local sc = Instance.new("UIScale")
		sc.Name = "DesktopScale"
		sc.Scale = 1
		sc.Parent = sg

		layers[name] = sg
		scales[name] = sc
	end
	return layers, scales
end

-- Bright Front-Page Medieval Window Panel (Warm Chestnut Wood + Radiant Gold Rim + Bright Parchment Well)
-- NEVER puts UIGradient on CanvasGroup (eliminates dark tinting bug completely!)
-- R21.7 7-Layer Composable Obsidian-Gold Citadel Modal + Textured External Bookmark Tabs
function Components.CreatePanel(opts: {
	name: string,
	material: string?,
	size: UDim2,
	position: UDim2?,
	anchorPoint: Vector2?,
	title: string?,
	closable: boolean?,
	animateOpen: boolean?,
	onClose: (() -> ())?,
	sideTabs: { { key: string, label: string, colorHex: string?, active: boolean?, onClick: () -> () } }?,
	trayTexture: string?,
	trayTextureHex: string?,
	trayTextureTransparency: number?,
	trayTileSize: number?,
	parent: Instance,
}): (Frame, Frame)
	local matKey = opts.material or "WalnutMain"
	local mat = Theme.MATERIALS[matKey] or Theme.MATERIALS.WalnutMain
	local isMainWindow = (matKey == "WalnutMain" and opts.size.X.Offset >= 360)

	local root = Instance.new("Frame")
	root.Name = opts.name
	root.Size = opts.size
	root.Position = opts.position or UDim2.fromScale(0.5, 0.5)
	root.AnchorPoint = opts.anchorPoint or Vector2.new(0.5, 0.5)
	root.BackgroundTransparency = 1
	root.ClipsDescendants = false
	root.Parent = opts.parent

	-- Layer 0.5: Deep ambient drop shadow behind outer silhouette
	local shadow = Instance.new("Frame")
	shadow.Name = "DropShadow"
	shadow.Size = UDim2.new(1, 10, 1, 12)
	shadow.Position = UDim2.fromOffset(-5, 8)
	shadow.BackgroundColor3 = Theme.Color(Tokens.HEX.Shadow)
	shadow.BackgroundTransparency = 0.36
	shadow.BorderSizePixel = 0
	shadow.ZIndex = 1
	shadow.Parent = root
	local shc = Instance.new("UICorner")
	shc.CornerRadius = UDim.new(0, Tokens.RADIUS.Panel + 4)
	shc.Parent = shadow

	-- Layer 5 (Side Extension): External Protruding Bookmark / Ribbon Tabs (Reference 2)
	if opts.sideTabs and #opts.sideTabs > 0 then
		local tabRail = Instance.new("Frame")
		tabRail.Name = "ExternalBookmarkTabs"
		tabRail.Size = UDim2.fromOffset(128, math.max(240, #opts.sideTabs * 46))
		tabRail.Position = UDim2.new(1, -2, 0, 56)
		tabRail.BackgroundTransparency = 1
		tabRail.ClipsDescendants = false
		tabRail.ZIndex = 2
		tabRail.Parent = root
		local trl = Instance.new("UIListLayout")
		trl.FillDirection = Enum.FillDirection.Vertical
		trl.Padding = UDim.new(0, 6)
		trl.SortOrder = Enum.SortOrder.LayoutOrder
		trl.Parent = tabRail

		local DEFAULT_TAB_COLORS = { "#2E7CF6", "#D9A441", "#9E4CE0", "#2EB84A", "#E04850", "#22B8CF", "#E67E22" }
		for idx, stDef in ipairs(opts.sideTabs) do
			local isAct = stDef.active == true
			local accentHex = stDef.colorHex or DEFAULT_TAB_COLORS[((idx - 1) % #DEFAULT_TAB_COLORS) + 1]
			local tabW = if isAct then 114 else 98

			local tBtn = Instance.new("TextButton")
			tBtn.Name = "SideTab_" .. stDef.key
			tBtn.LayoutOrder = idx
			tBtn.Size = UDim2.fromOffset(tabW, 40)
			tBtn.BackgroundColor3 = Theme.Color(if isAct then accentHex else "#16223A")
			tBtn.BorderSizePixel = 0
			tBtn.AutoButtonColor = false
			tBtn.Text = ""
			tBtn.ZIndex = if isAct then 4 else 2
			tBtn.Parent = tabRail

			local ribbonProps = AssetRegistry.GetImageProps("kit_ribbon_side_tab")
			if ribbonProps.hasUploadedAsset then
				tBtn.BackgroundTransparency = 1
				local rib = Instance.new("ImageLabel")
				rib.Name = "SculptedRibbonTab"
				rib.Size = UDim2.fromScale(1, 1)
				rib.BackgroundTransparency = 1
				rib.Image = ribbonProps.image
				rib.ImageColor3 = Theme.Color(if isAct then accentHex else "#43567A")
				rib.ScaleType = Enum.ScaleType.Slice
				rib.SliceCenter = Rect.new(42, 22, 180, 74)
				rib.Active = false
				rib.ZIndex = tBtn.ZIndex
				rib.Parent = tBtn
				AssetRegistry.WatchImageLoad(rib, "kit_ribbon_side_tab", function()
					if rib.Parent then rib.Visible = false end
					tBtn.BackgroundTransparency = 0
				end)
			else
				local tc = Instance.new("UICorner")
				tc.CornerRadius = UDim.new(0, 8)
				tc.Parent = tBtn
				local tg = Instance.new("UIGradient")
				tg.Rotation = 90
				if isAct then
					tg.Color = ColorSequence.new(Theme.Color(accentHex), Theme.Color("#142038"))
				else
					tg.Color = ColorSequence.new(Theme.Color("#1E2D4C"), Theme.Color("#0F182B"))
				end
				tg.Parent = tBtn
				local ts = Instance.new("UIStroke")
				ts.Color = Theme.Color(if isAct then Tokens.HEX.AgedGoldBright else accentHex)
				ts.Thickness = if isAct then 2.4 else 1.6
				ts.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
				ts.Parent = tBtn
				local tabBg = Instance.new("Frame")
				tabBg.Size = UDim2.fromScale(1, 1)
				tabBg.BackgroundTransparency = 1
				tabBg.Active = false
				tabBg.ZIndex = tBtn.ZIndex
				tabBg.Parent = tBtn
				local tabSurf = LayeredSurface.Attach(tabBg, {
					cornerRadius = 8,
					zBase = tBtn.ZIndex,
					topGloss = true,
				})
				tabSurf:SetTexture("tex_diagonal_stripe", {
					colorHex = if isAct then "#FFFFFF" else accentHex,
					transparency = if isAct then 0.78 else 0.86,
					tileSize = 24,
				})
				if isAct then
					tabSurf:SetEffect("RadialGlow", {
						colorHex = accentHex,
						transparency = 0.56,
						position = UDim2.fromScale(0.65, 0.5),
					})
				end
				local tip = Instance.new("Frame")
				tip.Size = UDim2.new(0, 5, 1, -8)
				tip.Position = UDim2.new(1, -8, 0, 4)
				tip.BackgroundColor3 = Theme.Color(if isAct then Tokens.HEX.AgedGoldBright else accentHex)
				tip.BorderSizePixel = 0
				tip.Active = false
				tip.ZIndex = tBtn.ZIndex + 1
				tip.Parent = tBtn
				local tipc = Instance.new("UICorner")
				tipc.CornerRadius = UDim.new(0, 3)
				tipc.Parent = tip
			end

			local tLbl = Instance.new("TextLabel")
			tLbl.Size = UDim2.new(1, -22, 1, 0)
			tLbl.Position = UDim2.fromOffset(14, 0)
			tLbl.BackgroundTransparency = 1
			tLbl.FontFace = FONT_EXTRABOLD
			tLbl.TextSize = if isAct then 13 else 12
			tLbl.TextColor3 = if isAct then Color3.fromRGB(255, 255, 255) else Theme.Color("#C7D6F0")
			tLbl.TextXAlignment = Enum.TextXAlignment.Left
			tLbl.TextTruncate = Enum.TextTruncate.AtEnd
			tLbl.Text = stDef.label
			tLbl.Active = false
			tLbl.ZIndex = tBtn.ZIndex + 1
			tLbl.Parent = tBtn
			Components.ApplyTextStroke(tLbl, "#060A14", 1.8)

			tBtn.Activated:Connect(stDef.onClick)
		end
	end

	-- Layer 1: Outer Carved Obsidian-Navy Silhouette Chassis
	local shell = Instance.new("Frame")
	shell.Name = "WoodShell"
	shell.Size = UDim2.fromScale(1, 1)
	shell.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	shell.BorderSizePixel = 0
	shell.ClipsDescendants = true
	shell.ZIndex = 2
	shell.Parent = root
	local shellCorner = Instance.new("UICorner")
	shellCorner.CornerRadius = UDim.new(0, Tokens.RADIUS.Panel)
	shellCorner.Parent = shell
	local shellGrad = Instance.new("UIGradient")
	shellGrad.Rotation = 90
	shellGrad.Color = ColorSequence.new(Theme.Color(mat.bg), Theme.Color(mat.bg2))
	shellGrad.Parent = shell
	local shellStroke = Instance.new("UIStroke")
	shellStroke.Color = Theme.Color(mat.outline or Tokens.HEX.WoodOutline)
	shellStroke.Thickness = Tokens.STROKE.Heavy
	shellStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	shellStroke.Parent = shell
	-- Layer 1: Armored Hex-Mesh relief on outer chassis via LayeredSurface
	if isMainWindow then
		local shellSurf = LayeredSurface.Attach(shell, { cornerRadius = Tokens.RADIUS.Panel, zBase = 2 })
		shellSurf:SetTexture("tex_hex_armor", {
			colorHex = "#5C82C4",
			transparency = 0.82,
			tileSize = 44,
		})
	end

	-- Layer 2: Stepped Nested Beveled Frame Rim (Antique Gold + Crisp Specular Highlight)
	local goldRim = Instance.new("Frame")
	goldRim.Name = "GoldRim"
	goldRim.Size = UDim2.new(1, -12, 1, -12)
	goldRim.Position = UDim2.fromOffset(6, 6)
	goldRim.BackgroundColor3 = Theme.Color("#15213A")
	goldRim.BackgroundTransparency = 0.25
	goldRim.BorderSizePixel = 0
	goldRim.ZIndex = 3
	goldRim.Parent = root
	local grc = Instance.new("UICorner")
	grc.CornerRadius = UDim.new(0, Tokens.RADIUS.Panel - 3)
	grc.Parent = goldRim
	local grs = Instance.new("UIStroke")
	grs.Color = Theme.Color(mat.border)
	grs.Thickness = 2.2
	grs.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	grs.Parent = goldRim

	-- Crisp 1px top specular highlight along Layer 2 rim
	local rimGloss = Instance.new("Frame")
	rimGloss.Name = "RimTopSpecular"
	rimGloss.Size = UDim2.new(1, -24, 0, 1)
	rimGloss.Position = UDim2.fromOffset(12, 1)
	rimGloss.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	rimGloss.BackgroundTransparency = 0.72
	rimGloss.BorderSizePixel = 0
	rimGloss.ZIndex = 4
	rimGloss.Parent = goldRim

	-- Layer 3: Deep Recessed Midnight Content Tray (with top inner shadow & faint heraldic watermark)
	local innerWell = Instance.new("Frame")
	innerWell.Name = "ParchmentWell"
	innerWell.Size = UDim2.new(1, -26, 1, -26)
	innerWell.Position = UDim2.fromOffset(13, 13)
	innerWell.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	innerWell.BorderSizePixel = 0
	innerWell.ClipsDescendants = true
	innerWell.ZIndex = 3
	innerWell.Parent = root
	local iwc = Instance.new("UICorner")
	iwc.CornerRadius = UDim.new(0, Tokens.RADIUS.Card - 2)
	iwc.Parent = innerWell
	local iwg = Instance.new("UIGradient")
	iwg.Rotation = 90
	iwg.Color = ColorSequence.new(Theme.Color(mat.innerTop or Tokens.HEX.Parchment), Theme.Color(mat.innerBot or Tokens.HEX.ParchmentDark))
	iwg.Parent = innerWell
	local iws = Instance.new("UIStroke")
	iws.Color = Theme.Color(Tokens.HEX.ParchmentBorder)
	iws.Thickness = 1.6
	iws.Parent = innerWell

	-- R21.7 Layer 3: Composable LayeredSurface on Recessed Tray (DotGrid / BlueprintGrid + Ambient Glow + Underlay Watermark)
	if isMainWindow then
		local traySurf = LayeredSurface.Attach(innerWell, { cornerRadius = Tokens.RADIUS.Card - 2, zBase = 3 })
		traySurf:SetTexture(opts.trayTexture or "tex_dot_grid", {
			colorHex = opts.trayTextureHex or "#84B0F8",
			transparency = opts.trayTextureTransparency or 0.76,
			tileSize = opts.trayTileSize or 36,
		})
		traySurf:SetEffect("RadialGlow", {
			colorHex = opts.trayTextureHex or "#2A58A8",
			transparency = 0.78,
			size = UDim2.fromScale(1.2, 0.9),
			position = UDim2.fromScale(0.5, 0.25),
		})
		traySurf:SetUnderlayIcon("sys_citadel", {
			colorHex = "#5C7FC2",
			transparency = 0.93,
			size = UDim2.fromOffset(250, 250),
			position = UDim2.fromScale(0.5, 0.52),
		})
	end

	-- Inner top recessed drop shadow gradient
	local topInsetShadow = Instance.new("Frame")
	topInsetShadow.Name = "TopInsetShadow"
	topInsetShadow.Size = UDim2.new(1, 0, 0, 14)
	topInsetShadow.Position = UDim2.fromOffset(0, 0)
	topInsetShadow.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	topInsetShadow.BorderSizePixel = 0
	topInsetShadow.ZIndex = 4
	topInsetShadow.Parent = innerWell
	local tisGrad = Instance.new("UIGradient")
	tisGrad.Rotation = 90
	tisGrad.Transparency = NumberSequence.new(0.50, 1.0)
	tisGrad.Parent = topInsetShadow

	-- R21.8 Hand-Painted Hollow 9-Slice Carved Obsidian-Gold Citadel Modal Frame (overlays cleanly over LayeredSurface tray!)
	local modalKitProps = if isMainWindow then AssetRegistry.GetImageProps("kit_modal_frame_citadel") else nil
	if isMainWindow and modalKitProps and modalKitProps.hasUploadedAsset then
		shell.Visible = false
		goldRim.Visible = false
		innerWell.Size = UDim2.new(1, -34, 1, -34)
		innerWell.Position = UDim2.fromOffset(17, 17)
		local sculptedFrame = Instance.new("ImageLabel")
		sculptedFrame.Name = "SculptedCitadelFrame"
		sculptedFrame.Size = UDim2.new(1, 14, 1, 14)
		sculptedFrame.Position = UDim2.fromOffset(-7, -7)
		sculptedFrame.BackgroundTransparency = 1
		sculptedFrame.Image = modalKitProps.image
		sculptedFrame.ScaleType = Enum.ScaleType.Slice
		sculptedFrame.SliceCenter = Rect.new(112, 112, 400, 400)
		sculptedFrame.SliceScale = 0.55
		sculptedFrame.Active = false
		sculptedFrame.ZIndex = 9
		sculptedFrame.Parent = root
		AssetRegistry.WatchImageLoad(sculptedFrame, "kit_modal_frame_citadel", function()
			if sculptedFrame.Parent then sculptedFrame.Visible = false end
			shell.Visible = true
			goldRim.Visible = true
		end)
	elseif isMainWindow then
		local cornerSpecs = {
			{ pos = UDim2.fromOffset(-5, -5), rot = 0 },
			{ pos = UDim2.new(1, -31, 0, -5), rot = 90 },
			{ pos = UDim2.new(1, -31, 1, -31), rot = 180 },
			{ pos = UDim2.new(0, -5, 1, -31), rot = 270 },
		}
		for _, cs in ipairs(cornerSpecs) do
			local cImg = Components.CreateIconImage(root, "orn_corner_gold", UDim2.fromOffset(36, 36), cs.pos, 10)
			if cImg then
				cImg.Rotation = cs.rot
			end
		end
		Components.CreateIconImage(root, "divider_ornate_gold", UDim2.fromOffset(220, 18), UDim2.new(0.5, 0, 1, -4), 10, Vector2.new(0.5, 0.5))
	end

	local bodyTop = 18
	if opts.title then
		-- Layer 5: Floating Sculpted Winged Royal Crest Header breaking ABOVE top modal rim!
		local headerKitProps = AssetRegistry.GetImageProps("kit_header_winged_crest")
		if headerKitProps.hasUploadedAsset then
			local crestImg = Instance.new("ImageLabel")
			crestImg.Name = "SculptedWingedHeader"
			crestImg.Size = UDim2.fromOffset(560, 175)
			crestImg.AnchorPoint = Vector2.new(0.5, 0.52)
			crestImg.Position = UDim2.new(0.5, 0, 0, 2)
			crestImg.BackgroundTransparency = 1
			crestImg.Image = headerKitProps.image
			crestImg.ScaleType = Enum.ScaleType.Fit
			crestImg.Active = false
			crestImg.ZIndex = 11
			crestImg.Parent = root

			local titleLbl = Instance.new("TextLabel")
			titleLbl.Name = "Title"
			titleLbl.Size = UDim2.fromOffset(310, 40)
			titleLbl.AnchorPoint = Vector2.new(0.5, 0.5)
			titleLbl.Position = UDim2.new(0.5, 0, 0.56, 0)
			titleLbl.BackgroundTransparency = 1
			titleLbl.FontFace = FONT_EXTRABOLD
			titleLbl.TextSize = Tokens.TEXT_SIZE.Title - 2
			titleLbl.TextColor3 = Theme.Color(Tokens.HEX.TextLight)
			titleLbl.TextXAlignment = Enum.TextXAlignment.Center
			titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
			titleLbl.Text = upperTR(opts.title)
			titleLbl.ZIndex = 12
			titleLbl.Parent = crestImg
			Components.ApplyTextStroke(titleLbl, "#081730", 2.8)
		else
			local titleLen = string.len(opts.title)
			local bannerW = math.clamp(titleLen * 13 + 110, 300, 500)

			local headerWrap = Instance.new("Frame")
			headerWrap.Name = "HeaderCrestWrap"
			headerWrap.Size = UDim2.fromOffset(bannerW, 50)
			headerWrap.AnchorPoint = Vector2.new(0.5, 0)
			headerWrap.Position = UDim2.new(0.5, 0, 0, -20)
			headerWrap.BackgroundTransparency = 1
			headerWrap.ClipsDescendants = false
			headerWrap.ZIndex = 9
			headerWrap.Parent = root

			Components.CreateIconImage(headerWrap, "orn_ribbon_tail_left", UDim2.fromOffset(62, 50), UDim2.fromOffset(-42, 4), 8)
			Components.CreateIconImage(headerWrap, "orn_ribbon_tail_right", UDim2.fromOffset(62, 50), UDim2.new(1, -20, 0, 4), 8)

			local header = Instance.new("Frame")
			header.Name = "HeaderBanner"
			header.Size = UDim2.fromScale(1, 1)
			header.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			header.BorderSizePixel = 0
			header.ZIndex = 10
			header.Parent = headerWrap

			local hCorner = Instance.new("UICorner")
			hCorner.CornerRadius = UDim.new(0, 12)
			hCorner.Parent = header
			local hGrad = Instance.new("UIGradient")
			hGrad.Rotation = 90
			hGrad.Color = ColorSequence.new(Theme.Color(Tokens.HEX.RoyalBlueBright), Theme.Color(Tokens.HEX.RoyalBlue))
			hGrad.Parent = header
			local hStroke = Instance.new("UIStroke")
			hStroke.Color = Theme.Color(Tokens.HEX.AgedGoldBright)
			hStroke.Thickness = 3.0
			hStroke.Parent = header

			local hdrSurf = LayeredSurface.Attach(header, { cornerRadius = 12, zBase = 10, topGloss = true })
			hdrSurf:SetTexture("tex_diamond_mesh", { colorHex = "#FFFFFF", transparency = 0.80, tileSize = 28 })
			hdrSurf:SetEffect("RadialGlow", { colorHex = "#80C8FF", transparency = 0.62, position = UDim2.fromScale(0.5, 0.35) })

			local hInner = Instance.new("Frame")
			hInner.Size = UDim2.new(1, -8, 1, -8)
			hInner.Position = UDim2.fromOffset(4, 4)
			hInner.BackgroundTransparency = 1
			hInner.ZIndex = 10
			hInner.Parent = header
			local hic = Instance.new("UICorner")
			hic.CornerRadius = UDim.new(0, 8)
			hic.Parent = hInner
			local his = Instance.new("UIStroke")
			his.Color = Color3.fromRGB(255, 255, 255)
			his.Transparency = 0.72
			his.Thickness = 1.2
			his.Parent = hInner

			Components.CreateIconImage(headerWrap, "rarity_legendary_crown_crest", UDim2.fromOffset(62, 28), UDim2.new(0.5, 0, 0, -10), 11, Vector2.new(0.5, 0.5))
			Components.CreateIconImage(header, "orn_rivet_gold", UDim2.fromOffset(12, 12), UDim2.new(0, 10, 0.5, -6), 11)
			Components.CreateIconImage(header, "orn_rivet_gold", UDim2.fromOffset(12, 12), UDim2.new(1, -22, 0.5, -6), 11)

			local titleLbl = Instance.new("TextLabel")
			titleLbl.Name = "Title"
			titleLbl.Size = UDim2.new(1, -48, 1, 0)
			titleLbl.Position = UDim2.fromOffset(24, 0)
			titleLbl.BackgroundTransparency = 1
			titleLbl.FontFace = FONT_EXTRABOLD
			titleLbl.TextSize = Tokens.TEXT_SIZE.Title - 1
			titleLbl.TextColor3 = Theme.Color(Tokens.HEX.TextLight)
			titleLbl.TextXAlignment = Enum.TextXAlignment.Center
			titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
			titleLbl.Text = upperTR(opts.title)
			titleLbl.ZIndex = 11
			titleLbl.Parent = header
			Components.ApplyTextStroke(titleLbl, "#081730", 2.8)
		end

		if opts.closable then
			local closeKitProps = AssetRegistry.GetImageProps("kit_close_gem_x")
			if closeKitProps.hasUploadedAsset then
				local closeBtn = Instance.new("ImageButton")
				closeBtn.Name = "CloseBtn"
				closeBtn.Size = UDim2.fromOffset(46, 46)
				closeBtn.Position = UDim2.new(1, -30, 0, -18)
				closeBtn.BackgroundTransparency = 1
				closeBtn.Image = closeKitProps.image
				closeBtn.ScaleType = Enum.ScaleType.Fit
				closeBtn.ZIndex = 13
				closeBtn.Parent = root
				if opts.onClose then
					closeBtn.Activated:Connect(opts.onClose)
				end
			else
				local closeBtn = Components.CreateButton({
					name = "CloseBtn",
					text = "X",
					variant = "Danger",
					size = UDim2.fromOffset(40, 40),
					position = UDim2.new(1, -28, 0, -14),
					onClick = opts.onClose,
					parent = root,
				})
				closeBtn.ZIndex = 13
			end
		end

		bodyTop = 44
	end

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Size = UDim2.new(1, -40, 1, -(bodyTop + 20))
	body.Position = UDim2.fromOffset(20, bodyTop)
	body.BackgroundTransparency = 1
	body.ClipsDescendants = false
	body.ZIndex = 5
	body.Parent = root

	if opts.animateOpen and animationIntensity ~= "Off" then
		local openScale = Instance.new("UIScale")
		openScale.Scale = 0.94
		openScale.Parent = root
		local style = if animationIntensity == "Full" then Enum.EasingStyle.Back else Enum.EasingStyle.Quad
		TweenService:Create(openScale, TweenInfo.new(Tokens.ANIM.PanelOpen, style, Enum.EasingDirection.Out), {
			Scale = 1.0,
		}):Play()
	end

	return root, body
end

-- Tactile 3D Glossy Front-Page Roblox Button (BaseLip + Gradient Face + Top Gloss + Crisp Icon + Outlined Text)
-- ZERO broken 9-Slice ImageLabels covering button text!
function Components.CreateButton(opts: {
	name: string?,
	text: string,
	variant: string?, -- Primary | Secondary | Confirm | Danger | Locked | Tab
	size: UDim2,
	position: UDim2?,
	iconAssetId: string?,
	disabled: boolean?,
	onClick: (() -> ())?,
	parent: Instance,
}): TextButton
	local variantKey = if opts.disabled then "Locked" else (opts.variant or "Primary")
	local v = Theme.BUTTON_VARIANTS[variantKey] or Theme.BUTTON_VARIANTS.Primary

	local btn = Instance.new("TextButton")
	btn.Name = opts.name or "CrownwoodBtn"
	btn.Size = opts.size
	btn.Position = opts.position or UDim2.fromOffset(0, 0)
	btn.BackgroundTransparency = 1
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.Active = not (opts.disabled == true)
	btn.ZIndex = 6
	btn.Parent = opts.parent

	-- R21.8 Hand-Painted Sculpted 9-Slice Metallic Button (when uploaded; falls back cleanly to 3D Luau lip+face!)
	local KIT_BTN_MAP: { [string]: string } = {
		Primary = "kit_btn_gold",
		Confirm = "kit_btn_emerald",
		Tab = "kit_btn_sapphire",
		Danger = "kit_btn_crimson",
	}
	local kitBtnKey = KIT_BTN_MAP[variantKey]
	local kitBtnProps = if kitBtnKey then AssetRegistry.GetImageProps(kitBtnKey) else nil
	local useSculptedBtn = (kitBtnProps ~= nil and kitBtnProps.hasUploadedAsset == true)

	-- 3D Bottom Lip (used when sculpted PNG is not bound)
	local lip = Instance.new("Frame")
	lip.Name = "BaseLip"
	lip.Size = UDim2.fromScale(1, 1)
	lip.BackgroundColor3 = Theme.Color(v.lipHex or v.pressed)
	lip.BorderSizePixel = 0
	lip.Active = false
	lip.Visible = not useSculptedBtn
	lip.ZIndex = 6
	lip.Parent = btn
	local lipCorner = Instance.new("UICorner")
	lipCorner.CornerRadius = UDim.new(0, Tokens.RADIUS.Button)
	lipCorner.Parent = lip
	local lipStroke = Instance.new("UIStroke")
	lipStroke.Color = Theme.Color(v.border)
	lipStroke.Thickness = 2.2
	lipStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	lipStroke.Parent = lip

	-- Vibrant Gradient Top Face (hosts button text; transparent when sculpted metallic PNG renders behind it)
	local face = Instance.new("Frame")
	face.Name = "Face"
	face.Size = if useSculptedBtn then UDim2.fromScale(1, 1) else UDim2.new(1, 0, 1, -4)
	face.Position = UDim2.fromOffset(0, 0)
	face.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	face.BackgroundTransparency = if useSculptedBtn then 1 else 0
	face.BorderSizePixel = 0
	face.Active = false
	face.ZIndex = 7
	face.Parent = btn
	if useSculptedBtn and kitBtnProps then
		local btnArt = Instance.new("ImageLabel")
		btnArt.Name = "SculptedButtonArt"
		btnArt.Size = UDim2.fromScale(1, 1)
		btnArt.BackgroundTransparency = 1
		btnArt.Image = kitBtnProps.image
		btnArt.ScaleType = Enum.ScaleType.Slice
		btnArt.SliceCenter = Rect.new(68, 28, 316, 100)
		btnArt.SliceScale = 0.42
		btnArt.Active = false
		btnArt.ZIndex = 7
		btnArt.Parent = face
		AssetRegistry.WatchImageLoad(btnArt, kitBtnKey :: string, function()
			if btnArt.Parent then btnArt.Visible = false end
			lip.Visible = true
			face.BackgroundTransparency = 0
		end)
	end
	local faceCorner = Instance.new("UICorner")
	faceCorner.CornerRadius = UDim.new(0, Tokens.RADIUS.Button - 1)
	faceCorner.Parent = face
	local faceGrad = Instance.new("UIGradient")
	faceGrad.Rotation = 90
	faceGrad.Color = ColorSequence.new(Theme.Color(v.topHex or v.hover), Theme.Color(v.botHex or v.bg))
	faceGrad.Parent = face

	-- Subtle Top Gloss Highlight
	local gloss = Instance.new("Frame")
	gloss.Name = "Gloss"
	gloss.Size = UDim2.new(1, -10, 0, 7)
	gloss.Position = UDim2.fromOffset(5, 3)
	gloss.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	gloss.BackgroundTransparency = if useSculptedBtn then 1 elseif opts.disabled then 0.88 else 0.72
	gloss.BorderSizePixel = 0
	gloss.Active = false
	gloss.ZIndex = 8
	gloss.Parent = face
	local glossCorner = Instance.new("UICorner")
	glossCorner.CornerRadius = UDim.new(0, 4)
	glossCorner.Parent = gloss

	-- P0.2: Diagonal sheen + periodic UIGradient.Offset shimmer sweep on Primary & Confirm CTAs
	if not opts.disabled and (variantKey == "Primary" or variantKey == "Confirm") then
		local sheenClip = Instance.new("Frame")
		sheenClip.Name = "ShimmerClip"
		sheenClip.Size = UDim2.fromScale(1, 1)
		sheenClip.BackgroundTransparency = 1
		sheenClip.ClipsDescendants = true
		sheenClip.Active = false
		sheenClip.ZIndex = 8
		sheenClip.Parent = face
		local scc = Instance.new("UICorner")
		scc.CornerRadius = UDim.new(0, Tokens.RADIUS.Button - 1)
		scc.Parent = sheenClip

		local sheen = Instance.new("Frame")
		sheen.Name = "ShimmerBand"
		sheen.Size = UDim2.fromScale(1, 1)
		sheen.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		sheen.BackgroundTransparency = 0
		sheen.BorderSizePixel = 0
		sheen.Active = false
		sheen.ZIndex = 8
		sheen.Parent = sheenClip

		local sg = Instance.new("UIGradient")
		sg.Rotation = 25
		sg.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.35, 1),
			NumberSequenceKeypoint.new(0.5, 0.56),
			NumberSequenceKeypoint.new(0.65, 1),
			NumberSequenceKeypoint.new(1, 1),
		})
		sg.Offset = Vector2.new(-0.25, 0)
		sg.Parent = sheen

		if animationIntensity == "Full" then
			sg.Offset = Vector2.new(-1.1, 0)
			local tw = TweenService:Create(
				sg,
				TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, false, 2.6),
				{ Offset = Vector2.new(1.1, 0) }
			)
			tw:Play()
			sheen.AncestryChanged:Connect(function(_, newParent)
				if newParent == nil then
					tw:Cancel()
				end
			end)
		end
	end

	-- Content row (optional crisp PNG icon + bold outlined text)
	local hasIcon = false
	if opts.iconAssetId then
		local ic = Components.CreateIconImage(face, opts.iconAssetId, UDim2.fromOffset(22, 22), UDim2.new(0, 8, 0.5, -11), 9)
		if ic then
			hasIcon = true
		end
	end

	local lbl = Instance.new("TextLabel")
	lbl.Name = "Label"
	lbl.Size = if hasIcon then UDim2.new(1, -34, 1, 0) else UDim2.new(1, -8, 1, 0)
	lbl.Position = if hasIcon then UDim2.fromOffset(30, 0) else UDim2.fromOffset(4, 0)
	lbl.BackgroundTransparency = 1
	lbl.FontFace = FONT_EXTRABOLD
	lbl.TextSize = Tokens.TEXT_SIZE.Body
	lbl.TextColor3 = Theme.Color(v.text)
	lbl.TextTruncate = Enum.TextTruncate.AtEnd
	lbl.Text = opts.text
	lbl.Active = false
	lbl.ZIndex = 9
	lbl.Parent = face
	Components.ApplyTextStroke(lbl, v.textStrokeHex or v.border, 1.8)

	btn.MouseEnter:Connect(function()
		if btn.Active and animationIntensity ~= "Off" then
			TweenService:Create(face, TweenInfo.new(Tokens.ANIM.Hover, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Position = UDim2.fromOffset(0, -1),
			}):Play()
		end
	end)
	btn.MouseLeave:Connect(function()
		if animationIntensity ~= "Off" then
			TweenService:Create(face, TweenInfo.new(Tokens.ANIM.Hover, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Position = UDim2.fromOffset(0, 0),
			}):Play()
		end
	end)
	btn.MouseButton1Down:Connect(function()
		if btn.Active and animationIntensity ~= "Off" then
			TweenService:Create(face, TweenInfo.new(Tokens.ANIM.Press, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Position = UDim2.fromOffset(0, 3),
			}):Play()
		end
	end)
	btn.MouseButton1Up:Connect(function()
		if btn.Active and animationIntensity ~= "Off" then
			TweenService:Create(face, TweenInfo.new(Tokens.ANIM.Press, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Position = UDim2.fromOffset(0, 0),
			}):Play()
		end
	end)
	btn.Activated:Connect(function()
		if btn.Active and opts.onClick then
			opts.onClick()
		end
	end)

	return btn
end

-- Rounded Glossy Progress Bar
function Components.CreateProgressBar(opts: {
	name: string?,
	size: UDim2,
	position: UDim2?,
	fillHex: string?,
	labelText: string?,
	parent: Instance,
}): (Frame, (number, string?) -> ())
	local bar = Instance.new("Frame")
	bar.Name = opts.name or "ProgressBar"
	bar.Size = opts.size
	bar.Position = opts.position or UDim2.fromOffset(0, 0)
	bar.BackgroundColor3 = Theme.Color("#2A1B10")
	bar.BorderSizePixel = 0
	bar.ZIndex = 6
	bar.Parent = opts.parent

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = bar

	local st = Instance.new("UIStroke")
	st.Color = Theme.Color("#1A1008")
	st.Thickness = 1.5
	st.Parent = bar

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = Theme.Color(opts.fillHex or Tokens.HEX.ForestGreenBright)
	fill.BorderSizePixel = 0
	fill.ZIndex = 6
	fill.Parent = bar
	local fc = Instance.new("UICorner")
	fc.CornerRadius = UDim.new(1, 0)
	fc.Parent = fill

	local lbl = Instance.new("TextLabel")
	lbl.Name = "Label"
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.FontFace = FONT_BOLD
	lbl.TextSize = Tokens.TEXT_SIZE.Badge
	lbl.TextColor3 = Theme.Color(Tokens.HEX.TextLight)
	lbl.Text = opts.labelText or ""
	lbl.ZIndex = 7
	lbl.Parent = bar
	if opts.labelText and opts.labelText ~= "" then
		Components.ApplyTextStroke(lbl, "#1A1008", 1.5)
	end

	local function setProgress(ratio: number, text: string?)
		local clamped = math.clamp(ratio, 0, 1)
		TweenService:Create(fill, TweenInfo.new(Tokens.ANIM.ProgressFill, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
			Size = UDim2.fromScale(clamped, 1),
		}):Play()
		if text ~= nil then
			lbl.Text = text
		end
	end

	return bar, setProgress
end

-- Vivid Front-Page Collectible / Building / Unit Rarity Card
-- Supports large painted PNG icon/portrait pedestal, 6 distinct vivid rarity frames,
-- real Stage PNG badge (stage_1_bronze..stage_4_crown), and non-stretching Legendary crown crest!
function Components.CreateRarityCard(opts: {
	name: string?,
	title: string,
	subtitle: string?,
	rarity: string?,
	stage: number?,
	iconAssetId: string?,
	iconSize: number?,
	layoutMode: string?, -- "Vertical" (collectible) | "Horizontal" (wide list/build card)
	size: UDim2,
	locked: boolean?,
	selected: boolean?,
	equipped: boolean?,
	showSunburst: boolean?,
	richSubtitle: boolean?,
	headerRightPill: { text: string, bgHex: string?, borderHex: string?, textHex: string? }?,
	onClick: (() -> ())?,
	parent: Instance,
}): Frame
	local rSpec = Tokens.RARITIES[opts.rarity or "Common"] or Tokens.RARITIES.Common
	local isHoriz = opts.layoutMode == "Horizontal"
	local rarityKey = opts.rarity or "Common"
	local isHighTier = (rarityKey == "Rare" or rarityKey == "Epic" or rarityKey == "Legendary" or rarityKey == "Mythic")
	local useSunburst = if opts.showSunburst ~= nil then opts.showSunburst else (not opts.locked and isHighTier)
	local useSparkle = (not opts.locked and (rarityKey == "Legendary" or rarityKey == "Mythic"))

	local card = Instance.new("Frame")
	card.Name = opts.name or "RarityCard"
	card.Size = opts.size
	card.BackgroundColor3 = Theme.Color(if opts.locked then "#121826" else (rSpec.cardTintHex or Tokens.HEX.ParchmentCard))
	card.BorderSizePixel = 0
	card.ClipsDescendants = false
	card.ZIndex = 6
	card.Parent = opts.parent

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, Tokens.RADIUS.Card)
	c.Parent = card

	local st = Instance.new("UIStroke")
	st.Color = Theme.Color(if opts.selected or opts.equipped then Tokens.HEX.AgedGoldBright elseif opts.locked then "#3A465C" else rSpec.hex)
	st.Thickness = if opts.selected or opts.equipped then 3.2 else 2.6
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = card

	-- R21.8 Hand-Painted Hollow Sculpted Rarity Card Frame on Vertical Collector Cards (zero flat rectangular box!)
	local kitCardId = (rSpec :: any).kitFrameAssetId :: string?
	local kitCardProps = if (not isHoriz and kitCardId) then AssetRegistry.GetImageProps(kitCardId) else nil
	local useSculptedCard = (kitCardProps ~= nil and kitCardProps.hasUploadedAsset == true)
	if useSculptedCard and kitCardProps then
		st.Enabled = false
		local frameArt = Instance.new("ImageLabel")
		frameArt.Name = "SculptedCardFrame"
		frameArt.Size = UDim2.new(1, 16, 1, 16)
		frameArt.Position = UDim2.fromOffset(-8, -8)
		frameArt.BackgroundTransparency = 1
		frameArt.Image = kitCardProps.image
		frameArt.ScaleType = Enum.ScaleType.Stretch
		frameArt.Active = false
		frameArt.ZIndex = 10
		frameArt.Parent = card
		AssetRegistry.WatchImageLoad(frameArt, kitCardId :: string, function()
			if frameArt.Parent then frameArt.Visible = false end
			st.Enabled = true
		end)
	end

	Components.AddInnerBevelAndShadow(card, Tokens.RADIUS.Card, 6)

	-- R21.7 Composable LayeredSurface on Card Body (DiamondMesh on Collector / DiagonalStripe on Build + RadialGlow / Shimmer)
	local cardSurf = LayeredSurface.Attach(card, { cornerRadius = Tokens.RADIUS.Card, zBase = 6, topGloss = true })
	cardSurf:SetTexture(if isHoriz then "tex_diagonal_stripe" else "tex_diamond_mesh", {
		colorHex = if opts.locked then "#4A5A78" else rSpec.hex,
		transparency = if opts.locked then 0.88 else 0.78,
		tileSize = if isHoriz then 26 else 36,
	})
	if not opts.locked then
		if rarityKey == "Legendary" or rarityKey == "Mythic" then
			cardSurf:SetEffect("DiagonalSheen", {
				colorHex = if rarityKey == "Mythic" then "#A8FFF8" else "#FFF0A6",
				transparency = 0.70,
				animated = true,
			})
		elseif isHighTier then
			cardSurf:SetEffect("RadialGlow", {
				colorHex = rSpec.hex,
				transparency = 0.70,
				position = UDim2.fromScale(0.5, 0.38),
			})
		end
	end

	-- Ref 1 + Ref 4: Fine 1px inset filigree hairline frame inside card body
	local innerFiligree = Instance.new("Frame")
	innerFiligree.Name = "InnerFiligreeRim"
	innerFiligree.Size = UDim2.new(1, -8, 1, -8)
	innerFiligree.Position = UDim2.fromOffset(4, 4)
	innerFiligree.BackgroundTransparency = 1
	innerFiligree.Active = false
	innerFiligree.ZIndex = 6
	innerFiligree.Parent = card
	local ifc = Instance.new("UICorner")
	ifc.CornerRadius = UDim.new(0, Tokens.RADIUS.Card - 3)
	ifc.Parent = innerFiligree
	local ifs = Instance.new("UIStroke")
	ifs.Color = Theme.Color(if opts.locked then "#2A3447" else rSpec.hex)
	ifs.Transparency = 0.58
	ifs.Thickness = 1.2
	ifs.Parent = innerFiligree

	-- Ref 3 & 4: Asymmetric Top-Left Rarity Wedge Badge + Hanging Mini-Pennant Accent
	local topBand = Instance.new("Frame")
	topBand.Name = "RarityHeader"
	topBand.Size = UDim2.new(1, 0, 0, 24)
	topBand.BackgroundTransparency = 1
	topBand.BorderSizePixel = 0
	topBand.ZIndex = 8
	topBand.Parent = card

	local wedge = Instance.new("Frame")
	wedge.Name = "RarityWedge"
	wedge.AutomaticSize = Enum.AutomaticSize.X
	wedge.Size = UDim2.fromOffset(0, 20)
	wedge.Position = UDim2.fromOffset(6, 4)
	wedge.BackgroundColor3 = Theme.Color(if opts.locked then "#333D52" else rSpec.hex)
	wedge.BorderSizePixel = 0
	wedge.ZIndex = 8
	wedge.Parent = topBand
	local wc = Instance.new("UICorner")
	wc.CornerRadius = UDim.new(0, 6)
	wc.Parent = wedge
	local ws = Instance.new("UIStroke")
	ws.Color = Color3.fromRGB(6, 10, 18)
	ws.Thickness = 1.5
	ws.Parent = wedge
	local wp = Instance.new("UIPadding")
	wp.PaddingLeft = UDim.new(0, 8)
	wp.PaddingRight = UDim.new(0, 8)
	wp.Parent = wedge

	local rLabel = Instance.new("TextLabel")
	rLabel.AutomaticSize = Enum.AutomaticSize.X
	rLabel.Size = UDim2.fromOffset(0, 20)
	rLabel.BackgroundTransparency = 1
	rLabel.FontFace = FONT_EXTRABOLD
	rLabel.TextSize = 10
	rLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	rLabel.TextXAlignment = Enum.TextXAlignment.Center
	rLabel.Text = upperTR(rSpec.label)
	rLabel.ZIndex = 9
	rLabel.Parent = wedge
	Components.ApplyTextStroke(rLabel, "#070B14", 1.6)

	-- Ref 3: Hanging mini-pennant ribbon tucked beneath top-left wedge on Rare+ cards
	if isHighTier and not opts.locked then
		local pennant = Instance.new("Frame")
		pennant.Name = "MiniPennant"
		pennant.Size = UDim2.fromOffset(6, 16)
		pennant.Position = UDim2.fromOffset(12, 22)
		pennant.BackgroundColor3 = Theme.Color(rSpec.hex)
		pennant.BorderSizePixel = 0
		pennant.Active = false
		pennant.ZIndex = 7
		pennant.Parent = card
		local pnc = Instance.new("UICorner")
		pnc.CornerRadius = UDim.new(0, 2)
		pnc.Parent = pennant
	end

	-- Optional top-right header pill (e.g., Build Catalog effect badge: "+12 Gıda/dk")
	if opts.headerRightPill then
		local hp = opts.headerRightPill
		local badge = Instance.new("TextLabel")
		badge.Name = "HeaderRightPill"
		badge.AutomaticSize = Enum.AutomaticSize.X
		badge.Size = UDim2.fromOffset(0, 19)
		badge.AnchorPoint = Vector2.new(1, 0)
		badge.Position = UDim2.new(1, -6, 0, 4)
		badge.BackgroundColor3 = Theme.Color(hp.bgHex or "#133B22")
		badge.BorderSizePixel = 0
		badge.FontFace = FONT_EXTRABOLD
		badge.TextSize = 11
		badge.TextColor3 = Theme.Color(hp.textHex or "#FFFFFF")
		badge.Text = hp.text
		badge.ZIndex = 9
		badge.Parent = topBand
		local hpc = Instance.new("UICorner")
		hpc.CornerRadius = UDim.new(0, 8)
		hpc.Parent = badge
		local hps = Instance.new("UIStroke")
		hps.Color = Theme.Color(hp.borderHex or "#5BE86C")
		hps.Thickness = 1.4
		hps.Parent = badge
		local hpp = Instance.new("UIPadding")
		hpp.PaddingLeft = UDim.new(0, 7)
		hpp.PaddingRight = UDim.new(0, 7)
		hpp.Parent = badge
		Components.ApplyTextStroke(badge, "#07140B", 1.3)
	end

	-- Ref 3: Top-Right Stage Socket Medallion (real painted Stage PNG Badge inside dark socket)
	if opts.stage and Tokens.STAGES[opts.stage] then
		local sSpec = Tokens.STAGES[opts.stage]
		local sock = Instance.new("Frame")
		sock.Name = "StageSocket"
		sock.Size = UDim2.fromOffset(26, 26)
		sock.Position = UDim2.new(1, -30, 0, 3)
		sock.BackgroundColor3 = Theme.Color("#090E1B")
		sock.BorderSizePixel = 0
		sock.ZIndex = 9
		sock.Parent = card
		local sc = Instance.new("UICorner")
		sc.CornerRadius = UDim.new(1, 0)
		sc.Parent = sock
		local ss = Instance.new("UIStroke")
		ss.Color = Theme.Color(sSpec.hex)
		ss.Thickness = 1.6
		ss.Parent = sock
		local stageIcon = Components.CreateIconImage(sock, sSpec.badgeAssetId, UDim2.fromOffset(20, 20), UDim2.fromScale(0.5, 0.5), 10, Vector2.new(0.5, 0.5))
		if not stageIcon then
			local sBadge = Instance.new("TextLabel")
			sBadge.Size = UDim2.fromScale(1, 1)
			sBadge.BackgroundTransparency = 1
			sBadge.FontFace = FONT_BOLD
			sBadge.TextSize = 10
			sBadge.TextColor3 = Theme.Color(sSpec.hex)
			sBadge.Text = tostring(opts.stage)
			sBadge.ZIndex = 10
			sBadge.Parent = sock
		end
	end

	-- Non-stretching centered Legendary Crown Crest sitting proudly atop the card rim
	if rSpec.crestAssetId then
		local function mountCrestFallback()
			if card.Parent == nil or card:FindFirstChild("RarityCrestFallback") then
				return
			end
			local pip = Instance.new("Frame")
			pip.Name = "RarityCrestFallback"
			pip.Size = UDim2.fromOffset(40, 6)
			pip.AnchorPoint = Vector2.new(0.5, 0.5)
			pip.Position = UDim2.new(0.5, 0, 0, -1)
			pip.BackgroundColor3 = Theme.Color(rSpec.hex)
			pip.BorderSizePixel = 0
			pip.Active = false
			pip.ZIndex = 10
			pip.Parent = card
			local pc = Instance.new("UICorner")
			pc.CornerRadius = UDim.new(0, 3)
			pc.Parent = pip
		end

		local crestProps = AssetRegistry.GetImageProps(rSpec.crestAssetId)
		if crestProps.hasUploadedAsset then
			local crest = Instance.new("ImageLabel")
			crest.Name = "RarityCrest_" .. rSpec.crestAssetId
			crest.Size = UDim2.fromOffset(72, 34)
			crest.AnchorPoint = Vector2.new(0.5, 0.72)
			crest.Position = UDim2.new(0.5, 0, 0, 4)
			crest.BackgroundTransparency = 1
			crest.Image = crestProps.image
			crest.ScaleType = Enum.ScaleType.Fit
			crest.Active = false
			crest.ZIndex = 10
			crest.Parent = card
			AssetRegistry.WatchImageLoad(crest, rSpec.crestAssetId, mountCrestFallback)
		else
			mountCrestFallback()
		end
	end

	local iconSz = opts.iconSize or (if isHoriz then 72 else 76)
	if isHoriz then
		-- Wide horizontal card (Build catalog / Army / Dungeon rows): dark arched chamber + breakout icon
		local textLeft = 12
		if opts.iconAssetId then
			local pedSize = iconSz + 4
			local ped = Instance.new("Frame")
			ped.Name = "IconPedestal"
			ped.Size = UDim2.fromOffset(pedSize, pedSize)
			ped.Position = UDim2.fromOffset(10, 32)
			ped.BackgroundColor3 = Theme.Color("#080D19")
			ped.BorderSizePixel = 0
			ped.ClipsDescendants = true
			ped.ZIndex = 7
			ped.Parent = card
			local pc = Instance.new("UICorner")
			pc.CornerRadius = UDim.new(0, 14)
			pc.Parent = ped
			local ps = Instance.new("UIStroke")
			ps.Color = Theme.Color(if opts.locked then "#3A465C" else rSpec.hex)
			ps.Thickness = 2
			ps.Parent = ped
			local hPedSurf = LayeredSurface.Attach(ped, { cornerRadius = 14, zBase = 7 })
			hPedSurf:SetTexture("tex_dot_grid", { colorHex = rSpec.hex, transparency = 0.80, tileSize = 22 })
			if useSunburst then
				Components.CreateSunburstBackdrop(ped, rSpec.hex, pedSize + 26, 7, true)
			end
			local ic = Components.CreateIconImage(
				card,
				opts.iconAssetId,
				UDim2.fromOffset(iconSz + 4, iconSz + 4),
				UDim2.fromOffset(10 + pedSize / 2, 32 + pedSize / 2 - 3),
				9,
				Vector2.new(0.5, 0.5)
			)
			if ic and opts.locked then
				ic.ImageTransparency = 0.45
			end
			if opts.locked then
				Components.CreateIconImage(card, "badge_lock_iron", UDim2.fromOffset(26, 26), UDim2.fromOffset(10 + pedSize - 18, 32 + pedSize - 20), 10)
			elseif opts.equipped then
				Components.CreateIconImage(card, "badge_equipped_check", UDim2.fromOffset(26, 26), UDim2.fromOffset(4, 26), 10)
			end
			textLeft = pedSize + 22
		end

		local titleLbl = Instance.new("TextLabel")
		titleLbl.Name = "Title"
		titleLbl.Size = UDim2.new(1, -(textLeft + 10), 0, 22)
		titleLbl.Position = UDim2.fromOffset(textLeft, 30)
		titleLbl.BackgroundTransparency = 1
		titleLbl.FontFace = FONT_EXTRABOLD
		titleLbl.TextSize = Tokens.TEXT_SIZE.CardTitle
		titleLbl.TextColor3 = Theme.Color(if opts.locked then "#7888A6" else Tokens.HEX.TextLight)
		titleLbl.TextXAlignment = Enum.TextXAlignment.Left
		titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
		titleLbl.Text = opts.title
		titleLbl.ZIndex = 8
		titleLbl.Parent = card
		Components.ApplyTextStroke(titleLbl, "#060912", 1.6)

		if opts.subtitle and opts.subtitle ~= "" then
			local subLbl = Instance.new("TextLabel")
			subLbl.Name = "Subtitle"
			subLbl.Size = UDim2.new(1, -(textLeft + 104), 0, 36)
			subLbl.Position = UDim2.fromOffset(textLeft, 53)
			subLbl.BackgroundTransparency = 1
			subLbl.FontFace = FONT_MEDIUM
			subLbl.TextSize = Tokens.TEXT_SIZE.Caption
			subLbl.TextColor3 = Theme.Color(Tokens.HEX.TextDarkMuted)
			subLbl.TextXAlignment = Enum.TextXAlignment.Left
			subLbl.TextYAlignment = Enum.TextYAlignment.Top
			subLbl.TextWrapped = true
			subLbl.RichText = opts.richSubtitle == true
			subLbl.Text = opts.subtitle
			subLbl.ZIndex = 8
			subLbl.Parent = card
		end
	else
		-- Vertical collector-grade socketed card: dark arched chamber + radial glow + nameplate + bottom 3-pip sockets
		local contentTop = 28
		if opts.iconAssetId then
			local pedSize = iconSz + 2
			local ped = Instance.new("Frame")
			ped.Name = "IconPedestal"
			ped.Size = UDim2.fromOffset(pedSize, pedSize)
			ped.Position = UDim2.new(0.5, 0, 0, 30)
			ped.AnchorPoint = Vector2.new(0.5, 0)
			ped.BackgroundColor3 = Theme.Color("#070B15")
			ped.BorderSizePixel = 0
			ped.ClipsDescendants = true
			ped.ZIndex = 7
			ped.Parent = card
			local pc = Instance.new("UICorner")
			pc.CornerRadius = UDim.new(0, 18)
			pc.Parent = ped
			local ps = Instance.new("UIStroke")
			ps.Color = Theme.Color(if opts.locked then "#3A465C" else rSpec.hex)
			ps.Thickness = 2.2
			ps.Parent = ped
			local vPedSurf = LayeredSurface.Attach(ped, { cornerRadius = 18, zBase = 7 })
			vPedSurf:SetTexture("tex_dot_grid", { colorHex = rSpec.hex, transparency = 0.80, tileSize = 22 })
			if useSunburst then
				Components.CreateSunburstBackdrop(ped, rSpec.hex, pedSize + 34, 7, true)
			end
			-- Breakout icon sits slightly larger & -4px higher than arched chamber rim
			local ic = Components.CreateIconImage(
				card,
				opts.iconAssetId,
				UDim2.fromOffset(iconSz + 6, iconSz + 6),
				UDim2.new(0.5, 0, 0, 30 + pedSize / 2 - 4),
				9,
				Vector2.new(0.5, 0.5)
			)
			if ic and opts.locked then
				ic.ImageTransparency = 0.52
			end
			if useSparkle then
				local sp1 = Components.CreateIconImage(card, "fx_rarity_sparkle", UDim2.fromOffset(30, 30), UDim2.new(0.5, -pedSize / 2 - 12, 0, 26), 10)
				if sp1 then
					sp1.ImageColor3 = Theme.Color(if rarityKey == "Mythic" then "#A8FFF8" else "#FFF2A6")
				end
				local sp2 = Components.CreateIconImage(card, "fx_rarity_sparkle", UDim2.fromOffset(26, 26), UDim2.new(0.5, pedSize / 2 - 10, 0, 30 + pedSize - 18), 10)
				if sp2 then
					sp2.ImageColor3 = Theme.Color(if rarityKey == "Mythic" then "#A8FFF8" else "#FFF2A6")
				end
			end
			if opts.locked then
				Components.CreateIconImage(card, "badge_lock_iron", UDim2.fromOffset(28, 28), UDim2.new(0.5, pedSize / 2 - 14, 0, 30 + pedSize - 18), 11)
			elseif opts.equipped then
				Components.CreateIconImage(card, "badge_equipped_check", UDim2.fromOffset(26, 26), UDim2.new(0.5, -pedSize / 2 - 10, 0, 26), 11)
			end
			contentTop = 30 + pedSize + 4
		end

		-- Sculpted dark metallic nameplate strip
		local plate = Instance.new("Frame")
		plate.Name = "Nameplate"
		plate.Size = UDim2.new(1, -14, 0, 22)
		plate.Position = UDim2.fromOffset(7, contentTop)
		plate.BackgroundColor3 = Theme.Color("#080D1A")
		plate.BackgroundTransparency = 0.22
		plate.BorderSizePixel = 0
		plate.ZIndex = 8
		plate.Parent = card
		local plc = Instance.new("UICorner")
		plc.CornerRadius = UDim.new(0, 6)
		plc.Parent = plate

		local titleLbl = Instance.new("TextLabel")
		titleLbl.Name = "Title"
		titleLbl.Size = UDim2.new(1, -8, 1, 0)
		titleLbl.Position = UDim2.fromOffset(4, 0)
		titleLbl.BackgroundTransparency = 1
		titleLbl.FontFace = FONT_EXTRABOLD
		titleLbl.TextSize = 13
		titleLbl.TextColor3 = Theme.Color(if opts.locked then "#7888A6" else Tokens.HEX.TextLight)
		titleLbl.TextXAlignment = Enum.TextXAlignment.Center
		titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
		titleLbl.Text = opts.title
		titleLbl.ZIndex = 9
		titleLbl.Parent = plate
		Components.ApplyTextStroke(titleLbl, "#050810", 1.5)

		if opts.subtitle and opts.subtitle ~= "" then
			local subLbl = Instance.new("TextLabel")
			subLbl.Name = "Subtitle"
			subLbl.Size = UDim2.new(1, -14, 0, 18)
			subLbl.Position = UDim2.fromOffset(7, contentTop + 23)
			subLbl.BackgroundTransparency = 1
			subLbl.FontFace = FONT_BOLD
			subLbl.TextSize = 11
			subLbl.TextColor3 = Theme.Color(if opts.locked then "#6F7F9E" else rSpec.accentHex)
			subLbl.TextXAlignment = Enum.TextXAlignment.Center
			subLbl.TextTruncate = Enum.TextTruncate.AtEnd
			subLbl.RichText = opts.richSubtitle == true
			subLbl.Text = opts.subtitle
			subLbl.ZIndex = 8
			subLbl.Parent = card
		end

		-- Ref 4: 3 Bottom Circular Upgrade/Stage Pip Sockets along lower trim
		local pipRow = Instance.new("Frame")
		pipRow.Name = "BottomPipSockets"
		pipRow.Size = UDim2.fromOffset(36, 8)
		pipRow.AnchorPoint = Vector2.new(0.5, 1)
		pipRow.Position = UDim2.new(0.5, 0, 1, -2)
		pipRow.BackgroundTransparency = 1
		pipRow.ZIndex = 8
		pipRow.Parent = card
		local prl = Instance.new("UIListLayout")
		prl.FillDirection = Enum.FillDirection.Horizontal
		prl.HorizontalAlignment = Enum.HorizontalAlignment.Center
		prl.VerticalAlignment = Enum.VerticalAlignment.Center
		prl.Padding = UDim.new(0, 6)
		prl.Parent = pipRow
		local filledPips = if opts.locked then 0 else math.clamp(tonumber(opts.stage) or 1, 1, 3)
		for pIdx = 1, 3 do
			local pip = Instance.new("Frame")
			pip.Size = UDim2.fromOffset(6, 6)
			pip.BackgroundColor3 = Theme.Color(if pIdx <= filledPips then rSpec.hex else "#1B253B")
			pip.BorderSizePixel = 0
			pip.ZIndex = 9
			pip.Parent = pipRow
			local ppc = Instance.new("UICorner")
			ppc.CornerRadius = UDim.new(1, 0)
			ppc.Parent = pip
			local pps = Instance.new("UIStroke")
			pps.Color = Color3.fromRGB(5, 8, 16)
			pps.Thickness = 1
			pps.Parent = pip
		end
	end

	if opts.onClick then
		local hit = Instance.new("TextButton")
		hit.Name = "HitArea"
		hit.Size = UDim2.fromScale(1, 1)
		hit.BackgroundTransparency = 1
		hit.Text = ""
		hit.ZIndex = 9
		hit.Parent = card
		hit.Activated:Connect(opts.onClick)
	end

	return card
end

-- Scrollable List container with UIListLayout
function Components.CreateScrollList(parent: Instance, size: UDim2, position: UDim2?): ScrollingFrame
	local sf = Instance.new("ScrollingFrame")
	sf.Size = size
	sf.Position = position or UDim2.fromOffset(0, 0)
	sf.BackgroundTransparency = 1
	sf.BorderSizePixel = 0
	sf.ScrollBarThickness = 6
	sf.ScrollBarImageColor3 = Theme.Color(Tokens.HEX.WalnutLight)
	sf.AutomaticCanvasSize = Enum.AutomaticSize.Y
	sf.CanvasSize = UDim2.fromOffset(0, 0)
	sf.ZIndex = 5
	sf.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, Tokens.SPACE.SM)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = sf

	return sf
end

-- Responsive Card Grid container with UIGridLayout + generous top padding so Legendary crowns never clip
function Components.CreateGrid(
	parent: Instance,
	cellSize: UDim2,
	cellPadding: UDim2?,
	size: UDim2,
	position: UDim2?
): ScrollingFrame
	local sf = Instance.new("ScrollingFrame")
	sf.Size = size
	sf.Position = position or UDim2.fromOffset(0, 0)
	sf.BackgroundTransparency = 1
	sf.BorderSizePixel = 0
	sf.ScrollBarThickness = 6
	sf.ScrollBarImageColor3 = Theme.Color(Tokens.HEX.WalnutLight)
	sf.AutomaticCanvasSize = Enum.AutomaticSize.Y
	sf.CanvasSize = UDim2.fromOffset(0, 0)
	sf.ZIndex = 5
	sf.Parent = parent

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 14)
	pad.PaddingBottom = UDim.new(0, 12)
	pad.PaddingLeft = UDim.new(0, 4)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = sf

	local grid = Instance.new("UIGridLayout")
	grid.CellSize = cellSize
	grid.CellPadding = cellPadding or UDim2.fromOffset(12, 16)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = sf

	return sf
end

-- Toast Notification Manager (non-blocking, right-top stack; §38)
function Components.CreateToastManager(notificationsLayer: ScreenGui)
	local holder = Instance.new("Frame")
	holder.Name = "ToastStack"
	holder.Size = UDim2.fromOffset(320, 260)
	holder.Position = UDim2.new(1, -336, 0, 76)
	holder.BackgroundTransparency = 1
	holder.Active = false
	holder.Parent = notificationsLayer

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.Parent = holder

	local mgr = {}
	function mgr.Push(kind: string, message: string, enabled: boolean?)
		if enabled == false then
			return
		end
		local accent = Tokens.HEX.Info
		if kind == "Success" then
			accent = Tokens.HEX.Success
		elseif kind == "Warning" or kind == "Raid" then
			accent = Tokens.HEX.Warning
		elseif kind == "Error" then
			accent = Tokens.HEX.Danger
		elseif kind == "Rare" or kind == "Reward" then
			accent = Tokens.HEX.AgedGold
		end
		local toast = Instance.new("Frame")
		toast.Size = UDim2.new(1, 0, 0, 40)
		toast.BackgroundColor3 = Theme.Color(Tokens.HEX.WalnutDark)
		toast.Active = false
		toast.Parent = holder
		local tc = Instance.new("UICorner")
		tc.CornerRadius = UDim.new(0, 10)
		tc.Parent = toast
		local ts = Instance.new("UIStroke")
		ts.Color = Theme.Color(accent)
		ts.Thickness = 2.5
		ts.Parent = toast
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -16, 1, 0)
		lbl.Position = UDim2.fromOffset(8, 0)
		lbl.BackgroundTransparency = 1
		lbl.FontFace = FONT_BOLD
		lbl.TextSize = 13
		lbl.TextColor3 = Theme.Color(Tokens.HEX.TextLight)
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.TextTruncate = Enum.TextTruncate.AtEnd
		lbl.Text = "[" .. kind .. "] " .. message
		lbl.Active = false
		lbl.Parent = toast

		task.delay(3.5, function()
			if toast and toast.Parent then
				toast:Destroy()
			end
		end)
	end
	return mgr
end

-- Modal with blocking ModalDimmer (§16, §22, §24)
function Components.ShowModal(
	dimmerLayer: ScreenGui,
	modalLayer: ScreenGui,
	opts: {
		title: string,
		bodyText: string,
		confirmLabel: string,
		confirmVariant: string?,
		onConfirm: () -> (),
		onCancel: () -> (),
	}
): () -> ()
	for _, c in ipairs(dimmerLayer:GetChildren()) do
		if c.Name == "ActiveDimmer" then c:Destroy() end
	end
	for _, c in ipairs(modalLayer:GetChildren()) do
		if c.Name == "ActiveModal" then c:Destroy() end
	end

	local dimmer = Instance.new("TextButton")
	dimmer.Name = "ActiveDimmer"
	dimmer.Size = UDim2.fromScale(1, 1)
	dimmer.BackgroundColor3 = Theme.Color(Tokens.HEX.Shadow)
	dimmer.BackgroundTransparency = 0.45
	dimmer.Text = ""
	dimmer.AutoButtonColor = false
	dimmer.Modal = true
	dimmer.Active = true
	dimmer.Parent = dimmerLayer

	local closed = false
	local function cleanup()
		if closed then return end
		closed = true
		if dimmer.Parent then dimmer:Destroy() end
		for _, c in ipairs(modalLayer:GetChildren()) do
			if c.Name == "ActiveModal" then c:Destroy() end
		end
	end

	local _, body = Components.CreatePanel({
		name = "ActiveModal",
		material = "WalnutMain",
		size = UDim2.fromOffset(480, 260),
		title = opts.title,
		closable = true,
		onClose = function()
			cleanup()
			opts.onCancel()
		end,
		parent = modalLayer,
	})

	local txt = Instance.new("TextLabel")
	txt.Size = UDim2.new(1, -8, 1, -56)
	txt.Position = UDim2.fromOffset(4, 4)
	txt.BackgroundTransparency = 1
	txt.FontFace = FONT_BOLD
	txt.TextSize = Tokens.TEXT_SIZE.Body
	txt.TextColor3 = Theme.Color(Tokens.HEX.TextDark)
	txt.TextWrapped = true
	txt.TextXAlignment = Enum.TextXAlignment.Left
	txt.TextYAlignment = Enum.TextYAlignment.Top
	txt.Text = opts.bodyText
	txt.ZIndex = 6
	txt.Parent = body

	Components.CreateButton({
		text = "İptal",
		variant = "Secondary",
		size = UDim2.fromOffset(130, 38),
		position = UDim2.new(0, 4, 1, -42),
		onClick = function()
			cleanup()
			opts.onCancel()
		end,
		parent = body,
	})
	Components.CreateButton({
		text = opts.confirmLabel,
		variant = opts.confirmVariant or "Confirm",
		size = UDim2.fromOffset(170, 38),
		position = UDim2.new(1, -174, 1, -42),
		onClick = function()
			cleanup()
			opts.onConfirm()
		end,
		parent = body,
	})

	return cleanup
end

-- Shared Active Construction Queue & Slot Footer Bar (used by Village & Build to eliminate bottom dead space)
function Components.CreateConstructionFooterBar(parent: Instance, snap: { [string]: any }): Frame
	local cons = snap.construction or {}
	local jobs = if type(cons.activeJobs) == "table" then cons.activeJobs else {}
	local maxSlots = tonumber(cons.maxSlots) or 2
	local res = snap.resources or {}
	local foodBal = tonumber(res.Food) or 100
	local foodZero = (snap.resources ~= nil and foodBal <= 0)

	local bar = Instance.new("Frame")
	bar.Name = "ConstructionFooterBar"
	bar.Size = UDim2.new(1, 0, 0, 66)
	bar.Position = UDim2.new(0, 0, 1, -66)
	bar.BackgroundColor3 = Theme.Color("#10172A")
	bar.BorderSizePixel = 0
	bar.ClipsDescendants = true
	bar.ZIndex = 6
	bar.Parent = parent
	local bc = Instance.new("UICorner")
	bc.CornerRadius = UDim.new(0, 12)
	bc.Parent = bar
	local bs = Instance.new("UIStroke")
	bs.Color = Theme.Color(Tokens.HEX.AgedGold)
	bs.Thickness = 2.0
	bs.Parent = bar

	-- R21.7 Layered Blueprint Texture + Ambient Glow + Underlay Worker Watermark inside Construction Footer!
	local barSurf = LayeredSurface.Attach(bar, { cornerRadius = 12, zBase = 6, topGloss = true })
	barSurf:SetTexture("tex_blueprint_grid", {
		colorHex = "#4CF2FF",
		transparency = 0.76,
		tileSize = 34,
	})
	barSurf:SetEffect("RadialGlow", {
		colorHex = "#247BFF",
		transparency = 0.72,
		position = UDim2.fromScale(0.28, 0.5),
	})
	barSurf:SetUnderlayIcon("unit_worker", {
		colorHex = "#78A8F0",
		transparency = 0.88,
		size = UDim2.fromOffset(80, 80),
		position = UDim2.fromScale(0.62, 0.52),
		rotation = -8,
	})

	local ped = Instance.new("Frame")
	ped.Size = UDim2.fromOffset(48, 48)
	ped.Position = UDim2.fromOffset(10, 9)
	ped.BackgroundColor3 = Theme.Color("#080D19")
	ped.BorderSizePixel = 0
	ped.ZIndex = 7
	ped.Parent = bar
	local pc = Instance.new("UICorner")
	pc.CornerRadius = UDim.new(0, 10)
	pc.Parent = ped
	local ps = Instance.new("UIStroke")
	ps.Color = Theme.Color(Tokens.HEX.AgedGoldBright)
	ps.Thickness = 1.8
	ps.Parent = ped
	Components.CreateIconImage(ped, "unit_worker", UDim2.fromOffset(38, 38), UDim2.fromScale(0.5, 0.5), 8, Vector2.new(0.5, 0.5))

	local activeJob = jobs[1]
	local titleLbl = Instance.new("TextLabel")
	titleLbl.Size = UDim2.new(1, -356, 0, 22)
	titleLbl.Position = UDim2.fromOffset(68, 8)
	titleLbl.BackgroundTransparency = 1
	titleLbl.FontFace = FONT_EXTRABOLD
	titleLbl.TextSize = 15
	titleLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
	if activeJob then
		local jName = tostring(activeJob.name or activeJob.definitionId or "Aktif İnşaat")
		local remSec = tonumber(activeJob.remainingSec) or 14
		titleLbl.Text = string.format("Aktif İnşaat: %s  (%s kaldı)", jName, Theme.FormatDuration(remSec))
	else
		titleLbl.Text = "İnşaat Kuyruğu Boş — Yeni bina veya yükseltme seçin"
	end
	titleLbl.ZIndex = 8
	titleLbl.Parent = bar
	Components.ApplyTextStroke(titleLbl, "#060912", 1.8)

	local _, setFill = Components.CreateProgressBar({
		size = UDim2.new(1, -366, 0, 18),
		position = UDim2.fromOffset(68, 36),
		fillHex = if activeJob then Tokens.HEX.IceCyan else Tokens.HEX.ForgedIronLight,
		labelText = if activeJob then string.format("%%%d", math.floor((tonumber(activeJob.progress) or 0.65) * 100)) else "Hazır",
		parent = bar,
	})
	setFill(if activeJob then (tonumber(activeJob.progress) or 0.65) else 0, nil)

	local rightPills = Instance.new("Frame")
	rightPills.Size = UDim2.fromOffset(280, 40)
	rightPills.Position = UDim2.new(1, -290, 0.5, -20)
	rightPills.BackgroundTransparency = 1
	rightPills.ZIndex = 8
	rightPills.Parent = bar
	local rpl = Instance.new("UIListLayout")
	rpl.FillDirection = Enum.FillDirection.Horizontal
	rpl.HorizontalAlignment = Enum.HorizontalAlignment.Right
	rpl.VerticalAlignment = Enum.VerticalAlignment.Center
	rpl.Padding = UDim.new(0, 8)
	rpl.SortOrder = Enum.SortOrder.LayoutOrder
	rpl.Parent = rightPills

	local p1 = Components.CreateIconPill({
		iconAssetId = "bldg_keep",
		text = string.format("Slot: %d / %d", #jobs, maxSlots),
		bgHex = "#18243D",
		borderHex = Tokens.HEX.AgedGold,
		textHex = "#FFFFFF",
		textStrokeHex = "#060912",
		height = 32,
		parent = rightPills,
		zIndex = 8,
	})
	p1.LayoutOrder = 1

	local p2 = Components.CreateIconPill({
		iconAssetId = "res_food",
		text = if foodZero then "Hız %75" else "Hız %100",
		bgHex = if foodZero then Tokens.HEX.Crimson else "#133B22",
		borderHex = if foodZero then "#FFD86B" else "#5BE86C",
		textHex = "#FFFFFF",
		textStrokeHex = "#07140B",
		height = 32,
		parent = rightPills,
		zIndex = 8,
	})
	p2.LayoutOrder = 2

	return bar
end

return Components
