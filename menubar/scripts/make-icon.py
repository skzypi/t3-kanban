"""Draw the T3 Kanban app icon and write Resources/AppIcon.icns (run from menubar/).

    python3 scripts/make-icon.py

Minimal: black body with sharp corners, red and white. A stage line on top, three columns of
cards; the red card is a session waiting for your answer (the same signal as the menu bar icon).
Needs Pillow (`pip3 install pillow`) and macOS `iconutil`. Only for changing the icon; the
build uses the committed .icns.
"""
import os
import subprocess
import tempfile
from PIL import Image, ImageDraw

S = 1024
INSET = 100  # macOS icon grid: 824 px body, so it matches other icons in size
BLACK = (10, 10, 10, 255)
RED = (227, 0, 27, 255)
WHITE = (242, 242, 242, 255)


def draw(scale: int = 4) -> Image.Image:
    """Draw at 4x and scale down for clean, sharp anti-aliased edges."""
    big = Image.new("RGBA", (S * scale, S * scale), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)

    def rect(x0, y0, x1, y1, color):
        d.rectangle((x0 * scale, y0 * scale, x1 * scale, y1 * scale), fill=color)

    rect(INSET, INSET, S - INSET, S - INSET, BLACK)
    rect(188, 268, 836, 278, WHITE)  # stage line / board header
    columns = [((188, 384), [True, False, False]), ((414, 610), [False, False]), ((640, 836), [False])]
    for (x0, x1), cards in columns:
        y = 318
        for waiting in cards:
            rect(x0, y, x1, y + 96, RED if waiting else WHITE)
            y += 126
    return big.resize((S, S), Image.LANCZOS)


def main() -> None:
    icon = draw()
    with tempfile.TemporaryDirectory() as tmp:
        iconset = os.path.join(tmp, "AppIcon.iconset")
        os.mkdir(iconset)
        for size in (16, 32, 128, 256, 512):
            icon.resize((size, size), Image.LANCZOS).save(os.path.join(iconset, f"icon_{size}x{size}.png"))
            icon.resize((size * 2, size * 2), Image.LANCZOS).save(os.path.join(iconset, f"icon_{size}x{size}@2x.png"))
        subprocess.run(["iconutil", "-c", "icns", iconset, "-o", "Resources/AppIcon.icns"], check=True)


if __name__ == "__main__":
    main()
