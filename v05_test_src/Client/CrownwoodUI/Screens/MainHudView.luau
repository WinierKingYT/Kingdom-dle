--!strict
-- MainHudView.luau
-- R21 (§18–§19): Crownwood Persistent HUD, 6-Resource Bar (with cap, rate, fill, lock, overflow,
-- Food-0 speed penalty alert), Left Objectives/Queues rail, Right World Events/Raid/Minimap rail,
-- Bottom 5 Approved Main Tabs (Köy, İnşa, Ordu, Gelişim, Koleksiyon), and Contextual Dock.

local CrownwoodUI = script.Parent.Parent
local Tokens = require(CrownwoodUI:WaitForChild("DesignTokens"))
local Theme = require(CrownwoodUI:WaitForChild("Theme"))
local AssetRegistry = require(CrownwoodUI:WaitForChild("AssetRegistry"))
local Components = require(CrownwoodUI:WaitForChild("Components"))

local MainHudView = {}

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

	-- 1. TOP RESOURCE & STATUS BAR (§18–§19)
	local topBar = Instance.new("Frame")
	topBar.Name = "CrownwoodTopBar"
	topBar.Size = UDim2.new(1, -24, 0, 58)
	topBar.Position = UDim2.fromOffset(12, 8)
	topBar.BackgroundColor3 = Theme.Color(Tokens.HEX.WalnutDark)
	topBar.BorderSizePixel = 0
	topBar.Parent = persistent
	local tbc = Instance.new("UICorner")
	tbc.CornerRadius = UDim.new(0, Tokens.RADIUS.Panel)
	tbc.Parent = topBar
	local tbs = Instance.new("UIStroke")
	tbs.Color = Theme.Color(Tokens.HEX.AgedGold)
	tbs.Thickness = Tokens.STROKE.Standard
	tbs.Parent = topBar

	-- Kingdom badge (Keep Lv, Merge, GS)
	local kingdomInfo = Instance.new("TextLabel")
	kingdomInfo.Name = "KingdomSummary"
	kingdomInfo.Size = UDim2.fromOffset(230, 44)
	kingdomInfo.Position = UDim2.fromOffset(10, 7)
	kingdomInfo.BackgroundColor3 = Theme.Color(Tokens.HEX.RoyalBlue)
	kingdomInfo.Font = Enum.Font.Merriweather
	kingdomInfo.TextSize = 13
	kingdomInfo.TextColor3 = Theme.Color(Tokens.HEX.TextLight)
	kingdomInfo.Text = "Kale Lv.1 | M0 | GS: 0"
	kingdomInfo.Parent = topBar
	local kic = Instance.new("UICorner")
	kic.CornerRadius = UDim.new(0, 6)
	kic.Parent = kingdomInfo

	-- 6 Resource displays (Wood, Stone, Food, Gold, Iron, Shard)
	local resWidgets: { [string]: { valueLbl: TextLabel, subLbl: TextLabel, setFill: (number, string?) -> (), frame: Frame } } = {}
	local resStrip = Instance.new("Frame")
	resStrip.Name = "ResourceStrip"
	resStrip.Size = UDim2.new(1, -470, 0, 46)
	resStrip.Position = UDim2.fromOffset(248, 6)
	resStrip.BackgroundTransparency = 1
	resStrip.Parent = topBar
	local rLayout = Instance.new("UIListLayout")
	rLayout.FillDirection = Enum.FillDirection.Horizontal
	rLayout.Padding = UDim.new(0, 6)
	rLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rLayout.Parent = resStrip

	for _, rDef in ipairs(Tokens.RESOURCES) do
		local cell = Instance.new("Frame")
		cell.Name = "Res_" .. rDef.id
		cell.Size = UDim2.fromOffset(128, 44)
		cell.BackgroundColor3 = Theme.Color(Tokens.HEX.WalnutMid)
		cell.BorderSizePixel = 0
		cell.Parent = resStrip
		local cc = Instance.new("UICorner")
		cc.CornerRadius = UDim.new(0, 6)
		cc.Parent = cell
		local cs = Instance.new("UIStroke")
		cs.Color = Theme.Color(rDef.hex)
		cs.Thickness = 1.5
		cs.Parent = cell

		local ip = AssetRegistry.GetImageProps(rDef.iconAssetId)
		if ip.hasUploadedAsset then
			local ic = Instance.new("ImageLabel")
			ic.Size = UDim2.fromOffset(24, 24)
			ic.Position = UDim2.fromOffset(4, 4)
			ic.BackgroundTransparency = 1
			ic.Image = ip.image
			ic.ScaleType = Enum.ScaleType.Fit
			ic.Active = false
			ic.Parent = cell
			AssetRegistry.WatchImageLoad(ic, rDef.iconAssetId)
		end

		local valLbl = Instance.new("TextLabel")
		valLbl.Size = UDim2.new(1, -34, 0, 18)
		valLbl.Position = UDim2.fromOffset(30, 2)
		valLbl.BackgroundTransparency = 1
		valLbl.Font = Enum.Font.SourceSansBold
		valLbl.TextSize = 13
		valLbl.TextColor3 = Theme.Color(Tokens.HEX.TextLight)
		valLbl.TextXAlignment = Enum.TextXAlignment.Left
		valLbl.Text = rDef.label .. ": 0"
		valLbl.Parent = cell

		local subLbl = Instance.new("TextLabel")
		subLbl.Size = UDim2.new(1, -34, 0, 12)
		subLbl.Position = UDim2.fromOffset(30, 19)
		subLbl.BackgroundTransparency = 1
		subLbl.Font = Enum.Font.SourceSansSemibold
		subLbl.TextSize = 10
		subLbl.TextColor3 = Theme.Color(Tokens.HEX.TextMuted)
		subLbl.TextXAlignment = Enum.TextXAlignment.Left
		subLbl.Text = "+0/dk"
		subLbl.Parent = cell

		local _, setFill = Components.CreateProgressBar({
			size = UDim2.new(1, -10, 0, 6),
			position = UDim2.new(0, 5, 1, -9),
			fillHex = rDef.hex,
			parent = cell,
		})

		resWidgets[rDef.id] = { valueLbl = valLbl, subLbl = subLbl, setFill = setFill, frame = cell }
	end

	-- Quick right buttons on TopBar: Pending Chest, Market/Wheel, World Map, Settings
	local quickStrip = Instance.new("Frame")
	quickStrip.Size = UDim2.fromOffset(214, 42)
	quickStrip.Position = UDim2.new(1, -222, 0, 8)
	quickStrip.BackgroundTransparency = 1
	quickStrip.Parent = topBar
	local qLayout = Instance.new("UIListLayout")
	qLayout.FillDirection = Enum.FillDirection.Horizontal
	qLayout.Padding = UDim.new(0, 4)
	qLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	qLayout.Parent = quickStrip

	local pendingBtn = Components.CreateButton({
		text = "Ödül (0)",
		variant = "Primary",
		size = UDim2.fromOffset(66, 36),
		onClick = function() callbacks.onToggleWindow("Market", "Pending") end,
		parent = quickStrip,
	})
	Components.CreateButton({
		text = "Harita",
		variant = "Tab",
		size = UDim2.fromOffset(58, 36),
		onClick = function() callbacks.onToggleWindow("WorldMap", nil) end,
		parent = quickStrip,
	})
	Components.CreateButton({
		text = "Pazar",
		variant = "Secondary",
		size = UDim2.fromOffset(52, 36),
		onClick = function() callbacks.onToggleWindow("Market", "Market") end,
		parent = quickStrip,
	})
	Components.CreateButton({
		text = "⚙",
		variant = "Secondary",
		size = UDim2.fromOffset(30, 36),
		onClick = function() callbacks.onToggleWindow("Settings", nil) end,
		parent = quickStrip,
	})

	-- Food-0 penalty banner (hidden unless food == 0)
	local foodWarn = Instance.new("TextLabel")
	foodWarn.Name = "FoodPenaltyBanner"
	foodWarn.Size = UDim2.fromOffset(340, 24)
	foodWarn.Position = UDim2.new(0.5, -170, 0, 70)
	foodWarn.BackgroundColor3 = Theme.Color(Tokens.HEX.Danger)
	foodWarn.Font = Enum.Font.SourceSansBold
	foodWarn.TextSize = 12
	foodWarn.TextColor3 = Theme.Color(Tokens.HEX.TextLight)
	foodWarn.Text = "UYARI: Gıda 0 — İşçiler %25 yavaş (Gıda üretimi etkilenmez)"
	foodWarn.Visible = false
	foodWarn.Parent = persistent
	local fwc = Instance.new("UICorner")
	fwc.CornerRadius = UDim.new(0, 4)
	fwc.Parent = foodWarn

	-- 2. LEFT RAIL: Next Objective, Active Construction & Training Queues (§18)
	local _, leftBody = Components.CreatePanel({
		name = "LeftQueueRail",
		material = "ForgedIron",
		size = UDim2.fromOffset(230, 220),
		position = UDim2.fromOffset(12, 82),
		anchorPoint = Vector2.new(0, 0),
		title = "Görev & Kuyruklar",
		parent = persistent,
	})
	local leftInfo = Instance.new("TextLabel")
	leftInfo.Size = UDim2.fromScale(1, 1)
	leftInfo.BackgroundTransparency = 1
	leftInfo.Font = Enum.Font.SourceSansSemibold
	leftInfo.TextSize = 12
	leftInfo.TextColor3 = Theme.Color(Tokens.HEX.TextLight)
	leftInfo.TextXAlignment = Enum.TextXAlignment.Left
	leftInfo.TextYAlignment = Enum.TextYAlignment.Top
	leftInfo.TextWrapped = true
	leftInfo.Text = "Sıradaki Hedef: Kale yükselt\nİnşaat: 0 aktif\nEğitim: 0 aktif"
	leftInfo.Parent = leftBody

	-- 3. RIGHT RAIL: World Events, Raid Warning & Quick Arena/Dungeon (§18)
	local _, rightBody = Components.CreatePanel({
		name = "RightEventsRail",
		material = "ForgedIron",
		size = UDim2.fromOffset(236, 220),
		position = UDim2.new(1, -12, 0, 82),
		anchorPoint = Vector2.new(1, 0),
		title = "Dünya & Olaylar",
		parent = persistent,
	})
	local rightInfo = Instance.new("TextLabel")
	rightInfo.Size = UDim2.new(1, 0, 0, 118)
	rightInfo.BackgroundTransparency = 1
	rightInfo.Font = Enum.Font.SourceSansSemibold
	rightInfo.TextSize = 12
	rightInfo.TextColor3 = Theme.Color(Tokens.HEX.TextLight)
	rightInfo.TextXAlignment = Enum.TextXAlignment.Left
	rightInfo.TextYAlignment = Enum.TextYAlignment.Top
	rightInfo.TextWrapped = true
	rightInfo.Text = "Boss: Bekleniyor\nKadim Hisar: Barış\nRaid: Tehdit Yok"
	rightInfo.Parent = rightBody

	Components.CreateButton({
		text = "Zindan",
		variant = "Secondary",
		size = UDim2.fromOffset(102, 30),
		position = UDim2.new(0, 0, 1, -32),
		onClick = function() callbacks.onToggleWindow("WorldMap", "Dungeon") end,
		parent = rightBody,
	})
	Components.CreateButton({
		text = "Arena",
		variant = "Tab",
		size = UDim2.fromOffset(102, 30),
		position = UDim2.new(1, -102, 1, -32),
		onClick = function() callbacks.onToggleWindow("Meta", "Arena") end,
		parent = rightBody,
	})

	-- 4. BOTTOM 5 APPROVED MAIN TABS (§18: Köy, İnşa, Ordu, Gelişim, Koleksiyon)
	local navBar = Instance.new("Frame")
	navBar.Name = "BottomNavBar"
	navBar.Size = UDim2.fromOffset(580, 56)
	navBar.Position = UDim2.new(0.5, 0, 1, -12)
	navBar.AnchorPoint = Vector2.new(0.5, 1)
	navBar.BackgroundColor3 = Theme.Color(Tokens.HEX.WalnutDark)
	navBar.BorderSizePixel = 0
	navBar.Parent = nav
	local nbc = Instance.new("UICorner")
	nbc.CornerRadius = UDim.new(0, Tokens.RADIUS.Panel)
	nbc.Parent = navBar
	local nbs = Instance.new("UIStroke")
	nbs.Color = Theme.Color(Tokens.HEX.AgedGold)
	nbs.Thickness = Tokens.STROKE.Standard
	nbs.Parent = navBar

	local navLayout = Instance.new("UIListLayout")
	navLayout.FillDirection = Enum.FillDirection.Horizontal
	navLayout.Padding = UDim.new(0, 8)
	navLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	navLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	navLayout.Parent = navBar

	local tabButtons: { [string]: TextButton } = {}
	for _, tabDef in ipairs(Tokens.MAIN_TABS) do
		local tb = Components.CreateButton({
			name = "Tab_" .. tabDef.id,
			text = tabDef.label,
			variant = "Tab",
			iconAssetId = tabDef.iconAssetId,
			size = UDim2.fromOffset(106, 40),
			onClick = function()
				callbacks.onToggleWindow(tabDef.id, nil)
			end,
			parent = navBar,
		})
		tabButtons[tabDef.id] = tb
	end

	-- 5. CONTEXTUAL SELECTION DOCK (§18)
	local ctxPanel, ctxBody = Components.CreatePanel({
		name = "ContextualDock",
		material = "ParchmentInner",
		size = UDim2.fromOffset(300, 108),
		position = UDim2.new(0.5, 0, 1, -76),
		anchorPoint = Vector2.new(0.5, 1),
		parent = contextual,
	})
	ctxPanel.Visible = false
	local ctxLbl = Instance.new("TextLabel")
	ctxLbl.Size = UDim2.new(1, -8, 0, 48)
	ctxLbl.BackgroundTransparency = 1
	ctxLbl.Font = Enum.Font.SourceSansBold
	ctxLbl.TextSize = 13
	ctxLbl.TextColor3 = Theme.Color(Tokens.HEX.TextDark)
	ctxLbl.TextWrapped = true
	ctxLbl.TextXAlignment = Enum.TextXAlignment.Left
	ctxLbl.Text = ""
	ctxLbl.Parent = ctxBody

	local view = {}

	function view.Update(snap: { [string]: any })
		local keepLv = tonumber(snap.keepLevel) or 1
		local mergeCount = tonumber(snap.mergeCount) or 0
		local totalGs = if type(snap.king) == "table" then (tonumber(snap.king.totalGearScore) or 0) else 0
		kingdomInfo.Text = string.format("Kale Lv.%d | M%d | GS: %s", keepLv, mergeCount, Theme.FormatNumber(totalGs))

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
				w.valueLbl.Text = if locked then (rDef.label .. ": Kilitli") else string.format("%s/%s", Theme.FormatNumber(val), Theme.FormatNumber(cap))
				w.subLbl.Text = if locked then "Merge 1 gerekir" elseif ratio >= 0.99 then "DEPO DOLU" else Theme.FormatRatePerMin(rates[rDef.id] or 0)
				w.setFill(if locked then 0 else ratio, nil)
			end
		end

		local foodBal = tonumber(res.Food) or 0
		foodWarn.Visible = (foodBal <= 0)
		pendingBtn.Text = string.format("Ödül (%d)", tonumber(snap.pendingRewardCount) or 0)

		-- Left rail
		local cons = snap.construction or {}
		local activeJobs = if type(cons.activeJobs) == "table" then #cons.activeJobs else 0
		local vill = snap.village or {}
		local trainingCount = tonumber(vill.activeTrainingCount) or 0
		local nextGoal = if type(snap.progression) == "table" and snap.progression.nextGoalText then tostring(snap.progression.nextGoalText) else ("Kale Lv." .. tostring(keepLv + 1))
		leftInfo.Text = string.format(
			"Hedef: %s\nAlan: %dx%d\nAktif İnşaat: %d\nAktif Eğitim: %d\nRevizyon: #%d",
			nextGoal,
			tonumber(snap.plotSize) or 12,
			tonumber(snap.plotSize) or 12,
			activeJobs,
			trainingCount,
			tonumber(snap.saveRevision) or 0
		)

		-- Right rail
		local def = snap.defense or {}
		local we = snap.worldEvents or {}
		local raidText = if def.activeRaidState then tostring(def.activeRaidState) else "Tehdit Yok"
		local bossText = if we.bossActive then ("Aktif (" .. tostring(we.bossHp or 0) .. " HP)") else "Bekleniyor"
		local citText = if we.citadelOwnerUserId then ("Sahip #" .. tostring(we.citadelOwnerUserId)) else "Tarafsız"
		rightInfo.Text = string.format(
			"Dünya Bossu: %s\nKadim Hisar: %s\nRaid: %s\nKral Bölgesi: %s",
			bossText,
			citText,
			raidText,
			tostring(snap.kingChunkId or "c_0_0")
		)

		-- Highlight active tab
		local active = controller.state.openWindow
		for id, btn in pairs(tabButtons) do
			btn.BackgroundColor3 = Theme.Color(if active == id then Tokens.HEX.AgedGold else Tokens.HEX.RoyalBlue)
			btn.TextColor3 = Theme.Color(if active == id then Tokens.HEX.TextDark else Tokens.HEX.TextLight)
		end

		-- Contextual selection dock
		local ctx = controller.state.contextualTarget
		ctxPanel.Visible = (ctx ~= nil)
		if ctx then
			ctxLbl.Text = string.format("Seçili: %s (%s)", tostring(ctx.kind), tostring(ctx.id))
		end
	end

	return view
end

return MainHudView
