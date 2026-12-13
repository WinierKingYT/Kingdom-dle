--!strict
-- WorldRaidBossDungeonScreens.luau
-- R21 (§31–§34): Royal Cartography World Map & 3-State Fog (Keşfedilmemiş / Son Bilinen /
-- Aktif Görüş — strictly server-authoritative), Conquest & External Camp, Raid & Defense,
-- World Boss & Ancient Citadel, and 10-Floor Vertical Dungeon Path (Mini-Boss F5, Main Boss F10, Sweep).

local CrownwoodUI = script.Parent.Parent
local Tokens = require(CrownwoodUI:WaitForChild("DesignTokens"))
local Theme = require(CrownwoodUI:WaitForChild("Theme"))
local Components = require(CrownwoodUI:WaitForChild("Components"))

local WorldRaidBossDungeonScreens = {}

function WorldRaidBossDungeonScreens.Render(
	body: Frame,
	snap: { [string]: any },
	subTab: string?,
	callbacks: {
		onSelectSub: (string) -> (),
		onDispatch: (string, { [string]: any }) -> (),
	}
)
	local activeSub = subTab or "Map"
	local subRow = Instance.new("Frame")
	subRow.Size = UDim2.new(1, 0, 0, 32)
	subRow.BackgroundTransparency = 1
	subRow.Parent = body
	local sl = Instance.new("UIListLayout")
	sl.FillDirection = Enum.FillDirection.Horizontal
	sl.Padding = UDim.new(0, 6)
	sl.Parent = subRow

	for _, t in ipairs({
		{ k = "Map", l = "Harita & Fetih" },
		{ k = "Raid", l = "Raid & Savunma" },
		{ k = "Events", l = "Boss & Hisar" },
		{ k = "Dungeon", l = "Zindan (1-10)" },
	}) do
		Components.CreateButton({
			text = t.l,
			variant = if activeSub == t.k then "Primary" else "Secondary",
			size = UDim2.fromOffset(130, 28),
			onClick = function() callbacks.onSelectSub(t.k) end,
			parent = subRow,
		})
	end

	local content = Instance.new("Frame")
	content.Size = UDim2.new(1, 0, 1, -42)
	content.Position = UDim2.fromOffset(0, 40)
	content.BackgroundTransparency = 1
	content.Parent = body

	if activeSub == "Map" then
		local kingCid = tostring(snap.kingChunkId or "c_0_0")
		local xs, zs = string.match(kingCid, "^c_(%-?%d+)_(%-?%d+)$")
		local cx, cz = tonumber(xs) or 0, tonumber(zs) or 0

		local mapBox = Instance.new("TextLabel")
		mapBox.Size = UDim2.new(1, 0, 0, 118)
		mapBox.BackgroundColor3 = Theme.Color(Tokens.HEX.Parchment)
		mapBox.Font = Enum.Font.SourceSansSemibold
		mapBox.TextSize = 13
		mapBox.TextColor3 = Theme.Color(Tokens.HEX.TextDark)
		mapBox.TextXAlignment = Enum.TextXAlignment.Left
		mapBox.TextYAlignment = Enum.TextYAlignment.Top
		mapBox.TextWrapped = true
		mapBox.Text = string.format(
			"  Kraliyet Haritacılığı (9x9 Dinamik Dünya) — Kral Konumu: %s | Köy: %s\n" ..
			"  Sis Durumları: [Keşfedilmemiş] · [Son Bilinen] · [Aktif Görüş] (Sunucu yetkilidir)\n" ..
			"  Hareket adım kapılıdır (tek seferde en fazla 1 komşu chunk). Kadim Hisar merkezde (c_0_0).",
			kingCid,
			tostring(snap.villageChunkId or "c_0_0")
		)
		mapBox.Parent = content
		local mc = Instance.new("UICorner")
		mc.CornerRadius = UDim.new(0, 6)
		mc.Parent = mapBox

		local navRow = Instance.new("Frame")
		navRow.Size = UDim2.new(1, 0, 0, 40)
		navRow.Position = UDim2.fromOffset(0, 128)
		navRow.BackgroundTransparency = 1
		navRow.Parent = content
		local nl = Instance.new("UIListLayout")
		nl.FillDirection = Enum.FillDirection.Horizontal
		nl.Padding = UDim.new(0, 6)
		nl.Parent = navRow

		Components.CreateButton({
			text = "Kuzey (+Z)",
			variant = "Secondary",
			size = UDim2.fromOffset(90, 34),
			onClick = function() callbacks.onDispatch("ExploreMove", { toChunkId = "c_" .. tostring(cx) .. "_" .. tostring(cz + 1) }) end,
			parent = navRow,
		})
		Components.CreateButton({
			text = "Güney (-Z)",
			variant = "Secondary",
			size = UDim2.fromOffset(90, 34),
			onClick = function() callbacks.onDispatch("ExploreMove", { toChunkId = "c_" .. tostring(cx) .. "_" .. tostring(cz - 1) }) end,
			parent = navRow,
		})
		Components.CreateButton({
			text = "Doğu (+X)",
			variant = "Secondary",
			size = UDim2.fromOffset(90, 34),
			onClick = function() callbacks.onDispatch("ExploreMove", { toChunkId = "c_" .. tostring(cx + 1) .. "_" .. tostring(cz) }) end,
			parent = navRow,
		})
		Components.CreateButton({
			text = "Batı (-X)",
			variant = "Secondary",
			size = UDim2.fromOffset(90, 34),
			onClick = function() callbacks.onDispatch("ExploreMove", { toChunkId = "c_" .. tostring(cx - 1) .. "_" .. tostring(cz) }) end,
			parent = navRow,
		})
		Components.CreateButton({
			text = "Dış Kamp Kur",
			variant = "Confirm",
			size = UDim2.fromOffset(118, 34),
			onClick = function() callbacks.onDispatch("BuildExternal", { chunkId = kingCid, structureType = "ExternalCamp" }) end,
			parent = navRow,
		})
	elseif activeSub == "Raid" then
		local def = snap.defense or {}
		local rBox = Instance.new("TextLabel")
		rBox.Size = UDim2.new(1, 0, 0, 110)
		rBox.BackgroundColor3 = Theme.Color(Tokens.HEX.WalnutMid)
		rBox.Font = Enum.Font.SourceSansBold
		rBox.TextSize = 14
		rBox.TextColor3 = Theme.Color(Tokens.HEX.TextLight)
		rBox.TextWrapped = true
		rBox.Text = string.format(
			"  Savunma & Raid Durumu: %s | Sur Seviyesi: %d\n  Çevrimdışı oyunculara yeni raid başlatılmaz; Merge sonrası 10dk koruma aktiftir.",
			tostring(def.activeRaidState or "Barış"),
			tonumber(def.wallLevel) or 0
		)
		rBox.Parent = content
		local rc = Instance.new("UICorner")
		rc.CornerRadius = UDim.new(0, 6)
		rc.Parent = rBox
	elseif activeSub == "Events" then
		local we = snap.worldEvents or {}
		Components.CreateRarityCard({
			title = "Dünya Bossu & Kadim Hisar (c_0_0)",
			subtitle = string.format("Boss: %s | Kadim Hisar Sahibi: %s | Her 30dk yeni fetih yarışı",
				if we.bossActive then "Aktif" else "Bekleniyor",
				if we.citadelOwnerUserId then ("Oyuncu #" .. tostring(we.citadelOwnerUserId)) else "Tarafsız"
			),
			rarity = "Legendary",
			size = UDim2.new(1, 0, 0, 96),
			parent = content,
		})
		Components.CreateButton({
			text = "Boss Doğumu Kontrol",
			variant = "Primary",
			size = UDim2.fromOffset(170, 34),
			position = UDim2.fromOffset(0, 108),
			onClick = function() callbacks.onDispatch("BossOrCitadelAction", { subAction = "RollBoss", chunkId = "c_0_0" }) end,
			parent = content,
		})
		Components.CreateButton({
			text = "Hisar Yarışı Başlat",
			variant = "Tab",
			size = UDim2.fromOffset(160, 34),
			position = UDim2.fromOffset(180, 108),
			onClick = function() callbacks.onDispatch("BossOrCitadelAction", { subAction = "StartCitadel" }) end,
			parent = content,
		})
	else
		-- 10-Floor Dungeon Path (§34)
		local list = Components.CreateScrollList(content, UDim2.fromScale(1, 1))
		for floor = 1, 10 do
			local tag = if floor == 10 then " [ANA BOSS]" elseif floor == 5 then " [MİNİ BOSS]" else ""
			local rarity = if floor == 10 then "Mythic" elseif floor == 5 then "Epic" elseif floor >= 7 then "Rare" else "Common"
			local card = Components.CreateRarityCard({
				title = string.format("Kat %d%s", floor, tag),
				subtitle = string.format("Ücretsiz sınırsız deneme · İlk temizleme + Tekrar ödülü · Günlük 5 Sweep"),
				rarity = rarity,
				size = UDim2.new(1, -8, 0, 68),
				parent = list,
			})
			Components.CreateButton({
				text = "Gir",
				variant = "Confirm",
				size = UDim2.fromOffset(64, 28),
				position = UDim2.new(1, -142, 0.5, -14),
				onClick = function() callbacks.onDispatch("DungeonAction", { subAction = "Start", floor = floor }) end,
				parent = card,
			})
			Components.CreateButton({
				text = "Sweep",
				variant = "Secondary",
				size = UDim2.fromOffset(68, 28),
				position = UDim2.new(1, -72, 0.5, -14),
				onClick = function() callbacks.onDispatch("DungeonAction", { subAction = "Sweep", floor = floor }) end,
				parent = card,
			})
		end
	end
end

return WorldRaidBossDungeonScreens
