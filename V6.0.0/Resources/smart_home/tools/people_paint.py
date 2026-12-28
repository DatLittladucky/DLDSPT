"""Makes the people's textures: cloth and hair in grey so that they can be dyed any colour, and skin.

    python3 people_paint.py <folder of the ara3d-data package>/assets <folder to write to>
"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from people import CAST

GREY = 0.35  # how light dyeable things are on average, before their colour


def linear(v):
    return np.where(v <= 0.04045, v / 12.92, ((v + 0.055) / 1.055) ** 2.4)


def srgb(v):
    return np.where(v <= 0.0031308, v * 12.92, 1.055 * np.maximum(v, 1e-9) ** (1 / 2.4) - 0.055)


def load(folder, name, size, mode="RGB"):
    for ending in (".jpg", ".png"):
        path = os.path.join(folder, "textures", name + ending)
        if os.path.exists(path):
            return Image.open(path).convert(mode).resize((size, size), Image.LANCZOS)
    raise FileNotFoundError(name)


def save(image, to, name, quality=82):
    image.save(os.path.join(to, name + ".webp"), quality=quality, alpha_quality=85, method=6)


def cloth(folder, to, called, source, size, patches=(), region=None):
    """Grey cloth. A patch covers a printed logo with plain cloth from somewhere else."""
    image = load(folder, source, 2048)
    for x, y, radius, from_x, from_y in patches:
        at, cut = [int((v - radius) * 2048) for v in (x, y)], [int((v - radius) * 2048) for v in (from_x, from_y)]
        side = int(radius * 4096)
        mask = Image.new("L", (side, side))
        ImageDraw.Draw(mask).ellipse([12, 12, side - 12, side - 12], fill=255)
        image.paste(image.crop((*cut, cut[0] + side, cut[1] + side)), at, mask.filter(ImageFilter.GaussianBlur(10)))
    light = linear(np.asarray(image.resize((size, size), Image.LANCZOS), float) / 255) @ [0.2126, 0.7152, 0.0722]
    rows, columns = (np.mgrid[0:size, 0:size] + 0.5) / size
    for (left, top, right, bottom), most in (region or {(0, 0, 1, 1): 3.0}).items():
        part = (columns >= left) & (columns < right) & (rows >= top) & (rows < bottom)
        used = part & (light > 0.03) & (light < 0.93)  # not the paper around the pieces
        middle = np.median(light[used])
        light[part & (light >= 0.93)] = middle
        light[part] = np.minimum(light[part] / middle, most) * GREY
    save(Image.fromarray((srgb(np.clip(light, 0, 1)) * 255).astype("u1")).convert("RGB"), to, called)


def bumps(folder, to, called, source, size):
    save(load(folder, source + "_normal", size), to, called + "_bumps", 78)


def cutout(folder, to, called, source, size, grey=True):
    """Something with see-through parts. The colour runs on under them, or its edges would turn dark from afar."""
    image = np.asarray(load(folder, source, size, "RGBA"), float) / 255
    alpha, light = image[..., 3], linear(image[..., :3])
    solid = alpha > alpha.max() * 0.6
    if grey:
        light = np.repeat((light @ [0.2126, 0.7152, 0.0722])[..., None], 3, 2)
        light = np.minimum(light / light[solid].mean() * GREY, 1)
    light = np.where((alpha > 0.1)[..., None], light, light[solid].mean(0))
    save(Image.fromarray((np.dstack([srgb(light), alpha]).clip(0, 1) * 255).astype("u1"), "RGBA"), to, called)


def skin(folder, to, name, source):
    """Only the parts that are ever seen: head, neck, arms and lower legs. The rest is under clothes, so it is plain."""
    image = load(folder, "skin_" + source, 1024)
    plain = np.asarray(image.crop((100, 60, 200, 110)), float).reshape(-1, 3).mean(0)
    cover = Image.new("L", (1024, 1024))
    ImageDraw.Draw(cover).polygon([(280, 250), (660, 250), (650, 640), (470, 690), (290, 640)], fill=255)
    ImageDraw.Draw(cover).rectangle([330, 560, 520, 860], fill=255)
    image.paste(Image.new("RGB", image.size, tuple(int(v) for v in plain)), (0, 0), cover.filter(ImageFilter.GaussianBlur(14)))
    save(image, to, "skin_" + name, 84)


def woven(to):
    """Plain cloth and knitting, for things that are any size: these repeat."""
    y, x = np.mgrid[0:128, 0:128] / 128 * 2 * np.pi
    dice = np.random.default_rng(2)
    fuzz = np.asarray(Image.fromarray(dice.integers(0, 255, (128, 128), "u1")).filter(ImageFilter.GaussianBlur(1)), float) / 255 - 0.5
    for called, light in (("weave", 1 + 0.10 * np.sin(x * 32) * np.sin(y * 32) + 0.05 * np.sin(x * 16 + y * 16) + fuzz * 0.5), ("knit", 0.72 + 0.42 * np.abs(np.sin(x * 4)) ** 0.6 * (0.8 + 0.2 * np.sin(y * 12 + 2 * np.abs(np.sin(x * 4)))) + fuzz * 0.3)):
        save(Image.fromarray((srgb(np.clip(light * GREY, 0, 1)) * 255).astype("u1")).convert("RGB"), to, called)


def words(to):
    """What it says on the back of a hi-vis vest."""
    from PIL import ImageFont
    for word, colors in (("police", ("#16337a", "white")), ("fire", ("#8c1218", "white")), ("ambulance", ("#0f5a35", "white"))):
        image = Image.new("RGB", (256, 64), colors[0])
        font = ImageFont.truetype("DejaVuSans-Bold.ttf", 34 if word == "ambulance" else 48)
        ImageDraw.Draw(image).text((128, 32), word.upper(), colors[1], font, "mm")
        save(image, to, "word_" + word)


if __name__ == "__main__":
    folder, to = sys.argv[1], sys.argv[2]
    os.makedirs(to, exist_ok=True)
    halves = {(0, 0, 1, .41): 1.25, (0, .41, 1, 1): 3.0}  # shirt above, jeans below
    cloth(folder, to, "tee", "outfit_male_casualsuit04", 1024, [(.553, .172, .075, .166, .172)], halves)
    cloth(folder, to, "long", "outfit_male_casualsuit02", 1024, [(.558, .172, .075, .166, .172)], halves)
    cloth(folder, to, "tee_woman", "outfit_female_casualsuit01", 1024, [(.77, .222, .11, .24, .222)], halves)
    cloth(folder, to, "jacket", "outfit_male_casualsuit05", 1024)
    for called, source, size in (("tee", "outfit_male_casualsuit04", 512), ("long", "outfit_male_casualsuit02", 512), ("tee_woman", "outfit_female_casualsuit01", 512), ("jacket", "outfit_male_casualsuit05", 1024)):
        bumps(folder, to, called, source, size)
    for called, source in (("trainers", "outfit_shoes02"), ("leather", "outfit_shoes01")):
        save(load(folder, source, 512), to, called)
    for style in sorted({w["hair"] for w in CAST.values() if w["hair"]}):
        cutout(folder, to, "hair_" + style, "hair_" + style, 1024)
    for brow in sorted({1 + w["seed"] % 12 for w in CAST.values()}):
        cutout(folder, to, "brows_%02d" % brow, "eyebrows_eyebrow0%02d" % brow, 256)
    for color in sorted({w["eyes"] for w in CAST.values()}):
        save(load(folder, "eyes_" + color, 256), to, "eyes_" + color, 90)
    for name, who in CAST.items():
        skin(folder, to, name, who["skin"])
    woven(to)
    words(to)
