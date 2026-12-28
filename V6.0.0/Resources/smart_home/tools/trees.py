"""Grows trees: a trunk with a flared foot, branches on branches, and sprays of twigs on see-through cards at the ends."""
import numpy as np

UP = np.array([0.0, 1.0, 0.0])

# How each kind grows. Per level of branching (trunk first): how many branches for every metre of the one they are on,
# where along it the first one comes, how far they lean away from it, how long they get for its length, how much they
# wander, and how much they turn up (or, below 0, hang).
KINDS = {
    "oak": dict(height=(11, 14), radius=(0.27, 0.36), per=(1.25, 1.75), first=(0.2, 0.18), lean=(60, 50), share=(0.6, 0.5), wander=(0.10, 0.26, 0.34), rise=(0.03, 0.10, 0.05),
                spray=(1.0, 1.6), sprays=3.2, bark="oak", tile=0.9, roots=5),
    "beech": dict(height=(14, 18), radius=(0.2, 0.3), per=(1.55, 1.8), first=(0.3, 0.16), lean=(50, 42), share=(0.4, 0.48), wander=(0.05, 0.15, 0.2), rise=(0.02, 0.15, 0.06),
                  spray=(1.0, 1.5), sprays=3.2, bark="beech", tile=0.75, roots=4),
    "ash": dict(height=(13, 16), radius=(0.17, 0.25), per=(1.4, 1.7), first=(0.36, 0.2), lean=(46, 44), share=(0.42, 0.45), wander=(0.07, 0.2, 0.25), rise=(0.02, 0.2, 0.12),
                spray=(1.0, 1.5), sprays=3.0, bark="rough", tile=0.8, roots=4),
    "birch": dict(height=(11, 14), radius=(0.10, 0.15), per=(2.3, 1.9), first=(0.24, 0.15), lean=(48, 42), share=(0.27, 0.5), wander=(0.07, 0.14, 0.2), rise=(0.01, 0.02, -0.12),
                  spray=(0.9, 1.4), sprays=3.4, bark="birch", tile=0.6, roots=3),
    "pole": dict(height=(6, 9), radius=(0.045, 0.075), per=(2.4,), first=(0.3,), lean=(48,), share=(0.32,), wander=(0.08, 0.2), rise=(0.03, 0.12),
                 spray=(0.8, 1.2), sprays=3.0, bark="beech", tile=0.5, roots=2),
}


def turned(v, axis, angle):
    axis = axis / np.linalg.norm(axis)
    return v * np.cos(angle) + np.cross(axis, v) * np.sin(angle) + axis * (axis @ v) * (1 - np.cos(angle))


def any_across(v):
    a = np.cross(v, UP if abs(v[1]) < 0.9 else np.array([1.0, 0, 0]))
    return a / np.linalg.norm(a)


class Tree:
    def __init__(self, kind, seed, **changes):
        self.kind = dict(KINDS[kind], **changes)
        self.dice = np.random.default_rng(seed)
        self.limbs = []   # (level, points, radii)
        self.sprays = []  # (at, along, size, which)
        k, d = self.kind, self.dice
        self.height = d.uniform(*k["height"])
        self.radius = d.uniform(*k["radius"])
        lean = turned(UP, any_across(turned(np.array([1.0, 0, 0]), UP, d.uniform(0, 6.28))), d.uniform(0.0, 0.07))
        self.grow(0, np.zeros(3), lean, self.height, self.radius)

    def grow(self, level, start, along, length, radius):
        k, d = self.kind, self.dice
        steps = max(4, int(length / (0.55, 0.42, 0.32, 0.3)[min(level, 3)]))
        points, radii, ways = [start], [radius], [along]
        way = along / np.linalg.norm(along)
        for i in range(1, steps + 1):
            part = i / steps
            way = way + d.normal(0, k["wander"][min(level, len(k["wander"]) - 1)] * 0.5, 3) + UP * k["rise"][min(level, len(k["rise"]) - 1)] * (1 if level else 0.4)
            way /= np.linalg.norm(way)
            points.append(points[-1] + way * length / steps)
            radii.append(max(radius * ((1 - part ** 1.25) ** 0.85 if level == 0 else 1 - 0.85 * part ** 0.9), 0.006))
            ways.append(way)
        points, radii = np.array(points), np.array(radii)
        self.limbs.append((level, points, radii))
        deepest = len(k["per"])
        if level < deepest:
            first = k["first"][level]
            count = max(2, int(round(length * (1 - first) * k["per"][level])))
            turn = d.uniform(0, 6.28)
            for i in range(count):
                part = first + (1 - first) * (i + d.uniform(0.1, 0.9)) / count
                at = part * steps
                low = min(int(at), steps - 1)
                on = points[low] + (points[low + 1] - points[low]) * (at - low)
                thick = radii[low] + (radii[low + 1] - radii[low]) * (at - low)
                turn += 2.4 + d.normal(0, 0.35)
                axis = turned(any_across(ways[low]), ways[low], turn)
                child = turned(ways[low], axis, np.radians(k["lean"][level] * d.uniform(0.75, 1.25) * (1 - 0.35 * part)))
                long = length * k["share"][level] * d.uniform(0.7, 1.15) * (1 - 0.62 * (part - first) / (1 - first))
                if long > k.get("least", 0.35):
                    self.grow(level + 1, on, child, long, min(thick * d.uniform(0.5, 0.72), long * 0.045 + 0.004))
        if level >= deepest - 1:
            # Twigs, all along the last branches.
            for i in range(max(1, int(length * k["sprays"] * (1 if level == deepest else 0.5)))):
                at = d.uniform(0.35, 1.0) * steps
                low = min(int(at), steps - 1)
                on = points[low] + (points[low + 1] - points[low]) * (at - low)
                axis = turned(any_across(ways[low]), ways[low], d.uniform(0, 6.28))
                self.sprays.append((on, turned(ways[low], axis, np.radians(d.uniform(15, 55))), d.uniform(*k["spray"]), int(d.integers(4))))
            self.sprays.append((points[-1] - ways[-1] * 0.1, ways[-1], d.uniform(*k["spray"]), int(d.integers(4))))

    # ---------- meshes ----------
    def tube(self, points, radii, sides, foot=False):
        """A tube along the points, with its bark going round a whole number of times."""
        n = len(points)
        ways = np.gradient(points, axis=0)
        ways /= np.linalg.norm(ways, axis=1, keepdims=True)
        across = any_across(ways[0])
        long = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(points, axis=0), axis=1))])
        turn = np.linspace(0, 2 * np.pi, sides + 1)
        rounds = max(1, round(2 * np.pi * radii[0] / self.kind["tile"]))
        at, normal, uv = [], [], []
        phase = self.dice.uniform(0, 6.28, 3)
        for i in range(n):
            across = across - ways[i] * (across @ ways[i])
            across /= np.linalg.norm(across)
            other = np.cross(ways[i], across)
            r = np.full(sides + 1, radii[i])
            if foot:
                h = points[i][1]
                lobes = self.kind["roots"]
                r = r * (1 + 0.05 * np.sin(2 * turn + phase[0] + h * 0.7) + 0.03 * np.sin(3 * turn + phase[1] - h * 1.3))
                r = r + radii[0] * np.exp(-max(h, 0) / (0.16 + radii[0] * 0.5)) * (0.42 + 0.5 * np.maximum(0, np.cos(lobes * turn + phase[2] + 0.4 * np.sin(turn))) ** 1.5)
            ring = np.cos(turn)[:, None] * across + np.sin(turn)[:, None] * other
            at.append(points[i] + ring * r[:, None])
            normal.append(ring)
            uv.append(np.stack([turn / (2 * np.pi) * rounds, np.full(sides + 1, -long[i] / (self.kind["tile"] * max(1.0, 1.0)))], 1))
        at, normal, uv = np.concatenate(at), np.concatenate(normal), np.concatenate(uv)
        a = (np.arange(n - 1)[:, None] * (sides + 1) + np.arange(sides)[None, :]).ravel()
        tris = np.concatenate([np.stack([a, a + sides + 1, a + 1], 1), np.stack([a + 1, a + sides + 1, a + sides + 2], 1)])
        if foot:  # the flare changes which way it faces
            normal = smooth_normals(at, tris, normal)
        return at, normal, uv, tris

    def wood(self, sides, levels, coarse=1, thinnest=0.0):
        """Everything with bark on it."""
        parts, start = [], 0
        for level, points, radii in self.limbs:
            if level >= levels or radii[0] < thinnest:
                continue
            if level == 0:
                points, radii = refine_foot(points, radii, coarse)
            elif coarse > 1:
                keep = np.unique(np.concatenate([np.arange(0, len(points), coarse), [len(points) - 1]]))
                points, radii = points[keep], radii[keep]
            at, normal, uv, tris = self.tube(points, radii, sides[level], level == 0)
            shade = np.clip(0.45 + at[:, 1] * 1.6, 0.45, 1.0) if level == 0 else np.ones(len(at))
            parts.append((at, normal, uv, shade, tris + start))
            start += len(at)
        return [np.concatenate(p) for p in zip(*parts)]

    def twigs(self, share=1.0, bigger=1.0):
        """The sprays: a card for each, bent a little along its middle, four pictures in a square."""
        at, normal, uv, tris = [], [], [], []
        dice = np.random.default_rng(5)
        chosen = [s for s in self.sprays if dice.random() < share]
        for on, along, size, which in chosen:
            size = size * bigger
            along = along / np.linalg.norm(along)
            across = turned(any_across(along), along, dice.uniform(0, 6.28)) * size * 0.5
            face = np.cross(across, along)
            face = face / np.linalg.norm(face)
            tip = on + along * size
            corners = np.array([on - across, on + across, tip + across, tip - across])
            left, top = (which % 2) * 0.5, (which // 2) * 0.5
            uv.append(np.array([[left, top + 0.5], [left + 0.5, top + 0.5], [left + 0.5, top], [left, top]]))
            # Lit like the ball of twigs they are part of, not like the flat card they are.
            out = on - np.array([0, self.height * 0.55, 0])
            normal.append(np.tile((out / np.linalg.norm(out) + UP * 0.6), (4, 1)))
            tris.append(np.array([[0, 2, 1], [0, 3, 2]]) + len(at) * 4)
            at.append(corners)
        normal = np.concatenate(normal)
        return np.concatenate(at), normal / np.linalg.norm(normal, axis=1, keepdims=True), np.concatenate(uv), np.ones(len(at) * 4), np.concatenate(tris)


def refine_foot(points, radii, coarse):
    """More rings where the trunk meets the ground, and a bit of trunk below it."""
    long = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(points, axis=0), axis=1))])
    near = np.array([-0.35, 0.0, 0.08, 0.18, 0.32, 0.52, 0.8, 1.2, 1.7, 2.3, 3.0, 3.8] if coarse == 1 else [-0.35, 0.0, 0.2, 0.6, 1.6])
    near = near[near < long[-1] - 0.1]
    rest = np.arange(near[-1] + 0.9 * coarse, long[-1], 0.9 * coarse)
    at = np.concatenate([near, rest, [long[-1]]])
    inside = np.maximum(at, 0)
    out = np.stack([np.interp(inside, long, points[:, i]) for i in range(3)], 1)
    out[0] = points[0] + (points[0] - points[1]) / np.linalg.norm(points[1] - points[0]) * 0.35
    return out, np.interp(inside, long, radii)


def smooth_normals(at, tris, before):
    faces = np.cross(at[tris[:, 1]] - at[tris[:, 0]], at[tris[:, 2]] - at[tris[:, 0]])
    _, same = np.unique(np.round(at, 4), axis=0, return_inverse=True)
    same = same.ravel()
    out = np.zeros((same.max() + 1, 3))
    for i in range(3):
        np.add.at(out, same[tris[:, i]], faces)
    out = out[same]
    out /= np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-9)
    return np.where((out * before).sum(1, keepdims=True) < 0, -out, out)
