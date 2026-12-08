-- StarterPlayer/StarterPlayerScripts/SharedWorldUI.luau
-- G8 Minimal functional client interface for Social Comparison, Duel Invites, Territories (G8.1), Duels (G8.2) & World Boss (G8.3)
-- No final visual design / mobile layout / VFX; strictly functional Remote wiring

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SharedWorldUI = {}

local function addCorner(inst: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = inst
end

function SharedWorldUI.Mount(opts: {
	screenGui: ScreenGui,
	topActionBar: Frame,
	focusEvent: BindableEvent,
	feedbackEvent: BindableEvent,
	onStateReceived: (any) -> (),
})
	local localPlayer = Players.LocalPlayer
	local Remotes = ReplicatedStorage:WaitForChild("Remotes")
	local requestSocialSummaryFunc = Remotes:WaitForChild("RequestSocialSummary") :: RemoteFunction
	local sendDuelInviteFunc = Remotes:WaitForChild("SendDuelInvite") :: RemoteFunction
	local respondDuelInviteFunc = Remotes:WaitForChild("RespondDuelInvite") :: RemoteFunction
	local sendSoldiersToTerritoryFunc = Remotes:WaitForChild("SendSoldiersToTerritory") :: RemoteFunction
	local assignTerritoryGuardFunc = Remotes:WaitForChild("AssignTerritoryGuard") :: RemoteFunction
	local recallTerritoryGuardsFunc = Remotes:WaitForChild("RecallTerritoryGuards") :: RemoteFunction
	local selectDuelArmyFunc = Remotes:WaitForChild("SelectDuelArmy") :: RemoteFunction
	local forfeitDuelFunc = Remotes:WaitForChild("ForfeitDuel") :: RemoteFunction
	local sendSoldiersToWorldBossFunc = Remotes:WaitForChild("SendSoldiersToWorldBoss") :: RemoteFunction

	local toggleBtn = Instance.new("TextButton")
	toggleBtn.Name = "SharedWorldToggleButton"
	toggleBtn.LayoutOrder = 11
	toggleBtn.Size = UDim2.new(0, 70, 0, 32)
	toggleBtn.BackgroundColor3 = Color3.fromRGB(58, 92, 138)
	toggleBtn.TextColor3 = Color3.fromRGB(240, 246, 255)
	toggleBtn.Font = Enum.Font.GothamBold
	toggleBtn.TextSize = 11
	toggleBtn.Text = "Sosyal/G8"
	toggleBtn.Parent = opts.topActionBar
	addCorner(toggleBtn, 8)

	local panel = Instance.new("Frame")
	panel.Name = "SharedWorldPanel"
	panel.Size = UDim2.new(0, 380, 0, 440)
	panel.Position = UDim2.new(1, -392, 0, 104)
	panel.BackgroundColor3 = Color3.fromRGB(20, 26, 36)
	panel.BackgroundTransparency = 0.08
	panel.Visible = false
	panel.Parent = opts.screenGui
	addCorner(panel, 10)

	local header = Instance.new("TextLabel")
	header.Name = "Header"
	header.Size = UDim2.new(1, -16, 0, 24)
	header.Position = UDim2.new(0, 8, 0, 6)
	header.BackgroundTransparency = 1
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.Font = Enum.Font.GothamBold
	header.TextSize = 13
	header.TextColor3 = Color3.fromRGB(238, 244, 255)
	header.Text = "G8 · Sosyal, Bölge, Düello & Dünya Bossu"
	header.Parent = panel

	local tabBar = Instance.new("Frame")
	tabBar.Name = "TabBar"
	tabBar.Size = UDim2.new(1, -16, 0, 26)
	tabBar.Position = UDim2.new(0, 8, 0, 34)
	tabBar.BackgroundTransparency = 1
	tabBar.Parent = panel
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 4)
	tabLayout.Parent = tabBar

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "ContentScroll"
	scroll.Size = UDim2.new(1, -16, 1, -72)
	scroll.Position = UDim2.new(0, 8, 0, 64)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 5
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = panel
	local scrollLayout = Instance.new("UIListLayout")
	scrollLayout.Padding = UDim.new(0, 6)
	scrollLayout.Parent = scroll

	local activeTab = "Social"
	local activeSortCategory = "mergeCount"
	local selectedInviteMode = "ArmyDuel" -- "ArmyDuel" | "CollectionArena" (G9.4-D)
	local draftArenaRunId: string? = nil
	local draftArenaTeam: { string } = {}
	local lastState: any = {}

	local function modeDisplayLabel(mode: string?): string
		if mode == "CollectionArena" then
			return "RNG Arena"
		end
		return "Ordu Düellosu"
	end

	local tabDefs = {
		{ id = "Social", label = "Sosyal" },
		{ id = "Territories", label = "Bölgeler" },
		{ id = "Duel", label = "Düello" },
		{ id = "WorldBoss", label = "Boss" },
	}
	local tabButtons: { [string]: TextButton } = {}
	local extraTabRenderers: { [string]: (ScrollingFrame, any) -> () } = {}

	local function clearScroll()
		for _, child in ipairs(scroll:GetChildren()) do
			if not child:IsA("UIListLayout") then
				child:Destroy()
			end
		end
	end

	local function addInfoText(text: string, height: number?): TextLabel
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -6, 0, height or 32)
		lbl.BackgroundColor3 = Color3.fromRGB(30, 38, 52)
		lbl.TextColor3 = Color3.fromRGB(228, 236, 248)
		lbl.Font = Enum.Font.Gotham
		lbl.TextSize = 11
		lbl.TextWrapped = true
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.Text = " " .. text
		lbl.Parent = scroll
		addCorner(lbl, 6)
		return lbl
	end

	local function addActionButton(parent: Instance, text: string, size: UDim2, pos: UDim2?, color: Color3, onClick: () -> ()): TextButton
		local btn = Instance.new("TextButton")
		btn.Size = size
		if pos then
			btn.Position = pos
		end
		btn.BackgroundColor3 = color
		btn.TextColor3 = Color3.fromRGB(255, 255, 255)
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 10
		btn.Text = text
		btn.Parent = parent
		addCorner(btn, 6)
		btn.Activated:Connect(onClick)
		return btn
	end

	local renderCurrentTab: () -> ()

	local function renderSocialTab(st: any)
		local soc = st.social
		if not soc then
			addInfoText("Sosyal özet yükleniyor...")
			return
		end

		local ds = soc.duelStats or { wins = 0, losses = 0, draws = 0 }
		local as = soc.arenaStats or { arenaWins = 0, arenaLosses = 0, arenaDraws = 0, arenaMatchesPlayed = 0 }
		addInfoText(string.format(
			"Düello: %dG/%dM/%dB · RNG Arena: %dG/%dM/%dB (%d maç · Davet: %dsn)",
			ds.wins or 0, ds.losses or 0, ds.draws or 0,
			as.arenaWins or 0, as.arenaLosses or 0, as.arenaDraws or 0, as.arenaMatchesPlayed or 0,
			soc.inviteTimeoutSec or 30
		), 32)

		-- G9.4-D Invite game mode selector (ArmyDuel vs CollectionArena)
		local modeRow = Instance.new("Frame")
		modeRow.Size = UDim2.new(1, -6, 0, 24)
		modeRow.BackgroundTransparency = 1
		modeRow.Parent = scroll
		local ml = Instance.new("UIListLayout")
		ml.FillDirection = Enum.FillDirection.Horizontal
		ml.Padding = UDim.new(0, 4)
		ml.Parent = modeRow
		for _, md in ipairs({
			{ id = "ArmyDuel", lbl = "Mod: Ordu Düellosu" },
			{ id = "CollectionArena", lbl = "Mod: RNG Arena (100p)" },
		}) do
			addActionButton(
				modeRow,
				md.lbl,
				UDim2.new(0, 174, 0, 22),
				nil,
				if selectedInviteMode == md.id then Color3.fromRGB(148, 78, 198) else Color3.fromRGB(44, 54, 72),
				function()
					selectedInviteMode = md.id
					renderCurrentTab()
				end
			)
		end

		-- Sort category selector row (separate categories, NO arbitrary PowerScore)
		local sortRow = Instance.new("Frame")
		sortRow.Size = UDim2.new(1, -6, 0, 26)
		sortRow.BackgroundTransparency = 1
		sortRow.Parent = scroll
		local sl = Instance.new("UIListLayout")
		sl.FillDirection = Enum.FillDirection.Horizontal
		sl.Padding = UDim.new(0, 4)
		sl.Parent = sortRow
		local sortCats = {
			{ id = "mergeCount", lbl = "Merge" },
			{ id = "age", lbl = "Çağ" },
			{ id = "collectionRate", lbl = "Kol%" },
			{ id = "passiveGoldPerMin", lbl = "Altın" },
			{ id = "duelWins", lbl = "Düello" },
			{ id = "arenaWins", lbl = "Arena" },
		}
		for _, sc in ipairs(sortCats) do
			addActionButton(
				sortRow,
				sc.lbl,
				UDim2.new(0, 56, 0, 24),
				nil,
				if activeSortCategory == sc.id then Color3.fromRGB(66, 134, 218) else Color3.fromRGB(44, 54, 72),
				function()
					activeSortCategory = sc.id
					task.spawn(function()
						local ok, res = pcall(function()
							return requestSocialSummaryFunc:InvokeServer(activeSortCategory)
						end)
						if ok and res and res.ok and res.social then
							lastState.social = res.social
							renderCurrentTab()
						end
					end)
				end
			)
		end

		-- Incoming invites
		for _, inv in ipairs(soc.incomingInvites or {}) do
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -6, 0, 42)
			row.BackgroundColor3 = Color3.fromRGB(42, 54, 76)
			row.Parent = scroll
			addCorner(row, 6)

			local txt = Instance.new("TextLabel")
			txt.Size = UDim2.new(1, -132, 1, 0)
			txt.Position = UDim2.new(0, 6, 0, 0)
			txt.BackgroundTransparency = 1
			txt.TextXAlignment = Enum.TextXAlignment.Left
			txt.TextWrapped = true
			txt.Font = Enum.Font.GothamBold
			txt.TextSize = 11
			txt.TextColor3 = Color3.fromRGB(255, 244, 200)
			txt.Text = string.format("Gelen [%s] Daveti: %s (%dsn)", modeDisplayLabel(inv.gameMode), tostring(inv.senderName), inv.remainingSec or 0)
			txt.Parent = row

			addActionButton(row, "Kabul", UDim2.new(0, 56, 0, 26), UDim2.new(1, -124, 0.5, -13), Color3.fromRGB(46, 152, 86), function()
				local ok, res = pcall(function()
					return respondDuelInviteFunc:InvokeServer("Accept", inv.inviteId)
				end)
				if ok and res then
					if res.state then opts.onStateReceived(res.state) end
					opts.feedbackEvent:Fire({ ok = res.ok, text = if res.ok then "Düello daveti kabul edildi" else tostring(res.reason or "Hata") })
				end
			end)
			addActionButton(row, "Reddet", UDim2.new(0, 56, 0, 26), UDim2.new(1, -62, 0.5, -13), Color3.fromRGB(168, 56, 56), function()
				local ok, res = pcall(function()
					return respondDuelInviteFunc:InvokeServer("Decline", inv.inviteId)
				end)
				if ok and res then
					if res.state then opts.onStateReceived(res.state) end
					opts.feedbackEvent:Fire({ ok = res.ok, text = if res.ok then "Davet reddedildi" else tostring(res.reason or "Hata") })
				end
			end)
		end

		-- Outgoing invites
		for _, inv in ipairs(soc.outgoingInvites or {}) do
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -6, 0, 34)
			row.BackgroundColor3 = Color3.fromRGB(36, 44, 60)
			row.Parent = scroll
			addCorner(row, 6)

			local txt = Instance.new("TextLabel")
			txt.Size = UDim2.new(1, -76, 1, 0)
			txt.Position = UDim2.new(0, 6, 0, 0)
			txt.BackgroundTransparency = 1
			txt.TextXAlignment = Enum.TextXAlignment.Left
			txt.Font = Enum.Font.Gotham
			txt.TextSize = 11
			txt.TextColor3 = Color3.fromRGB(210, 224, 244)
			txt.Text = string.format("Gönderilen [%s]: %s (%dsn)", modeDisplayLabel(inv.gameMode), tostring(inv.targetName), inv.remainingSec or 0)
			txt.Parent = row

			addActionButton(row, "İptal", UDim2.new(0, 62, 0, 24), UDim2.new(1, -68, 0.5, -12), Color3.fromRGB(132, 72, 54), function()
				local ok, res = pcall(function()
					return respondDuelInviteFunc:InvokeServer("Cancel", inv.inviteId)
				end)
				if ok and res and res.state then
					opts.onStateReceived(res.state)
				end
			end)
		end

		-- Active players comparison list
		for idx, p in ipairs(soc.players or {}) do
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -6, 0, 56)
			row.BackgroundColor3 = Color3.fromRGB(28, 36, 48)
			row.Parent = scroll
			addCorner(row, 6)

			local txt = Instance.new("TextLabel")
			txt.Size = UDim2.new(1, -80, 1, -4)
			txt.Position = UDim2.new(0, 6, 0, 2)
			txt.BackgroundTransparency = 1
			txt.TextXAlignment = Enum.TextXAlignment.Left
			txt.TextWrapped = true
			txt.Font = Enum.Font.Gotham
			txt.TextSize = 10
			txt.TextColor3 = Color3.fromRGB(232, 240, 250)
			txt.Text = string.format(
				"#%d %s · M%d · Ç%d · Sv.%d · Kol:%%%.1f (%d/%d)\nBina:%d · Asker:%d · Altın:%.1f/dk · Düello:%dG · Arena:%dG",
				idx,
				tostring(p.displayName),
				p.mergeCount or 0,
				p.age or 1,
				p.playerLevel or 1,
				p.collectionRate or 0,
				p.collectionOwned or 0,
				p.collectionTotal or 0,
				p.buildingCount or 0,
				p.soldierCount or 0,
				p.passiveGoldPerMin or 0,
				p.duelWins or 0,
				p.arenaWins or 0
			)
			txt.Parent = row

			if p.userId ~= localPlayer.UserId then
				addActionButton(row, if selectedInviteMode == "CollectionArena" then "Arena" else "Düello", UDim2.new(0, 68, 0, 24), UDim2.new(1, -74, 0, 6), if selectedInviteMode == "CollectionArena" then Color3.fromRGB(132, 68, 194) else Color3.fromRGB(168, 72, 62), function()
					local ok, res = pcall(function()
						return sendDuelInviteFunc:InvokeServer(p.userId, selectedInviteMode)
					end)
					if ok and res then
						if res.state then opts.onStateReceived(res.state) end
						opts.feedbackEvent:Fire({ ok = res.ok, text = if res.ok then (modeDisplayLabel(selectedInviteMode) .. " daveti gönderildi") else tostring(res.reason or "Gönderilemedi") })
					end
				end)
			end
			if p.origin then
				addActionButton(row, "Ziyaret", UDim2.new(0, 68, 0, 20), UDim2.new(1, -74, 0, 32), Color3.fromRGB(52, 118, 198), function()
					opts.focusEvent:Fire(p.origin)
				end)
			end
		end
	end

	local function renderTerritoriesTab(st: any)
		local terr = st.territories
		if not terr then
			addInfoText("Bölge verisi yükleniyor...")
			return
		end
		local ab = terr.activeBonuses or {}
		addInfoText(string.format(
			"Kontrol Edilen Bölge: %d/%d · Aktif Bonuslar: Odun+%%%d · Maden+%%%d · Altın+%%%d · Asker+%%%d",
			terr.controlledCount or 0,
			terr.maxPerPlayer or 2,
			math.round((ab.woodGatherSpeed or 0) * 100),
			math.round((ab.miningGatherSpeed or 0) * 100),
			math.round((ab.passiveGoldBonus or 0) * 100),
			math.round((ab.soldierDamageBonus or 0) * 100)
		), 36)

		for _, t in ipairs(terr.territories or {}) do
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -6, 0, 74)
			row.BackgroundColor3 = if t.isOwnedByMe then Color3.fromRGB(32, 54, 42) else Color3.fromRGB(28, 36, 48)
			row.Parent = scroll
			addCorner(row, 6)

			local ownerTxt = if t.ownerName then ("Sahip: " .. tostring(t.ownerName)) else "Tarafsız"
			local extraTxt = if t.captureState == "Capturing"
				then string.format(" (%.0f/%.0fsn)", t.captureProgress or 0, t.captureDuration or 20)
				elseif t.abandonmentRemaining then string.format(" (Terk: %dsn)", t.abandonmentRemaining)
				elseif (t.alivePvEGuards or 0) > 0 then string.format(" (PvE Muhafız: %d)", t.alivePvEGuards)
				else ""
			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(1, -12, 0, 38)
			lbl.Position = UDim2.new(0, 6, 0, 2)
			lbl.BackgroundTransparency = 1
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.TextWrapped = true
			lbl.Font = Enum.Font.GothamSemibold
			lbl.TextSize = 10
			lbl.TextColor3 = Color3.fromRGB(232, 242, 252)
			lbl.Text = string.format(
				"%s · %s\n%s · Durum: %s%s · Muhafız: %d",
				tostring(t.displayName),
				tostring(t.bonus and t.bonus.label or ""),
				ownerTxt,
				tostring(t.captureState),
				extraTxt,
				t.assignedGuards or 0
			)
			lbl.Parent = row

			addActionButton(row, "Asker Gönder", UDim2.new(0, 86, 0, 24), UDim2.new(0, 6, 1, -28), Color3.fromRGB(58, 122, 198), function()
				local ok, res = pcall(function()
					return sendSoldiersToTerritoryFunc:InvokeServer(t.territoryId)
				end)
				if ok and res then
					if res.state then opts.onStateReceived(res.state) end
					opts.feedbackEvent:Fire({ ok = res.ok, text = if res.ok then (t.displayName .. " bölgesine asker gönderildi") else tostring(res.reason or "Gönderilemedi") })
				end
			end)
			addActionButton(row, "+Muhafız", UDim2.new(0, 74, 0, 24), UDim2.new(0, 96, 1, -28), Color3.fromRGB(48, 146, 86), function()
				local ok, res = pcall(function()
					return assignTerritoryGuardFunc:InvokeServer(t.territoryId)
				end)
				if ok and res then
					if res.state then opts.onStateReceived(res.state) end
					opts.feedbackEvent:Fire({ ok = res.ok, text = if res.ok then "Bölge muhafızı atandı" else tostring(res.reason or "Atanamadı") })
				end
			end)
			addActionButton(row, "Geri Çağır", UDim2.new(0, 74, 0, 24), UDim2.new(0, 174, 1, -28), Color3.fromRGB(148, 72, 54), function()
				local ok, res = pcall(function()
					return recallTerritoryGuardsFunc:InvokeServer(t.territoryId)
				end)
				if ok and res then
					if res.state then opts.onStateReceived(res.state) end
					opts.feedbackEvent:Fire({ ok = res.ok, text = if res.ok then "Muhafızlar geri çağrıldı" else tostring(res.reason or "Hata") })
				end
			end)
			addActionButton(row, "Odak", UDim2.new(0, 56, 0, 24), UDim2.new(1, -62, 1, -28), Color3.fromRGB(74, 86, 108), function()
				if t.worldPosition then
					opts.focusEvent:Fire(t.worldPosition)
				end
			end)
		end
	end

	local function renderDuelTab(st: any)
		local d = st.duel
		if not d then
			addInfoText("Düello/Arena verisi yükleniyor...")
			return
		end
		local stats = d.stats or { wins = 0, losses = 0, draws = 0 }
		local aStats = d.arenaStats or { arenaWins = 0, arenaLosses = 0, arenaDraws = 0, arenaMatchesPlayed = 0 }
		addInfoText(string.format(
			"Ordu Düellosu: %dG / %dM / %dB (Maks %d Asker · 0 Ekonomik Ödül)\nRNG Arena (100p): %dG / %dM / %dB (%d Maç · Normalize Stat)",
			stats.wins or 0, stats.losses or 0, stats.draws or 0, d.maxSoldiers or 8,
			aStats.arenaWins or 0, aStats.arenaLosses or 0, aStats.arenaDraws or 0, aStats.arenaMatchesPlayed or 0
		), 40)

		local act = d.active
		if act then
			local isArena = (act.gameMode == "CollectionArena")
			if draftArenaRunId ~= act.duelRunId then
				draftArenaRunId = act.duelRunId
				draftArenaTeam = {}
			end
			addInfoText(string.format(
				"Aktif [%s] · Rakip: %s · Durum: %s\nSüre: %d/%dsn · Birimlerin: %d (%%%.1f) · Rakip: %d (%%%.1f)",
				modeDisplayLabel(act.gameMode),
				tostring(act.opponentName),
				tostring(act.state),
				act.remainingSec or 0,
				act.durationLimit or 180,
				act.myAliveUnits or 0,
				act.myHpRatioPct or 0,
				act.opponentAliveUnits or 0,
				act.opponentHpRatioPct or 0
			), 42)

			if act.state == "Preparing" then
				if isArena then
					local variants = d.availableArenaVariants or {}
					local costById: { [string]: number } = {}
					local nameById: { [string]: string } = {}
					for _, v in ipairs(variants) do
						costById[v.id] = v.arenaCost or 10
						nameById[v.id] = v.displayName or v.id
					end
					local usedPts = 0
					for _, vid in ipairs(draftArenaTeam) do
						usedPts += (costById[vid] or 0)
					end
					local maxBudget = d.maxBudget or 100
					local maxSol = d.maxSoldiers or 8
					addInfoText(string.format(
						"RNG Arena Takımı: %s · Rakip: %s (Kalan Hazırlık: %dsn)\nBütçe: %d/%d Puan · Asker: %d/%d",
						if act.myConfirmed then "Onaylandı" else "Hazırlanıyor",
						if act.opponentConfirmed then "Onaylandı" else "Bekleniyor",
						act.prepRemainingSec or 0,
						if act.myConfirmed then (act.myBudgetUsed or 0) else usedPts,
						maxBudget,
						if act.myConfirmed then (act.mySelectedCount or 0) else #draftArenaTeam,
						maxSol
					), 38)

					if not act.myConfirmed then
						-- Current draft team chips with remove button
						for idx, vid in ipairs(draftArenaTeam) do
							local tRow = Instance.new("Frame")
							tRow.Size = UDim2.new(1, -6, 0, 24)
							tRow.BackgroundColor3 = Color3.fromRGB(38, 48, 66)
							tRow.Parent = scroll
							addCorner(tRow, 5)
							local tl = Instance.new("TextLabel")
							tl.Size = UDim2.new(1, -56, 1, 0)
							tl.Position = UDim2.new(0, 6, 0, 0)
							tl.BackgroundTransparency = 1
							tl.TextXAlignment = Enum.TextXAlignment.Left
							tl.Font = Enum.Font.GothamSemibold
							tl.TextSize = 10
							tl.TextColor3 = Color3.fromRGB(235, 242, 255)
							tl.Text = string.format("#%d %s (%dp)", idx, tostring(nameById[vid] or vid), costById[vid] or 0)
							tl.Parent = tRow
							addActionButton(tRow, "Çıkar", UDim2.new(0, 46, 0, 20), UDim2.new(1, -50, 0.5, -10), Color3.fromRGB(148, 56, 56), function()
								table.remove(draftArenaTeam, idx)
								renderCurrentTab()
							end)
						end

						-- Confirm button
						addActionButton(
							scroll,
							string.format("Takımı Onayla (%d Asker · %d/%dp)", #draftArenaTeam, usedPts, maxBudget),
							UDim2.new(1, -6, 0, 28),
							nil,
							Color3.fromRGB(48, 152, 86),
							function()
								local ok, res = pcall(function()
									return selectDuelArmyFunc:InvokeServer(act.duelRunId, draftArenaTeam)
								end)
								if ok and res then
									if res.state then opts.onStateReceived(res.state) end
									opts.feedbackEvent:Fire({ ok = res.ok, text = if res.ok then "RNG Arena takımı onaylandı" else tostring(res.reason or "Onaylanamadı") })
								end
							end
						)

						-- Owned & unlocked SoldierVariant catalog picker
						for _, v in ipairs(variants) do
							local vRow = Instance.new("Frame")
							vRow.Size = UDim2.new(1, -6, 0, 30)
							vRow.BackgroundColor3 = Color3.fromRGB(28, 36, 48)
							vRow.Parent = scroll
							addCorner(vRow, 5)
							local vl = Instance.new("TextLabel")
							vl.Size = UDim2.new(1, -62, 1, 0)
							vl.Position = UDim2.new(0, 6, 0, 0)
							vl.BackgroundTransparency = 1
							vl.TextXAlignment = Enum.TextXAlignment.Left
							vl.Font = Enum.Font.Gotham
							vl.TextSize = 10
							vl.TextColor3 = Color3.fromRGB(224, 234, 248)
							vl.Text = string.format("[%s] %s (%s) · %dp", tostring(v.rarity), tostring(v.displayName), tostring(v.baseType), v.arenaCost or 10)
							vl.Parent = vRow
							local canAdd = (#draftArenaTeam < maxSol) and ((usedPts + (v.arenaCost or 10)) <= maxBudget)
							addActionButton(vRow, "+Ekle", UDim2.new(0, 50, 0, 22), UDim2.new(1, -54, 0.5, -11), if canAdd then Color3.fromRGB(64, 128, 206) else Color3.fromRGB(64, 68, 76), function()
								if #draftArenaTeam >= maxSol then
									opts.feedbackEvent:Fire({ ok = false, text = "En fazla " .. tostring(maxSol) .. " asker seçilebilir" })
									return
								end
								if (usedPts + (v.arenaCost or 10)) > maxBudget then
									opts.feedbackEvent:Fire({ ok = false, text = "100 puan bütçe sınırı aşılır" })
									return
								end
								table.insert(draftArenaTeam, v.id)
								renderCurrentTab()
							end)
						end
					end
				else
					local soldiers = (st.combat and st.combat.soldiers) or {}
					local pickIds = {}
					local cap = d.maxSoldiers or 8
					for i = 1, math.min(#soldiers, cap) do
						table.insert(pickIds, soldiers[i].id)
					end
					addInfoText(string.format("Ordu Seçimi: %s · Rakip: %s (Mevcut Asker: %d, Seçilecek: %d)",
						if act.myConfirmed then "Onaylandı" else "Bekleniyor",
						if act.opponentConfirmed then "Onaylandı" else "Bekleniyor",
						#soldiers, #pickIds
					), 28)
					if not act.myConfirmed then
						addActionButton(scroll, string.format("Orduyu Onayla (%d Asker · Kopya)", #pickIds), UDim2.new(1, -6, 0, 28), nil, Color3.fromRGB(48, 152, 86), function()
							local ok, res = pcall(function()
								return selectDuelArmyFunc:InvokeServer(act.duelRunId, pickIds)
							end)
							if ok and res then
								if res.state then opts.onStateReceived(res.state) end
								opts.feedbackEvent:Fire({ ok = res.ok, text = if res.ok then "Düello ordusu onaylandı" else tostring(res.reason or "Onaylanamadı") })
							end
						end)
					end
				end
			end

			local btnRow = Instance.new("Frame")
			btnRow.Size = UDim2.new(1, -6, 0, 28)
			btnRow.BackgroundTransparency = 1
			btnRow.Parent = scroll
			if act.arenaOrigin then
				addActionButton(btnRow, "Arenaya Odaklan", UDim2.new(0, 140, 0, 26), UDim2.new(0, 0, 0, 0), Color3.fromRGB(58, 122, 198), function()
					opts.focusEvent:Fire(act.arenaOrigin)
				end)
			end
			addActionButton(btnRow, if act.state == "Preparing" then "İptal Et" else "Teslim Ol", UDim2.new(0, 110, 0, 26), UDim2.new(1, -110, 0, 0), Color3.fromRGB(168, 56, 56), function()
				local ok, res = pcall(function()
					return forfeitDuelFunc:InvokeServer(act.duelRunId)
				end)
				if ok and res then
					if res.state then opts.onStateReceived(res.state) end
					opts.feedbackEvent:Fire({ ok = res.ok, text = if res.ok then "Düellodan çıkıldı" else tostring(res.reason or "Hata") })
				end
			end)
		else
			addInfoText("Aktif düellon yok. Sosyal sekmesinden başka bir oyuncuya düello daveti gönderebilirsin.", 32)
		end

		local lo = d.lastOutcome
		if lo and lo.result then
			local r = lo.result
			addInfoText(string.format("Son [%s]: %s (%s · %.1fsn)", modeDisplayLabel(lo.gameMode or r.gameMode), tostring(r.outcome), tostring(r.reason or ""), r.durationSec or 0), 28)
		end
	end

	local function renderWorldBossTab(st: any)
		local wb = st.worldBoss
		if not wb or not wb.boss then
			addInfoText("Dünya bossu verisi yükleniyor...")
			return
		end
		local b = wb.boss
		local statusTxt = if b.alive
			then string.format("Can: %d/%d · Nesil #%d%s", b.hp or 0, b.maxHp or 2500, b.spawnGen or 1, if b.telegraphActive then " · ALAN SALDIRISI!" else "")
			else string.format("Yenildi · Yeniden Doğuş: %dsn", b.respawnRemaining or 0)
		addInfoText(string.format("%s\n%s", tostring(b.displayName), statusTxt), 38)
		addInfoText(string.format(
			"Katkın: %d Hasar (Kral: %d · %%%.1f / Min %%%.1f) · Hak: %s\nNot: XP yalnızca aktif Kral hasarından verilir; savunma kuleleri hariçtir.",
			b.myEffectiveDamage or 0,
			b.myActiveKingDamage or 0,
			b.myContributionPct or 0,
			b.minContributionPct or 5,
			if b.qualifiesForReward then "Uygun" else "Yetersiz"
		), 44)

		local btnRow = Instance.new("Frame")
		btnRow.Size = UDim2.new(1, -6, 0, 28)
		btnRow.BackgroundTransparency = 1
		btnRow.Parent = scroll
		addActionButton(btnRow, "Orduyu Bossa Gönder", UDim2.new(0, 150, 0, 26), UDim2.new(0, 0, 0, 0), Color3.fromRGB(178, 72, 54), function()
			local ok, res = pcall(function()
				return sendSoldiersToWorldBossFunc:InvokeServer(b.id)
			end)
			if ok and res then
				if res.state then opts.onStateReceived(res.state) end
				opts.feedbackEvent:Fire({ ok = res.ok, text = if res.ok then "Ordu Dünya Bossuna yönlendirildi" else tostring(res.reason or "Gönderilemedi") })
			end
		end)
		addActionButton(btnRow, "Bossa Odaklan", UDim2.new(0, 110, 0, 26), UDim2.new(1, -110, 0, 0), Color3.fromRGB(58, 122, 198), function()
			if b.pos then
				opts.focusEvent:Fire(b.pos)
			end
		end)

		local lr = wb.lastReward
		if lr then
			addInfoText(string.format(
				"Son Boss Ödülü (%%%.1f katkı): +%dO +%dT +%dG +%dA · +%d Parça · +%d XP%s",
				lr.contributionPct or 0,
				lr.Wood or 0, lr.Stone or 0, lr.Food or 0, lr.Gold or 0, lr.Shards or 0, lr.XP or 0,
				if lr.persistenceUncertain then " [Kayıt Belirsiz]" else ""
			), 36)
		end
	end

	renderCurrentTab = function()
		for id, btn in pairs(tabButtons) do
			btn.BackgroundColor3 = if id == activeTab then Color3.fromRGB(64, 128, 212) else Color3.fromRGB(36, 46, 64)
		end
		clearScroll()
		if activeTab == "Social" then
			renderSocialTab(lastState)
		elseif activeTab == "Territories" then
			renderTerritoriesTab(lastState)
		elseif activeTab == "Duel" then
			renderDuelTab(lastState)
		elseif activeTab == "WorldBoss" then
			renderWorldBossTab(lastState)
		elseif extraTabRenderers[activeTab] then
			extraTabRenderers[activeTab](scroll, lastState)
		else
			addInfoText("Bu sekme henüz aktif veri içermiyor.")
		end
	end

	for _, td in ipairs(tabDefs) do
		local b = Instance.new("TextButton")
		b.Name = "Tab_" .. td.id
		b.Size = UDim2.new(0, 86, 0, 24)
		b.BackgroundColor3 = Color3.fromRGB(36, 46, 64)
		b.TextColor3 = Color3.fromRGB(240, 245, 255)
		b.Font = Enum.Font.GothamBold
		b.TextSize = 11
		b.Text = td.label
		b.Parent = tabBar
		addCorner(b, 6)
		b.Activated:Connect(function()
			activeTab = td.id
			renderCurrentTab()
		end)
		tabButtons[td.id] = b
	end

	toggleBtn.Activated:Connect(function()
		panel.Visible = not panel.Visible
		if panel.Visible then
			renderCurrentTab()
		end
	end)

	return {
		panel = panel,
		toggleButton = toggleBtn,
		addInfoText = addInfoText,
		addActionButton = addActionButton,
		registerTabRenderer = function(tabId: string, fn: (ScrollingFrame, any) -> ())
			extraTabRenderers[tabId] = fn
		end,
		update = function(st: any)
			lastState = st or {}
			if panel.Visible then
				renderCurrentTab()
			end
		end,
	}
end

return SharedWorldUI
