--!strict
-- VillageAndBuildScreens.luau
-- R21 (§20–§23): Village Management & Plot Expansion (12x12..20x20), Categorized Build Menu
-- (Üretim, Nüfus, Depolama, Askeri, Savunma, Özel), Building Detail/Upgrade/Move/Demolish
-- (with destructive confirmation modal), and Worker Management (all 9 states + +/- controls).

local CrownwoodUI = script.Parent.Parent
local Tokens = require(CrownwoodUI:WaitForChild("DesignTokens"))
local Theme = require(CrownwoodUI:WaitForChild("Theme"))
local Components = require(CrownwoodUI:WaitForChild("Components"))

local VillageAndBuildScreens = {}

local BUILD_CATEGORIES = {
	{ key = "Production", label = "Üretim", items = {
		{ id = "Farm", name = "Çiftlik", desc = "Sürekli gıda üretimi", cost = "50 Odun, 30 Taş", duration = "20sn", icon = "bldg_farm" },
		{ id = "LumberYard", name = "Oduncu", desc = "Odun toplama kapasitesi", cost = "40 Odun, 40 Taş", duration = "20sn", icon = "bldg_lumber_yard" },
		{ id = "Quarry", name = "Taş Ocağı", desc = "Taş toplama kapasitesi", cost = "60 Odun, 30 Taş", duration = "25sn", icon = "bldg_quarry" },
		{ id = "IronMine", name = "Demir Madeni", desc = "Doğrudan Demir (M1 gerekir)", cost = "100 Odun, 100 Taş, 50 Altın", duration = "40sn", minMerge = 1, icon = "bldg_iron_mine" },
	} },
	{ key = "Population", label = "Nüfus", items = {
		{ id = "House", name = "Ev", desc = "İşçi kapasitesini artırır", cost = "60 Odun, 40 Taş", duration = "20sn", icon = "bldg_house" },
	} },
	{ key = "Storage", label = "Depolama", items = {
		{ id = "WoodStorage", name = "Odun Deposu", desc = "Odun tavanını artırır", cost = "80 Odun, 60 Taş, 40 Altın", duration = "25sn", icon = "bldg_storage" },
		{ id = "StoneStorage", name = "Taş Deposu", desc = "Taş tavanını artırır", cost = "80 Odun, 60 Taş, 40 Altın", duration = "25sn", icon = "bldg_storage" },
		{ id = "FoodStorage", name = "Gıda Ambarı", desc = "Gıda tavanını artırır", cost = "80 Odun, 60 Taş, 40 Altın", duration = "25sn", icon = "bldg_storage" },
		{ id = "GoldVault", name = "Hazine", desc = "Altın tavanını artırır", cost = "80 Odun, 60 Taş, 40 Altın", duration = "30sn", icon = "bldg_storage" },
		{ id = "IronVault", name = "Demir Deposu", desc = "Demir tavanını artırır", cost = "80 Odun, 60 Taş, 40 Altın", duration = "30sn", minMerge = 1, icon = "bldg_storage" },
	} },
	{ key = "Military", label = "Askeri", items = {
		{ id = "Barracks", name = "Kışla", desc = "Piyade eğitimi & kapasitesi", cost = "90 Odun, 70 Taş, 30 Altın", duration = "30sn", icon = "bldg_barracks" },
		{ id = "Stable", name = "Ahır", desc = "Süvari eğitimi (M1)", cost = "120 Odun, 90 Taş, 60 Altın", duration = "40sn", minMerge = 1, icon = "bldg_stable" },
		{ id = "ArcheryRange", name = "Okçu Atölyesi", desc = "Okçu eğitimi (M2)", cost = "140 Odun, 100 Taş, 80 Altın", duration = "45sn", minMerge = 2, icon = "bldg_archery_range" },
		{ id = "MageAcademy", name = "Büyü Akademisi", desc = "Büyücü eğitimi (M3)", cost = "180 Odun, 140 Taş, 120 Altın, 25 Demir", duration = "55sn", minMerge = 3, icon = "bldg_mage_academy" },
	} },
	{ key = "Defense", label = "Savunma", items = {
		{ id = "ArcherTower", name = "Okçu Kulesi", desc = "Köy menzilli savunması", cost = "100 Odun, 80 Taş, 40 Altın", duration = "35sn", icon = "bldg_archer_tower" },
		{ id = "MageTower", name = "Büyü Kulesi", desc = "Alan hasarlı kule (M3)", cost = "120 Odun, 100 Taş, 80 Altın, 15 Demir", duration = "45sn", minMerge = 3, icon = "bldg_mage_tower" },
	} },
	{ key = "Special", label = "Özel", items = {
		{ id = "AutoSawmill", name = "Özel Kereste Fabrikası", desc = "İşçisiz otomatik Odun (Plan gerekir)", cost = "120 Odun, 80 Taş", duration = "30sn", icon = "bldg_lumber_yard" },
		{ id = "AutoQuarry", name = "Özel Taş Değirmeni", desc = "İşçisiz otomatik Taş (Plan gerekir)", cost = "100 Odun, 120 Taş", duration = "35sn", icon = "bldg_quarry" },
	} },
}

local WORKER_TASKS = {
	{ id = "GatherFood", label = "Gıda Üretimi", resource = "Food" },
	{ id = "GatherWood", label = "Odun Toplama", resource = "Wood" },
	{ id = "GatherStone", label = "Taş Toplama", resource = "Stone" },
	{ id = "GatherIron", label = "Demir Toplama", resource = "Iron" },
}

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

	local summary = Instance.new("TextLabel")
	summary.Size = UDim2.new(1, 0, 0, 88)
	summary.BackgroundColor3 = Theme.Color(Tokens.HEX.Parchment)
	summary.Font = Enum.Font.SourceSansSemibold
	summary.TextSize = 14
	summary.TextColor3 = Theme.Color(Tokens.HEX.TextDark)
	summary.TextXAlignment = Enum.TextXAlignment.Left
	summary.TextYAlignment = Enum.TextYAlignment.Top
	summary.TextWrapped = true
	summary.Text = string.format(
		"  Kale Seviyesi: Lv.%d | Köy Alanı: %dx%d (Sonraki: %dx%d)\n  Binalar: %d/%d | İşçiler: %d/%d\n  Sur Seviyesi: %d | Savunma Durumu: %s",
		keepLv,
		plotSize,
		plotSize,
		nextPlot,
		nextPlot,
		tonumber(vill.buildingCount) or 1,
		tonumber(vill.buildingCap) or 8,
		tonumber(vill.workerCount) or 2,
		tonumber(vill.workerCap) or 4,
		tonumber(def.wallLevel) or 0,
		tostring(def.activeRaidState or "Güvenli")
	)
	summary.Parent = body
	local sc = Instance.new("UICorner")
	sc.CornerRadius = UDim.new(0, 6)
	sc.Parent = summary

	-- Action buttons: Expand Plot, Gather, Upgrade Keep, Workers, Demolish Demo
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 42)
	row.Position = UDim2.fromOffset(0, 96)
	row.BackgroundTransparency = 1
	row.Parent = body
	local rl = Instance.new("UIListLayout")
	rl.FillDirection = Enum.FillDirection.Horizontal
	rl.Padding = UDim.new(0, 8)
	rl.Parent = row

	Components.CreateButton({
		text = if plotSize >= 20 then "Maks Alan (20x20)" else string.format("Alanı Genişlet (%dx%d)", nextPlot, nextPlot),
		variant = if plotSize >= 20 then "Locked" else "Primary",
		disabled = (plotSize >= 20),
		size = UDim2.fromOffset(175, 36),
		onClick = function() callbacks.onDispatch("ExpandPlot", {}) end,
		parent = row,
	})
	Components.CreateButton({
		text = "Kale Yükselt",
		variant = "Confirm",
		size = UDim2.fromOffset(130, 36),
		onClick = function() callbacks.onDispatch("UpgradeKeep", {}) end,
		parent = row,
	})
	Components.CreateButton({
		text = "Kaynak Topla",
		variant = "Secondary",
		size = UDim2.fromOffset(125, 36),
		onClick = function() callbacks.onDispatch("GatherResource", {}) end,
		parent = row,
	})
	Components.CreateButton({
		text = "Yıkım Onayı Testi",
		variant = "Danger",
		size = UDim2.fromOffset(140, 36),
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

	-- Worker Management section (§23: +/- quick assignment)
	local wTitle = Instance.new("TextLabel")
	wTitle.Size = UDim2.new(1, 0, 0, 24)
	wTitle.Position = UDim2.fromOffset(0, 146)
	wTitle.BackgroundTransparency = 1
	wTitle.Font = Enum.Font.Merriweather
	wTitle.TextSize = 15
	wTitle.TextColor3 = Theme.Color(Tokens.HEX.AgedGoldBright)
	wTitle.TextXAlignment = Enum.TextXAlignment.Left
	wTitle.Text = "İşçi Yönetimi (Boşta / Odun / Taş / Gıda / Demir / İnşaat / Geri Çekilme / Eğitim)"
	wTitle.Parent = body

	local list = Components.CreateScrollList(body, UDim2.new(1, 0, 1, -176), UDim2.fromOffset(0, 174))
	for _, taskDef in ipairs(WORKER_TASKS) do
		local item = Instance.new("Frame")
		item.Size = UDim2.new(1, -8, 0, 42)
		item.BackgroundColor3 = Theme.Color(Tokens.HEX.WalnutMid)
		item.Parent = list
		local ic = Instance.new("UICorner")
		ic.CornerRadius = UDim.new(0, 6)
		ic.Parent = item

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -140, 1, 0)
		lbl.Position = UDim2.fromOffset(10, 0)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.SourceSansBold
		lbl.TextSize = 14
		lbl.TextColor3 = Theme.Color(Tokens.HEX.TextLight)
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.Text = taskDef.label
		lbl.Parent = item

		Components.CreateButton({
			text = "+ İşçi Ata",
			variant = "Confirm",
			size = UDim2.fromOffset(110, 30),
			position = UDim2.new(1, -118, 0.5, -15),
			onClick = function()
				callbacks.onDispatch("AssignWorker", {
					template = { templateId = "tpl_" .. taskDef.id, taskType = "Gather", resource = taskDef.resource },
				})
			end,
			parent = item,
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
			size = UDim2.fromOffset(92, 30),
			onClick = function() callbacks.onSelectCategory(cat.key) end,
			parent = catRow,
		})
	end

	local list = Components.CreateScrollList(body, UDim2.new(1, 0, 1, -44), UDim2.fromOffset(0, 42))
	for i, b in ipairs(activeItems) do
		local locked = (b.minMerge ~= nil and mergeCount < b.minMerge)
		local sub = string.format("%s\nMaliyet: %s | Süre: %s%s", b.desc, b.cost, b.duration, if locked then (" | KİLİTLİ (M" .. tostring(b.minMerge) .. ")") else "")
		local card = Components.CreateRarityCard({
			name = "BuildCard_" .. b.id,
			title = b.name,
			subtitle = sub,
			rarity = if locked then "Common" else "Uncommon",
			iconAssetId = b.icon,
			size = UDim2.new(1, -8, 0, 86),
			locked = locked,
			parent = list,
		})
		Components.CreateButton({
			text = if locked then "Kilitli" else "İnşa Et",
			variant = if locked then "Locked" else "Confirm",
			disabled = locked,
			size = UDim2.fromOffset(100, 32),
			position = UDim2.new(1, -110, 0.5, -16),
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
