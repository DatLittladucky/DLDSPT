"""Makes the pictures for the woods: ground, bark, twigs, leaves and wood.

    python3 woods_paint.py <folder with the photo scans, see CREDITS.md> <folder to write to>
"""
import glob, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import binary_opening, find_objects, gaussian_filter, label

FINE = 4  # drawn this much bigger, then shrunk


def save(image, to, name, quality=80):
    image.save(os.path.join(to, name + ".webp"), quality=quality, alpha_quality=80, method=6)


def find(folder, name, what, size="1k"):
    found = glob.glob(os.path.join(folder, "*", name, size.upper() + "-JPG" if name[0].isupper() else size, f"*{what}*"))
    if not found:
        raise FileNotFoundError(f"{name} {what} {size}")
    return Image.open(sorted(found, key=len)[0])


# ---------- twigs ----------
def spray(dice, size, thick, colors, side=0.42, fork=2, droop=0.0):
    """One spray of bare twigs, growing from the middle of the bottom edge to the top."""
    big = size * FINE
    image = Image.new("RGBA", (big, big))
    pen = ImageDraw.Draw(image)

    def shoot(at, angle, long, wide, left):
        points, a = [at], angle
        steps = max(4, int(long / (big * 0.02)))
        for _ in range(steps):
            a += dice.normal(0, 0.07) + droop * 0.02 * np.sign(np.sin(a) + 1e-9)
            x, y = points[-1]
            points.append((x + np.sin(a) * long / steps, y - np.cos(a) * long / steps))
        for i in range(steps):
            w = max(1.0, wide * (1 - 0.75 * i / steps))
            shade = colors[0] + (colors[1] - colors[0]) * min(1, i / steps + (fork - left) * 0.3) * 1.0
            shade = np.clip(shade * dice.uniform(0.85, 1.15), 0, 255).astype(int)
            pen.line([points[i], points[i + 1]], fill=(*shade, 255), width=int(round(w)))
        if left == 0:
            return
        hand = dice.choice([-1, 1])
        gap = 0.075 if left == fork else 0.13
        for part in np.arange(0.12, 0.97, gap):
            hand = -hand
            i = int(min(part + dice.uniform(-0.02, 0.02), 0.97) * steps)
            if dice.random() < 0.9:
                shoot(points[i], angle + hand * np.radians(dice.uniform(32, 58)), long * side * (1 - part * 0.55) * dice.uniform(0.6, 1.15), max(1.0, wide * 0.5), left - 1)

    shoot((big / 2, big * 0.995), dice.normal(0, 0.05), big * 0.93, thick * FINE, fork)
    return image.resize((size, size), Image.LANCZOS)


def run_on(image):
    """Lets the colour run on under the see-through parts, or the edges would turn dark from afar."""
    a = np.asarray(image, float)
    weight = a[..., 3] / 255
    color = a[..., :3] * weight[..., None]
    out, left = np.zeros_like(color), np.ones_like(weight)
    for blur in (0, 1.5, 4, 12, 40):
        c = gaussian_filter(color, (blur, blur, 0)) if blur else color
        w = gaussian_filter(weight, blur) if blur else weight
        here = left * np.clip(w * 4, 0, 1)
        out += here[..., None] * c / np.maximum(w, 1e-4)[..., None]
        left -= here
    out += left[..., None] * color.sum((0, 1)) / weight.sum()
    return Image.fromarray(np.dstack([np.clip(out, 0, 255), a[..., 3]]).astype("u1"), "RGBA")


def twigs(to, name, seed, colors, **shape):
    dice = np.random.default_rng(seed)
    sheet = Image.new("RGBA", (1024, 1024))
    for i in range(4):
        sheet.paste(spray(dice, 512, 3.2, [np.array(c, float) for c in colors], **shape), ((i % 2) * 512, (i // 2) * 512))
    save(run_on(sheet), to, name, 70)


# ---------- leaves ----------
def cut_out(folder, atlas, light=1.0, tint=(1, 1, 1), gray=0.0):
    """Every leaf of a photographed set, each on its own see-through picture with its stalk down."""
    mask = np.asarray(find(folder, atlas, "_Opacity").convert("L"))
    color = np.asarray(graded(find(folder, atlas, "_Color"), gray=gray, light=light, tint=tint))
    pieces, _ = label(binary_opening(mask > 110, iterations=2))
    leaves = []
    for i, box in enumerate(find_objects(pieces), 1):
        inside = pieces[box] == i
        if inside.sum() < 4000:
            continue
        soft = gaussian_filter(inside.astype(float), 0.7)
        leaves.append(Image.fromarray(np.dstack([color[box], (np.clip(soft * 1.6 - 0.3, 0, 1) * 255)]).astype("u1"), "RGBA"))
    return leaves


def fitted(leaf, size, turn=0.0):
    leaf = leaf.rotate(turn, Image.BICUBIC, expand=True)
    leaf = leaf.crop(leaf.getbbox())
    part = size / max(leaf.size)
    return leaf.resize((max(1, int(leaf.width * part)), max(1, int(leaf.height * part))), Image.LANCZOS)


def darker(image, by):
    a = np.asarray(image, float).copy()
    a[..., :3] = np.clip(a[..., :3] * by, 0, 255)
    return Image.fromarray(a.astype("u1"), "RGBA")


def fallen(folder, to):
    """Sixteen single leaves, some fresher than others."""
    dice = np.random.default_rng(5)
    oak, beech = [cut_out(folder, n, gray=0.42) for n in ("LeafSet012", "LeafSet011")]
    beech += cut_out(folder, "LeafSet015", gray=0.3, tint=(1.0, 0.86, 0.72))[:3]
    sheet = Image.new("RGBA", (1024, 1024))
    for i in range(16):
        among = oak if i % 2 else beech
        leaf = fitted(darker(among[(i // 2) % len(among)], dice.uniform(0.3, 0.66) * np.array([1, 0.93, 0.86])), 240, dice.uniform(0, 360))
        sheet.paste(leaf, ((i % 4) * 256 + 128 - leaf.width // 2, (i // 4) * 256 + 128 - leaf.height // 2))
    save(run_on(sheet), to, "leaves", 76)


def hung(folder, to, name, atlas, seed, count, size, light, tint, gray=0.0, **shape):
    """Twigs that still have leaves on them."""
    dice = np.random.default_rng(seed)
    leaves = cut_out(folder, atlas, gray=gray, tint=tint)
    sheet = Image.new("RGBA", (1024, 1024))
    for cell in range(4):
        twig = spray(dice, 512, 2.6, [np.array([66, 54, 46.0]), np.array([80, 60, 48.0])], **shape)
        on = np.argwhere(np.asarray(twig)[..., 3] > 150)
        for y, x in on[dice.integers(len(on), size=count)]:
            if y > 490:
                continue
            s = size * dice.uniform(0.7, 1.2)
            leaf = fitted(darker(leaves[dice.integers(len(leaves))], dice.uniform(*light)), s, 180 + dice.normal(0, 55))
            twig.alpha_composite(leaf, (int(np.clip(x - leaf.width / 2, 0, 511 - leaf.width)), int(np.clip(y - leaf.height * 0.1, 0, 511 - leaf.height))))
        sheet.paste(twig, ((cell % 2) * 512, (cell // 2) * 512))
    save(run_on(sheet), to, name, 72)


def holly(to, seed=8):
    """Sprigs of stiff dark leaves with spines and a shine on them, and here and there some berries."""
    dice = np.random.default_rng(seed)
    big = 512 * FINE
    sheet = Image.new("RGBA", (1024, 1024))
    for cell in range(4):
        image = Image.new("RGBA", (big, big))
        pen = ImageDraw.Draw(image)
        shoots = [((big * 0.5, big * 0.99), dice.normal(0, 0.05), big * 0.86)]
        for part in (0.25, 0.42, 0.58, 0.7):
            side = dice.choice([-1, 1]) if part == 0.25 else -side
            root, a, long = shoots[0]
            shoots.append(((root[0] + np.sin(a) * long * part, root[1] - np.cos(a) * long * part), a + side * dice.uniform(0.6, 1.0), long * dice.uniform(0.34, 0.5)))
        for root, a, long in shoots:
            pen.line([root, (root[0] + np.sin(a) * long, root[1] - np.cos(a) * long)], fill=(52, 60, 34, 255), width=int(big * 0.007))
        for root, a, long in shoots:
            count = int(long / (big * 0.05))
            for i in range(count):
                part = (i + 0.6) / count
                hold = np.array([root[0] + np.sin(a) * long * part, root[1] - np.cos(a) * long * part])
                way = a + (1 if i % 2 else -1) * dice.uniform(0.7, 1.25) * (1 - 0.6 * part)
                length = big * dice.uniform(0.10, 0.145)
                wide = length * dice.uniform(0.22, 0.29) * dice.uniform(0.55, 1)
                along, across = np.array([np.sin(way), -np.cos(way)]), np.array([np.cos(way), np.sin(way)])
                rim = lambda t, s: hold + along * length * t + across * s * wide * (np.sin(np.pi * t ** 0.85) ** 0.75) * (1 + 0.42 * (abs((t * 4.5) % 1 - 0.5) * 2) ** 2.5 - 0.14)
                t = np.linspace(0, 1, 46)
                green = np.array([28, 46, 24.0]) * dice.uniform(0.7, 1.35) + [dice.uniform(0, 10), 0, 0]
                for s in (-1, 1):
                    shape = [tuple(rim(v, s)) for v in t] + [tuple(hold + along * length), tuple(hold)]
                    pen.polygon(shape, fill=(*np.clip(green * (1.22 if s > 0 else 0.86), 0, 255).astype(int), 255))
                gloss = [tuple(hold + along * length * v + across * wide * 0.42 * np.sin(np.pi * v)) for v in np.linspace(0.18, 0.8, 12)]
                pen.line(gloss, fill=(*np.clip(green * 1.5 + 30, 0, 255).astype(int), 255), width=int(wide * 0.16))
                pen.line([tuple(hold), tuple(hold + along * length * 0.95)], fill=(*np.clip(green * 1.5 + [22, 26, 8], 0, 255).astype(int), 255), width=int(big * 0.0022))
            if dice.random() < 0.35 and long < big * 0.7:
                for _ in range(dice.integers(3, 7)):
                    x, y = np.array([root[0] + np.sin(a) * long * 0.2, root[1] - np.cos(a) * long * 0.2]) + dice.normal(0, big * 0.014, 2)
                    r = big * 0.0095
                    pen.ellipse([x - r, y - r, x + r, y + r], fill=(142, 18, 14, 255))
                    pen.ellipse([x - r * 0.5, y - r * 0.6, x, y - r * 0.1], fill=(214, 96, 84, 255))
        sheet.paste(image.resize((512, 512), Image.LANCZOS), ((cell % 2) * 512, (cell // 2) * 512))
    save(run_on(sheet), to, "holly", 76)


def fronds(to, name, seed, colors, wide, pairs, torn, slim):
    """Four fronds. Bracken is as wide as it is long and has leaflets on its leaflets' leaflets, a fern is narrow."""
    dice = np.random.default_rng(seed)
    big = 512 * FINE
    deepest = len(pairs)
    sheet = Image.new("RGBA", (1024, 1024))
    for cell in range(4):
        image = Image.new("RGBA", (big, big))
        pen = ImageDraw.Draw(image)
        base = np.array(colors[cell % len(colors)], float)

        def blade(at, a, long, level):
            """A stalk with leaflets on both sides, which may have leaflets of their own."""
            x, y = at
            steps, points, bend = 14, [at], dice.normal(0, 0.012 if level == 0 else 0.03)
            for i in range(steps):
                a += bend + dice.normal(0, 0.012)
                x, y = x + np.sin(a) * long / steps, y - np.cos(a) * long / steps
                points.append((x, y))
            stalk = np.clip(base * (0.62, 0.7, 0.8)[level], 0, 255).astype(int)
            pen.line(points, fill=(*stalk, 255), width=max(2, int(big * (0.0062, 0.0028, 0.0014)[level])))
            if level == deepest:
                color = np.clip(base * dice.uniform(0.6, 1.3), 0, 255).astype(int)
                for i in range(1, steps):
                    px, py = points[i]
                    w = long * slim * (1 - i / steps) ** 0.8 * (1.0 if i % 2 else 0.35) + 1.2
                    c, s = np.cos(a) * w, np.sin(a) * w
                    r = long / steps * 0.62
                    pen.polygon([(px - c - np.sin(a) * r, py - s + np.cos(a) * r), (px + c - np.sin(a) * r, py + s + np.cos(a) * r), (px + c * 0.7 + np.sin(a) * r, py + s * 0.7 - np.cos(a) * r), (px - c * 0.7 + np.sin(a) * r, py - s * 0.7 - np.cos(a) * r)], fill=(*color, 255))
                return
            first = (0.14, 0.05, 0.05)[level]
            for i in range(pairs[level]):
                part = first + (0.985 - first) * i / pairs[level]
                px, py = points[int(part * steps)]
                spot = np.array(points[int(part * steps)]) + (np.array(points[min(int(part * steps) + 1, steps)]) - points[int(part * steps)]) * (part * steps % 1)
                swell = np.sin(np.pi * np.clip(part * 0.75 + 0.25, 0, 1)) ** 0.7 if level == 0 and deepest == 1 else (1 - part) ** 0.8
                size = long * wide[level] * swell + big * 0.006
                for hand in (-1, 1):
                    if dice.random() > torn:
                        blade(tuple(spot), a + hand * np.radians(dice.uniform(56, 80)), size * dice.uniform(0.75, 1.1), level + 1)

        blade((big / 2, big * 0.99), dice.normal(0, 0.03), big * 0.95, 0)
        sheet.paste(image.resize((512, 512), Image.LANCZOS), ((cell % 2) * 512, (cell // 2) * 512))
    save(run_on(sheet), to, name, 74)


def straw(to, seed=3):
    """Colours for blades of grass, side by side: mostly dead, a few still green. Tips are up."""
    dice = np.random.default_rng(seed)
    a = np.zeros((128, 64, 3))
    for x in range(64):
        dead = dice.random() < 0.78
        tip = np.array([150, 128, 88.0]) * dice.uniform(0.7, 1.1) if dead else np.array([88, 98, 44.0]) * dice.uniform(0.7, 1.05)
        root = np.array([74, 64, 36.0]) * dice.uniform(0.7, 1.0) if dead else np.array([46, 58, 22.0])
        a[:, x] = tip + (root - tip) * np.linspace(0, 1, 128)[:, None] ** 1.4
    a *= 0.94 + 0.12 * dice.random((128, 64, 1))
    save(Image.fromarray(np.clip(a, 0, 255).astype("u1")), to, "grass", 88)


# ---------- photographs ----------
def graded(image, gray=0.0, light=1.0, tint=(1, 1, 1), contrast=1.0):
    """The same picture with less colour, or lighter, or both."""
    a = np.asarray(image.convert("RGB"), float) / 255
    a = a + ((a @ [0.3, 0.59, 0.11])[..., None] - a) * gray
    mean = a.mean((0, 1))
    return Image.fromarray((np.clip((mean + (a - mean) * contrast) * light * tint, 0, 1) * 255).astype("u1"))


def photo(folder, to, name, source, size, bumps=None, quality=78, **grade):
    image = find(folder, source, "_diff_" if source[0].islower() else "_Color")
    save(graded(image, **grade).resize(size, Image.LANCZOS), to, name, quality)
    if bumps:
        save(find(folder, source, "nor_gl" if source[0].islower() else "NormalGL").convert("RGB").resize(bumps, Image.LANCZOS), to, name + "_bumps", 72)


def birch(to, seed=4):
    """White bark that peels in thin dark lines, black where it has cracked."""
    dice = np.random.default_rng(seed)
    noise = lambda y, x: (lambda n: (n - n.min()) / np.ptp(n))(gaussian_filter(dice.normal(size=(1024, 512)), (y, x), mode="wrap"))
    base = np.array([146, 141, 130.0]) * (0.84 + 0.2 * noise(18, 40) + 0.08 * noise(1.5, 9))[..., None]
    base += (noise(60, 20)[..., None] - 0.5) * [26, 14, -6]
    dark = np.zeros((1024, 512))
    for _ in range(330):  # lenticels
        y, x, long, thick = dice.integers(1024), dice.integers(512), dice.integers(8, 70), dice.uniform(0.7, 2.6)
        across = np.arange(-long, long + 1)
        for d in range(-3, 4):
            dark[(y + d) % 1024, (x + across) % 512] = np.maximum(dark[(y + d) % 1024, (x + across) % 512], np.clip(thick - abs(d), 0, 1) * (1 - (across / long) ** 2) * dice.uniform(0.35, 0.9))
    cracks = np.clip((noise(22, 13) - 0.70) * 9, 0, 1) * np.clip(noise(3, 8) * 2.2 - 0.35, 0, 1)
    dark = np.clip(np.maximum(gaussian_filter(dark, 0.6, mode="wrap"), cracks), 0, 1)[..., None]
    save(Image.fromarray(np.clip(base * (1 - dark) + np.array([44, 38, 34]) * dark, 0, 255).astype("u1")), to, "bark_birch")


def layer(folder, to, name, source, size, bumps, **grade):
    """A kind of ground, with how high it is in the see-through part, so that one can lie on top of the other."""
    color = graded(find(folder, source, "_diff_"), **grade).resize((size, size), Image.LANCZOS)
    height = np.asarray(find(folder, source, "_disp_").convert("I").resize((size, size), Image.BICUBIC), float)
    height = gaussian_filter(height, size / 700, mode="wrap")
    low, high = np.percentile(height, (1, 99))
    height = np.clip((height - low) / (high - low), 0, 1)
    color.putalpha(Image.fromarray((height * 254 + 1).astype("u1")))
    color.save(os.path.join(to, name + ".webp"), quality=78, alpha_quality=40, method=6)
    if bumps:
        save(find(folder, source, "nor_gl").convert("RGB").resize((bumps, bumps), Image.LANCZOS), to, name + "_bumps", 72)


def scan(folder, to, name, source, size, bumps=None, quality=78, **grade):
    """The pictures that belong to a scanned thing."""
    pick = lambda what: Image.open(glob.glob(os.path.join(folder, "*", source, "1k", "textures", f"*{what}*"))[0])
    save(graded(pick("_diff_"), **grade).resize((size, size), Image.LANCZOS), to, name, quality)
    if bumps:
        save(pick("_nor_gl_").convert("RGB").resize((bumps, bumps), Image.LANCZOS), to, name + "_bumps", 72)


def board(to):
    """What stands at the start of the trail."""
    image = Image.new("RGB", (1024, 768), (226, 221, 202))
    pen = ImageDraw.Draw(image)
    face = lambda size, bold=True: ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans%s.ttf" % ("-Bold" if bold else ""), size)
    pen.rectangle([0, 0, 1024, 118], fill=(38, 62, 40))
    pen.text((36, 26), "RYBURN WOODS", font=face(58), fill=(238, 234, 214))
    pen.text((680, 50), "Circular trail", font=face(36, False), fill=(212, 214, 190))
    # The map: the trail, the creek, and where things are.
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import woods
    spot = lambda p: (330 + p[0] * 10.2, 440 + p[1] * 10.2)
    pen.rectangle([36, 146, 636, 730], fill=(196, 208, 170))
    dice = np.random.default_rng(2)
    for _ in range(420):
        x, y = dice.uniform(46, 626), dice.uniform(156, 720)
        pen.ellipse([x - 5, y - 5, x + 5, y + 5], fill=(166, 188, 138))
    trail, creek = woods.places("TRAIL"), woods.places("CREEK")
    creek = [spot(p) for p in woods.curve(creek, False, 0.5) if abs(p[0]) < 28.5 and abs(p[1]) < 28]
    pen.line(creek, fill=(96, 140, 176), width=9, joint="curve")
    path = [spot(p) for p in woods.curve(trail, True, 0.4)]
    for i in range(0, len(path) - 2, 4):
        pen.line(path[i:i + 3], fill=(150, 60, 34), width=6)
    for name, where in (("Lookout tower", woods.places("TOWER")[0]), ("Campsite", woods.places("CAMP")[0]), ("Old Oak", woods.places("OAK")[0]), ("Footbridge", (-1, 0, 15.7)), ("You are here", (-20, 0, 17.5))):
        x, y = spot((where[0], where[2]))
        pen.ellipse([x - 8, y - 8, x + 8, y + 8], fill=(190, 30, 30) if name[0] == "Y" else (38, 62, 40))
        pen.text((x + 13, y - 11), name, font=face(19), fill=(30, 34, 26))
    y = 160
    for line in ("Please keep to the path.", "Dogs on leads, please.", "Take your litter home.", "The path is muddy and can", "be slippery after rain.", "", "Camping by permit only.", "", "CCTV is in operation", "for your safety."):
        pen.text((664, y), line, font=face(24, False), fill=(36, 40, 32))
        y += 40
    # Weather gets at everything.
    a = np.asarray(image, float)
    grime = gaussian_filter(dice.normal(size=(768, 1024)), 26)
    a *= (1 - np.clip(grime / grime.std() * 0.05 + 0.03, 0, 0.3))[..., None]
    streaks = gaussian_filter(dice.normal(size=(768, 1024)), (70, 1.6))
    a = a * (1 - np.clip(streaks / streaks.std() * 0.06 - 0.03, 0, 0.25))[..., None] * [0.97, 1.0, 0.94]
    save(Image.fromarray(np.clip(a, 0, 255).astype("u1")), to, "board", 82)


def tent(to, seed=9):
    """Faded green cloth: across it goes round the tent from the zip in its door, down it goes from the ground to the top."""
    dice = np.random.default_rng(seed)
    noise = lambda y, x: (lambda n: n / n.std())(gaussian_filter(dice.normal(size=(512, 1024)), (y, x), mode="wrap"))
    a = np.array([74, 84, 58.0]) * (1 + 0.05 * noise(40, 60) + 0.035 * noise(9, 3) + 0.02 * noise(1, 1))[..., None]
    u, v = np.meshgrid((np.arange(1024) + 0.5) / 1024, (np.arange(512) + 0.5) / 512)
    line = lambda away, wide: np.clip(1.5 - away / wide, 0, 1)
    for pole in (0.125, 0.375, 0.625, 0.875):  # sleeves for the poles
        a *= 1 - 0.32 * line(np.abs(np.abs(u - pole) - 0.009), 0.0016)[..., None]
        a *= 1 + 0.10 * line(np.abs(u - pole), 0.007)[..., None]
    side = np.minimum(u, 1 - u)
    door = np.sqrt((side / 0.088) ** 2 + (np.maximum(v - 0.2, 0) / 0.44) ** 2)
    a = a * (1 - 0.6 * line(np.abs(door - 1), 0.022))[..., None]
    a = a * (1 - 0.75 * line(side, 0.0016) * (v < 0.64))[..., None]
    a += (np.array([150, 74, 24.0]) - a) * (line(np.abs(v - 0.66), 0.012) * (side < 0.05))[..., None]
    a *= (1 - 0.18 * line(np.abs(v - 0.10), 0.006))[..., None]
    splashed = np.clip(0.16 + 0.05 * noise(8, 10) - v, 0, 0.12) / 0.12
    a += (np.array([70, 56, 40.0]) - a) * (splashed * 0.8)[..., None]
    save(Image.fromarray(np.clip(a, 0, 255).astype("u1")), to, "tent")


JOBS = [
    lambda f, to: twigs(to, "twigs", 1, [(70, 61, 52), (90, 74, 62)], side=0.47),
    lambda f, to: twigs(to, "twigs_birch", 2, [(66, 50, 48), (84, 58, 56)], side=0.5, droop=1.0),
    lambda f, to: photo(f, to, "bark_oak", "tree_bark_03", (768, 768), (512, 512), gray=0.45, light=0.5, tint=(1.0, 0.98, 0.9)),
    lambda f, to: photo(f, to, "bark_beech", "chinese_hackberry_bark", (512, 1024), (256, 512), gray=0.55, light=0.88, tint=(0.98, 1.0, 0.94)),
    lambda f, to: photo(f, to, "bark_rough", "bark_brown_02", (768, 768), (512, 512), gray=0.35, light=0.72),
    lambda f, to: birch(to),
    lambda f, to: layer(f, to, "litter", "dry_decay_leaves", 1024, 768, gray=0.52, light=0.6, tint=(1.0, 0.93, 0.86)),
    lambda f, to: layer(f, to, "mould", "winter_leaves", 1024, 512, gray=0.35, light=0.55, tint=(1.0, 0.91, 0.8), contrast=1.25),
    lambda f, to: layer(f, to, "mud", "mud_forest", 1024, 768, gray=0.45, light=1.4),
    lambda f, to: layer(f, to, "moss", "forrest_ground_01", 768, None, gray=0.3, light=0.42, tint=(0.94, 1.0, 0.74)),
    lambda f, to: layer(f, to, "pebbles", "dry_river_pebbles", 768, 512, gray=0.35, light=0.55),
    lambda f, to: fallen(f, to),
    lambda f, to: hung(f, to, "copper", "LeafSet011", 21, 70, 46, (0.42, 0.8), (1.0, 0.88, 0.74), gray=0.35, side=0.55),
    lambda f, to: hung(f, to, "ivy", "LeafSet017", 31, 150, 60, (0.26, 0.6), (0.9, 1.0, 0.8), gray=0.2, side=0.5),
    lambda f, to: holly(to),
    lambda f, to: fronds(to, "bracken", 12, [(82, 56, 36), (94, 68, 45), (68, 50, 36), (78, 63, 46)], (0.5, 0.26), (15, 14), 0.12, 0.13),
    lambda f, to: fronds(to, "fern", 13, [(46, 58, 30), (40, 50, 27), (54, 62, 32), (74, 66, 38)], (0.2,), (34,), 0.04, 0.12),
    lambda f, to: straw(to),
    lambda f, to: photo(f, to, "timber", "rough_wood", (512, 512), None, gray=0.2, light=0.62, tint=(1.0, 0.96, 0.88)),
    lambda f, to: scan(f, to, "rock", "rock_moss_set_01", 1024, 512, gray=0.15, light=0.8),
    lambda f, to: scan(f, to, "stone", "rock_moss_set_02", 768, 384, gray=0.1, light=0.72),
    lambda f, to: scan(f, to, "stump_1", "tree_stump_01", 512, 512, gray=0.15, light=0.85),
    lambda f, to: scan(f, to, "stump_2", "tree_stump_02", 512, 512, gray=0.15, light=0.85),
    lambda f, to: scan(f, to, "log_1", "dead_tree_trunk", 512, 256, light=1.1),
    lambda f, to: scan(f, to, "log_2", "dead_tree_trunk_02", 768, 512, gray=0.15, light=0.75),
    lambda f, to: scan(f, to, "branch", "dry_branches_medium_01", 512, None, light=0.8),
    lambda f, to: scan(f, to, "hearth", "stone_fire_pit", 512, 512, light=0.75),
    lambda f, to: board(to),
    lambda f, to: tent(to),
]


def do(job):
    JOBS[job](sys.argv[1], sys.argv[2])


if __name__ == "__main__":
    import multiprocessing
    os.makedirs(sys.argv[2], exist_ok=True)
    with multiprocessing.Pool() as hands:
        hands.map(do, range(len(JOBS)), chunksize=1)
