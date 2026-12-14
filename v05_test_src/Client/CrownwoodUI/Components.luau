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
	grs.Thickness = 2
	grs.Parent = goldRim

	-- Bright Warm Parchment Interior Well
	local innerWell = Instance.new("Frame")
	innerWell.Name = "ParchmentWell"
	innerWell.Size = UDim2.new(1, -20, 1, -20)
	innerWell.Position = UDim2.fromOffset(10, 10)
	innerWell.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	innerWell.BorderSizePixel = 0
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
	iws.Thickness = 1.5
	iws.Parent = innerWell

	local bodyTop = 18
	if opts.title then
		-- Royal Blue & Gold Ribbed Header Banner sitting proudly across top
		local header = Instance.new("Frame")
		header.Name = "HeaderBanner"
		header.Size = UDim2.new(1, -24, 0, 52)
		header.Position = UDim2.fromOffset(12, -10)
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
		hStroke.Thickness = 2.5
		hStroke.Parent = header

		-- Subtle glossy top highlight strip inside header
		local hGloss = Instance.new("Frame")
		hGloss.Size = UDim2.new(1, -16, 0, 10)
		hGloss.Position = UDim2.fromOffset(8, 4)
		hGloss.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		hGloss.BackgroundTransparency = 0.80
		hGloss.BorderSizePixel = 0
		hGloss.ZIndex = 7
		hGloss.Parent = header
		local hgc = Instance.new("UICorner")
		hgc.CornerRadius = UDim.new(0, 5)
		hgc.Parent = hGloss

		local titleLbl = Instance.new("TextLabel")
		titleLbl.Name = "Title"
		titleLbl.Size = UDim2.new(1, -66, 1, 0)
		titleLbl.Position = UDim2.fromOffset(18, 0)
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
		if btn.Active then
			TweenService:Create(face, TweenInfo.new(Tokens.ANIM.Hover, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Position = UDim2.fromOffset(0, -1),
			}):Play()
		end
	end)
	btn.MouseLeave:Connect(function()
		TweenService:Create(face, TweenInfo.new(Tokens.ANIM.Hover, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.fromOffset(0, 0),
		}):Play()
	end)
	btn.MouseButton1Down:Connect(function()
		if btn.Active then
			TweenService:Create(face, TweenInfo.new(Tokens.ANIM.Press, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Position = UDim2.fromOffset(0, 3),
			}):Play()
		end
	end)
	btn.MouseButton1Up:Connect(function()
		if btn.Active then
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
	onClick: (() -> ())?,
	parent: Instance,
}): Frame
	local rSpec = Tokens.RARITIES[opts.rarity or "Common"] or Tokens.RARITIES.Common
	local isHoriz = opts.layoutMode == "Horizontal"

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
	st.Color = Theme.Color(if opts.selected then Tokens.HEX.AgedGoldBright elseif opts.locked then "#999084" else rSpec.hex)
	st.Thickness = if opts.selected then 3.5 else 3
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = card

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

	local iconSz = opts.iconSize or (if isHoriz then 58 else 64)
	if isHoriz then
		-- Wide horizontal card (Build catalog / Army / Dungeon rows): icon pedestal on left, text on right
		local textLeft = 12
		if opts.iconAssetId then
			local ped = Instance.new("Frame")
			ped.Name = "IconPedestal"
			ped.Size = UDim2.fromOffset(iconSz + 10, iconSz + 10)
			ped.Position = UDim2.fromOffset(10, 32)
			ped.BackgroundColor3 = Theme.Color("#F2E4C6")
			ped.BorderSizePixel = 0
			ped.ZIndex = 7
			ped.Parent = card
			local pc = Instance.new("UICorner")
			pc.CornerRadius = UDim.new(0, 10)
			pc.Parent = ped
			local ps = Instance.new("UIStroke")
			ps.Color = Theme.Color(if opts.locked then "#A8A095" else rSpec.hex)
			ps.Thickness = 2
			ps.Parent = ped
			local ic = Components.CreateIconImage(ped, opts.iconAssetId, UDim2.fromOffset(iconSz, iconSz), UDim2.fromScale(0.5, 0.5), 8, Vector2.new(0.5, 0.5))
			if ic and opts.locked then
				ic.ImageTransparency = 0.45
			end
			textLeft = iconSz + 28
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
			subLbl.Text = opts.subtitle
			subLbl.ZIndex = 8
			subLbl.Parent = card
		end
	else
		-- Vertical collectible showcase card (Collection Book): big centered painted icon/portrait pedestal + bold title
		local contentTop = 30
		if opts.iconAssetId then
			local ped = Instance.new("Frame")
			ped.Name = "IconPedestal"
			ped.Size = UDim2.fromOffset(iconSz + 12, iconSz + 12)
			ped.Position = UDim2.new(0.5, 0, 0, 30)
			ped.AnchorPoint = Vector2.new(0.5, 0)
			ped.BackgroundColor3 = Theme.Color("#F5E8C8")
			ped.BorderSizePixel = 0
			ped.ZIndex = 7
			ped.Parent = card
			local pc = Instance.new("UICorner")
			pc.CornerRadius = UDim.new(0, 12)
			pc.Parent = ped
			local ps = Instance.new("UIStroke")
			ps.Color = Theme.Color(if opts.locked then "#ACA498" else rSpec.hex)
			ps.Thickness = 2
			ps.Parent = ped
			local ic = Components.CreateIconImage(ped, opts.iconAssetId, UDim2.fromOffset(iconSz, iconSz), UDim2.fromScale(0.5, 0.5), 8, Vector2.new(0.5, 0.5))
			if ic and opts.locked then
				ic.ImageTransparency = 0.48
			end
			contentTop = 30 + iconSz + 16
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

return Components
