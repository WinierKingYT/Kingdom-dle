-- StarterPlayer/StarterPlayerScripts/HUD/TopBarModule.luau
-- R2.2: Top resource bar, TopActionBar container, SelectionInfo readout, ReturnHome/AdvanceAge/ControlMode/SkillTree/Collection buttons, and Competition (Leaderboard) panel.
-- Reads/mutates shared client state exclusively through ctx.state (owned by HUDController).
-- Zero RemoteEvent listeners, zero RenderStepped/Heartbeat loops, never requires HUDController.

local TopBarModule = {}

function TopBarModule.FormatUpgradeCost(cost: { [string]: number }?): string
	if type(cost) ~= "table" then
		return ""
	end
	local parts = {}
	if (cost.Wood or 0) > 0 then table.insert(parts, tostring(cost.Wood) .. "O") end
	if (cost.Stone or 0) > 0 then table.insert(parts, tostring(cost.Stone) .. "T") end
	if (cost.Food or 0) > 0 then table.insert(parts, tostring(cost.Food) .. "G") end
	if (cost.Gold or 0) > 0 then table.insert(parts, tostring(cost.Gold) .. " Altın") end
	return table.concat(parts, ", ")
end

function TopBarModule.FormatTopBarText(st: any, Config: any): string
	local ageTag = st.ageName or "Yerleşim Çağı"
	local wRate, sRate, fRate = 0, 0, 0
	for _, w in ipairs(st.workers or {}) do
		if w.resourceType == "Wood" then
			wRate += Config.OFFLINE.RATES_PER_MIN.Wood
		elseif w.resourceType == "Stone" then
			sRate += Config.OFFLINE.RATES_PER_MIN.Stone
		elseif w.resourceType == "Food" then
			fRate += Config.OFFLINE.RATES_PER_MIN.Food
		end
	end
	local pg = st.passiveGold or {}
	local goldRate = pg.ratePerMin or 0
	local taxTag = if pg.taxationUnlocked then "Vergi: Açık" else "Vergi: Kapalı"
	local goldRateStr = if goldRate == math.floor(goldRate) then tostring(math.floor(goldRate)) else string.format("%.1f", goldRate)
	local res = st.resources or {}
	local ironStr = if (st.age or 1) >= 3 or (res.IronOre or 0) > 0 or (res.Iron or 0) > 0
		then string.format(" | DC:%d | D:%d", res.IronOre or 0, res.Iron or 0)
		else ""
	return string.format(
		"%s | Odun:%d (+%d/dk) | Taş:%d (+%d/dk) | Gıda:%d (+%d/dk) | Altın:%d (+%s/dk · %s)%s | Nüfus:%d/%d",
		ageTag,
		res.Wood or 0, wRate,
		res.Stone or 0, sRate,
		res.Food or 0, fRate,
		res.Gold or 0, goldRateStr, taxTag,
		ironStr,
		st.popUsed or 0,
		st.popCap or 4
	)
end

local function buildCompetitionPanel(ctx: any, topActionBar: Frame)
	local screenGui = ctx.screenGui
	local addCorner = ctx.helpers.addCorner
	local focusEvent = ctx.events.focusEvent

	local compBtn = Instance.new("TextButton")
	compBtn.Name = "CompetitionToggleButton"
	compBtn.LayoutOrder = 7
	compBtn.Size = UDim2.new(0, 74, 0, 32)
	compBtn.BackgroundColor3 = Color3.fromRGB(36, 46, 66)
	compBtn.TextColor3 = Color3.fromRGB(240, 244, 255)
	compBtn.Font = Enum.Font.GothamBold
	compBtn.TextSize = 12
	compBtn.Text = "Rekabet"
	compBtn.Parent = topActionBar
	addCorner(compBtn, 8)

	local compPanel = Instance.new("Frame")
	compPanel.Name = "CompetitionPanel"
	compPanel.Size = UDim2.new(0, 310, 0, 200)
	compPanel.Position = UDim2.new(1, -322, 0, 104)
	compPanel.BackgroundColor3 = Color3.fromRGB(22, 28, 38)
	compPanel.BackgroundTransparency = 0.12
	compPanel.Visible = false
	compPanel.Parent = screenGui
	addCorner(compPanel, 10)

	local compScroll = Instance.new("ScrollingFrame")
	compScroll.Size = UDim2.new(1, -12, 1, -12)
	compScroll.Position = UDim2.new(0, 6, 0, 6)
	compScroll.BackgroundTransparency = 1
	compScroll.BorderSizePixel = 0
	compScroll.ScrollBarThickness = 4
	compScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	compScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	compScroll.Parent = compPanel

	local compLayout = Instance.new("UIListLayout")
	compLayout.Padding = UDim.new(0, 6)
	compLayout.Parent = compScroll

	compBtn.Activated:Connect(function()
		compPanel.Visible = not compPanel.Visible
	end)

	local function refreshLeaderboard(rows: { any })
		for _, c in ipairs(compScroll:GetChildren()) do
			if c:IsA("Frame") then
				c:Destroy()
			end
		end
		for rank, r in ipairs(rows or {}) do
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -6, 0, 42)
			row.BackgroundColor3 = Color3.fromRGB(34, 42, 56)
			row.Parent = compScroll
			addCorner(row, 6)

			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(1, -82, 1, 0)
			lbl.Position = UDim2.new(0, 8, 0, 0)
			lbl.BackgroundTransparency = 1
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.TextWrapped = true
			lbl.Font = Enum.Font.GothamSemibold
			lbl.TextSize = 11
			lbl.TextColor3 = Color3.fromRGB(235, 240, 248)
			lbl.Text = string.format("#%d %s · %s\nNüfus:%d/%d · Asker:%d · +%d/dk",
				rank, r.displayName, r.ageName, r.popUsed, r.popCap, r.soldierCount, r.prodPerMin)
			lbl.Parent = row

			local visitBtn = Instance.new("TextButton")
			visitBtn.Size = UDim2.new(0, 68, 0, 28)
			visitBtn.Position = UDim2.new(1, -74, 0.5, -14)
			visitBtn.BackgroundColor3 = Color3.fromRGB(54, 128, 214)
			visitBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
			visitBtn.Font = Enum.Font.GothamBold
			visitBtn.TextSize = 11
			visitBtn.Text = "Ziyaret"
			visitBtn.Parent = row
			addCorner(visitBtn, 6)
			visitBtn.Activated:Connect(function()
				focusEvent:Fire(r.origin)
			end)
		end
	end

	return compPanel, refreshLeaderboard
end

function TopBarModule.Mount(ctx: any)
	local screenGui = ctx.screenGui
	local Config = ctx.shared.Config
	local remotes = ctx.remotes
	local events = ctx.events
	local state = ctx.state
	local addCorner = ctx.helpers.addCorner
	local SkillTreeUI = ctx.widgets.SkillTreeUI
	local CollectionUI = ctx.widgets.CollectionUI

	-- Top resource & plot bar
	local topBar = Instance.new("Frame")
	topBar.Name = "TopBar"
	topBar.Size = UDim2.new(1, -24, 0, 46)
	topBar.Position = UDim2.new(0, 12, 0, 10)
	topBar.BackgroundColor3 = Color3.fromRGB(22, 28, 38)
	topBar.BackgroundTransparency = 0.16
	topBar.Parent = screenGui
	addCorner(topBar, 10)

	local topLabel = Instance.new("TextLabel")
	topLabel.Name = "StatusText"
	topLabel.Size = UDim2.new(1, -24, 1, 0)
	topLabel.Position = UDim2.new(0, 12, 0, 0)
	topLabel.BackgroundTransparency = 1
	topLabel.TextXAlignment = Enum.TextXAlignment.Left
	topLabel.Font = Enum.Font.GothamSemibold
	topLabel.TextSize = 15
	topLabel.TextColor3 = Color3.fromRGB(240, 244, 250)
	topLabel.Text = "Yerleşim | Odun: -- | Taş: -- | Nüfus: 0/4"
	topLabel.Parent = topBar

	-- Responsive Top Action Bar (G5.4 Section 27)
	local topActionBar = Instance.new("Frame")
	topActionBar.Name = "TopActionBar"
	topActionBar.Size = UDim2.new(1, -24, 0, 34)
	topActionBar.Position = UDim2.new(0, 12, 0, 62)
	topActionBar.BackgroundTransparency = 1
	topActionBar.Parent = screenGui

	local topActionLayout = Instance.new("UIListLayout")
	topActionLayout.FillDirection = Enum.FillDirection.Horizontal
	topActionLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	topActionLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	topActionLayout.SortOrder = Enum.SortOrder.LayoutOrder
	topActionLayout.Padding = UDim.new(0, 4)
	topActionLayout.Parent = topActionBar

	-- Control Mode toggle button (Simple <-> RTS)
	local modeBtn = Instance.new("TextButton")
	modeBtn.Name = "ControlModeButton"
	modeBtn.LayoutOrder = 6
	modeBtn.Size = UDim2.new(0, 92, 0, 32)
	modeBtn.BackgroundColor3 = Color3.fromRGB(44, 68, 96)
	modeBtn.TextColor3 = Color3.fromRGB(240, 244, 255)
	modeBtn.Font = Enum.Font.GothamBold
	modeBtn.TextSize = 12
	modeBtn.Text = "Mod: Basit"
	modeBtn.Parent = topActionBar
	addCorner(modeBtn, 8)

	modeBtn.Activated:Connect(function()
		state.currentControlMode = if state.currentControlMode == "Simple" then "RTS" else "Simple"
		modeBtn.Text = if state.currentControlMode == "Simple" then "Mod: Basit" else "Mod: RTS"
		modeBtn.BackgroundColor3 = if state.currentControlMode == "Simple" then Color3.fromRGB(44, 68, 96) else Color3.fromRGB(52, 134, 78)
		events.controlModeEvent:Fire(state.currentControlMode)
		events.feedbackEvent:Fire({
			ok = true,
			text = if state.currentControlMode == "RTS"
				then "Gelişmiş RTS Modu: Sol sürükle kutu seçimi, Sağ tık emir, X dur"
				else "Basit Kontrol Modu aktif (Mevcut emirler korundu)",
		})
	end)

	-- P1 Civilization Skill Tree button & mounted standalone UI module
	local skillTreeWidget = SkillTreeUI.Mount(screenGui, remotes.upgradeSkillFunc, events.feedbackEvent)
	local skillBtn = Instance.new("TextButton")
	skillBtn.Name = "SkillTreeButton"
	skillBtn.LayoutOrder = 5
	skillBtn.Size = UDim2.new(0, 94, 0, 32)
	skillBtn.BackgroundColor3 = Color3.fromRGB(54, 118, 86)
	skillBtn.TextColor3 = Color3.fromRGB(245, 252, 245)
	skillBtn.Font = Enum.Font.GothamBold
	skillBtn.TextSize = 12
	skillBtn.Text = "Yetenekler"
	skillBtn.Parent = topActionBar
	addCorner(skillBtn, 8)
	skillBtn.Activated:Connect(function()
		skillTreeWidget.Toggle()
	end)

	-- G5.2 / G5.3 / G5.4 Standalone Collection & RNG button & panel
	local collectionWidget = CollectionUI.Create(screenGui, {
		rollTable = remotes.rollTableFunc,
		equipKing = remotes.equipKingFunc,
		equipKeep = remotes.equipKeepVariantFunc,
		equipItem = remotes.equipItemFunc,
		unlockWithShards = remotes.unlockVariantWithShardsFunc,
	}, events.feedbackEvent)
	local collectionBtn = Instance.new("TextButton")
	collectionBtn.Name = "CollectionToggleButton"
	collectionBtn.LayoutOrder = 4
	collectionBtn.Size = UDim2.new(0, 88, 0, 32)
	collectionBtn.BackgroundColor3 = Color3.fromRGB(142, 66, 198)
	collectionBtn.TextColor3 = Color3.fromRGB(255, 246, 255)
	collectionBtn.Font = Enum.Font.GothamBold
	collectionBtn.TextSize = 12
	collectionBtn.Text = "Koleksiyon"
	collectionBtn.Parent = topActionBar
	addCorner(collectionBtn, 8)

	local compPanel, refreshLeaderboard = buildCompetitionPanel(ctx, topActionBar)

	collectionBtn.Activated:Connect(function()
		compPanel.Visible = false
		if ctx.panels.closeRngPanel then ctx.panels.closeRngPanel() end
		if ctx.panels.closeEquipPanel then ctx.panels.closeEquipPanel() end
		collectionWidget.Toggle()
	end)

	-- Bottom-left selection / feedback readout
	local infoBox = Instance.new("Frame")
	infoBox.Name = "SelectionInfo"
	infoBox.Size = UDim2.new(0, 340, 0, 44)
	infoBox.Position = UDim2.new(0, 12, 1, -56)
	infoBox.BackgroundColor3 = Color3.fromRGB(22, 28, 38)
	infoBox.BackgroundTransparency = 0.18
	infoBox.Parent = screenGui
	addCorner(infoBox, 10)

	local infoLabel = Instance.new("TextLabel")
	infoLabel.Name = "InfoText"
	infoLabel.Size = UDim2.new(1, -20, 1, 0)
	infoLabel.Position = UDim2.new(0, 10, 0, 0)
	infoLabel.BackgroundTransparency = 1
	infoLabel.TextXAlignment = Enum.TextXAlignment.Left
	infoLabel.Font = Enum.Font.Gotham
	infoLabel.TextSize = 14
	infoLabel.TextColor3 = Color3.fromRGB(226, 232, 240)
	infoLabel.Text = "Hücre seçmek için plot'a tıkla veya İnşa'yı aç"
	infoLabel.Parent = infoBox

	events.feedbackEvent.Event:Connect(function(fb)
		if not fb then
			return
		end
		infoLabel.TextColor3 = if fb.ok
			then Color3.fromRGB(120, 235, 145)
			else Color3.fromRGB(255, 128, 128)
		infoLabel.Text = fb.text or ""
	end)

	-- Bottom-right persistent action buttons: [Çağ Atla] & [Köye Dön (H)]
	local ageBtn = Instance.new("TextButton")
	ageBtn.Name = "AdvanceAgeButton"
	ageBtn.Size = UDim2.new(0, 110, 0, 46)
	ageBtn.Position = UDim2.new(1, -636, 1, -58)
	ageBtn.BackgroundColor3 = Color3.fromRGB(154, 86, 212)
	ageBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	ageBtn.Font = Enum.Font.GothamBold
	ageBtn.TextSize = 15
	ageBtn.Text = "Çağ Atla"
	ageBtn.Parent = screenGui
	addCorner(ageBtn, 10)

	ageBtn.Activated:Connect(function()
		local st = state.currentState
		local expAge = st and st.age or 1
		local cid = st and st.worldSession and st.worldSession.civilizationRunId or nil
		local ok, res = pcall(function()
			return remotes.advanceAgeFunc:InvokeServer(expAge, cid)
		end)
		if ok and res and res.ok then
			local newName = (res.state and res.state.ageName) or "yeni çağ"
			events.feedbackEvent:Fire({ ok = true, text = newName .. " çağına geçildi!" })
		else
			events.feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Çağ atlanamadı" })
		end
	end)

	local homeBtn = Instance.new("TextButton")
	homeBtn.Name = "ReturnHomeButton"
	homeBtn.Size = UDim2.new(0, 140, 0, 46)
	homeBtn.Position = UDim2.new(1, -152, 1, -58)
	homeBtn.BackgroundColor3 = Color3.fromRGB(54, 128, 214)
	homeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	homeBtn.Font = Enum.Font.GothamBold
	homeBtn.TextSize = 16
	homeBtn.Text = "Köye Dön (H)"
	homeBtn.Parent = screenGui
	addCorner(homeBtn, 10)

	homeBtn.Activated:Connect(function()
		events.focusEvent:Fire()
	end)

	local function refreshTopBar()
		local st = state.currentState
		topLabel.TextSize = 13
		topLabel.Text = TopBarModule.FormatTopBarText(st, Config)
		ageBtn.Visible = (st.age or 1) < #Config.AGES
		skillTreeWidget.Refresh(st.skills)
	end

	local function setSessionBlocked(st: any)
		topLabel.Text = "OTURUM KİLİTLİ / VERİ YÜKLENEMEDİ: " .. tostring(st.sessionError or st.loadStatus or "Bilinmeyen hata")
		events.feedbackEvent:Fire({ ok = false, text = "Kayıt oturumu aktif değil; işlemler engellendi." })
	end

	local function setInfoText(text: string, color: Color3?)
		if color then
			infoLabel.TextColor3 = color
		end
		infoLabel.Text = text
	end

	return {
		topActionBar = topActionBar,
		skillTreeWidget = skillTreeWidget,
		collectionWidget = collectionWidget,
		refreshTopBar = refreshTopBar,
		refreshLeaderboard = refreshLeaderboard,
		setSessionBlocked = setSessionBlocked,
		setInfoText = setInfoText,
		closeCompetitionPanel = function()
			compPanel.Visible = false
		end,
	}
end

return TopBarModule
