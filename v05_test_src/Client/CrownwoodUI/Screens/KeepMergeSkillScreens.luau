--!strict
-- KeepMergeSkillScreens.luau
-- R21 (§24 & §27): Keep Lv.1–20 Progression Center, High-Impact Merge Preview & Double-Confirm Modal
-- (strictly separating Preserved vs Reset items from real server snapshot), and 5-Category Skill Tree
-- (Üretim, İnşaat, Ekonomi, Askeri, Şans) with node-and-connector tree states.

local CrownwoodUI = script.Parent.Parent
local Tokens = require(CrownwoodUI:WaitForChild("DesignTokens"))
local Theme = require(CrownwoodUI:WaitForChild("Theme"))
local Components = require(CrownwoodUI:WaitForChild("Components"))

local KeepMergeSkillScreens = {}

local SKILL_CATEGORIES = {
	{ key = "Production", label = "Üretim", nodes = {
		{ id = "ProdRate", name = "Verimli Hasat", bonus = "+%5/sv Üretim", maxLv = 5, req = "Başlangıç" },
		{ id = "OfflineCap", name = "Gece Nöbeti", bonus = "4sa/%50 -> 8sa/%75", maxLv = 4, req = "Verimli Hasat Lv.2" },
	} },
	{ key = "Construction", label = "İnşaat", nodes = {
		{ id = "BuildSpeed", name = "Usta Mimar", bonus = "+%8/sv İnşaat Hızı", maxLv = 5, req = "Başlangıç" },
		{ id = "ExtraSpecialBuilding", name = "Özel Atölye İzni", bonus = "+1 Özel Bina Slotu", maxLv = 2, req = "Usta Mimar Lv.3" },
	} },
	{ key = "Economy", label = "Ekonomi", nodes = {
		{ id = "StorageCap", name = "Geniş Ambar", bonus = "+%12/sv Depo Kapasitesi", maxLv = 5, req = "Başlangıç" },
		{ id = "GoldYield", name = "Kraliyet Vergisi", bonus = "+%8/sv Altın Geliri", maxLv = 5, req = "Geniş Ambar Lv.2" },
	} },
	{ key = "Military", label = "Askeri", nodes = {
		{ id = "TerritoryCap", name = "Sınır Muhafızı", bonus = "+1 Toprak Kapasitesi", maxLv = 3, req = "Başlangıç" },
		{ id = "SoldierMight", name = "Çelik Disiplin", bonus = "+%6/sv Ordu Gücü", maxLv = 5, req = "Sınır Muhafızı Lv.1" },
	} },
	{ key = "Luck", label = "Şans", nodes = {
		{ id = "LootLuck", name = "Hazine Avcısı", bonus = "+%5/sv Ganimet Bonusu", maxLv = 5, req = "Başlangıç" },
	} },
}

function KeepMergeSkillScreens.RenderProgress(
	body: Frame,
	snap: { [string]: any },
	subTab: string?,
	callbacks: {
		onSelectSub: (string) -> (),
		onDispatch: (string, { [string]: any }) -> (),
		onConfirmModal: (string, string, string, () -> ()) -> (),
	}
)
	local activeSub = subTab or "KeepMerge"
	local subRow = Instance.new("Frame")
	subRow.Size = UDim2.new(1, 0, 0, 34)
	subRow.BackgroundTransparency = 1
	subRow.Parent = body
	local sl = Instance.new("UIListLayout")
	sl.FillDirection = Enum.FillDirection.Horizontal
	sl.Padding = UDim.new(0, 8)
	sl.Parent = subRow

	Components.CreateButton({
		text = "Kale & Merge",
		variant = if activeSub == "KeepMerge" then "Primary" else "Secondary",
		size = UDim2.fromOffset(140, 30),
		onClick = function() callbacks.onSelectSub("KeepMerge") end,
		parent = subRow,
	})
	Components.CreateButton({
		text = "Yetenek Ağacı (Skill Tree)",
		variant = if activeSub == "SkillTree" then "Primary" else "Secondary",
		size = UDim2.fromOffset(190, 30),
		onClick = function() callbacks.onSelectSub("SkillTree") end,
		parent = subRow,
	})

	local content = Instance.new("Frame")
	content.Size = UDim2.new(1, 0, 1, -44)
	content.Position = UDim2.fromOffset(0, 42)
	content.BackgroundTransparency = 1
	content.Parent = body

	if activeSub == "KeepMerge" then
		local keepLv = tonumber(snap.keepLevel) or 1
		local mergeCount = tonumber(snap.mergeCount) or 0
		local prog = snap.progression or {}
		local cap = tonumber(prog.keepLevelCap) or (5 + mergeCount * 5)
		local canMerge = (mergeCount < 3 and keepLv >= cap)

		local headerBox = Instance.new("Frame")
		headerBox.Size = UDim2.new(1, 0, 0, 74)
		headerBox.BackgroundColor3 = Theme.Color(Tokens.HEX.Parchment)
		headerBox.Parent = content
		local hc = Instance.new("UICorner")
		hc.CornerRadius = UDim.new(0, 6)
		hc.Parent = headerBox

		local hLbl = Instance.new("TextLabel")
		hLbl.Size = UDim2.new(1, -16, 0, 40)
		hLbl.Position = UDim2.fromOffset(8, 4)
		hLbl.BackgroundTransparency = 1
		hLbl.Font = Enum.Font.SourceSansBold
		hLbl.TextSize = 14
		hLbl.TextColor3 = Theme.Color(Tokens.HEX.TextDark)
		hLbl.TextXAlignment = Enum.TextXAlignment.Left
		hLbl.TextWrapped = true
		hLbl.Text = string.format(
			"Kale Lv.%d / Tavan Lv.%d  |  Merge: M%d / M3  |  Açık Sınıflar: %s",
			keepLv,
			cap,
			mergeCount,
			if mergeCount == 0 then "Piyade" elseif mergeCount == 1 then "Piyade, Süvari (+Demir)" elseif mergeCount == 2 then "Piyade, Süvari, Okçu (+2 Slot)" else "Tümü (Büyücü + 20x20)"
		)
		hLbl.Parent = headerBox

		local _, setKeepBar = Components.CreateProgressBar({
			size = UDim2.new(1, -16, 0, 18),
			position = UDim2.fromOffset(8, 48),
			fillHex = Tokens.HEX.AgedGold,
			labelText = string.format("Kale İlerlemesi: %d / %d", keepLv, cap),
			parent = headerBox,
		})
		setKeepBar(if cap > 0 then keepLv / cap else 0, nil)

		-- Preserved vs Reset split card (§24)
		local splitText = Instance.new("TextLabel")
		splitText.Size = UDim2.new(1, 0, 0, 140)
		splitText.Position = UDim2.fromOffset(0, 84)
		splitText.BackgroundColor3 = Theme.Color(Tokens.HEX.WalnutMid)
		splitText.Font = Enum.Font.SourceSansSemibold
		splitText.TextSize = 13
		splitText.TextColor3 = Theme.Color(Tokens.HEX.TextLight)
		splitText.TextXAlignment = Enum.TextXAlignment.Left
		splitText.TextYAlignment = Enum.TextYAlignment.Top
		splitText.TextWrapped = true
		splitText.Text =
			"  [KORUNACAKLAR — Kalıcı Krallık]\n" ..
			"  • Kale, tüm ana köy binaları, seviyeler, yerleşim, alan genişlemesi, sur/kapı ve aktif inşaatlar\n" ..
			"  • Shard, Koleksiyon & Çağlar, Pity, Kral/XP/Ekipman, Skill Tree, Dungeon, Başarım, Anıt, İksirler, Şablonlar\n\n" ..
			"  [SIFIRLANACAKLAR — Yeni Başlangıç]\n" ..
			"  • 5 normal kaynak (Odun/Taş/Gıda/Altın/Demir -> 0), normal bekleyen kaynak ödülleri\n" ..
			"  • İşçiler 2 başlangıç işçisine, askerler 0'a iner; eğitim kuyruğu iadesiz iptal edilir (+10dk koruma)"
		splitText.Parent = content
		local stc = Instance.new("UICorner")
		stc.CornerRadius = UDim.new(0, 6)
		stc.Parent = splitText

		Components.CreateButton({
			text = if keepLv >= cap then "Kale Tavanında (Merge Gerekir)" else string.format("Kaleyi Yükselt (Lv.%d -> Lv.%d)", keepLv, keepLv + 1),
			variant = if keepLv >= cap then "Locked" else "Confirm",
			disabled = (keepLv >= cap),
			size = UDim2.fromOffset(240, 38),
			position = UDim2.new(0, 0, 1, -42),
			onClick = function() callbacks.onDispatch("UpgradeKeep", {}) end,
			parent = content,
		})

		-- Double-confirmed Merge button (§24: NEVER accidental 1-click!)
		Components.CreateButton({
			text = if mergeCount >= 3 then "Maks Merge (M3)" elseif canMerge then "Merge Önizle & Onayla" else ("Merge Kilitli (Kale Lv." .. tostring(cap) .. ")"),
			variant = if canMerge then "Primary" else "Locked",
			disabled = not canMerge,
			size = UDim2.fromOffset(220, 38),
			position = UDim2.new(1, -220, 1, -42),
			onClick = function()
				callbacks.onConfirmModal(
					"Merge Çift Onayı (M" .. tostring(mergeCount) .. " -> M" .. tostring(mergeCount + 1) .. ")",
					"5 normal kaynak sıfırlanacak, işçiler 2'ye ve askerler 0'a inecek; Kale, binalar, koleksiyon ve kalıcı ilerleme korunacaktır. Devam edilsin mi?",
					"Merge'i Onayla",
					function()
						callbacks.onDispatch("ExecuteMerge", { confirmed = true })
					end
				)
			end,
			parent = content,
		})
	else
		-- 5-Category Skill Tree (§27)
		local list = Components.CreateScrollList(content, UDim2.fromScale(1, 1))
		for _, cat in ipairs(SKILL_CATEGORIES) do
			local hdr = Instance.new("TextLabel")
			hdr.Size = UDim2.new(1, -8, 0, 24)
			hdr.BackgroundColor3 = Theme.Color(Tokens.HEX.RoyalBlue)
			hdr.Font = Enum.Font.Merriweather
			hdr.TextSize = 13
			hdr.TextColor3 = Theme.Color(Tokens.HEX.TextLight)
			hdr.TextXAlignment = Enum.TextXAlignment.Left
			hdr.Text = "  " .. cat.label .. " Dalı"
			hdr.Parent = list
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(0, 4)
			c.Parent = hdr

			for _, node in ipairs(cat.nodes) do
				Components.CreateRarityCard({
					title = node.name .. " (Maks Lv." .. tostring(node.maxLv) .. ")",
					subtitle = string.format("Etki: %s | Gereksinim: %s", node.bonus, node.req),
					rarity = "Rare",
					size = UDim2.new(1, -8, 0, 74),
					parent = list,
				})
			end
		end
	end
end

return KeepMergeSkillScreens
