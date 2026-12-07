-- StarterPlayer/StarterPlayerScripts/CollectionUI.luau
-- G5.2 Standalone Data-Driven Collection & RNG UI Module
-- Tabs: Krallar (KingBanner), Ana Bina (KeepVariantBanner), İşçiler (WorkerBanner), Ekipman (EquipmentBanner)

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ContentCatalog = require(Shared:WaitForChild("ContentCatalog"))

local CollectionUI = {}

local TABS = {
	{
		id = "Kings",
		label = "Krallar",
		tableId = "KingBanner",
		itemIds = { "VillageKing", "ForestKing", "MinerKing", "MerchantKing", "WarKing", "RoyalKing" },
	},
	{
		id = "Keep",
		label = "Ana Bina",
		tableId = "KeepVariantBanner",
		itemIds = { "Standard", "Economy", "Military" },
	},
	{
		id = "Workers",
		label = "İşçiler",
		tableId = "WorkerBanner",
		itemIds = { "StandardWorker", "SwiftLumberjack", "StrongCarrier", "ExpertMiner", "MasterWorker" },
	},
	{
		id = "Soldiers",
		label = "Askerler",
		subTabs = {
			{
				id = "Infantry",
				label = "Piyade",
				tableId = "InfantryBanner",
				itemIds = { "StandardInfantry", "ShieldGuard", "Berserker", "EliteInfantry", "RoyalKnight" },
			},
			{
				id = "Cavalry",
				label = "Süvari (M1)",
				tableId = "CavalryBanner",
				itemIds = { "StandardCavalry", "ScoutCavalry", "HeavyCavalry", "AssaultCavalry", "RoyalCavalry" },
			},
			{
				id = "Archer",
				label = "Okçu (M2)",
				tableId = "ArcherBanner",
				itemIds = { "StandardArcher", "SwiftArcher", "LongbowArcher", "Sharpshooter", "RoyalArcher" },
			},
			{
				id = "Mage",
				label = "Büyücü (M3)",
				tableId = "MageBanner",
				itemIds = { "StandardMage", "FireMage", "FrostMage", "LightningMage", "RoyalMage" },
			},
		},
	},
	{
		id = "Buildings",
		label = "Binalar",
		subTabs = {
			{
				id = "House",
				label = "Evler",
				tableId = "HouseBanner",
				itemIds = { "StandardHouse", "FamilyHouse", "MerchantHouse", "NobleHouse", "RoyalHouse" },
			},
			{
				id = "LumberCamp",
				label = "Oduncu Kampı",
				tableId = "LumberCampBanner",
				itemIds = { "StandardLumberCamp", "ExpandedLumberCamp", "MasterLumberCamp" },
			},
			{
				id = "MiningCamp",
				label = "Madenci Kampı",
				tableId = "MiningCampBanner",
				itemIds = { "StandardMiningCamp", "ExpandedMiningCamp", "MasterMiningCamp" },
			},
			{
				id = "ArcherTower",
				label = "Okçu Kulesi (M2)",
				tableId = "ArcherTowerBanner",
				itemIds = { "StandardArcherTower", "WatchTower", "RapidFireTower", "HeavyArcherTower", "RoyalArcherTower" },
			},
			{
				id = "MageTower",
				label = "Büyü Kulesi (M3)",
				tableId = "MageTowerBanner",
				itemIds = { "StandardMageTower", "FireMageTower", "FrostMageTower", "LightningMageTower", "RoyalMageTower" },
			},
		},
	},
	{
		id = "Equipment",
		label = "Ekipman",
		tableId = "EquipmentBanner",
		itemIds = { "WoodenSword", "IronSword", "RoyalSword", "LeatherArmor", "IronArmor", "RoyalArmor" },
	},
}

local function addCorner(inst: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = inst
end

local function formatCost(cost: { [string]: number }?): string
	if type(cost) ~= "table" then
		return ""
	end
	local parts = {}
	if (cost.Wood or 0) > 0 then table.insert(parts, tostring(cost.Wood) .. " Odun") end
	if (cost.Stone or 0) > 0 then table.insert(parts, tostring(cost.Stone) .. " Taş") end
	if (cost.Food or 0) > 0 then table.insert(parts, tostring(cost.Food) .. " Gıda") end
	if (cost.Gold or 0) > 0 then table.insert(parts, tostring(cost.Gold) .. " Altın") end
	return table.concat(parts, ", ")
end

local function formatPercent(pct: number): string
	if pct == math.floor(pct) then
		return string.format("%%%d", math.floor(pct))
	end
	return string.format("%%%.1f", pct)
end

local function buildOddsLine(tableId: string, mergeCount: number?): string
	local tbl = ContentCatalog.TABLES[tableId]
	local reqMerge = (tbl and tbl.unlockRequirements and tbl.unlockRequirements.minMerge) or 0
	local isTableLocked = (mergeCount or 0) < reqMerge
	-- Show real eligible odds when unlocked; nominal preview + lock note when entire banner is locked (G5.2.1)
	local odds = if isTableLocked
		then ContentCatalog.ComputeTableOdds(tableId, nil)
		else ContentCatalog.ComputeTableOdds(tableId, { mergeCount = mergeCount or 0 })
	local parts = {}
	for _, o in ipairs(odds) do
		table.insert(parts, string.format("%s %s", o.name, formatPercent(o.percent)))
	end
	local prefix = if isTableLocked then string.format("[Merge %d Kilitli] Oranlar: ", reqMerge) else "Oranlar: "
	return prefix .. table.concat(parts, " · ")
end

export type CollectionRemotes = {
	rollTable: RemoteFunction,
	equipKing: RemoteFunction,
	equipKeep: RemoteFunction,
	equipItem: RemoteFunction,
	unlockWithShards: RemoteFunction,
}

function CollectionUI.Create(
	screenGui: ScreenGui,
	remotes: CollectionRemotes,
	feedbackEvent: BindableEvent
)
	local panel = Instance.new("Frame")
	panel.Name = "CollectionPanel"
	panel.Size = UDim2.new(0, 540, 0, 500)
	panel.Position = UDim2.new(0.5, -270, 0.5, -250)
	panel.BackgroundColor3 = Color3.fromRGB(20, 25, 36)
	panel.BackgroundTransparency = 0.05
	panel.Visible = false
	panel.ZIndex = 6
	panel.Parent = screenGui
	addCorner(panel, 12)

	local headerTitle = Instance.new("TextLabel")
	headerTitle.Name = "CollectionTitle"
	headerTitle.Size = UDim2.new(0, 240, 0, 30)
	headerTitle.Position = UDim2.new(0, 14, 0, 8)
	headerTitle.BackgroundTransparency = 1
	headerTitle.TextXAlignment = Enum.TextXAlignment.Left
	headerTitle.Font = Enum.Font.GothamBold
	headerTitle.TextSize = 16
	headerTitle.TextColor3 = Color3.fromRGB(255, 224, 132)
	headerTitle.Text = "Koleksiyon & RNG"
	headerTitle.ZIndex = 7
	headerTitle.Parent = panel

	local shardLabel = Instance.new("TextLabel")
	shardLabel.Name = "CollectionShardLabel"
	shardLabel.Size = UDim2.new(0, 170, 0, 30)
	shardLabel.Position = UDim2.new(1, -214, 0, 8)
	shardLabel.BackgroundTransparency = 1
	shardLabel.TextXAlignment = Enum.TextXAlignment.Right
	shardLabel.Font = Enum.Font.GothamBold
	shardLabel.TextSize = 13
	shardLabel.TextColor3 = Color3.fromRGB(246, 206, 98)
	shardLabel.Text = "Parça (Shard): 0"
	shardLabel.ZIndex = 7
	shardLabel.Parent = panel

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CollectionCloseButton"
	closeBtn.Size = UDim2.new(0, 28, 0, 28)
	closeBtn.Position = UDim2.new(1, -36, 0, 8)
	closeBtn.BackgroundColor3 = Color3.fromRGB(98, 52, 56)
	closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 13
	closeBtn.Text = "X"
	closeBtn.ZIndex = 7
	closeBtn.Parent = panel
	addCorner(closeBtn, 6)
	closeBtn.Activated:Connect(function()
		panel.Visible = false
	end)

	-- Tab bar (4 tabs only: Krallar, Ana Bina, İşçiler, Ekipman)
	local tabBar = Instance.new("Frame")
	tabBar.Name = "TabBar"
	tabBar.Size = UDim2.new(1, -24, 0, 32)
	tabBar.Position = UDim2.new(0, 12, 0, 42)
	tabBar.BackgroundTransparency = 1
	tabBar.ZIndex = 7
	tabBar.Parent = panel

	local activeTabId = "Kings"
	local activeSubTabByTab: { [string]: string } = { Soldiers = "Infantry", Buildings = "House" }
	local tabButtons: { [string]: TextButton } = {}
	local tabW = 1 / #TABS

	-- Sub-tab bar (visible only on tabs that define subTabs, e.g. Soldiers -> Piyade / Süvari)
	local subTabBar = Instance.new("Frame")
	subTabBar.Name = "SubTabBar"
	subTabBar.Size = UDim2.new(1, -24, 0, 26)
	subTabBar.Position = UDim2.new(0, 12, 0, 78)
	subTabBar.BackgroundTransparency = 1
	subTabBar.Visible = false
	subTabBar.ZIndex = 7
	subTabBar.Parent = panel

	-- Roll & Odds summary box
	local rollBox = Instance.new("Frame")
	rollBox.Name = "RollBox"
	rollBox.Size = UDim2.new(1, -24, 0, 98)
	rollBox.Position = UDim2.new(0, 12, 0, 80)
	rollBox.BackgroundColor3 = Color3.fromRGB(28, 35, 50)
	rollBox.ZIndex = 7
	rollBox.Parent = panel
	addCorner(rollBox, 8)

	local oddsLabel = Instance.new("TextLabel")
	oddsLabel.Name = "OddsLabel"
	oddsLabel.Size = UDim2.new(1, -16, 0, 34)
	oddsLabel.Position = UDim2.new(0, 8, 0, 4)
	oddsLabel.BackgroundTransparency = 1
	oddsLabel.TextWrapped = true
	oddsLabel.TextXAlignment = Enum.TextXAlignment.Left
	oddsLabel.TextYAlignment = Enum.TextYAlignment.Top
	oddsLabel.Font = Enum.Font.Gotham
	oddsLabel.TextSize = 11
	oddsLabel.TextColor3 = Color3.fromRGB(206, 218, 236)
	oddsLabel.Text = ""
	oddsLabel.ZIndex = 8
	oddsLabel.Parent = rollBox

	local rollBtn = Instance.new("TextButton")
	rollBtn.Name = "CollectionRollButton"
	rollBtn.Size = UDim2.new(1, -16, 0, 30)
	rollBtn.Position = UDim2.new(0, 8, 0, 40)
	rollBtn.BackgroundColor3 = Color3.fromRGB(146, 68, 204)
	rollBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	rollBtn.Font = Enum.Font.GothamBold
	rollBtn.TextSize = 13
	rollBtn.Text = "Roll Yap"
	rollBtn.ZIndex = 8
	rollBtn.Parent = rollBox
	addCorner(rollBtn, 7)

	local resultBanner = Instance.new("TextLabel")
	resultBanner.Name = "RollResultBanner"
	resultBanner.Size = UDim2.new(1, -16, 0, 20)
	resultBanner.Position = UDim2.new(0, 8, 0, 74)
	resultBanner.BackgroundTransparency = 1
	resultBanner.TextXAlignment = Enum.TextXAlignment.Left
	resultBanner.Font = Enum.Font.GothamSemibold
	resultBanner.TextSize = 11
	resultBanner.TextColor3 = Color3.fromRGB(180, 198, 220)
	resultBanner.Text = "Tekrar çıkan içerikler +10 Parça (Shard) kazandırır."
	resultBanner.ZIndex = 8
	resultBanner.Parent = rollBox

	-- Catalog list container
	local listScroll = Instance.new("ScrollingFrame")
	listScroll.Name = "CatalogScroll"
	listScroll.Size = UDim2.new(1, -24, 1, -194)
	listScroll.Position = UDim2.new(0, 12, 0, 184)
	listScroll.BackgroundTransparency = 1
	listScroll.BorderSizePixel = 0
	listScroll.ScrollBarThickness = 5
	listScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	listScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	listScroll.ZIndex = 7
	listScroll.Parent = panel

	local listLayout = Instance.new("UIListLayout")
	listLayout.Padding = UDim.new(0, 6)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = listScroll

	local lastState: any = nil
	local rollBusy = false

	local function getActiveTabDef()
		for _, t in ipairs(TABS) do
			if t.id == activeTabId then
				return t
			end
		end
		return TABS[1]
	end

	local function getActiveView(): (string, { string })
		local tabDef = getActiveTabDef()
		if tabDef.subTabs and #tabDef.subTabs > 0 then
			local chosenId = activeSubTabByTab[tabDef.id] or tabDef.subTabs[1].id
			for _, st in ipairs(tabDef.subTabs) do
				if st.id == chosenId then
					return st.tableId, st.itemIds
				end
			end
			return tabDef.subTabs[1].tableId, tabDef.subTabs[1].itemIds
		end
		return tabDef.tableId :: string, tabDef.itemIds :: { string }
	end

	local function formatScaledSoldierCost(def: any): string
		local base = def and def.baseType and Config.SOLDIER_TYPES and Config.SOLDIER_TYPES[def.baseType]
		if not base or type(base.cost) ~= "table" then
			return ""
		end
		local mult = (type(def.trainingCostMultiplier) == "number" and def.trainingCostMultiplier) or 1.0
		local scaled: { [string]: number } = {}
		for k, v in pairs(base.cost) do
			if type(v) == "number" and v > 0 then
				scaled[k] = math.max(1, math.round(v * mult))
			end
		end
		return formatCost(scaled)
	end

	local function formatScaledBuildingCost(def: any): string
		local base = def and def.baseType and Config.BUILDINGS and Config.BUILDINGS[def.baseType]
		if not base or type(base.cost) ~= "table" then
			return ""
		end
		local mult = (type(def.costMultiplier) == "number" and def.costMultiplier) or 1.0
		local scaled: { [string]: number } = {}
		for k, v in pairs(base.cost) do
			if type(v) == "number" and v > 0 then
				scaled[k] = math.max(1, math.round(v * mult))
			end
		end
		return formatCost(scaled)
	end

	local function rebuildCards()
		for _, child in ipairs(listScroll:GetChildren()) do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		for _, child in ipairs(subTabBar:GetChildren()) do
			if child:IsA("TextButton") then
				child:Destroy()
			end
		end

		local tabDef = getActiveTabDef()
		if tabDef.subTabs and #tabDef.subTabs > 0 then
			subTabBar.Visible = true
			rollBox.Position = UDim2.new(0, 12, 0, 108)
			listScroll.Position = UDim2.new(0, 12, 0, 212)
			listScroll.Size = UDim2.new(1, -24, 1, -222)
			local curSub = activeSubTabByTab[tabDef.id] or tabDef.subTabs[1].id
			local subW = 1 / #tabDef.subTabs
			for sIdx, st in ipairs(tabDef.subTabs) do
				local sb = Instance.new("TextButton")
				sb.Name = "SubTab_" .. st.id
				sb.Size = UDim2.new(subW, -4, 1, 0)
				sb.Position = UDim2.new((sIdx - 1) * subW, 2, 0, 0)
				sb.BackgroundColor3 = if st.id == curSub then Color3.fromRGB(78, 114, 178) else Color3.fromRGB(34, 42, 58)
				sb.TextColor3 = Color3.fromRGB(242, 246, 255)
				sb.Font = Enum.Font.GothamBold
				sb.TextSize = 11
				sb.Text = st.label
				sb.ZIndex = 8
				sb.Parent = subTabBar
				addCorner(sb, 6)
				sb.Activated:Connect(function()
					activeSubTabByTab[tabDef.id] = st.id
					rebuildCards()
				end)
			end
		else
			subTabBar.Visible = false
			rollBox.Position = UDim2.new(0, 12, 0, 80)
			listScroll.Position = UDim2.new(0, 12, 0, 184)
			listScroll.Size = UDim2.new(1, -24, 1, -194)
		end

		local activeTableId, activeItemIds = getActiveView()
		local tbl = ContentCatalog.TABLES[activeTableId]
		local mergeCount = (lastState and lastState.persistentProfile and lastState.persistentProfile.mergeCount) or 0
		oddsLabel.Text = buildOddsLine(activeTableId, mergeCount)
		if tbl then
			local reqM = (tbl.unlockRequirements and tbl.unlockRequirements.minMerge) or 0
			if mergeCount < reqM then
				rollBtn.BackgroundColor3 = Color3.fromRGB(68, 72, 86)
				rollBtn.Text = string.format("%s · Kilitli (Merge %d Gerekli)", tbl.displayName or activeTableId, reqM)
			else
				rollBtn.BackgroundColor3 = Color3.fromRGB(146, 68, 204)
				rollBtn.Text = string.format("%s (%s)", tbl.displayName or activeTableId, formatCost(tbl.cost))
			end
		end

		for tid, btn in pairs(tabButtons) do
			btn.BackgroundColor3 = if tid == activeTabId
				then Color3.fromRGB(118, 66, 178)
				else Color3.fromRGB(36, 44, 60)
		end

		local rng = lastState and lastState.rng or {}
		local collection = rng.collection or {}
		local shards = rng.shards or 0
		local activeKing = rng.activeKing or "VillageKing"
		local activeKeep = rng.activeVariant or "Standard"
		local equipped = rng.equipped or {}

		shardLabel.Text = "Parça (Shard): " .. tostring(shards)

		for idx, itemId in ipairs(activeItemIds) do
			local def = ContentCatalog.GetContentDef(itemId)
			if not def or def.enabled == false then
				continue
			end
			local rarityDef = ContentCatalog.GetRarityDef(def.rarity or "Common")
			local owned = collection[itemId] == true
			local reqMerge = (def.unlockRequirements and def.unlockRequirements.minMerge) or 0
			local lockedByMerge = mergeCount < reqMerge

			local card = Instance.new("Frame")
			card.Name = "Card_" .. itemId
			card.LayoutOrder = idx
			card.Size = UDim2.new(1, -6, 0, 66)
			card.BackgroundColor3 = if owned then Color3.fromRGB(32, 40, 56) else Color3.fromRGB(25, 30, 42)
			card.ZIndex = 8
			card.Parent = listScroll
			addCorner(card, 7)

			-- Rarity accent bar
			local accent = Instance.new("Frame")
			accent.Size = UDim2.new(0, 5, 1, -10)
			accent.Position = UDim2.new(0, 5, 0, 5)
			accent.BackgroundColor3 = rarityDef.color
			accent.BorderSizePixel = 0
			accent.ZIndex = 9
			accent.Parent = card
			addCorner(accent, 3)

			local nameLbl = Instance.new("TextLabel")
			nameLbl.Size = UDim2.new(1, -148, 0, 20)
			nameLbl.Position = UDim2.new(0, 16, 0, 5)
			nameLbl.BackgroundTransparency = 1
			nameLbl.TextXAlignment = Enum.TextXAlignment.Left
			nameLbl.Font = Enum.Font.GothamBold
			nameLbl.TextSize = 13
			nameLbl.TextColor3 = if owned then Color3.fromRGB(244, 248, 255) else Color3.fromRGB(168, 178, 196)
			nameLbl.Text = string.format("%s  [%s]", def.displayName or def.name, rarityDef.displayName)
			nameLbl.ZIndex = 9
			nameLbl.Parent = card

			local bonusLbl = Instance.new("TextLabel")
			bonusLbl.Size = UDim2.new(1, -148, 0, 18)
			bonusLbl.Position = UDim2.new(0, 16, 0, 25)
			bonusLbl.BackgroundTransparency = 1
			bonusLbl.TextXAlignment = Enum.TextXAlignment.Left
			bonusLbl.Font = Enum.Font.GothamSemibold
			bonusLbl.TextSize = 11
			bonusLbl.TextColor3 = rarityDef.color
			bonusLbl.Text = def.bonusText or def.description or ""
			bonusLbl.ZIndex = 9
			bonusLbl.Parent = card

			local subLbl = Instance.new("TextLabel")
			subLbl.Size = UDim2.new(1, -148, 0, 16)
			subLbl.Position = UDim2.new(0, 16, 0, 44)
			subLbl.BackgroundTransparency = 1
			subLbl.TextXAlignment = Enum.TextXAlignment.Left
			subLbl.Font = Enum.Font.Gotham
			subLbl.TextSize = 10
			subLbl.TextColor3 = Color3.fromRGB(178, 192, 212)
			if def.category == "WorkerVariant" then
				subLbl.Text = "Yetiştirme: " .. formatCost(def.recruitCost) .. (if owned then " · İşçiler panelinden yetiştir" else "")
			elseif def.category == "SoldierVariant" then
				local lockNote = if lockedByMerge then string.format(" · Merge %d Gerekli", reqMerge) elseif owned then " · Ordu panelinden eğit" else ""
				subLbl.Text = string.format("Eğitim: %s (x%.2f)%s", formatScaledSoldierCost(def), def.trainingCostMultiplier or 1, lockNote)
			elseif def.category == "BuildingVariant" then
				local buildNote = if owned then " · İnşa panelinden seç" else ""
				subLbl.Text = string.format("İnşaat: %s (x%.2f)%s", formatScaledBuildingCost(def), def.costMultiplier or 1, buildNote)
			elseif lockedByMerge then
				subLbl.Text = string.format("Gereksinim: Merge %d", reqMerge)
			else
				subLbl.Text = def.description or ""
			end
			subLbl.ZIndex = 9
			subLbl.Parent = card

			local actionBtn = Instance.new("TextButton")
			actionBtn.Name = "Action_" .. itemId
			actionBtn.Size = UDim2.new(0, 122, 0, 32)
			actionBtn.Position = UDim2.new(1, -130, 0.5, -16)
			actionBtn.Font = Enum.Font.GothamBold
			actionBtn.TextSize = 11
			actionBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
			actionBtn.ZIndex = 9
			actionBtn.Parent = card
			addCorner(actionBtn, 6)

			local isActive = (def.category == "King" and activeKing == itemId)
				or (def.category == "KeepVariant" and activeKeep == itemId)
				or ((def.category == "Weapon" or def.category == "Armor") and equipped[def.category] == itemId)

			if isActive then
				actionBtn.BackgroundColor3 = Color3.fromRGB(48, 146, 86)
				actionBtn.Text = "AKTİF"
				actionBtn.Active = false
			elseif owned then
				if def.category == "WorkerVariant" or def.category == "SoldierVariant" or def.category == "BuildingVariant" then
					actionBtn.BackgroundColor3 = Color3.fromRGB(46, 124, 118)
					actionBtn.Text = if lockedByMerge then string.format("SAHİP (M%d)", reqMerge) else "SAHİP"
					actionBtn.Active = false
				else
					actionBtn.BackgroundColor3 = Color3.fromRGB(54, 108, 184)
					actionBtn.Text = if def.category == "King" then "Kralı Seç" else "Kuşan"
					actionBtn.Activated:Connect(function()
						local ok, res
						if def.category == "King" then
							ok, res = pcall(function() return remotes.equipKing:InvokeServer(itemId) end)
						elseif def.category == "KeepVariant" then
							ok, res = pcall(function() return remotes.equipKeep:InvokeServer(itemId) end)
						else
							ok, res = pcall(function() return remotes.equipItem:InvokeServer(def.category, itemId) end)
						end
						if ok and res and res.ok then
							feedbackEvent:Fire({ ok = true, text = (def.displayName or def.name) .. " aktif edildi!" })
						else
							feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Aktif edilemedi" })
						end
					end)
				end
			else
				local cost = def.shardUnlockCost or 0
				if lockedByMerge then
					actionBtn.BackgroundColor3 = Color3.fromRGB(64, 68, 78)
					actionBtn.Text = string.format("Merge %d Gerekli", reqMerge)
					actionBtn.Active = false
				elseif cost > 0 then
					local canAfford = shards >= cost
					actionBtn.BackgroundColor3 = if canAfford then Color3.fromRGB(186, 134, 38) else Color3.fromRGB(58, 64, 78)
					actionBtn.Text = string.format("Aç (%d Parça)", cost)
					actionBtn.Activated:Connect(function()
						local reqId = HttpService:GenerateGUID(false)
						local civId = lastState and lastState.worldSession and lastState.worldSession.civilizationRunId or nil
						local ok, res = pcall(function() return remotes.unlockWithShards:InvokeServer(itemId, reqId, civId) end)
						if ok and res and res.ok then
							feedbackEvent:Fire({ ok = true, text = (def.displayName or def.name) .. " Parça ile açıldı!" })
						else
							feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Parça ile açılamadı" })
						end
					end)
				else
					actionBtn.BackgroundColor3 = Color3.fromRGB(58, 64, 78)
					actionBtn.Text = "Kilitli"
					actionBtn.Active = false
				end
			end
		end
	end

	for idx, t in ipairs(TABS) do
		local b = Instance.new("TextButton")
		b.Name = "Tab_" .. t.id
		b.Size = UDim2.new(tabW, -4, 1, 0)
		b.Position = UDim2.new((idx - 1) * tabW, 2, 0, 0)
		b.BackgroundColor3 = Color3.fromRGB(36, 44, 60)
		b.TextColor3 = Color3.fromRGB(242, 246, 255)
		b.Font = Enum.Font.GothamBold
		b.TextSize = 12
		b.Text = t.label
		b.ZIndex = 8
		b.Parent = tabBar
		addCorner(b, 6)
		b.Activated:Connect(function()
			activeTabId = t.id
			rebuildCards()
		end)
		tabButtons[t.id] = b
	end

	rollBtn.Activated:Connect(function()
		if rollBusy then
			return
		end
		rollBusy = true
		local activeTableId = getActiveView()
		local reqId = HttpService:GenerateGUID(false)
		local civId = lastState and lastState.worldSession and lastState.worldSession.civilizationRunId or nil
		local ok, res = pcall(function()
			return remotes.rollTable:InvokeServer(activeTableId, reqId, civId)
		end)
		rollBusy = false
		if ok and res and res.ok and res.roll then
			local r = res.roll
			local rarityDef = ContentCatalog.GetRarityDef(r.rarity or "Common")
			resultBanner.TextColor3 = rarityDef.color
			local msg = if r.isDuplicate
				then string.format("Tekrar: %s [%s] · +%d Parça", r.variantName, rarityDef.displayName, r.shardsGained or 10)
				else string.format("YENİ AÇILDI: %s [%s]!", r.variantName, rarityDef.displayName)
			resultBanner.Text = msg
			feedbackEvent:Fire({ ok = true, text = msg })
		else
			local errText = (res and res.reason) or "Roll başarısız"
			resultBanner.TextColor3 = Color3.fromRGB(255, 132, 132)
			resultBanner.Text = errText
			feedbackEvent:Fire({ ok = false, text = errText })
		end
	end)

	rebuildCards()

	return {
		Panel = panel,
		Refresh = function(state: any)
			lastState = state
			rebuildCards()
		end,
		Toggle = function()
			panel.Visible = not panel.Visible
			if panel.Visible then
				rebuildCards()
			end
		end,
		SetVisible = function(vis: boolean)
			panel.Visible = vis
			if vis then
				rebuildCards()
			end
		end,
		SelectTab = function(tabId: string)
			activeTabId = tabId
			rebuildCards()
		end,
	}
end

return CollectionUI
