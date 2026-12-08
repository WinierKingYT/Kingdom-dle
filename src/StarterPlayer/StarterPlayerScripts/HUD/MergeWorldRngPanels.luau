-- StarterPlayer/StarterPlayerScripts/HUD/MergeWorldRngPanels.luau
-- R2.2: EquipmentPanel, RNGPanel (KeepVariant banner), MergePanel + ConfirmMergeModal, and WorldPanel + ConfirmNewWorldModal.
-- Reads/mutates shared client state exclusively through ctx.state (owned by HUDController).
-- Zero RemoteEvent listeners, zero RenderStepped/Heartbeat loops, never requires HUDController.

local MergeWorldRngPanels = {}

local EQUIP_ORDER = { "WoodenSword", "IronSword", "RoyalSword", "LeatherArmor", "IronArmor", "RoyalArmor" }

function MergeWorldRngPanels.FormatBannerOdds(rngTable: any, keepVariants: any): string
	local totalW = 0
	for _, e in ipairs(rngTable.entries) do
		totalW += e.weight
	end
	local oddsParts = {}
	for _, e in ipairs(rngTable.entries) do
		local d = keepVariants[e.contentId]
		local pct = math.round((e.weight / math.max(1, totalW)) * 100)
		table.insert(oddsParts, string.format("%s %%%d", d.name, pct))
	end
	return "Oranlar: " .. table.concat(oddsParts, " · ")
end

local function buildEquipmentAndRngPanels(ctx: any)
	local screenGui = ctx.screenGui
	local topActionBar = ctx.topActionBar
	local Config = ctx.shared.Config
	local remotes = ctx.remotes
	local events = ctx.events
	local state = ctx.state
	local addCorner = ctx.helpers.addCorner
	local HttpService = ctx.services.HttpService

	-- Character Equipment panel (top-right toggle, G4)
	local equipBtn = Instance.new("TextButton")
	equipBtn.Name = "EquipmentToggleButton"
	equipBtn.LayoutOrder = 2
	equipBtn.Size = UDim2.new(0, 74, 0, 32)
	equipBtn.BackgroundColor3 = Color3.fromRGB(64, 96, 138)
	equipBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	equipBtn.Font = Enum.Font.GothamBold
	equipBtn.TextSize = 12
	equipBtn.Text = "Ekipman"
	equipBtn.Parent = topActionBar
	addCorner(equipBtn, 8)

	local equipPanel = Instance.new("Frame")
	equipPanel.Name = "EquipmentPanel"
	equipPanel.Size = UDim2.new(0, 310, 0, 290)
	equipPanel.Position = UDim2.new(1, -322, 0, 104)
	equipPanel.BackgroundColor3 = Color3.fromRGB(22, 28, 38)
	equipPanel.BackgroundTransparency = 0.1
	equipPanel.Visible = false
	equipPanel.Parent = screenGui
	addCorner(equipPanel, 10)

	local kingStatsLabel = Instance.new("TextLabel")
	kingStatsLabel.Size = UDim2.new(1, -16, 0, 24)
	kingStatsLabel.Position = UDim2.new(0, 8, 0, 6)
	kingStatsLabel.BackgroundTransparency = 1
	kingStatsLabel.Font = Enum.Font.GothamBold
	kingStatsLabel.TextSize = 12
	kingStatsLabel.TextColor3 = Color3.fromRGB(255, 236, 178)
	kingStatsLabel.Text = "Can: 100/100 · Hasar: 18 · Savunma: 0"
	kingStatsLabel.Parent = equipPanel

	local rollEquipBtn = Instance.new("TextButton")
	rollEquipBtn.Size = UDim2.new(1, -16, 0, 32)
	rollEquipBtn.Position = UDim2.new(0, 8, 0, 32)
	rollEquipBtn.BackgroundColor3 = Color3.fromRGB(148, 68, 206)
	rollEquipBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	rollEquipBtn.Font = Enum.Font.GothamBold
	rollEquipBtn.TextSize = 12
	rollEquipBtn.Text = "Ekipman Roll (25 Odun, 20 Taş)"
	rollEquipBtn.Parent = equipPanel
	addCorner(rollEquipBtn, 6)

	local equipButtons: { [string]: TextButton } = {}
	for idx, eid in ipairs(EQUIP_ORDER) do
		local def = Config.RNG.EQUIPMENT[eid]
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1, -16, 0, 32)
		b.Position = UDim2.new(0, 8, 0, 70 + (idx - 1) * 35)
		b.BackgroundColor3 = Color3.fromRGB(40, 48, 64)
		b.TextColor3 = Color3.fromRGB(240, 244, 250)
		b.Font = Enum.Font.GothamSemibold
		b.TextSize = 11
		b.Text = def.name .. " (" .. def.bonusText .. ")"
		b.Parent = equipPanel
		addCorner(b, 6)
		b.Activated:Connect(function()
			local ok, res = pcall(function() return remotes.equipItemFunc:InvokeServer(def.category, eid) end)
			if ok and res and res.ok then
				events.feedbackEvent:Fire({ ok = true, text = def.name .. " kuşanıldı!" })
			else
				events.feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Kuşanılamadı" })
			end
		end)
		equipButtons[eid] = b
	end

	-- RNG & Collection panel (top-right toggle)
	local rngBtn = Instance.new("TextButton")
	rngBtn.Name = "RNGToggleButton"
	rngBtn.LayoutOrder = 1
	rngBtn.Size = UDim2.new(0, 52, 0, 32)
	rngBtn.BackgroundColor3 = Color3.fromRGB(132, 62, 186)
	rngBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	rngBtn.Font = Enum.Font.GothamBold
	rngBtn.TextSize = 12
	rngBtn.Text = "RNG"
	rngBtn.Parent = topActionBar
	addCorner(rngBtn, 8)

	local rngPanel = Instance.new("Frame")
	rngPanel.Name = "RNGPanel"
	rngPanel.Size = UDim2.new(0, 310, 0, 230)
	rngPanel.Position = UDim2.new(1, -322, 0, 104)
	rngPanel.BackgroundColor3 = Color3.fromRGB(22, 28, 38)
	rngPanel.BackgroundTransparency = 0.1
	rngPanel.Visible = false
	rngPanel.Parent = screenGui
	addCorner(rngPanel, 10)

	local rngOddsLabel = Instance.new("TextLabel")
	rngOddsLabel.Size = UDim2.new(1, -16, 0, 34)
	rngOddsLabel.Position = UDim2.new(0, 8, 0, 6)
	rngOddsLabel.BackgroundTransparency = 1
	rngOddsLabel.TextWrapped = true
	rngOddsLabel.Font = Enum.Font.Gotham
	rngOddsLabel.TextSize = 11
	rngOddsLabel.TextColor3 = Color3.fromRGB(210, 220, 236)
	rngOddsLabel.Text = MergeWorldRngPanels.FormatBannerOdds(Config.RNG.TABLES.KeepVariantBanner, Config.RNG.KEEP_VARIANTS)
	rngOddsLabel.Parent = rngPanel

	local rollBtn = Instance.new("TextButton")
	rollBtn.Name = "RollKeepButton"
	rollBtn.Size = UDim2.new(1, -16, 0, 36)
	rollBtn.Position = UDim2.new(0, 8, 0, 44)
	rollBtn.BackgroundColor3 = Color3.fromRGB(148, 68, 206)
	rollBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	rollBtn.Font = Enum.Font.GothamBold
	rollBtn.TextSize = 13
	rollBtn.Text = "Roll Yap (30 Odun, 15 Taş)"
	rollBtn.Parent = rngPanel
	addCorner(rollBtn, 8)

	local shardsLabel = Instance.new("TextLabel")
	shardsLabel.Size = UDim2.new(1, -16, 0, 20)
	shardsLabel.Position = UDim2.new(0, 8, 0, 84)
	shardsLabel.BackgroundTransparency = 1
	shardsLabel.Font = Enum.Font.GothamSemibold
	shardsLabel.TextSize = 12
	shardsLabel.TextColor3 = Color3.fromRGB(235, 204, 110)
	shardsLabel.Text = "Parça (Shard): 0"
	shardsLabel.Parent = rngPanel

	local variantButtons: { [string]: TextButton } = {}
	for idx, vid in ipairs({ "Standard", "Economy", "Military" }) do
		local def = Config.RNG.KEEP_VARIANTS[vid]
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1, -16, 0, 34)
		b.Position = UDim2.new(0, 8, 0, 108 + (idx - 1) * 38)
		b.BackgroundColor3 = Color3.fromRGB(40, 48, 64)
		b.TextColor3 = Color3.fromRGB(240, 244, 250)
		b.Font = Enum.Font.GothamSemibold
		b.TextSize = 12
		b.Text = def.name .. " (" .. def.bonusText .. ")"
		b.Parent = rngPanel
		addCorner(b, 6)
		b.Activated:Connect(function()
			local st = state.currentState
			local owned = st.rng and st.rng.collection and st.rng.collection[vid]
			if owned then
				local ok, res = pcall(function() return remotes.equipKeepVariantFunc:InvokeServer(vid) end)
				if ok and res and res.ok then
					events.feedbackEvent:Fire({ ok = true, text = def.name .. " aktif edildi!" })
				else
					events.feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Kuşanılamadı" })
				end
			else
				local reqId = HttpService:GenerateGUID(false)
				local civId = st and st.worldSession and st.worldSession.civilizationRunId or nil
				local ok, res = pcall(function() return remotes.unlockVariantWithShardsFunc:InvokeServer(vid, reqId, civId) end)
				if ok and res and res.ok then
					events.feedbackEvent:Fire({ ok = true, text = def.name .. " Parça ile açıldı!" })
				else
					events.feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Açılamadı" })
				end
			end
		end)
		variantButtons[vid] = b
	end

	equipBtn.Activated:Connect(function()
		if ctx.panels.closeCompetitionPanel then ctx.panels.closeCompetitionPanel() end
		rngPanel.Visible = false
		equipPanel.Visible = not equipPanel.Visible
	end)

	rollEquipBtn.Activated:Connect(function()
		local reqId = HttpService:GenerateGUID(false)
		local st = state.currentState
		local civId = st and st.worldSession and st.worldSession.civilizationRunId or nil
		local ok, res = pcall(function() return remotes.rollEquipmentFunc:InvokeServer(reqId, civId) end)
		if ok and res and res.ok and res.roll then
			local r = res.roll
			events.feedbackEvent:Fire({
				ok = true,
				text = if r.isDuplicate
					then string.format("Ekipman: %s (Tekrar · +%d Parça)", r.variantName, r.shardsGained)
					else string.format("Yeni Ekipman: %s (%s)!", r.variantName, r.rarity),
			})
		else
			events.feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Ekipman Roll başarısız" })
		end
	end)

	rngBtn.Activated:Connect(function()
		if ctx.panels.closeCompetitionPanel then ctx.panels.closeCompetitionPanel() end
		rngPanel.Visible = not rngPanel.Visible
	end)

	rollBtn.Activated:Connect(function()
		local reqId = HttpService:GenerateGUID(false)
		local st = state.currentState
		local civId = st and st.worldSession and st.worldSession.civilizationRunId or nil
		local ok, res = pcall(function() return remotes.rollKeepVariantFunc:InvokeServer(reqId, civId) end)
		if ok and res and res.ok and res.roll then
			local r = res.roll
			local msg = if r.isDuplicate
				then string.format("Roll: %s (Tekrar · +%d Parça)", r.variantName, r.shardsGained)
				else string.format("Yeni Varyant Açıldı: %s (%s)!", r.variantName, r.rarity)
			events.feedbackEvent:Fire({ ok = true, text = msg })
		else
			events.feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Roll başarısız" })
		end
	end)

	local function refreshRngAndEquipment()
		local st = state.currentState
		if not st then
			return
		end
		if st.rng then
			shardsLabel.Text = "Parça (Shard): " .. tostring(st.rng.shards or 0)
			for vid, btn in pairs(variantButtons) do
				local def = Config.RNG.KEEP_VARIANTS[vid]
				local owned = st.rng.collection and st.rng.collection[vid]
				local isActive = st.rng.activeVariant == vid
				if isActive then
					btn.BackgroundColor3 = Color3.fromRGB(48, 146, 86)
					btn.Text = def.name .. " · AKTİF (" .. def.bonusText .. ")"
				elseif owned then
					btn.BackgroundColor3 = Color3.fromRGB(54, 96, 162)
					btn.Text = def.name .. " · Kuşan (" .. def.bonusText .. ")"
				else
					btn.BackgroundColor3 = Color3.fromRGB(40, 46, 58)
					local costStr = if (def.shardUnlockCost or 0) > 0 then string.format("Aç: %d Parça", def.shardUnlockCost) else "Kilitli"
					btn.Text = string.format("%s · %s (%s)", def.name, costStr, def.bonusText)
				end
			end
		end
		if st.king then
			kingStatsLabel.Text = string.format(
				"Can: %d/%d · Hasar: %d · Savunma: %d",
				st.king.hp or 0, st.king.maxHp or 100, st.king.damage or 18, st.king.defense or 0
			)
		end
		if st.rng and st.rng.equipped then
			for eid, btn in pairs(equipButtons) do
				local def = Config.RNG.EQUIPMENT[eid]
				local owned = st.rng.collection and st.rng.collection[eid]
				local isEquipped = st.rng.equipped[def.category] == eid
				if isEquipped then
					btn.BackgroundColor3 = Color3.fromRGB(48, 146, 86)
					btn.Text = string.format("%s · AKTİF (%s)", def.name, def.bonusText)
				elseif owned then
					btn.BackgroundColor3 = Color3.fromRGB(54, 96, 162)
					btn.Text = string.format("%s · Kuşan (%s)", def.name, def.bonusText)
				else
					btn.BackgroundColor3 = Color3.fromRGB(40, 46, 58)
					btn.Text = string.format("%s · Kilitli [%s] (%s)", def.name, def.rarity, def.bonusText)
				end
			end
		end
	end

	return equipPanel, rngPanel, refreshRngAndEquipment
end

local function buildMergePanel(ctx: any)
	local screenGui = ctx.screenGui
	local remotes = ctx.remotes
	local events = ctx.events
	local state = ctx.state
	local addCorner = ctx.helpers.addCorner
	local HttpService = ctx.services.HttpService

	-- M1 Merge Button, Panel & Explicit Second Confirmation Modal
	local mergeBtn = Instance.new("TextButton")
	mergeBtn.Name = "MergeButton"
	mergeBtn.Size = UDim2.new(0, 96, 0, 46)
	mergeBtn.Position = UDim2.new(1, -844, 1, -58)
	mergeBtn.BackgroundColor3 = Color3.fromRGB(186, 134, 38)
	mergeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	mergeBtn.Font = Enum.Font.GothamBold
	mergeBtn.TextSize = 15
	mergeBtn.Text = "Merge"
	mergeBtn.Parent = screenGui
	addCorner(mergeBtn, 10)

	local mergePanel = Instance.new("Frame")
	mergePanel.Name = "MergePanel"
	mergePanel.Size = UDim2.new(0, 410, 0, 430)
	mergePanel.Position = UDim2.new(0.5, -205, 0.5, -215)
	mergePanel.BackgroundColor3 = Color3.fromRGB(22, 24, 36)
	mergePanel.BackgroundTransparency = 0.06
	mergePanel.Visible = false
	mergePanel.Parent = screenGui
	addCorner(mergePanel, 12)

	local mergeTitle = Instance.new("TextLabel")
	mergeTitle.Name = "MergeTitle"
	mergeTitle.Size = UDim2.new(1, -48, 0, 28)
	mergeTitle.Position = UDim2.new(0, 12, 0, 8)
	mergeTitle.BackgroundTransparency = 1
	mergeTitle.Font = Enum.Font.GothamBold
	mergeTitle.TextSize = 15
	mergeTitle.TextXAlignment = Enum.TextXAlignment.Left
	mergeTitle.TextColor3 = Color3.fromRGB(255, 214, 112)
	mergeTitle.Text = "Merge İlerlemesi"
	mergeTitle.Parent = mergePanel

	local mergeCloseBtn = Instance.new("TextButton")
	mergeCloseBtn.Size = UDim2.new(0, 28, 0, 28)
	mergeCloseBtn.Position = UDim2.new(1, -36, 0, 8)
	mergeCloseBtn.BackgroundColor3 = Color3.fromRGB(92, 54, 54)
	mergeCloseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	mergeCloseBtn.Font = Enum.Font.GothamBold
	mergeCloseBtn.TextSize = 13
	mergeCloseBtn.Text = "X"
	mergeCloseBtn.Parent = mergePanel
	addCorner(mergeCloseBtn, 6)

	local mergeBodyScroll = Instance.new("ScrollingFrame")
	mergeBodyScroll.Name = "MergeBodyScroll"
	mergeBodyScroll.Size = UDim2.new(1, -24, 1, -102)
	mergeBodyScroll.Position = UDim2.new(0, 12, 0, 42)
	mergeBodyScroll.BackgroundTransparency = 1
	mergeBodyScroll.BorderSizePixel = 0
	mergeBodyScroll.ScrollBarThickness = 5
	mergeBodyScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	mergeBodyScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	mergeBodyScroll.Parent = mergePanel

	local mergeBodyLabel = Instance.new("TextLabel")
	mergeBodyLabel.Name = "MergeBodyLabel"
	mergeBodyLabel.Size = UDim2.new(1, -8, 0, 0)
	mergeBodyLabel.AutomaticSize = Enum.AutomaticSize.Y
	mergeBodyLabel.BackgroundTransparency = 1
	mergeBodyLabel.Font = Enum.Font.Gotham
	mergeBodyLabel.TextSize = 12
	mergeBodyLabel.TextWrapped = true
	mergeBodyLabel.TextXAlignment = Enum.TextXAlignment.Left
	mergeBodyLabel.TextYAlignment = Enum.TextYAlignment.Top
	mergeBodyLabel.TextColor3 = Color3.fromRGB(228, 234, 244)
	mergeBodyLabel.Text = "Merge gereksinimleri yükleniyor..."
	mergeBodyLabel.Parent = mergeBodyScroll

	local startMergeBtn = Instance.new("TextButton")
	startMergeBtn.Name = "StartMergeButton"
	startMergeBtn.Size = UDim2.new(1, -24, 0, 38)
	startMergeBtn.Position = UDim2.new(0, 12, 1, -48)
	startMergeBtn.BackgroundColor3 = Color3.fromRGB(186, 134, 38)
	startMergeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	startMergeBtn.Font = Enum.Font.GothamBold
	startMergeBtn.TextSize = 14
	startMergeBtn.Text = "Merge Yap"
	startMergeBtn.Parent = mergePanel
	addCorner(startMergeBtn, 8)

	local confirmMergeModal = Instance.new("Frame")
	confirmMergeModal.Name = "ConfirmMergeModal"
	confirmMergeModal.Size = UDim2.new(0, 390, 0, 290)
	confirmMergeModal.Position = UDim2.new(0.5, -195, 0.5, -145)
	confirmMergeModal.BackgroundColor3 = Color3.fromRGB(28, 22, 34)
	confirmMergeModal.BackgroundTransparency = 0.04
	confirmMergeModal.Visible = false
	confirmMergeModal.ZIndex = 12
	confirmMergeModal.Parent = screenGui
	addCorner(confirmMergeModal, 12)

	local confirmMergeTitle = Instance.new("TextLabel")
	confirmMergeTitle.Size = UDim2.new(1, -20, 0, 28)
	confirmMergeTitle.Position = UDim2.new(0, 10, 0, 10)
	confirmMergeTitle.BackgroundTransparency = 1
	confirmMergeTitle.Font = Enum.Font.GothamBold
	confirmMergeTitle.TextSize = 15
	confirmMergeTitle.TextColor3 = Color3.fromRGB(255, 214, 112)
	confirmMergeTitle.Text = "Merge Onayı (Medeniyet Yenilenir)"
	confirmMergeTitle.ZIndex = 13
	confirmMergeTitle.Parent = confirmMergeModal

	local confirmMergeBody = Instance.new("TextLabel")
	confirmMergeBody.Size = UDim2.new(1, -20, 0, 186)
	confirmMergeBody.Position = UDim2.new(0, 10, 0, 42)
	confirmMergeBody.BackgroundTransparency = 1
	confirmMergeBody.Font = Enum.Font.Gotham
	confirmMergeBody.TextSize = 12
	confirmMergeBody.TextWrapped = true
	confirmMergeBody.TextXAlignment = Enum.TextXAlignment.Left
	confirmMergeBody.TextYAlignment = Enum.TextYAlignment.Top
	confirmMergeBody.TextColor3 = Color3.fromRGB(235, 238, 246)
	confirmMergeBody.Text = ""
	confirmMergeBody.ZIndex = 13
	confirmMergeBody.Parent = confirmMergeModal

	local confirmMergeBtn = Instance.new("TextButton")
	confirmMergeBtn.Name = "ConfirmMergeButton"
	confirmMergeBtn.Size = UDim2.new(0.48, -12, 0, 38)
	confirmMergeBtn.Position = UDim2.new(0, 10, 1, -48)
	confirmMergeBtn.BackgroundColor3 = Color3.fromRGB(198, 136, 36)
	confirmMergeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	confirmMergeBtn.Font = Enum.Font.GothamBold
	confirmMergeBtn.TextSize = 13
	confirmMergeBtn.Text = "Onayla"
	confirmMergeBtn.ZIndex = 13
	confirmMergeBtn.Parent = confirmMergeModal
	addCorner(confirmMergeBtn, 8)

	local cancelMergeBtn = Instance.new("TextButton")
	cancelMergeBtn.Name = "CancelMergeButton"
	cancelMergeBtn.Size = UDim2.new(0.48, -12, 0, 38)
	cancelMergeBtn.Position = UDim2.new(0.52, 2, 1, -48)
	cancelMergeBtn.BackgroundColor3 = Color3.fromRGB(64, 74, 92)
	cancelMergeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	cancelMergeBtn.Font = Enum.Font.GothamBold
	cancelMergeBtn.TextSize = 13
	cancelMergeBtn.Text = "İptal"
	cancelMergeBtn.ZIndex = 13
	cancelMergeBtn.Parent = confirmMergeModal
	addCorner(cancelMergeBtn, 8)

	mergeBtn.Activated:Connect(function()
		mergePanel.Visible = not mergePanel.Visible
		if not mergePanel.Visible then
			confirmMergeModal.Visible = false
		end
	end)
	mergeCloseBtn.Activated:Connect(function()
		mergePanel.Visible = false
		confirmMergeModal.Visible = false
	end)
	startMergeBtn.Activated:Connect(function()
		local m = state.currentState.merge
		if not m or not m.canMerge then
			events.feedbackEvent:Fire({ ok = false, text = (m and m.isUnknown and "Geçiş sonucu doğrulanıyor; lütfen yeniden bağlan") or (m and m.firstMissing and ("Eksik hedef: " .. m.firstMissing)) or "Merge gereksinimleri henüz tamamlanmadı" })
			return
		end
		confirmMergeModal.Visible = true
	end)
	cancelMergeBtn.Activated:Connect(function()
		confirmMergeModal.Visible = false
		events.feedbackEvent:Fire({ ok = true, text = "Merge işlemi iptal edildi." })
	end)

	confirmMergeBtn.Activated:Connect(function()
		if state.mergeBusy then return end
		state.mergeBusy = true
		startMergeBtn.Active = false
		startMergeBtn.Text = "Merge İşleniyor..."
		local m = state.currentState.merge
		local targetMerge = m and m.nextMerge or ((m and m.currentMerge or 0) + 1)
		local unlockStr = if m and m.unlockLabels and #m.unlockLabels > 0 then table.concat(m.unlockLabels, ", ") else "Yeni kalıcı içerikler"
		local srcCivId = m and m.civilizationRunId or nil
		local trId = "MG_" .. HttpService:GenerateGUID(false)
		local ok, res = pcall(function()
			return remotes.requestMergeFunc:InvokeServer(trId, true, srcCivId)
		end)
		state.mergeBusy = false
		confirmMergeModal.Visible = false
		if ok and res and res.ok then
			mergePanel.Visible = false
			events.feedbackEvent:Fire({ ok = true, text = string.format("Merge %d tamamlandı! Açılanlar: %s.", targetMerge, unlockStr) })
		else
			events.feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Merge tamamlanamadı" })
		end
	end)

	local function refreshMergePanel()
		local st = state.currentState
		if not st or not st.merge then
			return
		end
		local m = st.merge
		local curM = m.currentMerge or 0
		if m.maxTierReached then
			local unlockedText = if m.completedUnlockLabels and #m.completedUnlockLabels > 0
				then table.concat(m.completedUnlockLabels, ", ")
				else "Yok"
			mergeTitle.Text = string.format("Merge %d (Mevcut Maksimum)", curM)
			mergeBodyLabel.Text = string.format(
				"Merge %d tamamlandı! Mevcut maksimum Merge seviyesindesin.\n\nKALICI AÇIK İÇERİKLER:\n%s\n\nMerge %d henüz aktif değil; sonraki aşamada eklenecektir.",
				curM,
				unlockedText,
				curM + 1
			)
			startMergeBtn.Active = false
			startMergeBtn.BackgroundColor3 = Color3.fromRGB(68, 74, 86)
			startMergeBtn.Text = string.format("Merge %d Henüz Aktif Değil", curM + 1)
			confirmMergeModal.Visible = false
		else
			local nextM = m.nextMerge or (curM + 1)
			local unlocksStr = if m.unlockLabels and #m.unlockLabels > 0 then table.concat(m.unlockLabels, ", ") else "-"
			mergeTitle.Text = string.format("Merge %d → Merge %d%s", curM, nextM, if m.displayName then (" · " .. m.displayName) else "")
			local lines = { "GEREKSİNİMLER:" }
			for _, r in ipairs(m.requirements or {}) do
				table.insert(lines, string.format("%s %s", if r.met then "[✓]" else "[✗]", r.label))
			end
			table.insert(lines, "")
			table.insert(lines, "AÇILACAK: " .. unlocksStr)
			table.insert(lines, "KORUNACAK: Merge, Kalıcı Erişimler, RNG Koleksiyonu, Ekipman, Shard")
			table.insert(lines, "SIFIRLANACAK: Binalar, Kaynak/Altın, Asker/İşçi, Yetenek Seviyeleri, Çağ, Kamplar, Kuleler, Fetih")
			mergeBodyLabel.Text = table.concat(lines, "\n")

			confirmMergeTitle.Text = string.format("Merge %d Onayı (Medeniyet Yenilenir)", nextM)
			confirmMergeBody.Text = string.format(
				"AÇILACAK KALICI İÇERİKLER:\n• %s\n\nKORUNACAK:\n• Merge (+1 → %d), Kalıcı Erişimler, RNG Koleksiyonu, Ekipmanlar, Parça (Shard)\n\nSIFIRLANACAK:\n• Binalar, Kaynaklar, Altın, Askerler, İşçiler, Yetenek Seviyeleri, Çağ, Kamplar, Kuleler, Fetihler",
				unlocksStr,
				nextM
			)
			confirmMergeBtn.Text = string.format("Onayla (Merge %d)", nextM)

			if m.isUnknown then
				startMergeBtn.Active = false
				startMergeBtn.BackgroundColor3 = Color3.fromRGB(142, 68, 68)
				startMergeBtn.Text = "Geçiş Doğrulanıyor (Yeniden Bağlan)"
			elseif m.isTransitioning or state.mergeBusy then
				startMergeBtn.Active = false
				startMergeBtn.BackgroundColor3 = Color3.fromRGB(96, 86, 64)
				startMergeBtn.Text = "Merge İşleniyor..."
			elseif not m.allowMerge then
				startMergeBtn.Active = false
				startMergeBtn.BackgroundColor3 = Color3.fromRGB(68, 74, 86)
				startMergeBtn.Text = "Merge Üretimde Kapalı"
			elseif m.canMerge then
				startMergeBtn.Active = true
				startMergeBtn.BackgroundColor3 = Color3.fromRGB(198, 136, 36)
				startMergeBtn.Text = string.format("Merge Yap (%d → %d)", curM, nextM)
			else
				startMergeBtn.Active = false
				startMergeBtn.BackgroundColor3 = Color3.fromRGB(72, 78, 92)
				startMergeBtn.Text = "Eksik Gereksinimler Var"
			end
		end
	end

	return refreshMergePanel
end

local function buildWorldPanel(ctx: any)
	local screenGui = ctx.screenGui
	local remotes = ctx.remotes
	local events = ctx.events
	local state = ctx.state
	local addCorner = ctx.helpers.addCorner
	local HttpService = ctx.services.HttpService

	-- W6.2 Minimal World Management Button, Panel & Explicit Confirmation Modal
	local worldBtn = Instance.new("TextButton")
	worldBtn.Name = "WorldButton"
	worldBtn.Size = UDim2.new(0, 96, 0, 46)
	worldBtn.Position = UDim2.new(1, -740, 1, -58)
	worldBtn.BackgroundColor3 = Color3.fromRGB(58, 108, 148)
	worldBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	worldBtn.Font = Enum.Font.GothamBold
	worldBtn.TextSize = 15
	worldBtn.Text = "Dünya"
	worldBtn.Parent = screenGui
	addCorner(worldBtn, 10)

	local worldPanel = Instance.new("Frame")
	worldPanel.Name = "WorldPanel"
	worldPanel.Size = UDim2.new(0, 320, 0, 214)
	worldPanel.Position = UDim2.new(0.5, -160, 0.5, -107)
	worldPanel.BackgroundColor3 = Color3.fromRGB(20, 26, 36)
	worldPanel.BackgroundTransparency = 0.08
	worldPanel.Visible = false
	worldPanel.Parent = screenGui
	addCorner(worldPanel, 12)

	local worldTitle = Instance.new("TextLabel")
	worldTitle.Size = UDim2.new(1, -20, 0, 28)
	worldTitle.Position = UDim2.new(0, 10, 0, 8)
	worldTitle.BackgroundTransparency = 1
	worldTitle.Font = Enum.Font.GothamBold
	worldTitle.TextSize = 16
	worldTitle.TextXAlignment = Enum.TextXAlignment.Left
	worldTitle.TextColor3 = Color3.fromRGB(240, 246, 255)
	worldTitle.Text = "Dünya & Medeniyet Oturumu"
	worldTitle.Parent = worldPanel

	local worldInfoLabel = Instance.new("TextLabel")
	worldInfoLabel.Name = "WorldInfoLabel"
	worldInfoLabel.Size = UDim2.new(1, -20, 0, 86)
	worldInfoLabel.Position = UDim2.new(0, 10, 0, 40)
	worldInfoLabel.BackgroundTransparency = 1
	worldInfoLabel.Font = Enum.Font.Gotham
	worldInfoLabel.TextSize = 13
	worldInfoLabel.TextWrapped = true
	worldInfoLabel.TextXAlignment = Enum.TextXAlignment.Left
	worldInfoLabel.TextYAlignment = Enum.TextYAlignment.Top
	worldInfoLabel.TextColor3 = Color3.fromRGB(214, 224, 238)
	worldInfoLabel.Text = "Kalıcı Merge: 0\nMedeniyet Çağı: 1\nDünya Durumu: Aktif"
	worldInfoLabel.Parent = worldPanel

	local resumeCivBtn = Instance.new("TextButton")
	resumeCivBtn.Name = "ResumeCivButton"
	resumeCivBtn.Size = UDim2.new(1, -20, 0, 34)
	resumeCivBtn.Position = UDim2.new(0, 10, 0, 130)
	resumeCivBtn.BackgroundColor3 = Color3.fromRGB(48, 146, 86)
	resumeCivBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	resumeCivBtn.Font = Enum.Font.GothamBold
	resumeCivBtn.TextSize = 13
	resumeCivBtn.Text = "Medeniyetime Devam Et"
	resumeCivBtn.Parent = worldPanel
	addCorner(resumeCivBtn, 8)

	local startNewWorldBtn = Instance.new("TextButton")
	startNewWorldBtn.Name = "StartNewWorldButton"
	startNewWorldBtn.Size = UDim2.new(1, -20, 0, 34)
	startNewWorldBtn.Position = UDim2.new(0, 10, 0, 170)
	startNewWorldBtn.BackgroundColor3 = Color3.fromRGB(178, 66, 56)
	startNewWorldBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	startNewWorldBtn.Font = Enum.Font.GothamBold
	startNewWorldBtn.TextSize = 13
	startNewWorldBtn.Text = "Yeni Dünya Başlat"
	startNewWorldBtn.Parent = worldPanel
	addCorner(startNewWorldBtn, 8)

	local confirmNewWorldModal = Instance.new("Frame")
	confirmNewWorldModal.Name = "ConfirmNewWorldModal"
	confirmNewWorldModal.Size = UDim2.new(0, 360, 0, 260)
	confirmNewWorldModal.Position = UDim2.new(0.5, -180, 0.5, -130)
	confirmNewWorldModal.BackgroundColor3 = Color3.fromRGB(24, 20, 28)
	confirmNewWorldModal.BackgroundTransparency = 0.04
	confirmNewWorldModal.Visible = false
	confirmNewWorldModal.ZIndex = 10
	confirmNewWorldModal.Parent = screenGui
	addCorner(confirmNewWorldModal, 12)

	local confirmTitle = Instance.new("TextLabel")
	confirmTitle.Size = UDim2.new(1, -20, 0, 28)
	confirmTitle.Position = UDim2.new(0, 10, 0, 10)
	confirmTitle.BackgroundTransparency = 1
	confirmTitle.Font = Enum.Font.GothamBold
	confirmTitle.TextSize = 15
	confirmTitle.TextColor3 = Color3.fromRGB(255, 204, 102)
	confirmTitle.Text = "Yeni Dünya Onayı (Merge Artmaz)"
	confirmTitle.ZIndex = 11
	confirmTitle.Parent = confirmNewWorldModal

	local confirmBody = Instance.new("TextLabel")
	confirmBody.Name = "ConfirmNewWorldBody"
	confirmBody.Size = UDim2.new(1, -20, 0, 156)
	confirmBody.Position = UDim2.new(0, 10, 0, 42)
	confirmBody.BackgroundTransparency = 1
	confirmBody.Font = Enum.Font.Gotham
	confirmBody.TextSize = 12
	confirmBody.TextWrapped = true
	confirmBody.TextXAlignment = Enum.TextXAlignment.Left
	confirmBody.TextYAlignment = Enum.TextYAlignment.Top
	confirmBody.TextColor3 = Color3.fromRGB(232, 236, 244)
	confirmBody.Text = "KORUNACAK (Kalıcı Profil):\n• Merge Sayısı, RNG Koleksiyonu, Ekipmanlar, Parça (Shard)\n\nSIFIRLANACAK (Geçici Medeniyet):\n• Binalar, Kaynaklar (Odun/Taş/Gıda/Altın), Askerler, İşçiler\n• Medeniyet Skill Tree, Çağ, Üretim Kampları, Savunma Kuleleri, Fetihler\n\nNot: Yeni Dünya başlatmak Merge sayısını artırmaz."
	confirmBody.ZIndex = 11
	confirmBody.Parent = confirmNewWorldModal

	local confirmNewWorldBtn = Instance.new("TextButton")
	confirmNewWorldBtn.Name = "ConfirmNewWorldButton"
	confirmNewWorldBtn.Size = UDim2.new(0.48, -12, 0, 38)
	confirmNewWorldBtn.Position = UDim2.new(0, 10, 1, -48)
	confirmNewWorldBtn.BackgroundColor3 = Color3.fromRGB(194, 58, 52)
	confirmNewWorldBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	confirmNewWorldBtn.Font = Enum.Font.GothamBold
	confirmNewWorldBtn.TextSize = 13
	confirmNewWorldBtn.Text = "Onayla (Yeni Dünya)"
	confirmNewWorldBtn.ZIndex = 11
	confirmNewWorldBtn.Parent = confirmNewWorldModal
	addCorner(confirmNewWorldBtn, 8)

	local cancelNewWorldBtn = Instance.new("TextButton")
	cancelNewWorldBtn.Name = "CancelNewWorldButton"
	cancelNewWorldBtn.Size = UDim2.new(0.48, -12, 0, 38)
	cancelNewWorldBtn.Position = UDim2.new(0.52, 2, 1, -48)
	cancelNewWorldBtn.BackgroundColor3 = Color3.fromRGB(64, 74, 92)
	cancelNewWorldBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	cancelNewWorldBtn.Font = Enum.Font.GothamBold
	cancelNewWorldBtn.TextSize = 13
	cancelNewWorldBtn.Text = "İptal"
	cancelNewWorldBtn.ZIndex = 11
	cancelNewWorldBtn.Parent = confirmNewWorldModal
	addCorner(cancelNewWorldBtn, 8)

	worldBtn.Activated:Connect(function()
		worldPanel.Visible = not worldPanel.Visible
		if not worldPanel.Visible then
			confirmNewWorldModal.Visible = false
		end
	end)

	resumeCivBtn.Activated:Connect(function()
		worldPanel.Visible = false
		confirmNewWorldModal.Visible = false
		events.feedbackEvent:Fire({ ok = true, text = "Mevcut medeniyetine devam ediyorsun." })
	end)

	startNewWorldBtn.Activated:Connect(function()
		confirmNewWorldModal.Visible = true
	end)

	cancelNewWorldBtn.Activated:Connect(function()
		confirmNewWorldModal.Visible = false
		events.feedbackEvent:Fire({ ok = true, text = "Yeni dünya işlemi iptal edildi." })
	end)

	confirmNewWorldBtn.Activated:Connect(function()
		if state.newWorldBusy then return end
		state.newWorldBusy = true
		local trId = "NW_" .. HttpService:GenerateGUID(false)
		local ok, res = pcall(function()
			return remotes.requestNewWorldFunc:InvokeServer(trId, true)
		end)
		state.newWorldBusy = false
		confirmNewWorldModal.Visible = false
		if ok and res and res.ok then
			worldPanel.Visible = false
			events.feedbackEvent:Fire({ ok = true, text = "Yeni dünya başlatıldı! Kalıcı profilin (Merge, Koleksiyon, Ekipman, Parça) korundu." })
		else
			events.feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Yeni dünya başlatılamadı" })
		end
	end)

	local function refreshWorldPanel()
		local st = state.currentState
		if not st or not (st.worldSession or st.persistentProfile) then
			return
		end
		local ws = st.worldSession or {}
		local prof = st.persistentProfile or {}
		local mergeCnt = prof.mergeCount or ws.mergeCount or 0
		local civShort = if type(ws.civilizationRunId) == "string" then string.sub(ws.civilizationRunId, 1, 14) else "--"
		local worldShort = if type(ws.worldRunId) == "string" then string.sub(ws.worldRunId, 1, 14) else "--"
		local statusTxt = if ws.status == "Transitioning" then "Geçiş Yapılıyor" else "Aktif (Devam Ediyor)"
		worldInfoLabel.Text = string.format(
			"Kalıcı Merge: %d · Oyuncu Seviyesi: %d\nMedeniyet Çağı: %d (%s)\nAktif Dünya: %s · Medeniyet: %s\nDurum: %s",
			mergeCnt,
			prof.playerLevel or 1,
			st.age or 1,
			st.ageName or "Yerleşim Çağı",
			worldShort,
			civShort,
			statusTxt
		)
		local allowed = ws.allowNewWorld ~= false
		startNewWorldBtn.Active = allowed
		startNewWorldBtn.BackgroundColor3 = if allowed then Color3.fromRGB(178, 66, 56) else Color3.fromRGB(72, 76, 86)
		startNewWorldBtn.Text = if allowed then "Yeni Dünya Başlat" else "Yeni Dünya (Kapalı)"
	end

	return refreshWorldPanel
end

function MergeWorldRngPanels.Mount(ctx: any)
	local equipPanel, rngPanel, refreshRngAndEquipment = buildEquipmentAndRngPanels(ctx)
	local refreshMergePanel = buildMergePanel(ctx)
	local refreshWorldPanel = buildWorldPanel(ctx)

	return {
		refreshRngAndEquipment = refreshRngAndEquipment,
		refreshMergePanel = refreshMergePanel,
		refreshWorldPanel = refreshWorldPanel,
		closeRngPanel = function()
			rngPanel.Visible = false
		end,
		closeEquipPanel = function()
			equipPanel.Visible = false
		end,
	}
end

return MergeWorldRngPanels
