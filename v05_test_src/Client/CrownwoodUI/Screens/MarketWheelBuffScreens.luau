--!strict
-- MarketWheelBuffScreens.luau
-- R21 (§29, §30, §35): Distinct Gold & Royal Wheels (wood/bronze vs royal blue/gold, separate
-- pity meters, real odds, server-authoritative spin, paid buttons disabled), Resource & 5-Min RNG
-- Market, Online Potions/Buffs bar, and Pending Rewards Chest with partial-claim support.

local CrownwoodUI = script.Parent.Parent
local Tokens = require(CrownwoodUI:WaitForChild("DesignTokens"))
local Theme = require(CrownwoodUI:WaitForChild("Theme"))
local Components = require(CrownwoodUI:WaitForChild("Components"))

local MarketWheelBuffScreens = {}

function MarketWheelBuffScreens.Render(
	body: Frame,
	snap: { [string]: any },
	subTab: string?,
	callbacks: {
		onSelectSub: (string) -> (),
		onDispatch: (string, { [string]: any }) -> (),
	}
)
	local activeSub = subTab or "Market"
	local subRow = Instance.new("Frame")
	subRow.Size = UDim2.new(1, 0, 0, 32)
	subRow.BackgroundTransparency = 1
	subRow.Parent = body
	local sl = Instance.new("UIListLayout")
	sl.FillDirection = Enum.FillDirection.Horizontal
	sl.Padding = UDim.new(0, 6)
	sl.Parent = subRow

	for _, t in ipairs({
		{ k = "Market", l = "Pazar & RNG" },
		{ k = "Wheels", l = "Altın & Kraliyet Çarkı" },
		{ k = "Buffs", l = "İksir & Buff" },
		{ k = "Pending", l = "Bekleyen Ödüller" },
	}) do
		Components.CreateButton({
			text = t.l,
			variant = if activeSub == t.k then "Primary" else "Secondary",
			size = UDim2.fromOffset(132, 28),
			onClick = function() callbacks.onSelectSub(t.k) end,
			parent = subRow,
		})
	end

	local content = Instance.new("Frame")
	content.Size = UDim2.new(1, 0, 1, -42)
	content.Position = UDim2.fromOffset(0, 40)
	content.BackgroundTransparency = 1
	content.Parent = body

	local mkt = snap.market or {}

	if activeSub == "Market" then
		local info = Instance.new("TextLabel")
		info.Size = UDim2.new(1, 0, 0, 46)
		info.BackgroundColor3 = Theme.Color(Tokens.HEX.Parchment)
		info.Font = Enum.Font.SourceSansBold
		info.TextSize = 13
		info.TextColor3 = Theme.Color(Tokens.HEX.TextDark)
		info.Text = string.format("  Saatlik Kaynak Pazarı (Fiyat Dönemi: #%d)  |  5 Dk RNG Dükkanı (Stok: #%d)", tonumber(mkt.priceEpoch) or 0, tonumber(mkt.stockEpoch) or 0)
		info.TextXAlignment = Enum.TextXAlignment.Left
		info.Parent = content
		local ic = Instance.new("UICorner")
		ic.CornerRadius = UDim.new(0, 6)
		ic.Parent = info

		local list = Components.CreateScrollList(content, UDim2.new(1, 0, 1, -54), UDim2.fromOffset(0, 52))
		for _, resName in ipairs({ "Wood", "Stone", "Food", "Iron" }) do
			local card = Components.CreateRarityCard({
				title = resName .. " Ticareti",
				subtitle = "Sunucu otoriteli saatlik alış/satış fiyatı (arbitraj korumalı %15 makas)",
				rarity = "Common",
				size = UDim2.new(1, -8, 0, 68),
				parent = list,
			})
			Components.CreateButton({
				text = "20 Al",
				variant = "Confirm",
				size = UDim2.fromOffset(76, 28),
				position = UDim2.new(1, -164, 0.5, -14),
				onClick = function() callbacks.onDispatch("MarketOrWheelOrPotion", { subAction = "Trade", side = "Buy", resource = resName, quantity = 20 }) end,
				parent = card,
			})
			Components.CreateButton({
				text = "20 Sat",
				variant = "Secondary",
				size = UDim2.fromOffset(76, 28),
				position = UDim2.new(1, -82, 0.5, -14),
				onClick = function() callbacks.onDispatch("MarketOrWheelOrPotion", { subAction = "Trade", side = "Sell", resource = resName, quantity = 20 }) end,
				parent = card,
			})
		end
	elseif activeSub == "Wheels" then
		-- Gold Wheel (Wood & Bronze) vs Royal Wheel (Royal Blue & Aged Gold) — distinct visual identity (§29)
		local gwCard = Components.CreateRarityCard({
			title = "Altın Çarkı (Ahşap & Bronz — 250 Altın)",
			subtitle = string.format("Pity: %d / 20 (Garantili Destansı) | Olasılıklar: Sıradan %%45, Sıra Dışı %%25, Nadir %%28, Destansı %%2", tonumber(mkt.goldWheelPity) or 0),
			rarity = "Uncommon",
			size = UDim2.new(1, 0, 0, 108),
			parent = content,
		})
		Components.CreateButton({
			text = "Altın Çark Çevir",
			variant = "Primary",
			size = UDim2.fromOffset(148, 34),
			position = UDim2.new(1, -158, 1, -42),
			onClick = function() callbacks.onDispatch("MarketOrWheelOrPotion", { subAction = "Spin", wheelType = "GoldWheel" }) end,
			parent = gwCard,
		})

		local rwCard = Components.CreateRarityCard({
			title = "Kraliyet Çarkı (Kraliyet Mavisi & Eskitilmiş Altın)",
			subtitle = string.format("Pity: %d / 10 (Garantili Efsanevi/Mitik) | Günlük 1 ücretsiz hak · Ücretli satış KAPALI", tonumber(mkt.royalWheelPity) or 0),
			rarity = "Legendary",
			size = UDim2.new(1, 0, 0, 108),
			parent = content,
		})
		rwCard.Position = UDim2.fromOffset(0, 118)
		Components.CreateButton({
			text = "Kraliyet Çarkı Çevir",
			variant = "Tab",
			size = UDim2.fromOffset(162, 34),
			position = UDim2.new(1, -172, 1, -42),
			onClick = function() callbacks.onDispatch("MarketOrWheelOrPotion", { subAction = "Spin", wheelType = "RoyalWheel" }) end,
			parent = rwCard,
		})
	elseif activeSub == "Buffs" then
		local list = Components.CreateScrollList(content, UDim2.fromScale(1, 1))
		for _, pot in ipairs({
			{ id = "Potion_Prod_T1", name = "Üretim İksiri (+%25, 10dk Online)", rarity = "Rare" },
			{ id = "Potion_Damage_T1", name = "Savaş İksiri T1 (+%15 Hasar, 10dk Online)", rarity = "Uncommon" },
			{ id = "Potion_Damage_T2", name = "Savaş İksiri T2 (+%30 Hasar, 10dk Online)", rarity = "Epic" },
		}) do
			local c = Components.CreateRarityCard({
				title = pot.name,
				subtitle = "Yalnız çevrimiçi süre işler; daha güçlü aynı kategori iksiri düşük olanı askıya alır.",
				rarity = pot.rarity,
				size = UDim2.new(1, -8, 0, 74),
				parent = list,
			})
			Components.CreateButton({
				text = "Kullan",
				variant = "Confirm",
				size = UDim2.fromOffset(92, 30),
				position = UDim2.new(1, -102, 0.5, -15),
				onClick = function() callbacks.onDispatch("MarketOrWheelOrPotion", { subAction = "UsePotion", buffId = pot.id }) end,
				parent = c,
			})
		end
	else
		-- Pending Rewards Chest (§35)
		local pendingCount = tonumber(snap.pendingRewardCount) or 0
		local box = Instance.new("TextLabel")
		box.Size = UDim2.new(1, 0, 0, 110)
		box.BackgroundColor3 = Theme.Color(Tokens.HEX.Parchment)
		box.Font = Enum.Font.SourceSansBold
		box.TextSize = 14
		box.TextColor3 = Theme.Color(Tokens.HEX.TextDark)
		box.TextWrapped = true
		box.Text = string.format(
			"  Bekleyen Özel Ödül Sandığı (%d / 50 Normal Kota)\n  Depo dolduğunda özel ödüller kaybolmaz; kısmi teslim desteklenir.\n  Shard, koleksiyon ve korumalı haklar Merge sırasında korunur.",
			pendingCount
		)
		box.Parent = content
		local bc = Instance.new("UICorner")
		bc.CornerRadius = UDim.new(0, 6)
		bc.Parent = box

		Components.CreateButton({
			text = if pendingCount > 0 then "İlk Bekleyen Ödülü Al" else "Bekleyen Ödül Yok",
			variant = if pendingCount > 0 then "Confirm" else "Locked",
			disabled = (pendingCount <= 0),
			size = UDim2.fromOffset(196, 36),
			position = UDim2.fromOffset(0, 122),
			onClick = function() callbacks.onDispatch("ClaimPendingReward", {}) end,
			parent = content,
		})
	end
end

return MarketWheelBuffScreens
