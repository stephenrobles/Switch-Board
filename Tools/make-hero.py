"""Composes the beard.fm pictures from window captures.

Usage: python3 Tools/make-hero.py <controls.png> <multiview.png> <hero.jpg>
       python3 Tools/make-hero.py <shortcuts.png> <shortcuts.jpg>
(Captures come from `screencapture -o -l<window>` with the app connected to Tools/atem-simulator.py, and are
placed at their own pixel size, never scaled up. Needs Pillow.)
"""
import sys
from PIL import Image, ImageDraw, ImageFilter


def stage(size, glows):
    """A dark studio with soft light: each glow is (x, y, radius, color)."""
    w, h = size
    image = Image.new("RGB", size, (24, 26, 34))
    for x, y, radius, color in glows:
        light = Image.new("L", (w // 8, h // 8), 0)
        box = [(x - radius) / 8, (y - radius) / 8, (x + radius) / 8, (y + radius) / 8]
        ImageDraw.Draw(light).ellipse(box, fill=150)
        light = light.filter(ImageFilter.GaussianBlur(radius / 18)).resize(size, Image.BICUBIC)
        image.paste(Image.new("RGB", size, color), (0, 0), light)
    return image


def place(image, window, x, y):
    margin = 90
    shadow = Image.new("RGBA", (window.width + 2 * margin, window.height + 2 * margin), (0, 0, 0, 0))
    shadow.paste((0, 0, 0, 255), (margin, margin + 18), window.split()[3].point(lambda v: int(v * 0.7)))
    shadow = shadow.filter(ImageFilter.GaussianBlur(28))
    image.paste(shadow, (x - margin, y - margin), shadow)
    image.paste(window, (x, y), window)


def without_address(controls):
    """Takes the simulator's "127.0.0.1 ·" out of the subtitle, leaving the video format."""
    row = (104, 26, 260, 42)
    text = controls.crop((166, row[1], 232, row[3]))
    controls.paste(controls.getpixel((row[2], row[1])), row)
    controls.paste(text, (106, row[1]))
    return controls


*captures, out = sys.argv[1:]
windows = [Image.open(path).convert("RGBA") for path in captures]
RED, GREEN, BLUE = (150, 34, 34), (20, 104, 62), (36, 48, 92)
if len(windows) == 2:
    controls, multiview = windows
    controls = without_address(controls)
    hero = stage((1600, 1000), [(1450, 120, 620, RED), (120, 900, 620, GREEN), (800, 500, 500, BLUE)])
    place(hero, multiview, 1600 - multiview.width - 70, 70)
    place(hero, controls, 70, 1000 - controls.height - 70)
else:
    window = windows[0]
    hero = stage((1200, 750), [(1100, 80, 460, RED), (80, 680, 460, GREEN)])
    place(hero, window, (1200 - window.width) // 2, (750 - window.height) // 2)
hero.save(out, quality=88)
print(out, hero.size)
