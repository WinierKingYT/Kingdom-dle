--!strict
-- MetaArenaSettingsScreens.luau
-- R21 / R21.2 (§36–§38): 7-Day Visual Daily Reward Strip (real ProgressionMetaConfigV05 values),
-- Monument & Achievements summary, Arena & Duel (separate ArmyDuel vs CollectionArena identity,
-- 100-pt budget, hidden opponent loadout), Rankings, and PC-only GUI Settings.

local CrownwoodUI = script.Parent.Parent
local Tokens = require(CrownwoodUI:WaitForChild("DesignTokens"))
local Theme = require(CrownwoodUI:WaitForChild("Theme"))
local Components = require(CrownwoodUI:WaitForChild("Components"))

local MetaArenaSettingsScreens = {}

-- Mirrors real ProgressionMetaConfigV05.DAILY_REWARDS (Days 1–7, non-resetting cycle)
local DAILY_STRIP = {
	{ day = 1, gold = 120, shards = 10, spins = 0 },
	{ day = 2, gold = 180, shards = 15, spins = 0 },
	{ day = 3, gold = 250, shards = 20, spins = 0 },
	{ day = 4, gold = 320, shards = 25, spins = 0 },
	{ day = 5, gold = 400, shards = 35, spins = 0 },
	{ day = 6, gold = 500, shards = 45, spins = 0 },
	{ day = 7, gold = 800, shards = 80, spins = 1 },
}

function MetaArenaSettingsScreens.RenderMetaOrArena(
	body: Frame,
	snap: { [string]: any },
	subTab: string?,
	callbacks: {
		onSelectSub: (string) -> (),
		onDispatch: (string, { [string]: any }) -> (),
	}
)
	local activeSub = subTab or "Arena"
	local subRow = Instance.new("Frame")
	subRow.Size = UDim2.new(1, 0, 0, 32)
	subRow.BackgroundTransparency = 1
	subRow.Parent = body
	local sl = Instance.new("UIListLayout")
	sl.FillDirection = Enum.FillDirection.Horizontal
	sl.Padding = UDim.new(0, 6)
	sl.Parent = subRow

	for _, t in ipairs({
		{ k = "Arena", l = "Arena & Düello" },
		{ k = "Daily", l = "7 Günlük & Anıt" },
		{ k = "Rankings", l = "Sıralamalar" },
	}) do
		Components.CreateButton({
			text = t.l,
			variant = if activeSub == t.k then "Primary" else "Secondary",
			size = UDim2.fromOffset(146, 28),
			onClick = function() callbacks.onSelectSub(t.k) end,
			parent = subRow,
		})
	end

	local content = Instance.new("Frame")
	content.Size = UDim2.new(1, 0, 1, -42)
	content.Position = UDim2.fromOffset(0, 40)
	content.BackgroundTransparency = 1
	content.Parent = body

	if activeSub == "Arena" then
		local arena = snap.arena or {}
		Components.CreateRarityCard({
			title = "Collection Arena (100 Puan Bütçeli RNG Modu)",
			subtitle = "Kalıcı koleksiyondan geçici takım · Rakip hazırlık kadrosu gizlidir · Gerçek asker kaybı YOKTUR.",
			rarity = "Epic",
			size = UDim2.new(1, 0, 0, 88),
			parent = content,
		})
		local c2 = Components.CreateRarityCard({
			title = "Ordu Düellosu (ArmyDuel — Gerçek Ordu Kopyası)",
			subtitle = string.format("Sonuç Türleri: Zafer · Mağlubiyet · Beraberlik · Gönüllü Çekilme · Teknik İptal | Aktif: %s", tostring(arena.activeMatchId or "Yok")),
			rarity = "Rare",
			size = UDim2.new(1, 0, 0, 88),
			parent = content,
		})
		c2.Position = UDim2.fromOffset(0, 96)
	elseif activeSub == "Daily" then
		local meta = snap.meta or {}
		local streak = tonumber(meta.dailyStreak) or 0
		local currentDay = (streak % 7) + 1

		-- R21.2: 7-Day Visual Reward Strip (Days 1–6 compact tiles + Day 7 Legendary grand tile)
		local strip = Instance.new("Frame")
		strip.Name = "DailyReward7DayStrip"
		strip.Size = UDim2.new(1, 0, 0, 126)
		strip.BackgroundTransparency = 1
		strip.Parent = content
		local dLayout = Instance.new("UIListLayout")
		dLayout.FillDirection = Enum.FillDirection.Horizontal
		dLayout.Padding = UDim.new(0, 6)
		dLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		dLayout.Parent = strip

		for _, d in ipairs(DAILY_STRIP) do
			local isGrand = (d.day == 7)
			local isClaimed = (d.day < currentDay)
			local isToday = (d.day == currentDay)
			local tileW = if isGrand then 116 else 80
			local tile = Instance.new("Frame")
			tile.Name = "Day_" .. tostring(d.day)
			tile.Size = UDim2.fromOffset(tileW, if isGrand then 118 else 108)
			tile.BackgroundColor3 = Theme.Color(if isClaimed then Tokens.HEX.ForgedIron elseif isGrand then Tokens.HEX.RoyalBlue else Tokens.HEX.WalnutMid)
			tile.BorderSizePixel = 0
			tile.Parent = strip
			local tc = Instance.new("UICorner")
			tc.CornerRadius = UDim.new(0, 6)
			tc.Parent = tile
			local ts = Instance.new("UIStroke")
			ts.Color = Theme.Color(if isToday then Tokens.HEX.AgedGoldBright elseif isGrand then Tokens.HEX.AgedGold elseif isClaimed then Tokens.HEX.ForestGreen else Tokens.HEX.WalnutLight)
			ts.Thickness = if isToday or isGrand then 2.5 else 1.5
			ts.Parent = tile

			local dayLbl = Instance.new("TextLabel")
			dayLbl.Size = UDim2.new(1, -6, 0, 20)
			dayLbl.Position = UDim2.fromOffset(3, 4)
			dayLbl.BackgroundTransparency = 1
			dayLbl.Font = Enum.Font.Merriweather
			dayLbl.TextSize = 12
			dayLbl.TextColor3 = Theme.Color(if isToday or isGrand then Tokens.HEX.AgedGoldBright else Tokens.HEX.TextLight)
			dayLbl.Text = "Gün " .. tostring(d.day)
			dayLbl.Parent = tile

			local rewLbl = Instance.new("TextLabel")
			rewLbl.Size = UDim2.new(1, -6, 0, 56)
			rewLbl.Position = UDim2.fromOffset(3, 26)
			rewLbl.BackgroundTransparency = 1
			rewLbl.Font = Enum.Font.SourceSansBold
			rewLbl.TextSize = 11
			rewLbl.TextColor3 = Theme.Color(Tokens.HEX.TextLight)
			rewLbl.TextWrapped = true
			rewLbl.Text = if d.spins > 0
				then string.format("%d Altın\n%d Shard\n+%d Çark", d.gold, d.shards, d.spins)
				else string.format("%d Altın\n%d Shard", d.gold, d.shards)
			rewLbl.Parent = tile

			local stLbl = Instance.new("TextLabel")
			stLbl.Size = UDim2.new(1, -6, 0, 18)
			stLbl.Position = UDim2.new(0, 3, 1, -22)
			stLbl.BackgroundTransparency = 1
			stLbl.Font = Enum.Font.SourceSansBold
			stLbl.TextSize = 10
			stLbl.TextColor3 = Theme.Color(if isClaimed then Tokens.HEX.Success elseif isToday then Tokens.HEX.AgedGoldBright else Tokens.HEX.TextMuted)
			stLbl.Text = if isClaimed then "Alındı" elseif isToday then "BUGÜN" else "Kilitli"
			stLbl.Parent = tile
		end

		Components.CreateButton({
			text = string.format("Gün %d Ödülünü Al", currentDay),
			variant = "Confirm",
			size = UDim2.fromOffset(176, 34),
			position = UDim2.fromOffset(0, 134),
			onClick = function() callbacks.onDispatch("DailyReward", {}) end,
			parent = content,
		})

		-- Concise Monument & Achievements card below
		local monCard = Components.CreateRarityCard({
			title = "Kraliyet Anıtı & Başarımlar",
			subtitle = string.format("Anıt Aşaması: %d / 3 (Merge'de korunur)  ·  Atlanan gün günlük seriyi sıfırlamaz.", tonumber(meta.monumentStage) or 0),
			rarity = "Legendary",
			size = UDim2.new(1, 0, 0, 76),
			parent = content,
		})
		monCard.Position = UDim2.fromOffset(0, 178)
	else
		local rankBox = Instance.new("TextLabel")
		rankBox.Size = UDim2.new(1, 0, 0, 120)
		rankBox.BackgroundColor3 = Theme.Color(Tokens.HEX.Parchment)
		rankBox.Font = Enum.Font.SourceSansBold
		rankBox.TextSize = 14
		rankBox.TextColor3 = Theme.Color(Tokens.HEX.TextDark)
		rankBox.TextWrapped = true
		rankBox.Text = "  Haftalık & Kalıcı Sıralamalar (GS / Dungeon / Arena / Hisar)\n  Not: Canlı OrderedDataStore üretim aktivasyonu kapalıdır; izole test oturumu verisi gösterilir."
		rankBox.Parent = content
		local rc = Instance.new("UICorner")
		rc.CornerRadius = UDim.new(0, 6)
		rc.Parent = rankBox
	end
end

function MetaArenaSettingsScreens.RenderSettings(
	body: Frame,
	controller: any,
	onSettingsChanged: () -> ()
)
	local s = controller.state.settings
	local info = Instance.new("TextLabel")
	info.Size = UDim2.new(1, 0, 0, 64)
	info.BackgroundColor3 = Theme.Color(Tokens.HEX.Parchment)
	info.Font = Enum.Font.SourceSansBold
	info.TextSize = 14
	info.TextColor3 = Theme.Color(Tokens.HEX.TextDark)
	info.TextWrapped = true
	info.Text = string.format(
		"  PC Masaüstü Arayüz Ayarları (Mobil deneyim R21 kapsamı dışındadır)\n  Ölçek Çarpanı: %.2fx (Hesaplanan: %.2fx) | Bildirimler: %s | Animasyon: %s | Tooltip: %s",
		s.uiScaleMultiplier,
		controller.state.computedScale,
		if s.showNotifications then "Açık" else "Kapalı",
		s.animationIntensity,
		if s.showTooltips then "Açık" else "Kapalı"
	)
	info.Parent = body
	local ic = Instance.new("UICorner")
	ic.CornerRadius = UDim.new(0, 6)
	ic.Parent = info

	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 42)
	row.Position = UDim2.fromOffset(0, 76)
	row.BackgroundTransparency = 1
	row.Parent = body
	local rl = Instance.new("UIListLayout")
	rl.FillDirection = Enum.FillDirection.Horizontal
	rl.Padding = UDim.new(0, 8)
	rl.Parent = row

	Components.CreateButton({
		text = "Ölçek -",
		variant = "Secondary",
		size = UDim2.fromOffset(90, 34),
		onClick = function()
			controller:UpdateSettings({ uiScaleMultiplier = s.uiScaleMultiplier - 0.05 })
			onSettingsChanged()
		end,
		parent = row,
	})
	Components.CreateButton({
		text = "Ölçek +",
		variant = "Secondary",
		size = UDim2.fromOffset(90, 34),
		onClick = function()
			controller:UpdateSettings({ uiScaleMultiplier = s.uiScaleMultiplier + 0.05 })
			onSettingsChanged()
		end,
		parent = row,
	})
	Components.CreateButton({
		text = if s.showNotifications then "Bildirim: Açık" else "Bildirim: Kapalı",
		variant = "Tab",
		size = UDim2.fromOffset(130, 34),
		onClick = function()
			controller:UpdateSettings({ showNotifications = not s.showNotifications })
			onSettingsChanged()
		end,
		parent = row,
	})
	Components.CreateButton({
		text = "Animasyon: " .. s.animationIntensity,
		variant = "Tab",
		size = UDim2.fromOffset(145, 34),
		onClick = function()
			local nextMode = if s.animationIntensity == "Full" then "Reduced" elseif s.animationIntensity == "Reduced" then "Off" else "Full"
			controller:UpdateSettings({ animationIntensity = nextMode })
			onSettingsChanged()
		end,
		parent = row,
	})
end

return MetaArenaSettingsScreens
