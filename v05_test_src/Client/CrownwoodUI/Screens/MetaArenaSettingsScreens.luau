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

		-- R21.4 Golden Slice: Bright Front-Page 7-Day Visual Reward Strip (real Gold/Shard/Wheel PNG icons!)
		local strip = Instance.new("Frame")
		strip.Name = "DailyReward7DayStrip"
		strip.Size = UDim2.new(1, 0, 0, 198)
		strip.BackgroundTransparency = 1
		strip.ClipsDescendants = false
		strip.ZIndex = 5
		strip.Parent = content
		local dLayout = Instance.new("UIListLayout")
		dLayout.FillDirection = Enum.FillDirection.Horizontal
		dLayout.Padding = UDim.new(0, 10)
		dLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		dLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		dLayout.Parent = strip

		for _, d in ipairs(DAILY_STRIP) do
			local isGrand = (d.day == 7)
			local isClaimed = (d.day < currentDay)
			local isToday = (d.day == currentDay)
			local tileW = if isGrand then 176 else 106
			local tileH = if isGrand then 182 else 170

			local tile = Instance.new("Frame")
			tile.Name = "Day_" .. tostring(d.day)
			tile.Size = UDim2.fromOffset(tileW, tileH)
			tile.BackgroundColor3 = Theme.Color(if isClaimed then "#E6EFE4" elseif isGrand then "#FFF6D6" elseif isToday then "#FFFDF4" else "#F5EBD6")
			tile.BorderSizePixel = 0
			tile.ClipsDescendants = false
			tile.ZIndex = 6
			tile.Parent = strip
			local tc = Instance.new("UICorner")
			tc.CornerRadius = UDim.new(0, 12)
			tc.Parent = tile
			local ts = Instance.new("UIStroke")
			ts.Color = Theme.Color(if isToday then Tokens.HEX.AgedGold elseif isGrand then "#E59A1C" elseif isClaimed then Tokens.HEX.ForestGreen else Tokens.HEX.ParchmentBorder)
			ts.Thickness = if isToday or isGrand then 3.5 else 2
			ts.Parent = tile
			Components.AddInnerBevelAndShadow(tile, 12, 6)
			if isToday then
				local todayBurst = Components.CreateSunburstBackdrop(tile, "#FFD95C", 116, 6, true)
				if todayBurst then
					todayBurst.Position = UDim2.new(0.5, 0, 0.5, 4)
					todayBurst.ImageTransparency = 0.56
				end
			end

			-- Top Day Header Band
			local hdr = Instance.new("Frame")
			hdr.Size = UDim2.new(1, 0, 0, 28)
			hdr.BackgroundColor3 = Theme.Color(if isClaimed then Tokens.HEX.ForestGreen elseif isGrand then Tokens.HEX.RoyalBlue elseif isToday then Tokens.HEX.AgedGold else Tokens.HEX.WalnutLight)
			hdr.BorderSizePixel = 0
			hdr.ZIndex = 7
			hdr.Parent = tile
			local hc = Instance.new("UICorner")
			hc.CornerRadius = UDim.new(0, 10)
			hc.Parent = hdr
			local hFlat = Instance.new("Frame")
			hFlat.Size = UDim2.new(1, 0, 0, 10)
			hFlat.Position = UDim2.new(0, 0, 1, -10)
			hFlat.BackgroundColor3 = hdr.BackgroundColor3
			hFlat.BorderSizePixel = 0
			hFlat.ZIndex = 7
			hFlat.Parent = hdr

			local dayLbl = Instance.new("TextLabel")
			dayLbl.Size = UDim2.fromScale(1, 1)
			dayLbl.BackgroundTransparency = 1
			dayLbl.FontFace = Components.GetFont("ExtraBold")
			dayLbl.TextSize = 14
			dayLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
			dayLbl.Text = "GÜN " .. tostring(d.day)
			dayLbl.ZIndex = 8
			dayLbl.Parent = hdr
			Components.ApplyTextStroke(dayLbl, "#221208", 1.6)

			if isGrand then
				Components.CreateIconImage(tile, "rarity_legendary_crown_crest", UDim2.fromOffset(72, 34), UDim2.new(0.5, 0, 0, 4), 10, Vector2.new(0.5, 0.75))
				local grandBurst = Components.CreateSunburstBackdrop(tile, "#F0AF24", 136, 6, true)
				if grandBurst then
					grandBurst.Position = UDim2.new(0.5, 0, 0.5, 4)
					grandBurst.ImageTransparency = 0.42
				end
			end

			-- Painted Reward Icon + Amounts Stack
			local rewStack = Instance.new("Frame")
			rewStack.Size = UDim2.new(1, -12, 0, 96)
			rewStack.Position = UDim2.fromOffset(6, 36)
			rewStack.BackgroundTransparency = 1
			rewStack.ZIndex = 7
			rewStack.Parent = tile
			local rl = Instance.new("UIListLayout")
			rl.FillDirection = Enum.FillDirection.Vertical
			rl.HorizontalAlignment = Enum.HorizontalAlignment.Center
			rl.VerticalAlignment = Enum.VerticalAlignment.Center
			rl.Padding = UDim.new(0, 6)
			rl.Parent = rewStack

			Components.CreateIconPill({
				iconAssetId = "res_gold",
				text = tostring(d.gold),
				bgHex = "#FFF2C2",
				borderHex = "#E5A324",
				height = 26,
				parent = rewStack,
				zIndex = 8,
			})
			Components.CreateIconPill({
				iconAssetId = "res_shard",
				text = tostring(d.shards),
				bgHex = "#F3E5FF",
				borderHex = "#9E4CE0",
				height = 26,
				parent = rewStack,
				zIndex = 8,
			})
			if d.spins > 0 then
				Components.CreateIconPill({
					iconAssetId = "wheel_royal_frame",
					text = "+1 Çark",
					bgHex = "#DCEEFF",
					borderHex = "#2C6BB3",
					height = 26,
					parent = rewStack,
					zIndex = 8,
				})
			end

			-- Bottom Status Pill
			local stPill = Instance.new("TextLabel")
			stPill.Size = UDim2.new(1, -16, 0, 24)
			stPill.Position = UDim2.new(0, 8, 1, -32)
			stPill.BackgroundColor3 = Theme.Color(if isClaimed then Tokens.HEX.ForestGreen elseif isToday then Tokens.HEX.AgedGold else "#D8C9AA")
			stPill.FontFace = Components.GetFont("ExtraBold")
			stPill.TextSize = 11
			stPill.TextColor3 = if isClaimed or isToday then Color3.fromRGB(255, 255, 255) else Theme.Color(Tokens.HEX.TextDarkMuted)
			stPill.Text = if isClaimed then "ALINDI" elseif isToday then "BUGÜN" else "KİLİTLİ"
			stPill.ZIndex = 8
			stPill.Parent = tile
			local spc = Instance.new("UICorner")
			spc.CornerRadius = UDim.new(0, 8)
			spc.Parent = stPill
			if isClaimed or isToday then
				Components.ApplyTextStroke(stPill, "#1E1208", 1.4)
			end
			if isClaimed then
				Components.CreateIconImage(tile, "badge_equipped_check", UDim2.fromOffset(22, 22), UDim2.new(1, -24, 0, 3), 9)
			elseif not isToday and not isGrand then
				Components.CreateIconImage(tile, "badge_lock_iron", UDim2.fromOffset(20, 20), UDim2.new(1, -23, 0, 4), 9)
			end
		end

		Components.CreateButton({
			text = string.format("Gün %d Ödülünü Al", currentDay),
			variant = "Confirm",
			iconAssetId = "sys_daily",
			size = UDim2.fromOffset(230, 44),
			position = UDim2.new(0.5, -115, 0, 206),
			onClick = function() callbacks.onDispatch("DailyReward", {}) end,
			parent = content,
		})

		-- Bright Monument & Achievements Horizontal Legendary Card (with sunburst halo behind monument!)
		local monCard = Components.CreateRarityCard({
			title = "Kraliyet Anıtı & Başarımlar",
			subtitle = string.format("Anıt Aşaması: %d / 3 (Merge'de korunur)  ·  Atlanan gün seriyi sıfırlamaz", tonumber(meta.monumentStage) or 0),
			rarity = "Legendary",
			iconAssetId = "bldg_monument",
			iconSize = 68,
			layoutMode = "Horizontal",
			showSunburst = true,
			size = UDim2.new(1, 0, 0, 124),
			parent = content,
		})
		monCard.Position = UDim2.fromOffset(0, 272)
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
