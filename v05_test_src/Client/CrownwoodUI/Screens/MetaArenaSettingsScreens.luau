--!strict
-- MetaArenaSettingsScreens.luau
-- R21 (§36–§38): 7-Day Daily Rewards, Achievements, Monument Stages, Arena & Duel
-- (separate ArmyDuel vs CollectionArena identity, 100-pt budget, hidden opponent loadout,
-- 5 distinct outcome states, zero false NPC loss), Rankings, and PC-only GUI Settings.

local CrownwoodUI = script.Parent.Parent
local Tokens = require(CrownwoodUI:WaitForChild("DesignTokens"))
local Theme = require(CrownwoodUI:WaitForChild("Theme"))
local Components = require(CrownwoodUI:WaitForChild("Components"))

local MetaArenaSettingsScreens = {}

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
		{ k = "Daily", l = "Günlük & Anıt" },
		{ k = "Rankings", l = "Sıralamalar" },
	}) do
		Components.CreateButton({
			text = t.l,
			variant = if activeSub == t.k then "Primary" else "Secondary",
			size = UDim2.fromOffset(142, 28),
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
		Components.CreateRarityCard({
			title = "7 Günlük Ödül Döngüsü & Başarımlar",
			subtitle = string.format("Günlük seri: %d | Anıt Aşaması: %d (Kalıcı krallık bonusu)", tonumber(meta.dailyStreak) or 0, tonumber(meta.monumentStage) or 0),
			rarity = "Legendary",
			size = UDim2.new(1, 0, 0, 96),
			parent = content,
		})
		Components.CreateButton({
			text = "Günlük Ödülü Al",
			variant = "Confirm",
			size = UDim2.fromOffset(160, 34),
			position = UDim2.fromOffset(0, 108),
			onClick = function() callbacks.onDispatch("DailyReward", {}) end,
			parent = content,
		})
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
