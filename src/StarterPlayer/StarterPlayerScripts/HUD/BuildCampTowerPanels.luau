-- StarterPlayer/StarterPlayerScripts/HUD/BuildCampTowerPanels.luau
-- R2.2: Build panel (village/camp/tower placement & variants), contextual building actions (Upgrade, Demolish, Move, RelocatePendingCamp), CampPanel, and TowerPanel.
-- Reads/mutates shared client state exclusively through ctx.state (owned by HUDController).
-- Zero RemoteEvent listeners, zero RenderStepped/Heartbeat loops, never requires HUDController.

local BuildCampTowerPanels = {}

local HOUSE_VARIANT_ORDER = { "StandardHouse", "FamilyHouse", "MerchantHouse", "NobleHouse", "RoyalHouse" }
local LUMBER_VARIANT_ORDER = { "StandardLumberCamp", "ExpandedLumberCamp", "MasterLumberCamp" }
local MINING_VARIANT_ORDER = { "StandardMiningCamp", "ExpandedMiningCamp", "MasterMiningCamp" }
local TOWER_VARIANT_ORDER = { "StandardArcherTower", "WatchTower", "RapidFireTower", "HeavyArcherTower", "RoyalArcherTower" }
local MAGE_TOWER_VARIANT_ORDER = { "StandardMageTower", "FireMageTower", "FrostMageTower", "LightningMageTower", "RoyalMageTower" }

local THREAT_LABELS = {
	Safe = "Güvenli",
	Threatened = "Tehdit Altında",
	UnderAttack = "SALDIRI ALTINDA",
	Recovering = "Toparlanıyor",
}

function BuildCampTowerPanels.GetOwnedVariants(collection: { [string]: any }?, orderList: { string }, defaultId: string): { string }
	local col = collection or {}
	local owned = {}
	for _, vid in ipairs(orderList) do
		if vid == defaultId or col[vid] == true then
			table.insert(owned, vid)
		end
	end
	if #owned == 0 then
		table.insert(owned, defaultId)
	end
	return owned
end

function BuildCampTowerPanels.ComputeScaledBuildingCostStr(
	defId: string,
	variantId: string,
	Config: any,
	ContentCatalog: any,
	formatCost: ({ [string]: number }?) -> string
): string
	local base = Config.BUILDINGS[defId]
	if not base or type(base.cost) ~= "table" then
		return ""
	end
	local vDef = ContentCatalog.BUILDING_VARIANTS[variantId]
	local mult = (vDef and vDef.costMultiplier) or 1.0
	local scaled: { [string]: number } = {}
	for k, v in pairs(base.cost) do
		if type(v) == "number" and v > 0 then
			scaled[k] = math.max(1, math.round(v * mult))
		end
	end
	return formatCost(scaled)
end

local function buildContextButtons(ctx: any)
	local screenGui = ctx.screenGui
	local remotes = ctx.remotes
	local events = ctx.events
	local state = ctx.state
	local addCorner = ctx.helpers.addCorner
	local formatUpgradeCost = ctx.helpers.formatUpgradeCost
	local HttpService = ctx.services.HttpService

	-- Contextual [Yükselt Lv.2] button (shown when own Lv.1 House is selected)
	local upgradeBtn = Instance.new("TextButton")
	upgradeBtn.Name = "UpgradeHouseButton"
	upgradeBtn.Size = UDim2.new(0, 230, 0, 42)
	upgradeBtn.Position = UDim2.new(0, 12, 1, -106)
	upgradeBtn.BackgroundColor3 = Color3.fromRGB(58, 124, 214)
	upgradeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	upgradeBtn.Font = Enum.Font.GothamBold
	upgradeBtn.TextSize = 13
	upgradeBtn.Text = "Evi Yükselt Lv.2 (60 Odun, 25 Taş)"
	upgradeBtn.Visible = false
	upgradeBtn.Parent = screenGui
	addCorner(upgradeBtn, 8)

	-- G9.3-A Minimal confirmed demolition button (two-click confirm, 0 refund)
	local demolishBtn = Instance.new("TextButton")
	demolishBtn.Name = "DemolishBuildingButton"
	demolishBtn.Size = UDim2.new(0, 170, 0, 38)
	demolishBtn.Position = UDim2.new(0, 330, 1, -104)
	demolishBtn.BackgroundColor3 = Color3.fromRGB(168, 52, 52)
	demolishBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	demolishBtn.Font = Enum.Font.GothamBold
	demolishBtn.TextSize = 12
	demolishBtn.Text = "Binayı Yık (0 İade)"
	demolishBtn.Visible = false
	demolishBtn.Parent = screenGui
	addCorner(demolishBtn, 8)

	-- G9.3-B Minimal village building move toggle button
	local moveBldBtn = Instance.new("TextButton")
	moveBldBtn.Name = "MoveBuildingButton"
	moveBldBtn.Size = UDim2.new(0, 140, 0, 38)
	moveBldBtn.Position = UDim2.new(0, 508, 1, -104)
	moveBldBtn.BackgroundColor3 = Color3.fromRGB(52, 134, 168)
	moveBldBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	moveBldBtn.Font = Enum.Font.GothamBold
	moveBldBtn.TextSize = 12
	moveBldBtn.Text = "Binayı Taşı"
	moveBldBtn.Visible = false
	moveBldBtn.Parent = screenGui
	addCorner(moveBldBtn, 8)

	-- P1.1: Contextual button shown only when a saved camp is in pendingPlacement state
	local pendingCampBtn = Instance.new("TextButton")
	pendingCampBtn.Name = "RelocatePendingCampButton"
	pendingCampBtn.Size = UDim2.new(0, 240, 0, 36)
	pendingCampBtn.Position = UDim2.new(0, 12, 1, -150)
	pendingCampBtn.BackgroundColor3 = Color3.fromRGB(204, 132, 38)
	pendingCampBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	pendingCampBtn.Font = Enum.Font.GothamBold
	pendingCampBtn.TextSize = 12
	pendingCampBtn.Text = "Bekleyen Kampı Yerleştir"
	pendingCampBtn.Visible = false
	pendingCampBtn.Parent = screenGui
	addCorner(pendingCampBtn, 8)

	pendingCampBtn.Activated:Connect(function()
		if state.firstPendingCampId then
			events.buildModeEvent:Fire("RelocateCamp:" .. state.firstPendingCampId)
			events.feedbackEvent:Fire({ ok = true, text = "Bekleyen kampı kendi üretim bölgesinde boş bir noktaya tıkla" })
		end
	end)

	local function refreshUpgradeButton()
		if not state.selectedHouseId then
			upgradeBtn.Visible = false
			return
		end
		local det = state.currentState.buildingDetails and state.currentState.buildingDetails[state.selectedHouseId]
		if not det or det.level >= det.maxLevel or not det.nextUpgradeCost then
			upgradeBtn.Visible = false
			return
		end
		upgradeBtn.Visible = true
		local costStr = formatUpgradeCost(det.nextUpgradeCost)
		local goldHint = if (det.nextBaseGoldPerMin or 0) > 0
			then string.format(" · %d→%d Altın/dk", det.currentBaseGoldPerMin or 0, det.nextBaseGoldPerMin or 0)
			else ""
		upgradeBtn.Size = UDim2.new(0, 310, 0, 42)
		upgradeBtn.Text = string.format("Yükselt Lv.%d (%s%s)", det.level + 1, costStr, goldHint)
	end

	upgradeBtn.Activated:Connect(function()
		if not state.selectedHouseId then
			return
		end
		local hid = state.selectedHouseId
		local ok, res = pcall(function()
			return remotes.upgradeBuildingFunc:InvokeServer(hid)
		end)
		if ok and res and res.ok then
			local det = res.state and res.state.buildingDetails and res.state.buildingDetails[hid]
			local lvTxt = if det then ("Lv." .. tostring(det.level)) else "üst seviye"
			events.feedbackEvent:Fire({ ok = true, text = "Ev " .. lvTxt .. " seviyesine yükseltildi! (+2 Nüfus)" })
			refreshUpgradeButton()
		else
			events.feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Yükseltme başarısız" })
		end
	end)

	demolishBtn.Activated:Connect(function()
		if not state.selectedBuildingId then
			return
		end
		local bid = state.selectedBuildingId
		if state.pendingDemolishConfirmId ~= bid then
			state.pendingDemolishConfirmId = bid
			demolishBtn.Text = "Onayla: Yık (0 İade)"
			return
		end
		state.pendingDemolishConfirmId = nil
		demolishBtn.Text = "Binayı Yık (0 İade)"
		local reqId = "Dem_" .. HttpService:GenerateGUID(false)
		local civId = state.currentState and state.currentState.civilizationRunId or nil
		local ok, res = pcall(function()
			return remotes.demolishBuildingFunc:InvokeServer(bid, true, reqId, civId)
		end)
		if ok and res and res.ok then
			state.selectedBuildingId = nil
			state.selectedHouseId = nil
			state.pendingMoveBuildingId = nil
			demolishBtn.Visible = false
			moveBldBtn.Visible = false
			upgradeBtn.Visible = false
			events.feedbackEvent:Fire({ ok = true, text = "Bina yıkıldı (0 kaynak iadesi)" })
		else
			events.feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Yıkım başarısız" })
		end
	end)

	moveBldBtn.Activated:Connect(function()
		if not state.selectedBuildingId then
			return
		end
		if state.pendingMoveBuildingId == state.selectedBuildingId then
			state.pendingMoveBuildingId = nil
			moveBldBtn.Text = "Binayı Taşı"
			events.feedbackEvent:Fire({ ok = true, text = "Taşıma iptal edildi" })
		else
			state.pendingMoveBuildingId = state.selectedBuildingId
			moveBldBtn.Text = "Hedef Hücreye Tıkla"
			events.feedbackEvent:Fire({ ok = true, text = "Binayı taşımak için köyünde boş bir hücreye tıkla" })
		end
	end)

	events.cellSelectedEvent.Event:Connect(function(sel)
		if state.pendingMoveBuildingId and sel and sel.isOwnPlot and type(sel.gx) == "number" and type(sel.gz) == "number" then
			local moveId = state.pendingMoveBuildingId
			state.pendingMoveBuildingId = nil
			moveBldBtn.Text = "Binayı Taşı"
			local civId = state.currentState and state.currentState.civilizationRunId or nil
			local ok, res = pcall(function()
				return remotes.moveBuildingFunc:InvokeServer(moveId, sel.gx, sel.gz, civId)
			end)
			if ok and res and res.ok then
				events.feedbackEvent:Fire({ ok = true, text = string.format("Bina (%d, %d) konumuna taşındı!", sel.gx, sel.gz) })
			else
				events.feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Taşıma başarısız" })
			end
			return
		end
		upgradeBtn.Visible = false
		demolishBtn.Visible = false
		moveBldBtn.Visible = false
		state.selectedHouseId = nil
		state.selectedBuildingId = nil
		state.pendingDemolishConfirmId = nil
		state.pendingMoveBuildingId = nil
		demolishBtn.Text = "Binayı Yık (0 İade)"
		moveBldBtn.Text = "Binayı Taşı"
		if not sel then
			ctx.helpers.setInfoText("Hücre seçmek için plot'a tıkla", Color3.fromRGB(226, 232, 240))
			return
		end
		if sel.isOwnPlot and sel.cellKind == "Building" and sel.cellId and sel.cellId ~= "Keep" then
			state.selectedBuildingId = sel.cellId
			demolishBtn.Visible = true
			moveBldBtn.Visible = true
			if string.sub(sel.cellId, 1, 6) == "House_" then
				state.selectedHouseId = sel.cellId
				refreshUpgradeButton()
			end
		end
		local ownerTag = if sel.isOwnPlot
			then "Kendi Köyün"
			elseif sel.ownerName ~= "" then (sel.ownerName .. " Köyü")
			else "Boş Arazi"
		local statusTag = sel.cellStatus or "Boş"
		local det = sel.cellId and state.currentState.buildingDetails and state.currentState.buildingDetails[sel.cellId]
		local incomeTag = ""
		if det and (det.currentBaseGoldPerMin or 0) > 0 then
			local pg = state.currentState.passiveGold or {}
			if pg.taxationUnlocked then
				incomeTag = string.format(" · +%.1f Altın/dk", det.currentGoldPerMin or 0)
			else
				incomeTag = string.format(" · %d Altın/dk (Vergi Kapalı)", det.currentBaseGoldPerMin or 0)
			end
		end
		ctx.helpers.setInfoText(
			string.format("Plot #%d · (%d, %d) · %s%s · %s", sel.plotId, sel.gx, sel.gz, statusTag, incomeTag, ownerTag),
			Color3.fromRGB(226, 232, 240)
		)
	end)

	local function refreshPendingCampButton()
		state.firstPendingCampId = nil
		for _, c in ipairs(state.currentState.camps or {}) do
			if c.pendingPlacement then
				state.firstPendingCampId = c.id
				pendingCampBtn.Text = "Bekleyen Kampı Yerleştir: " .. tostring(c.name)
				break
			end
		end
		pendingCampBtn.Visible = (state.firstPendingCampId ~= nil)
	end

	return refreshUpgradeButton, refreshPendingCampButton
end

local function buildBuildPanel(ctx: any)
	local screenGui = ctx.screenGui
	local Config = ctx.shared.Config
	local ContentCatalog = ctx.shared.ContentCatalog
	local events = ctx.events
	local state = ctx.state
	local addCorner = ctx.helpers.addCorner
	local formatUpgradeCost = ctx.helpers.formatUpgradeCost

	local buildPanel = Instance.new("Frame")
	buildPanel.Name = "BuildPanel"
	buildPanel.Size = UDim2.new(0, 316, 0, 474)
	buildPanel.Position = UDim2.new(1, -328, 1, -540)
	buildPanel.BackgroundColor3 = Color3.fromRGB(22, 28, 38)
	buildPanel.BackgroundTransparency = 0.12
	buildPanel.Visible = false
	buildPanel.Parent = screenGui
	addCorner(buildPanel, 10)

	local buildBtn = Instance.new("TextButton")
	buildBtn.Name = "BuildToggleButton"
	buildBtn.Size = UDim2.new(0, 116, 0, 46)
	buildBtn.Position = UDim2.new(1, -276, 1, -58)
	buildBtn.BackgroundColor3 = Color3.fromRGB(48, 156, 92)
	buildBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	buildBtn.Font = Enum.Font.GothamBold
	buildBtn.TextSize = 16
	buildBtn.Text = "İnşa"
	buildBtn.Parent = screenGui
	addCorner(buildBtn, 10)

	buildBtn.Activated:Connect(function()
		if ctx.panels.closeWorkerPanel then ctx.panels.closeWorkerPanel() end
		if ctx.panels.closeArmyPanel then ctx.panels.closeArmyPanel() end
		buildPanel.Visible = not buildPanel.Visible
		if not buildPanel.Visible then
			events.buildModeEvent:Fire(nil)
		end
	end)

	local houseVarBtn = Instance.new("TextButton")
	houseVarBtn.Name = "HouseVariantSelectButton"
	houseVarBtn.Size = UDim2.new(1, -16, 0, 24)
	houseVarBtn.Position = UDim2.new(0, 8, 0, 6)
	houseVarBtn.BackgroundColor3 = Color3.fromRGB(48, 66, 92)
	houseVarBtn.TextColor3 = Color3.fromRGB(238, 244, 255)
	houseVarBtn.Font = Enum.Font.GothamBold
	houseVarBtn.TextSize = 10
	houseVarBtn.Text = "Ev Türü: Standart Ev (Değiştir)"
	houseVarBtn.Parent = buildPanel
	addCorner(houseVarBtn, 6)

	local houseDef = Config.BUILDINGS.House
	local houseBtn = Instance.new("TextButton")
	houseBtn.Name = "BuildHouseButton"
	houseBtn.Size = UDim2.new(1, -16, 0, 36)
	houseBtn.Position = UDim2.new(0, 8, 0, 34)
	houseBtn.BackgroundColor3 = Color3.fromRGB(48, 156, 92)
	houseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	houseBtn.Font = Enum.Font.GothamBold
	houseBtn.TextSize = 11
	houseBtn.Text = string.format("Ev (%d Odun, %d Taş · +%d Nüfus)", houseDef.cost.Wood, houseDef.cost.Stone, houseDef.populationBonus)
	houseBtn.Parent = buildPanel
	addCorner(houseBtn, 8)

	local barracksDef = Config.BUILDINGS.Barracks
	local barracksBtn = Instance.new("TextButton")
	barracksBtn.Name = "BuildBarracksButton"
	barracksBtn.Size = UDim2.new(1, -16, 0, 34)
	barracksBtn.Position = UDim2.new(0, 8, 0, 74)
	barracksBtn.BackgroundColor3 = Color3.fromRGB(168, 56, 56)
	barracksBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	barracksBtn.Font = Enum.Font.GothamBold
	barracksBtn.TextSize = 12
	barracksBtn.Text = string.format("Kışla (%d Odun, %d Taş)", barracksDef.cost.Wood, barracksDef.cost.Stone)
	barracksBtn.Parent = buildPanel
	addCorner(barracksBtn, 8)

	local stableDef = Config.BUILDINGS.Stable
	local stableBtn = Instance.new("TextButton")
	stableBtn.Name = "BuildStableButton"
	stableBtn.Size = UDim2.new(1, -16, 0, 32)
	stableBtn.Position = UDim2.new(0, 8, 0, 112)
	stableBtn.BackgroundColor3 = Color3.fromRGB(168, 122, 46)
	stableBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	stableBtn.Font = Enum.Font.GothamBold
	stableBtn.TextSize = 11
	stableBtn.Text = string.format("Ahır 0/%d (%dO, %dT · Merge 1)", stableDef.maxCount, stableDef.cost.Wood, stableDef.cost.Stone)
	stableBtn.Parent = buildPanel
	addCorner(stableBtn, 8)
	stableBtn.Activated:Connect(function()
		events.buildModeEvent:Fire("Stable")
		events.feedbackEvent:Fire({ ok = true, text = "Köyünde 2x2 boş alana tıkla (Ahır — Merge 1 gerekli)" })
	end)

	local archeryDef = Config.BUILDINGS.ArcheryRange
	local archeryRangeBtn = Instance.new("TextButton")
	archeryRangeBtn.Name = "BuildArcheryRangeButton"
	archeryRangeBtn.Size = UDim2.new(1, -16, 0, 30)
	archeryRangeBtn.Position = UDim2.new(0, 8, 0, 146)
	archeryRangeBtn.BackgroundColor3 = Color3.fromRGB(54, 138, 82)
	archeryRangeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	archeryRangeBtn.Font = Enum.Font.GothamBold
	archeryRangeBtn.TextSize = 11
	archeryRangeBtn.Text = string.format("Okçu Eğitim Merkezi 0/%d (%dO, %dT · Merge 2)", archeryDef.maxCount, archeryDef.cost.Wood, archeryDef.cost.Stone)
	archeryRangeBtn.Parent = buildPanel
	addCorner(archeryRangeBtn, 8)
	archeryRangeBtn.Activated:Connect(function()
		events.buildModeEvent:Fire("ArcheryRange")
		events.feedbackEvent:Fire({ ok = true, text = "Köyünde 2x2 boş alana tıkla (Okçu Eğitim Merkezi — Merge 2 gerekli)" })
	end)

	local mageAcadDef = Config.BUILDINGS.MageAcademy
	local mageAcademyBtn = Instance.new("TextButton")
	mageAcademyBtn.Name = "BuildMageAcademyButton"
	mageAcademyBtn.Size = UDim2.new(1, -16, 0, 30)
	mageAcademyBtn.Position = UDim2.new(0, 8, 0, 180)
	mageAcademyBtn.BackgroundColor3 = Color3.fromRGB(116, 62, 186)
	mageAcademyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	mageAcademyBtn.Font = Enum.Font.GothamBold
	mageAcademyBtn.TextSize = 11
	mageAcademyBtn.Text = string.format("Büyücü Akademisi 0/%d (%dO,%dT,%dA · M3)", mageAcadDef.maxCount, mageAcadDef.cost.Wood, mageAcadDef.cost.Stone, mageAcadDef.cost.Gold)
	mageAcademyBtn.Parent = buildPanel
	addCorner(mageAcademyBtn, 8)
	mageAcademyBtn.Activated:Connect(function()
		events.buildModeEvent:Fire("MageAcademy")
		events.feedbackEvent:Fire({ ok = true, text = "Köyünde 2x2 boş alana tıkla (Büyücü Akademisi — Merge 3 gerekli)" })
	end)

	local lumberVarBtn = Instance.new("TextButton")
	lumberVarBtn.Name = "LumberCampVariantSelectButton"
	lumberVarBtn.Size = UDim2.new(1, -16, 0, 20)
	lumberVarBtn.Position = UDim2.new(0, 8, 0, 214)
	lumberVarBtn.BackgroundColor3 = Color3.fromRGB(42, 74, 52)
	lumberVarBtn.TextColor3 = Color3.fromRGB(235, 250, 238)
	lumberVarBtn.Font = Enum.Font.GothamBold
	lumberVarBtn.TextSize = 10
	lumberVarBtn.Text = "Oduncu Türü: Standart Oduncu Kampı"
	lumberVarBtn.Parent = buildPanel
	addCorner(lumberVarBtn, 6)

	local lumberDef = Config.BUILDINGS.LumberCamp
	local lumberBtn = Instance.new("TextButton")
	lumberBtn.Name = "BuildLumberCampButton"
	lumberBtn.Size = UDim2.new(1, -16, 0, 30)
	lumberBtn.Position = UDim2.new(0, 8, 0, 237)
	lumberBtn.BackgroundColor3 = Color3.fromRGB(54, 128, 66)
	lumberBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	lumberBtn.Font = Enum.Font.GothamBold
	lumberBtn.TextSize = 11
	lumberBtn.Text = string.format("Oduncu Kampı (%dO, %dT · Orman)", lumberDef.cost.Wood, lumberDef.cost.Stone)
	lumberBtn.Parent = buildPanel
	addCorner(lumberBtn, 8)
	lumberBtn.Activated:Connect(function()
		events.buildModeEvent:Fire({ defId = "LumberCamp", variantId = state.selectedLumberVariantId })
		events.feedbackEvent:Fire({ ok = true, text = "Ortak Orman'da boş bir noktaya tıkla (Oduncu Kampı)" })
	end)

	local miningVarBtn = Instance.new("TextButton")
	miningVarBtn.Name = "MiningCampVariantSelectButton"
	miningVarBtn.Size = UDim2.new(1, -16, 0, 20)
	miningVarBtn.Position = UDim2.new(0, 8, 0, 271)
	miningVarBtn.BackgroundColor3 = Color3.fromRGB(48, 64, 92)
	miningVarBtn.TextColor3 = Color3.fromRGB(235, 242, 255)
	miningVarBtn.Font = Enum.Font.GothamBold
	miningVarBtn.TextSize = 10
	miningVarBtn.Text = "Madenci Türü: Standart Madenci Kampı"
	miningVarBtn.Parent = buildPanel
	addCorner(miningVarBtn, 6)

	local miningDef = Config.BUILDINGS.MiningCamp
	local miningBtn = Instance.new("TextButton")
	miningBtn.Name = "BuildMiningCampButton"
	miningBtn.Size = UDim2.new(1, -16, 0, 30)
	miningBtn.Position = UDim2.new(0, 8, 0, 294)
	miningBtn.BackgroundColor3 = Color3.fromRGB(72, 100, 142)
	miningBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	miningBtn.Font = Enum.Font.GothamBold
	miningBtn.TextSize = 11
	miningBtn.Text = string.format("Madenci Kampı (%dO, %dT · Maden)", miningDef.cost.Wood, miningDef.cost.Stone)
	miningBtn.Parent = buildPanel
	addCorner(miningBtn, 8)
	miningBtn.Activated:Connect(function()
		events.buildModeEvent:Fire({ defId = "MiningCamp", variantId = state.selectedMiningVariantId })
		events.feedbackEvent:Fire({ ok = true, text = "Ortak Maden'de boş bir noktaya tıkla (Madenci Kampı)" })
	end)

	local towerVarBtn = Instance.new("TextButton")
	towerVarBtn.Name = "ArcherTowerVariantSelectButton"
	towerVarBtn.Size = UDim2.new(1, -16, 0, 20)
	towerVarBtn.Position = UDim2.new(0, 8, 0, 328)
	towerVarBtn.BackgroundColor3 = Color3.fromRGB(64, 52, 88)
	towerVarBtn.TextColor3 = Color3.fromRGB(240, 236, 255)
	towerVarBtn.Font = Enum.Font.GothamBold
	towerVarBtn.TextSize = 10
	towerVarBtn.Text = "Okçu Kulesi: Standart Okçu Kulesi"
	towerVarBtn.Parent = buildPanel
	addCorner(towerVarBtn, 6)

	local towerDef = Config.BUILDINGS.ArcherTower
	local towerBtn = Instance.new("TextButton")
	towerBtn.Name = "BuildArcherTowerButton"
	towerBtn.Size = UDim2.new(1, -16, 0, 30)
	towerBtn.Position = UDim2.new(0, 8, 0, 351)
	towerBtn.BackgroundColor3 = Color3.fromRGB(116, 86, 154)
	towerBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	towerBtn.Font = Enum.Font.GothamBold
	towerBtn.TextSize = 11
	towerBtn.Text = string.format("Okçu Kulesi 0/%d (%dO, %dT · Merge 2)", towerDef.maxCount, towerDef.cost.Wood, towerDef.cost.Stone)
	towerBtn.Parent = buildPanel
	addCorner(towerBtn, 8)
	towerBtn.Activated:Connect(function()
		local tDef = ContentCatalog.BUILDING_VARIANTS[state.selectedTowerVariantId] or ContentCatalog.BUILDING_VARIANTS.StandardArcherTower
		events.buildModeEvent:Fire({ defId = "ArcherTower", variantId = state.selectedTowerVariantId })
		events.feedbackEvent:Fire({ ok = true, text = string.format("Kampının yakınına %s yerleştirmek için tıkla (Merge 2 gerekli)", tDef.displayName or "Okçu Kulesi") })
	end)

	local mageTowerVarBtn = Instance.new("TextButton")
	mageTowerVarBtn.Name = "MageTowerVariantSelectButton"
	mageTowerVarBtn.Size = UDim2.new(1, -16, 0, 20)
	mageTowerVarBtn.Position = UDim2.new(0, 8, 0, 385)
	mageTowerVarBtn.BackgroundColor3 = Color3.fromRGB(78, 46, 114)
	mageTowerVarBtn.TextColor3 = Color3.fromRGB(244, 234, 255)
	mageTowerVarBtn.Font = Enum.Font.GothamBold
	mageTowerVarBtn.TextSize = 10
	mageTowerVarBtn.Text = "Büyü Kulesi: Standart Büyü Kulesi"
	mageTowerVarBtn.Parent = buildPanel
	addCorner(mageTowerVarBtn, 6)

	local mageTowerDef = Config.BUILDINGS.MageTower
	local mageTowerBtn = Instance.new("TextButton")
	mageTowerBtn.Name = "BuildMageTowerButton"
	mageTowerBtn.Size = UDim2.new(1, -16, 0, 30)
	mageTowerBtn.Position = UDim2.new(0, 8, 0, 408)
	mageTowerBtn.BackgroundColor3 = Color3.fromRGB(132, 68, 204)
	mageTowerBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	mageTowerBtn.Font = Enum.Font.GothamBold
	mageTowerBtn.TextSize = 11
	mageTowerBtn.Text = string.format("Büyü Kulesi 0/%d (%dO,%dT,%dA · M3)", mageTowerDef.maxCount, mageTowerDef.cost.Wood, mageTowerDef.cost.Stone, mageTowerDef.cost.Gold)
	mageTowerBtn.Parent = buildPanel
	addCorner(mageTowerBtn, 8)
	mageTowerBtn.Activated:Connect(function()
		local mtDef = ContentCatalog.BUILDING_VARIANTS[state.selectedMageTowerVariantId] or ContentCatalog.BUILDING_VARIANTS.StandardMageTower
		events.buildModeEvent:Fire({ defId = "MageTower", variantId = state.selectedMageTowerVariantId })
		events.feedbackEvent:Fire({ ok = true, text = string.format("Kampının yakınına %s yerleştirmek için tıkla (Merge 3 gerekli)", mtDef.displayName or "Büyü Kulesi") })
	end)

	local cancelBtn = Instance.new("TextButton")
	cancelBtn.Name = "CancelBuildButton"
	cancelBtn.Size = UDim2.new(1, -16, 0, 26)
	cancelBtn.Position = UDim2.new(0, 8, 0, 442)
	cancelBtn.BackgroundColor3 = Color3.fromRGB(92, 98, 112)
	cancelBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	cancelBtn.Font = Enum.Font.GothamSemibold
	cancelBtn.TextSize = 12
	cancelBtn.Text = "İptal (ESC)"
	cancelBtn.Parent = buildPanel
	addCorner(cancelBtn, 8)

	barracksBtn.Activated:Connect(function()
		events.buildModeEvent:Fire("Barracks")
		ctx.helpers.setInfoText("İnşaat modu: Kışla yerleştirmek için boş bir hücreye tıkla", Color3.fromRGB(255, 196, 160))
	end)

	houseBtn.Activated:Connect(function()
		local hDef = ContentCatalog.BUILDING_VARIANTS[state.selectedHouseVariantId] or ContentCatalog.BUILDING_VARIANTS.StandardHouse
		events.buildModeEvent:Fire({ defId = "House", variantId = state.selectedHouseVariantId })
		ctx.helpers.setInfoText(
			string.format("İnşaat modu: %s yerleştirmek için boş bir hücreye tıkla", hDef.displayName or "Ev"),
			Color3.fromRGB(160, 235, 180)
		)
	end)

	cancelBtn.Activated:Connect(function()
		buildPanel.Visible = false
		events.buildModeEvent:Fire(nil)
		ctx.helpers.setInfoText("İnşaat modu kapatıldı", Color3.fromRGB(226, 232, 240))
	end)

	events.buildModeEvent.Event:Connect(function(defId)
		if not defId then
			buildPanel.Visible = false
		end
	end)

	local function refreshBuildCounts()
		local st = state.currentState
		local bc = st.buildingCounts
		local curMergeLvl = (st.persistentProfile and st.persistentProfile.mergeCount) or 0
		if bc then
			houseBtn.Text = string.format("Ev %d/%d (%dO, %dT · +%d Nüf)", bc.House or 0, bc.HouseCap or 3, houseDef.cost.Wood, houseDef.cost.Stone, houseDef.populationBonus)
			barracksBtn.Text = string.format("Kışla %d/%d (%dO, %dT)", bc.Barracks or 0, bc.BarracksCap or 1, barracksDef.cost.Wood, barracksDef.cost.Stone)
			local stableTag = if curMergeLvl >= 1 then string.format("%d/%d", bc.Stable or 0, bc.StableCap or 1) else "Kilitli: Merge 1"
			stableBtn.BackgroundColor3 = if curMergeLvl >= 1 then Color3.fromRGB(168, 122, 46) else Color3.fromRGB(64, 68, 78)
			stableBtn.Text = string.format("Ahır [%s] (%dO, %dT · +3 Ordu)", stableTag, stableDef.cost.Wood, stableDef.cost.Stone)
			local archTag = if curMergeLvl >= 2 then string.format("%d/%d", bc.ArcheryRange or 0, bc.ArcheryRangeCap or 1) else "Kilitli: Merge 2"
			archeryRangeBtn.BackgroundColor3 = if curMergeLvl >= 2 then Color3.fromRGB(54, 138, 82) else Color3.fromRGB(64, 68, 78)
			archeryRangeBtn.Text = string.format("Okçu Eğitim [%s] (%dO, %dT · +4 Ordu)", archTag, archeryDef.cost.Wood, archeryDef.cost.Stone)
			local mageAcadTag = if curMergeLvl >= 3 then string.format("%d/%d", bc.MageAcademy or 0, bc.MageAcademyCap or 1) else "Kilitli: Merge 3"
			mageAcademyBtn.BackgroundColor3 = if curMergeLvl >= 3 then Color3.fromRGB(116, 62, 186) else Color3.fromRGB(64, 68, 78)
			mageAcademyBtn.Text = string.format("Büyücü Akad. [%s] (%dO,%dT,%dA · +3 Ordu)", mageAcadTag, mageAcadDef.cost.Wood, mageAcadDef.cost.Stone, mageAcadDef.cost.Gold)
			local towerTag = if curMergeLvl >= 2 then string.format("%d/%d", bc.ArcherTower or 0, bc.ArcherTowerCap or 2) else "Kilitli: Merge 2"
			towerBtn.BackgroundColor3 = if curMergeLvl >= 2 then Color3.fromRGB(116, 86, 154) else Color3.fromRGB(64, 68, 78)
			towerBtn.Text = string.format("Okçu Kulesi [%s] (%dO, %dT)", towerTag, towerDef.cost.Wood, towerDef.cost.Stone)
		end
	end

	local function refreshBuildingVariantUI()
		local st = state.currentState
		local col = st.rng and st.rng.collection
		local bc = st.buildingCounts or {}
		local curMergeLvl = (st.persistentProfile and st.persistentProfile.mergeCount) or 0

		local function costStr(defId: string, vid: string): string
			return BuildCampTowerPanels.ComputeScaledBuildingCostStr(defId, vid, Config, ContentCatalog, formatUpgradeCost)
		end

		-- House
		local ownedH = BuildCampTowerPanels.GetOwnedVariants(col, HOUSE_VARIANT_ORDER, "StandardHouse")
		local hOk = false
		for _, vid in ipairs(ownedH) do if vid == state.selectedHouseVariantId then hOk = true; break end end
		if not hOk then state.selectedHouseVariantId = "StandardHouse" end
		local hDef = ContentCatalog.BUILDING_VARIANTS[state.selectedHouseVariantId] or ContentCatalog.BUILDING_VARIANTS.StandardHouse
		local hPop = (houseDef.populationBonus or 2) + ((hDef.modifiers and hDef.modifiers.populationBonus) or 0)
		local hGoldBase = 5 * (1 + ((hDef.modifiers and hDef.modifiers.passiveGoldBonus) or 0))
		houseVarBtn.Text = string.format("Ev: %s [%s] (%d Sahip)", hDef.displayName or hDef.name, ContentCatalog.GetRarityDef(hDef.rarity).displayName, #ownedH)
		houseBtn.Text = string.format("%s %d/%d (%s · +%dN · %.1fA/dk)", hDef.shortName or "Ev", bc.House or 0, bc.HouseCap or 3, costStr("House", state.selectedHouseVariantId), hPop, hGoldBase)

		-- LumberCamp
		local ownedL = BuildCampTowerPanels.GetOwnedVariants(col, LUMBER_VARIANT_ORDER, "StandardLumberCamp")
		local lOk = false
		for _, vid in ipairs(ownedL) do if vid == state.selectedLumberVariantId then lOk = true; break end end
		if not lOk then state.selectedLumberVariantId = "StandardLumberCamp" end
		local lDef = ContentCatalog.BUILDING_VARIANTS[state.selectedLumberVariantId] or ContentCatalog.BUILDING_VARIANTS.StandardLumberCamp
		local lCap = (lumberDef.workerCapacity or 3) + ((lDef.modifiers and lDef.modifiers.workerCapacityBonus) or 0)
		lumberVarBtn.Text = string.format("Oduncu: %s (%d Sahip)", lDef.displayName or lDef.name, #ownedL)
		lumberBtn.Text = string.format("%s (%s · %d İşçi · %s)", lDef.shortName or "Oduncu", costStr("LumberCamp", state.selectedLumberVariantId), lCap, lDef.bonusText or "")

		-- MiningCamp
		local ownedM = BuildCampTowerPanels.GetOwnedVariants(col, MINING_VARIANT_ORDER, "StandardMiningCamp")
		local mOk = false
		for _, vid in ipairs(ownedM) do if vid == state.selectedMiningVariantId then mOk = true; break end end
		if not mOk then state.selectedMiningVariantId = "StandardMiningCamp" end
		local mDef = ContentCatalog.BUILDING_VARIANTS[state.selectedMiningVariantId] or ContentCatalog.BUILDING_VARIANTS.StandardMiningCamp
		local mCap = (miningDef.workerCapacity or 3) + ((mDef.modifiers and mDef.modifiers.workerCapacityBonus) or 0)
		miningVarBtn.Text = string.format("Madenci: %s (%d Sahip)", mDef.displayName or mDef.name, #ownedM)
		miningBtn.Text = string.format("%s (%s · %d İşçi · %s)", mDef.shortName or "Madenci", costStr("MiningCamp", state.selectedMiningVariantId), mCap, mDef.bonusText or "")

		-- ArcherTower (M2.2)
		local ownedT = BuildCampTowerPanels.GetOwnedVariants(col, TOWER_VARIANT_ORDER, "StandardArcherTower")
		local tOk = false
		for _, vid in ipairs(ownedT) do if vid == state.selectedTowerVariantId then tOk = true; break end end
		if not tOk then state.selectedTowerVariantId = "StandardArcherTower" end
		local tDef = ContentCatalog.BUILDING_VARIANTS[state.selectedTowerVariantId] or ContentCatalog.BUILDING_VARIANTS.StandardArcherTower
		local tRange = math.round((towerDef.towerRange or 24) * (1 + ((tDef.modifiers and tDef.modifiers.rangeBonus) or 0)) * 10) / 10
		towerVarBtn.Text = string.format("Okçu Kulesi: %s (%d · %.1fM)", tDef.displayName or tDef.name, #ownedT, tRange)
		local towerTag = if curMergeLvl >= 2 then string.format("%d/%d", bc.ArcherTower or 0, bc.ArcherTowerCap or 2) else "Kilitli: Merge 2"
		towerBtn.BackgroundColor3 = if curMergeLvl >= 2 then Color3.fromRGB(116, 86, 154) else Color3.fromRGB(64, 68, 78)
		towerBtn.Text = string.format("%s [%s] (%s · %s)", tDef.shortName or "Kule", towerTag, costStr("ArcherTower", state.selectedTowerVariantId), tDef.bonusText or "")

		-- MageTower (M3.2)
		local ownedMT = BuildCampTowerPanels.GetOwnedVariants(col, MAGE_TOWER_VARIANT_ORDER, "StandardMageTower")
		local mtOk = false
		for _, vid in ipairs(ownedMT) do if vid == state.selectedMageTowerVariantId then mtOk = true; break end end
		if not mtOk then state.selectedMageTowerVariantId = "StandardMageTower" end
		local mtDef = ContentCatalog.BUILDING_VARIANTS[state.selectedMageTowerVariantId] or ContentCatalog.BUILDING_VARIANTS.StandardMageTower
		local mtRange = math.round((mageTowerDef.towerRange or 22) * (1 + ((mtDef.modifiers and mtDef.modifiers.rangeBonus) or 0)) * 10) / 10
		mageTowerVarBtn.Text = string.format("Büyü Kulesi: %s (%d · %.1fM)", mtDef.displayName or mtDef.name, #ownedMT, mtRange)
		local mtTag = if curMergeLvl >= 3 then string.format("%d/%d", bc.MageTower or 0, bc.MageTowerCap or 2) else "Kilitli: Merge 3"
		mageTowerBtn.BackgroundColor3 = if curMergeLvl >= 3 then Color3.fromRGB(132, 68, 204) else Color3.fromRGB(64, 68, 78)
		mageTowerBtn.Text = string.format("%s [%s] (%s · %s)", mtDef.shortName or "Büyü K.", mtTag, costStr("MageTower", state.selectedMageTowerVariantId), mtDef.bonusText or "")
	end

	houseVarBtn.Activated:Connect(function()
		local owned = BuildCampTowerPanels.GetOwnedVariants(state.currentState.rng and state.currentState.rng.collection, HOUSE_VARIANT_ORDER, "StandardHouse")
		if #owned <= 1 then
			events.feedbackEvent:Fire({ ok = true, text = "Koleksiyon > Binalar > Evler sekmesinden yeni ev varyantı açabilirsin" })
			return
		end
		for i, vid in ipairs(owned) do
			if vid == state.selectedHouseVariantId then state.selectedHouseVariantId = owned[(i % #owned) + 1]; break end
		end
		refreshBuildingVariantUI()
	end)

	lumberVarBtn.Activated:Connect(function()
		local owned = BuildCampTowerPanels.GetOwnedVariants(state.currentState.rng and state.currentState.rng.collection, LUMBER_VARIANT_ORDER, "StandardLumberCamp")
		if #owned <= 1 then
			events.feedbackEvent:Fire({ ok = true, text = "Koleksiyon > Binalar > Oduncu Kampı sekmesinden varyant açabilirsin" })
			return
		end
		for i, vid in ipairs(owned) do
			if vid == state.selectedLumberVariantId then state.selectedLumberVariantId = owned[(i % #owned) + 1]; break end
		end
		refreshBuildingVariantUI()
	end)

	miningVarBtn.Activated:Connect(function()
		local owned = BuildCampTowerPanels.GetOwnedVariants(state.currentState.rng and state.currentState.rng.collection, MINING_VARIANT_ORDER, "StandardMiningCamp")
		if #owned <= 1 then
			events.feedbackEvent:Fire({ ok = true, text = "Koleksiyon > Binalar > Madenci Kampı sekmesinden varyant açabilirsin" })
			return
		end
		for i, vid in ipairs(owned) do
			if vid == state.selectedMiningVariantId then state.selectedMiningVariantId = owned[(i % #owned) + 1]; break end
		end
		refreshBuildingVariantUI()
	end)

	towerVarBtn.Activated:Connect(function()
		local owned = BuildCampTowerPanels.GetOwnedVariants(state.currentState.rng and state.currentState.rng.collection, TOWER_VARIANT_ORDER, "StandardArcherTower")
		if #owned <= 1 then
			events.feedbackEvent:Fire({ ok = true, text = "Koleksiyon > Binalar > Okçu Kulesi (M2) sekmesinden varyant açabilirsin" })
			return
		end
		for i, vid in ipairs(owned) do
			if vid == state.selectedTowerVariantId then state.selectedTowerVariantId = owned[(i % #owned) + 1]; break end
		end
		refreshBuildingVariantUI()
	end)

	mageTowerVarBtn.Activated:Connect(function()
		local owned = BuildCampTowerPanels.GetOwnedVariants(state.currentState.rng and state.currentState.rng.collection, MAGE_TOWER_VARIANT_ORDER, "StandardMageTower")
		if #owned <= 1 then
			events.feedbackEvent:Fire({ ok = true, text = "Koleksiyon > Binalar > Büyü Kulesi (M3) sekmesinden varyant açabilirsin" })
			return
		end
		for i, vid in ipairs(owned) do
			if vid == state.selectedMageTowerVariantId then state.selectedMageTowerVariantId = owned[(i % #owned) + 1]; break end
		end
		refreshBuildingVariantUI()
	end)

	return buildPanel, refreshBuildCounts, refreshBuildingVariantUI
end

local function buildCampAndTowerPanels(ctx: any)
	local screenGui = ctx.screenGui
	local Config = ctx.shared.Config
	local remotes = ctx.remotes
	local events = ctx.events
	local state = ctx.state
	local addCorner = ctx.helpers.addCorner

	-- W3/W4 Camp Management & Defense Panel
	local campPanel = Instance.new("Frame")
	campPanel.Name = "CampPanel"
	campPanel.Size = UDim2.new(0, 290, 0, 274)
	campPanel.Position = UDim2.new(0, 12, 1, -338)
	campPanel.BackgroundColor3 = Color3.fromRGB(22, 28, 38)
	campPanel.BackgroundTransparency = 0.1
	campPanel.Visible = false
	campPanel.Parent = screenGui
	addCorner(campPanel, 10)

	local campTitleLabel = Instance.new("TextLabel")
	campTitleLabel.Size = UDim2.new(1, -16, 0, 24)
	campTitleLabel.Position = UDim2.new(0, 8, 0, 8)
	campTitleLabel.BackgroundTransparency = 1
	campTitleLabel.TextXAlignment = Enum.TextXAlignment.Left
	campTitleLabel.Font = Enum.Font.GothamBold
	campTitleLabel.TextSize = 14
	campTitleLabel.TextColor3 = Color3.fromRGB(245, 248, 255)
	campTitleLabel.Text = "Üretim Kampı"
	campTitleLabel.Parent = campPanel

	local campStatsLabel = Instance.new("TextLabel")
	campStatsLabel.Name = "CampStatsLabel"
	campStatsLabel.Size = UDim2.new(1, -16, 0, 48)
	campStatsLabel.Position = UDim2.new(0, 8, 0, 32)
	campStatsLabel.BackgroundTransparency = 1
	campStatsLabel.TextXAlignment = Enum.TextXAlignment.Left
	campStatsLabel.TextWrapped = true
	campStatsLabel.Font = Enum.Font.GothamSemibold
	campStatsLabel.TextSize = 11
	campStatsLabel.TextColor3 = Color3.fromRGB(210, 224, 240)
	campStatsLabel.Text = ""
	campStatsLabel.Parent = campPanel

	local campDefenseLabel = Instance.new("TextLabel")
	campDefenseLabel.Name = "CampDefenseLabel"
	campDefenseLabel.Size = UDim2.new(1, -16, 0, 56)
	campDefenseLabel.Position = UDim2.new(0, 8, 0, 82)
	campDefenseLabel.BackgroundTransparency = 1
	campDefenseLabel.TextXAlignment = Enum.TextXAlignment.Left
	campDefenseLabel.TextWrapped = true
	campDefenseLabel.Font = Enum.Font.GothamBold
	campDefenseLabel.TextSize = 11
	campDefenseLabel.TextColor3 = Color3.fromRGB(248, 168, 96)
	campDefenseLabel.Text = "Muhafız: 0/5 · Savunmasız"
	campDefenseLabel.Parent = campPanel

	local campAddBtn = Instance.new("TextButton")
	campAddBtn.Name = "CampAddWorkerButton"
	campAddBtn.Size = UDim2.new(0.46, 0, 0, 30)
	campAddBtn.Position = UDim2.new(0, 8, 0, 144)
	campAddBtn.BackgroundColor3 = Color3.fromRGB(52, 144, 82)
	campAddBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	campAddBtn.Font = Enum.Font.GothamBold
	campAddBtn.TextSize = 12
	campAddBtn.Text = "+1 İşçi"
	campAddBtn.Parent = campPanel
	addCorner(campAddBtn, 7)

	local campRemBtn = Instance.new("TextButton")
	campRemBtn.Name = "CampRemoveWorkerButton"
	campRemBtn.Size = UDim2.new(0.46, 0, 0, 30)
	campRemBtn.Position = UDim2.new(0.51, 0, 0, 144)
	campRemBtn.BackgroundColor3 = Color3.fromRGB(168, 72, 64)
	campRemBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	campRemBtn.Font = Enum.Font.GothamBold
	campRemBtn.TextSize = 12
	campRemBtn.Text = "-1 İşçi"
	campRemBtn.Parent = campPanel
	addCorner(campRemBtn, 7)

	local campAddGuardBtn = Instance.new("TextButton")
	campAddGuardBtn.Name = "CampAddGuardButton"
	campAddGuardBtn.Size = UDim2.new(0.46, 0, 0, 30)
	campAddGuardBtn.Position = UDim2.new(0, 8, 0, 180)
	campAddGuardBtn.BackgroundColor3 = Color3.fromRGB(56, 118, 186)
	campAddGuardBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	campAddGuardBtn.Font = Enum.Font.GothamBold
	campAddGuardBtn.TextSize = 12
	campAddGuardBtn.Text = "+1 Muhafız"
	campAddGuardBtn.Parent = campPanel
	addCorner(campAddGuardBtn, 7)

	local campRemGuardBtn = Instance.new("TextButton")
	campRemGuardBtn.Name = "CampRemoveGuardButton"
	campRemGuardBtn.Size = UDim2.new(0.46, 0, 0, 30)
	campRemGuardBtn.Position = UDim2.new(0.51, 0, 0, 180)
	campRemGuardBtn.BackgroundColor3 = Color3.fromRGB(142, 74, 86)
	campRemGuardBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	campRemGuardBtn.Font = Enum.Font.GothamBold
	campRemGuardBtn.TextSize = 12
	campRemGuardBtn.Text = "-1 Muhafız"
	campRemGuardBtn.Parent = campPanel
	addCorner(campRemGuardBtn, 7)

	local campToggleBtn = Instance.new("TextButton")
	campToggleBtn.Name = "CampToggleButton"
	campToggleBtn.Size = UDim2.new(1, -16, 0, 32)
	campToggleBtn.Position = UDim2.new(0, 8, 0, 220)
	campToggleBtn.BackgroundColor3 = Color3.fromRGB(64, 96, 148)
	campToggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	campToggleBtn.Font = Enum.Font.GothamBold
	campToggleBtn.TextSize = 12
	campToggleBtn.Text = "Üretimi Durdur"
	campToggleBtn.Parent = campPanel
	addCorner(campToggleBtn, 7)

	local function refreshCampPanel()
		if not state.selectedCampId then
			campPanel.Visible = false
			return
		end
		local found: any = nil
		for _, c in ipairs(state.currentState.camps or {}) do
			if c.id == state.selectedCampId then
				found = c
				break
			end
		end
		if not found then
			campPanel.Visible = false
			return
		end
		campPanel.Visible = true
		campTitleLabel.Text = string.format("%s · Lv.%d", found.name, found.level)
		local statusTxt = if found.pendingPlacement
			then "Yerleşim Bekliyor"
			elseif not found.active then "Manuel Durduruldu"
			elseif found.productionBlockedByThreat then ("Durdu (" .. tostring(found.productionPauseReason or "Tehdit") .. ")")
			else "Aktif"
		campStatsLabel.Text = string.format(
			"Kaynak: %s | İşçi: %d/%d\nYakın Kaynak: %d (%d kalan) | Üretim: %s",
			found.resourceType, found.workerCount, found.workerCapacity, found.nearbyNodes, found.nearbyRemaining, statusTxt
		)
		local gCount = found.guardCount or 0
		local gCap = found.guardCapacity or Config.CAMP_GUARD.MAX_GUARDS
		local nTowers = found.nearbyTowers or 0
		local tState = found.threatState or "Safe"
		local tLabel = THREAT_LABELS[tState] or tState
		local gStatus = found.guardStatusText or (if gCount == 0 then "Savunmasız" else "Görevde")
		if tState == "UnderAttack" or tState == "Threatened" then
			campDefenseLabel.TextColor3 = Color3.fromRGB(255, 112, 96)
		elseif tState == "Recovering" or (gCount == 0 and nTowers == 0) then
			campDefenseLabel.TextColor3 = Color3.fromRGB(248, 178, 92)
		else
			campDefenseLabel.TextColor3 = Color3.fromRGB(142, 224, 178)
		end
		campDefenseLabel.Text = string.format(
			"Tehdit: %s | Yakın Kule: %d\nMuhafız: %d/%d · %s",
			tLabel, nTowers, gCount, gCap, gStatus
		)
		campToggleBtn.Text = if found.pendingPlacement then "Yeniden Yerleştir" elseif found.active then "Üretimi Durdur" else "Üretime Devam Et"
	end

	-- W5 Defense Tower info panel
	local towerPanel = Instance.new("Frame")
	towerPanel.Name = "TowerPanel"
	towerPanel.Size = UDim2.new(0, 260, 0, 128)
	towerPanel.Position = UDim2.new(0, 12, 1, -196)
	towerPanel.BackgroundColor3 = Color3.fromRGB(24, 30, 44)
	towerPanel.BackgroundTransparency = 0.08
	towerPanel.Visible = false
	towerPanel.Parent = screenGui
	addCorner(towerPanel, 10)

	local towerTitleLabel = Instance.new("TextLabel")
	towerTitleLabel.Name = "TowerTitleLabel"
	towerTitleLabel.Size = UDim2.new(1, -16, 0, 24)
	towerTitleLabel.Position = UDim2.new(0, 8, 0, 8)
	towerTitleLabel.BackgroundTransparency = 1
	towerTitleLabel.TextXAlignment = Enum.TextXAlignment.Left
	towerTitleLabel.Font = Enum.Font.GothamBold
	towerTitleLabel.TextSize = 14
	towerTitleLabel.TextColor3 = Color3.fromRGB(235, 246, 255)
	towerTitleLabel.Text = "Okçu Kulesi"
	towerTitleLabel.Parent = towerPanel

	local towerStatsLabel = Instance.new("TextLabel")
	towerStatsLabel.Name = "TowerStatsLabel"
	towerStatsLabel.Size = UDim2.new(1, -16, 0, 72)
	towerStatsLabel.Position = UDim2.new(0, 8, 0, 34)
	towerStatsLabel.BackgroundTransparency = 1
	towerStatsLabel.TextXAlignment = Enum.TextXAlignment.Left
	towerStatsLabel.TextWrapped = true
	towerStatsLabel.Font = Enum.Font.GothamSemibold
	towerStatsLabel.TextSize = 12
	towerStatsLabel.TextColor3 = Color3.fromRGB(196, 224, 240)
	towerStatsLabel.Text = ""
	towerStatsLabel.Parent = towerPanel

	local function refreshTowerPanel()
		if not state.selectedDefenseId then
			towerPanel.Visible = false
			return
		end
		local found: any = nil
		for _, d in ipairs(state.currentState.defenses or {}) do
			if d.id == state.selectedDefenseId then
				found = d
				break
			end
		end
		if not found then
			towerPanel.Visible = false
			return
		end
		campPanel.Visible = false
		towerPanel.Visible = true
		towerTitleLabel.Text = string.format("%s · Lv.%d", found.name, found.level)
		local splashTag = if (found.splashRadius or 0) > 0
			then string.format(" · Alan: %.1f (Maks %d)", found.splashRadius, found.maxTargets or 4)
			else ""
		towerStatsLabel.Text = string.format(
			"Hasar: %d | Menzil: %.1f stud%s\nSaldırı Aralığı: %.2f sn | Bölge: %s",
			found.damage or 12, found.range or 24, splashTag, found.attackInterval or 1.5, tostring(found.regionId)
		)
	end

	events.defenseSelectedEvent.Event:Connect(function(defId: string?)
		state.selectedDefenseId = defId
		if defId then state.selectedCampId = nil end
		refreshTowerPanel()
	end)

	events.campSelectedEvent.Event:Connect(function(campId: string?)
		state.selectedCampId = campId
		refreshCampPanel()
	end)

	campAddGuardBtn.Activated:Connect(function()
		if not state.selectedCampId then return end
		local ok, res = pcall(function() return remotes.campAdjustGuardFunc:InvokeServer(state.selectedCampId, 1) end)
		events.feedbackEvent:Fire({ ok = ok and res and res.ok, text = if ok and res and res.ok then "Kampa +1 muhafız atandı" else ((res and res.reason) or "Muhafız atanamadı") })
	end)

	campRemGuardBtn.Activated:Connect(function()
		if not state.selectedCampId then return end
		local ok, res = pcall(function() return remotes.campAdjustGuardFunc:InvokeServer(state.selectedCampId, -1) end)
		events.feedbackEvent:Fire({ ok = ok and res and res.ok, text = if ok and res and res.ok then "Kamptan 1 muhafız çıkarıldı" else ((res and res.reason) or "Muhafız çıkarılamadı") })
	end)

	campAddBtn.Activated:Connect(function()
		if not state.selectedCampId then return end
		local ok, res = pcall(function() return remotes.campAdjustWorkerFunc:InvokeServer(state.selectedCampId, 1) end)
		events.feedbackEvent:Fire({ ok = ok and res and res.ok, text = if ok and res and res.ok then "Kampa +1 işçi atandı" else ((res and res.reason) or "Atanamadı") })
	end)

	campRemBtn.Activated:Connect(function()
		if not state.selectedCampId then return end
		local ok, res = pcall(function() return remotes.campAdjustWorkerFunc:InvokeServer(state.selectedCampId, -1) end)
		events.feedbackEvent:Fire({ ok = ok and res and res.ok, text = if ok and res and res.ok then "Kamptan 1 işçi çıkarıldı" else ((res and res.reason) or "Çıkarılamadı") })
	end)

	campToggleBtn.Activated:Connect(function()
		if not state.selectedCampId then return end
		local found: any = nil
		for _, c in ipairs(state.currentState.camps or {}) do
			if c.id == state.selectedCampId then found = c; break end
		end
		if found and found.pendingPlacement then
			events.buildModeEvent:Fire("RelocateCamp:" .. state.selectedCampId)
			events.feedbackEvent:Fire({ ok = true, text = "Kampı yerleştirmek için kendi üretim bölgesinde boş noktaya tıkla" })
			return
		end
		local ok, res = pcall(function() return remotes.toggleCampActiveFunc:InvokeServer(state.selectedCampId) end)
		events.feedbackEvent:Fire({ ok = ok and res and res.ok, text = if ok and res and res.ok then (if res.active then "Kamp üretimi devam ediyor" else "Kamp üretimi durduruldu") else ((res and res.reason) or "İşlem başarısız") })
	end)

	return refreshCampPanel, refreshTowerPanel
end

function BuildCampTowerPanels.Mount(ctx: any)
	local refreshUpgradeButton, refreshPendingCampButton = buildContextButtons(ctx)
	local buildPanel, refreshBuildCounts, refreshBuildingVariantUI = buildBuildPanel(ctx)
	local refreshCampPanel, refreshTowerPanel = buildCampAndTowerPanels(ctx)

	return {
		refreshBuildCounts = refreshBuildCounts,
		refreshBuildingVariantUI = refreshBuildingVariantUI,
		refreshCampPanel = refreshCampPanel,
		refreshTowerPanel = refreshTowerPanel,
		refreshUpgradeButton = refreshUpgradeButton,
		refreshPendingCampButton = refreshPendingCampButton,
		closeBuildPanel = function()
			buildPanel.Visible = false
		end,
	}
end

return BuildCampTowerPanels
