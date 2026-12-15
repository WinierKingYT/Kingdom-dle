--!strict
-- VillageAndBuildScreens.luau
-- R21.4 Golden Slice: Bright Warm Parchment Village Management & Icon-First Build Catalog
-- inside the 920x580 Crownwood window. Large painted PNG icons, scannable cost pills, zero prose walls.

local CrownwoodUI = script.Parent.Parent
local Tokens = require(CrownwoodUI:WaitForChild("DesignTokens"))
local Theme = require(CrownwoodUI:WaitForChild("Theme"))
local Components = require(CrownwoodUI:WaitForChild("Components"))
local LayeredSurface = require(CrownwoodUI:WaitForChild("LayeredSurface"))

local VillageAndBuildScreens = {}

local BUILD_CATEGORIES = {
	{ key = "Production", label = "Üretim", items = {
		{ id = "Farm", name = "Çiftlik", desc = "Sürekli gıda üretimi", effect = "+12 Gıda/dk", costs = { { resKey = "Wood", val = 50, icon = "res_wood", amt = "50" }, { resKey = "Stone", val = 30, icon = "res_stone", amt = "30" } }, duration = "20sn", icon = "bldg_farm" },
		{ id = "LumberYard", name = "Oduncu", desc = "Odun toplama slotu", effect = "+10 Odun/dk", costs = { { resKey = "Wood", val = 40, icon = "res_wood", amt = "40" }, { resKey = "Stone", val = 40, icon = "res_stone", amt = "40" } }, duration = "20sn", icon = "bldg_lumber_yard" },
		{ id = "Quarry", name = "Taş Ocağı", desc = "Taş toplama slotu", effect = "+8 Taş/dk", costs = { { resKey = "Wood", val = 60, icon = "res_wood", amt = "60" }, { resKey = "Stone", val = 30, icon = "res_stone", amt = "30" } }, duration = "25sn", icon = "bldg_quarry" },
		{ id = "IronMine", name = "Demir Madeni", desc = "Doğrudan Demir (M1)", effect = "+4 Demir/dk", costs = { { resKey = "Wood", val = 100, icon = "res_wood", amt = "100" }, { resKey = "Stone", val = 100, icon = "res_stone", amt = "100" }, { resKey = "Gold", val = 50, icon = "res_gold", amt = "50" } }, duration = "40sn", minMerge = 1, icon = "bldg_iron_mine" },
	} },
	{ key = "Population", label = "Nüfus", items = {
		{ id = "House", name = "Ev", desc = "+İşçi kapasitesi", effect = "+2 İşçi", costs = { { resKey = "Wood", val = 60, icon = "res_wood", amt = "60" }, { resKey = "Stone", val = 40, icon = "res_stone", amt = "40" } }, duration = "20sn", icon = "bldg_house" },
	} },
	{ key = "Storage", label = "Depolama", items = {
		{ id = "WoodStorage", name = "Odun Deposu", desc = "+Odun tavanı", effect = "+400 Odun", costs = { { resKey = "Wood", val = 80, icon = "res_wood", amt = "80" }, { resKey = "Stone", val = 60, icon = "res_stone", amt = "60" }, { resKey = "Gold", val = 40, icon = "res_gold", amt = "40" } }, duration = "25sn", icon = "bldg_storage" },
		{ id = "StoneStorage", name = "Taş Deposu", desc = "+Taş tavanı", effect = "+400 Taş", costs = { { resKey = "Wood", val = 80, icon = "res_wood", amt = "80" }, { resKey = "Stone", val = 60, icon = "res_stone", amt = "60" }, { resKey = "Gold", val = 40, icon = "res_gold", amt = "40" } }, duration = "25sn", icon = "bldg_storage" },
		{ id = "FoodStorage", name = "Gıda Ambarı", desc = "+Gıda tavanı", effect = "+400 Gıda", costs = { { resKey = "Wood", val = 80, icon = "res_wood", amt = "80" }, { resKey = "Stone", val = 60, icon = "res_stone", amt = "60" }, { resKey = "Gold", val = 40, icon = "res_gold", amt = "40" } }, duration = "25sn", icon = "bldg_storage" },
		{ id = "GoldVault", name = "Hazine", desc = "+Altın tavanı", effect = "+1.5K Altın", costs = { { resKey = "Wood", val = 80, icon = "res_wood", amt = "80" }, { resKey = "Stone", val = 60, icon = "res_stone", amt = "60" }, { resKey = "Gold", val = 40, icon = "res_gold", amt = "40" } }, duration = "30sn", icon = "bldg_storage" },
		{ id = "IronVault", name = "Demir Deposu", desc = "+Demir tavanı (M1)", effect = "+250 Demir", costs = { { resKey = "Wood", val = 80, icon = "res_wood", amt = "80" }, { resKey = "Stone", val = 60, icon = "res_stone", amt = "60" }, { resKey = "Gold", val = 40, icon = "res_gold", amt = "40" } }, duration = "30sn", minMerge = 1, icon = "bldg_storage" },
	} },
	{ key = "Military", label = "Askeri", items = {
		{ id = "Barracks", name = "Kışla", desc = "Piyade eğitimi", effect = "Piyade", costs = { { resKey = "Wood", val = 90, icon = "res_wood", amt = "90" }, { resKey = "Stone", val = 70, icon = "res_stone", amt = "70" }, { resKey = "Gold", val = 30, icon = "res_gold", amt = "30" } }, duration = "30sn", icon = "bldg_barracks" },
		{ id = "Stable", name = "Ahır", desc = "Süvari eğitimi (M1)", effect = "Süvari", costs = { { resKey = "Wood", val = 120, icon = "res_wood", amt = "120" }, { resKey = "Stone", val = 90, icon = "res_stone", amt = "90" }, { resKey = "Gold", val = 60, icon = "res_gold", amt = "60" } }, duration = "40sn", minMerge = 1, icon = "bldg_stable" },
		{ id = "ArcheryRange", name = "Okçu Atölyesi", desc = "Okçu eğitimi (M2)", effect = "Okçu", costs = { { resKey = "Wood", val = 140, icon = "res_wood", amt = "140" }, { resKey = "Stone", val = 100, icon = "res_stone", amt = "100" }, { resKey = "Gold", val = 80, icon = "res_gold", amt = "80" } }, duration = "45sn", minMerge = 2, icon = "bldg_archery_range" },
		{ id = "MageAcademy", name = "Büyü Akademisi", desc = "Büyücü eğitimi (M3)", effect = "Büyücü", costs = { { resKey = "Wood", val = 180, icon = "res_wood", amt = "180" }, { resKey = "Stone", val = 140, icon = "res_stone", amt = "140" }, { resKey = "Iron", val = 25, icon = "res_iron", amt = "25" } }, duration = "55sn", minMerge = 3, icon = "bldg_mage_academy" },
	} },
	{ key = "Defense", label = "Savunma", items = {
		{ id = "ArcherTower", name = "Okçu Kulesi", desc = "Menzilli savunma", effect = "Menzilli", costs = { { resKey = "Wood", val = 100, icon = "res_wood", amt = "100" }, { resKey = "Stone", val = 80, icon = "res_stone", amt = "80" }, { resKey = "Gold", val = 40, icon = "res_gold", amt = "40" } }, duration = "35sn", icon = "bldg_archer_tower" },
		{ id = "MageTower", name = "Büyü Kulesi", desc = "AoE kule (M3)", effect = "Alan Hasarı", costs = { { resKey = "Wood", val = 120, icon = "res_wood", amt = "120" }, { resKey = "Stone", val = 100, icon = "res_stone", amt = "100" }, { resKey = "Iron", val = 15, icon = "res_iron", amt = "15" } }, duration = "45sn", minMerge = 3, icon = "bldg_mage_tower" },
	} },
	{ key = "Special", label = "Özel", items = {
		{ id = "AutoSawmill", name = "Özel Kereste", desc = "İşçisiz Odun (Plan)", effect = "Oto Odun", costs = { { resKey = "Wood", val = 120, icon = "res_wood", amt = "120" }, { resKey = "Stone", val = 80, icon = "res_stone", amt = "80" } }, duration = "30sn", icon = "bldg_lumber_yard" },
		{ id = "AutoQuarry", name = "Özel Taş Değirmeni", desc = "İşçisiz Taş (Plan)", effect = "Oto Taş", costs = { { resKey = "Wood", val = 100, icon = "res_wood", amt = "100" }, { resKey = "Stone", val = 120, icon = "res_stone", amt = "120" } }, duration = "35sn", icon = "bldg_quarry" },
	} },
}

local WORKER_TASKS = {
	{ id = "GatherFood", label = "Gıda Üretimi", resource = "Food", resLabel = "Gıda", icon = "res_food", hex = "#E8B738" },
	{ id = "GatherWood", label = "Odun Toplama", resource = "Wood", resLabel = "Odun", icon = "res_wood", hex = "#C27E3E" },
	{ id = "GatherStone", label = "Taş Toplama", resource = "Stone", resLabel = "Taş", icon = "res_stone", hex = "#8B98A6" },
	{ id = "GatherIron", label = "Demir Toplama", resource = "Iron", resLabel = "Demir", icon = "res_iron", hex = "#6F96BD" },
}

local function makeKpiTile(parent: Instance, iconAssetId: string, title: string, value: string, sub: string, accentHex: string)
	local tile = Instance.new("Frame")
	tile.Size = UDim2.fromOffset(212, 84)
	tile.BackgroundColor3 = Theme.Color(Tokens.HEX.ParchmentCard)
	tile.BorderSizePixel = 0
	tile.ZIndex = 6
	tile.Parent = parent
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 12)
	c.Parent = tile
	local s = Instance.new("UIStroke")
	s.Color = Theme.Color(accentHex)
	s.Thickness = 2.5
	s.Parent = tile
	Components.AddInnerBevelAndShadow(tile, 12, 6)
	local kpiSurf = LayeredSurface.Attach(tile, { cornerRadius = 12, zBase = 6, topGloss = true })
	kpiSurf:SetTexture("tex_dot_grid", { colorHex = accentHex, transparency = 0.78, tileSize = 24 })
	kpiSurf:SetEffect("RadialGlow", { colorHex = accentHex, transparency = 0.76, position = UDim2.fromScale(0.2, 0.5) })
	kpiSurf:SetUnderlayIcon(iconAssetId, {
		colorHex = accentHex,
		transparency = 0.86,
		size = UDim2.fromOffset(68, 68),
		position = UDim2.fromScale(0.88, 0.54),
		rotation = -10,
	})

	local ped = Instance.new("Frame")
	ped.Size = UDim2.fromOffset(54, 54)
	ped.Position = UDim2.fromOffset(12, 15)
	ped.BackgroundColor3 = Theme.Color("#080D19")
	ped.BorderSizePixel = 0
	ped.ZIndex = 7
	ped.Parent = tile
	local pc = Instance.new("UICorner")
	pc.CornerRadius = UDim.new(0, 10)
	pc.Parent = ped
	local ps = Instance.new("UIStroke")
	ps.Color = Theme.Color(accentHex)
	ps.Thickness = 1.5
	ps.Parent = ped
	Components.CreateIconImage(ped, iconAssetId, UDim2.fromOffset(44, 44), UDim2.fromScale(0.5, 0.5), 8, Vector2.new(0.5, 0.5))

	local tLbl = Instance.new("TextLabel")
	tLbl.Size = UDim2.new(1, -80, 0, 16)
	tLbl.Position = UDim2.fromOffset(74, 8)
	tLbl.BackgroundTransparency = 1
	tLbl.FontFace = Components.GetFont("ExtraBold")
	tLbl.TextSize = 11
	tLbl.TextColor3 = Theme.Color(Tokens.HEX.TextDarkMuted)
	tLbl.TextXAlignment = Enum.TextXAlignment.Left
	tLbl.Text = title
	tLbl.ZIndex = 7
	tLbl.Parent = tile

	local vLbl = Instance.new("TextLabel")
	vLbl.Size = UDim2.new(1, -80, 0, 28)
	vLbl.Position = UDim2.fromOffset(74, 24)
	vLbl.BackgroundTransparency = 1
	vLbl.FontFace = Components.GetFont("ExtraBold")
	vLbl.TextSize = 22
	vLbl.TextColor3 = Theme.Color(Tokens.HEX.TextDark)
	vLbl.TextXAlignment = Enum.TextXAlignment.Left
	vLbl.Text = value
	vLbl.ZIndex = 7
	vLbl.Parent = tile

	local sLbl = Instance.new("TextLabel")
	sLbl.Size = UDim2.new(1, -80, 0, 18)
	sLbl.Position = UDim2.fromOffset(74, 54)
	sLbl.BackgroundTransparency = 1
	sLbl.FontFace = Components.GetFont("Bold")
	sLbl.TextSize = 12
	sLbl.TextColor3 = Theme.Color(Tokens.HEX.TextDarkMuted)
	sLbl.TextXAlignment = Enum.TextXAlignment.Left
	sLbl.TextTruncate = Enum.TextTruncate.AtEnd
	sLbl.Text = sub
	sLbl.ZIndex = 7
	sLbl.Parent = tile
end

function VillageAndBuildScreens.RenderVillage(
	body: Frame,
	snap: { [string]: any },
	callbacks: {
		onDispatch: (string, { [string]: any }) -> (),
		onConfirmModal: (string, string, string, () -> ()) -> (),
		onOpenSub: (string) -> (),
	}
)
	local keepLv = tonumber(snap.keepLevel) or 1
	local plotSize = tonumber(snap.plotSize) or 12
	local nextPlot = math.min(20, plotSize + 2)
	local vill = snap.village or {}
	local def = snap.defense or {}

	-- 4 Bright Icon-Backed KPI Tiles
	local kpiRow = Instance.new("Frame")
	kpiRow.Size = UDim2.new(1, 0, 0, 88)
	kpiRow.BackgroundTransparency = 1
	kpiRow.ZIndex = 5
	kpiRow.Parent = body
	local kl = Instance.new("UIListLayout")
	kl.FillDirection = Enum.FillDirection.Horizontal
	kl.Padding = UDim.new(0, 12)
	kl.Parent = kpiRow

	makeKpiTile(kpiRow, "bldg_keep", "KALE", "Lv." .. tostring(keepLv), "Merge M" .. tostring(tonumber(snap.mergeCount) or 0), Tokens.HEX.AgedGold)
	makeKpiTile(kpiRow, "bldg_external_camp", "KÖY ALANI", string.format("%dx%d", plotSize, plotSize), if plotSize >= 20 then "Maksimum" else string.format("Sonraki: %dx%d", nextPlot, nextPlot), Tokens.HEX.ForestGreen)
	makeKpiTile(kpiRow, "bldg_house", "BİNALAR", string.format("%d / %d", tonumber(vill.buildingCount) or 1, tonumber(vill.buildingCap) or 8), "Yerel grid korunur", Tokens.HEX.RoyalBlue)
	makeKpiTile(kpiRow, "bldg_wall_gate", "İŞÇİ & SUR", string.format("%d / %d", tonumber(vill.workerCount) or 2, tonumber(vill.workerCap) or 4), "Sur Lv." .. tostring(tonumber(def.wallLevel) or 0) .. " · " .. tostring(def.activeRaidState or "Güvenli"), Tokens.HEX.WalnutLight)

	-- 4 Chunky Tactile 3D Action Buttons
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 46)
	row.Position = UDim2.fromOffset(0, 100)
	row.BackgroundTransparency = 1
	row.ZIndex = 5
	row.Parent = body
	local rl = Instance.new("UIListLayout")
	rl.FillDirection = Enum.FillDirection.Horizontal
	rl.Padding = UDim.new(0, 12)
	rl.Parent = row

	Components.CreateButton({
		text = if plotSize >= 20 then "Maks Alan (20x20)" else string.format("Genişlet (%dx%d)", nextPlot, nextPlot),
		variant = if plotSize >= 20 then "Locked" else "Primary",
		iconAssetId = "bldg_external_camp",
		disabled = (plotSize >= 20),
		size = UDim2.fromOffset(214, 44),
		onClick = function() callbacks.onDispatch("ExpandPlot", {}) end,
		parent = row,
	})
	Components.CreateButton({
		text = "Kale Yükselt",
		variant = "Confirm",
		iconAssetId = "bldg_keep",
		size = UDim2.fromOffset(204, 44),
		onClick = function() callbacks.onDispatch("UpgradeKeep", {}) end,
		parent = row,
	})
	Components.CreateButton({
		text = "Kaynak Topla",
		variant = "Secondary",
		iconAssetId = "res_wood",
		size = UDim2.fromOffset(204, 44),
		onClick = function() callbacks.onDispatch("GatherResource", {}) end,
		parent = row,
	})
	Components.CreateButton({
		text = "Yıkım Onayı",
		variant = "Danger",
		size = UDim2.fromOffset(196, 44),
		onClick = function()
			callbacks.onConfirmModal(
				"Bina Yıkım Onayı",
				"Seçili bina yıkıldığında yapı kaldırılır ve kısmi iade uygulanır. Kalıcı bina kaybını onaylıyor musunuz?",
				"Yıkımı Onayla",
				function() end
			)
		end,
		parent = row,
	})

	-- Concise Section Header (NO long prose sentence!)
	local wTitle = Instance.new("TextLabel")
	wTitle.Size = UDim2.new(1, 0, 0, 26)
	wTitle.Position = UDim2.fromOffset(0, 160)
	wTitle.BackgroundTransparency = 1
	wTitle.FontFace = Components.GetFont("ExtraBold")
	wTitle.TextSize = 18
	wTitle.TextColor3 = Theme.Color(Tokens.HEX.TextDark)
	wTitle.TextXAlignment = Enum.TextXAlignment.Left
	wTitle.Text = "İşçi Görevleri"
	wTitle.ZIndex = 6
	wTitle.Parent = body

	-- 2x2 Obsidian Icon-Backed Worker Task Grid (sits cleanly above ConstructionFooterBar)
	local wGrid = Components.CreateGrid(body, UDim2.fromOffset(414, 94), UDim2.fromOffset(12, 12), UDim2.new(1, 0, 1, -264), UDim2.fromOffset(0, 188))
	for _, taskDef in ipairs(WORKER_TASKS) do
		local card = Instance.new("Frame")
		card.Name = "WorkerTask_" .. taskDef.id
		card.BackgroundColor3 = Theme.Color(Tokens.HEX.ParchmentCard)
		card.BorderSizePixel = 0
		card.ZIndex = 6
		card.Parent = wGrid
		local ic = Instance.new("UICorner")
		ic.CornerRadius = UDim.new(0, 12)
		ic.Parent = card
		local st = Instance.new("UIStroke")
		st.Color = Theme.Color(taskDef.hex)
		st.Thickness = 2.5
		st.Parent = card
		Components.AddInnerBevelAndShadow(card, 12, 6)
		local wSurf = LayeredSurface.Attach(card, { cornerRadius = 12, zBase = 6, topGloss = true })
		wSurf:SetTexture("tex_diagonal_stripe", { colorHex = taskDef.hex, transparency = 0.80, tileSize = 24 })
		wSurf:SetEffect("RadialGlow", { colorHex = taskDef.hex, transparency = 0.74, position = UDim2.fromScale(0.18, 0.5) })
		wSurf:SetUnderlayIcon(taskDef.icon, {
			colorHex = taskDef.hex,
			transparency = 0.88,
			size = UDim2.fromOffset(72, 72),
			position = UDim2.fromScale(0.62, 0.52),
			rotation = -8,
		})

		local ped = Instance.new("Frame")
		ped.Size = UDim2.fromOffset(64, 64)
		ped.Position = UDim2.fromOffset(14, 17)
		ped.BackgroundColor3 = Theme.Color("#080D19")
		ped.BorderSizePixel = 0
		ped.ZIndex = 7
		ped.Parent = card
		local pc = Instance.new("UICorner")
		pc.CornerRadius = UDim.new(0, 10)
		pc.Parent = ped
		local ps = Instance.new("UIStroke")
		ps.Color = Theme.Color(taskDef.hex)
		ps.Thickness = 2
		ps.Parent = ped
		Components.CreateIconImage(ped, taskDef.icon, UDim2.fromOffset(52, 52), UDim2.fromScale(0.5, 0.5), 8, Vector2.new(0.5, 0.5))

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -210, 0, 26)
		lbl.Position = UDim2.fromOffset(90, 18)
		lbl.BackgroundTransparency = 1
		lbl.FontFace = Components.GetFont("ExtraBold")
		lbl.TextSize = 17
		lbl.TextColor3 = Theme.Color(Tokens.HEX.TextDark)
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.Text = taskDef.label
		lbl.ZIndex = 7
		lbl.Parent = card

		local pillHolder = Instance.new("Frame")
		pillHolder.Size = UDim2.fromOffset(140, 26)
		pillHolder.Position = UDim2.fromOffset(90, 50)
		pillHolder.BackgroundTransparency = 1
		pillHolder.ZIndex = 7
		pillHolder.Parent = card
		Components.CreateIconPill({
			iconAssetId = taskDef.icon,
			text = taskDef.resLabel,
			parent = pillHolder,
		})

		-- Honest disabled [-] button + vivid green [+] AssignWorker button
		Components.CreateButton({
			name = "Unassign_" .. taskDef.id,
			text = "−",
			variant = "Locked",
			disabled = true,
			size = UDim2.fromOffset(44, 42),
			position = UDim2.new(1, -110, 0.5, -21),
			parent = card,
		})
		Components.CreateButton({
			name = "Assign_" .. taskDef.id,
			text = "+",
			variant = "Confirm",
			size = UDim2.fromOffset(50, 42),
			position = UDim2.new(1, -58, 0.5, -21),
			onClick = function()
				callbacks.onDispatch("AssignWorker", {
					template = { templateId = "tpl_" .. taskDef.id, taskType = "Gather", resource = taskDef.resource },
				})
			end,
			parent = card,
		})
	end

	Components.AnimateGridStagger(wGrid)
	-- Active Construction Queue & Slot Footer Bar (eliminates bottom dead space!)
	Components.CreateConstructionFooterBar(body, snap)
end

function VillageAndBuildScreens.RenderBuild(
	body: Frame,
	snap: { [string]: any },
	activeCatKey: string?,
	callbacks: {
		onSelectCategory: (string) -> (),
		onDispatch: (string, { [string]: any }) -> (),
	}
)
	local catKey = activeCatKey or "Production"
	local mergeCount = tonumber(snap.mergeCount) or 0

	local activeItems = BUILD_CATEGORIES[1].items
	local activeLabel = BUILD_CATEGORIES[1].label
	for _, cat in ipairs(BUILD_CATEGORIES) do
		if cat.key == catKey then
			activeItems = cat.items
			activeLabel = cat.label
		end
	end

	-- Compact active category indicator (switching lives on external protruding ribbon tabs!)
	Components.CreateIconPill({
		iconAssetId = "unit_worker",
		text = "Kategori: " .. activeLabel,
		bgHex = "#15213A",
		borderHex = "#3BE06E",
		textHex = "#FFFFFF",
		textStrokeHex = "#060912",
		height = 30,
		position = UDim2.fromOffset(0, 2),
		parent = body,
	})

	-- Responsive 2-column spacious 148px horizontal building grid with 68px painted art, effect badge & dark affordability highlight
	local resMap = snap.resources
	local grid = Components.CreateGrid(body, UDim2.fromOffset(414, 148), UDim2.fromOffset(12, 14), UDim2.new(1, 0, 1, -112), UDim2.fromOffset(0, 38))
	for i, b in ipairs(activeItems) do
		local locked = (b.minMerge ~= nil and mergeCount < b.minMerge)
		local canAffordAll = true
		local card = Components.CreateRarityCard({
			name = "BuildCard_" .. b.id,
			title = b.name,
			subtitle = b.desc,
			rarity = if locked then "Common" else "Uncommon",
			iconAssetId = b.icon,
			iconSize = 68,
			layoutMode = "Horizontal",
			headerRightPill = {
				text = b.effect,
				bgHex = if locked then "#5B554D" else "#1E521C",
				borderHex = if locked then "#999084" else "#62D65A",
				textHex = "#FFFFFF",
			},
			size = UDim2.fromOffset(414, 148),
			locked = locked,
			parent = grid,
		})

		-- Cost & Duration Icon Pills row at bottom-left of card (red warning when balance < cost!)
		local costRow = Instance.new("Frame")
		costRow.Size = UDim2.new(1, -206, 0, 26)
		costRow.Position = UDim2.fromOffset(92, 108)
		costRow.BackgroundTransparency = 1
		costRow.ZIndex = 8
		costRow.Parent = card
		local crl = Instance.new("UIListLayout")
		crl.FillDirection = Enum.FillDirection.Horizontal
		crl.Padding = UDim.new(0, 5)
		crl.VerticalAlignment = Enum.VerticalAlignment.Center
		crl.Parent = costRow

		for _, cDef in ipairs(b.costs) do
			local insufficient = false
			if type(resMap) == "table" and cDef.resKey then
				local bal = tonumber(resMap[cDef.resKey]) or 0
				if bal < cDef.val then
					insufficient = true
					canAffordAll = false
				end
			end
			Components.CreateIconPill({
				iconAssetId = cDef.icon,
				text = cDef.amt,
				bgHex = if insufficient then "#3B1016" else "#18243D",
				borderHex = if insufficient then "#FF5C66" else "#3A5380",
				textHex = if insufficient then "#FF8A90" else "#F2F6FF",
				textStrokeHex = "#060912",
				height = 24,
				parent = costRow,
				zIndex = 8,
			})
		end
		Components.CreateIconPill({
			text = b.duration,
			bgHex = "#141D32",
			borderHex = "#34496E",
			textHex = "#B8C9E8",
			textStrokeHex = "#060912",
			height = 24,
			parent = costRow,
			zIndex = 8,
		})

		Components.CreateButton({
			text = if locked then ("M" .. tostring(b.minMerge) .. " Kilitli") elseif not canAffordAll then "Yetersiz" else "İnşa Et",
			variant = if locked or not canAffordAll then "Locked" else "Confirm",
			disabled = locked or not canAffordAll,
			size = UDim2.fromOffset(92, 38),
			position = UDim2.new(1, -102, 1, -48),
			onClick = function()
				callbacks.onDispatch("BuildOrUpgrade", {
					jobType = "NewBuilding",
					definitionId = b.id,
					gx = 2 + (i % 4) * 2,
					gz = 2 + math.floor(i / 4) * 2,
				})
			end,
			parent = card,
		})
	end

	Components.AnimateGridStagger(grid)
	-- Active Construction Queue & Slot Footer Bar (eliminates bottom dead space!)
	Components.CreateConstructionFooterBar(body, snap)
end

return VillageAndBuildScreens
