-- StarterPlayer/StarterPlayerScripts/HUD/KingEncounterTradePanels.luau
-- R2.2: Playable King controls & ability bar (K/E/F/1-4), EncounterPanel (BanditHideout & BattleTower), and TradeProdPanel (Market, IronSmelter, IronMiningCamp, 10x trades, production).
-- Reads/mutates shared client state exclusively through ctx.state (owned by HUDController).
-- Zero RemoteEvent listeners, zero RenderStepped/Heartbeat loops, never requires HUDController.

local KingEncounterTradePanels = {}

local TRADE_UI_ORDER = {
	{ id = "Wood", label = "Odun", sell = 4, buy = 8 },
	{ id = "Stone", label = "Taş", sell = 5, buy = 10 },
	{ id = "Food", label = "Gıda", sell = 3, buy = 6 },
	{ id = "IronOre", label = "D.Cevher", sell = 8, buy = 16 },
	{ id = "Iron", label = "Demir", sell = 20, buy = 40 },
}

local function buildKingControls(ctx: any)
	local screenGui = ctx.screenGui
	local topActionBar = ctx.topActionBar
	local remotes = ctx.remotes
	local events = ctx.events
	local state = ctx.state
	local addCorner = ctx.helpers.addCorner
	local UserInputService = ctx.services.UserInputService

	local kingBtn = Instance.new("TextButton")
	kingBtn.Name = "KingModeButton"
	kingBtn.LayoutOrder = 3
	kingBtn.Size = UDim2.new(0, 108, 0, 32)
	kingBtn.BackgroundColor3 = Color3.fromRGB(98, 42, 152)
	kingBtn.TextColor3 = Color3.fromRGB(255, 244, 210)
	kingBtn.Font = Enum.Font.GothamBold
	kingBtn.TextSize = 11
	kingBtn.Text = "Kral: Kapalı (K)"
	kingBtn.Parent = topActionBar
	addCorner(kingBtn, 8)

	local kingGatherBtn = Instance.new("TextButton")
	kingGatherBtn.Name = "KingGatherButton"
	kingGatherBtn.Size = UDim2.new(0, 146, 0, 42)
	kingGatherBtn.Position = UDim2.new(0.5, -73, 1, -110)
	kingGatherBtn.BackgroundColor3 = Color3.fromRGB(118, 48, 178)
	kingGatherBtn.TextColor3 = Color3.fromRGB(255, 240, 182)
	kingGatherBtn.Font = Enum.Font.GothamBold
	kingGatherBtn.TextSize = 14
	kingGatherBtn.Text = "Kaynak Topla (E)"
	kingGatherBtn.Visible = false
	kingGatherBtn.Parent = screenGui
	addCorner(kingGatherBtn, 10)

	local kingAttackBtn = Instance.new("TextButton")
	kingAttackBtn.Name = "KingAttackButton"
	kingAttackBtn.Size = UDim2.new(0, 126, 0, 42)
	kingAttackBtn.Position = UDim2.new(0.5, 82, 1, -110)
	kingAttackBtn.BackgroundColor3 = Color3.fromRGB(186, 52, 52)
	kingAttackBtn.TextColor3 = Color3.fromRGB(255, 240, 220)
	kingAttackBtn.Font = Enum.Font.GothamBold
	kingAttackBtn.TextSize = 14
	kingAttackBtn.Text = "Saldır (F)"
	kingAttackBtn.Visible = false
	kingAttackBtn.Parent = screenGui
	addCorner(kingAttackBtn, 10)

	-- G6.0 / G6.3 Minimal King Ability Bar
	local kingAbilityBar = Instance.new("Frame")
	kingAbilityBar.Name = "KingAbilityBar"
	kingAbilityBar.Size = UDim2.new(0, 396, 0, 34)
	kingAbilityBar.Position = UDim2.new(0.5, -198, 1, -152)
	kingAbilityBar.BackgroundTransparency = 1
	kingAbilityBar.Visible = false
	kingAbilityBar.Parent = screenGui

	local abilitySpecs = {
		{ id = "HeavyAttack", label = "Ağır (1)", key = Enum.KeyCode.One, x = 0, color = Color3.fromRGB(196, 86, 44) },
		{ id = "Dash", label = "Atıl (2)", key = Enum.KeyCode.Two, x = 100, color = Color3.fromRGB(52, 134, 198) },
		{ id = "AreaStrike", label = "Alan (3)", key = Enum.KeyCode.Three, x = 200, color = Color3.fromRGB(154, 64, 196) },
		{ id = "Guard", label = "Siper (4)", key = Enum.KeyCode.Four, x = 300, color = Color3.fromRGB(54, 152, 98) },
	}
	local kingAbilityButtons: { [string]: TextButton } = {}

	local function doKingAbility(abilityId: string)
		local ok, res = pcall(function()
			return remotes.kingUseAbilityFunc:InvokeServer(abilityId)
		end)
		if ok and res and res.ok then
			events.feedbackEvent:Fire({ ok = true, text = "Kral yeteneği kullanıldı: " .. abilityId })
		else
			events.feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Yetenek kullanılamadı" })
		end
	end

	for _, sp in ipairs(abilitySpecs) do
		local abBtn = Instance.new("TextButton")
		abBtn.Name = "KingAbility_" .. sp.id
		abBtn.Size = UDim2.new(0, 94, 0, 32)
		abBtn.Position = UDim2.new(0, sp.x, 0, 0)
		abBtn.BackgroundColor3 = sp.color
		abBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		abBtn.Font = Enum.Font.GothamBold
		abBtn.TextSize = 11
		abBtn.Text = sp.label
		abBtn.Parent = kingAbilityBar
		addCorner(abBtn, 7)
		abBtn.Activated:Connect(function()
			doKingAbility(sp.id)
		end)
		kingAbilityButtons[sp.id] = abBtn
	end

	local function setKingModeEnabled(enabled: boolean, silent: boolean?)
		state.isKingActive = enabled
		kingBtn.Text = if state.isKingActive then "Kral: Aktif (K)" else "Kral: Kapalı (K)"
		kingBtn.BackgroundColor3 = if state.isKingActive then Color3.fromRGB(148, 68, 214) else Color3.fromRGB(98, 42, 152)
		kingGatherBtn.Visible = state.isKingActive
		kingAttackBtn.Visible = state.isKingActive
		kingAbilityBar.Visible = state.isKingActive
		events.kingModeEvent:Fire(state.isKingActive)
		if not silent then
			events.feedbackEvent:Fire({
				ok = true,
				text = if state.isKingActive
					then "Kral Kontrolü: WASD yürü, E topla, F saldır, 1-4 yetenekler"
					else "Serbest Medeniyet Kamerasına dönüldü",
			})
		end
	end

	local function toggleKingMode()
		setKingModeEnabled(not state.isKingActive, false)
	end

	local function doKingGather()
		local ok, res = pcall(function() return remotes.kingGatherFunc:InvokeServer() end)
		if ok and res and res.ok and res.gained then
			events.feedbackEvent:Fire({ ok = true, text = string.format("Kral +%d %s topladı!", res.gained.amount, res.gained.resourceType) })
		else
			events.feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Toplanamadı" })
		end
	end

	local function doKingAttack()
		local ok, res = pcall(function() return remotes.kingAttackFunc:InvokeServer() end)
		if ok and res and res.ok and res.info then
			local msg = if res.info.killed then "Yeşil Slime yenildi! (+15 Odun, +10 Taş, +15 Gıda, +5 Parça)" else "Kral Slime'a vurdu!"
			events.feedbackEvent:Fire({ ok = true, text = msg })
		else
			events.feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Saldırı başarısız" })
		end
	end

	kingBtn.Activated:Connect(toggleKingMode)
	kingGatherBtn.Activated:Connect(doKingGather)
	kingAttackBtn.Activated:Connect(doKingAttack)

	UserInputService.InputBegan:Connect(function(input, gp)
		if gp then return end
		if input.KeyCode == Enum.KeyCode.K then
			toggleKingMode()
		elseif input.KeyCode == Enum.KeyCode.E and state.isKingActive then
			doKingGather()
		elseif input.KeyCode == Enum.KeyCode.F and state.isKingActive then
			doKingAttack()
		elseif state.isKingActive then
			for _, sp in ipairs(abilitySpecs) do
				if input.KeyCode == sp.key then
					doKingAbility(sp.id)
					break
				end
			end
		end
	end)

	local function refreshKingButtonAndCooldowns()
		local st = state.currentState
		if st and st.king then
			if state.isKingActive then
				kingBtn.Text = string.format("Kral: %d/%d (K)", st.king.hp or 0, st.king.maxHp or 100)
			else
				kingBtn.Text = string.format("Kral: Kapalı (%d)", st.king.hp or 0)
			end
			if st.king.cooldowns then
				for _, sp in ipairs(abilitySpecs) do
					local b = kingAbilityButtons[sp.id]
					if b then
						local cd = tonumber(st.king.cooldowns[sp.id]) or 0
						b.Text = if cd > 0 then string.format("%s (%.0fs)", sp.label, math.ceil(cd)) else sp.label
					end
				end
			end
		end
	end

	return setKingModeEnabled, refreshKingButtonAndCooldowns
end

local function buildEncounterPanel(ctx: any, setKingModeEnabled: (boolean, boolean?) -> ())
	local screenGui = ctx.screenGui
	local topActionBar = ctx.topActionBar
	local remotes = ctx.remotes
	local events = ctx.events
	local state = ctx.state
	local addCorner = ctx.helpers.addCorner

	-- G6.3 Minimal Encounter (Dungeon & Battle Tower) toggle & panel
	local encounterToggleBtn = Instance.new("TextButton")
	encounterToggleBtn.Name = "EncounterToggleButton"
	encounterToggleBtn.LayoutOrder = 9
	encounterToggleBtn.Size = UDim2.new(0, 64, 0, 32)
	encounterToggleBtn.BackgroundColor3 = Color3.fromRGB(146, 52, 62)
	encounterToggleBtn.TextColor3 = Color3.fromRGB(255, 240, 232)
	encounterToggleBtn.Font = Enum.Font.GothamBold
	encounterToggleBtn.TextSize = 11
	encounterToggleBtn.Text = "Zindan"
	encounterToggleBtn.Parent = topActionBar
	addCorner(encounterToggleBtn, 8)

	local encounterPanel = Instance.new("Frame")
	encounterPanel.Name = "EncounterPanel"
	encounterPanel.Size = UDim2.new(0, 320, 0, 300)
	encounterPanel.Position = UDim2.new(1, -332, 0, 104)
	encounterPanel.BackgroundColor3 = Color3.fromRGB(22, 28, 38)
	encounterPanel.BackgroundTransparency = 0.08
	encounterPanel.Visible = false
	encounterPanel.Parent = screenGui
	addCorner(encounterPanel, 10)

	local encHeaderLbl = Instance.new("TextLabel")
	encHeaderLbl.Size = UDim2.new(1, -16, 0, 38)
	encHeaderLbl.Position = UDim2.new(0, 8, 0, 6)
	encHeaderLbl.BackgroundTransparency = 1
	encHeaderLbl.TextXAlignment = Enum.TextXAlignment.Left
	encHeaderLbl.TextWrapped = true
	encHeaderLbl.Font = Enum.Font.GothamBold
	encHeaderLbl.TextSize = 11
	encHeaderLbl.TextColor3 = Color3.fromRGB(255, 236, 178)
	encHeaderLbl.Text = "Seviye 1 · XP: 0/100 (+%0) · Kule Rekoru: Kat 0"
	encHeaderLbl.Parent = encounterPanel

	local startDungeonBtn = Instance.new("TextButton")
	startDungeonBtn.Name = "StartBanditHideoutButton"
	startDungeonBtn.Size = UDim2.new(1, -16, 0, 34)
	startDungeonBtn.Position = UDim2.new(0, 8, 0, 48)
	startDungeonBtn.BackgroundColor3 = Color3.fromRGB(168, 66, 52)
	startDungeonBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	startDungeonBtn.Font = Enum.Font.GothamBold
	startDungeonBtn.TextSize = 11
	startDungeonBtn.Text = "Haydut Sığınağı (Çağ 2)"
	startDungeonBtn.Parent = encounterPanel
	addCorner(startDungeonBtn, 7)

	local startTowerBtn = Instance.new("TextButton")
	startTowerBtn.Name = "StartBattleTowerButton"
	startTowerBtn.Size = UDim2.new(1, -16, 0, 34)
	startTowerBtn.Position = UDim2.new(0, 8, 0, 88)
	startTowerBtn.BackgroundColor3 = Color3.fromRGB(108, 62, 168)
	startTowerBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	startTowerBtn.Font = Enum.Font.GothamBold
	startTowerBtn.TextSize = 11
	startTowerBtn.Text = "Savaş Kulesi (Merge 1 · Çağ 2)"
	startTowerBtn.Parent = encounterPanel
	addCorner(startTowerBtn, 7)

	local encStatusLbl = Instance.new("TextLabel")
	encStatusLbl.Name = "EncounterStatusLabel"
	encStatusLbl.Size = UDim2.new(1, -16, 0, 84)
	encStatusLbl.Position = UDim2.new(0, 8, 0, 128)
	encStatusLbl.BackgroundColor3 = Color3.fromRGB(30, 36, 48)
	encStatusLbl.TextXAlignment = Enum.TextXAlignment.Left
	encStatusLbl.TextYAlignment = Enum.TextYAlignment.Top
	encStatusLbl.TextWrapped = true
	encStatusLbl.Font = Enum.Font.GothamSemibold
	encStatusLbl.TextSize = 11
	encStatusLbl.TextColor3 = Color3.fromRGB(232, 238, 248)
	encStatusLbl.Text = "Aktif karşılaşma yok."
	encStatusLbl.Parent = encounterPanel
	addCorner(encStatusLbl, 6)

	local encAdvanceBtn = Instance.new("TextButton")
	encAdvanceBtn.Name = "AdvanceEncounterStageButton"
	encAdvanceBtn.Size = UDim2.new(0.47, 0, 0, 32)
	encAdvanceBtn.Position = UDim2.new(0, 8, 0, 218)
	encAdvanceBtn.BackgroundColor3 = Color3.fromRGB(54, 152, 86)
	encAdvanceBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	encAdvanceBtn.Font = Enum.Font.GothamBold
	encAdvanceBtn.TextSize = 11
	encAdvanceBtn.Text = "Sonraki Kat"
	encAdvanceBtn.Visible = false
	encAdvanceBtn.Parent = encounterPanel
	addCorner(encAdvanceBtn, 7)

	local encLeaveBtn = Instance.new("TextButton")
	encLeaveBtn.Name = "LeaveEncounterButton"
	encLeaveBtn.Size = UDim2.new(0.47, 0, 0, 32)
	encLeaveBtn.Position = UDim2.new(0.51, 0, 0, 218)
	encLeaveBtn.BackgroundColor3 = Color3.fromRGB(162, 62, 62)
	encLeaveBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	encLeaveBtn.Font = Enum.Font.GothamBold
	encLeaveBtn.TextSize = 11
	encLeaveBtn.Text = "Güvenli Çıkış"
	encLeaveBtn.Visible = false
	encLeaveBtn.Parent = encounterPanel
	addCorner(encLeaveBtn, 7)

	local encRewardLbl = Instance.new("TextLabel")
	encRewardLbl.Name = "EncounterRewardLabel"
	encRewardLbl.Size = UDim2.new(1, -16, 0, 38)
	encRewardLbl.Position = UDim2.new(0, 8, 0, 256)
	encRewardLbl.BackgroundTransparency = 1
	encRewardLbl.TextXAlignment = Enum.TextXAlignment.Left
	encRewardLbl.TextWrapped = true
	encRewardLbl.Font = Enum.Font.Gotham
	encRewardLbl.TextSize = 10
	encRewardLbl.TextColor3 = Color3.fromRGB(178, 224, 186)
	encRewardLbl.Text = ""
	encRewardLbl.Parent = encounterPanel

	encounterToggleBtn.Activated:Connect(function()
		encounterPanel.Visible = not encounterPanel.Visible
		if encounterPanel.Visible then
			pcall(function() remotes.requestEncounterStateFunc:InvokeServer() end)
		end
	end)

	startDungeonBtn.Activated:Connect(function()
		local ok, res = pcall(function() return remotes.startEncounterFunc:InvokeServer("BanditHideout") end)
		if ok and res and res.ok then
			setKingModeEnabled(true, true)
			events.feedbackEvent:Fire({ ok = true, text = "Haydut Sığınağı başlatıldı!" })
		else
			events.feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Zindan başlatılamadı" })
		end
	end)

	startTowerBtn.Activated:Connect(function()
		local ok, res = pcall(function() return remotes.startEncounterFunc:InvokeServer("BattleTower") end)
		if ok and res and res.ok then
			setKingModeEnabled(true, true)
			events.feedbackEvent:Fire({ ok = true, text = "Savaş Kulesi başlatıldı!" })
		else
			events.feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Savaş Kulesi başlatılamadı" })
		end
	end)

	encAdvanceBtn.Activated:Connect(function()
		local ok, res = pcall(function() return remotes.advanceEncounterStageFunc:InvokeServer() end)
		if ok and res and res.ok then
			events.feedbackEvent:Fire({ ok = true, text = "Sonraki kata geçildi!" })
		else
			events.feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Sonraki kata geçilemedi" })
		end
	end)

	encLeaveBtn.Activated:Connect(function()
		local ok, res = pcall(function() return remotes.leaveEncounterFunc:InvokeServer() end)
		if ok and res and res.ok then
			events.feedbackEvent:Fire({ ok = true, text = "Güvenle köye dönüldü." })
		else
			events.feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Çıkış yapılamadı" })
		end
	end)

	local function refreshEncounterPanel()
		local st = state.currentState
		if not st or not (st.progression or st.king or st.encounter) then
			return
		end
		local pr = st.progression or {}
		local lv = pr.playerLevel or 1
		local xp = pr.playerXP or 0
		local nextXp = pr.nextLevelXP or 0
		local bonusPct = pr.levelBonusPct or 0
		local hiFloor = pr.highestTowerFloor or 0
		encHeaderLbl.Text = string.format(
			"Lv.%d · XP: %d/%s (+%%%.1f Kral) · Kule Rekoru: Kat %d",
			lv, xp, if nextXp > 0 then tostring(nextXp) else "MAKS", bonusPct, hiFloor
		)
		local enc = st.encounter
		if enc then
			local av = enc.available or {}
			local bh = av.BanditHideout
			if bh then
				local cdStr = if (bh.cooldownRemaining or 0) > 0 then (" · " .. tostring(bh.cooldownRemaining) .. "s") else ""
				startDungeonBtn.Text = if bh.eligible
					then "Haydut Sığınağı Başlat (Çağ 2)"
					else string.format("Haydut Sığınağı: %s%s", bh.reason or "Kapalı", cdStr)
			end
			local bt = av.BattleTower
			if bt then
				local cdStr = if (bt.cooldownRemaining or 0) > 0 then (" · " .. tostring(bt.cooldownRemaining) .. "s") else ""
				startTowerBtn.Text = if bt.eligible
					then "Savaş Kulesi Başlat (Merge 1 · Çağ 2)"
					else string.format("Savaş Kulesi: %s%s", bt.reason or "Kapalı", cdStr)
			end
			local act = enc.active
			if act then
				local bossStr = ""
				if act.boss then
					local enrTag = if act.boss.enraged then " [ÖFKELİ]" else ""
					local tgTag = if act.boss.telegraphActive then " · ALAN UYARISI!" else ""
					bossStr = string.format("\nBOSS %s%s: %d/%d%s", act.boss.name, enrTag, act.boss.hp, act.boss.maxHp, tgTag)
				end
				encStatusLbl.Text = string.format(
					"%s · %s (%d/%d)\nDurum: %s · Kalan Düşman: %d%s",
					act.displayName or act.encounterId,
					act.stageName or "",
					act.stageIndex or 1,
					act.totalStages or 1,
					act.state or "Active",
					act.aliveEnemies or 0,
					bossStr
				)
				encAdvanceBtn.Visible = act.canAdvanceStage == true
				encLeaveBtn.Visible = true
			else
				encStatusLbl.Text = string.format(
					"Aktif karşılaşma yok.\nArena Slot: %d/%d",
					enc.occupiedSlots or 0,
					enc.maxSlots or 4
				)
				encAdvanceBtn.Visible = false
				encLeaveBtn.Visible = false
			end
			local rew = (act and act.lastReward) or (enc.lastOutcome and enc.lastOutcome.reward)
			if rew then
				local eqTxt = if rew.equipmentLoot then (" · Ekipman: " .. tostring(rew.equipmentLoot.name)) else ""
				encRewardLbl.Text = string.format(
					"Son Ödül: +%dO +%dT +%dG +%dA · +%d Parça · +%d XP%s",
					rew.Wood or 0, rew.Stone or 0, rew.Food or 0, rew.Gold or 0, rew.Shards or 0, rew.XP or 0, eqTxt
				)
			end
		end
	end

	return refreshEncounterPanel
end

local function buildTradeProdPanel(ctx: any)
	local screenGui = ctx.screenGui
	local topActionBar = ctx.topActionBar
	local remotes = ctx.remotes
	local events = ctx.events
	local state = ctx.state
	local addCorner = ctx.helpers.addCorner
	local HttpService = ctx.services.HttpService

	-- G7.3 Minimal Trade Center (Market), Iron Age Buildings & Production Panel
	local tradeProdToggleBtn = Instance.new("TextButton")
	tradeProdToggleBtn.Name = "TradeProdToggleButton"
	tradeProdToggleBtn.LayoutOrder = 10
	tradeProdToggleBtn.Size = UDim2.new(0, 68, 0, 32)
	tradeProdToggleBtn.BackgroundColor3 = Color3.fromRGB(168, 122, 42)
	tradeProdToggleBtn.TextColor3 = Color3.fromRGB(255, 248, 224)
	tradeProdToggleBtn.Font = Enum.Font.GothamBold
	tradeProdToggleBtn.TextSize = 11
	tradeProdToggleBtn.Text = "Ticaret"
	tradeProdToggleBtn.Parent = topActionBar
	addCorner(tradeProdToggleBtn, 8)

	local tradeProdPanel = Instance.new("Frame")
	tradeProdPanel.Name = "TradeProdPanel"
	tradeProdPanel.Size = UDim2.new(0, 340, 0, 410)
	tradeProdPanel.Position = UDim2.new(1, -352, 0, 104)
	tradeProdPanel.BackgroundColor3 = Color3.fromRGB(22, 28, 38)
	tradeProdPanel.BackgroundTransparency = 0.08
	tradeProdPanel.Visible = false
	tradeProdPanel.Parent = screenGui
	addCorner(tradeProdPanel, 10)

	local tpHeader = Instance.new("TextLabel")
	tpHeader.Size = UDim2.new(1, -16, 0, 22)
	tpHeader.Position = UDim2.new(0, 8, 0, 6)
	tpHeader.BackgroundTransparency = 1
	tpHeader.TextXAlignment = Enum.TextXAlignment.Left
	tpHeader.Font = Enum.Font.GothamBold
	tpHeader.TextSize = 12
	tpHeader.TextColor3 = Color3.fromRGB(255, 232, 168)
	tpHeader.Text = "Ticaret Merkezi · Demir Çağı & Üretim"
	tpHeader.Parent = tradeProdPanel

	local buildMarketBtn = Instance.new("TextButton")
	buildMarketBtn.Name = "BuildMarketButton"
	buildMarketBtn.Size = UDim2.new(0.47, 0, 0, 26)
	buildMarketBtn.Position = UDim2.new(0, 8, 0, 32)
	buildMarketBtn.BackgroundColor3 = Color3.fromRGB(178, 132, 42)
	buildMarketBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	buildMarketBtn.Font = Enum.Font.GothamBold
	buildMarketBtn.TextSize = 10
	buildMarketBtn.Text = "Market (100O,60T · Ç2)"
	buildMarketBtn.Parent = tradeProdPanel
	addCorner(buildMarketBtn, 6)
	buildMarketBtn.Activated:Connect(function()
		events.buildModeEvent:Fire("Market")
		events.feedbackEvent:Fire({ ok = true, text = "Köyde 2×2 boş alana Ticaret Merkezi yerleştirmek için tıkla (Çağ 2)" })
	end)

	local buildSmelterBtn = Instance.new("TextButton")
	buildSmelterBtn.Name = "BuildIronSmelterButton"
	buildSmelterBtn.Size = UDim2.new(0.47, 0, 0, 26)
	buildSmelterBtn.Position = UDim2.new(0.51, 0, 0, 32)
	buildSmelterBtn.BackgroundColor3 = Color3.fromRGB(142, 82, 54)
	buildSmelterBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	buildSmelterBtn.Font = Enum.Font.GothamBold
	buildSmelterBtn.TextSize = 10
	buildSmelterBtn.Text = "Eritme Tesisi (Ç3)"
	buildSmelterBtn.Parent = tradeProdPanel
	addCorner(buildSmelterBtn, 6)
	buildSmelterBtn.Activated:Connect(function()
		events.buildModeEvent:Fire("IronSmelter")
		events.feedbackEvent:Fire({ ok = true, text = "Köyde 2×2 alana Demir Eritme Tesisi yerleştirmek için tıkla (Çağ 3)" })
	end)

	local buildIronCampBtn = Instance.new("TextButton")
	buildIronCampBtn.Name = "BuildIronMiningCampButton"
	buildIronCampBtn.Size = UDim2.new(1, -16, 0, 24)
	buildIronCampBtn.Position = UDim2.new(0, 8, 0, 62)
	buildIronCampBtn.BackgroundColor3 = Color3.fromRGB(118, 76, 58)
	buildIronCampBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	buildIronCampBtn.Font = Enum.Font.GothamBold
	buildIronCampBtn.TextSize = 10
	buildIronCampBtn.Text = "Demir Madeni Kampı (100O,80T,40A · Demir Madeni · Ç3)"
	buildIronCampBtn.Parent = tradeProdPanel
	addCorner(buildIronCampBtn, 6)
	buildIronCampBtn.Activated:Connect(function()
		events.buildModeEvent:Fire({ defId = "IronMiningCamp" })
		events.feedbackEvent:Fire({ ok = true, text = "Demir Madeni bölgesine Demir Madeni Kampı yerleştirmek için tıkla (Çağ 3)" })
	end)

	local tradeRowsContainer = Instance.new("Frame")
	tradeRowsContainer.Size = UDim2.new(1, -16, 0, 140)
	tradeRowsContainer.Position = UDim2.new(0, 8, 0, 92)
	tradeRowsContainer.BackgroundTransparency = 1
	tradeRowsContainer.Parent = tradeProdPanel

	for i, tr in ipairs(TRADE_UI_ORDER) do
		local y = (i - 1) * 28
		local rl = Instance.new("TextLabel")
		rl.Size = UDim2.new(0, 118, 0, 24)
		rl.Position = UDim2.new(0, 0, 0, y)
		rl.BackgroundTransparency = 1
		rl.TextXAlignment = Enum.TextXAlignment.Left
		rl.Font = Enum.Font.GothamSemibold
		rl.TextSize = 11
		rl.TextColor3 = Color3.fromRGB(232, 238, 248)
		rl.Text = string.format("%s (10x)", tr.label)
		rl.Parent = tradeRowsContainer

		local sellBtn = Instance.new("TextButton")
		sellBtn.Name = "TradeSell_" .. tr.id
		sellBtn.Size = UDim2.new(0, 98, 0, 24)
		sellBtn.Position = UDim2.new(0, 120, 0, y)
		sellBtn.BackgroundColor3 = Color3.fromRGB(54, 142, 82)
		sellBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		sellBtn.Font = Enum.Font.GothamBold
		sellBtn.TextSize = 10
		sellBtn.Text = string.format("Sat (+%dA)", tr.sell)
		sellBtn.Parent = tradeRowsContainer
		addCorner(sellBtn, 5)
		sellBtn.Activated:Connect(function()
			local reqId = HttpService:GenerateGUID(false)
			local st = state.currentState
			local cid = st and st.worldSession and st.worldSession.civilizationRunId or nil
			local ok, res = pcall(function() return remotes.executeTradeFunc:InvokeServer("Sell", tr.id, 1, reqId, cid) end)
			events.feedbackEvent:Fire({ ok = ok and res and res.ok, text = (ok and res and res.ok and string.format("10 %s satıldı (+%d Altın)", tr.label, tr.sell)) or (res and res.reason) or "Satış başarısız" })
		end)

		local buyBtn = Instance.new("TextButton")
		buyBtn.Name = "TradeBuy_" .. tr.id
		buyBtn.Size = UDim2.new(0, 98, 0, 24)
		buyBtn.Position = UDim2.new(0, 222, 0, y)
		buyBtn.BackgroundColor3 = Color3.fromRGB(64, 108, 178)
		buyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		buyBtn.Font = Enum.Font.GothamBold
		buyBtn.TextSize = 10
		buyBtn.Text = string.format("Al (-%dA)", tr.buy)
		buyBtn.Parent = tradeRowsContainer
		addCorner(buyBtn, 5)
		buyBtn.Activated:Connect(function()
			local reqId = HttpService:GenerateGUID(false)
			local st = state.currentState
			local cid = st and st.worldSession and st.worldSession.civilizationRunId or nil
			local ok, res = pcall(function() return remotes.executeTradeFunc:InvokeServer("Buy", tr.id, 1, reqId, cid) end)
			events.feedbackEvent:Fire({ ok = ok and res and res.ok, text = (ok and res and res.ok and string.format("10 %s alındı (-%d Altın)", tr.label, tr.buy)) or (res and res.reason) or "Alım başarısız" })
		end)
	end

	local prodStatusLbl = Instance.new("TextLabel")
	prodStatusLbl.Name = "ProductionStatusLabel"
	prodStatusLbl.Size = UDim2.new(1, -16, 0, 88)
	prodStatusLbl.Position = UDim2.new(0, 8, 0, 238)
	prodStatusLbl.BackgroundColor3 = Color3.fromRGB(30, 36, 48)
	prodStatusLbl.TextXAlignment = Enum.TextXAlignment.Left
	prodStatusLbl.TextYAlignment = Enum.TextYAlignment.Top
	prodStatusLbl.TextWrapped = true
	prodStatusLbl.Font = Enum.Font.Gotham
	prodStatusLbl.TextSize = 10
	prodStatusLbl.TextColor3 = Color3.fromRGB(232, 238, 248)
	prodStatusLbl.Text = "Demir Eritme Tesisi yok (Çağ 3).\nTarif: 3 Demir Cevheri + 2 Odun → 1 Demir (10 sn)"
	prodStatusLbl.Parent = tradeProdPanel
	addCorner(prodStatusLbl, 6)

	local prodStartBtn = Instance.new("TextButton")
	prodStartBtn.Name = "ProductionStartButton"
	prodStartBtn.Size = UDim2.new(0.47, 0, 0, 28)
	prodStartBtn.Position = UDim2.new(0, 8, 0, 332)
	prodStartBtn.BackgroundColor3 = Color3.fromRGB(54, 148, 86)
	prodStartBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	prodStartBtn.Font = Enum.Font.GothamBold
	prodStartBtn.TextSize = 10
	prodStartBtn.Text = "Üretimi Başlat / Devam"
	prodStartBtn.Parent = tradeProdPanel
	addCorner(prodStartBtn, 6)

	local prodPauseBtn = Instance.new("TextButton")
	prodPauseBtn.Name = "ProductionPauseButton"
	prodPauseBtn.Size = UDim2.new(0.47, 0, 0, 28)
	prodPauseBtn.Position = UDim2.new(0.51, 0, 0, 332)
	prodPauseBtn.BackgroundColor3 = Color3.fromRGB(168, 92, 54)
	prodPauseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	prodPauseBtn.Font = Enum.Font.GothamBold
	prodPauseBtn.TextSize = 10
	prodPauseBtn.Text = "Üretimi Duraklat"
	prodPauseBtn.Parent = tradeProdPanel
	addCorner(prodPauseBtn, 6)

	local nextAgeInfoLbl = Instance.new("TextLabel")
	nextAgeInfoLbl.Name = "NextAgeInfoLabel"
	nextAgeInfoLbl.Size = UDim2.new(1, -16, 0, 40)
	nextAgeInfoLbl.Position = UDim2.new(0, 8, 0, 366)
	nextAgeInfoLbl.BackgroundTransparency = 1
	nextAgeInfoLbl.TextXAlignment = Enum.TextXAlignment.Left
	nextAgeInfoLbl.TextWrapped = true
	nextAgeInfoLbl.Font = Enum.Font.Gotham
	nextAgeInfoLbl.TextSize = 10
	nextAgeInfoLbl.TextColor3 = Color3.fromRGB(255, 224, 152)
	nextAgeInfoLbl.Text = ""
	nextAgeInfoLbl.Parent = tradeProdPanel

	prodStartBtn.Activated:Connect(function()
		local pr = state.currentState and state.currentState.production
		local firstB = pr and pr.buildings and pr.buildings[1]
		if not firstB then
			events.feedbackEvent:Fire({ ok = false, text = "Önce Demir Eritme Tesisi inşa et" })
			return
		end
		local fn = if firstB.state == "Paused" then remotes.resumeProductionJobFunc else remotes.startProductionJobFunc
		local ok, res = pcall(function() return fn:InvokeServer(firstB.buildingId, "SmeltIron") end)
		events.feedbackEvent:Fire({ ok = ok and res and res.ok, text = (ok and res and res.ok and "Demir üretimi aktif!") or (res and res.reason) or "Üretim başlatılamadı" })
	end)

	prodPauseBtn.Activated:Connect(function()
		local pr = state.currentState and state.currentState.production
		local firstB = pr and pr.buildings and pr.buildings[1]
		if not firstB then
			events.feedbackEvent:Fire({ ok = false, text = "Aktif tesis yok" })
			return
		end
		local ok, res = pcall(function() return remotes.pauseProductionJobFunc:InvokeServer(firstB.buildingId) end)
		events.feedbackEvent:Fire({ ok = ok and res and res.ok, text = (ok and res and res.ok and "Üretim duraklatıldı") or (res and res.reason) or "Duraklatılamadı" })
	end)

	tradeProdToggleBtn.Activated:Connect(function()
		tradeProdPanel.Visible = not tradeProdPanel.Visible
	end)

	local function refreshTradeProdPanel()
		local st = state.currentState
		if not st or not (st.production or st.nextAge or st.buildingCounts) then
			return
		end
		local bc = st.buildingCounts or {}
		buildMarketBtn.Text = string.format("Market %d/%d (100O,60T · Ç2)", bc.Market or 0, bc.MarketCap or 1)
		buildSmelterBtn.Text = string.format("Eritme %d/%d (120O,100T,50A · Ç3)", bc.IronSmelter or 0, bc.IronSmelterCap or 2)
		local pr = st.production
		if pr and pr.buildings and #pr.buildings > 0 then
			local lines = { string.format("Eritme Tesisleri (%d/%d · +%%%d Hız):", pr.smelterCount or 0, pr.smelterCap or 2, pr.smeltingSpeedBonusPct or 0) }
			for idx, b in ipairs(pr.buildings) do
				table.insert(lines, string.format("#%d %s · %s (%.1f/%.1fs · 3DC+2O→1D · Tamam:%d)", idx, b.recipeName, b.state, b.remainingDuration or 0, b.totalDuration or 10, b.completedCount or 0))
			end
			prodStatusLbl.Text = table.concat(lines, "\n")
		else
			prodStatusLbl.Text = "Demir Eritme Tesisi yok (Çağ 3).\nTarif: 3 Demir Cevheri + 2 Odun → 1 Demir (10 sn)"
		end
		local na = st.nextAge
		if na and not na.maxAgeReached and na.nextAge then
			nextAgeInfoLbl.Text = string.format("Sonraki Çağ %d (%s): %s", na.nextAge, na.nextAgeName or "", if na.allMet then "Gereksinimler tamam!" else tostring(na.firstMissing or "Eksik"))
		elseif na and na.maxAgeReached then
			nextAgeInfoLbl.Text = "Mevcut maksimum çağdasın (Çağ 3 · Çağ 4 henüz kapalı)."
		end
	end

	return refreshTradeProdPanel
end

function KingEncounterTradePanels.Mount(ctx: any)
	local setKingModeEnabled, refreshKingButtonAndCooldowns = buildKingControls(ctx)
	local refreshEncounterPanel = buildEncounterPanel(ctx, setKingModeEnabled)
	local refreshTradeProdPanel = buildTradeProdPanel(ctx)

	return {
		refreshKingButtonAndCooldowns = refreshKingButtonAndCooldowns,
		refreshEncounterPanel = refreshEncounterPanel,
		refreshTradeProdPanel = refreshTradeProdPanel,
	}
end

return KingEncounterTradePanels
