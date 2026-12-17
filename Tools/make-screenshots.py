"""Composes the Mac App Store screenshots (2880 x 1800) from window pictures.

Usage: python3 Tools/make-screenshots.py <folder with multiview, controls, shortcuts and audio .png>
(The pictures are the app's own windows drawn at 2x, taken in the demo. Writes AppStore/screenshots/. Needs Pillow.)
"""
import sys
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

SIZE = (2880, 1800)
TOP, BOTTOM = 390, 1750
RED, GREEN, BLUE = (150, 34, 34), (20, 104, 62), (36, 48, 92)
SHOTS = [
    ("multiview", "mac-01-multiview", "Your whole show in one window", "Click a picture to preview it. Double-click to put it on air.",
     "Shown in the built-in demo. Live camera pictures need an HDMI capture device."),
    ("controls", "mac-02-controls", "Every button in reach", "Program, Preview, transitions, keys, media and macros.", None),
    ("shortcuts", "mac-03-shortcuts", "A key for any action", "Even while another app is in front.", None),
    ("audio", "mac-04-audio", "Mix, stream and record", "Faders, meters and timers for the whole show.", None),
]


def font(size, weight):
    face = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", size)
    values = {"Weight": weight, "Optical Size": 28}
    face.set_variation_by_axes([values.get(a["name"].decode() if isinstance(a["name"], bytes) else a["name"], a["default"]) for a in face.get_variation_axes()])
    return face


def stage():
    image = Image.new("RGB", SIZE, (24, 26, 34))
    for x, y, radius, color in [(2650, 200, 1100, RED), (180, 1650, 1100, GREEN), (1440, 900, 900, BLUE)]:
        light = Image.new("L", (SIZE[0] // 8, SIZE[1] // 8), 0)
        ImageDraw.Draw(light).ellipse([(x - radius) / 8, (y - radius) / 8, (x + radius) / 8, (y + radius) / 8], fill=150)
        light = light.filter(ImageFilter.GaussianBlur(radius / 18)).resize(SIZE, Image.BICUBIC)
        image.paste(Image.new("RGB", SIZE, color), (0, 0), light)
    return image


def rounded(window, radius=40):
    mask = Image.new("L", (window.width * 2, window.height * 2), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, mask.width - 1, mask.height - 1], radius * 2, fill=255)
    window.putalpha(ImageChops.multiply(window.split()[3], mask.resize(window.size, Image.LANCZOS)))
    edge = Image.new("RGBA", mask.size, (0, 0, 0, 0))
    ImageDraw.Draw(edge).rounded_rectangle([1, 1, edge.width - 2, edge.height - 2], radius * 2, outline=(255, 255, 255, 60), width=4)
    window.alpha_composite(edge.resize(window.size, Image.LANCZOS))
    return window


source, out = Path(sys.argv[1]), Path(__file__).resolve().parent.parent / "AppStore/screenshots"
for name, file, title, subtitle, note in SHOTS:
    image, window = stage(), Image.open(source / f"{name}.png").convert("RGBA")
    bottom = BOTTOM - (60 if note else 0)
    scale = min(1, (bottom - TOP) / window.height)
    window = rounded(window.resize((round(window.width * scale), round(window.height * scale)), Image.LANCZOS) if scale < 1 else window)
    x, y = (SIZE[0] - window.width) // 2, TOP + (bottom - TOP - window.height) // 2
    shadow = Image.new("L", SIZE, 0)
    shadow.paste(window.split()[3].point(lambda v: v * 7 // 10), (x, y + 30))
    image.paste((0, 0, 0), (0, 0), shadow.filter(ImageFilter.GaussianBlur(45)))
    image.paste(window, (x, y), window)
    draw = ImageDraw.Draw(image)
    draw.text((SIZE[0] / 2, 165), title, font=font(124, 700), fill="white", anchor="mm")
    draw.text((SIZE[0] / 2, 290), subtitle, font=font(56, 500), fill=(205, 208, 218), anchor="mm")
    if note:
        draw.text((SIZE[0] / 2, 1745), note, font=font(34, 400), fill=(170, 174, 186), anchor="mm")
    image.save(out / f"{file}.png", optimize=True)
    print(file, image.size, f"window at {scale:.2f}")
