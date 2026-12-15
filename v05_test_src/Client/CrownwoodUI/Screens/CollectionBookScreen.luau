--!strict
-- CollectionBookScreen.luau
-- R21.4 Golden Slice: Front-Page 4-Column Royal Collection Book on warm parchment.
-- Every card displays a large 64px real uploaded painted PNG icon/portrait, vivid 6-rarity framing,
-- real Stage PNG badges (stage_1_bronze..stage_4_crown), and non-stretching Legendary crown crest.

local CrownwoodUI = script.Parent.Parent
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
	{ id = "Race_Human", name = "İnsan Krallığı", category = "Race", rarity = "Common", icon = "portrait_race_human", bonus = "<b>+%5</b> Tüm Üretim" },
	{ id = "Race_Dwarf", name = "Cüce Dağ Klanı", category = "Race", rarity = "Rare", icon = "portrait_race_dwarf", bonus = "<b>+%12</b> Taş & Demir" },
	{ id = "Race_Orc", name = "Ork Savaş Klanı", category = "Race", rarity = "Rare", icon = "portrait_race_orc", bonus = "<b>+%10</b> Ordu Saldırı" },
	{ id = "Race_HighElf", name = "Yüce Elf Meclisi", category = "Race", rarity = "Legendary", icon = "portrait_unit_ranged", bonus = "<b>+%18</b> Menzil & Büyü" },
	{ id = "King_Starter", name = "Genç Hükümdar", category = "King", rarity = "Common", icon = "unit_king", bonus = "<b>+%5</b> Kral Hasarı" },
	{ id = "King_Mythic_Aurelius", name = "Kral Aurelius", category = "King", rarity = "Mythic", icon = "portrait_king_aurelius", bonus = "<b>+%25</b> Krallık Gücü" },
	{ id = "StandardWorker", name = "Standart İşçi", category = "Worker", rarity = "Common", icon = "unit_worker", bonus = "<b>+%4</b> Toplama Hızı" },
	{ id = "Worker_Epic_Mason", name = "Usta Taşçı", category = "Worker", rarity = "Epic", icon = "bldg_quarry", bonus = "<b>+%15</b> İnşaat Hızı" },
	{ id = "StandardInfantry", name = "Standart Piyade", category = "Soldier", rarity = "Common", icon = "unit_infantry", bonus = "<b>+%5</b> Piyade Canı" },
	{ id = "Infantry_Legendary_Paladin", name = "Altın Paladin", category = "Soldier", rarity = "Legendary", icon = "portrait_unit_paladin", bonus = "<b>+%20</b> Zırh & Hasar" },
	{ id = "StandardCavalry", name = "Standart Süvari", category = "Soldier", rarity = "Uncommon", icon = "unit_cavalry", bonus = "<b>+%8</b> Süvari Hızı" },
	{ id = "StandardArcher", name = "Standart Okçu", category = "Soldier", rarity = "Uncommon", icon = "unit_archer", bonus = "<b>+%8</b> Kritik Şans" },
	{ id = "StandardMage", name = "Standart Büyücü", category = "Soldier", rarity = "Rare", icon = "unit_mage", bonus = "<b>+%12</b> Alan Hasarı" },
	{ id = "Building_RoyalGranary", name = "Kraliyet Ambarı", category = "BuildingVariant", rarity = "Epic", icon = "bldg_storage", bonus = "<b>+%15</b> Depo Tavanı" },
	{ id = "Equip_IronSword", name = "Dövme Demir Kılıç", category = "Equipment", rarity = "Uncommon", icon = "cmd_attack", bonus = "<b>+120</b> GS Saldırı" },
	{ id = "Equip_MythicCrown", name = "Ebedi Taç", category = "Equipment", rarity = "Mythic", icon = "stage_4_crown", bonus = "<b>+450</b> GS & Altın" },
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
	local equippedRace = tostring(collSnap.equippedRace or "Race_Human")
	local equippedKing = tostring(collSnap.equippedKing or "King_Starter")

	-- Top Category Filter Strip + Right Shard/Count Icon Pills
	local topRow = Instance.new("Frame")
	topRow.Size = UDim2.new(1, 0, 0, 38)
	topRow.BackgroundTransparency = 1
	topRow.ZIndex = 5
	topRow.Parent = body

	local filterHolder = Instance.new("Frame")
	filterHolder.Size = UDim2.new(1, -240, 1, 0)
	filterHolder.BackgroundTransparency = 1
	filterHolder.ZIndex = 5
	filterHolder.Parent = topRow
	local fl = Instance.new("UIListLayout")
	fl.FillDirection = Enum.FillDirection.Horizontal
	fl.Padding = UDim.new(0, 6)
	fl.VerticalAlignment = Enum.VerticalAlignment.Center
	fl.Parent = filterHolder

	for _, c in ipairs(CATEGORIES) do
		Components.CreateButton({
			text = c.label,
			variant = if filter == c.key then "Primary" else "Secondary",
			size = UDim2.fromOffset(86, 34),
			onClick = function() callbacks.onSelectFilter(c.key) end,
			parent = filterHolder,
		})
	end

	local statHolder = Instance.new("Frame")
	statHolder.Size = UDim2.fromOffset(230, 34)
	statHolder.Position = UDim2.new(1, -230, 0, 2)
	statHolder.BackgroundTransparency = 1
	statHolder.ZIndex = 6
	statHolder.Parent = topRow
	local sl = Instance.new("UIListLayout")
	sl.FillDirection = Enum.FillDirection.Horizontal
	sl.HorizontalAlignment = Enum.HorizontalAlignment.Right
	sl.VerticalAlignment = Enum.VerticalAlignment.Center
	sl.Padding = UDim.new(0, 8)
	sl.Parent = statHolder

	Components.CreateIconPill({
		iconAssetId = "res_shard",
		text = Theme.FormatNumber(snap.shards or 0),
		bgHex = "#3A224F",
		borderHex = "#B975F5",
		textHex = "#FFFFFF",
		textStrokeHex = "#1F0E2E",
		height = 30,
		parent = statHolder,
	})
	Components.CreateIconPill({
		iconAssetId = "sys_collection",
		text = string.format("%d / %d", tonumber(collSnap.ownedCount) or 4, #SAMPLE_CATALOG_META),
		bgHex = "#3B2212",
		borderHex = "#E5A324",
		textHex = "#FFFFFF",
		textStrokeHex = "#1A0F08",
		height = 30,
		parent = statHolder,
	})

	-- Responsive 4-column visual Collectible Card Grid (202x204 cards with 72px pedestals, sunburst & badges)
	local grid = Components.CreateGrid(body, UDim2.fromOffset(202, 204), UDim2.fromOffset(14, 18), UDim2.new(1, 0, 1, -46), UDim2.fromOffset(0, 44))
	for _, item in ipairs(SAMPLE_CATALOG_META) do
		if filter == "All" or item.category == filter then
			local ownedEntry = ownedMap[item.id]
			local isOwned = ownedEntry ~= nil and ownedEntry.owned == true
			local isEquipped = isOwned and (item.id == equippedRace or item.id == equippedKing)
			local stage = if isOwned then (tonumber(ownedEntry.stage) or 1) else nil
			local card = Components.CreateRarityCard({
				name = "Coll_" .. item.id,
				title = item.name,
				subtitle = if isOwned then item.bonus else ("Kilitli · " .. item.bonus),
				richSubtitle = true,
				rarity = item.rarity,
				stage = stage,
				iconAssetId = item.icon,
				iconSize = 72,
				layoutMode = "Vertical",
				size = UDim2.fromOffset(202, 204),
				locked = not isOwned,
				equipped = isEquipped,
				parent = grid,
			})
			if isEquipped then
				local eqBtn = Components.CreateButton({
					text = "Kuşanıldı",
					variant = "Primary",
					disabled = false,
					size = UDim2.fromOffset(112, 30),
					position = UDim2.new(0.5, -56, 1, -36),
					parent = card,
				})
				eqBtn.Active = false
			elseif isOwned and (item.category == "Race" or item.category == "King") then
				Components.CreateButton({
					text = "Kuşan",
					variant = "Confirm",
					size = UDim2.fromOffset(112, 30),
					position = UDim2.new(0.5, -56, 1, -36),
					onClick = function()
						callbacks.onDispatch("SwapRaceOrKing", { kind = item.category, itemId = item.id })
					end,
					parent = card,
				})
			end
		end
	end

	Components.AnimateGridStagger(grid)
end

return CollectionBookScreen
