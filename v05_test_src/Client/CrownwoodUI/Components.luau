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

local Components = {}

local FONT_EXTRABOLD = Font.fromEnum(Enum.Font.BuilderSansExtraBold)
local FONT_BOLD = Font.fromEnum(Enum.Font.BuilderSansBold)
local FONT_MEDIUM = Font.fromEnum(Enum.Font.BuilderSansMedium)

local animationIntensity = "Full" -- "Full" | "Reduced" | "Off"

function Components.SetAnimationIntensity(mode: string)
	if mode == "Full" or mode == "Reduced" or mode == "Off" then
		animationIntensity = mode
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
	parent: Instance,
	zIndex: number?,
}): Frame
	local h = opts.height or 26
	local pill = Instance.new("Frame")
	pill.Name = opts.name or "IconPill"
	pill.Size = UDim2.fromOffset(opts.width or 0, h)
	pill.AutomaticSize = if opts.width == nil then Enum.AutomaticSize.X else Enum.AutomaticSize.None
	pill.BackgroundColor3 = Theme.Color(opts.bgHex or "#F2E2BE")
	pill.BorderSizePixel = 0
	pill.ZIndex = opts.zIndex or 6
	pill.Parent = opts.parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, math.floor(h / 2))
	corner.Parent = pill

	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.Color(opts.borderHex or "#B8935A")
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
	parent: Instance,
}): (Frame, Frame)
	local mat = Theme.MATERIALS[opts.material or "WalnutMain"] or Theme.MATERIALS.WalnutMain

	local root = Instance.new("Frame")
	root.Name = opts.name
	root.Size = opts.size
	root.Position = opts.position or UDim2.fromScale(0.5, 0.5)
	root.AnchorPoint = opts.anchorPoint or Vector2.new(0.5, 0.5)
	root.BackgroundTransparency = 1
	root.ClipsDescendants = false
	root.Parent = opts.parent

	-- Drop shadow behind outer shell
	local shadow = Instance.new("Frame")
	shadow.Name = "DropShadow"
	shadow.Size = UDim2.new(1, 6, 1, 8)
	shadow.Position = UDim2.fromOffset(-3, 6)
	shadow.BackgroundColor3 = Theme.Color(Tokens.HEX.Shadow)
	shadow.BackgroundTransparency = 0.48
	shadow.BorderSizePixel = 0
	shadow.ZIndex = 1
	shadow.Parent = root
	local shc = Instance.new("UICorner")
	shc.CornerRadius = UDim.new(0, Tokens.RADIUS.Panel + 3)
	shc.Parent = shadow

	-- Chunky Chestnut Wood Outer Frame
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
	if (opts.material or "WalnutMain") == "WalnutMain" then
		Components.CreateTiledTexture(shell, "tex_wood_grain_tile", 180, 0.52, 2)
	end

	-- Inner Radiant Gold Rim
	local goldRim = Instance.new("Frame")
	goldRim.Name = "GoldRim"
	goldRim.Size = UDim2.new(1, -10, 1, -10)
	goldRim.Position = UDim2.fromOffset(5, 5)
	goldRim.BackgroundTransparency = 1
	goldRim.ZIndex = 3
	goldRim.Parent = root
	local grc = Instance.new("UICorner")
	grc.CornerRadius = UDim.new(0, Tokens.RADIUS.Panel - 3)
	grc.Parent = goldRim
	local grs = Instance.new("UIStroke")
	grs.Color = Theme.Color(mat.border)
	grs.Thickness = 2.2
	grs.Parent = goldRim

	-- Bright Warm Parchment Interior Well (with subtle tiled vellum grain + top recessed shadow)
	local innerWell = Instance.new("Frame")
	innerWell.Name = "ParchmentWell"
	innerWell.Size = UDim2.new(1, -20, 1, -20)
	innerWell.Position = UDim2.fromOffset(10, 10)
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
	iws.Thickness = 1.8
	iws.Parent = innerWell
	Components.CreateTiledTexture(innerWell, "tex_parchment_tile", 192, 0.62, 3)

	local topInsetShadow = Instance.new("Frame")
	topInsetShadow.Name = "TopInsetShadow"
	topInsetShadow.Size = UDim2.new(1, 0, 0, 8)
	topInsetShadow.Position = UDim2.fromOffset(0, 0)
	topInsetShadow.BackgroundColor3 = Theme.Color("#3B2212")
	topInsetShadow.BackgroundTransparency = 0.86
	topInsetShadow.BorderSizePixel = 0
	topInsetShadow.ZIndex = 4
	topInsetShadow.Parent = innerWell

	-- Forged Gold Corner Brackets on main medieval windows (4 corners, 0/90/180/270 deg)
	if (opts.material or "WalnutMain") == "WalnutMain" and opts.size.X.Offset >= 360 then
		local cornerSpecs = {
			{ pos = UDim2.fromOffset(-4, -4), rot = 0 },
			{ pos = UDim2.new(1, -28, 0, -4), rot = 90 },
			{ pos = UDim2.new(1, -28, 1, -28), rot = 180 },
			{ pos = UDim2.new(0, -4, 1, -28), rot = 270 },
		}
		for _, cs in ipairs(cornerSpecs) do
			local cImg = Components.CreateIconImage(root, "orn_corner_gold", UDim2.fromOffset(32, 32), cs.pos, 9)
			if cImg then
				cImg.Rotation = cs.rot
			end
		end
	end

	local bodyTop = 18
	if opts.title then
		-- Royal Blue & Gold Swallowtail Ribbon Tails flanking the header banner
		Components.CreateIconImage(root, "orn_ribbon_tail_left", UDim2.fromOffset(56, 48), UDim2.fromOffset(-28, -4), 5)
		Components.CreateIconImage(root, "orn_ribbon_tail_right", UDim2.fromOffset(56, 48), UDim2.new(1, -28, 0, -4), 5)

		-- Royal Blue & Gold Ribbed Header Banner sitting proudly across top
		local header = Instance.new("Frame")
		header.Name = "HeaderBanner"
		header.Size = UDim2.new(1, -36, 0, 52)
		header.Position = UDim2.fromOffset(18, -10)
		header.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		header.BorderSizePixel = 0
		header.ZIndex = 6
		header.Parent = root

		local hCorner = Instance.new("UICorner")
		hCorner.CornerRadius = UDim.new(0, 12)
		hCorner.Parent = header
		local hGrad = Instance.new("UIGradient")
		hGrad.Rotation = 90
		hGrad.Color = ColorSequence.new(Theme.Color(Tokens.HEX.RoyalBlueBright), Theme.Color(Tokens.HEX.RoyalBlue))
		hGrad.Parent = header
		local hStroke = Instance.new("UIStroke")
		hStroke.Color = Theme.Color(Tokens.HEX.AgedGoldBright)
		hStroke.Thickness = 2.8
		hStroke.Parent = header

		-- Hammered gold rivets anchoring the header banner
		Components.CreateIconImage(header, "orn_rivet_gold", UDim2.fromOffset(14, 14), UDim2.new(0, 8, 0.5, -7), 8)

		-- Subtle glossy top highlight strip inside header
		local hGloss = Instance.new("Frame")
		hGloss.Size = UDim2.new(1, -24, 0, 10)
		hGloss.Position = UDim2.fromOffset(12, 4)
		hGloss.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		hGloss.BackgroundTransparency = 0.78
		hGloss.BorderSizePixel = 0
		hGloss.ZIndex = 7
		hGloss.Parent = header
		local hgc = Instance.new("UICorner")
		hgc.CornerRadius = UDim.new(0, 5)
		hgc.Parent = hGloss

		local titleLbl = Instance.new("TextLabel")
		titleLbl.Name = "Title"
		titleLbl.Size = UDim2.new(1, -82, 1, 0)
		titleLbl.Position = UDim2.fromOffset(28, 0)
		titleLbl.BackgroundTransparency = 1
		titleLbl.FontFace = FONT_EXTRABOLD
		titleLbl.TextSize = Tokens.TEXT_SIZE.Title
		titleLbl.TextColor3 = Theme.Color(Tokens.HEX.TextLight)
		titleLbl.TextXAlignment = Enum.TextXAlignment.Left
		titleLbl.Text = opts.title
		titleLbl.ZIndex = 8
		titleLbl.Parent = header
		Components.ApplyTextStroke(titleLbl, "#112440", 2.5)

		if opts.closable then
			Components.CreateButton({
				name = "CloseBtn",
				text = "X",
				variant = "Danger",
				size = UDim2.fromOffset(38, 38),
				position = UDim2.new(1, -46, 0.5, -19),
				onClick = opts.onClose,
				parent = header,
			})
		end

		bodyTop = 54
	end

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Size = UDim2.new(1, -36, 1, -(bodyTop + 18))
	body.Position = UDim2.fromOffset(18, bodyTop)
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

	-- 3D Bottom Lip (gives Clash Royale / Roblox front-page chunky tactile depth)
	local lip = Instance.new("Frame")
	lip.Name = "BaseLip"
	lip.Size = UDim2.fromScale(1, 1)
	lip.BackgroundColor3 = Theme.Color(v.lipHex or v.pressed)
	lip.BorderSizePixel = 0
	lip.Active = false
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

	-- Vibrant Gradient Top Face (sits 4px above bottom lip)
	local face = Instance.new("Frame")
	face.Name = "Face"
	face.Size = UDim2.new(1, 0, 1, -4)
	face.Position = UDim2.fromOffset(0, 0)
	face.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	face.BorderSizePixel = 0
	face.Active = false
	face.ZIndex = 7
	face.Parent = btn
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
	gloss.BackgroundTransparency = if opts.disabled then 0.88 else 0.72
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
	local useSunburst = if opts.showSunburst ~= nil then opts.showSunburst else (not opts.locked and (rarityKey == "Epic" or rarityKey == "Legendary" or rarityKey == "Mythic"))
	local useSparkle = (not opts.locked and (rarityKey == "Legendary" or rarityKey == "Mythic"))

	local card = Instance.new("Frame")
	card.Name = opts.name or "RarityCard"
	card.Size = opts.size
	card.BackgroundColor3 = Theme.Color(if opts.locked then "#E5DDD0" else (rSpec.cardTintHex or Tokens.HEX.ParchmentCard))
	card.BorderSizePixel = 0
	card.ClipsDescendants = false
	card.ZIndex = 6
	card.Parent = opts.parent

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, Tokens.RADIUS.Card)
	c.Parent = card

	local st = Instance.new("UIStroke")
	st.Color = Theme.Color(if opts.selected or opts.equipped then Tokens.HEX.AgedGoldBright elseif opts.locked then "#999084" else rSpec.hex)
	st.Thickness = if opts.selected or opts.equipped then 3.5 else 3
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = card

	Components.AddInnerBevelAndShadow(card, Tokens.RADIUS.Card, 6)

	-- Top Rarity Accent Bar
	local topBand = Instance.new("Frame")
	topBand.Name = "RarityHeader"
	topBand.Size = UDim2.new(1, 0, 0, 24)
	topBand.BackgroundColor3 = Theme.Color(if opts.locked then "#8A8277" else rSpec.hex)
	topBand.BorderSizePixel = 0
	topBand.ZIndex = 7
	topBand.Parent = card
	local tbc = Instance.new("UICorner")
	tbc.CornerRadius = UDim.new(0, Tokens.RADIUS.Card - 2)
	tbc.Parent = topBand
	-- Square off bottom corners of header strip cleanly
	local tbFlat = Instance.new("Frame")
	tbFlat.Size = UDim2.new(1, 0, 0, 10)
	tbFlat.Position = UDim2.new(0, 0, 1, -10)
	tbFlat.BackgroundColor3 = topBand.BackgroundColor3
	tbFlat.BorderSizePixel = 0
	tbFlat.ZIndex = 7
	tbFlat.Parent = topBand

	local rLabel = Instance.new("TextLabel")
	rLabel.Size = UDim2.new(1, -44, 1, 0)
	rLabel.Position = UDim2.fromOffset(8, 0)
	rLabel.BackgroundTransparency = 1
	rLabel.FontFace = FONT_EXTRABOLD
	rLabel.TextSize = 11
	rLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	rLabel.TextXAlignment = Enum.TextXAlignment.Left
	rLabel.Text = rSpec.label
	rLabel.ZIndex = 8
	rLabel.Parent = topBand
	Components.ApplyTextStroke(rLabel, rSpec.accentHex, 1.5)

	-- Optional top-right header pill (e.g., Build Catalog effect badge: "+12 Gıda/dk")
	if opts.headerRightPill then
		local hp = opts.headerRightPill
		local badge = Instance.new("TextLabel")
		badge.Name = "HeaderRightPill"
		badge.AutomaticSize = Enum.AutomaticSize.X
		badge.Size = UDim2.fromOffset(0, 18)
		badge.AnchorPoint = Vector2.new(1, 0.5)
		badge.Position = UDim2.new(1, -6, 0.5, 0)
		badge.BackgroundColor3 = Theme.Color(hp.bgHex or "#1E521C")
		badge.BorderSizePixel = 0
		badge.FontFace = FONT_EXTRABOLD
		badge.TextSize = 11
		badge.TextColor3 = Theme.Color(hp.textHex or "#FFFFFF")
		badge.Text = hp.text
		badge.ZIndex = 9
		badge.Parent = topBand
		local hpc = Instance.new("UICorner")
		hpc.CornerRadius = UDim.new(0, 9)
		hpc.Parent = badge
		local hps = Instance.new("UIStroke")
		hps.Color = Theme.Color(hp.borderHex or "#62D65A")
		hps.Thickness = 1.4
		hps.Parent = badge
		local hpp = Instance.new("UIPadding")
		hpp.PaddingLeft = UDim.new(0, 7)
		hpp.PaddingRight = UDim.new(0, 7)
		hpp.Parent = badge
		Components.ApplyTextStroke(badge, "#0E260D", 1.2)
	end

	-- Real painted Stage PNG Badge (top-right)
	if opts.stage and Tokens.STAGES[opts.stage] then
		local sSpec = Tokens.STAGES[opts.stage]
		local stageIcon = Components.CreateIconImage(card, sSpec.badgeAssetId, UDim2.fromOffset(24, 24), UDim2.new(1, -28, 0, 0), 9)
		if not stageIcon then
			local sBadge = Instance.new("TextLabel")
			sBadge.Size = UDim2.fromOffset(38, 18)
			sBadge.Position = UDim2.new(1, -42, 0, 3)
			sBadge.BackgroundColor3 = Theme.Color("#2B190E")
			sBadge.FontFace = FONT_BOLD
			sBadge.TextSize = 10
			sBadge.TextColor3 = Theme.Color(sSpec.hex)
			sBadge.Text = sSpec.label
			sBadge.ZIndex = 9
			sBadge.Parent = card
			local sbc = Instance.new("UICorner")
			sbc.CornerRadius = UDim.new(0, 4)
			sbc.Parent = sBadge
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
		-- Wide horizontal card (Build catalog / Army / Dungeon rows): soft medallion pedestal + breakout icon
		local textLeft = 12
		if opts.iconAssetId then
			local pedSize = iconSz + 4
			local ped = Instance.new("Frame")
			ped.Name = "IconPedestal"
			ped.Size = UDim2.fromOffset(pedSize, pedSize)
			ped.Position = UDim2.fromOffset(10, 34)
			ped.BackgroundColor3 = Theme.Color("#F4E7CA")
			ped.BorderSizePixel = 0
			ped.ClipsDescendants = true
			ped.ZIndex = 7
			ped.Parent = card
			local pc = Instance.new("UICorner")
			pc.CornerRadius = UDim.new(0, 14)
			pc.Parent = ped
			local ps = Instance.new("UIStroke")
			ps.Color = Theme.Color(if opts.locked then "#A8A095" else rSpec.hex)
			ps.Thickness = 2
			ps.Parent = ped
			if useSunburst then
				Components.CreateSunburstBackdrop(ped, rSpec.hex, pedSize + 24, 7, true)
			end
			-- Breakout painted PNG icon sits slightly taller & above pedestal rim
			local ic = Components.CreateIconImage(
				card,
				opts.iconAssetId,
				UDim2.fromOffset(iconSz + 4, iconSz + 4),
				UDim2.fromOffset(10 + pedSize / 2, 34 + pedSize / 2 - 3),
				9,
				Vector2.new(0.5, 0.5)
			)
			if ic and opts.locked then
				ic.ImageTransparency = 0.45
			end
			if opts.locked then
				Components.CreateIconImage(card, "badge_lock_iron", UDim2.fromOffset(26, 26), UDim2.fromOffset(10 + pedSize - 18, 34 + pedSize - 20), 10)
			elseif opts.equipped then
				Components.CreateIconImage(card, "badge_equipped_check", UDim2.fromOffset(26, 26), UDim2.fromOffset(4, 28), 10)
			end
			textLeft = pedSize + 22
		end

		local titleLbl = Instance.new("TextLabel")
		titleLbl.Name = "Title"
		titleLbl.Size = UDim2.new(1, -(textLeft + 10), 0, 22)
		titleLbl.Position = UDim2.fromOffset(textLeft, 32)
		titleLbl.BackgroundTransparency = 1
		titleLbl.FontFace = FONT_EXTRABOLD
		titleLbl.TextSize = Tokens.TEXT_SIZE.CardTitle
		titleLbl.TextColor3 = Theme.Color(if opts.locked then "#756B60" else Tokens.HEX.TextDark)
		titleLbl.TextXAlignment = Enum.TextXAlignment.Left
		titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
		titleLbl.Text = opts.title
		titleLbl.ZIndex = 8
		titleLbl.Parent = card

		if opts.subtitle and opts.subtitle ~= "" then
			local subLbl = Instance.new("TextLabel")
			subLbl.Name = "Subtitle"
			subLbl.Size = UDim2.new(1, -(textLeft + 104), 0, 36)
			subLbl.Position = UDim2.fromOffset(textLeft, 54)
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
		-- Vertical collectible showcase card: soft rounded medallion pedestal + breakout 76px painted portrait/icon
		local contentTop = 30
		if opts.iconAssetId then
			local pedSize = iconSz + 2
			local ped = Instance.new("Frame")
			ped.Name = "IconPedestal"
			ped.Size = UDim2.fromOffset(pedSize, pedSize)
			ped.Position = UDim2.new(0.5, 0, 0, 34)
			ped.AnchorPoint = Vector2.new(0.5, 0)
			ped.BackgroundColor3 = Theme.Color("#F5E8C8")
			ped.BorderSizePixel = 0
			ped.ClipsDescendants = true
			ped.ZIndex = 7
			ped.Parent = card
			local pc = Instance.new("UICorner")
			pc.CornerRadius = UDim.new(0, 18)
			pc.Parent = ped
			local ps = Instance.new("UIStroke")
			ps.Color = Theme.Color(if opts.locked then "#ACA498" else rSpec.hex)
			ps.Thickness = 2.2
			ps.Parent = ped
			if useSunburst then
				Components.CreateSunburstBackdrop(ped, rSpec.hex, pedSize + 30, 7, true)
			end
			-- Breakout icon sits slightly larger & -4px higher than medallion rim
			local ic = Components.CreateIconImage(
				card,
				opts.iconAssetId,
				UDim2.fromOffset(iconSz + 6, iconSz + 6),
				UDim2.new(0.5, 0, 0, 34 + pedSize / 2 - 4),
				9,
				Vector2.new(0.5, 0.5)
			)
			if ic and opts.locked then
				ic.ImageTransparency = 0.50
			end
			if useSparkle then
				local sp1 = Components.CreateIconImage(card, "fx_rarity_sparkle", UDim2.fromOffset(30, 30), UDim2.new(0.5, -pedSize / 2 - 12, 0, 28), 10)
				if sp1 then
					sp1.ImageColor3 = Theme.Color(if rarityKey == "Mythic" then "#A8FFF8" else "#FFF2A6")
				end
				local sp2 = Components.CreateIconImage(card, "fx_rarity_sparkle", UDim2.fromOffset(26, 26), UDim2.new(0.5, pedSize / 2 - 10, 0, 34 + pedSize - 18), 10)
				if sp2 then
					sp2.ImageColor3 = Theme.Color(if rarityKey == "Mythic" then "#A8FFF8" else "#FFF2A6")
				end
			end
			if opts.locked then
				Components.CreateIconImage(card, "badge_lock_iron", UDim2.fromOffset(30, 30), UDim2.new(0.5, pedSize / 2 - 14, 0, 34 + pedSize - 18), 11)
			elseif opts.equipped then
				Components.CreateIconImage(card, "badge_equipped_check", UDim2.fromOffset(28, 28), UDim2.new(0.5, -pedSize / 2 - 12, 0, 28), 11)
			end
			contentTop = 34 + pedSize + 6
		end

		local titleLbl = Instance.new("TextLabel")
		titleLbl.Name = "Title"
		titleLbl.Size = UDim2.new(1, -14, 0, 22)
		titleLbl.Position = UDim2.fromOffset(7, contentTop)
		titleLbl.BackgroundTransparency = 1
		titleLbl.FontFace = FONT_EXTRABOLD
		titleLbl.TextSize = 14
		titleLbl.TextColor3 = Theme.Color(if opts.locked then "#756B60" else Tokens.HEX.TextDark)
		titleLbl.TextXAlignment = Enum.TextXAlignment.Center
		titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
		titleLbl.Text = opts.title
		titleLbl.ZIndex = 8
		titleLbl.Parent = card

		if opts.subtitle and opts.subtitle ~= "" then
			local subLbl = Instance.new("TextLabel")
			subLbl.Name = "Subtitle"
			subLbl.Size = UDim2.new(1, -14, 0, 18)
			subLbl.Position = UDim2.fromOffset(7, contentTop + 20)
			subLbl.BackgroundTransparency = 1
			subLbl.FontFace = FONT_BOLD
			subLbl.TextSize = 11
			subLbl.TextColor3 = Theme.Color(if opts.locked then "#8C8276" else rSpec.accentHex)
			subLbl.TextXAlignment = Enum.TextXAlignment.Center
			subLbl.TextTruncate = Enum.TextTruncate.AtEnd
			subLbl.RichText = opts.richSubtitle == true
			subLbl.Text = opts.subtitle
			subLbl.ZIndex = 8
			subLbl.Parent = card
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
	bar.BackgroundColor3 = Theme.Color("#4A2B16")
	bar.BorderSizePixel = 0
	bar.ClipsDescendants = true
	bar.ZIndex = 6
	bar.Parent = parent
	local bc = Instance.new("UICorner")
	bc.CornerRadius = UDim.new(0, 12)
	bc.Parent = bar
	local bs = Instance.new("UIStroke")
	bs.Color = Theme.Color(Tokens.HEX.AgedGold)
	bs.Thickness = 2.2
	bs.Parent = bar
	Components.CreateTiledTexture(bar, "tex_wood_grain_tile", 160, 0.55, 6)

	local ped = Instance.new("Frame")
	ped.Size = UDim2.fromOffset(48, 48)
	ped.Position = UDim2.fromOffset(10, 9)
	ped.BackgroundColor3 = Theme.Color("#F3E5C8")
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
	Components.ApplyTextStroke(titleLbl, "#1A0D05", 1.8)

	local _, setFill = Components.CreateProgressBar({
		size = UDim2.new(1, -366, 0, 18),
		position = UDim2.fromOffset(68, 36),
		fillHex = if activeJob then Tokens.HEX.AgedGoldBright else Tokens.HEX.ForgedIronLight,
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
		bgHex = "#2C180B",
		borderHex = Tokens.HEX.AgedGold,
		textHex = "#FFFFFF",
		textStrokeHex = "#140A04",
		height = 32,
		parent = rightPills,
		zIndex = 8,
	})
	p1.LayoutOrder = 1

	local p2 = Components.CreateIconPill({
		iconAssetId = "res_food",
		text = if foodZero then "Hız %75" else "Hız %100",
		bgHex = if foodZero then Tokens.HEX.Crimson else "#1E521C",
		borderHex = if foodZero then "#FFD95C" else "#62D65A",
		textHex = "#FFFFFF",
		textStrokeHex = "#0E260D",
		height = 32,
		parent = rightPills,
		zIndex = 8,
	})
	p2.LayoutOrder = 2

	return bar
end

return Components
