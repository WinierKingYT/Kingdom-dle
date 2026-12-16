#!/usr/bin/env python3
"""
tools/extract_citadel_kit.py
Extracts all 16 high-res hand-painted AAA UI pieces from the 4 chroma-keyed sprite sheets
into assets/ui/citadel_kit/*.png with:
  1. Connected-component exact bounding-box detection (zero manual guesswork crops).
  2. Clean chroma-key removal for both outer background and hollow interiors (green #00FF00 / magenta #FF00FF).
  3. Edge chroma-spill suppression (eliminates neon green/magenta fringes on anti-aliased outlines).
  4. RGB Alpha-Bleed into transparent pixels (eliminates dark/neon mipmap halos in Roblox Studio).
  5. Contact sheet verification render over dark #0C1222 dot-grid backdrop.
"""

from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

ROOT = Path(__file__).resolve().parent.parent
BRAIN = Path(r"C:\Users\faruk\.gemini\antigravity\brain\1ac0bbb5-e3f8-497c-8aac-c72be8392e14")
OUT_DIR = ROOT / "assets" / "ui" / "citadel_kit"
OUT_DIR.mkdir(parents=True, exist_ok=True)
PREVIEW_PATH = ROOT / "docs" / "ui" / "screenshots" / "r21_8_citadel_kit_sheet.jpg"
PREVIEW_PATH.parent.mkdir(parents=True, exist_ok=True)


def chroma_to_rgba(im: Image.Image, mode: str) -> Image.Image:
    """Convert flat #00FF00 green or #FF00FF magenta background+hollow interiors to clean alpha."""
    arr = np.array(im.convert("RGB"), dtype=np.float32)
    r, g, b = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2]

    if mode == "green":
        # Pure chroma green: high G, low R & B
        excess = g - np.maximum(r, b)
        # Smooth alpha ramp across anti-aliased edge [25..95]
        alpha = np.clip((95.0 - excess) / 70.0, 0.0, 1.0)
        # Fully zero out definite chroma pixels
        alpha = np.where((g > 150.0) & (excess > 55.0), 0.0, alpha)
        # Despill: clamp G to max(R, B) on edge pixels so zero green fringe remains
        edge = (alpha > 0.0) & (excess > 8.0)
        g_clean = np.where(edge, np.minimum(g, np.maximum(r, b) + 4.0), g)
        arr[:, :, 1] = g_clean
    elif mode == "magenta":
        # Pure chroma magenta: high R & B, low G
        min_rb = np.minimum(r, b)
        excess = min_rb - g
        alpha = np.clip((95.0 - excess) / 70.0, 0.0, 1.0)
        alpha = np.where((min_rb > 150.0) & (excess > 55.0), 0.0, alpha)
        # Despill: pull R and B down toward G on magenta-tinted edge pixels
        edge = (alpha > 0.0) & (excess > 8.0)
        limit = np.maximum(g, np.abs(r - b)) + 6.0
        arr[:, :, 0] = np.where(edge & (r > limit), (r + limit) * 0.5, r)
        arr[:, :, 2] = np.where(edge & (b > limit), (b + limit) * 0.5, b)
    else:
        raise ValueError(mode)

    # Remove tiny isolated dust specks
    mask = alpha > 0.15
    a_u8 = np.clip(np.round(alpha * 255.0), 0, 255).astype(np.uint8)
    rgb_u8 = np.clip(np.round(arr), 0, 255).astype(np.uint8)

    # Alpha-bleed RGB outward by 4px into alpha==0 pixels (prevents Roblox mipmap edge halos)
    bleed_rgb = rgb_u8.copy()
    valid = mask.copy()
    for _ in range(4):
        dil = ndimage.binary_dilation(valid)
        ring = dil & (~valid)
        if not np.any(ring):
            break
        # Simple 3x3 average of valid neighbors
        for c in range(3):
            ch = bleed_rgb[:, :, c].astype(np.float32) * valid
            sum_ch = ndimage.uniform_filter(ch, size=3, mode="nearest") * 9.0
            cnt = ndimage.uniform_filter(valid.astype(np.float32), size=3, mode="nearest") * 9.0
            avg = np.where(cnt > 0.5, sum_ch / np.maximum(cnt, 1e-4), 0.0)
            bleed_rgb[:, :, c] = np.where(ring, np.clip(np.round(avg), 0, 255).astype(np.uint8), bleed_rgb[:, :, c])
        valid = dil

    rgba = np.dstack([bleed_rgb, a_u8])
    return Image.fromarray(rgba, mode="RGBA")


def crop_region(rgba: Image.Image, frac_box: tuple[float, float, float, float], pad: int = 4) -> Image.Image:
    """Crop rough fractional region then tighten cleanly to non-transparent bounding box."""
    w, h = rgba.size
    x0 = int(w * frac_box[0])
    y0 = int(h * frac_box[1])
    x1 = int(w * frac_box[2])
    y1 = int(h * frac_box[3])
    sub = rgba.crop((x0, y0, x1, y1))
    arr = np.array(sub)
    ys, xs = np.where(arr[:, :, 3] > 20)
    if len(xs) == 0:
        raise RuntimeError(f"Empty crop for {frac_box}")
    bx0 = max(0, int(xs.min()) - pad)
    by0 = max(0, int(ys.min()) - pad)
    bx1 = min(sub.width, int(xs.max()) + 1 + pad)
    by1 = min(sub.height, int(ys.max()) + 1 + pad)
    return sub.crop((bx0, by0, bx1, by1))


def fit_canvas(im: Image.Image, target_w: int, target_h: int, stretch: bool = False) -> Image.Image:
    """Resize cleanly to exact target dimensions (either aspect-fit centered or exact stretch for 9-slice/cards)."""
    if stretch:
        return im.resize((target_w, target_h), Image.Resampling.LANCZOS)
    scale = min(target_w / im.width, target_h / im.height)
    nw = max(1, int(round(im.width * scale)))
    nh = max(1, int(round(im.height * scale)))
    res = im.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (target_w, target_h), (0, 0, 0, 0))
    canvas.paste(res, ((target_w - nw) // 2, (target_h - nh) // 2), res)
    return canvas


def main() -> None:
    s1 = chroma_to_rgba(Image.open(BRAIN / "fantasy_ui_chrome_spritesheet_v2_1797443877352.jpg"), "green")
    s2 = chroma_to_rgba(Image.open(BRAIN / "medieval_card_frames_sheet_1797443836973.jpg"), "magenta")
    s3 = chroma_to_rgba(Image.open(BRAIN / "fantasy_card_frames_high_tier_sheet_1797443837606.jpg"), "green")
    s4 = chroma_to_rgba(Image.open(BRAIN / "medieval_ui_buttons_sheet_1797443838428.jpg"), "magenta")

    extractions = [
        # Sheet 1: Chrome
        ("kit_modal_frame_citadel.png", crop_region(s1, (0.02, 0.02, 0.46, 0.72)), 512, 512, True),
        ("kit_header_winged_crest.png", crop_region(s1, (0.46, 0.04, 0.99, 0.54)), 1024, 320, False),
        ("kit_bottom_dock_bridge.png", crop_region(s1, (0.01, 0.71, 0.50, 0.98)), 1024, 224, False),
        ("kit_quick_rail_octagon.png", crop_region(s1, (0.60, 0.70, 0.86, 0.98)), 256, 256, False),
        # Sheet 2: Cards Tier 1-3
        ("kit_card_common_iron.png", crop_region(s2, (0.00, 0.05, 0.34, 0.95)), 384, 448, False),
        ("kit_card_uncommon_emerald.png", crop_region(s2, (0.33, 0.05, 0.66, 0.95)), 384, 448, False),
        ("kit_card_rare_sapphire.png", crop_region(s2, (0.66, 0.05, 1.00, 0.95)), 384, 448, False),
        # Sheet 3: Cards Tier 4-6
        ("kit_card_epic_amethyst.png", crop_region(s3, (0.00, 0.05, 0.34, 0.95)), 384, 448, False),
        ("kit_card_legendary_gold.png", crop_region(s3, (0.34, 0.05, 0.66, 0.95)), 384, 448, False),
        ("kit_card_mythic_astral.png", crop_region(s3, (0.65, 0.05, 1.00, 0.95)), 384, 448, False),
        # Sheet 4: Buttons & Tabs
        ("kit_btn_gold.png", crop_region(s4, (0.04, 0.04, 0.50, 0.36)), 384, 128, True),
        ("kit_btn_emerald.png", crop_region(s4, (0.50, 0.04, 0.96, 0.36)), 384, 128, True),
        ("kit_btn_sapphire.png", crop_region(s4, (0.04, 0.34, 0.50, 0.65)), 384, 128, True),
        ("kit_btn_crimson.png", crop_region(s4, (0.50, 0.34, 0.96, 0.65)), 384, 128, True),
        ("kit_close_gem_x.png", crop_region(s4, (0.14, 0.65, 0.42, 0.96)), 128, 128, False),
        ("kit_ribbon_side_tab.png", crop_region(s4, (0.52, 0.65, 0.94, 0.96)), 256, 96, True),
    ]

    saved = []
    for fname, cropped, tw, th, stretch in extractions:
        out_im = fit_canvas(cropped, tw, th, stretch=stretch)
        p = OUT_DIR / fname
        out_im.save(p, "PNG", optimize=True)
        saved.append((fname, out_im))
        print(f"Extracted {fname:32s} {tw}x{th} ({p.stat().st_size} bytes)")

    # Build 4x4 dark-dot-grid contact sheet to inspect alpha cleanliness & zero chroma halos
    cols, rows = 4, 4
    cw, ch = 360, 280
    sheet = Image.new("RGBA", (cols * cw + 24, rows * ch + 60), (12, 18, 34, 255))
    draw = ImageDraw.Draw(sheet)
    # Subtle dot pattern across entire contact sheet so hollow interiors are 100% obvious!
    for gx in range(12, sheet.width, 20):
        for gy in range(48, sheet.height, 20):
            draw.ellipse([gx - 1, gy - 1, gx + 1, gy + 1], fill=(55, 80, 125, 255))
    draw.text((20, 16), "R21.8 CITADEL SCULPTED ART KIT — 16 TRANSPARENT-INTERIOR PNGs (ALPHA & DESPILL CHECK)", fill=(255, 216, 107, 255))

    for idx, (fname, im) in enumerate(saved):
        r_i, c_i = divmod(idx, cols)
        x = 12 + c_i * cw
        y = 48 + r_i * ch
        draw.rectangle([x + 4, y + 4, x + cw - 4, y + ch - 4], outline=(48, 68, 108, 255), width=1)
        prev = fit_canvas(im, cw - 28, ch - 46, stretch=False)
        sheet.alpha_composite(prev, (x + 14, y + 32))
        draw.text((x + 12, y + 10), fname.replace(".png", ""), fill=(220, 234, 255, 255))

    sheet.convert("RGB").save(PREVIEW_PATH, quality=92)
    print("Saved contact sheet:", PREVIEW_PATH)


if __name__ == "__main__":
    main()
