--!strict
-- Components.luau
-- R21 Crownwood layered Roblox UI component library (lightweight, zero external framework).
-- Supports 9-Slice PNG rendering via AssetRegistry when uploaded, with seamless layered
-- Crownwood material fallback (walnut/parchment/gold/iron UIGradient + UIStroke) pre-upload.

local TweenService = game:GetService("TweenService")

local CrownwoodUI = script.Parent
local Tokens = require(CrownwoodUI:WaitForChild("DesignTokens"))
local Theme = require(CrownwoodUI:WaitForChild("Theme"))
local AssetRegistry = require(CrownwoodUI:WaitForChild("AssetRegistry"))

local Components = {}

local function applyNineSliceOverlay(parent: GuiObject, assetId: string, zIndex: number): ImageLabel?
	local props = AssetRegistry.GetImageProps(assetId)
	if not props.hasUploadedAsset then
		return nil
	end
	local img = Instance.new("ImageLabel")
	local ok, err = pcall(function()
		img.Name = "LayeredArt_" .. assetId
		img.Size = UDim2.fromScale(1, 1)
		img.BackgroundTransparency = 1
		img.Image = props.image
		img.ScaleType = props.scaleType
		if props.sliceCenter then
			img.SliceCenter = props.sliceCenter
			img.SliceScale = props.sliceScale or 1
		end
		img.Active = false -- §16: Decorative ImageLabels NEVER block clicks!
		img.ZIndex = zIndex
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
		sg.IgnoreGuiInset = false -- Respects Roblox topbar inset (§41)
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

-- Layered Crownwood Panel (shadow + silhouette + wood/parchment gradient + border + optional 9-slice art + header banner)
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
}): (CanvasGroup, Frame)
	local mat = Theme.MATERIALS[opts.material or "WalnutMain"] or Theme.MATERIALS.WalnutMain

	local root = Instance.new("CanvasGroup")
	root.Name = opts.name
	root.Size = opts.size
	root.Position = opts.position or UDim2.fromScale(0.5, 0.5)
	root.AnchorPoint = opts.anchorPoint or Vector2.new(0.5, 0.5)
	root.BackgroundColor3 = Theme.Color(mat.bg)
	root.BorderSizePixel = 0
	root.Parent = opts.parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, Tokens.RADIUS.Panel)
	corner.Parent = root

	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new(Theme.Color(mat.bg), Theme.Color(mat.bg2))
	grad.Parent = root

	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.Color(mat.border)
	stroke.Thickness = Tokens.STROKE.Standard
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = root

	applyNineSliceOverlay(root, mat.assetId, 1)

	local bodyTop = Tokens.SPACE.MD
	if opts.title then
		local header = Instance.new("Frame")
		header.Name = "HeaderBanner"
		header.Size = UDim2.new(1, -16, 0, 38)
		header.Position = UDim2.fromOffset(8, 8)
		header.BackgroundColor3 = Theme.Color(Tokens.HEX.RoyalBlue)
		header.BorderSizePixel = 0
		header.ZIndex = 3
		header.Parent = root

		local hCorner = Instance.new("UICorner")
		hCorner.CornerRadius = UDim.new(0, Tokens.RADIUS.Button)
		hCorner.Parent = header

		local hStroke = Instance.new("UIStroke")
		hStroke.Color = Theme.Color(Tokens.HEX.AgedGold)
		hStroke.Thickness = Tokens.STROKE.Thin
		hStroke.Parent = header

		applyNineSliceOverlay(header, "banner_header_royal", 3)

		local titleLbl = Instance.new("TextLabel")
		titleLbl.Name = "Title"
		titleLbl.Size = UDim2.new(1, -48, 1, 0)
		titleLbl.Position = UDim2.fromOffset(12, 0)
		titleLbl.BackgroundTransparency = 1
		titleLbl.Font = Enum.Font.Merriweather
		titleLbl.TextSize = Tokens.TEXT_SIZE.Subtitle
		titleLbl.TextColor3 = Theme.Color(Tokens.HEX.TextLight)
		titleLbl.TextXAlignment = Enum.TextXAlignment.Left
		titleLbl.Text = opts.title
		titleLbl.ZIndex = 4
		titleLbl.Parent = header

		if opts.closable then
			local closeBtn = Instance.new("TextButton")
			closeBtn.Name = "CloseBtn"
			closeBtn.Size = UDim2.fromOffset(28, 28)
			closeBtn.Position = UDim2.new(1, -34, 0.5, -14)
			closeBtn.BackgroundColor3 = Theme.Color(Tokens.HEX.Crimson)
			closeBtn.Font = Enum.Font.SourceSansBold
			closeBtn.TextSize = 15
			closeBtn.TextColor3 = Theme.Color(Tokens.HEX.TextLight)
			closeBtn.Text = "X"
			closeBtn.ZIndex = 5
			closeBtn.Parent = header
			local cc = Instance.new("UICorner")
			cc.CornerRadius = UDim.new(0, 4)
			cc.Parent = closeBtn
			closeBtn.Activated:Connect(function()
				if opts.onClose then
					opts.onClose()
				end
			end)
		end

		bodyTop = 54
	end

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Size = UDim2.new(1, -16, 1, -(bodyTop + 8))
	body.Position = UDim2.fromOffset(8, bodyTop)
	body.BackgroundTransparency = 1
	body.ZIndex = 3
	body.Parent = root

	return root, body
end

-- Layered Crownwood Button with hover/press TweenService micro-animations & Locked/Disabled states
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
	btn.BackgroundColor3 = Theme.Color(v.bg)
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Font = Enum.Font.SourceSansBold
	btn.TextSize = Tokens.TEXT_SIZE.Body
	btn.TextColor3 = Theme.Color(v.text)
	btn.Text = opts.text
	btn.Active = not (opts.disabled == true)
	btn.ZIndex = 4
	btn.Parent = opts.parent

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, Tokens.RADIUS.Button)
	c.Parent = btn

	local st = Instance.new("UIStroke")
	st.Color = Theme.Color(v.border)
	st.Thickness = Tokens.STROKE.Thin
	st.Parent = btn

	applyNineSliceOverlay(btn, v.assetId, 4)

	if opts.iconAssetId then
		local ip = AssetRegistry.GetImageProps(opts.iconAssetId)
		if ip.hasUploadedAsset then
			local ic = Instance.new("ImageLabel")
			ic.Name = "Icon"
			ic.Size = UDim2.fromOffset(20, 20)
			ic.Position = UDim2.new(0, 6, 0.5, -10)
			ic.BackgroundTransparency = 1
			ic.Image = ip.image
			ic.ScaleType = Enum.ScaleType.Fit
			ic.Active = false
			ic.ZIndex = 5
			ic.Parent = btn
			AssetRegistry.WatchImageLoad(ic, opts.iconAssetId)
		end
	end

	local hoverColor = Theme.Color(v.hover)
	local normalColor = Theme.Color(v.bg)
	local pressColor = Theme.Color(v.pressed)

	btn.MouseEnter:Connect(function()
		if btn.Active then
			TweenService:Create(btn, TweenInfo.new(Tokens.ANIM.Hover, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				BackgroundColor3 = hoverColor,
			}):Play()
		end
	end)
	btn.MouseLeave:Connect(function()
		TweenService:Create(btn, TweenInfo.new(Tokens.ANIM.Hover, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundColor3 = normalColor,
		}):Play()
	end)
	btn.MouseButton1Down:Connect(function()
		if btn.Active then
			TweenService:Create(btn, TweenInfo.new(Tokens.ANIM.Press, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				BackgroundColor3 = pressColor,
			}):Play()
		end
	end)
	btn.MouseButton1Up:Connect(function()
		if btn.Active then
			TweenService:Create(btn, TweenInfo.new(Tokens.ANIM.Press, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				BackgroundColor3 = hoverColor,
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

-- Progress Bar with smooth tweened fill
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
	bar.BackgroundColor3 = Theme.Color(Tokens.HEX.Shadow)
	bar.BorderSizePixel = 0
	bar.ZIndex = 4
	bar.Parent = opts.parent

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, Tokens.RADIUS.Badge)
	c.Parent = bar

	local st = Instance.new("UIStroke")
	st.Color = Theme.Color(Tokens.HEX.ForgedIronLight)
	st.Thickness = 1
	st.Parent = bar

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = Theme.Color(opts.fillHex or Tokens.HEX.ForestGreenBright)
	fill.BorderSizePixel = 0
	fill.ZIndex = 4
	fill.Parent = bar
	local fc = Instance.new("UICorner")
	fc.CornerRadius = UDim.new(0, Tokens.RADIUS.Badge)
	fc.Parent = fill

	local lbl = Instance.new("TextLabel")
	lbl.Name = "Label"
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.SourceSansBold
	lbl.TextSize = Tokens.TEXT_SIZE.Badge
	lbl.TextColor3 = Theme.Color(Tokens.HEX.TextLight)
	lbl.Text = opts.labelText or ""
	lbl.ZIndex = 5
	lbl.Parent = bar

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

-- Rarity-framed Collection/Building/Unit Card (distinct color + shape cue + Stage crest)
function Components.CreateRarityCard(opts: {
	name: string?,
	title: string,
	subtitle: string?,
	rarity: string?,
	stage: number?,
	iconAssetId: string?,
	size: UDim2,
	locked: boolean?,
	selected: boolean?,
	onClick: (() -> ())?,
	parent: Instance,
}): Frame
	local rSpec = Tokens.RARITIES[opts.rarity or "Common"] or Tokens.RARITIES.Common
	local card = Instance.new("Frame")
	card.Name = opts.name or "RarityCard"
	card.Size = opts.size
	card.BackgroundColor3 = Theme.Color(if opts.locked then Tokens.HEX.ForgedIron else Tokens.HEX.WalnutMid)
	card.BorderSizePixel = 0
	card.ZIndex = 4
	card.Parent = opts.parent

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, Tokens.RADIUS.Card)
	c.Parent = card

	local st = Instance.new("UIStroke")
	st.Color = Theme.Color(if opts.selected then Tokens.HEX.AgedGoldBright else rSpec.hex)
	st.Thickness = if opts.selected then Tokens.STROKE.Heavy else Tokens.STROKE.Standard
	st.Parent = card

	applyNineSliceOverlay(card, rSpec.frameAssetId, 4)

	-- R21.2: Non-stretching centered crest overlay (e.g. Legendary gold crown separated from 9-Slice frame)
	if rSpec.crestAssetId then
		local function mountCrestFallback()
			if card.Parent == nil or card:FindFirstChild("RarityCrestFallback") then
				return
			end
			local pip = Instance.new("Frame")
			pip.Name = "RarityCrestFallback"
			pip.Size = UDim2.fromOffset(36, 5)
			pip.AnchorPoint = Vector2.new(0.5, 0.5)
			pip.Position = UDim2.new(0.5, 0, 0, 0)
			pip.BackgroundColor3 = Theme.Color(rSpec.hex)
			pip.BorderSizePixel = 0
			pip.Active = false
			pip.ZIndex = 6
			pip.Parent = card
			local pc = Instance.new("UICorner")
			pc.CornerRadius = UDim.new(0, 3)
			pc.Parent = pip
		end

		local crestProps = AssetRegistry.GetImageProps(rSpec.crestAssetId)
		if crestProps.hasUploadedAsset then
			local crest = Instance.new("ImageLabel")
			crest.Name = "RarityCrest_" .. rSpec.crestAssetId
			crest.Size = UDim2.fromOffset(64, 32)
			crest.AnchorPoint = Vector2.new(0.5, 0.78)
			crest.Position = UDim2.new(0.5, 0, 0, 4)
			crest.BackgroundTransparency = 1
			crest.Image = crestProps.image
			crest.ScaleType = Enum.ScaleType.Fit
			crest.Active = false
			crest.ZIndex = 6
			crest.Parent = card
			AssetRegistry.WatchImageLoad(crest, rSpec.crestAssetId, mountCrestFallback)
		else
			mountCrestFallback()
		end
	end

	-- Non-color rarity crest pill at top-left
	local rBadge = Instance.new("TextLabel")
	rBadge.Size = UDim2.new(0.65, 0, 0, 16)
	rBadge.Position = UDim2.fromOffset(6, 4)
	rBadge.BackgroundColor3 = Theme.Color(rSpec.accentHex)
	rBadge.Font = Enum.Font.SourceSansBold
	rBadge.TextSize = 10
	rBadge.TextColor3 = Theme.Color(Tokens.HEX.TextLight)
	rBadge.Text = rSpec.label
	rBadge.ZIndex = 5
	rBadge.Parent = card
	local rbc = Instance.new("UICorner")
	rbc.CornerRadius = UDim.new(0, 3)
	rbc.Parent = rBadge

	if opts.stage and Tokens.STAGES[opts.stage] then
		local sSpec = Tokens.STAGES[opts.stage]
		local sBadge = Instance.new("TextLabel")
		sBadge.Size = UDim2.fromOffset(42, 16)
		sBadge.Position = UDim2.new(1, -48, 0, 4)
		sBadge.BackgroundColor3 = Theme.Color(Tokens.HEX.WalnutDark)
		sBadge.Font = Enum.Font.SourceSansBold
		sBadge.TextSize = 10
		sBadge.TextColor3 = Theme.Color(sSpec.hex)
		sBadge.Text = sSpec.label
		sBadge.ZIndex = 5
		sBadge.Parent = card
		local sbc = Instance.new("UICorner")
		sbc.CornerRadius = UDim.new(0, 3)
		sbc.Parent = sBadge
	end

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Size = UDim2.new(1, -12, 0, 22)
	titleLbl.Position = UDim2.fromOffset(6, 26)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Font = Enum.Font.SourceSansBold
	titleLbl.TextSize = Tokens.TEXT_SIZE.CardTitle
	titleLbl.TextColor3 = Theme.Color(if opts.locked then Tokens.HEX.TextMuted else Tokens.HEX.TextLight)
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
	titleLbl.Text = opts.title
	titleLbl.ZIndex = 5
	titleLbl.Parent = card

	if opts.subtitle then
		local subLbl = Instance.new("TextLabel")
		subLbl.Size = UDim2.new(1, -12, 0, 34)
		subLbl.Position = UDim2.fromOffset(6, 48)
		subLbl.BackgroundTransparency = 1
		subLbl.Font = Enum.Font.SourceSansSemibold
		subLbl.TextSize = Tokens.TEXT_SIZE.Caption
		subLbl.TextColor3 = Theme.Color(Tokens.HEX.TextMuted)
		subLbl.TextXAlignment = Enum.TextXAlignment.Left
		subLbl.TextYAlignment = Enum.TextYAlignment.Top
		subLbl.TextWrapped = true
		subLbl.Text = opts.subtitle
		subLbl.ZIndex = 5
		subLbl.Parent = card
	end

	if opts.onClick then
		local hit = Instance.new("TextButton")
		hit.Name = "HitArea"
		hit.Size = UDim2.fromScale(1, 1)
		hit.BackgroundTransparency = 1
		hit.Text = ""
		hit.ZIndex = 6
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
	sf.ScrollBarImageColor3 = Theme.Color(Tokens.HEX.AgedGold)
	sf.AutomaticCanvasSize = Enum.AutomaticSize.Y
	sf.CanvasSize = UDim2.fromOffset(0, 0)
	sf.ZIndex = 4
	sf.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, Tokens.SPACE.SM)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = sf

	return sf
end

-- Responsive Card Grid container with UIGridLayout + AutomaticCanvasSize (R21.2)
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
	sf.ScrollBarImageColor3 = Theme.Color(Tokens.HEX.AgedGold)
	sf.AutomaticCanvasSize = Enum.AutomaticSize.Y
	sf.CanvasSize = UDim2.fromOffset(0, 0)
	sf.ZIndex = 4
	sf.Parent = parent

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.PaddingLeft = UDim.new(0, 2)
	pad.PaddingRight = UDim.new(0, 8)
	pad.Parent = sf

	local grid = Instance.new("UIGridLayout")
	grid.CellSize = cellSize
	grid.CellPadding = cellPadding or UDim2.fromOffset(8, 10)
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
		toast.Size = UDim2.new(1, 0, 0, 38)
		toast.BackgroundColor3 = Theme.Color(Tokens.HEX.WalnutDark)
		toast.Active = false
		toast.Parent = holder
		local tc = Instance.new("UICorner")
		tc.CornerRadius = UDim.new(0, 6)
		tc.Parent = toast
		local ts = Instance.new("UIStroke")
		ts.Color = Theme.Color(accent)
		ts.Thickness = 2
		ts.Parent = toast
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -16, 1, 0)
		lbl.Position = UDim2.fromOffset(8, 0)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.SourceSansSemibold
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

	local panel, body = Components.CreatePanel({
		name = "ActiveModal",
		material = "WalnutMain",
		size = UDim2.fromOffset(460, 260),
		title = opts.title,
		closable = true,
		onClose = function()
			cleanup()
			opts.onCancel()
		end,
		parent = modalLayer,
	})
	panel.GroupTransparency = 1
	TweenService:Create(panel, TweenInfo.new(Tokens.ANIM.PanelOpen, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out), {
		GroupTransparency = 0,
	}):Play()

	local txt = Instance.new("TextLabel")
	txt.Size = UDim2.new(1, -8, 1, -54)
	txt.Position = UDim2.fromOffset(4, 4)
	txt.BackgroundTransparency = 1
	txt.Font = Enum.Font.SourceSansSemibold
	txt.TextSize = Tokens.TEXT_SIZE.Body
	txt.TextColor3 = Theme.Color(Tokens.HEX.TextLight)
	txt.TextWrapped = true
	txt.TextXAlignment = Enum.TextXAlignment.Left
	txt.TextYAlignment = Enum.TextYAlignment.Top
	txt.Text = opts.bodyText
	txt.ZIndex = 4
	txt.Parent = body

	Components.CreateButton({
		text = "İptal",
		variant = "Secondary",
		size = UDim2.fromOffset(120, 34),
		position = UDim2.new(0, 4, 1, -38),
		onClick = function()
			cleanup()
			opts.onCancel()
		end,
		parent = body,
	})
	Components.CreateButton({
		text = opts.confirmLabel,
		variant = opts.confirmVariant or "Confirm",
		size = UDim2.fromOffset(160, 34),
		position = UDim2.new(1, -164, 1, -38),
		onClick = function()
			cleanup()
			opts.onConfirm()
		end,
		parent = body,
	})

	return cleanup
end

return Components
