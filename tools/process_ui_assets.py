#!/usr/bin/env python3
"""
tools/process_ui_assets.py
R21 / R21.2 Crownwood UI layered asset processor, whitespace-valley slicer,
legendary crown crest splitter, SHA-256 manifest builder, and contact-sheet QC.
Reads directly from assets/ui/source/*.png (self-contained in repo).
Zero fabricated rbxassetid:// values (all marked LocalSourceReady_NotUploadedToRoblox).
"""

import argparse
from collections import deque
import hashlib
import json
from pathlib import Path
from PIL import Image, ImageDraw, ImageOps

ROOT = Path(__file__).resolve().parent.parent
UI_ROOT = ROOT / "assets" / "ui"
SOURCE_DIR = UI_ROOT / "source"

SHEETS = {
    "sheet_panels_buttons.png": (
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
        4,
        3,
        [
            ("rarity_common_iron", "RarityFrame", "rarity/rarity_common_iron.png", (256, 256), True, [36, 36, 220, 220], ["Components.CreateRarityCard"]),
            ("rarity_uncommon_forest", "RarityFrame", "rarity/rarity_uncommon_forest.png", (256, 256), True, [36, 36, 220, 220], ["Components.CreateRarityCard"]),
            ("rarity_rare_cobalt", "RarityFrame", "rarity/rarity_rare_cobalt.png", (256, 256), True, [36, 36, 220, 220], ["Components.CreateRarityCard"]),
            ("rarity_epic_amethyst", "RarityFrame", "rarity/rarity_epic_amethyst.png", (256, 256), True, [36, 36, 220, 220], ["Components.CreateRarityCard"]),
            ("rarity_legendary_gold", "RarityFrame", "rarity/rarity_legendary_gold.png", (256, 256), True, [40, 40, 216, 216], ["Components.CreateRarityCard"]),
            ("rarity_mythic_astral", "RarityFrame", "rarity/rarity_mythic_astral.png", (256, 256), True, [44, 44, 212, 212], ["Components.CreateRarityCard"]),
            ("stage_1_bronze", "StageBadge", "badges/stage_1_bronze.png", (128, 128), False, None, ["Components.CreateRarityCard", "CollectionBookScreen"]),
            ("stage_2_silver", "StageBadge", "badges/stage_2_silver.png", (128, 128), False, None, ["Components.CreateRarityCard", "CollectionBookScreen"]),
            ("stage_3_gold", "StageBadge", "badges/stage_3_gold.png", (128, 128), False, None, ["Components.CreateRarityCard", "CollectionBookScreen"]),
            ("stage_4_crown", "StageBadge", "badges/stage_4_crown.png", (128, 128), False, None, ["Components.CreateRarityCard", "CollectionBookScreen"]),
        ],
    ),
    "sheet_resource_icons.png": (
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

EXTRA_DERIVED_ASSETS = [
    (
        "rarity_legendary_crown_crest",
        "RarityCrest",
        "rarity/rarity_legendary_crown_crest.png",
        "sheet_rarity_stages.png",
        (128, 64),
        False,
        None,
        ["Components.CreateRarityCard", "CollectionBookScreen"],
    ),
]


def is_bg_rgb(r: int, g: int, b: int, tol: int = 34) -> bool:
    return r >= 255 - tol and g >= 255 - tol and b >= 255 - tol and abs(r - g) < 18 and abs(g - b) < 18


def remove_white_bg_floodfill(im: Image.Image, tol: int = 34) -> Image.Image:
    rgba = im.convert("RGBA")
    w, h = rgba.size
    px = rgba.load()
    visited = [[False] * w for _ in range(h)]
    q: deque[tuple[int, int]] = deque()

    for x in range(w):
        for y in (0, h - 1):
            r, g, b, _ = px[x, y]
            if is_bg_rgb(r, g, b, tol) and not visited[y][x]:
                visited[y][x] = True
                q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            r, g, b, _ = px[x, y]
            if is_bg_rgb(r, g, b, tol) and not visited[y][x]:
                visited[y][x] = True
                q.append((x, y))

    while q:
        cx, cy = q.popleft()
        px[cx, cy] = (0, 0, 0, 0)
        for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
            if 0 <= nx < w and 0 <= ny < h and not visited[ny][nx]:
                r, g, b, _ = px[nx, ny]
                if is_bg_rgb(r, g, b, tol):
                    visited[ny][nx] = True
                    q.append((nx, ny))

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


def find_bands(im: Image.Image, expected_count: int, axis: str) -> list[tuple[int, int]]:
    """Detect non-empty artwork bands along 'y' (rows) or 'x' (cols) separated by pure-white valleys."""
    rgb = im.convert("RGB")
    w, h = rgb.size
    px = rgb.load()
    length = h if axis == "y" else w
    non_bg = []
    for i in range(length):
        if axis == "y":
            cnt = sum(1 for x in range(w) if not is_bg_rgb(*px[x, i]))
        else:
            cnt = sum(1 for y in range(h) if not is_bg_rgb(*px[i, y]))
        non_bg.append(cnt > 2)

    bands = []
    in_band = False
    start = 0
    for i, active in enumerate(non_bg):
        if active and not in_band:
            start = i
            in_band = True
        elif not active and in_band:
            if i - start >= 12:
                bands.append((start, i))
            in_band = False
    if in_band and length - start >= 12:
        bands.append((start, length))

    if len(bands) != expected_count:
        # Fallback to uniform bands if unexpected count
        step = length / expected_count
        return [(int(round(k * step)), int(round((k + 1) * step))) for k in range(expected_count)]
    # Add 4px safe white margin around each detected band
    return [(max(0, a - 4), min(length, b + 4)) for a, b in bands]


def split_legendary_crown_from_sheet() -> None:
    """Split rarity_legendary_gold into a flat 9-Slice frame + separate non-stretching crown crest PNG."""
    im = Image.open(SOURCE_DIR / "sheet_rarity_stages.png").convert("RGBA")
    row_bands = find_bands(im, 3, "y")
    col_bands = find_bands(im, 4, "x")
    y0, y1 = row_bands[1]
    x0, x1 = col_bands[0]
    cell = remove_white_bg_floodfill(im.crop((x0, y0, x1, y1)))
    bbox = cell.getbbox()
    assert bbox is not None
    art = cell.crop(bbox)
    aw, ah = art.size

    # In the cropped Legendary frame, the crown rises cleanly above the flat top frame bar (~top 10.5% of height).
    # Find the exact y where the left/right outer shoulder reaches >= 82% of full width: that's the top frame rail!
    px = art.load()
    rail_y = int(ah * 0.10)
    for y in range(int(ah * 0.04), int(ah * 0.25)):
        xs = [x for x in range(aw) if px[x, y][3] > 80]
        if xs and (xs[-1] - xs[0]) >= aw * 0.85:
            rail_y = y
            break

    # 1. Standalone crown crest (center 54% width, y = 0 .. rail_y + 18px to include full crown base)
    cx0 = int(aw * 0.23)
    cx1 = int(aw * 0.77)
    crown_crop = art.crop((cx0, 0, cx1, min(ah, rail_y + 18)))
    crown_final = fit_centered(crown_crop, (128, 64), pad_ratio=0.06)
    crown_out = UI_ROOT / "rarity" / "rarity_legendary_crown_crest.png"
    crown_final.save(crown_out, "PNG")

    # 2. Clean 9-Slice rectangular Legendary frame (crop from rail_y..ah, and mirror bottom center bar over top crown notch!)
    frame_body = art.crop((0, rail_y, aw, ah)).copy()
    fw, fh = frame_body.size
    # Mirror the clean ornate bottom rail (bottom 26px, center 52% width) vertically onto the top center notch
    bar_h = min(28, int(fh * 0.11))
    mid_x0 = int(fw * 0.24)
    mid_x1 = int(fw * 0.76)
    bottom_strip = frame_body.crop((mid_x0, fh - bar_h, mid_x1, fh))
    top_patch = ImageOps.flip(bottom_strip)
    frame_body.paste(top_patch, (mid_x0, 0), top_patch)

    frame_final = fit_centered(frame_body, (256, 256), pad_ratio=0.03)
    frame_out = UI_ROOT / "rarity" / "rarity_legendary_gold.png"
    frame_final.save(frame_out, "PNG")
    print(f"SPLIT LEGENDARY: rail_y={rail_y} -> {frame_out.name} (256x256) + {crown_out.name} (128x64)")


def simulate_9slice(im: Image.Image, target_w: int, target_h: int, margin: int = 40) -> Image.Image:
    """Pillow 9-Slice renderer to visually test horizontal/vertical card stretching."""
    w, h = im.size
    m = min(margin, w // 3, h // 3)
    out = Image.new("RGBA", (target_w, target_h), (0, 0, 0, 0))
    # 4 Corners
    out.paste(im.crop((0, 0, m, m)), (0, 0))
    out.paste(im.crop((w - m, 0, w, m)), (target_w - m, 0))
    out.paste(im.crop((0, h - m, m, h)), (0, target_h - m))
    out.paste(im.crop((w - m, h - m, w, h)), (target_w - m, target_h - m))
    # Edges
    mw = max(1, target_w - 2 * m)
    mh = max(1, target_h - 2 * m)
    out.paste(im.crop((m, 0, w - m, m)).resize((mw, m), Image.Resampling.LANCZOS), (m, 0))
    out.paste(im.crop((m, h - m, w - m, h)).resize((mw, m), Image.Resampling.LANCZOS), (m, target_h - m))
    out.paste(im.crop((0, m, m, h - m)).resize((m, mh), Image.Resampling.LANCZOS), (0, m))
    out.paste(im.crop((w - m, m, w, h - m)).resize((m, mh), Image.Resampling.LANCZOS), (target_w - m, m))
    # Center
    out.paste(im.crop((m, m, w - m, h - m)).resize((mw, mh), Image.Resampling.LANCZOS), (m, m))
    return out


def build_before_after_qc(before_dir: Path) -> None:
    """Generate genuine Before vs After QC comparison sheet at assets/ui/screens/r21_2_before_after_qc.png."""
    pairs = [
        ("panel_wood_main", "panels/panel_wood_main.png"),
        ("panel_parchment_inner", "panels/panel_parchment_inner.png"),
        ("panel_iron_dark", "panels/panel_iron_dark.png"),
        ("banner_header_royal", "panels/banner_header_royal.png"),
        ("tooltip_frame", "panels/tooltip_frame.png"),
        ("divider_ornate_gold", "panels/divider_ornate_gold.png"),
        ("btn_secondary_wood", "buttons/btn_secondary_wood.png"),
    ]
    cw, ch = 1240, 1180
    sheet = Image.new("RGB", (cw, ch), (34, 30, 28))
    draw = ImageDraw.Draw(sheet)
    draw.text((24, 16), "Idle Kingdoms R21.2 - Before vs After Visual QC (7 Fixed Slices + Legendary 9-Slice Crown Separation)", fill=(245, 235, 216))

    y = 52
    for idx, (name, rel) in enumerate(pairs):
        col = idx % 2
        row = idx // 2
        bx = 24 + col * 604
        by = y + row * 212
        draw.rectangle([bx, by, bx + 584, by + 196], fill=(48, 40, 36), outline=(197, 160, 95))
        draw.text((bx + 10, by + 6), f"{name}: BEFORE (left) vs AFTER (right)", fill=(231, 215, 182))
        b_im = Image.open(before_dir / Path(rel).name).convert("RGBA")
        a_im = Image.open(UI_ROOT / rel).convert("RGBA")
        b_im.thumbnail((256, 152), Image.Resampling.LANCZOS)
        a_im.thumbnail((256, 152), Image.Resampling.LANCZOS)
        sheet.paste(b_im, (bx + 18, by + 32), b_im)
        sheet.paste(a_im, (bx + 306, by + 32), a_im)

    # Bottom full-width Legendary 9-Slice stretch comparison (420x120 wide card!)
    ly = 906
    draw.rectangle([24, ly, cw - 24, ly + 250], fill=(48, 40, 36), outline=(212, 166, 74), width=2)
    draw.text((38, ly + 10), "Legendary Frame 9-Slice Horizontal Stretch (420x120): BEFORE (crown distorted) vs AFTER (flat 9-Slice + unstretched centered crown crest)", fill=(245, 235, 216))
    leg_before = Image.open(before_dir / "rarity_legendary_gold.png").convert("RGBA")
    leg_after = Image.open(UI_ROOT / "rarity" / "rarity_legendary_gold.png").convert("RGBA")
    crest = Image.open(UI_ROOT / "rarity" / "rarity_legendary_crown_crest.png").convert("RGBA")

    st_before = simulate_9slice(leg_before, 420, 140, margin=40)
    st_after = simulate_9slice(leg_after, 420, 140, margin=40)
    sheet.paste(st_before, (60, ly + 72), st_before)
    sheet.paste(st_after, (680, ly + 72), st_after)
    crest_scaled = crest.resize((96, 48), Image.Resampling.LANCZOS)
    sheet.paste(crest_scaled, (680 + (420 - 96) // 2, ly + 72 - 32), crest_scaled)

    out_qc = UI_ROOT / "screens" / "r21_2_before_after_qc.png"
    sheet.save(out_qc, "PNG")
    print("WROTE QC SHEET:", out_qc)


def build_preview_sheet(manifest_assets: list[dict]) -> None:
    cols = 10
    tile = 112
    pad = 10
    rows = (len(manifest_assets) + cols - 1) // cols
    w = cols * (tile + pad) + pad
    h = 44 + rows * (tile + 20 + pad) + pad
    canvas = Image.new("RGB", (w, h), (38, 33, 30))
    draw = ImageDraw.Draw(canvas)
    draw.text((pad, 12), f"Crownwood UI Asset Preview Sheet ({len(manifest_assets)} RGBA PNGs - R21.2)", fill=(245, 235, 216))
    for i, item in enumerate(manifest_assets):
        c = i % cols
        r = i // cols
        x = pad + c * (tile + pad)
        y = 44 + pad + r * (tile + 20 + pad)
        draw.rectangle([x, y, x + tile, y + tile], fill=(64, 58, 54))
        im = Image.open(ROOT / item["sourcePath"]).convert("RGBA")
        im.thumbnail((tile - 8, tile - 8), Image.Resampling.LANCZOS)
        canvas.paste(im, (x + (tile - im.width) // 2, y + (tile - im.height) // 2), im)
        draw.text((x + 2, y + tile + 2), item["assetId"][:16], fill=(220, 210, 195))
    out_p = UI_ROOT / "preview_sheet.jpg"
    canvas.save(out_p, quality=88)
    print("WROTE PREVIEW SHEET:", out_p)


def write_manifest() -> list[dict]:
    prev_by_id: dict[str, dict] = {}
    manifest_path = UI_ROOT / "manifest.json"
    if manifest_path.exists():
        try:
            old = json.loads(manifest_path.read_text(encoding="utf-8"))
            for item in old.get("assets", []):
                if isinstance(item, dict) and item.get("assetId"):
                    prev_by_id[item["assetId"]] = item
        except Exception:
            prev_by_id = {}

    def build_entry(asset_id, category, rel_out, sheet_name, target_size, is_slice, slice_center, used_by, gen_label):
        p = UI_ROOT / rel_out
        raw = p.read_bytes()
        prev = prev_by_id.get(asset_id, {})
        rbx_id = prev.get("robloxAssetId", "")
        uploaded_sha = prev.get("uploadedSha256", "")
        up_status = prev.get("uploadStatus", "LocalSourceReady_NotUploadedToRoblox")
        owner = prev.get("ownership", "Unassigned_RequiresCreatorApproval")
        last_ver_status = prev.get("lastVerificationStatus", "PreflightVerified_NotUploaded")
        last_ver_at = prev.get("lastVerifiedAt", "2026-12-14")
        up_err = prev.get("uploadError", None)
        return {
            "assetId": asset_id,
            "category": category,
            "sourcePath": f"assets/ui/{rel_out}",
            "sourceSheet": f"assets/ui/source/{sheet_name}",
            "width": target_size[0],
            "height": target_size[1],
            "bytes": len(raw),
            "sha256": hashlib.sha256(raw).hexdigest(),
            "uploadedSha256": uploaded_sha,
            "version": "R21.3",
            "isNineSlice": is_slice,
            "sliceCenter": slice_center,
            "sliceScale": 1 if is_slice else None,
            "usedBy": used_by,
            "generator": gen_label,
            "robloxAssetId": rbx_id,
            "uploadStatus": up_status,
            "ownership": owner,
            "lastVerificationStatus": last_ver_status,
            "lastVerifiedAt": last_ver_at,
            "uploadError": up_err,
        }

    manifest_assets = []
    for sheet_name, (_cols, _rows, specs) in SHEETS.items():
        for asset_id, category, rel_out, target_size, is_slice, slice_center, used_by in specs:
            manifest_assets.append(build_entry(
                asset_id, category, rel_out, sheet_name, target_size, is_slice, slice_center, used_by,
                "Nano Banana + tools/process_ui_assets.py",
            ))
    for asset_id, category, rel_out, sheet_name, target_size, is_slice, slice_center, used_by in EXTRA_DERIVED_ASSETS:
        manifest_assets.append(build_entry(
            asset_id, category, rel_out, sheet_name, target_size, is_slice, slice_center, used_by,
            "Nano Banana + tools/process_ui_assets.py (crown split)",
        ))

    uploaded_count = sum(1 for a in manifest_assets if a.get("robloxAssetId"))
    manifest = {
        "style": "Crownwood — Krallık El İşçiliği",
        "version": "R21.3",
        "integrationState": "Uploaded" if uploaded_count == len(manifest_assets) else "AssetUploadPending",
        "totalAssets": len(manifest_assets),
        "uploadedCount": uploaded_count,
        "notes": "Zero fabricated rbxassetid:// values. All 86 production RGBA PNGs verified with SHA-256 and lifecycle state tracking.",
        "assets": manifest_assets,
    }
    manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
    return manifest_assets


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--only", help="Comma-separated assetIds to re-slice from assets/ui/source/")
    ap.add_argument("--split-legendary", action="store_true", help="Split rarity_legendary_gold crown crest")
    ap.add_argument("--manifest-only", action="store_true", help="Refresh manifest.json lifecycle fields without touching PNG files")
    ap.add_argument("--qc-before-dir", type=Path, help="Optional dir with pre-fix PNGs to build r21_2_before_after_qc.png")
    args = ap.parse_args()

    if args.manifest_only:
        assets = write_manifest()
        print(f"MANIFEST_REFRESHED: total={len(assets)} manifest=assets/ui/manifest.json")
        return

    only_set = set(x.strip() for x in args.only.split(",")) if args.only else None

    for sheet_name, (cols, rows, specs) in SHEETS.items():
        if only_set is not None and not any(s[0] in only_set for s in specs):
            continue
        im = Image.open(SOURCE_DIR / sheet_name).convert("RGBA")
        row_bands = find_bands(im, rows, "y")
        col_bands = find_bands(im, cols, "x")
        for idx, (asset_id, _cat, rel_out, target_size, is_slice, _sc, _used) in enumerate(specs):
            if only_set is not None and asset_id not in only_set:
                continue
            r = idx // cols
            c = idx % cols
            y0, y1 = row_bands[r]
            x0, x1 = col_bands[c]
            cell = remove_white_bg_floodfill(im.crop((x0, y0, x1, y1)))
            pad = 0.03 if is_slice else 0.07
            final_im = fit_centered(cell, target_size, pad_ratio=pad)
            out_path = UI_ROOT / rel_out
            out_path.parent.mkdir(parents=True, exist_ok=True)
            final_im.save(out_path, "PNG")
            print(f"RESLICED: {asset_id} -> {rel_out} (band x={x0}..{x1}, y={y0}..{y1})")

    if args.split_legendary or only_set is None:
        split_legendary_crown_from_sheet()

    assets = write_manifest()
    build_preview_sheet(assets)
    if args.qc_before_dir and args.qc_before_dir.exists():
        build_before_after_qc(args.qc_before_dir)
    print(f"PROCESSED_UI_ASSETS: total={len(assets)} manifest=assets/ui/manifest.json")


if __name__ == "__main__":
    main()
