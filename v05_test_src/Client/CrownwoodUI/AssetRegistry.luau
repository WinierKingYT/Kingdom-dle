--!strict
-- AssetRegistry.luau
-- R21 Crownwood UI logical asset registry matching assets/ui/manifest.json.
-- IMPORTANT (§17): Zero fabricated rbxassetid:// values! Every entry starts with
-- robloxAssetId = "" (uploadStatus = "LocalSourceReady_NotUploadedToRoblox").
-- Once uploaded via Roblox Studio Asset Manager (Bulk Import of assets/ui/),
-- paste the real rbxassetid://<id> here or call AssetRegistry.BindUploadedIds(map).

local AssetRegistry = {}

export type AssetEntry = {
	assetId: string,
	category: string,
	sourcePath: string,
	width: number,
	height: number,
	robloxAssetId: string,
	uploadStatus: string,
	isNineSlice: boolean,
	sliceCenter: { number }?, -- { x0, y0, x1, y1 }
	sliceScale: number?,
}

local function entry(
	id: string,
	cat: string,
	path: string,
	w: number,
	h: number,
	isSlice: boolean?,
	sliceCenter: { number }?
): AssetEntry
	return {
		assetId = id,
		category = cat,
		sourcePath = path,
		width = w,
		height = h,
		robloxAssetId = "",
		uploadStatus = "LocalSourceReady_NotUploadedToRoblox",
		isNineSlice = isSlice == true,
		sliceCenter = sliceCenter,
		sliceScale = if isSlice then 1 else nil,
	}
end

AssetRegistry.ASSETS = {
	-- Panels (9-Slice)
	panel_wood_main = entry("panel_wood_main", "Panel", "assets/ui/panels/panel_wood_main.png", 256, 256, true, { 36, 36, 220, 220 }),
	panel_parchment_inner = entry("panel_parchment_inner", "Panel", "assets/ui/panels/panel_parchment_inner.png", 256, 256, true, { 32, 32, 224, 224 }),
	panel_iron_dark = entry("panel_iron_dark", "Panel", "assets/ui/panels/panel_iron_dark.png", 256, 256, true, { 32, 32, 224, 224 }),
	banner_header_royal = entry("banner_header_royal", "Panel", "assets/ui/panels/banner_header_royal.png", 256, 128, true, { 40, 20, 216, 108 }),
	tooltip_frame = entry("tooltip_frame", "Panel", "assets/ui/panels/tooltip_frame.png", 256, 128, true, { 24, 24, 232, 104 }),
	divider_ornate_gold = entry("divider_ornate_gold", "Panel", "assets/ui/panels/divider_ornate_gold.png", 256, 64, true, { 48, 12, 208, 52 }),

	-- Buttons (9-Slice)
	btn_primary_gold = entry("btn_primary_gold", "Button", "assets/ui/buttons/btn_primary_gold.png", 256, 128, true, { 32, 24, 224, 104 }),
	btn_secondary_wood = entry("btn_secondary_wood", "Button", "assets/ui/buttons/btn_secondary_wood.png", 256, 128, true, { 32, 24, 224, 104 }),
	btn_confirm_green = entry("btn_confirm_green", "Button", "assets/ui/buttons/btn_confirm_green.png", 256, 128, true, { 32, 24, 224, 104 }),
	btn_danger_crimson = entry("btn_danger_crimson", "Button", "assets/ui/buttons/btn_danger_crimson.png", 256, 128, true, { 32, 24, 224, 104 }),
	btn_locked_iron = entry("btn_locked_iron", "Button", "assets/ui/buttons/btn_locked_iron.png", 256, 128, true, { 32, 24, 224, 104 }),
	btn_tab_banner = entry("btn_tab_banner", "Button", "assets/ui/buttons/btn_tab_banner.png", 256, 128, true, { 32, 24, 224, 104 }),

	-- 6 Rarity Frames (9-Slice)
	rarity_common_iron = entry("rarity_common_iron", "RarityFrame", "assets/ui/rarity/rarity_common_iron.png", 256, 256, true, { 36, 36, 220, 220 }),
	rarity_uncommon_forest = entry("rarity_uncommon_forest", "RarityFrame", "assets/ui/rarity/rarity_uncommon_forest.png", 256, 256, true, { 36, 36, 220, 220 }),
	rarity_rare_cobalt = entry("rarity_rare_cobalt", "RarityFrame", "assets/ui/rarity/rarity_rare_cobalt.png", 256, 256, true, { 36, 36, 220, 220 }),
	rarity_epic_amethyst = entry("rarity_epic_amethyst", "RarityFrame", "assets/ui/rarity/rarity_epic_amethyst.png", 256, 256, true, { 36, 36, 220, 220 }),
	rarity_legendary_gold = entry("rarity_legendary_gold", "RarityFrame", "assets/ui/rarity/rarity_legendary_gold.png", 256, 256, true, { 40, 40, 216, 216 }),
	rarity_legendary_crown_crest = entry("rarity_legendary_crown_crest", "RarityCrest", "assets/ui/rarity/rarity_legendary_crown_crest.png", 128, 64, false),
	rarity_mythic_astral = entry("rarity_mythic_astral", "RarityFrame", "assets/ui/rarity/rarity_mythic_astral.png", 256, 256, true, { 44, 44, 212, 212 }),

	-- 4 Collection Stage Badges
	stage_1_bronze = entry("stage_1_bronze", "StageBadge", "assets/ui/badges/stage_1_bronze.png", 128, 128, false),
	stage_2_silver = entry("stage_2_silver", "StageBadge", "assets/ui/badges/stage_2_silver.png", 128, 128, false),
	stage_3_gold = entry("stage_3_gold", "StageBadge", "assets/ui/badges/stage_3_gold.png", 128, 128, false),
	stage_4_crown = entry("stage_4_crown", "StageBadge", "assets/ui/badges/stage_4_crown.png", 128, 128, false),

	-- 6 Resource Icons
	res_wood = entry("res_wood", "ResourceIcon", "assets/ui/icons/resources/res_wood.png", 128, 128, false),
	res_stone = entry("res_stone", "ResourceIcon", "assets/ui/icons/resources/res_stone.png", 128, 128, false),
	res_food = entry("res_food", "ResourceIcon", "assets/ui/icons/resources/res_food.png", 128, 128, false),
	res_gold = entry("res_gold", "ResourceIcon", "assets/ui/icons/resources/res_gold.png", 128, 128, false),
	res_iron = entry("res_iron", "ResourceIcon", "assets/ui/icons/resources/res_iron.png", 128, 128, false),
	res_shard = entry("res_shard", "ResourceIcon", "assets/ui/icons/resources/res_shard.png", 128, 128, false),

	-- 16 Building Icons
	bldg_keep = entry("bldg_keep", "BuildingIcon", "assets/ui/icons/buildings/bldg_keep.png", 128, 128, false),
	bldg_house = entry("bldg_house", "BuildingIcon", "assets/ui/icons/buildings/bldg_house.png", 128, 128, false),
	bldg_lumber_yard = entry("bldg_lumber_yard", "BuildingIcon", "assets/ui/icons/buildings/bldg_lumber_yard.png", 128, 128, false),
	bldg_quarry = entry("bldg_quarry", "BuildingIcon", "assets/ui/icons/buildings/bldg_quarry.png", 128, 128, false),
	bldg_farm = entry("bldg_farm", "BuildingIcon", "assets/ui/icons/buildings/bldg_farm.png", 128, 128, false),
	bldg_iron_mine = entry("bldg_iron_mine", "BuildingIcon", "assets/ui/icons/buildings/bldg_iron_mine.png", 128, 128, false),
	bldg_storage = entry("bldg_storage", "BuildingIcon", "assets/ui/icons/buildings/bldg_storage.png", 128, 128, false),
	bldg_barracks = entry("bldg_barracks", "BuildingIcon", "assets/ui/icons/buildings/bldg_barracks.png", 128, 128, false),
	bldg_stable = entry("bldg_stable", "BuildingIcon", "assets/ui/icons/buildings/bldg_stable.png", 128, 128, false),
	bldg_archery_range = entry("bldg_archery_range", "BuildingIcon", "assets/ui/icons/buildings/bldg_archery_range.png", 128, 128, false),
	bldg_mage_academy = entry("bldg_mage_academy", "BuildingIcon", "assets/ui/icons/buildings/bldg_mage_academy.png", 128, 128, false),
	bldg_archer_tower = entry("bldg_archer_tower", "BuildingIcon", "assets/ui/icons/buildings/bldg_archer_tower.png", 128, 128, false),
	bldg_mage_tower = entry("bldg_mage_tower", "BuildingIcon", "assets/ui/icons/buildings/bldg_mage_tower.png", 128, 128, false),
	bldg_wall_gate = entry("bldg_wall_gate", "BuildingIcon", "assets/ui/icons/buildings/bldg_wall_gate.png", 128, 128, false),
	bldg_monument = entry("bldg_monument", "BuildingIcon", "assets/ui/icons/buildings/bldg_monument.png", 128, 128, false),
	bldg_external_camp = entry("bldg_external_camp", "BuildingIcon", "assets/ui/icons/buildings/bldg_external_camp.png", 128, 128, false),

	-- 16 Unit, Command & Formation Icons
	unit_worker = entry("unit_worker", "UnitIcon", "assets/ui/icons/units/unit_worker.png", 128, 128, false),
	unit_infantry = entry("unit_infantry", "UnitIcon", "assets/ui/icons/units/unit_infantry.png", 128, 128, false),
	unit_cavalry = entry("unit_cavalry", "UnitIcon", "assets/ui/icons/units/unit_cavalry.png", 128, 128, false),
	unit_archer = entry("unit_archer", "UnitIcon", "assets/ui/icons/units/unit_archer.png", 128, 128, false),
	unit_mage = entry("unit_mage", "UnitIcon", "assets/ui/icons/units/unit_mage.png", 128, 128, false),
	unit_king = entry("unit_king", "UnitIcon", "assets/ui/icons/units/unit_king.png", 128, 128, false),
	cmd_move = entry("cmd_move", "CommandIcon", "assets/ui/icons/units/cmd_move.png", 128, 128, false),
	cmd_attack = entry("cmd_attack", "CommandIcon", "assets/ui/icons/units/cmd_attack.png", 128, 128, false),
	cmd_defend = entry("cmd_defend", "CommandIcon", "assets/ui/icons/units/cmd_defend.png", 128, 128, false),
	cmd_hold = entry("cmd_hold", "CommandIcon", "assets/ui/icons/units/cmd_hold.png", 128, 128, false),
	cmd_return = entry("cmd_return", "CommandIcon", "assets/ui/icons/units/cmd_return.png", 128, 128, false),
	cmd_capture = entry("cmd_capture", "CommandIcon", "assets/ui/icons/units/cmd_capture.png", 128, 128, false),
	form_balanced = entry("form_balanced", "FormationIcon", "assets/ui/icons/units/form_balanced.png", 128, 128, false),
	form_defensive = entry("form_defensive", "FormationIcon", "assets/ui/icons/units/form_defensive.png", 128, 128, false),
	form_offensive = entry("form_offensive", "FormationIcon", "assets/ui/icons/units/form_offensive.png", 128, 128, false),
	form_scattered = entry("form_scattered", "FormationIcon", "assets/ui/icons/units/form_scattered.png", 128, 128, false),

	-- 16 System & Potion Icons
	sys_skill_tree = entry("sys_skill_tree", "SystemIcon", "assets/ui/icons/system/sys_skill_tree.png", 128, 128, false),
	sys_merge = entry("sys_merge", "SystemIcon", "assets/ui/icons/system/sys_merge.png", 128, 128, false),
	sys_boss = entry("sys_boss", "SystemIcon", "assets/ui/icons/system/sys_boss.png", 128, 128, false),
	sys_citadel = entry("sys_citadel", "SystemIcon", "assets/ui/icons/system/sys_citadel.png", 128, 128, false),
	sys_dungeon = entry("sys_dungeon", "SystemIcon", "assets/ui/icons/system/sys_dungeon.png", 128, 128, false),
	sys_market = entry("sys_market", "SystemIcon", "assets/ui/icons/system/sys_market.png", 128, 128, false),
	sys_wheel = entry("sys_wheel", "SystemIcon", "assets/ui/icons/system/sys_wheel.png", 128, 128, false),
	sys_collection = entry("sys_collection", "SystemIcon", "assets/ui/icons/system/sys_collection.png", 128, 128, false),
	sys_achievement = entry("sys_achievement", "SystemIcon", "assets/ui/icons/system/sys_achievement.png", 128, 128, false),
	sys_daily = entry("sys_daily", "SystemIcon", "assets/ui/icons/system/sys_daily.png", 128, 128, false),
	sys_ranking = entry("sys_ranking", "SystemIcon", "assets/ui/icons/system/sys_ranking.png", 128, 128, false),
	sys_arena = entry("sys_arena", "SystemIcon", "assets/ui/icons/system/sys_arena.png", 128, 128, false),
	potion_prod = entry("potion_prod", "PotionIcon", "assets/ui/icons/system/potion_prod.png", 128, 128, false),
	potion_combat = entry("potion_combat", "PotionIcon", "assets/ui/icons/system/potion_combat.png", 128, 128, false),
	potion_build = entry("potion_build", "PotionIcon", "assets/ui/icons/system/potion_build.png", 128, 128, false),
	sys_pending_chest = entry("sys_pending_chest", "SystemIcon", "assets/ui/icons/system/sys_pending_chest.png", 128, 128, false),

	-- Wheels & Portraits
	wheel_gold_frame = entry("wheel_gold_frame", "Wheel", "assets/ui/cards/wheel_gold_frame.png", 256, 256, false),
	wheel_royal_frame = entry("wheel_royal_frame", "Wheel", "assets/ui/cards/wheel_royal_frame.png", 256, 256, false),
	wheel_pointer_crest = entry("wheel_pointer_crest", "Wheel", "assets/ui/cards/wheel_pointer_crest.png", 128, 128, false),
	portrait_king_aurelius = entry("portrait_king_aurelius", "Portrait", "assets/ui/portraits/portrait_king_aurelius.png", 256, 256, false),
	portrait_race_human = entry("portrait_race_human", "Portrait", "assets/ui/portraits/portrait_race_human.png", 256, 256, false),
	portrait_race_dwarf = entry("portrait_race_dwarf", "Portrait", "assets/ui/portraits/portrait_race_dwarf.png", 256, 256, false),
	portrait_race_orc = entry("portrait_race_orc", "Portrait", "assets/ui/portraits/portrait_race_orc.png", 256, 256, false),
	portrait_unit_paladin = entry("portrait_unit_paladin", "Portrait", "assets/ui/portraits/portrait_unit_paladin.png", 256, 256, false),
	portrait_unit_ranged = entry("portrait_unit_ranged", "Portrait", "assets/ui/portraits/portrait_unit_ranged.png", 256, 256, false),

	-- R21.4b Textures, Effects, Ornaments & Status Badges (10 assets -> 96 total)
	tex_wood_grain_tile = entry("tex_wood_grain_tile", "Texture", "assets/ui/ornaments/tex_wood_grain_tile.png", 256, 256, false),
	tex_parchment_tile = entry("tex_parchment_tile", "Texture", "assets/ui/ornaments/tex_parchment_tile.png", 256, 256, false),
	fx_sunburst_halo = entry("fx_sunburst_halo", "Effect", "assets/ui/ornaments/fx_sunburst_halo.png", 256, 256, false),
	fx_rarity_sparkle = entry("fx_rarity_sparkle", "Effect", "assets/ui/ornaments/fx_rarity_sparkle.png", 128, 128, false),
	orn_corner_gold = entry("orn_corner_gold", "Ornament", "assets/ui/ornaments/orn_corner_gold.png", 128, 128, false),
	orn_rivet_gold = entry("orn_rivet_gold", "Ornament", "assets/ui/ornaments/orn_rivet_gold.png", 64, 64, false),
	orn_ribbon_tail_left = entry("orn_ribbon_tail_left", "Ornament", "assets/ui/ornaments/orn_ribbon_tail_left.png", 128, 128, false),
	orn_ribbon_tail_right = entry("orn_ribbon_tail_right", "Ornament", "assets/ui/ornaments/orn_ribbon_tail_right.png", 128, 128, false),
	badge_lock_iron = entry("badge_lock_iron", "Badge", "assets/ui/ornaments/badge_lock_iron.png", 128, 128, false),
	badge_equipped_check = entry("badge_equipped_check", "Badge", "assets/ui/ornaments/badge_equipped_check.png", 128, 128, false),

	-- R21.7 Procedural Seamless White+Alpha Micro-Textures & Soft Radial Glow (6 assets -> 102 total)
	tex_dot_grid = entry("tex_dot_grid", "Texture", "assets/ui/textures/tex_dot_grid.png", 128, 128, false),
	tex_diamond_mesh = entry("tex_diamond_mesh", "Texture", "assets/ui/textures/tex_diamond_mesh.png", 128, 128, false),
	tex_diagonal_stripe = entry("tex_diagonal_stripe", "Texture", "assets/ui/textures/tex_diagonal_stripe.png", 128, 128, false),
	tex_hex_armor = entry("tex_hex_armor", "Texture", "assets/ui/textures/tex_hex_armor.png", 128, 128, false),
	tex_blueprint_grid = entry("tex_blueprint_grid", "Texture", "assets/ui/textures/tex_blueprint_grid.png", 128, 128, false),
	tex_radial_glow_soft = entry("tex_radial_glow_soft", "Effect", "assets/ui/textures/tex_radial_glow_soft.png", 256, 256, false),

	-- R21.8 Hand-Painted AAA Sculpted UI Art Kit (16 hollow/beveled assets -> 118 total)
	kit_modal_frame_citadel = entry("kit_modal_frame_citadel", "SculptedKit", "assets/ui/citadel_kit/kit_modal_frame_citadel.png", 512, 512, true, { 112, 112, 400, 400 }),
	kit_header_winged_crest = entry("kit_header_winged_crest", "SculptedKit", "assets/ui/citadel_kit/kit_header_winged_crest.png", 1024, 320, false),
	kit_bottom_dock_bridge = entry("kit_bottom_dock_bridge", "SculptedKit", "assets/ui/citadel_kit/kit_bottom_dock_bridge.png", 1024, 224, false),
	kit_quick_rail_octagon = entry("kit_quick_rail_octagon", "SculptedKit", "assets/ui/citadel_kit/kit_quick_rail_octagon.png", 256, 256, false),
	kit_card_common_iron = entry("kit_card_common_iron", "SculptedKit", "assets/ui/citadel_kit/kit_card_common_iron.png", 384, 448, false),
	kit_card_uncommon_emerald = entry("kit_card_uncommon_emerald", "SculptedKit", "assets/ui/citadel_kit/kit_card_uncommon_emerald.png", 384, 448, false),
	kit_card_rare_sapphire = entry("kit_card_rare_sapphire", "SculptedKit", "assets/ui/citadel_kit/kit_card_rare_sapphire.png", 384, 448, false),
	kit_card_epic_amethyst = entry("kit_card_epic_amethyst", "SculptedKit", "assets/ui/citadel_kit/kit_card_epic_amethyst.png", 384, 448, false),
	kit_card_legendary_gold = entry("kit_card_legendary_gold", "SculptedKit", "assets/ui/citadel_kit/kit_card_legendary_gold.png", 384, 448, false),
	kit_card_mythic_astral = entry("kit_card_mythic_astral", "SculptedKit", "assets/ui/citadel_kit/kit_card_mythic_astral.png", 384, 448, false),
	kit_btn_gold = entry("kit_btn_gold", "SculptedKit", "assets/ui/citadel_kit/kit_btn_gold.png", 384, 128, true, { 68, 28, 316, 100 }),
	kit_btn_emerald = entry("kit_btn_emerald", "SculptedKit", "assets/ui/citadel_kit/kit_btn_emerald.png", 384, 128, true, { 68, 28, 316, 100 }),
	kit_btn_sapphire = entry("kit_btn_sapphire", "SculptedKit", "assets/ui/citadel_kit/kit_btn_sapphire.png", 384, 128, true, { 68, 28, 316, 100 }),
	kit_btn_crimson = entry("kit_btn_crimson", "SculptedKit", "assets/ui/citadel_kit/kit_btn_crimson.png", 384, 128, true, { 68, 28, 316, 100 }),
	kit_close_gem_x = entry("kit_close_gem_x", "SculptedKit", "assets/ui/citadel_kit/kit_close_gem_x.png", 128, 128, false),
	kit_ribbon_side_tab = entry("kit_ribbon_side_tab", "SculptedKit", "assets/ui/citadel_kit/kit_ribbon_side_tab.png", 256, 96, true, { 42, 22, 180, 74 }),
}

local failedLoadReasons: { [string]: string } = {}

local function isValidRobloxAssetId(rbxId: any): boolean
	return type(rbxId) == "string" and string.match(rbxId, "^rbxassetid://[1-9]%d*$") ~= nil
end

function AssetRegistry.Get(assetId: string): AssetEntry?
	return AssetRegistry.ASSETS[assetId]
end

function AssetRegistry.MarkLoadFailed(assetId: string, reason: string?)
	if AssetRegistry.ASSETS[assetId] ~= nil then
		failedLoadReasons[assetId] = if type(reason) == "string" and reason ~= "" then reason else "LoadFailed"
	end
end

function AssetRegistry.ClearLoadFailure(assetId: string)
	failedLoadReasons[assetId] = nil
end

function AssetRegistry.GetLoadFailure(assetId: string): string?
	return failedLoadReasons[assetId]
end

function AssetRegistry.HasUploadedAsset(assetId: string): boolean
	local a = AssetRegistry.ASSETS[assetId]
	if not a or failedLoadReasons[assetId] ~= nil then
		return false
	end
	return isValidRobloxAssetId(a.robloxAssetId)
end

function AssetRegistry.BindUploadedIds(idMap: { [string]: string }): (number, { rejected: { string }, duplicates: { string } })
	local bound = 0
	local rejected: { string } = {}
	local duplicates: { string } = {}
	local usedBy: { [string]: string } = {}

	for existingKey, existingEntry in pairs(AssetRegistry.ASSETS) do
		if isValidRobloxAssetId(existingEntry.robloxAssetId) then
			usedBy[existingEntry.robloxAssetId] = existingKey
		end
	end

	for k, rbxId in pairs(idMap) do
		local a = AssetRegistry.ASSETS[k]
		if not a then
			table.insert(rejected, "UnknownKey:" .. tostring(k))
		elseif not isValidRobloxAssetId(rbxId) then
			table.insert(rejected, "InvalidId:" .. tostring(k) .. "=" .. tostring(rbxId))
		elseif usedBy[rbxId] ~= nil and usedBy[rbxId] ~= k then
			table.insert(duplicates, "DuplicateId:" .. tostring(k) .. "=" .. tostring(rbxId) .. ":ownedBy:" .. usedBy[rbxId])
		else
			if isValidRobloxAssetId(a.robloxAssetId) and usedBy[a.robloxAssetId] == k then
				usedBy[a.robloxAssetId] = nil
			end
			a.robloxAssetId = rbxId
			a.uploadStatus = "UploadedToRoblox"
			failedLoadReasons[k] = nil
			usedBy[rbxId] = k
			bound += 1
		end
	end

	return bound, { rejected = rejected, duplicates = duplicates }
end

function AssetRegistry.UnbindAsset(assetId: string)
	local a = AssetRegistry.ASSETS[assetId]
	if a then
		a.robloxAssetId = ""
		a.uploadStatus = "LocalSourceReady_NotUploadedToRoblox"
		failedLoadReasons[assetId] = nil
	end
end

function AssetRegistry.ClassifyLifecycleState(item: { [string]: any }, currentDiskSha256: string?): string
	local rbxId = tostring(item.robloxAssetId or "")
	local status = tostring(item.uploadStatus or "")
	local uploadedSha = tostring(item.uploadedSha256 or "")
	local sha = tostring(currentDiskSha256 or item.sha256 or "")

	if status == "UploadFailed" then
		return "UploadFailed"
	end
	if rbxId ~= "" and not isValidRobloxAssetId(rbxId) then
		return "InvalidMapping"
	end
	if rbxId == "" then
		if status == "UploadedToRoblox" or status == "PendingModeration" then
			return "InvalidMapping"
		end
		return "NotUploaded"
	end
	if status == "PendingModeration" then
		return "PendingModeration"
	end
	if uploadedSha ~= "" and sha ~= "" and uploadedSha ~= sha then
		return "LocalFileChanged"
	end
	if uploadedSha == "" then
		return "InvalidMapping"
	end
	return "UploadedUnchanged"
end

function AssetRegistry.CountAll(): number
	local n = 0
	for _ in pairs(AssetRegistry.ASSETS) do
		n += 1
	end
	return n
end

function AssetRegistry.GetImageProps(assetId: string): { [string]: any }
	local a = AssetRegistry.ASSETS[assetId]
	if not a or not isValidRobloxAssetId(a.robloxAssetId) or failedLoadReasons[assetId] ~= nil then
		return {
			hasUploadedAsset = false,
			image = "",
			fallbackReason = failedLoadReasons[assetId],
		}
	end
	local props: { [string]: any } = {
		hasUploadedAsset = true,
		image = a.robloxAssetId,
	}
	if a.isNineSlice and a.sliceCenter then
		props.scaleType = if Enum ~= nil then Enum.ScaleType.Slice else "Slice"
		props.sliceCenter = if Rect ~= nil
			then Rect.new(a.sliceCenter[1], a.sliceCenter[2], a.sliceCenter[3], a.sliceCenter[4])
			else a.sliceCenter
		props.sliceScale = a.sliceScale or 1
	else
		props.scaleType = if Enum ~= nil then Enum.ScaleType.Fit else "Fit"
	end
	return props
end

function AssetRegistry.EvaluateFetchStatus(statusName: string): string
	if statusName == "Success" then
		return "Loaded"
	elseif statusName == "Failure" then
		return "Failed"
	end
	-- Loading, None, TimedOut are transient/pending — NEVER mark as permanent asset failure
	return "Pending"
end

function AssetRegistry.WatchImageLoad(img: any, assetId: string, onFallback: (() -> ())?): any
	if game == nil or img == nil then
		return nil
	end
	local contentId = img.Image
	if type(contentId) ~= "string" or contentId == "" then
		return nil
	end
	local okCp, ContentProvider = pcall(function()
		return game:GetService("ContentProvider")
	end)
	if not okCp or ContentProvider == nil then
		return nil
	end

	local function triggerFallback(reason: string)
		AssetRegistry.MarkLoadFailed(assetId, reason)
		pcall(function()
			if img and img.Parent then
				img.Visible = false
				img:Destroy()
			end
		end)
		if onFallback then
			pcall(onFallback)
		end
	end

	local okStatus, initialStatus = pcall(function()
		return ContentProvider:GetAssetFetchStatus(contentId)
	end)
	if okStatus and initialStatus ~= nil then
		local eval = AssetRegistry.EvaluateFetchStatus(initialStatus.Name)
		if eval == "Failed" then
			triggerFallback("AssetFetchFailure")
			return nil
		elseif eval == "Loaded" or img.IsLoaded == true then
			return nil
		end
	end

	local conn: any = nil
	local destroyConn: any = nil
	local function disconnectAll()
		if conn then
			conn:Disconnect()
			conn = nil
		end
		if destroyConn then
			destroyConn:Disconnect()
			destroyConn = nil
		end
	end

	local okSig, sig = pcall(function()
		return ContentProvider:GetAssetFetchStatusChangedSignal(contentId)
	end)
	if okSig and sig ~= nil then
		conn = sig:Connect(function(newStatus)
			local eval = AssetRegistry.EvaluateFetchStatus(if newStatus then newStatus.Name else "None")
			if eval == "Failed" then
				disconnectAll()
				triggerFallback("AssetFetchFailure")
			elseif eval == "Loaded" then
				disconnectAll()
			end
		end)
		pcall(function()
			destroyConn = img.Destroying:Connect(disconnectAll)
		end)
	end

	return conn
end

-- Targeted on-demand preload & verification for a small subset (NEVER force-preload all 86 assets at startup)
function AssetRegistry.VerifySubsetAsync(assetIds: { string }): { [string]: { status: string, evaluation: string, isLoaded: boolean } }
	local report: { [string]: { status: string, evaluation: string, isLoaded: boolean } } = {}
	if game == nil then
		return report
	end
	local okCp, ContentProvider = pcall(function()
		return game:GetService("ContentProvider")
	end)
	if not okCp or ContentProvider == nil then
		return report
	end

	local instances: { any } = {}
	local idByContent: { [string]: string } = {}
	local imgById: { [string]: any } = {}
	for _, aid in ipairs(assetIds) do
		local props = AssetRegistry.GetImageProps(aid)
		if props.hasUploadedAsset then
			local probe = Instance.new("ImageLabel")
			probe.Image = props.image
			table.insert(instances, probe)
			idByContent[props.image] = aid
			imgById[aid] = probe
		else
			report[aid] = { status = "NotBound", evaluation = "Pending", isLoaded = false }
		end
	end

	if #instances > 0 then
		ContentProvider:PreloadAsync(instances, function(contentId, status)
			local aid = idByContent[contentId]
			if aid then
				local statusName = if status then status.Name else "None"
				local probe = imgById[aid]
				report[aid] = {
					status = statusName,
					evaluation = AssetRegistry.EvaluateFetchStatus(statusName),
					isLoaded = probe ~= nil and probe.IsLoaded == true,
				}
			end
		end)
	end

	for _, probe in ipairs(instances) do
		probe:Destroy()
	end
	return report
end

-- Auto-bind UploadedAssetIds.luau in Roblox runtime (no-op while empty / AssetUploadPending)
if script ~= nil and script.Parent ~= nil then
	local ok, uploadedMap = pcall(function()
		local mod = script.Parent:FindFirstChild("UploadedAssetIds")
		if mod and mod:IsA("ModuleScript") then
			return require(mod)
		end
		return nil
	end)
	if ok and type(uploadedMap) == "table" then
		AssetRegistry.BindUploadedIds(uploadedMap)
	end
end

return AssetRegistry
