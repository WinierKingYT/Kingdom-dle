#!/usr/bin/env python3
"""
tools/process_ui_assets.py
R21 Crownwood UI layered asset slicer, edge flood-fill alpha cleaner, and manifest generator.
Produces 73 transparent RGBA PNGs under assets/ui/* and assets/ui/manifest.json.
Zero fabricated rbxassetid:// values (all marked LocalSourceReady_NotUploadedToRoblox).
"""

from collections import deque
import json
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
UI_ROOT = ROOT / "assets" / "ui"
SOURCE_DIR = UI_ROOT / "source"
BRAIN_DIR = Path(r"C:\Users\faruk\.gemini\antigravity\brain\1ac0bbb5-e3f8-497c-8aac-c72be8392e14")

SHEETS = {
    "sheet_panels_buttons.png": (
        BRAIN_DIR / "crownwood_ui_sprite_sheet_1797202921932.jpg",
        3,
        4,
        [
            ("panel_wood_main", "Panel", "panels/panel_wood_main.png", (256, 256), True, [36, 36, 220, 220], ["Components.CreatePanel"]),
            ("panel_parchment_inner", "Panel", "panels/panel_parchment_inner.png", (256, 256), True, [32, 32, 224, 224], ["Components.CreatePanel", "CollectionBookScreen"]),
            ("panel_iron_dark", "Panel", "panels/panel_iron_dark.png", (256, 256), True, [32, 32, 224, 224], ["Components.CreatePanel", "MainHudView"]),
            ("banner_header_royal", "Panel", "panels/banner_header_royal.png", (256, 128), True, [40, 20, 216, 108], ["Components.CreatePanel"]),
            ("tooltip_frame", "Panel", "panels/tooltip_frame.png", (256, 128), True, [24, 24, 232, 104], ["Components.CreateTooltip"]),
            ("divider_ornate_gold", "Panel", "panels/divider_ornate_gold.png", (256, 64), True, [48, 12, 208, 52], ["Components.CreatePanel"]),
            ("btn_primary_gold", "Button", "buttons/btn_primary_gold.png", (256, 128), True, [32, 24, 224, 104], ["Components.CreateButton"]),
            ("btn_secondary_wood", "Button", "buttons/btn_secondary_wood.png", (256, 128), True, [32, 24, 224, 104], ["Components.CreateButton"]),
            ("btn_confirm_green", "Button", "buttons/btn_confirm_green.png", (256, 128), True, [32, 24, 224, 104], ["Components.CreateButton"]),
            ("btn_danger_crimson", "Button", "buttons/btn_danger_crimson.png", (256, 128), True, [32, 24, 224, 104], ["Components.CreateButton"]),
            ("btn_locked_iron", "Button", "buttons/btn_locked_iron.png", (256, 128), True, [32, 24, 224, 104], ["Components.CreateButton"]),
            ("btn_tab_banner", "Button", "buttons/btn_tab_banner.png", (256, 128), True, [32, 24, 224, 104], ["MainHudView", "Components.CreateButton"]),
        ],
    ),
    "sheet_rarity_stages.png": (
        BRAIN_DIR / "crownwood_rarity_frames_badges_sheet_1797202908778.jpg",
        4,
        3,
        [
            ("rarity_common_iron", "RarityFrame", "rarity/rarity_common_iron.png", (256, 256), True, [36, 36, 220, 220], ["Components.CreateRarityCard"]),
            ("rarity_uncommon_forest", "RarityFrame", "rarity/rarity_uncommon_forest.png", (256, 256), True, [36, 36, 220, 220], ["Components.CreateRarityCard"]),
            ("rarity_rare_cobalt", "RarityFrame", "rarity/rarity_rare_cobalt.png", (256, 256), True, [36, 36, 220, 220], ["Components.CreateRarityCard"]),
            ("rarity_epic_amethyst", "RarityFrame", "rarity/rarity_epic_amethyst.png", (256, 256), True, [36, 36, 220, 220], ["Components.CreateRarityCard"]),
            ("rarity_legendary_gold", "RarityFrame", "rarity/rarity_legendary_gold.png", (256, 256), True, [36, 36, 220, 220], ["Components.CreateRarityCard"]),
            ("rarity_mythic_astral", "RarityFrame", "rarity/rarity_mythic_astral.png", (256, 256), True, [36, 36, 220, 220], ["Components.CreateRarityCard"]),
            ("stage_1_bronze", "StageBadge", "badges/stage_1_bronze.png", (128, 128), False, None, ["Components.CreateRarityCard", "CollectionBookScreen"]),
            ("stage_2_silver", "StageBadge", "badges/stage_2_silver.png", (128, 128), False, None, ["Components.CreateRarityCard", "CollectionBookScreen"]),
            ("stage_3_gold", "StageBadge", "badges/stage_3_gold.png", (128, 128), False, None, ["Components.CreateRarityCard", "CollectionBookScreen"]),
            ("stage_4_crown", "StageBadge", "badges/stage_4_crown.png", (128, 128), False, None, ["Components.CreateRarityCard", "CollectionBookScreen"]),
        ],
    ),
    "sheet_resource_icons.png": (
        BRAIN_DIR / "crownwood_resource_icons_sheet_1797202904738.jpg",
        3,
        2,
        [
            ("res_wood", "ResourceIcon", "icons/resources/res_wood.png", (128, 128), False, None, ["MainHudView", "MarketWheelBuffScreens"]),
            ("res_stone", "ResourceIcon", "icons/resources/res_stone.png", (128, 128), False, None, ["MainHudView", "MarketWheelBuffScreens"]),
            ("res_food", "ResourceIcon", "icons/resources/res_food.png", (128, 128), False, None, ["MainHudView", "MarketWheelBuffScreens"]),
            ("res_gold", "ResourceIcon", "icons/resources/res_gold.png", (128, 128), False, None, ["MainHudView", "MarketWheelBuffScreens"]),
            ("res_iron", "ResourceIcon", "icons/resources/res_iron.png", (128, 128), False, None, ["MainHudView", "MarketWheelBuffScreens"]),
            ("res_shard", "ResourceIcon", "icons/resources/res_shard.png", (128, 128), False, None, ["MainHudView", "CollectionBookScreen"]),
        ],
    ),
    "sheet_building_icons.png": (
        BRAIN_DIR / "kingdom_buildings_spritesheet_1797202902652.jpg",
        4,
        4,
        [
            ("bldg_keep", "BuildingIcon", "icons/buildings/bldg_keep.png", (128, 128), False, None, ["VillageAndBuildScreens", "KeepMergeSkillScreens"]),
            ("bldg_house", "BuildingIcon", "icons/buildings/bldg_house.png", (128, 128), False, None, ["VillageAndBuildScreens"]),
            ("bldg_lumber_yard", "BuildingIcon", "icons/buildings/bldg_lumber_yard.png", (128, 128), False, None, ["VillageAndBuildScreens"]),
            ("bldg_quarry", "BuildingIcon", "icons/buildings/bldg_quarry.png", (128, 128), False, None, ["VillageAndBuildScreens"]),
            ("bldg_farm", "BuildingIcon", "icons/buildings/bldg_farm.png", (128, 128), False, None, ["VillageAndBuildScreens"]),
            ("bldg_iron_mine", "BuildingIcon", "icons/buildings/bldg_iron_mine.png", (128, 128), False, None, ["VillageAndBuildScreens"]),
            ("bldg_storage", "BuildingIcon", "icons/buildings/bldg_storage.png", (128, 128), False, None, ["VillageAndBuildScreens"]),
            ("bldg_barracks", "BuildingIcon", "icons/buildings/bldg_barracks.png", (128, 128), False, None, ["VillageAndBuildScreens", "ArmyAndKingScreens"]),
            ("bldg_stable", "BuildingIcon", "icons/buildings/bldg_stable.png", (128, 128), False, None, ["VillageAndBuildScreens", "ArmyAndKingScreens"]),
            ("bldg_archery_range", "BuildingIcon", "icons/buildings/bldg_archery_range.png", (128, 128), False, None, ["VillageAndBuildScreens", "ArmyAndKingScreens"]),
            ("bldg_mage_academy", "BuildingIcon", "icons/buildings/bldg_mage_academy.png", (128, 128), False, None, ["VillageAndBuildScreens", "ArmyAndKingScreens"]),
            ("bldg_archer_tower", "BuildingIcon", "icons/buildings/bldg_archer_tower.png", (128, 128), False, None, ["VillageAndBuildScreens"]),
            ("bldg_mage_tower", "BuildingIcon", "icons/buildings/bldg_mage_tower.png", (128, 128), False, None, ["VillageAndBuildScreens"]),
            ("bldg_wall_gate", "BuildingIcon", "icons/buildings/bldg_wall_gate.png", (128, 128), False, None, ["WorldRaidBossDungeonScreens"]),
            ("bldg_monument", "BuildingIcon", "icons/buildings/bldg_monument.png", (128, 128), False, None, ["MetaArenaSettingsScreens"]),
            ("bldg_external_camp", "BuildingIcon", "icons/buildings/bldg_external_camp.png", (128, 128), False, None, ["WorldRaidBossDungeonScreens"]),
        ],
    ),
    "sheet_unit_command_icons.png": (
        BRAIN_DIR / "crownwood_rts_icons_4x4_1797202913100.jpg",
        4,
        4,
        [
            ("unit_worker", "UnitIcon", "icons/units/unit_worker.png", (128, 128), False, None, ["VillageAndBuildScreens"]),
            ("unit_infantry", "UnitIcon", "icons/units/unit_infantry.png", (128, 128), False, None, ["ArmyAndKingScreens"]),
            ("unit_cavalry", "UnitIcon", "icons/units/unit_cavalry.png", (128, 128), False, None, ["ArmyAndKingScreens"]),
            ("unit_archer", "UnitIcon", "icons/units/unit_archer.png", (128, 128), False, None, ["ArmyAndKingScreens"]),
            ("unit_mage", "UnitIcon", "icons/units/unit_mage.png", (128, 128), False, None, ["ArmyAndKingScreens"]),
            ("unit_king", "UnitIcon", "icons/units/unit_king.png", (128, 128), False, None, ["ArmyAndKingScreens"]),
            ("cmd_move", "CommandIcon", "icons/units/cmd_move.png", (128, 128), False, None, ["ArmyAndKingScreens"]),
            ("cmd_attack", "CommandIcon", "icons/units/cmd_attack.png", (128, 128), False, None, ["ArmyAndKingScreens"]),
            ("cmd_defend", "CommandIcon", "icons/units/cmd_defend.png", (128, 128), False, None, ["ArmyAndKingScreens"]),
            ("cmd_hold", "CommandIcon", "icons/units/cmd_hold.png", (128, 128), False, None, ["ArmyAndKingScreens"]),
            ("cmd_return", "CommandIcon", "icons/units/cmd_return.png", (128, 128), False, None, ["ArmyAndKingScreens"]),
            ("cmd_capture", "CommandIcon", "icons/units/cmd_capture.png", (128, 128), False, None, ["ArmyAndKingScreens"]),
            ("form_balanced", "FormationIcon", "icons/units/form_balanced.png", (128, 128), False, None, ["ArmyAndKingScreens"]),
            ("form_defensive", "FormationIcon", "icons/units/form_defensive.png", (128, 128), False, None, ["ArmyAndKingScreens"]),
            ("form_offensive", "FormationIcon", "icons/units/form_offensive.png", (128, 128), False, None, ["ArmyAndKingScreens"]),
            ("form_scattered", "FormationIcon", "icons/units/form_scattered.png", (128, 128), False, None, ["ArmyAndKingScreens"]),
        ],
    ),
    "sheet_system_potion_icons.png": (
        BRAIN_DIR / "crownwood_system_potion_icons_4x4_1797202913750.jpg",
        4,
        4,
        [
            ("sys_skill_tree", "SystemIcon", "icons/system/sys_skill_tree.png", (128, 128), False, None, ["KeepMergeSkillScreens"]),
            ("sys_merge", "SystemIcon", "icons/system/sys_merge.png", (128, 128), False, None, ["KeepMergeSkillScreens"]),
            ("sys_boss", "SystemIcon", "icons/system/sys_boss.png", (128, 128), False, None, ["WorldRaidBossDungeonScreens"]),
            ("sys_citadel", "SystemIcon", "icons/system/sys_citadel.png", (128, 128), False, None, ["WorldRaidBossDungeonScreens"]),
            ("sys_dungeon", "SystemIcon", "icons/system/sys_dungeon.png", (128, 128), False, None, ["WorldRaidBossDungeonScreens"]),
            ("sys_market", "SystemIcon", "icons/system/sys_market.png", (128, 128), False, None, ["MarketWheelBuffScreens"]),
            ("sys_wheel", "SystemIcon", "icons/system/sys_wheel.png", (128, 128), False, None, ["MarketWheelBuffScreens"]),
            ("sys_collection", "SystemIcon", "icons/system/sys_collection.png", (128, 128), False, None, ["CollectionBookScreen"]),
            ("sys_achievement", "SystemIcon", "icons/system/sys_achievement.png", (128, 128), False, None, ["MetaArenaSettingsScreens"]),
            ("sys_daily", "SystemIcon", "icons/system/sys_daily.png", (128, 128), False, None, ["MetaArenaSettingsScreens"]),
            ("sys_ranking", "SystemIcon", "icons/system/sys_ranking.png", (128, 128), False, None, ["MetaArenaSettingsScreens"]),
            ("sys_arena", "SystemIcon", "icons/system/sys_arena.png", (128, 128), False, None, ["MetaArenaSettingsScreens"]),
            ("potion_prod", "PotionIcon", "icons/system/potion_prod.png", (128, 128), False, None, ["MarketWheelBuffScreens"]),
            ("potion_combat", "PotionIcon", "icons/system/potion_combat.png", (128, 128), False, None, ["MarketWheelBuffScreens"]),
            ("potion_build", "PotionIcon", "icons/system/potion_build.png", (128, 128), False, None, ["MarketWheelBuffScreens"]),
            ("sys_pending_chest", "SystemIcon", "icons/system/sys_pending_chest.png", (128, 128), False, None, ["MarketWheelBuffScreens", "MainHudView"]),
        ],
    ),
    "sheet_wheels_portraits.png": (
        BRAIN_DIR / "crownwood_wheels_portraits_3x3_spritesheet_1797202904948.jpg",
        3,
        3,
        [
            ("wheel_gold_frame", "Wheel", "cards/wheel_gold_frame.png", (256, 256), False, None, ["MarketWheelBuffScreens"]),
            ("wheel_royal_frame", "Wheel", "cards/wheel_royal_frame.png", (256, 256), False, None, ["MarketWheelBuffScreens"]),
            ("wheel_pointer_crest", "Wheel", "cards/wheel_pointer_crest.png", (128, 128), False, None, ["MarketWheelBuffScreens"]),
            ("portrait_king_aurelius", "Portrait", "portraits/portrait_king_aurelius.png", (256, 256), False, None, ["ArmyAndKingScreens", "CollectionBookScreen"]),
            ("portrait_race_human", "Portrait", "portraits/portrait_race_human.png", (256, 256), False, None, ["CollectionBookScreen"]),
            ("portrait_race_dwarf", "Portrait", "portraits/portrait_race_dwarf.png", (256, 256), False, None, ["CollectionBookScreen"]),
            ("portrait_race_orc", "Portrait", "portraits/portrait_race_orc.png", (256, 256), False, None, ["CollectionBookScreen"]),
            ("portrait_unit_paladin", "Portrait", "portraits/portrait_unit_paladin.png", (256, 256), False, None, ["ArmyAndKingScreens", "CollectionBookScreen"]),
            ("portrait_unit_ranged", "Portrait", "portraits/portrait_unit_ranged.png", (256, 256), False, None, ["ArmyAndKingScreens", "CollectionBookScreen"]),
        ],
    ),
}


def remove_white_bg_floodfill(im: Image.Image, tol: int = 34) -> Image.Image:
    """Edge flood-fill removal of near-white background with gentle fringe feathering."""
    rgba = im.convert("RGBA")
    w, h = rgba.size
    px = rgba.load()
    visited = [[False] * w for _ in range(h)]
    q: deque[tuple[int, int]] = deque()

    def is_bg(r: int, g: int, b: int) -> bool:
        return r >= 255 - tol and g >= 255 - tol and b >= 255 - tol and abs(r - g) < 18 and abs(g - b) < 18

    for x in range(w):
        for y in (0, h - 1):
            r, g, b, _ = px[x, y]
            if is_bg(r, g, b) and not visited[y][x]:
                visited[y][x] = True
                q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            r, g, b, _ = px[x, y]
            if is_bg(r, g, b) and not visited[y][x]:
                visited[y][x] = True
                q.append((x, y))

    while q:
        cx, cy = q.popleft()
        px[cx, cy] = (0, 0, 0, 0)
        for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
            if 0 <= nx < w and 0 <= ny < h and not visited[ny][nx]:
                r, g, b, _ = px[nx, ny]
                if is_bg(r, g, b):
                    visited[ny][nx] = True
                    q.append((nx, ny))

    # 1px fringe softening for pixels touching cleared background
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            if r > 215 and g > 215 and b > 215:
                if px[x - 1, y][3] == 0 or px[x + 1, y][3] == 0 or px[x, y - 1][3] == 0 or px[x, y + 1][3] == 0:
                    px[x, y] = (r, g, b, max(0, int((255 - min(r, g, b)) * 3)))
    return rgba


def fit_centered(im: Image.Image, target_size: tuple[int, int], pad_ratio: float = 0.06) -> Image.Image:
    bbox = im.getbbox()
    cropped = im.crop(bbox) if bbox else im
    tw, th = target_size
    max_w = max(8, int(tw * (1.0 - 2 * pad_ratio)))
    max_h = max(8, int(th * (1.0 - 2 * pad_ratio)))
    cw, ch = cropped.size
    scale = min(max_w / max(1, cw), max_h / max(1, ch))
    nw = max(1, int(round(cw * scale)))
    nh = max(1, int(round(ch * scale)))
    resized = cropped.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
    canvas.paste(resized, ((tw - nw) // 2, (th - nh) // 2), resized)
    return canvas


def main() -> None:
    SOURCE_DIR.mkdir(parents=True, exist_ok=True)
    manifest_assets = []

    for sheet_name, (src_path, cols, rows, specs) in SHEETS.items():
        if not src_path.exists():
            raise FileNotFoundError(f"Missing source sheet: {src_path}")
        im = Image.open(src_path).convert("RGBA")
        im.save(SOURCE_DIR / sheet_name, "PNG")
        sw, sh = im.size
        cell_w = sw / cols
        cell_h = sh / rows

        for idx, (asset_id, category, rel_out, target_size, is_slice, slice_center, used_by) in enumerate(specs):
            r = idx // cols
            c = idx % cols
            x0 = int(round(c * cell_w))
            y0 = int(round(r * cell_h))
            x1 = int(round((c + 1) * cell_w))
            y1 = int(round((r + 1) * cell_h))
            cell = im.crop((x0, y0, x1, y1))
            cleaned = remove_white_bg_floodfill(cell)
            pad = 0.03 if is_slice else 0.07
            final_im = fit_centered(cleaned, target_size, pad_ratio=pad)
            out_path = UI_ROOT / rel_out
            out_path.parent.mkdir(parents=True, exist_ok=True)
            final_im.save(out_path, "PNG")

            manifest_assets.append({
                "assetId": asset_id,
                "category": category,
                "sourcePath": f"assets/ui/{rel_out}",
                "sourceSheet": f"assets/ui/source/{sheet_name}",
                "width": target_size[0],
                "height": target_size[1],
                "version": "R21-V1",
                "isNineSlice": is_slice,
                "sliceCenter": slice_center,
                "sliceScale": 1 if is_slice else None,
                "usedBy": used_by,
                "generator": "Nano Banana + tools/process_ui_assets.py",
                "robloxAssetId": "",
                "uploadStatus": "LocalSourceReady_NotUploadedToRoblox",
            })

    manifest = {
        "style": "Crownwood — Krallık El İşçiliği",
        "version": "R21-V1",
        "totalAssets": len(manifest_assets),
        "uploadedCount": 0,
        "notes": "Zero fabricated rbxassetid:// values. Import assets/ui/ via Roblox Studio Asset Manager Bulk Import and bind real IDs in AssetRegistry.luau.",
        "assets": manifest_assets,
    }
    (UI_ROOT / "manifest.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"PROCESSED_UI_ASSETS: total={len(manifest_assets)} sheets={len(SHEETS)} manifest=assets/ui/manifest.json")


if __name__ == "__main__":
    main()
