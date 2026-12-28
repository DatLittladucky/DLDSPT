"""Lays out the woods: the shape of the land, the creek and the trail, and where everything grows.

    python3 woods.py <what woods_scans.py wrote> <file to write, without its ending>

The trail, the creek, the cameras and the tower are where scripts/forest.gd says they are.
build_woods.gd turns what this writes into assets/woods.
"""
import json, os, re, sys
import numpy as np
from scipy.ndimage import gaussian_filter, gaussian_filter1d
from scipy.spatial import cKDTree
import woods_built as built
from pack import Pack
from trees import KINDS, Tree

STEP = 0.5        # metres between points of the land
REACH = 100.0     # how far the land goes
INNER = 36.0      # how far it has detail
CHUNK = 12.0
COVER = 1024      # dots across the picture of what covers the ground
VARIANTS = {"oak": 3, "beech": 3, "ash": 2, "birch": 2, "pole": 3}
IVY = {"oak_2": (3.6, 90), "ash_1": (6.5, 170), "ash_2": (2.4, 50)}  # how high, and how much
DECK = 4.6        # how high up the tower's floor is

dice = np.random.default_rng(77)


def places(called):
    """A list of points out of scripts/forest.gd."""
    text = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../scripts/forest.gd")).read()
    block = re.search(rf"const {called}\b[^=]*:?= *(.*?)\n(?=\n|const |##|var )", text, re.S).group(1)
    return np.array([[float(v) for v in m.split(",")] for m in re.findall(r"Vector3\(([^)]*)\)", block)])


def smooth(low, high, v):
    t = np.clip((np.asarray(v, float) - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def curve(points, closed, every=0.1, wander=0.0):
    """A smooth line through the points, seen from above, wandering a little from side to side."""
    p = points[:, [0, 2]]
    if closed:
        p = np.concatenate([p[-2:-1], p, p[1:2]])
    else:
        p = np.concatenate([2 * p[:1] - p[1:2], p, 2 * p[-1:] - p[-2:-1]])
    out = []
    for i in range(1, len(p) - 2):
        n = max(2, int(np.linalg.norm(p[i + 1] - p[i]) / every))
        t = np.linspace(0, 1, n, endpoint=False)[:, None]
        out.append(0.5 * (2 * p[i] + (p[i + 1] - p[i - 1]) * t + (2 * p[i - 1] - 5 * p[i] + 4 * p[i + 1] - p[i + 2]) * t ** 2 + (3 * p[i] - p[i - 1] - 3 * p[i + 1] + p[i + 2]) * t ** 3))
    line = np.concatenate(out + [p[-2:-1]])
    if not wander:
        return line
    ways = np.gradient(line, axis=0)
    ways /= np.linalg.norm(ways, axis=1, keepdims=True)
    sway = gaussian_filter1d(dice.normal(size=len(line)), 2.2 / every, mode="wrap" if closed else "nearest")
    line = line + ways[:, ::-1] * [1, -1] * (sway / sway.std() * wander)[:, None]
    return line


class Land:
    def __init__(self):
        self.trail = curve(places("TRAIL"), True, wander=0.28)
        self.access = curve(places("ACCESS"), False, wander=0.2)
        self.creek = curve(places("CREEK"), False, wander=0.3)
        self.tower = places("TOWER")[0][[0, 2]]
        self.camp = places("CAMP")[0][[0, 2]]
        cameras = places("CAMERAS")
        self.posts, self.targets, self.eyes = cameras[::2][:, [0, 2]], cameras[1::2][:, [0, 2]], cameras[::2][:, 1]
        self.sign, self.bench, self.tent = [places(n)[0][[0, 2]] for n in ("SIGN", "BENCH", "TENT")]
        self.axis = np.arange(-REACH, REACH + STEP / 2, STEP)
        self.x, self.z = np.meshgrid(self.axis, self.axis)
        self.shape()

    def rough(self, wide):
        n = gaussian_filter(dice.normal(size=self.x.shape), wide / STEP, mode="wrap")
        return n / n.std()

    def far(self, line):
        """How far every point is from a line, and which part of the line is closest."""
        away, which = cKDTree(line).query(np.stack([self.x.ravel(), self.z.ravel()], 1))
        return away.reshape(self.x.shape), which.reshape(self.x.shape)

    def at(self, points, field=None):
        """A field of the land (its height, if not said) at some points."""
        field = self.height if field is None else field
        gx, gz = [np.clip((np.asarray(points)[..., i] + REACH) / STEP, 0, len(self.axis) - 1.001) for i in (0, 1)]
        ix, iz = gx.astype(int), gz.astype(int)
        fx, fz = gx - ix, gz - iz
        return (field[iz, ix] * (1 - fx) + field[iz, ix + 1] * fx) * (1 - fz) + (field[iz + 1, ix] * (1 - fx) + field[iz + 1, ix + 1] * fx) * fz

    def shape(self):
        away = np.hypot(self.x, self.z)
        h = 1.15 * self.rough(9.5) + 0.32 * self.rough(3.4)
        h += 1.5 * np.exp(-((self.x - self.tower[0]) ** 2 + (self.z - self.tower[1]) ** 2) / (2 * 6.5 ** 2))
        h += smooth(32, 95, away) * 9.0 + smooth(32, 60, away) * 1.2 * self.rough(14)  # the woods lie in a dip
        self.height = h
        level = lambda at, near, reach: None

        # The creek only ever runs down.
        creek_away, creek_at = self.far(self.creek)
        bed = gaussian_filter1d(self.at(self.creek), 50, mode="nearest") - 0.95
        bed = np.minimum.accumulate(bed)
        bed = gaussian_filter1d(bed - np.linspace(0, 0.5, len(bed)), 25, mode="nearest")
        crossing = [np.linalg.norm(self.creek[:, None] - self.trail[None, ::4], axis=2).min(1)]
        near = cKDTree(self.trail).query(self.creek)[0]
        meets = [i for i in range(1, len(near) - 1) if near[i] < 0.12 and near[i] <= near[max(0, i - 60):i + 60].min()]
        self.ford, self.bridge = self.creek[meets[0]], self.creek[meets[-1]]
        half = 0.62 + 0.16 * gaussian_filter1d(dice.normal(size=len(bed)), 14, mode="nearest") / 0.142
        ford_away = np.hypot(self.x - self.ford[0], self.z - self.ford[1])
        half = half + 0.35 * np.exp(-(np.linalg.norm(self.creek - self.ford, axis=1) / 1.8) ** 2)
        bank = 0.62 - 0.44 * np.exp(-(ford_away / 2.6) ** 2)
        self.half, self.bed, self.creek_away, self.creek_at = half, bed, creek_away, creek_at
        valley = bed[creek_at] + bank * smooth(0.55, 1.75, creek_away / half[creek_at]) + 0.09 * np.maximum(creek_away - 1.2, 0)
        h = h + (valley - h) * (1 - smooth(1.5, 8.0, creek_away))

        # The trail is level from side to side, and trodden in.
        self.height = h
        trail_away, trail_at = self.far(np.concatenate([self.trail, self.access]))
        along = gaussian_filter1d(self.at(self.trail), 18, mode="wrap")
        to_bridge, to_ford = np.linalg.norm(self.trail - self.bridge, axis=1), np.linalg.norm(self.trail - self.ford, axis=1)
        banks = self.at(self.trail)[(to_bridge > 1.6) & (to_bridge < 2.4)].mean()
        along += (banks - along) * (1 - smooth(2.4, 6.0, to_bridge))
        low = bed[meets[0]] + 0.1
        along += (low - along) * (1 - smooth(0.6, 3.6, to_ford))
        along = np.concatenate([along, gaussian_filter1d(np.append(self.at(self.access[:-30]), np.full(30, along[0])), 14, mode="nearest")])
        keeps = np.where(ford_away < 6, 1.0, smooth(1.15, 1.9, creek_away))  # the creek goes on under the bridge
        h = h + (along[trail_at] - 0.05 - h) * (1 - smooth(0.75, 2.6, trail_away)) * keeps
        self.trail_away, self.trail_at = trail_away, trail_at

        nearest = lambda at: self.trail[np.linalg.norm(self.trail - at, axis=1).argmin()]
        self.sign_faces, self.bench_faces = self.trail[0] + [0.5, 1.5], nearest(self.bench)
        for spot, flat, wide in ((self.camp, 2.6, 6.5), (self.tower, 2.2, 5.0), (self.tent, 1.6, 3.6)):  # somebody chose these because they are level
            d = np.hypot(self.x - spot[0], self.z - spot[1])
            self.height = h
            h = h + (self.at(spot) - h) * (1 - smooth(flat, wide, d))
        self.lumps = 0.035 * self.rough(1.1) * smooth(0.5, 1.6, trail_away) + 0.018 * self.rough(0.55)
        self.height = h + self.lumps
        ends = self.trail[(to_bridge > 1.75) & (to_bridge < 1.95)]
        self.deck = float(self.at(ends).max() + 0.1)
        way = ends[-1] - ends[0]
        self.bridge_way = way / np.linalg.norm(way)
        self.water = bed + 0.13

        dz, dx = np.gradient(self.height, STEP)
        n = np.stack([-dx, np.ones_like(dx), -dz], -1)
        self.normal = n / np.linalg.norm(n, axis=-1, keepdims=True)

        # What covers the ground, from 0 to 1.
        blotch = self.rough(1.6)
        self.mud = np.clip((1 - smooth(0.55, 1.3 + 0.22 * np.clip(blotch, -2, 2), trail_away)), 0, 1)
        self.mud = np.maximum(self.mud, 0.85 * (1 - smooth(0.9, 2.3 + 0.3 * blotch, np.hypot(self.x - self.camp[0], self.z - self.camp[1]))))
        self.mud = np.maximum(self.mud, 0.8 * (1 - smooth(1.1, 2.6, np.hypot(self.x - self.tower[0], self.z - self.tower[1]))))
        self.wet = 1 - smooth(1.0, 1.9, creek_away / half[creek_at])
        self.moss = np.clip(smooth(0.5, 1.9, self.rough(3.0) + 0.5 * blotch) + 0.7 * (1 - smooth(1.2, 4.0, creek_away)) * smooth(-0.6, 0.8, blotch) + 0.5 * smooth(0.6, 1.0, trail_away) * (1 - smooth(1.0, 2.0, trail_away)) * smooth(-0.2, 1.0, blotch), 0, 1)
        self.light = np.clip(1 + 0.06 * blotch + 0.10 * self.rough(5.0), 0.7, 1.2)

    def shade(self, spots, radius, dark):
        """Things standing on the ground keep the light from it."""
        reach = int(np.ceil(radius * 2.6 / STEP))
        for x, z in spots:
            ix, iz = int(round((x + REACH) / STEP)), int(round((z + REACH) / STEP))
            cut = np.s_[max(iz - reach, 0):iz + reach + 1, max(ix - reach, 0):ix + reach + 1]
            d = np.hypot(self.x[cut] - x, self.z[cut] - z)
            self.light[cut] *= 1 - dark * np.exp(-(d / radius) ** 2)


class Woods:
    """Everything that stands on the land: for each model, where, how big and turned which way."""

    def __init__(self, land):
        self.land = land
        self.things = {}
        self.taken = [(*land.sign, 1.6), (*land.bench, 1.2), (*land.tent, 2.2)]  # (x, z, how much room it needs)
        self.trunks = []  # what nobody can walk through: (x, z, how thick)
        self.plant()

    def room(self, at, size, trail, creek=0.6, sight=0.0):
        """Whether something this big can be here, without standing on the trail or in front of a camera."""
        land = self.land
        if land.at(at, land.trail_away) < trail + size or land.at(at, land.creek_away) < creek + size:
            return False
        if np.linalg.norm(at - land.tower) < 3.4 + size or np.linalg.norm(at - land.camp) < 3.3 + size:
            return False
        for post, target in zip(land.posts, land.targets):
            way = target - post
            part = np.clip((at - post) @ way / (way @ way), 0, 1.15)
            if np.linalg.norm(post + way * part - at) < size + sight * (0.6 + 0.8 * part):
                return False
            if np.linalg.norm(at - post) < size + min(sight, 1.6):
                return False
        return all(np.hypot(at[0] - x, at[1] - z) > size + r for x, z, r in self.taken)

    def put(self, model, at, size=1.0, turn=None, lean=None, sink=0.0, up=None, tall=None):
        """Stands on the ground, or lies along it if it leans with it."""
        turn = dice.uniform(0, 2 * np.pi) if turn is None else turn
        c, s = np.cos(turn), np.sin(turn)
        spin = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
        if lean:
            n = self.land.at(at, self.land.normal[..., 0]), 1.0, self.land.at(at, self.land.normal[..., 2])
            y = np.array([0, 1, 0]) * (1 - lean) + np.array(n) * lean
            y /= np.linalg.norm(y)
            x = np.cross(y, spin[:, 2])
            x /= np.linalg.norm(x)
            spin = np.stack([x, y, np.cross(x, y)], 1)
        frame = spin * (np.array([size, size * (tall or 1.0), size]))
        self.things.setdefault(model, []).append((frame, np.array([at[0], float(self.land.at(at)) - sink * size + (up or 0.0), at[1]])))

    def scatter(self, count, size, inside=INNER, tries=60, **where):
        """Up to so many spots with room for something this big."""
        found = []
        for _ in range(count * tries):
            if len(found) == count:
                break
            at = dice.uniform(-inside, inside, 2)
            if self.room(at, size, **where):
                self.taken.append((*at, size))
                found.append(at)
        return found

    def plant(self):
        land = self.land
        some = lambda name, n: f"{name}_{dice.integers(1, n + 1)}"
        zone = land.rough(9.0)
        # The old oak that a camera is named after.
        oak = places("OAK")[0][[0, 2]]
        self.put("oak_old", oak, 1.0)
        self.trunks.append((*oak, 1.0))
        self.taken.append((*oak, 3.4))
        land.shade([oak], 1.6, 0.6)
        # Big trees, then thin ones that wait for light between them.
        trunks = []
        for at in self.scatter(205, 1.75, trail=0.3, creek=0.0, sight=1.9):
            z = land.at(at, zone)
            kind = dice.choice(["oak", "beech", "ash", "birch"], p=[.45, .3, .15, .1] if z < 0.4 else [.12, .13, .2, .55])
            if land.at(at, land.creek_away) < 4 and dice.random() < 0.6:
                kind = "ash"
            size = dice.uniform(0.82, 1.18)
            self.put(some(kind, VARIANTS[kind]), at, size, sink=0.05)
            self.trunks.append((*at, KINDS[kind]["radius"][1] * size * 1.25))
            trunks.append(at)
        land.shade(trunks, 0.75, 0.5)
        poles = self.scatter(135, 0.62, trail=0.5, creek=0.2, sight=1.7)
        for at in poles:
            self.put(some("pole", VARIANTS["pole"]), at, dice.uniform(0.7, 1.25))
            self.trunks.append((*at, 0.1))
        land.shade(poles, 0.35, 0.3)
        # Holly, hazel and young beeches that keep their dead leaves.
        for name, variants, count, size, low, high, sight in (("holly", 2, 30, 0.9, 0.7, 1.5, 2.3), ("hazel", 2, 26, 0.9, 0.8, 1.2, 2.3), ("sapling", 3, 70, 0.4, 0.6, 1.3, 1.7)):
            spots = self.scatter(count, size, trail=0.55, creek=0.5, sight=sight)
            for at in spots:
                self.put(some(name, variants), at, dice.uniform(low, high))
                if name != "sapling":
                    self.trunks.append((*at, 0.55))
            land.shade(spots, 0.8 if name != "sapling" else 0.35, 0.55 if name == "holly" else 0.25)
        # Where people sit around the fire, and what they burn.
        self.put("hearth", land.camp, 0.85, 0.4, sink=0.04)
        for turn, away in ((0.5, 1.55), (2.3, 1.5), (4.0, 1.6)):
            seat = land.camp + away * np.array([np.cos(turn), np.sin(turn)])
            self.put("log_1", seat, 0.55, -turn + np.pi / 2 + dice.normal(0, 0.12), lean=1.0, sink=0.02)
            self.trunks.append((*seat, 0.5))
        for i, (x, y) in enumerate(((0, 0), (0.17, 0.0), (-0.16, 0.01), (0.08, 0.13), (-0.08, 0.14), (0.0, 0.27))):
            self.put("log_1", land.camp + [1.9 + x * 0.5, 1.5 + x], 0.3, 0.5 + dice.normal(0, 0.05), up=y * 0.62)
        self.trunks += [(*land.camp, 0.6), (*(land.camp + [1.9, 1.5]), 0.5), (*land.tent, 1.5)]
        self.trunks += [(land.tower[0] + x * 1.6, land.tower[1] + z * 1.6, 0.25) for x in (-1, 1) for z in (-1, 1)]
        self.trunks += [(*land.sign, 0.7), (*land.bench, 0.7)] + [(*p, 0.15) for p in land.posts[:-1]]
        # Fallen trunks, stumps and rocks.
        for at in self.scatter(9, 1.5, trail=0.5, creek=0.6, sight=0.9):
            self.put("log_2" if dice.random() < 0.6 else "log_1", at, dice.uniform(0.75, 1.2), lean=1.0, sink=0.12)
            self.trunks.append((*at, 1.3))
            land.shade([at], 1.0, 0.45)
        for at in self.scatter(13, 0.6, trail=0.4, creek=0.4, sight=0.8):
            self.put(some("stump", 2), at, dice.uniform(0.6, 1.0), lean=0.6, sink=0.06)
            self.trunks.append((*at, 0.45))
            land.shade([at], 0.7, 0.5)
        for at in self.scatter(24, 0.75, trail=0.5, creek=-0.35, sight=0.7):
            self.put(some("rock", 6), at, dice.uniform(0.25, 0.65), lean=0.5, sink=0.38)
            self.trunks.append((*at, 0.6))
            land.shade([at], 0.8, 0.5)
        # Stones along the creek, some of them in it.
        for i in range(120):
            at = land.creek[dice.integers(len(land.creek))] + dice.normal(0, 0.85, 2)
            if np.abs(at).max() < INNER and np.linalg.norm(at - land.bridge) > 1.0 and (np.linalg.norm(at - land.ford) > 1.0 or dice.random() < 0.4):
                small = dice.random() < 0.75
                self.put(some("stone", 4), at, dice.uniform(0.10, 0.24) if small else dice.uniform(0.25, 0.5), lean=0.6, sink=0.12)
        # Bracken gone brown in patches, ferns by the water.
        patch = land.rough(2.6)
        for _ in range(2600):
            at = dice.uniform(-INNER, INNER, 2)
            if land.at(at, patch) > 0.75 and self.clear(at, 0.75, 0.8, 1.2):
                self.put(some("bracken", 3), at, dice.uniform(0.7, 1.25), lean=0.4)
        for _ in range(420):
            at = land.creek[dice.integers(len(land.creek))] + dice.normal(0, 1.7, 2)
            if np.abs(at).max() < INNER and self.clear(at, 0.6, 0.95, 0.5):
                self.put(some("fern", 3), at, dice.uniform(0.6, 1.2), lean=0.5)
        # Grass where some light gets in: beside the trail and along the banks.
        for _ in range(5200):
            at = dice.uniform(-INNER, INNER, 2)
            edge = land.at(at, land.trail_away)
            grows = 0.75 * np.exp(-((edge - 1.25) / 0.45) ** 2) + 0.8 * np.exp(-((land.at(at, land.creek_away) - 1.5) / 0.6) ** 2) + 0.35 * land.at(at, land.moss)
            if dice.random() < grows and edge > 0.7 and land.at(at, land.creek_away) > 0.85:
                self.put(some("grass", 3), at, dice.uniform(0.6, 1.3), lean=0.5, tall=dice.uniform(0.7, 1.3))
        # What falls off trees.
        for _ in range(330):
            at = dice.uniform(-INNER, INNER, 2)
            if land.at(at, land.trail_away) > (0.75 if dice.random() < 0.93 else 0):
                self.put(some("branch", 3), at, dice.uniform(0.5, 1.5), lean=1.0, sink=-0.02)
        close = np.concatenate([land.posts + (land.targets - land.posts) * f for f in (0.35, 0.6, 0.85)] + [land.targets])
        for _ in range(5200):
            at = close[dice.integers(len(close))] + dice.normal(0, 2.6, 2) if dice.random() < 0.7 else dice.uniform(-INNER, INNER, 2)
            if np.abs(at).max() < INNER and land.at(at, land.wet) < 0.8 and dice.random() > 0.88 * land.at(at, land.mud):
                self.put(some("leaves", 4), at, dice.uniform(0.8, 1.3), lean=1.0, sink=-0.012)
        # Further out, trees are only ever seen from far away.
        ring = []
        while len(ring) < 620:
            at = dice.uniform(-92, 92, 2)
            if np.abs(at).max() > INNER + 1 and np.linalg.norm(at) < 92 and all(np.hypot(*(at - r)) > 2.6 for r in ring):
                ring.append(at)
        for at in ring:
            kind = dice.choice(["oak", "beech", "ash", "birch"], p=[.4, .3, .15, .15])
            self.put(some(kind, VARIANTS[kind]), at, dice.uniform(0.85, 1.25), sink=0.1)

    def clear(self, at, trail, creek, sight):
        """For soft things: room() without minding what else is there, but for trunks."""
        kept, self.taken = self.taken, []
        try:
            return self.room(at, 0.0, trail=trail, creek=creek, sight=sight)
        finally:
            self.taken = kept


# ---------- meshes that grow here ----------
def cards(spots):
    """Crossed or lying pictures: (corners in order, places on the picture, normal)."""
    at, normal, uv, tris = [], [], [], []
    for corners, box, n in spots:
        left, top, right, bottom = box
        tris.append(np.array([[0, 2, 1], [0, 3, 2]]) + len(at) * 4)
        at.append(corners)
        uv.append([[left, bottom], [right, bottom], [right, top], [left, top]])
        normal.append(np.tile(n / np.linalg.norm(n), (4, 1)))
    return np.concatenate(at), np.concatenate(normal), np.concatenate(uv), np.concatenate(tris)


def grass(seed):
    """A tuft of long dead grass: narrow blades that bow over."""
    d = np.random.default_rng(seed)
    at, normal, uv, light, tris = [], [], [], [], []
    for _ in range(26):
        root = np.array([d.normal(0, 0.06), 0, d.normal(0, 0.06)])
        turn, long = d.uniform(0, 6.28), d.uniform(0.18, 0.42)
        out = np.array([np.cos(turn), 0, np.sin(turn)])
        side = np.array([-out[2], 0, out[0]]) * d.uniform(0.0035, 0.006)
        bow = d.uniform(0.25, 0.95)
        points = [root + out * long * bow * p ** 1.8 + np.array([0, long * (p - bow * 0.45 * p ** 2.4), 0]) for p in (0, 0.4, 0.75, 1)]
        start = len(at) * 1
        base = sum(len(a) for a in at)
        rows = []
        for p, w in zip(points, (1, 0.9, 0.6, 0)):
            rows += [p - side * w, p + side * w] if w else [p]
        at.append(np.array(rows))
        n = out * 0.35 + np.array([0, 1, 0])
        normal.append(np.tile(n / np.linalg.norm(n), (7, 1)))
        shade = d.uniform(0, 0.98)
        uv.append(np.array([[shade, 1 - p] for p in (0, 0, 0.4, 0.4, 0.75, 0.75, 1)]))
        light.append(np.array([0.35, 0.35, 0.75, 0.75, 1, 1, 1]))
        tris.append(np.array([[0, 1, 2], [1, 3, 2], [2, 3, 4], [3, 5, 4], [4, 5, 6]]) + base)
    return np.concatenate(at), np.concatenate(normal), np.concatenate(uv), np.concatenate(light), np.concatenate(tris)


def leaf_scatter(seed):
    """A few fallen leaves, curled a little, over about a metre of ground."""
    d = np.random.default_rng(seed)
    spots = []
    for _ in range(16):
        centre = np.array([d.normal(0, 0.4), d.uniform(0.0, 0.02), d.normal(0, 0.4)])
        turn, size = d.uniform(0, 6.28), d.uniform(0.03, 0.055)
        tilt = d.normal(0, 0.35, 2)
        n = np.array([tilt[0], 1, tilt[1]])
        n /= np.linalg.norm(n)
        x = np.array([np.cos(turn), 0, np.sin(turn)])
        x -= n * (x @ n)
        z = np.cross(x, n)
        cell = d.integers(16)
        box = np.array([cell % 4, cell // 4, cell % 4 + 1, cell // 4 + 1]) / 4
        spots.append((np.array([centre - x * size - z * size, centre + x * size - z * size, centre + x * size + z * size, centre - x * size + z * size]), box, n))
    at, normal, uv, tris = cards(spots)
    return at, normal, uv, np.ones(len(at)), tris


def bush(seed, height, wide, count, size, pictures=4, stems=0, hollow=0.45):
    """Leafy cards all over a rounded shape."""
    d = np.random.default_rng(seed)
    spots, light = [], []
    for _ in range(count):
        turn, up = d.uniform(0, 6.28), d.uniform(0.02, 1) ** 0.85
        r = wide * np.sqrt(max(0.0, np.sin(np.pi * np.clip(up * 0.86 + 0.12, 0, 1)))) * d.uniform(hollow, 1)
        centre = np.array([np.cos(turn) * r, up * height, np.sin(turn) * r])
        out = np.array([np.cos(turn), 0.5, np.sin(turn)]) + d.normal(0, 0.45, 3)
        out /= np.linalg.norm(out)
        along = np.array([0, 1, 0]) * 0.55 + out * 0.7 + d.normal(0, 0.3, 3)
        along /= np.linalg.norm(along)
        across = np.cross(along, out + d.normal(0, 0.5, 3))
        across /= np.linalg.norm(across)
        s = size * d.uniform(0.75, 1.25)
        which = d.integers(pictures)
        box = np.array([which % 2, which // 2, which % 2 + 1, which // 2 + 1]) / 2
        n = centre - np.array([0, height * 0.45, 0])
        spots.append((np.array([centre - across * s / 2, centre + across * s / 2, centre + across * s / 2 + along * s, centre - across * s / 2 + along * s]), box, n / (np.linalg.norm(n) + 1e-6) + [0, 0.55, 0]))
        inner = np.clip(r / wide, 0, 1)
        light += [0.32 + 0.68 * inner * (0.45 + 0.55 * up)] * 4
    at, normal, uv, tris = cards(spots)
    return at, normal, uv, np.array(light), tris


def fronds(seed, count, long, rise, droop, upright=0.0):
    """Fronds out of one root, each a strip that bows over."""
    d = np.random.default_rng(seed)
    at, normal, uv, light, tris = [], [], [], [], []
    for i in range(count):
        turn = i / count * 6.28 + d.normal(0, 0.3)
        size, climb, sag = long * d.uniform(0.7, 1.15), rise + d.normal(0, 0.16), droop * d.uniform(0.7, 1.4)
        out = np.array([np.cos(turn), 0, np.sin(turn)])
        side = np.array([-out[2], 0, out[0]])
        side = side + np.array([0, d.normal(0, 0.25), 0])
        side /= np.linalg.norm(side)
        point, base = np.array([d.normal(0, 0.05), 0, d.normal(0, 0.05)]), len(at) * 10
        cell, rows, ups = d.integers(4), [], []
        for part in range(5):
            way = out * np.cos(climb) + np.array([0, 1, 0]) * np.sin(climb)
            n = np.cross(side, way)
            n = n if n[1] > 0 else -n
            rows += [point - side * size / 2, point + side * size / 2]
            ups += [n * 0.6 + [0, 0.5, 0]] * 2
            point = point + way * size / 4
            climb -= sag / 4
        rows = np.array(rows)
        rows[:, 1] = np.maximum(rows[:, 1], 0.015)
        at.append(rows)
        normal.append(np.array(ups) / np.linalg.norm(ups, axis=1, keepdims=True))
        left, top = (cell % 2) / 2, (cell // 2) / 2
        uv.append(np.array([[left + 0.5 * s, top + 0.5 - 0.5 * p / 4] for p in range(5) for s in (0, 1)]))
        light.append(np.repeat(np.linspace(0.4, 1.0, 5), 2))
        tris.append(np.array([[2 * k, 2 * k + 1, 2 * k + 2] for k in range(4)] + [[2 * k + 1, 2 * k + 3, 2 * k + 2] for k in range(4)]) + base)
    return tuple(np.concatenate(p) for p in (at, normal, uv, light, tris))


def climbing(tree, seed, top, count):
    """Ivy up a trunk, thickest at the bottom."""
    d = np.random.default_rng(seed)
    _, points, radii = tree.limbs[0]
    spots, light = [], []
    face = d.uniform(0, 6.28)
    for _ in range(count):
        h = top * d.uniform(0, 1) ** 1.25
        i = min(int(np.searchsorted(points[:, 1], h)), len(points) - 1)
        turn = face + d.normal(0, 1.5 - 0.9 * h / top)
        out = np.array([np.cos(turn), 0, np.sin(turn)])
        s = 0.5 * d.uniform(0.7, 1.15) * (1 - 0.35 * h / top)
        spot = points[i] * [1, 0, 1] + [0, h, 0] + out * (radii[i] * (1.25 if h < 0.5 else 1.04) + d.uniform(0.02, 0.07))
        across = np.array([-out[2], 0, out[0]])
        along = np.array([0, 1, 0]) + across * d.normal(0, 0.35) + out * d.uniform(-0.05, 0.2)
        along /= np.linalg.norm(along)
        across = np.cross(along, out)
        across /= np.linalg.norm(across)
        cell = d.integers(4)
        box = np.array([cell % 2, cell // 2, cell % 2 + 1, cell // 2 + 1]) / 2
        spots.append((np.array([spot - across * s / 2, spot + across * s / 2, spot + across * s / 2 + along * s, spot - across * s / 2 + along * s]), box, out + [0, 0.35, 0]))
        light += [d.uniform(0.55, 1.0)] * 4
    at, normal, uv, tris = cards(spots)
    return at, normal, uv, np.array(light), tris


def many_stems(seed, count, height):
    """Hazel that was cut long ago: a lot of thin stems out of one foot. Gives its bark and its twigs."""
    d = np.random.default_rng(seed)
    woods, twigs = [], []
    for i in range(count):
        stem = Tree("pole", seed * 50 + i, height=(height * 0.75, height * 1.1), radius=(0.014, 0.03), roots=1)
        turn, lean = d.uniform(0, 6.28), d.uniform(0.08, 0.34)
        spin = lean_to(turn, lean)
        root = np.array([np.cos(turn), 0, np.sin(turn)]) * d.uniform(0.04, 0.2)
        for made, into in ((stem.wood((5, 3), 2, 1), woods), (stem.twigs(0.8), twigs)):
            made = [np.array(m) for m in made]
            made[0], made[1] = made[0] @ spin.T + root, made[1] @ spin.T
            made[4] = made[4] + sum(len(w[0]) for w in into)
            into.append(made)
    return [np.concatenate(p) for p in zip(*woods)], [np.concatenate(p) for p in zip(*twigs)]


def lean_to(turn, angle):
    axis = np.array([np.sin(turn), 0, -np.cos(turn)])
    x, y, z = axis
    c, s = np.cos(angle), np.sin(angle)
    return np.array([[c + x * x * (1 - c), x * y * (1 - c) - z * s, x * z * (1 - c) + y * s], [y * x * (1 - c) + z * s, c + y * y * (1 - c), y * z * (1 - c) - x * s], [z * x * (1 - c) - y * s, z * y * (1 - c) + x * s, c + z * z * (1 - c)]])


def models(pack):
    """Every mesh, and the materials its surfaces have. A model called x also has x_mid for further away."""
    of = pack.about.setdefault("materials", {})
    def add(name, surfaces, materials):
        pack.mesh(name, *surfaces)
        of[name] = materials
    seeds = {"oak": 3, "beech": 21, "ash": 40, "birch": 61, "pole": 80}
    for kind, count in list(VARIANTS.items()) + [("old", 1)]:
        for i in range(1, count + 1):
            if kind == "old":
                tree, name, bark = Tree("oak", 9, height=(13, 13), radius=(0.62, 0.62), per=(1.5, 1.7), first=(0.16, 0.2), share=(0.72, 0.5), roots=7), "oak_old", "oak"
            else:
                tree, name, bark = Tree(kind, seeds[kind] + i), f"{kind}_{i}", KINDS[kind]["bark"]
            looks = [f"bark_{bark}", "twigs_birch" if bark == "birch" else "twigs"]
            near, further = [tree.wood((16 if kind == "old" else 12, 6, 3), 3), tree.twigs()], [tree.wood((8 if kind == "old" else 6, 4, 3), 2, 3), tree.twigs(0.36, 1.5)]
            if name in IVY:
                near.append(climbing(tree, i, *IVY[name]))
                further.append(climbing(tree, i, IVY[name][0], IVY[name][1] // 2))
                looks = looks + ["ivy"]
            add(name, near, looks)
            add(name + "_mid", further, looks)
            all_of_it = np.concatenate([s[0] for s in near])
            pack.about.setdefault("trees", {})[name] = [float(np.abs(all_of_it[:, [0, 2]]).max() * 2), float(all_of_it[:, 1].max())]
    for i in (1, 2):
        add(f"hazel_{i}", many_stems(i, 9, 4.2), ["bark_beech", "twigs"])
        add(f"holly_{i}", [bush(i, (2.1, 2.9)[i - 1], (0.85, 0.95)[i - 1], 170, 0.42)], ["holly"])
    for i in (1, 2, 3):
        young = Tree("pole", 300 + i, height=(2.0, 2.8), radius=(0.014, 0.022), roots=1, first=(0.12,), share=(0.45,), per=(4.0,), spray=(0.45, 0.7), sprays=3.5)
        add(f"sapling_{i}", [young.wood((4, 3), 2), young.twigs()], ["bark_beech", "copper"])
        add(f"grass_{i}", [grass(i)], ["grass"])
        add(f"bracken_{i}", [fronds(20 + i, 6, 0.95, 0.85, 1.7)], ["bracken"])
        add(f"fern_{i}", [fronds(30 + i, 9, 0.62, 0.95, 1.5)], ["fern"])
    for i in (1, 2, 3, 4):
        add(f"leaves_{i}", [leaf_scatter(i)], ["leaves"])


def ground(land):
    """The land in squares, fine where the cameras are and coarse around that."""
    def piece(xs, zs, lower=0.0):
        x, z = np.meshgrid(xs, zs)
        spots = np.stack([x.ravel(), z.ravel()], 1)
        y = land.at(spots) - lower * (np.abs(spots).max(1) < INNER + 0.01)
        normal = np.stack([land.at(spots, land.normal[..., i]) for i in range(3)], 1)
        w = len(xs)
        a = (np.arange(len(zs) - 1)[:, None] * w + np.arange(w - 1)[None, :]).ravel()
        tris = np.concatenate([np.stack([a, a + 1, a + w], 1), np.stack([a + 1, a + w + 1, a + w], 1)])
        return np.stack([x.ravel(), y, z.ravel()], 1), normal / np.linalg.norm(normal, axis=1, keepdims=True), spots, np.ones(len(spots)), tris
    squares = {}
    for i in range(int(2 * INNER / CHUNK)):
        for j in range(int(2 * INNER / CHUNK)):
            x, z = -INNER + i * CHUNK, -INNER + j * CHUNK
            squares[f"land_{i}_{j}"] = piece(np.arange(x, x + CHUNK + 0.01, STEP), np.arange(z, z + CHUNK + 0.01, STEP))
    edge, far = INNER - 2, np.arange(-REACH, REACH + 0.1, 4.0)
    # Around the fine part, and a little way under it, so that no gap shows between them.
    for name, xs, zs in (("north", far, np.append(np.arange(-REACH, -edge - 2, 4.0), -edge)), ("south", far, np.append(edge, np.arange(edge + 2, REACH + 0.1, 4.0))),
                         ("west", np.append(np.arange(-REACH, -edge - 2, 4.0), -edge), np.linspace(-edge, edge, 35)), ("east", np.append(edge, np.arange(edge + 2, REACH + 0.1, 4.0)), np.linspace(-edge, edge, 35))):
        squares[f"land_{name}"] = piece(xs, zs, 0.2)
    return squares


def stream(land):
    """The water: across it u goes from -1 to 1, along it v is in metres."""
    line, high, half = land.creek[::4], land.water[::4], land.half[::4]
    near = np.abs(line).max(1) < 60
    line, high, half = line[near], high[near], half[near]
    ways = np.gradient(line, axis=0)
    ways /= np.linalg.norm(ways, axis=1, keepdims=True)
    side = np.stack([-ways[:, 1], ways[:, 0]], 1)
    long = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    parts = np.array([-1, -0.5, 0, 0.5, 1.0])
    at = np.concatenate([np.stack([line[:, 0] + side[:, 0] * p * (half + 0.55), high, line[:, 1] + side[:, 1] * p * (half + 0.55)], 1)[:, None] for p in parts], 1).reshape(-1, 3)
    uv = np.stack([np.tile(parts, len(line)), np.repeat(long, len(parts))], 1)
    w = len(parts)
    a = (np.arange(len(line) - 1)[:, None] * w + np.arange(w - 1)[None, :]).ravel()
    tris = np.concatenate([np.stack([a, a + 1, a + w], 1), np.stack([a + 1, a + w + 1, a + w], 1)])
    faces = np.cross(at[tris[:, 1]] - at[tris[:, 0]], at[tris[:, 2]] - at[tris[:, 0]])
    if faces[:, 1].mean() > 0:
        tris = tris[:, [0, 2, 1]]
    return at, np.tile([0, 1.0, 0], (len(at), 1)), uv, np.ones(len(at)), tris


def what_people_built(land, pack):
    """Puts up everything from woods_built.py where it belongs."""
    of = pack.about["materials"]
    high = lambda p: float(land.at(np.array(p, float)))
    spots = pack.about["built"] = {}

    def add(name, surfaces, materials, at, y, turn):
        pack.mesh(name, *surfaces)
        of[name] = materials
        spots[name] = [float(at[0]), float(y), float(at[1]), float(turn)]

    way = land.bridge_way
    add("bridge", [built.bridge()], ["timber"], land.bridge, land.deck, -np.arctan2(way[1], way[0]))
    add("tower", [built.tower(DECK)], ["timber"], land.tower, high(land.tower), 0.0)
    for i, (post, target) in enumerate(zip(land.posts, land.targets)):
        y = land.eyes[i]
        if y < 4:
            add(f"post_{i}", [built.post(y)], ["timber"], post, high(post), np.arctan2(post[0] - target[0], post[1] - target[1]))
    faces = lambda at, to: np.arctan2(at[0] - to[0], at[1] - to[1])  # turns -Z towards something
    wood, paper = built.sign()
    add("sign", [wood, paper], ["timber", "board"], land.sign, high(land.sign), faces(land.sign, land.sign_faces))
    add("bench", [built.bench()], ["timber"], land.bench, high(land.bench), faces(land.bench, land.bench_faces))
    fly, ropes = built.tent()
    add("tent", [fly, ropes], ["tent", "rope"], land.tent, high(land.tent), faces(land.tent, land.camp))


if __name__ == "__main__":
    land = Land()
    woods = Woods(land)
    pack = Pack()
    models(pack)
    of = pack.about["materials"]
    squares = ground(land)
    for name, surface in squares.items():
        pack.mesh(name, surface)
        of[name] = ["ground"]
    pack.mesh("creek", stream(land))
    of["creek"] = ["water"]
    what_people_built(land, pack)
    pack.about["squares"] = list(squares)
    span = np.abs(land.axis) <= 40.0
    inner = np.ix_(span, span)
    pack.about["land"] = {"step": STEP, "from": -40.0, "wide": int(span.sum()), "heights": pack.put(land.height[inner], fine=512)}
    # How much light, mud, moss and water there is, as a picture of the whole land.
    axis = (np.arange(COVER) + 0.5) / COVER * 2 * REACH - REACH
    x, z = np.meshgrid(axis, axis)
    spots = np.stack([x.ravel(), z.ravel()], 1)
    cover = np.stack([land.at(spots, f).reshape(COVER, COVER) for f in (land.light / 1.25, land.mud, land.moss, land.wet)], -1)
    pack.about["cover"] = {"wide": COVER, "reach": REACH, "bytes": pack.put((cover.clip(0, 1) * 255).round(), "u1")}
    every = slice(None, None, 5)
    pack.about["trail"] = [[float(np.round(v, 3)) for v in p] for p in land.trail[every]]
    pack.about["access"] = [[float(np.round(v, 3)) for v in p] for p in land.access[every] if np.abs(p).max() < 38.5]
    pack.about["creek"] = [[float(np.round(v, 3)) for v in (*p, w, h)] for p, w, h in zip(land.creek[every], land.water[every], land.half[every]) if np.abs(p).max() < 40]
    pack.about["bridge"] = {"at": [float(v) for v in land.bridge], "way": [float(v) for v in land.bridge_way], "deck": land.deck, **built.BRIDGE}
    pack.about["ford"] = [float(v) for v in land.ford]
    pack.about["trunks"] = [[round(float(v), 3) for v in p] for p in woods.trunks]
    pack.about["chunk"], pack.about["inner"] = CHUNK, INNER
    pack.about["things"] = {}
    for model, them in sorted(woods.things.items()):
        rows = np.array([np.concatenate([frame, at[:, None]], 1).ravel() for frame, at in them])
        pack.about["things"][model] = {"count": len(rows), "frames": pack.put(rows, fine=2048)}
    print(pack.write(sys.argv[2]) // 1024, "KB;", {k: len(v) for k, v in sorted(woods.things.items())})
    print("bridge", land.bridge.round(2), "deck %.2f" % land.deck, "ford", land.ford.round(2), "heights %.1f to %.1f" % (land.height[inner].min(), land.height[inner].max()))
