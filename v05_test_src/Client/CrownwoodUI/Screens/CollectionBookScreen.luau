--!strict
-- CollectionBookScreen.luau
-- R21 (§28): Royal Collection Book (6 categories: Irklar, Krallar, İşçiler, Askerler,
-- Bina Varyantları, Ekipman; filters; 6-rarity distinct frames + 4-stage crests; Shard info).

local CrownwoodUI = script.Parent.Parent
local Tokens = require(CrownwoodUI:WaitForChild("DesignTokens"))
local Theme = require(CrownwoodUI:WaitForChild("Theme"))
local Components = require(CrownwoodUI:WaitForChild("Components"))

local CollectionBookScreen = {}

local CATEGORIES = {
	{ key = "All", label = "Tümü" },
	{ key = "Race", label = "Irklar" },
	{ key = "King", label = "Krallar" },
	{ key = "Worker", label = "İşçiler" },
	{ key = "Soldier", label = "Askerler" },
	{ key = "BuildingVariant", label = "Binalar" },
	{ key = "Equipment", label = "Ekipman" },
}

local SAMPLE_CATALOG_META = {
	{ id = "Race_Human", name = "İnsan Krallığı", category = "Race", rarity = "Common" },
	{ id = "Race_Dwarf", name = "Cüce Dağ Klanı", category = "Race", rarity = "Rare" },
	{ id = "Race_Orc", name = "Ork Savaş Klanı", category = "Race", rarity = "Rare" },
	{ id = "Race_HighElf", name = "Yüce Elf Meclisi", category = "Race", rarity = "Legendary" },
	{ id = "King_Starter", name = "Genç Hükümdar", category = "King", rarity = "Common" },
	{ id = "King_Mythic_Aurelius", name = "Kral Aurelius", category = "King", rarity = "Mythic" },
	{ id = "StandardWorker", name = "Standart İşçi", category = "Worker", rarity = "Common" },
	{ id = "Worker_Epic_Mason", name = "Usta Taşçı", category = "Worker", rarity = "Epic" },
	{ id = "StandardInfantry", name = "Standart Piyade", category = "Soldier", rarity = "Common" },
	{ id = "Infantry_Legendary_Paladin", name = "Altın Paladin", category = "Soldier", rarity = "Legendary" },
	{ id = "StandardCavalry", name = "Standart Süvari", category = "Soldier", rarity = "Uncommon" },
	{ id = "StandardArcher", name = "Standart Okçu", category = "Soldier", rarity = "Uncommon" },
	{ id = "StandardMage", name = "Standart Büyücü", category = "Soldier", rarity = "Rare" },
	{ id = "Building_RoyalGranary", name = "Kraliyet Ambarı", category = "BuildingVariant", rarity = "Epic" },
	{ id = "Equip_IronSword", name = "Dövme Demir Kılıç", category = "Equipment", rarity = "Uncommon" },
	{ id = "Equip_MythicCrown", name = "Ebedi Taç", category = "Equipment", rarity = "Mythic" },
}

function CollectionBookScreen.Render(
	body: Frame,
	snap: { [string]: any },
	activeFilter: string?,
	callbacks: {
		onSelectFilter: (string) -> (),
		onDispatch: (string, { [string]: any }) -> (),
	}
)
	local filter = activeFilter or "All"
	local collSnap = snap.collection or {}
	local ownedMap = collSnap.items or {}

	local filterRow = Instance.new("Frame")
	filterRow.Size = UDim2.new(1, 0, 0, 32)
	filterRow.BackgroundTransparency = 1
	filterRow.Parent = body
	local fl = Instance.new("UIListLayout")
	fl.FillDirection = Enum.FillDirection.Horizontal
	fl.Padding = UDim.new(0, 4)
	fl.Parent = filterRow

	for _, c in ipairs(CATEGORIES) do
		Components.CreateButton({
			text = c.label,
			variant = if filter == c.key then "Primary" else "Secondary",
			size = UDim2.fromOffset(78, 28),
			onClick = function() callbacks.onSelectFilter(c.key) end,
			parent = filterRow,
		})
	end

	local shardLbl = Instance.new("TextLabel")
	shardLbl.Size = UDim2.new(1, 0, 0, 22)
	shardLbl.Position = UDim2.fromOffset(0, 36)
	shardLbl.BackgroundTransparency = 1
	shardLbl.Font = Enum.Font.SourceSansBold
	shardLbl.TextSize = 13
	shardLbl.TextColor3 = Theme.Color(Tokens.HEX.AgedGoldBright)
	shardLbl.TextXAlignment = Enum.TextXAlignment.Left
	shardLbl.Text = string.format("Shard Bakiyesi: %s | Sahip Olunan: %d / %d", Theme.FormatNumber(snap.shards or 0), tonumber(collSnap.ownedCount) or 4, #SAMPLE_CATALOG_META)
	shardLbl.Parent = body

	local list = Components.CreateScrollList(body, UDim2.new(1, 0, 1, -64), UDim2.fromOffset(0, 62))
	for _, item in ipairs(SAMPLE_CATALOG_META) do
		if filter == "All" or item.category == filter then
			local ownedEntry = ownedMap[item.id]
			local isOwned = ownedEntry ~= nil and ownedEntry.owned == true
			local stage = if isOwned then (tonumber(ownedEntry.stage) or 1) else 1
			local card = Components.CreateRarityCard({
				name = "Coll_" .. item.id,
				title = item.name,
				subtitle = string.format("Kategori: %s | %s", item.category, if isOwned then ("Sahip · Çağ " .. tostring(stage)) else "Kilitli"),
				rarity = item.rarity,
				stage = if isOwned then stage else nil,
				size = UDim2.new(1, -8, 0, 74),
				locked = not isOwned,
				parent = list,
			})
			if isOwned and (item.category == "Race" or item.category == "King") then
				Components.CreateButton({
					text = "Kuşan",
					variant = "Confirm",
					size = UDim2.fromOffset(84, 28),
					position = UDim2.new(1, -94, 0.5, -14),
					onClick = function()
						callbacks.onDispatch("SwapRaceOrKing", { kind = item.category, itemId = item.id })
					end,
					parent = card,
				})
			end
		end
	end
end

return CollectionBookScreen
