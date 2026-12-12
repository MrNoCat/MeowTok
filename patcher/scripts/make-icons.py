# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
"""Builds the Meow Patcher icon: the mod's cloud (build/appicon.png) + a wrench badge, then all PNG sizes.
Usage: python3 make-icons.py <repo-root>   (needs Pillow)"""
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw

root = Path(sys.argv[1])
src = Image.open(root / "build" / "appicon.png").convert("RGBA").resize((1024, 1024), Image.LANCZOS)
out = root / "patcher" / "Resources"

S = 4  # supersampling for smooth edges
badge = Image.new("RGBA", (1024 * S, 1024 * S), (0, 0, 0, 0))
d = ImageDraw.Draw(badge)
navy, sky, cloud = (15, 42, 77, 255), (182, 228, 252, 255), (111, 159, 244, 255)

# Badge disc in the lower-right corner, with a sky ring so it reads on the cloud.
cx, cy, r = 742 * S, 742 * S, 218 * S
d.ellipse([cx - r - 18 * S, cy - r - 18 * S, cx + r + 18 * S, cy + r + 18 * S], fill=sky)
d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=navy)

# Wrench at 45°: a handle bar plus an open-jaw head, drawn in a local frame then rotated.
w = Image.new("RGBA", (440 * S, 440 * S), (0, 0, 0, 0))
wd = ImageDraw.Draw(w)
m = 220 * S
wd.rounded_rectangle([m - 34 * S, m - 40 * S, m + 34 * S, m + 175 * S], radius=34 * S, fill=sky)
head_r = 92 * S
hy = m - 92 * S
wd.ellipse([m - head_r, hy - head_r, m + head_r, hy + head_r], fill=sky)
wd.rectangle([m - 36 * S, hy - head_r - 4 * S, m + 36 * S, hy - 10 * S], fill=(0, 0, 0, 0))
wd.ellipse([m - 36 * S, hy - 46 * S, m + 36 * S, hy + 26 * S], fill=(0, 0, 0, 0))
wd.ellipse([m - 13 * S, m + 128 * S, m + 13 * S, m + 154 * S], fill=navy)
w = w.rotate(-45, resample=Image.BICUBIC)
badge.alpha_composite(w, (cx - w.width // 2, cy - w.height // 2))

badge = badge.resize((1024, 1024), Image.LANCZOS)
icon = src.copy()
icon.alpha_composite(badge)
icon = icon.convert("RGB")  # iOS icons must not have alpha
icon.save(out / "AppIcon1024.png")

sizes = {
    "AppIcon60x60@2x.png": 120, "AppIcon60x60@3x.png": 180,
    "AppIcon76x76@2x~ipad.png": 152, "AppIcon76x76~ipad.png": 76,
}
for name, px in sizes.items():
    icon.resize((px, px), Image.LANCZOS).save(out / name)
(out / "AppIcon1024.png").unlink()

# In-app header logo: the plain cloud, as the mod shows it.
src.convert("RGB").resize((180, 180), Image.LANCZOS).save(out / "Logo@3x.png")
src.convert("RGB").resize((120, 120), Image.LANCZOS).save(out / "Logo@2x.png")
print("icons written to", out)
