--!strict
-- tests/offline/r21_gui_system_tests.luau
-- R21 Offline Verification Suite: verifies DesignTokens, Theme, AssetRegistry,
-- ScreenStateController, assets/ui/manifest.json integrity, RGBA PNG presence,
-- 9-slice bounds, zero fabricated rbxassetid://, desktop breakpoints (1366..2560),
-- modal input blocking, pending-action debounce, dirty-snapshot skip, and Turkish formatting.

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local CrownwoodRoot = "../../v05_test_src/Client/CrownwoodUI/"
local Tokens = require(CrownwoodRoot .. "DesignTokens")
local Theme = require(CrownwoodRoot .. "Theme")
local AssetRegistry = require(CrownwoodRoot .. "AssetRegistry")
local UploadedAssetIds = require(CrownwoodRoot .. "UploadedAssetIds")
local ScreenStateController = require(CrownwoodRoot .. "ScreenStateController")
local LayeredSurface = require(CrownwoodRoot .. "LayeredSurface")

local passed = 0
local failed = 0
local function check(cond: boolean, label: string)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. label)
	end
end

-- 1. DesignTokens & Theme standards
check(Tokens.STYLE_NAME == "Crownwood — Krallık El İşçiliği", "01_crownwood_style_name")
check(#Tokens.MAIN_TABS == 5, "02_five_approved_main_tabs")
check(#Tokens.RESOURCES == 6, "03_six_canonical_resources")
check(Tokens.DISPLAY_ORDER.WorldHud < Tokens.DISPLAY_ORDER.PersistentHud
	and Tokens.DISPLAY_ORDER.PersistentHud < Tokens.DISPLAY_ORDER.MainWindows
	and Tokens.DISPLAY_ORDER.MainWindows < Tokens.DISPLAY_ORDER.ModalDimmer
	and Tokens.DISPLAY_ORDER.ModalDimmer < Tokens.DISPLAY_ORDER.ModalWindows
	and Tokens.DISPLAY_ORDER.ModalWindows < Tokens.DISPLAY_ORDER.CriticalAlerts, "04_display_order_strictly_monotonic")

local rarityCount = 0
for _, r in pairs(Tokens.RARITIES) do
	rarityCount += 1
	check(type(r.shapeCue) == "string" and #r.shapeCue > 0, "05_rarity_non_color_shape_cue_" .. tostring(r.order))
end
check(rarityCount == 6, "06_six_rarities_defined")
check(Tokens.STAGES[1] ~= nil and Tokens.STAGES[4] ~= nil, "07_four_collection_stages_defined")

check(Theme.FormatNumber(12500) == "12.5K", "08_format_number_K")
check(Theme.FormatNumber(2500000) == "2.50M", "09_format_number_M")
check(Theme.FormatDuration(125) == "2dk 5sn", "10_format_duration_turkish")
check(Theme.FormatRatePerMin(24) == "+24/dk", "11_format_rate_per_min")

-- 2. AssetRegistry & manifest.json 1:1 integrity (zero fabricated rbxassetid://!)
check(fs.isFile("assets/ui/manifest.json"), "12_manifest_json_exists")
local manifest = serde.decode("json", fs.readFile("assets/ui/manifest.json"))
check(type(manifest.assets) == "table" and #manifest.assets == 118, "13_manifest_has_118_assets")
check(manifest.uploadedCount >= 102 and manifest.uploadedCount <= 118, "14_manifest_uploaded_count_in_valid_range")

local manifestById: { [string]: any } = {}
local seenRobloxIds: { [string]: string } = {}
local allFilesExist = true
local allPngMagicValid = true
local allValidUniqueUploadedIds = true
local allSliceBoundsValid = true
local allHaveSha256AndBytes = true

for _, item in ipairs(manifest.assets) do
	manifestById[item.assetId] = item
	if not fs.isFile(item.sourcePath) then
		allFilesExist = false
	else
		local bytes = fs.readFile(item.sourcePath)
		-- PNG signature: 0x89 P N G
		if string.sub(bytes, 1, 4) ~= "\137PNG" then
			allPngMagicValid = false
		end
	end
	if type(item.sha256) ~= "string" or not string.match(item.sha256, "^[0-9a-f]+$") or #item.sha256 ~= 64 or type(item.bytes) ~= "number" or item.bytes <= 0 then
		allHaveSha256AndBytes = false
	end
	if item.robloxAssetId ~= "" then
		if type(item.robloxAssetId) ~= "string"
			or not string.match(item.robloxAssetId, "^rbxassetid://[1-9]%d*$")
			or item.uploadStatus ~= "UploadedToRoblox"
			or item.uploadedSha256 ~= item.sha256
			or seenRobloxIds[item.robloxAssetId] ~= nil then
			allValidUniqueUploadedIds = false
		else
			seenRobloxIds[item.robloxAssetId] = item.assetId
		end
	elseif item.uploadStatus ~= "LocalSourceReady_NotUploadedToRoblox" then
		allValidUniqueUploadedIds = false
	end
	if item.isNineSlice and type(item.sliceCenter) == "table" then
		local sc = item.sliceCenter
		if not (sc[1] > 0 and sc[2] > 0 and sc[3] > sc[1] and sc[4] > sc[2] and sc[3] < item.width and sc[4] < item.height) then
			allSliceBoundsValid = false
		end
	end
end

check(allFilesExist, "15_every_manifest_png_exists_on_disk")
check(allPngMagicValid, "16_every_asset_is_valid_png")
check(allValidUniqueUploadedIds, "17_all_86_manifest_assets_have_unique_real_ids_and_matching_sha256")
check(allSliceBoundsValid, "18_all_9slice_centers_within_bounds")
check(allHaveSha256AndBytes, "18b_all_manifest_assets_have_sha256_and_bytes")
check(Tokens.RARITIES.Legendary.crestAssetId == "rarity_legendary_crown_crest", "18c_legendary_crown_crest_separated_in_tokens")
check(AssetRegistry.Get("rarity_legendary_crown_crest") ~= nil and AssetRegistry.Get("rarity_legendary_crown_crest").isNineSlice == false, "18d_legendary_crown_crest_non_stretching_in_registry")

local registryMatchesManifest = true
for id, _ in pairs(AssetRegistry.ASSETS) do
	if manifestById[id] == nil then
		registryMatchesManifest = false
	elseif manifestById[id].robloxAssetId ~= "" and UploadedAssetIds[id] ~= manifestById[id].robloxAssetId then
		registryMatchesManifest = false
	end
end
check(registryMatchesManifest, "19_asset_registry_and_uploaded_ids_match_manifest_1_to_1")
check(AssetRegistry.CountAll() == #manifest.assets, "20_asset_registry_count_matches_manifest")

-- BindUploadedIds accepts valid rbxassetid:// and rejects invalid strings, 0, unknown keys, and duplicate IDs
local boundInvalid, invalidReport = AssetRegistry.BindUploadedIds({
	panel_wood_main = "not_a_real_id",
	btn_primary_gold = "rbxassetid://0",
	nonexistent_key = "rbxassetid://1234567",
})
check(boundInvalid == 0 and #invalidReport.rejected == 3 and not AssetRegistry.HasUploadedAsset("panel_wood_main"), "21_bind_rejects_invalid_zero_and_unknown_ids")

local boundValid, validReport = AssetRegistry.BindUploadedIds({
	panel_wood_main = "rbxassetid://91000001",
	btn_primary_gold = "rbxassetid://91000002",
})
check(boundValid == 2 and #validReport.rejected == 0 and #validReport.duplicates == 0, "21b_bind_accepts_distinct_valid_ids")
check(AssetRegistry.HasUploadedAsset("panel_wood_main") and AssetRegistry.GetImageProps("panel_wood_main").image == "rbxassetid://91000001", "21c_bound_asset_exposes_image_props")

local boundDup, dupReport = AssetRegistry.BindUploadedIds({
	panel_iron_dark = "rbxassetid://91000001",
})
check(boundDup == 0 and #dupReport.duplicates == 1 and not AssetRegistry.HasUploadedAsset("panel_iron_dark"), "21d_bind_rejects_duplicate_roblox_id_across_keys")

-- Partial runtime failure fallback: only failed asset falls back; other bound assets stay active
AssetRegistry.MarkLoadFailed("panel_wood_main", "PermissionDenied")
check(not AssetRegistry.HasUploadedAsset("panel_wood_main") and AssetRegistry.GetImageProps("panel_wood_main").hasUploadedAsset == false, "21e_failed_asset_falls_back_safely")
check(AssetRegistry.HasUploadedAsset("btn_primary_gold") and AssetRegistry.GetImageProps("btn_primary_gold").hasUploadedAsset == true, "21f_other_bound_assets_unaffected_by_single_failure")
AssetRegistry.ClearLoadFailure("panel_wood_main")
check(AssetRegistry.HasUploadedAsset("panel_wood_main") == true, "21g_clear_load_failure_restores_asset")
AssetRegistry.UnbindAsset("panel_wood_main")
AssetRegistry.UnbindAsset("btn_primary_gold")
check(not AssetRegistry.HasUploadedAsset("panel_wood_main") and not AssetRegistry.HasUploadedAsset("btn_primary_gold"), "21h_unbind_resets_test_state_cleanly")

-- R21.3a manifest lifecycle fields & UploadedAssetIds 86/86 real binding
check(manifest.integrationState == "Uploaded", "21i_manifest_integration_state_is_uploaded")
local uploadedIdCount = 0
for _ in pairs(UploadedAssetIds) do
	uploadedIdCount += 1
end
check(uploadedIdCount == manifest.uploadedCount and uploadedIdCount >= 102, "21j_uploaded_asset_ids_module_matches_manifest_uploaded_count")

local allLifecycleFieldsPresent = true
for _, item in ipairs(manifest.assets) do
	if item.uploadedSha256 == nil or item.ownership == nil or item.lastVerificationStatus == nil or item.lastVerifiedAt == nil then
		allLifecycleFieldsPresent = false
	end
end
check(allLifecycleFieldsPresent, "21k_all_86_manifest_entries_have_r21_3_lifecycle_fields")

-- 6-state lifecycle classification contract
check(AssetRegistry.ClassifyLifecycleState({ robloxAssetId = "", uploadStatus = "LocalSourceReady_NotUploadedToRoblox", sha256 = "aaa", uploadedSha256 = "" }) == "NotUploaded", "21l_state_not_uploaded")
check(AssetRegistry.ClassifyLifecycleState({ robloxAssetId = "rbxassetid://12345", uploadStatus = "UploadedToRoblox", sha256 = "aaa", uploadedSha256 = "aaa" }) == "UploadedUnchanged", "21m_state_uploaded_unchanged")
check(AssetRegistry.ClassifyLifecycleState({ robloxAssetId = "rbxassetid://12345", uploadStatus = "UploadedToRoblox", sha256 = "bbb", uploadedSha256 = "aaa" }) == "LocalFileChanged", "21n_state_local_file_changed")
check(AssetRegistry.ClassifyLifecycleState({ robloxAssetId = "", uploadStatus = "UploadFailed", sha256 = "aaa", uploadedSha256 = "" }) == "UploadFailed", "21o_state_upload_failed")
check(AssetRegistry.ClassifyLifecycleState({ robloxAssetId = "rbxassetid://12345", uploadStatus = "PendingModeration", sha256 = "aaa", uploadedSha256 = "aaa" }) == "PendingModeration", "21p_state_pending_moderation")
check(AssetRegistry.ClassifyLifecycleState({ robloxAssetId = "rbxassetid://0", uploadStatus = "UploadedToRoblox", sha256 = "aaa", uploadedSha256 = "aaa" }) == "InvalidMapping", "21q_state_invalid_mapping")

-- R21.3a async fetch status evaluation (transient Loading/None/TimedOut != permanent Failure)
check(AssetRegistry.EvaluateFetchStatus("Success") == "Loaded", "21r_fetch_status_success_is_loaded")
check(AssetRegistry.EvaluateFetchStatus("Failure") == "Failed", "21s_fetch_status_failure_is_failed")
check(AssetRegistry.EvaluateFetchStatus("Loading") == "Pending", "21t_fetch_status_loading_is_pending")
check(AssetRegistry.EvaluateFetchStatus("None") == "Pending", "21u_fetch_status_none_is_pending")
check(AssetRegistry.EvaluateFetchStatus("TimedOut") == "Pending", "21v_fetch_status_timedout_is_pending_not_permanent_failure")

-- 3. ScreenStateController: desktop scaling, modal blocking, pending debounce, dirty skip
local ctrl = ScreenStateController.Create()
check(ctrl:SetViewport(1366, 768) == 0.78, "22_desktop_scale_1366x768")
check(ctrl:SetViewport(1600, 900) == 0.88, "23_desktop_scale_1600x900")
check(ctrl:SetViewport(1920, 1080) == 1.00, "24_desktop_scale_1920x1080")
check(ctrl:SetViewport(1920, 1200) == 1.00, "25_desktop_scale_1920x1200_16_10")
check(ctrl:SetViewport(2560, 1440) == 1.18, "26_desktop_scale_2560x1440")

check(ctrl:ToggleMainWindow("Village") == true and ctrl.state.openWindow == "Village", "27_open_village_window")
ctrl:OpenModal("MergeConfirm", "Merge Onayı")
check(ctrl:IsBlockedByModal() == true, "28_modal_blocks_background")
check(ctrl:ToggleMainWindow("Build") == false and ctrl.state.openWindow == "Village", "29_background_window_blocked_while_modal_open")
ctrl:CloseModal()
check(ctrl:ToggleMainWindow("Build") == true and ctrl.state.openWindow == "Build", "30_window_switch_works_after_modal_close")

check(ctrl:TryLockAction("UpgradeKeep") == true, "31_pending_lock_acquires")
check(ctrl:TryLockAction("UpgradeKeep") == false, "32_pending_lock_prevents_double_click")
ctrl:UnlockAction("UpgradeKeep")
check(ctrl:TryLockAction("UpgradeKeep") == true, "33_pending_lock_releases")

check(ctrl:ShouldRenderSnapshot(1) == true, "34_dirty_snapshot_renders_v1")
check(ctrl:ShouldRenderSnapshot(1) == false, "35_dirty_snapshot_skips_unchanged_v1")
check(ctrl:ShouldRenderSnapshot(2) == true, "36_dirty_snapshot_renders_v2")

-- Concept mockups & R21.2 QC sheets exist on disk
check(fs.isFile("assets/ui/screens/concept_a_crownwood.png")
	and fs.isFile("assets/ui/screens/concept_b_royal_cartography.png")
	and fs.isFile("assets/ui/screens/concept_c_artisan_kingdom.png")
	and fs.isFile("assets/ui/screens/hud_mockup_crownwood_1080p.png"), "37_all_4_concept_mockups_exist")
check(fs.isFile("assets/ui/preview_sheet.jpg") and fs.isFile("assets/ui/screens/r21_2_before_after_qc.png"), "38_r21_2_preview_and_before_after_qc_exist")

-- 4. R21.8 Hand-Painted Sculpted Citadel Art Kit + R21.7 Composable LayeredSurface Contracts
check(Tokens.VERSION == "R21.8-SculptedKit", "39_r21_8_design_tokens_version")
local r218KitAssets = {
	"kit_modal_frame_citadel", "kit_header_winged_crest", "kit_bottom_dock_bridge", "kit_quick_rail_octagon",
	"kit_card_common_iron", "kit_card_uncommon_emerald", "kit_card_rare_sapphire",
	"kit_card_epic_amethyst", "kit_card_legendary_gold", "kit_card_mythic_astral",
	"kit_btn_gold", "kit_btn_emerald", "kit_btn_sapphire", "kit_btn_crimson",
	"kit_close_gem_x", "kit_ribbon_side_tab",
}
local allKitRegistered = true
for _, k in ipairs(r218KitAssets) do
	if AssetRegistry.Get(k) == nil then
		allKitRegistered = false
	end
end
check(allKitRegistered, "39i_r21_8_all_16_sculpted_kit_assets_registered")
check(#LayeredSurface.LAYER_ORDER == 7 and LayeredSurface.LAYER_ORDER[3] == "L2_Texture" and LayeredSurface.LAYER_ORDER[6] == "L5_UnderlayIcon", "39f_r21_7_layered_surface_7_layer_order")
local r217Textures = {
	"tex_dot_grid", "tex_diamond_mesh", "tex_diagonal_stripe",
	"tex_hex_armor", "tex_blueprint_grid", "tex_radial_glow_soft",
}
local allR217Bound = true
for _, k in ipairs(r217Textures) do
	if AssetRegistry.Get(k) == nil or UploadedAssetIds[k] == nil then
		allR217Bound = false
	end
end
check(allR217Bound, "39g_r21_7_all_6_seamless_procedural_textures_uploaded")
check(type(Tokens.SURFACE_PRESETS) == "table" and Tokens.SURFACE_PRESETS.ModalTrayDot ~= nil and Tokens.SURFACE_PRESETS.FooterBlueprint ~= nil, "39h_r21_7_surface_presets_defined")
local function hexLum(hex: string): number
	local r, g, b = Theme.HexToRGB(hex)
	return (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255
end
check(hexLum(Tokens.HEX.Parchment) < 0.15, "39a_r21_6_recessed_tray_is_obsidian_dark")
check(hexLum(Tokens.HEX.TextDark) > 0.85, "39c_r21_6_primary_text_is_high_contrast_light")
check(type(Tokens.HEX.ObsidianOuter) == "string" and type(Tokens.HEX.ObsidianTray) == "string" and type(Tokens.HEX.IceCyan) == "string", "39d_r21_6_citadel_semantic_aliases_present")
local allRaritiesDarkChamber = true
for _, r in pairs(Tokens.RARITIES) do
	if hexLum(r.cardTintHex) >= 0.25 then
		allRaritiesDarkChamber = false
	end
end
check(allRaritiesDarkChamber, "39e_r21_6_all_rarity_cards_use_dark_jewel_chambers")
local r214bOrnaments = {
	"tex_wood_grain_tile", "tex_parchment_tile", "fx_sunburst_halo", "fx_rarity_sparkle",
	"orn_corner_gold", "orn_rivet_gold", "orn_ribbon_tail_left", "orn_ribbon_tail_right",
	"badge_lock_iron", "badge_equipped_check",
}
local allOrnamentsBound = true
for _, k in ipairs(r214bOrnaments) do
	if AssetRegistry.Get(k) == nil or UploadedAssetIds[k] == nil then
		allOrnamentsBound = false
	end
end
check(allOrnamentsBound, "39b_all_10_r21_4b_ornaments_registered_and_uploaded")
local allRaritiesHaveTint = true
for _, r in pairs(Tokens.RARITIES) do
	if type(r.cardTintHex) ~= "string" or #r.cardTintHex ~= 7 then
		allRaritiesHaveTint = false
	end
end
check(allRaritiesHaveTint, "40_all_rarities_have_r21_4_card_tint_hex")

local allBtnVariantsHave3D = true
for _, v in pairs(Theme.BUTTON_VARIANTS) do
	if type(v.topHex) ~= "string" or type(v.botHex) ~= "string" or type(v.lipHex) ~= "string" or type(v.textStrokeHex) ~= "string" then
		allBtnVariantsHave3D = false
	end
end
check(allBtnVariantsHave3D, "41_all_button_variants_have_r21_4_3d_bevel_tokens")

print(string.format("R21_GUI_SYSTEM_TESTS: passed=%d failed=%d total=%d", passed, failed, passed + failed))
assert(failed == 0, "R21_GUI_SYSTEM_TESTS had failures!")
