-- StarterPlayer/StarterPlayerScripts/HUD/WorkerArmyPanels.luau
-- R2.2: WorkerPanel (variants, recruit, auto-balance, shared regions, worker list & dismiss/assign) and ArmyPanel (4 soldier variants, train, attack camp, dismiss soldier).
-- Reads/mutates shared client state exclusively through ctx.state (owned by HUDController).
-- Zero RemoteEvent listeners, zero RenderStepped/Heartbeat loops, never requires HUDController.

local WorkerArmyPanels = {}

local WORKER_VARIANT_ORDER = { "StandardWorker", "SwiftLumberjack", "StrongCarrier", "ExpertMiner", "MasterWorker" }
local INFANTRY_VARIANT_ORDER = { "StandardInfantry", "ShieldGuard", "Berserker", "EliteInfantry", "RoyalKnight" }
local CAVALRY_VARIANT_ORDER = { "StandardCavalry", "ScoutCavalry", "HeavyCavalry", "AssaultCavalry", "RoyalCavalry" }
local ARCHER_VARIANT_ORDER = { "StandardArcher", "SwiftArcher", "LongbowArcher", "Sharpshooter", "RoyalArcher" }
local MAGE_VARIANT_ORDER = { "StandardMage", "FireMage", "FrostMage", "LightningMage", "RoyalMage" }

function WorkerArmyPanels.CountWorkersByResource(workers: { any }?): (number, number, number, number)
	local idleC, woodC, stoneC, foodC = 0, 0, 0, 0
	for _, w in ipairs(workers or {}) do
		if w.resourceType == "Wood" then
			woodC += 1
		elseif w.resourceType == "Stone" then
			stoneC += 1
		elseif w.resourceType == "Food" then
			foodC += 1
		else
			idleC += 1
		end
	end
	return idleC, woodC, stoneC, foodC
end

function WorkerArmyPanels.ComputeScaledSoldierCostText(
	unitType: string,
	variantId: string,
	st: any,
	Config: any,
	ContentCatalog: any,
	formatCost: ({ [string]: number }?) -> string
): string
	local base = Config.SOLDIER_TYPES[unitType]
	if not base or type(base.cost) ~= "table" then
		return ""
	end
	local keepId = st and st.rng and st.rng.activeVariant or "Standard"
	local keepDef = Config.RNG.KEEP_VARIANTS[keepId] or Config.RNG.KEEP_VARIANTS.Standard
	local keepMult = (keepDef and keepDef.modifiers and keepDef.modifiers.soldierCostMult) or 1.0
	local vDef = ContentCatalog.SOLDIER_VARIANTS[variantId]
	local varMult = (vDef and vDef.trainingCostMultiplier) or 1.0
	local scaled: { [string]: number } = {}
	for k, v in pairs(base.cost) do
		if type(v) == "number" and v > 0 then
			scaled[k] = math.max(1, math.round(v * keepMult * varMult))
		end
	end
	return formatCost(scaled)
end

local function buildWorkerPanel(ctx: any)
	local screenGui = ctx.screenGui
	local Config = ctx.shared.Config
	local ContentCatalog = ctx.shared.ContentCatalog
	local remotes = ctx.remotes
	local events = ctx.events
	local state = ctx.state
	local addCorner = ctx.helpers.addCorner
	local formatUpgradeCost = ctx.helpers.formatUpgradeCost
	local getOwnedVariants = ctx.helpers.getOwnedVariants
	local HttpService = ctx.services.HttpService

	local workerPanel = Instance.new("Frame")
	workerPanel.Name = "WorkerPanel"
	workerPanel.Size = UDim2.new(0, 304, 0, 294)
	workerPanel.Position = UDim2.new(1, -316, 1, -360)
	workerPanel.BackgroundColor3 = Color3.fromRGB(22, 28, 38)
	workerPanel.BackgroundTransparency = 0.12
	workerPanel.Visible = false
	workerPanel.Parent = screenGui
	addCorner(workerPanel, 10)

	local workersBtn = Instance.new("TextButton")
	workersBtn.Name = "WorkersToggleButton"
	workersBtn.Size = UDim2.new(0, 116, 0, 46)
	workersBtn.Position = UDim2.new(1, -400, 1, -58)
	workersBtn.BackgroundColor3 = Color3.fromRGB(214, 146, 42)
	workersBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	workersBtn.Font = Enum.Font.GothamBold
	workersBtn.TextSize = 16
	workersBtn.Text = "İşçiler"
	workersBtn.Parent = screenGui
	addCorner(workersBtn, 10)

	workersBtn.Activated:Connect(function()
		if ctx.panels.closeBuildPanel then ctx.panels.closeBuildPanel() end
		if ctx.panels.closeArmyPanel then ctx.panels.closeArmyPanel() end
		events.buildModeEvent:Fire(nil)
		workerPanel.Visible = not workerPanel.Visible
	end)

	local workerVariantBtn = Instance.new("TextButton")
	workerVariantBtn.Name = "WorkerVariantSelectButton"
	workerVariantBtn.Size = UDim2.new(1, -16, 0, 28)
	workerVariantBtn.Position = UDim2.new(0, 8, 0, 8)
	workerVariantBtn.BackgroundColor3 = Color3.fromRGB(48, 66, 98)
	workerVariantBtn.TextColor3 = Color3.fromRGB(238, 244, 255)
	workerVariantBtn.Font = Enum.Font.GothamBold
	workerVariantBtn.TextSize = 11
	workerVariantBtn.Text = "İşçi Türü: Standart İşçi (Değiştir)"
	workerVariantBtn.Parent = workerPanel
	addCorner(workerVariantBtn, 6)

	local recruitBtn = Instance.new("TextButton")
	recruitBtn.Name = "RecruitWorkerButton"
	recruitBtn.Size = UDim2.new(1, -16, 0, 36)
	recruitBtn.Position = UDim2.new(0, 8, 0, 42)
	recruitBtn.BackgroundColor3 = Color3.fromRGB(214, 146, 42)
	recruitBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	recruitBtn.Font = Enum.Font.GothamBold
	recruitBtn.TextSize = 12
	recruitBtn.Text = string.format("+ İşçi Yetiştir (%d Gıda · %dsn)", Config.WORKER.RECRUIT_COST.Food, Config.WORKER.RECRUIT_TIME)
	recruitBtn.Parent = workerPanel
	addCorner(recruitBtn, 8)

	local autoBalBtn = Instance.new("TextButton")
	autoBalBtn.Name = "AutoBalanceButton"
	autoBalBtn.Size = UDim2.new(1, -16, 0, 30)
	autoBalBtn.Position = UDim2.new(0, 8, 0, 84)
	autoBalBtn.BackgroundColor3 = Color3.fromRGB(54, 128, 214)
	autoBalBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	autoBalBtn.Font = Enum.Font.GothamBold
	autoBalBtn.TextSize = 12
	autoBalBtn.Text = "Otomatik Dengeli Dağıt"
	autoBalBtn.Parent = workerPanel
	addCorner(autoBalBtn, 6)
	autoBalBtn.Activated:Connect(function()
		local ok, res = pcall(function() return remotes.simpleAutoBalanceFunc:InvokeServer() end)
		if ok and res then events.feedbackEvent:Fire({ ok = res.ok, text = if res.ok then "İşçiler dengeli dağıtıldı" else (res.reason or "Dağıtılamadı") }) end
	end)

	local simpleCountsLabel = Instance.new("TextLabel")
	simpleCountsLabel.Size = UDim2.new(1, -16, 0, 20)
	simpleCountsLabel.Position = UDim2.new(0, 8, 0, 118)
	simpleCountsLabel.BackgroundTransparency = 1
	simpleCountsLabel.Font = Enum.Font.GothamSemibold
	simpleCountsLabel.TextSize = 12
	simpleCountsLabel.TextColor3 = Color3.fromRGB(210, 224, 240)
	simpleCountsLabel.Text = "Boşta: 0 | Odun: 0 | Taş: 0 | Gıda: 0"
	simpleCountsLabel.Parent = workerPanel

	local regionRow = Instance.new("Frame")
	regionRow.Size = UDim2.new(1, -16, 0, 26)
	regionRow.Position = UDim2.new(0, 8, 0, 142)
	regionRow.BackgroundTransparency = 1
	regionRow.Parent = workerPanel

	local forestSendBtn = Instance.new("TextButton")
	forestSendBtn.Size = UDim2.new(0.48, 0, 1, 0)
	forestSendBtn.BackgroundColor3 = Color3.fromRGB(48, 118, 62)
	forestSendBtn.TextColor3 = Color3.fromRGB(245, 250, 245)
	forestSendBtn.Font = Enum.Font.GothamBold
	forestSendBtn.TextSize = 11
	forestSendBtn.Text = "Ortak Orman (+1)"
	forestSendBtn.Parent = regionRow
	addCorner(forestSendBtn, 6)
	forestSendBtn.Activated:Connect(function()
		local ok, res = pcall(function() return remotes.simpleWorkerAdjustFunc:InvokeServer("Wood", 1, "SharedForest") end)
		events.feedbackEvent:Fire({ ok = ok and res and res.ok, text = if ok and res and res.ok then "İşçi Ortak Orman'a gönderildi" else ((res and res.reason) or "Gönderilemedi") })
	end)

	local quarrySendBtn = Instance.new("TextButton")
	quarrySendBtn.Size = UDim2.new(0.48, 0, 1, 0)
	quarrySendBtn.Position = UDim2.new(0.52, 0, 0, 0)
	quarrySendBtn.BackgroundColor3 = Color3.fromRGB(76, 98, 134)
	quarrySendBtn.TextColor3 = Color3.fromRGB(245, 248, 255)
	quarrySendBtn.Font = Enum.Font.GothamBold
	quarrySendBtn.TextSize = 11
	quarrySendBtn.Text = "Ortak Maden (+1)"
	quarrySendBtn.Parent = regionRow
	addCorner(quarrySendBtn, 6)
	quarrySendBtn.Activated:Connect(function()
		local ok, res = pcall(function() return remotes.simpleWorkerAdjustFunc:InvokeServer("Stone", 1, "SharedQuarry") end)
		events.feedbackEvent:Fire({ ok = ok and res and res.ok, text = if ok and res and res.ok then "İşçi Ortak Maden'e gönderildi" else ((res and res.reason) or "Gönderilemedi") })
	end)

	local workerScroll = Instance.new("ScrollingFrame")
	workerScroll.Name = "WorkerList"
	workerScroll.Size = UDim2.new(1, -16, 1, -178)
	workerScroll.Position = UDim2.new(0, 8, 0, 172)
	workerScroll.BackgroundTransparency = 1
	workerScroll.BorderSizePixel = 0
	workerScroll.ScrollBarThickness = 5
	workerScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	workerScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	workerScroll.Parent = workerPanel

	local listLayout = Instance.new("UIListLayout")
	listLayout.Padding = UDim.new(0, 6)
	listLayout.Parent = workerScroll

	local function refreshWorkerRecruitUI()
		local owned = getOwnedVariants(state.currentState.rng and state.currentState.rng.collection, WORKER_VARIANT_ORDER, "StandardWorker")
		local found = false
		for _, vid in ipairs(owned) do
			if vid == state.selectedWorkerVariantId then
				found = true
				break
			end
		end
		if not found then
			state.selectedWorkerVariantId = "StandardWorker"
		end
		local def = ContentCatalog.WORKER_VARIANTS[state.selectedWorkerVariantId] or ContentCatalog.WORKER_VARIANTS.StandardWorker
		workerVariantBtn.Text = string.format("Tür: %s (%d Sahip · Değiştir)", def.displayName or def.name, #owned)
		local costStr = formatUpgradeCost(def.recruitCost or Config.WORKER.RECRUIT_COST)
		recruitBtn.Text = string.format("+ %s Yetiştir (%s · %dsn)", def.shortName or def.name, costStr, Config.WORKER.RECRUIT_TIME)
	end

	workerVariantBtn.Activated:Connect(function()
		local owned = getOwnedVariants(state.currentState.rng and state.currentState.rng.collection, WORKER_VARIANT_ORDER, "StandardWorker")
		if #owned <= 1 then
			events.feedbackEvent:Fire({ ok = true, text = "Koleksiyon > İşçiler sekmesinden yeni işçi varyantı açabilirsin" })
			return
		end
		local nextIdx = 1
		for i, vid in ipairs(owned) do
			if vid == state.selectedWorkerVariantId then
				nextIdx = (i % #owned) + 1
				break
			end
		end
		state.selectedWorkerVariantId = owned[nextIdx]
		refreshWorkerRecruitUI()
	end)

	recruitBtn.Activated:Connect(function()
		local vid = state.selectedWorkerVariantId
		local def = ContentCatalog.WORKER_VARIANTS[vid] or ContentCatalog.WORKER_VARIANTS.StandardWorker
		local ok, res = pcall(function()
			return remotes.recruitWorkerFunc:InvokeServer(vid)
		end)
		if ok and res and res.ok then
			events.feedbackEvent:Fire({ ok = true, text = string.format("%s yetiştiriliyor (%d sn)...", def.displayName or def.name, Config.WORKER.RECRUIT_TIME) })
		else
			events.feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "İşçi yetiştirilemedi" })
		end
	end)

	local function refreshWorkerList()
		for _, child in ipairs(workerScroll:GetChildren()) do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end

		local workers = state.currentState.workers or {}
		local idleC, woodC, stoneC, foodC = WorkerArmyPanels.CountWorkersByResource(workers)
		simpleCountsLabel.Text = string.format("Boşta: %d | Odun: %d | Taş: %d | Gıda: %d", idleC, woodC, stoneC, foodC)

		for _, w in ipairs(workers) do
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -6, 0, 36)
			row.BackgroundColor3 = Color3.fromRGB(34, 42, 56)
			row.Parent = workerScroll
			addCorner(row, 6)

			local roleText = if w.resourceType == "Wood"
				then "Oduncu"
				elseif w.resourceType == "Stone" then "Madenci"
				elseif w.resourceType == "Food" then "Çiftçi"
				else "Boşta"

			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(1, -196, 1, 0)
			lbl.Position = UDim2.new(0, 8, 0, 0)
			lbl.BackgroundTransparency = 1
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.Font = Enum.Font.GothamSemibold
			lbl.TextSize = 11
			lbl.TextColor3 = Color3.fromRGB(235, 240, 248)
			local varTag = if w.workerVariantId and w.workerVariantId ~= "StandardWorker"
				then ("[" .. tostring(w.workerVariantShort or w.workerVariantId) .. "] ")
				else ""
			lbl.Text = string.format("#%d %s· %s", w.index or 0, varTag, roleText)
			lbl.Parent = row

			-- G9.3-C Minimal worker dismissal button
			local disBtn = Instance.new("TextButton")
			disBtn.Size = UDim2.new(0, 34, 0, 26)
			disBtn.Position = UDim2.new(1, -186, 0.5, -13)
			disBtn.BackgroundColor3 = Color3.fromRGB(154, 52, 52)
			disBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
			disBtn.Font = Enum.Font.GothamBold
			disBtn.TextSize = 10
			disBtn.Text = "Sil"
			disBtn.Parent = row
			addCorner(disBtn, 6)
			disBtn.Activated:Connect(function()
				local reqId = "DisW_" .. HttpService:GenerateGUID(false)
				local civId = state.currentState and state.currentState.civilizationRunId or nil
				local ok, res = pcall(function()
					return remotes.dismissWorkerFunc:InvokeServer(w.id, reqId, civId)
				end)
				if ok and res and res.ok then
					events.feedbackEvent:Fire({ ok = true, text = "İşçi #" .. tostring(w.index) .. " terhis edildi (0 iade)" })
				else
					events.feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "İşçi terhis edilemedi" })
				end
			end)

			local woodBtn = Instance.new("TextButton")
			woodBtn.Size = UDim2.new(0, 46, 0, 26)
			woodBtn.Position = UDim2.new(1, -148, 0.5, -13)
			woodBtn.BackgroundColor3 = Color3.fromRGB(54, 152, 78)
			woodBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
			woodBtn.Font = Enum.Font.GothamBold
			woodBtn.TextSize = 11
			woodBtn.Text = "Odun"
			woodBtn.Parent = row
			addCorner(woodBtn, 6)
			woodBtn.Activated:Connect(function()
				local ok, res = pcall(function()
					return remotes.assignWorkerFunc:InvokeServer(w.id, "Tree_1")
				end)
				if ok and res and res.ok then
					events.feedbackEvent:Fire({ ok = true, text = "İşçi #" .. tostring(w.index) .. " oduna atandı" })
				end
			end)

			local stoneBtn = Instance.new("TextButton")
			stoneBtn.Size = UDim2.new(0, 46, 0, 26)
			stoneBtn.Position = UDim2.new(1, -98, 0.5, -13)
			stoneBtn.BackgroundColor3 = Color3.fromRGB(82, 118, 182)
			stoneBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
			stoneBtn.Font = Enum.Font.GothamBold
			stoneBtn.TextSize = 11
			stoneBtn.Text = "Taş"
			stoneBtn.Parent = row
			addCorner(stoneBtn, 6)
			stoneBtn.Activated:Connect(function()
				local ok, res = pcall(function()
					return remotes.assignWorkerFunc:InvokeServer(w.id, "Rock_1")
				end)
				if ok and res and res.ok then
					events.feedbackEvent:Fire({ ok = true, text = "İşçi #" .. tostring(w.index) .. " taşa atandı" })
				end
			end)

			local foodBtn = Instance.new("TextButton")
			foodBtn.Size = UDim2.new(0, 46, 0, 26)
			foodBtn.Position = UDim2.new(1, -48, 0.5, -13)
			foodBtn.BackgroundColor3 = Color3.fromRGB(204, 162, 42)
			foodBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
			foodBtn.Font = Enum.Font.GothamBold
			foodBtn.TextSize = 11
			foodBtn.Text = "Gıda"
			foodBtn.Parent = row
			addCorner(foodBtn, 6)
			foodBtn.Activated:Connect(function()
				local ok, res = pcall(function()
					return remotes.assignWorkerFunc:InvokeServer(w.id, "Farm_1")
				end)
				if ok and res and res.ok then
					events.feedbackEvent:Fire({ ok = true, text = "İşçi #" .. tostring(w.index) .. " tarlaya atandı" })
				end
			end)
		end
	end

	return workerPanel, refreshWorkerRecruitUI, refreshWorkerList
end

local function buildArmyPanel(ctx: any)
	local screenGui = ctx.screenGui
	local Config = ctx.shared.Config
	local ContentCatalog = ctx.shared.ContentCatalog
	local remotes = ctx.remotes
	local events = ctx.events
	local state = ctx.state
	local addCorner = ctx.helpers.addCorner
	local formatUpgradeCost = ctx.helpers.formatUpgradeCost
	local getOwnedVariants = ctx.helpers.getOwnedVariants
	local HttpService = ctx.services.HttpService

	local armyPanel = Instance.new("Frame")
	armyPanel.Name = "ArmyPanel"
	armyPanel.Size = UDim2.new(0, 312, 0, 398)
	armyPanel.Position = UDim2.new(1, -324, 1, -464)
	armyPanel.BackgroundColor3 = Color3.fromRGB(22, 28, 38)
	armyPanel.BackgroundTransparency = 0.12
	armyPanel.Visible = false
	armyPanel.Parent = screenGui
	addCorner(armyPanel, 10)

	local armyBtn = Instance.new("TextButton")
	armyBtn.Name = "ArmyToggleButton"
	armyBtn.Size = UDim2.new(0, 108, 0, 46)
	armyBtn.Position = UDim2.new(1, -518, 1, -58)
	armyBtn.BackgroundColor3 = Color3.fromRGB(178, 54, 54)
	armyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	armyBtn.Font = Enum.Font.GothamBold
	armyBtn.TextSize = 16
	armyBtn.Text = "Ordu"
	armyBtn.Parent = screenGui
	addCorner(armyBtn, 10)

	armyBtn.Activated:Connect(function()
		if ctx.panels.closeBuildPanel then ctx.panels.closeBuildPanel() end
		if ctx.panels.closeWorkerPanel then ctx.panels.closeWorkerPanel() end
		events.buildModeEvent:Fire(nil)
		armyPanel.Visible = not armyPanel.Visible
	end)

	local armyStatusLabel = Instance.new("TextLabel")
	armyStatusLabel.Size = UDim2.new(1, -16, 0, 44)
	armyStatusLabel.Position = UDim2.new(0, 8, 0, 8)
	armyStatusLabel.BackgroundTransparency = 1
	armyStatusLabel.TextXAlignment = Enum.TextXAlignment.Left
	armyStatusLabel.TextWrapped = true
	armyStatusLabel.Font = Enum.Font.GothamSemibold
	armyStatusLabel.TextSize = 12
	armyStatusLabel.TextColor3 = Color3.fromRGB(240, 244, 250)
	armyStatusLabel.Text = "Piyade: 0 · Okçu: 0 | Kamp: 120/120"
	armyStatusLabel.Parent = armyPanel

	local infVarBtn = Instance.new("TextButton")
	infVarBtn.Name = "InfantryVariantSelectButton"
	infVarBtn.Size = UDim2.new(1, -16, 0, 26)
	infVarBtn.Position = UDim2.new(0, 8, 0, 54)
	infVarBtn.BackgroundColor3 = Color3.fromRGB(58, 52, 74)
	infVarBtn.TextColor3 = Color3.fromRGB(240, 244, 255)
	infVarBtn.Font = Enum.Font.GothamBold
	infVarBtn.TextSize = 11
	infVarBtn.Text = "Piyade Türü: Standart Piyade (Değiştir)"
	infVarBtn.Parent = armyPanel
	addCorner(infVarBtn, 6)

	local trainBtn = Instance.new("TextButton")
	trainBtn.Name = "TrainInfantryButton"
	trainBtn.Size = UDim2.new(1, -16, 0, 34)
	trainBtn.Position = UDim2.new(0, 8, 0, 84)
	trainBtn.BackgroundColor3 = Color3.fromRGB(186, 62, 62)
	trainBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	trainBtn.Font = Enum.Font.GothamBold
	trainBtn.TextSize = 12
	trainBtn.Text = "+ Piyade Eğit (10 Odun, 25 Gıda)"
	trainBtn.Parent = armyPanel
	addCorner(trainBtn, 8)

	local cavVarBtn = Instance.new("TextButton")
	cavVarBtn.Name = "CavalryVariantSelectButton"
	cavVarBtn.Size = UDim2.new(1, -16, 0, 26)
	cavVarBtn.Position = UDim2.new(0, 8, 0, 122)
	cavVarBtn.BackgroundColor3 = Color3.fromRGB(68, 58, 44)
	cavVarBtn.TextColor3 = Color3.fromRGB(244, 240, 224)
	cavVarBtn.Font = Enum.Font.GothamBold
	cavVarBtn.TextSize = 11
	cavVarBtn.Text = "Süvari Türü: Standart Süvari (Değiştir)"
	cavVarBtn.Parent = armyPanel
	addCorner(cavVarBtn, 6)

	local trainCavalryBtn = Instance.new("TextButton")
	trainCavalryBtn.Name = "TrainCavalryButton"
	trainCavalryBtn.Size = UDim2.new(1, -16, 0, 34)
	trainCavalryBtn.Position = UDim2.new(0, 8, 0, 152)
	trainCavalryBtn.BackgroundColor3 = Color3.fromRGB(178, 128, 42)
	trainCavalryBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	trainCavalryBtn.Font = Enum.Font.GothamBold
	trainCavalryBtn.TextSize = 11
	trainCavalryBtn.Text = "+ Süvari Eğit (60 Odun, 60 Gıda · Merge 1)"
	trainCavalryBtn.Parent = armyPanel
	addCorner(trainCavalryBtn, 8)
	trainCavalryBtn.Activated:Connect(function()
		local vid = state.selectedCavalryVariantId
		local vDef = ContentCatalog.SOLDIER_VARIANTS[vid]
		local ok, res = pcall(function() return remotes.trainSoldierFunc:InvokeServer("Cavalry", vid) end)
		events.feedbackEvent:Fire({ ok = ok and res and res.ok, text = if ok and res and res.ok then ((vDef and vDef.displayName or "Süvari") .. " eğitildi!") else ((res and res.reason) or "Süvari eğitilemedi") })
	end)

	local archerVarBtn = Instance.new("TextButton")
	archerVarBtn.Name = "ArcherVariantSelectButton"
	archerVarBtn.Size = UDim2.new(1, -16, 0, 26)
	archerVarBtn.Position = UDim2.new(0, 8, 0, 190)
	archerVarBtn.BackgroundColor3 = Color3.fromRGB(44, 72, 54)
	archerVarBtn.TextColor3 = Color3.fromRGB(234, 248, 238)
	archerVarBtn.Font = Enum.Font.GothamBold
	archerVarBtn.TextSize = 11
	archerVarBtn.Text = "Okçu: Standart Okçu (Değiştir)"
	archerVarBtn.Parent = armyPanel
	addCorner(archerVarBtn, 6)

	local trainArcherBtn = Instance.new("TextButton")
	trainArcherBtn.Name = "TrainArcherButton"
	trainArcherBtn.Size = UDim2.new(1, -16, 0, 32)
	trainArcherBtn.Position = UDim2.new(0, 8, 0, 220)
	trainArcherBtn.BackgroundColor3 = Color3.fromRGB(54, 148, 86)
	trainArcherBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	trainArcherBtn.Font = Enum.Font.GothamBold
	trainArcherBtn.TextSize = 11
	trainArcherBtn.Text = "+ Okçu Eğit (20 Odun, 20 Gıda · Merge 2)"
	trainArcherBtn.Parent = armyPanel
	addCorner(trainArcherBtn, 8)

	local mageVarBtn = Instance.new("TextButton")
	mageVarBtn.Name = "MageVariantSelectButton"
	mageVarBtn.Size = UDim2.new(1, -16, 0, 24)
	mageVarBtn.Position = UDim2.new(0, 8, 0, 256)
	mageVarBtn.BackgroundColor3 = Color3.fromRGB(64, 42, 92)
	mageVarBtn.TextColor3 = Color3.fromRGB(242, 232, 255)
	mageVarBtn.Font = Enum.Font.GothamBold
	mageVarBtn.TextSize = 11
	mageVarBtn.Text = "Büyücü: Standart Büyücü (Değiştir)"
	mageVarBtn.Parent = armyPanel
	addCorner(mageVarBtn, 6)

	local trainMageBtn = Instance.new("TextButton")
	trainMageBtn.Name = "TrainMageButton"
	trainMageBtn.Size = UDim2.new(1, -16, 0, 32)
	trainMageBtn.Position = UDim2.new(0, 8, 0, 284)
	trainMageBtn.BackgroundColor3 = Color3.fromRGB(132, 68, 204)
	trainMageBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	trainMageBtn.Font = Enum.Font.GothamBold
	trainMageBtn.TextSize = 11
	trainMageBtn.Text = "+ Büyücü Eğit (40O, 40G, 30A · Merge 3)"
	trainMageBtn.Parent = armyPanel
	addCorner(trainMageBtn, 8)

	local attackBtn = Instance.new("TextButton")
	attackBtn.Name = "AttackCampButton"
	attackBtn.Size = UDim2.new(1, -16, 0, 36)
	attackBtn.Position = UDim2.new(0, 8, 0, 320)
	attackBtn.BackgroundColor3 = Color3.fromRGB(214, 104, 38)
	attackBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	attackBtn.Font = Enum.Font.GothamBold
	attackBtn.TextSize = 13
	attackBtn.Text = "Haydut Kampına Saldır"
	attackBtn.Parent = armyPanel
	addCorner(attackBtn, 8)

	-- G9.3-C Minimal soldier dismissal button
	local dismissSoldierBtn = Instance.new("TextButton")
	dismissSoldierBtn.Name = "DismissSoldierButton"
	dismissSoldierBtn.Size = UDim2.new(1, -16, 0, 28)
	dismissSoldierBtn.Position = UDim2.new(0, 8, 0, 362)
	dismissSoldierBtn.BackgroundColor3 = Color3.fromRGB(154, 52, 52)
	dismissSoldierBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	dismissSoldierBtn.Font = Enum.Font.GothamBold
	dismissSoldierBtn.TextSize = 11
	dismissSoldierBtn.Text = "Seçili/Boşta Askeri Terhis Et (0 İade)"
	dismissSoldierBtn.Parent = armyPanel
	addCorner(dismissSoldierBtn, 8)
	dismissSoldierBtn.Activated:Connect(function()
		local soldiers = state.currentState and state.currentState.combat and state.currentState.combat.soldiers or {}
		local targetId: string? = nil
		for _, s in ipairs(soldiers) do
			if s.state ~= "Fighting" and s.state ~= "GuardChasing" then
				targetId = s.id
				break
			end
		end
		if not targetId then
			events.feedbackEvent:Fire({ ok = false, text = "Terhis edilebilecek savaş dışı asker yok" })
			return
		end
		local reqId = "DisSol_" .. HttpService:GenerateGUID(false)
		local civId = state.currentState and state.currentState.civilizationRunId or nil
		local ok, res = pcall(function()
			return remotes.dismissSoldierFunc:InvokeServer(targetId, reqId, civId)
		end)
		if ok and res and res.ok then
			events.feedbackEvent:Fire({ ok = true, text = "Asker terhis edildi (0 iade)" })
		else
			events.feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Asker terhis edilemedi" })
		end
	end)

	local function soldierCostText(unitType: string, vid: string): string
		return WorkerArmyPanels.ComputeScaledSoldierCostText(unitType, vid, state.currentState, Config, ContentCatalog, formatUpgradeCost)
	end

	local function refreshSoldierVariantUI()
		local col = state.currentState.rng and state.currentState.rng.collection

		local ownedInf = getOwnedVariants(col, INFANTRY_VARIANT_ORDER, "StandardInfantry")
		local infValid = false
		for _, vid in ipairs(ownedInf) do if vid == state.selectedInfantryVariantId then infValid = true; break end end
		if not infValid then state.selectedInfantryVariantId = "StandardInfantry" end
		local infDef = ContentCatalog.SOLDIER_VARIANTS[state.selectedInfantryVariantId] or ContentCatalog.SOLDIER_VARIANTS.StandardInfantry
		infVarBtn.Text = string.format("Piyade: %s (%d Sahip · Değiştir)", infDef.displayName or infDef.name, #ownedInf)
		trainBtn.Text = string.format("+ %s Eğit (%s)", infDef.shortName or infDef.name, soldierCostText("Infantry", state.selectedInfantryVariantId))

		local ownedCav = getOwnedVariants(col, CAVALRY_VARIANT_ORDER, "StandardCavalry")
		local cavValid = false
		for _, vid in ipairs(ownedCav) do if vid == state.selectedCavalryVariantId then cavValid = true; break end end
		if not cavValid then state.selectedCavalryVariantId = "StandardCavalry" end
		local cavDef = ContentCatalog.SOLDIER_VARIANTS[state.selectedCavalryVariantId] or ContentCatalog.SOLDIER_VARIANTS.StandardCavalry
		cavVarBtn.Text = string.format("Süvari: %s (%d Sahip · Değiştir)", cavDef.displayName or cavDef.name, #ownedCav)

		local ownedArc = getOwnedVariants(col, ARCHER_VARIANT_ORDER, "StandardArcher")
		local arcValid = false
		for _, vid in ipairs(ownedArc) do if vid == state.selectedArcherVariantId then arcValid = true; break end end
		if not arcValid then state.selectedArcherVariantId = "StandardArcher" end
		local arcDef = ContentCatalog.SOLDIER_VARIANTS[state.selectedArcherVariantId] or ContentCatalog.SOLDIER_VARIANTS.StandardArcher
		archerVarBtn.Text = string.format("Okçu: %s (%d Sahip · Değiştir)", arcDef.displayName or arcDef.name, #ownedArc)

		local ownedMage = getOwnedVariants(col, MAGE_VARIANT_ORDER, "StandardMage")
		local mageValid = false
		for _, vid in ipairs(ownedMage) do if vid == state.selectedMageVariantId then mageValid = true; break end end
		if not mageValid then state.selectedMageVariantId = "StandardMage" end
		local mageDef = ContentCatalog.SOLDIER_VARIANTS[state.selectedMageVariantId] or ContentCatalog.SOLDIER_VARIANTS.StandardMage
		mageVarBtn.Text = string.format("Büyücü: %s (%d Sahip · Değiştir)", mageDef.displayName or mageDef.name, #ownedMage)
	end

	infVarBtn.Activated:Connect(function()
		local owned = getOwnedVariants(state.currentState.rng and state.currentState.rng.collection, INFANTRY_VARIANT_ORDER, "StandardInfantry")
		if #owned <= 1 then
			events.feedbackEvent:Fire({ ok = true, text = "Koleksiyon > Askerler > Piyade sekmesinden yeni varyant açabilirsin" })
			return
		end
		local nextIdx = 1
		for i, vid in ipairs(owned) do
			if vid == state.selectedInfantryVariantId then nextIdx = (i % #owned) + 1; break end
		end
		state.selectedInfantryVariantId = owned[nextIdx]
		refreshSoldierVariantUI()
	end)

	cavVarBtn.Activated:Connect(function()
		local owned = getOwnedVariants(state.currentState.rng and state.currentState.rng.collection, CAVALRY_VARIANT_ORDER, "StandardCavalry")
		if #owned <= 1 then
			events.feedbackEvent:Fire({ ok = true, text = "Koleksiyon > Askerler > Süvari sekmesinden (Merge 1) yeni varyant açabilirsin" })
			return
		end
		local nextIdx = 1
		for i, vid in ipairs(owned) do
			if vid == state.selectedCavalryVariantId then nextIdx = (i % #owned) + 1; break end
		end
		state.selectedCavalryVariantId = owned[nextIdx]
		refreshSoldierVariantUI()
	end)

	archerVarBtn.Activated:Connect(function()
		local owned = getOwnedVariants(state.currentState.rng and state.currentState.rng.collection, ARCHER_VARIANT_ORDER, "StandardArcher")
		if #owned <= 1 then
			events.feedbackEvent:Fire({ ok = true, text = "Koleksiyon > Askerler > Okçu sekmesinden (Merge 2) yeni varyant açabilirsin" })
			return
		end
		local nextIdx = 1
		for i, vid in ipairs(owned) do
			if vid == state.selectedArcherVariantId then nextIdx = (i % #owned) + 1; break end
		end
		state.selectedArcherVariantId = owned[nextIdx]
		refreshSoldierVariantUI()
	end)

	mageVarBtn.Activated:Connect(function()
		local owned = getOwnedVariants(state.currentState.rng and state.currentState.rng.collection, MAGE_VARIANT_ORDER, "StandardMage")
		if #owned <= 1 then
			events.feedbackEvent:Fire({ ok = true, text = "Koleksiyon > Askerler > Büyücü sekmesinden (Merge 3) yeni varyant açabilirsin" })
			return
		end
		local nextIdx = 1
		for i, vid in ipairs(owned) do
			if vid == state.selectedMageVariantId then nextIdx = (i % #owned) + 1; break end
		end
		state.selectedMageVariantId = owned[nextIdx]
		refreshSoldierVariantUI()
	end)

	trainBtn.Activated:Connect(function()
		local vid = state.selectedInfantryVariantId
		local vDef = ContentCatalog.SOLDIER_VARIANTS[vid]
		local ok, res = pcall(function()
			return remotes.trainSoldierFunc:InvokeServer("Infantry", vid)
		end)
		if ok and res and res.ok then
			events.feedbackEvent:Fire({ ok = true, text = (vDef and vDef.displayName or "Piyade") .. " eğitildi!" })
		else
			events.feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Piyade eğitilemedi" })
		end
	end)

	trainArcherBtn.Activated:Connect(function()
		local vid = state.selectedArcherVariantId
		local vDef = ContentCatalog.SOLDIER_VARIANTS[vid]
		local ok, res = pcall(function()
			return remotes.trainSoldierFunc:InvokeServer("Archer", vid)
		end)
		if ok and res and res.ok then
			events.feedbackEvent:Fire({ ok = true, text = (vDef and vDef.displayName or "Okçu") .. " eğitildi!" })
		else
			events.feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Okçu eğitilemedi" })
		end
	end)

	trainMageBtn.Activated:Connect(function()
		local vid = state.selectedMageVariantId
		local vDef = ContentCatalog.SOLDIER_VARIANTS[vid]
		local ok, res = pcall(function()
			return remotes.trainSoldierFunc:InvokeServer("Mage", vid)
		end)
		if ok and res and res.ok then
			events.feedbackEvent:Fire({ ok = true, text = (vDef and vDef.displayName or "Büyücü") .. " eğitildi!" })
		else
			events.feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Büyücü eğitilemedi" })
		end
	end)

	attackBtn.Activated:Connect(function()
		local ok, res = pcall(function()
			return remotes.attackCampFunc:InvokeServer()
		end)
		if ok and res and res.ok then
			events.feedbackEvent:Fire({ ok = true, text = "Askerler Haydut Kampına yürüyüşe geçti!" })
		else
			events.feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Saldırı başlatılamadı" })
		end
	end)

	local function refreshArmyPanel()
		local st = state.currentState
		if not st or not st.combat then
			return
		end
		local campStr = if st.combat.campConquered
			then "Fethedildi! (+80 Odun, +50 Taş, +50 Gıda)"
			else string.format("Can: %d/%d", st.combat.campHp, st.combat.campMaxHp)
		local cbt = st.combat.countsByType or {}
		local infC = cbt.Infantry or st.combat.infantryCount or 0
		local cavC = cbt.Cavalry or st.combat.cavalryCount or 0
		local arcC = cbt.Archer or st.combat.archerCount or 0
		local mageC = cbt.Mage or st.combat.mageCount or 0
		armyStatusLabel.Text = string.format(
			"Piy:%d · Süv:%d · Okç:%d · Büy:%d (%d/%d) | %s",
			infC, cavC, arcC, mageC,
			st.combat.soldierCount or 0,
			st.combat.armyCap or 0,
			campStr
		)
		attackBtn.Text = if st.combat.campConquered then "Kamp Fethedildi" else "Haydut Kampına Saldır"
		local curM = (st.persistentProfile and st.persistentProfile.mergeCount) or 0
		local hasStable = (st.buildingCounts and (st.buildingCounts.Stable or 0) > 0) or false
		if curM < 1 then
			trainCavalryBtn.BackgroundColor3 = Color3.fromRGB(64, 68, 78)
			trainCavalryBtn.Text = "Süvari · Kilitli (Merge 1 Gerekli)"
		elseif not hasStable then
			trainCavalryBtn.BackgroundColor3 = Color3.fromRGB(112, 86, 48)
			trainCavalryBtn.Text = "Süvari · Ahır Gerekli (60O, 60G)"
		else
			local cavDef = ContentCatalog.SOLDIER_VARIANTS[state.selectedCavalryVariantId] or ContentCatalog.SOLDIER_VARIANTS.StandardCavalry
			trainCavalryBtn.BackgroundColor3 = Color3.fromRGB(178, 128, 42)
			trainCavalryBtn.Text = string.format("+ %s Eğit (%s)", cavDef.shortName or "Süvari", soldierCostText("Cavalry", state.selectedCavalryVariantId))
		end
		local hasArcheryRange = (st.buildingCounts and (st.buildingCounts.ArcheryRange or 0) > 0) or false
		if curM < 2 then
			trainArcherBtn.BackgroundColor3 = Color3.fromRGB(64, 68, 78)
			trainArcherBtn.Text = "Okçu · Kilitli (Merge 2 Gerekli)"
		elseif not hasArcheryRange then
			trainArcherBtn.BackgroundColor3 = Color3.fromRGB(54, 96, 68)
			trainArcherBtn.Text = "Okçu · Okçu Eğitim Merkezi Gerekli"
		else
			local arcDef = ContentCatalog.SOLDIER_VARIANTS[state.selectedArcherVariantId] or ContentCatalog.SOLDIER_VARIANTS.StandardArcher
			trainArcherBtn.BackgroundColor3 = Color3.fromRGB(54, 148, 86)
			trainArcherBtn.Text = string.format("+ %s Eğit (%s)", arcDef.shortName or "Okçu", soldierCostText("Archer", state.selectedArcherVariantId))
		end
		local hasMageAcademy = (st.buildingCounts and (st.buildingCounts.MageAcademy or 0) > 0) or false
		if curM < 3 then
			trainMageBtn.BackgroundColor3 = Color3.fromRGB(64, 68, 78)
			trainMageBtn.Text = "Büyücü · Kilitli (Merge 3 Gerekli)"
		elseif not hasMageAcademy then
			trainMageBtn.BackgroundColor3 = Color3.fromRGB(82, 54, 118)
			trainMageBtn.Text = "Büyücü · Büyücü Akademisi Gerekli"
		else
			local mageDef = ContentCatalog.SOLDIER_VARIANTS[state.selectedMageVariantId] or ContentCatalog.SOLDIER_VARIANTS.StandardMage
			trainMageBtn.BackgroundColor3 = Color3.fromRGB(132, 68, 204)
			trainMageBtn.Text = string.format("+ %s Eğit (%s)", mageDef.shortName or "Büyücü", soldierCostText("Mage", state.selectedMageVariantId))
		end
	end

	return armyPanel, refreshSoldierVariantUI, refreshArmyPanel
end

function WorkerArmyPanels.Mount(ctx: any)
	local workerPanel, refreshWorkerRecruitUI, refreshWorkerList = buildWorkerPanel(ctx)
	local armyPanel, refreshSoldierVariantUI, refreshArmyPanel = buildArmyPanel(ctx)

	return {
		refreshWorkerRecruitUI = refreshWorkerRecruitUI,
		refreshWorkerList = refreshWorkerList,
		refreshSoldierVariantUI = refreshSoldierVariantUI,
		refreshArmyPanel = refreshArmyPanel,
		closeWorkerPanel = function()
			workerPanel.Visible = false
		end,
		closeArmyPanel = function()
			armyPanel.Visible = false
		end,
	}
end

return WorkerArmyPanels
