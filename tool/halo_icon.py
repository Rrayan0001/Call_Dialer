"""Rebuild Halo's flat monochrome launcher icon with Python 3 and Pillow."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageChops

root = Path(__file__).resolve().parents[1]
res = root / 'android/app/src/main/res'
scale = 16
extent = (108 * scale, 108 * scale)


def save(image, path, width):
    path.parent.mkdir(parents=True, exist_ok=True)
    image.resize((width, width), Image.Resampling.LANCZOS).save(path, optimize=True)


def layer(mask, color):
    paint = Image.new('RGBA', extent, color)
    paint.putalpha(mask)
    return paint


# Flat ashy-black background; no gradient, gloss, bevel, or shadow.
bg = Image.new('RGBA', extent, '#111110')

# The original handset outline, kept deliberately simple at launcher size.
phone = Image.new('L', extent)
outline = [(31.5, 41)]


def curve(x1, y1, x2, y2, x3, y3):
    x0, y0 = outline[-1]
    for i in range(1, 81):
        t = i / 80
        u = 1 - t
        outline.append(tuple(u**3 * p + 3 * u * u * t * q + 3 * u * t * t * r + t**3 * s
                             for p, q, r, s in [(x0, x1, x2, x3), (y0, y1, y2, y3)]))


curve(31, 36, 34.5, 32, 40, 31.5)
curve(43, 31.1, 44, 32.3, 45, 34.9)
curve(46, 37.5, 47.1, 40.2, 47.7, 42.6)
curve(48.7, 46.5, 42.4, 48, 44.2, 51.3)
curve(47.5, 57.4, 50.6, 60.5, 56.7, 63.8)
curve(60, 65.6, 61.5, 59.3, 65.4, 60.3)
curve(67.8, 60.9, 70.5, 62, 73.1, 63)
curve(75.7, 64, 76.9, 65, 76.5, 68)
curve(76, 73.5, 72, 77, 67, 76.5)
curve(50, 75, 33, 58, 31.5, 41)
ImageDraw.Draw(phone).polygon([(x * scale, y * scale) for x, y in outline], fill=255)


def oval(width, height):
    mask = Image.new('L', extent)
    ImageDraw.Draw(mask).ellipse(
        tuple(int(v * scale) for v in (64 - width, 44 - height, 64 + width, 44 + height)),
        fill=255,
    )
    return mask.rotate(31, center=(64 * scale, 44 * scale), resample=Image.Resampling.BICUBIC)


# One thin ash ring: the whole brand idea, without effects.
ring = ImageChops.subtract(oval(14.2, 8.6), oval(11.2, 5.8))
mono = ImageChops.lighter(phone, ring)

fg = Image.alpha_composite(layer(ring, '#d9d9d4'), layer(phone, 'white'))

art = Image.alpha_composite(bg, fg).crop((18 * scale, 18 * scale, 90 * scale, 90 * scale))
save(art, root / 'docs/halo-icon.png', 1024)
mask = Image.new('L', art.size)
ImageDraw.Draw(mask).rounded_rectangle((0, 0, art.width - 1, art.height - 1), radius=art.width * .24, fill=255)
art.putalpha(mask)
save(art, root / 'assets/halo.png', 336)

preview = Image.new('RGBA', (540, 196), '#111110')
circle = Image.new('L', art.size)
ImageDraw.Draw(circle).ellipse((0, 0, art.width - 1, art.height - 1), fill=255)
round_icon = art.copy()
round_icon.putalpha(circle)
themed = Image.new('RGBA', art.size, '#ecece7')
themed.paste('#141413', mask=mono.crop((18 * scale, 18 * scale, 90 * scale, 90 * scale)))
themed.putalpha(circle)
for i, icon in enumerate((art, round_icon, themed)):
    preview.alpha_composite(icon.resize((148, 148), Image.Resampling.LANCZOS), (24 + i * 172, 24))
preview.save(root / 'docs/halo-launcher-preview.png')

for density, size in [('mdpi', 48), ('hdpi', 72), ('xhdpi', 96), ('xxhdpi', 144), ('xxxhdpi', 192)]:
    save(art, res / f'mipmap-{density}/ic_launcher.png', size)
    for name, image in [('background', bg), ('foreground', fg), ('mono', mono.convert('RGBA'))]:
        if name == 'mono':
            image.putalpha(mono)
        save(image, res / f'drawable-{density}/halo_{name}.png', size * 9 // 4)
