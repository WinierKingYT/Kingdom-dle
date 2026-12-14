--!strict
-- VillageAndBuildScreens.luau
-- R21 / R21.2 (§20–§23): Village Management (4 compact KPI tiles + action bar),
-- Categorized Build Menu (responsive 2-column Crownwood card grid), Destructive Demolish Modal,
-- and Worker Management (2-column task grid with [+] AssignWorker & honest disabled [-] indicator).

local CrownwoodUI = script.Parent.Parent
local Tokens = require(CrownwoodUI:WaitForChild("DesignTokens"))
local Theme = require(CrownwoodUI:WaitForChild("Theme"))
local Components = require(CrownwoodUI:WaitForChild("Components"))

local VillageAndBuildScreens = {}

local BUILD_CATEGORIES = {
	{ key = "Production", label = "Üretim", items = {
		{ id = "Farm", name = "Çiftlik", desc = "Sürekli gıda üretimi", cost = "50O 30T", duration = "20sn", icon = "bldg_farm" },
		{ id = "LumberYard", name = "Oduncu", desc = "Odun toplama slotu", cost = "40O 40T", duration = "20sn", icon = "bldg_lumber_yard" },
		{ id = "Quarry", name = "Taş Ocağı", desc = "Taş toplama slotu", cost = "60O 30T", duration = "25sn", icon = "bldg_quarry" },
		{ id = "IronMine", name = "Demir Madeni", desc = "Doğrudan Demir (M1)", cost = "100O 100T 50A", duration = "40sn", minMerge = 1, icon = "bldg_iron_mine" },
	} },
	{ key = "Population", label = "Nüfus", items = {
		{ id = "House", name = "Ev", desc = "+İşçi kapasitesi", cost = "60O 40T", duration = "20sn", icon = "bldg_house" },
	} },
	{ key = "Storage", label = "Depolama", items = {
		{ id = "WoodStorage", name = "Odun Deposu", desc = "+Odun tavanı", cost = "80O 60T 40A", duration = "25sn", icon = "bldg_storage" },
		{ id = "StoneStorage", name = "Taş Deposu", desc = "+Taş tavanı", cost = "80O 60T 40A", duration = "25sn", icon = "bldg_storage" },
		{ id = "FoodStorage", name = "Gıda Ambarı", desc = "+Gıda tavanı", cost = "80O 60T 40A", duration = "25sn", icon = "bldg_storage" },
		{ id = "GoldVault", name = "Hazine", desc = "+Altın tavanı", cost = "80O 60T 40A", duration = "30sn", icon = "bldg_storage" },
		{ id = "IronVault", name = "Demir Deposu", desc = "+Demir tavanı (M1)", cost = "80O 60T 40A", duration = "30sn", minMerge = 1, icon = "bldg_storage" },
	} },
	{ key = "Military", label = "Askeri", items = {
		{ id = "Barracks", name = "Kışla", desc = "Piyade eğitimi", cost = "90O 70T 30A", duration = "30sn", icon = "bldg_barracks" },
		{ id = "Stable", name = "Ahır", desc = "Süvari eğitimi (M1)", cost = "120O 90T 60A", duration = "40sn", minMerge = 1, icon = "bldg_stable" },
		{ id = "ArcheryRange", name = "Okçu Atölyesi", desc = "Okçu eğitimi (M2)", cost = "140O 100T 80A", duration = "45sn", minMerge = 2, icon = "bldg_archery_range" },
		{ id = "MageAcademy", name = "Büyü Akademisi", desc = "Büyücü eğitimi (M3)", cost = "180O 140T 120A 25D", duration = "55sn", minMerge = 3, icon = "bldg_mage_academy" },
	} },
	{ key = "Defense", label = "Savunma", items = {
		{ id = "ArcherTower", name = "Okçu Kulesi", desc = "Menzilli savunma", cost = "100O 80T 40A", duration = "35sn", icon = "bldg_archer_tower" },
		{ id = "MageTower", name = "Büyü Kulesi", desc = "AoE kule (M3)", cost = "120O 100T 80A 15D", duration = "45sn", minMerge = 3, icon = "bldg_mage_tower" },
	} },
	{ key = "Special", label = "Özel", items = {
		{ id = "AutoSawmill", name = "Özel Kereste", desc = "İşçisiz Odun (Plan)", cost = "120O 80T", duration = "30sn", icon = "bldg_lumber_yard" },
		{ id = "AutoQuarry", name = "Özel Taş Değirmeni", desc = "İşçisiz Taş (Plan)", cost = "100O 120T", duration = "35sn", icon = "bldg_quarry" },
	} },
}

local WORKER_TASKS = {
	{ id = "GatherFood", label = "Gıda Üretimi", resource = "Food", hex = "#D9B24C" },
	{ id = "GatherWood", label = "Odun Toplama", resource = "Wood", hex = "#9B6D43" },
	{ id = "GatherStone", label = "Taş Toplama", resource = "Stone", hex = "#9BA2AA" },
	{ id = "GatherIron", label = "Demir Toplama", resource = "Iron", hex = "#7F94AD" },
}

local function makeKpiTile(parent: Instance, title: string, value: string, sub: string, accentHex: string)
	local tile = Instance.new("Frame")
	tile.Size = UDim2.fromOffset(152, 66)
	tile.BackgroundColor3 = Theme.Color(Tokens.HEX.Parchment)
	tile.BorderSizePixel = 0
	tile.Parent = parent
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = tile
	local s = Instance.new("UIStroke")
	s.Color = Theme.Color(accentHex)
	s.Thickness = 2
	s.Parent = tile

	local tLbl = Instance.new("TextLabel")
	tLbl.Size = UDim2.new(1, -12, 0, 16)
	tLbl.Position = UDim2.fromOffset(6, 4)
	tLbl.BackgroundTransparency = 1
	tLbl.Font = Enum.Font.SourceSansBold
	tLbl.TextSize = 11
	tLbl.TextColor3 = Theme.Color(Tokens.HEX.TextDarkMuted)
	tLbl.TextXAlignment = Enum.TextXAlignment.Left
	tLbl.Text = title
	tLbl.Parent = tile

	local vLbl = Instance.new("TextLabel")
	vLbl.Size = UDim2.new(1, -12, 0, 24)
	vLbl.Position = UDim2.fromOffset(6, 20)
	vLbl.BackgroundTransparency = 1
	vLbl.Font = Enum.Font.Merriweather
	vLbl.TextSize = 16
	vLbl.TextColor3 = Theme.Color(Tokens.HEX.TextDark)
	vLbl.TextXAlignment = Enum.TextXAlignment.Left
	vLbl.Text = value
	vLbl.Parent = tile

	local sLbl = Instance.new("TextLabel")
	sLbl.Size = UDim2.new(1, -12, 0, 16)
	sLbl.Position = UDim2.fromOffset(6, 46)
	sLbl.BackgroundTransparency = 1
	sLbl.Font = Enum.Font.SourceSansSemibold
	sLbl.TextSize = 11
	sLbl.TextColor3 = Theme.Color(Tokens.HEX.TextDarkMuted)
	sLbl.TextXAlignment = Enum.TextXAlignment.Left
	sLbl.Text = sub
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

	-- 4 Compact KPI Tiles (replaces heavy multi-line summary text)
	local kpiRow = Instance.new("Frame")
	kpiRow.Size = UDim2.new(1, 0, 0, 70)
	kpiRow.BackgroundTransparency = 1
	kpiRow.Parent = body
	local kl = Instance.new("UIListLayout")
	kl.FillDirection = Enum.FillDirection.Horizontal
	kl.Padding = UDim.new(0, 8)
	kl.Parent = kpiRow

	makeKpiTile(kpiRow, "KALE", "Lv." .. tostring(keepLv), "Merge M" .. tostring(tonumber(snap.mergeCount) or 0), Tokens.HEX.AgedGold)
	makeKpiTile(kpiRow, "KÖY ALANI", string.format("%dx%d", plotSize, plotSize), if plotSize >= 20 then "Maksimum" else string.format("Sonraki: %dx%d", nextPlot, nextPlot), Tokens.HEX.ForestGreen)
	makeKpiTile(kpiRow, "BİNALAR", string.format("%d / %d", tonumber(vill.buildingCount) or 1, tonumber(vill.buildingCap) or 8), "Yerel grid korunur", Tokens.HEX.RoyalBlue)
	makeKpiTile(kpiRow, "İŞÇİ & SAVUNMA", string.format("%d / %d", tonumber(vill.workerCount) or 2, tonumber(vill.workerCap) or 4), "Sur Lv." .. tostring(tonumber(def.wallLevel) or 0) .. " · " .. tostring(def.activeRaidState or "Güvenli"), Tokens.HEX.WalnutLight)

	-- Action buttons bar
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 38)
	row.Position = UDim2.fromOffset(0, 78)
	row.BackgroundTransparency = 1
	row.Parent = body
	local rl = Instance.new("UIListLayout")
	rl.FillDirection = Enum.FillDirection.Horizontal
	rl.Padding = UDim.new(0, 8)
	rl.Parent = row

	Components.CreateButton({
		text = if plotSize >= 20 then "Maks Alan (20x20)" else string.format("Genişlet (%dx%d)", nextPlot, nextPlot),
		variant = if plotSize >= 20 then "Locked" else "Primary",
		disabled = (plotSize >= 20),
		size = UDim2.fromOffset(156, 34),
		onClick = function() callbacks.onDispatch("ExpandPlot", {}) end,
		parent = row,
	})
	Components.CreateButton({
		text = "Kale Yükselt",
		variant = "Confirm",
		size = UDim2.fromOffset(124, 34),
		onClick = function() callbacks.onDispatch("UpgradeKeep", {}) end,
		parent = row,
	})
	Components.CreateButton({
		text = "Kaynak Topla",
		variant = "Secondary",
		size = UDim2.fromOffset(124, 34),
		onClick = function() callbacks.onDispatch("GatherResource", {}) end,
		parent = row,
	})
	Components.CreateButton({
		text = "Yıkım Onayı",
		variant = "Danger",
		size = UDim2.fromOffset(118, 34),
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

	-- Worker Management 2-column grid (R21.2: compact cards with [+] AssignWorker & honest disabled [-])
	local wTitle = Instance.new("TextLabel")
	wTitle.Size = UDim2.new(1, 0, 0, 22)
	wTitle.Position = UDim2.fromOffset(0, 124)
	wTitle.BackgroundTransparency = 1
	wTitle.Font = Enum.Font.Merriweather
	wTitle.TextSize = 14
	wTitle.TextColor3 = Theme.Color(Tokens.HEX.AgedGoldBright)
	wTitle.TextXAlignment = Enum.TextXAlignment.Left
	wTitle.Text = "İşçi Görev Atama (Görev değiştirme [+] ile; sunucu serbest bırakma kontratı beklemede)"
	wTitle.Parent = body

	local wGrid = Components.CreateGrid(body, UDim2.fromOffset(304, 62), UDim2.fromOffset(10, 8), UDim2.new(1, 0, 1, -152), UDim2.fromOffset(0, 150))
	for _, taskDef in ipairs(WORKER_TASKS) do
		local card = Instance.new("Frame")
		card.Name = "WorkerTask_" .. taskDef.id
		card.BackgroundColor3 = Theme.Color(Tokens.HEX.WalnutMid)
		card.BorderSizePixel = 0
		card.Parent = wGrid
		local ic = Instance.new("UICorner")
		ic.CornerRadius = UDim.new(0, 6)
		ic.Parent = card
		local st = Instance.new("UIStroke")
		st.Color = Theme.Color(taskDef.hex)
		st.Thickness = 1.5
		st.Parent = card

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -110, 0, 22)
		lbl.Position = UDim2.fromOffset(10, 8)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.SourceSansBold
		lbl.TextSize = 14
		lbl.TextColor3 = Theme.Color(Tokens.HEX.TextLight)
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.Text = taskDef.label
		lbl.Parent = card

		local sub = Instance.new("TextLabel")
		sub.Size = UDim2.new(1, -110, 0, 18)
		sub.Position = UDim2.fromOffset(10, 32)
		sub.BackgroundTransparency = 1
		sub.Font = Enum.Font.SourceSansSemibold
		sub.TextSize = 11
		sub.TextColor3 = Theme.Color(Tokens.HEX.TextMuted)
		sub.TextXAlignment = Enum.TextXAlignment.Left
		sub.Text = "Kaynak: " .. taskDef.resource
		sub.Parent = card

		-- Honest disabled [-] button (no fake client unassign; server mechanics untouched per R21.2 §5)
		Components.CreateButton({
			name = "Unassign_" .. taskDef.id,
			text = "−",
			variant = "Locked",
			disabled = true,
			size = UDim2.fromOffset(34, 30),
			position = UDim2.new(1, -86, 0.5, -15),
			parent = card,
		})
		Components.CreateButton({
			name = "Assign_" .. taskDef.id,
			text = "+",
			variant = "Confirm",
			size = UDim2.fromOffset(40, 30),
			position = UDim2.new(1, -46, 0.5, -15),
			onClick = function()
				callbacks.onDispatch("AssignWorker", {
					template = { templateId = "tpl_" .. taskDef.id, taskType = "Gather", resource = taskDef.resource },
				})
			end,
			parent = card,
		})
	end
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

	local catRow = Instance.new("Frame")
	catRow.Size = UDim2.new(1, 0, 0, 34)
	catRow.BackgroundTransparency = 1
	catRow.Parent = body
	local cl = Instance.new("UIListLayout")
	cl.FillDirection = Enum.FillDirection.Horizontal
	cl.Padding = UDim.new(0, 6)
	cl.Parent = catRow

	local activeItems = BUILD_CATEGORIES[1].items
	for _, cat in ipairs(BUILD_CATEGORIES) do
		if cat.key == catKey then
			activeItems = cat.items
		end
		Components.CreateButton({
			text = cat.label,
			variant = if cat.key == catKey then "Primary" else "Secondary",
			size = UDim2.fromOffset(96, 30),
			onClick = function() callbacks.onSelectCategory(cat.key) end,
			parent = catRow,
		})
	end

	-- R21.2: Responsive 2-column Crownwood card grid (replaces tall single-column list)
	local grid = Components.CreateGrid(body, UDim2.fromOffset(304, 96), UDim2.fromOffset(10, 10), UDim2.new(1, 0, 1, -42), UDim2.fromOffset(0, 40))
	for i, b in ipairs(activeItems) do
		local locked = (b.minMerge ~= nil and mergeCount < b.minMerge)
		local sub = string.format("%s\n%s · %s", b.desc, b.cost, b.duration)
		local card = Components.CreateRarityCard({
			name = "BuildCard_" .. b.id,
			title = b.name,
			subtitle = sub,
			rarity = if locked then "Common" else "Uncommon",
			iconAssetId = b.icon,
			size = UDim2.fromOffset(304, 96),
			locked = locked,
			parent = grid,
		})
		Components.CreateButton({
			text = if locked then ("M" .. tostring(b.minMerge) .. " Kilitli") else "İnşa Et",
			variant = if locked then "Locked" else "Confirm",
			disabled = locked,
			size = UDim2.fromOffset(88, 28),
			position = UDim2.new(1, -96, 1, -34),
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
end

return VillageAndBuildScreens
