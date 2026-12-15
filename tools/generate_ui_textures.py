#!/usr/bin/env python3
"""
tools/generate_ui_textures.py
Generates 6 mathematically seamless, 2x supersampled anti-aliased RGBA white-on-transparent
UI micro-textures under assets/ui/textures/ so Roblox ImageLabel (ScaleType.Tile + ImageColor3)
can tint them to any color across any game genre.
"""

import math
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "assets" / "ui" / "textures"
OUT_DIR.mkdir(parents=True, exist_ok=True)


def make_dot_grid(size: int = 128) -> Image.Image:
    """Evenly-spaced crisp circular micro-dots (4x4 periodic grid = 32px pitch)."""
    s = size * 2
    img = Image.new("RGBA", (s, s), (255, 255, 255, 0))
    draw = ImageDraw.Draw(img)
    step = s // 4
    r = 6  # 3px radius after 2x downsample
    for gx in range(4):
        for gy in range(4):
            cx = gx * step + step // 2
            cy = gy * step + step // 2
            draw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(255, 255, 255, 235))
    return img.resize((size, size), Image.Resampling.LANCZOS)


def make_diamond_mesh(size: int = 128) -> Image.Image:
    """Seamless royal harlequin/diamond lattice with subtle intersection diamonds."""
    s = size * 2
    img = Image.new("RGBA", (s, s), (255, 255, 255, 0))
    draw = ImageDraw.Draw(img)
    step = s // 2  # 2x2 diamond cells per tile
    for ox in range(-step, s + step, step):
        for oy in range(-step, s + step, step):
            pts = [
                (ox + step // 2, oy),
                (ox + step, oy + step // 2),
                (ox + step // 2, oy + step),
                (ox, oy + step // 2),
            ]
            draw.polygon(pts, outline=(255, 255, 255, 190), width=3)
            # Subtle inner diamond node at vertices
            for vx, vy in pts:
                draw.polygon([(vx, vy - 5), (vx + 5, vy), (vx, vy + 5), (vx - 5, vy)], fill=(255, 255, 255, 230))
    return img.resize((size, size), Image.Resampling.LANCZOS)


def make_diagonal_stripe(size: int = 128) -> Image.Image:
    """Seamless 45-degree tactical diagonal pinstripes."""
    s = size * 2
    img = Image.new("RGBA", (s, s), (255, 255, 255, 0))
    draw = ImageDraw.Draw(img)
    spacing = 32  # 16px period after 2x downsample
    stripe_w = 10  # 5px crisp stripe
    for offset in range(-s, s * 2, spacing):
        draw.line([(offset, s), (offset + s, 0)], fill=(255, 255, 255, 200), width=stripe_w)
    return img.resize((size, size), Image.Resampling.LANCZOS)


def make_hex_armor(size: int = 128) -> Image.Image:
    """Seamless armored hexagonal mesh (periodic brick-offset hex grid)."""
    s = size * 2
    img = Image.new("RGBA", (s, s), (255, 255, 255, 0))
    draw = ImageDraw.Draw(img)
    # Periodic pointy-top hex tiling: dx = s/2, dy = s/2
    dx = s / 2.0
    dy = s / 2.0
    rx = dx / 2.0
    ry = dy * (2.0 / 3.0)
    for row in range(-1, 4):
        for col in range(-1, 4):
            cx = col * dx + (dx / 2.0 if row % 2 == 1 else 0.0)
            cy = row * dy
            pts = [
                (cx, cy - ry),
                (cx + rx, cy - ry / 2.0),
                (cx + rx, cy + ry / 2.0),
                (cx, cy + ry),
                (cx - rx, cy + ry / 2.0),
                (cx - rx, cy - ry / 2.0),
            ]
            draw.polygon(pts, outline=(255, 255, 255, 195), width=4)
    return img.resize((size, size), Image.Resampling.LANCZOS)


def make_blueprint_grid(size: int = 128) -> Image.Image:
    """Seamless architectural drafting grid with major lines + corner crosshairs."""
    s = size * 2
    img = Image.new("RGBA", (s, s), (255, 255, 255, 0))
    draw = ImageDraw.Draw(img)
    minor = s // 4
    for i in range(4):
        pos = i * minor
        alpha = 210 if i == 0 else 105
        w = 4 if i == 0 else 2
        draw.line([(pos, 0), (pos, s)], fill=(255, 255, 255, alpha), width=w)
        draw.line([(0, pos), (s, pos)], fill=(255, 255, 255, alpha), width=w)
    # Crisp corner crosshair at (0,0) wrapped cleanly on all 4 tile corners
    arm = 12
    for cx in (0, s):
        for cy in (0, s):
            draw.line([(cx - arm, cy), (cx + arm, cy)], fill=(255, 255, 255, 255), width=4)
            draw.line([(cx, cy - arm), (cx, cy + arm)], fill=(255, 255, 255, 255), width=4)
    return img.resize((size, size), Image.Resampling.LANCZOS)


def make_radial_glow_soft(size: int = 256) -> Image.Image:
    """Smooth quadratic radial white spotlight fading cleanly to 0% alpha at edges."""
    img = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    px = img.load()
    half = (size - 1) / 2.0
    for y in range(size):
        dy = (y - half) / half
        for x in range(size):
            dx = (x - half) / half
            d = math.sqrt(dx * dx + dy * dy)
            if d < 1.0:
                a = int(round(((1.0 - d) ** 1.8) * 255))
                px[x, y] = (255, 255, 255, a)
    return img


def main() -> None:
    specs = [
        ("tex_dot_grid.png", make_dot_grid(128)),
        ("tex_diamond_mesh.png", make_diamond_mesh(128)),
        ("tex_diagonal_stripe.png", make_diagonal_stripe(128)),
        ("tex_hex_armor.png", make_hex_armor(128)),
        ("tex_blueprint_grid.png", make_blueprint_grid(128)),
        ("tex_radial_glow_soft.png", make_radial_glow_soft(256)),
    ]
    for fname, im in specs:
        p = OUT_DIR / fname
        im.save(p, "PNG", optimize=True)
        print(f"Generated {p.relative_to(ROOT)} ({im.size[0]}x{im.size[1]}, {p.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
