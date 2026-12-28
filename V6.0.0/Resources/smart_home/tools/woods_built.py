"""What people have put in the woods: the footbridge, the lookout tower, posts, a board, a bench and a tent.

Everything here is a surface as pack.py wants it, around its own middle, with -Z in front.
"""
import numpy as np


def joined(*surfaces):
    """One surface out of many."""
    out, start = [], 0
    for at, normal, uv, light, tris in surfaces:
        out.append((at, normal, uv, light, tris + start))
        start += len(at)
    return tuple(np.concatenate(p) for p in zip(*out))


def moved(surface, by=(0, 0, 0), turn=0.0):
    at, normal, uv, light, tris = surface
    c, s = np.cos(turn), np.sin(turn)
    spin = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
    return at @ spin.T + np.array(by, float), normal @ spin.T, uv, light, tris


class Timber:
    """Beams cut from rough wood. No two are quite the same."""

    def __init__(self, seed):
        self.dice, self.parts = np.random.default_rng(seed), []

    def beam(self, a, b, wide, high, up=(0, 1, 0), light=1.0, sloppy=0.0):
        """From a to b. `high` is across `up`, `wide` across the other way."""
        d = self.dice
        a, b = [np.array(p, float) + d.normal(0, sloppy, 3) if sloppy else np.array(p, float) for p in (a, b)]
        along = b - a
        long = np.linalg.norm(along)
        along /= long
        up = np.array(up, float)
        side = np.cross(along, up)
        side /= np.linalg.norm(side)
        up = np.cross(side, along)
        roll = d.normal(0, 0.012)
        side, up = side * np.cos(roll) + up * np.sin(roll), up * np.cos(roll) - side * np.sin(roll)
        w, h, cut = wide / 2, high / 2, min(wide, high) * 0.13
        # Eight sides: four faces and the worn edges between them.
        ring = np.array([[-w + cut, h], [w - cut, h], [w, h - cut], [w, -h + cut], [w - cut, -h], [-w + cut, -h], [-w, -h + cut], [-w, h - cut]])
        shift, tone = d.uniform(0, 1, 2), light * d.uniform(0.82, 1.0)
        at, normal, uv, tris = [], [], [], []
        gone = 0.0
        for i in range(8):
            p, q = ring[i], ring[(i + 1) % 8]
            out = np.array([p[1] - q[1], q[0] - p[0]])
            out /= np.linalg.norm(out)
            n = side * out[0] + up * out[1]
            n = n if n @ (side * (p + q)[0] + up * (p + q)[1]) > 0 else -n
            step = np.linalg.norm(q - p)
            k = len(at)
            for point, across in ((p, gone), (q, gone + step)):
                for end, down in ((a, 0.0), (b, long)):
                    at.append(end + side * point[0] + up * point[1])
                    normal.append(n)
                    uv.append([shift[0] + across * 1.3, shift[1] + down * 0.75])
            gone += step
            tris += [[k, k + 1, k + 2], [k + 1, k + 3, k + 2]]
        for end, n in ((a, -along), (b, along)):  # the sawn ends
            k = len(at)
            for x, y in ring:
                at.append(end + side * x + up * y)
                normal.append(n)
                uv.append([shift[0] + x * 1.3, shift[1] + y * 0.2])
            tris += [[k, k + i, k + i + 1] if n is along else [k, k + i + 1, k + i] for i in range(1, 7)]
        at, normal, tris = np.array(at), np.array(normal), np.array(tris)
        facing = np.einsum("ij,ij->i", np.cross(at[tris[:, 1]] - at[tris[:, 0]], at[tris[:, 2]] - at[tris[:, 0]]), normal[tris[:, 0]])
        tris[facing > 0] = tris[facing > 0][:, [0, 2, 1]]  # Godot draws what goes round clockwise
        self.parts.append((at, normal, np.array(uv), np.full(len(at), tone), tris))
        return self

    def done(self, shade=None):
        """All of it. `shade` says how much light gets to a point."""
        at, normal, uv, light, tris = joined(*self.parts)
        if shade:
            light = light * np.clip(shade(at), 0.2, 1)
        return at, normal, uv, light, tris


BRIDGE = dict(long=2.05, wide=0.62)


def bridge():
    """Along X, with its deck at 0."""
    wood, d = Timber(31), np.random.default_rng(6)
    long, wide = BRIDGE["long"], BRIDGE["wide"]
    for z in (-0.4, 0.4):
        wood.beam((-long - 0.1, -0.15, z), (long + 0.1, -0.15, z), 0.13, 0.2, light=0.6)
    x = -long
    while x < long - 0.05:
        wood.beam((x + 0.07, -0.024, -wide - d.uniform(0, 0.03)), (x + 0.07, -0.024 + d.normal(0, 0.003), wide + d.uniform(0, 0.03)), 0.138, 0.045, light=d.uniform(0.75, 1.1))
        x += 0.15
    for z in (-wide - 0.05, wide + 0.05):
        for x in (-long + 0.08, 0.0, long - 0.08):
            wood.beam((x, -0.35, z), (x, 1.03, z), 0.09, 0.09, up=(0, 0, 1), sloppy=0.008)
        for y, thick in ((1.02, 0.09), (0.55, 0.075)):
            wood.beam((-long - 0.05, y, z), (long + 0.05, y, z), 0.045, thick, sloppy=0.006)
    return wood.done(lambda p: 0.55 + 0.45 * np.clip((p[:, 1] + 0.12) / 0.14, 0, 1))


def tower(deck):
    """Around its middle, standing on 0. The ladder is on the +Z side."""
    wood = Timber(41)
    foot, head, eaves = 1.72, 1.38, deck + 2.12
    legs = [(x, z) for x in (-1, 1) for z in (-1, 1)]
    at = lambda x, z, y: np.array([x, 0, z]) * (foot + (head - foot) * min(y / deck, 1.0)) + [0, y, 0]
    for x, z in legs:
        wood.beam(at(x, z, -0.4), at(x, z, deck), 0.2, 0.2, up=(0, 0, 1))
        wood.beam(at(x, z, deck - 0.1), at(x, z, eaves), 0.15, 0.15, up=(0, 0, 1))
    for i in range(4):  # braces across every side
        a, b = [((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))][i]
        for low, high in ((0.35, deck * 0.5), (deck * 0.5, deck - 0.3)):
            if i == 2 and low < 1:
                continue  # that's where the ladder goes up
            wood.beam(at(*a, low), at(*b, high), 0.045, 0.13, sloppy=0.01)
            wood.beam(at(*b, low), at(*a, high), 0.045, 0.13, sloppy=0.01)
        wood.beam(at(*a, deck * 0.5), at(*b, deck * 0.5), 0.07, 0.15)
        wood.beam(at(*a, deck - 0.17), at(*b, deck - 0.17), 0.08, 0.2)
        wood.beam(at(*a, eaves - 0.06), at(*b, eaves - 0.06), 0.07, 0.14)
    for x in np.arange(-1.5, 1.51, 0.5):
        wood.beam((x, deck - 0.1, -1.55), (x, deck - 0.1, 1.55), 0.06, 0.12, light=0.7)
    for z in np.arange(-1.55, 1.56, 0.155):
        wood.beam((-1.58, deck - 0.02, z), (1.58, deck - 0.02, z), 0.148, 0.036)
    for side in range(4):  # rails with boards behind them, but for the gap by the ladder
        c, s = [(1, 0), (0, 1), (-1, 0), (0, -1)][side]
        spot = lambda u, y, out=1.47: (c * out - s * u, y, s * out + c * u)
        for u in np.arange(-1.38, 1.4, 0.153):
            if side == 1 and abs(u) < 0.42:
                continue
            wood.beam(spot(u, deck + 0.06, 1.44), spot(u, deck + 0.98, 1.44), *((0.025, 0.125) if c else (0.125, 0.025)), up=(0, 0, 1), sloppy=0.004)
        for y in (deck + 1.02, deck + 0.18):
            for u, v in (((-1.5, -0.45), (0.45, 1.5)) if side == 1 else ((-1.5, 1.5),)):
                wood.beam(spot(u, y), spot(v, y), 0.05, 0.1)
    # A roof of overlapping boards, sloping four ways.
    peak = eaves + 0.95
    for side in range(4):
        c, s = [(1, 0), (0, 1), (-1, 0), (0, -1)][side]
        for i in range(9):
            part = i / 9
            out, y = 1.95 * (1 - part), eaves - 0.1 + (peak - eaves + 0.1) * part
            half = out + 0.02
            a, b = (c * out - s * -half, y, s * out + c * -half), (c * out - s * half, y, s * out + c * half)
            wood.beam(a, b, 0.29, 0.026, up=(c * 0.55, 1.0, s * 0.55), light=0.72)
        wood.beam((0, peak, 0), (1.98 * (c - s) , eaves - 0.12, 1.98 * (s + c)), 0.1, 0.05, light=0.6)
    for x in (-0.24, 0.24):
        wood.beam((x, -0.2, 2.35), (x, deck + 0.95, 1.5), 0.045, 0.095, up=(0, 0, 1))
    for i in range(16):
        y = 0.22 + i * 0.29
        z = 2.35 + (1.5 - 2.35) * (y + 0.2) / (deck + 1.15)
        wood.beam((-0.25, y, z), (0.25, y, z), 0.05, 0.035)
    wood.beam((head * 0.9, eaves - 0.12, -head * 0.9), (2.05, eaves - 0.12, -2.05), 0.07, 0.07)  # what the camera hangs from
    under = lambda p: np.where((np.abs(p[:, 0]) < 1.6) & (np.abs(p[:, 2]) < 1.6) & (p[:, 1] < deck - 0.03), 0.55 + 0.35 * np.clip((deck - p[:, 1]) / 2.5, 0, 1), np.where((p[:, 1] < eaves) & (p[:, 1] > deck - 0.03), 0.8, 1.0)) * np.clip(0.45 + p[:, 1] * 2, 0.45, 1)
    return wood.done(under)


def post(high):
    """What a camera hangs from: it is at (0, high, 0), and looks along -Z."""
    wood = Timber(int(high * 100))
    wood.beam((0, -0.5, 0.34), (0, high + 0.34, 0.34), 0.11, 0.11, up=(0, 0, 1))
    wood.beam((0, high + 0.17, 0.38), (0, high + 0.17, -0.07), 0.07, 0.075)
    wood.beam((0, high - 0.12, 0.31), (0, high + 0.13, 0.08), 0.045, 0.05)
    return wood.done(lambda p: np.clip(0.45 + p[:, 1] * 2, 0.45, 1))


def sign():
    """The frame and roof of the board at the trailhead, and its face, which looks along -Z."""
    wood = Timber(51)
    for x in (-0.72, 0.72):
        wood.beam((x, -0.4, 0), (x, 1.98, 0), 0.12, 0.12, up=(0, 0, 1))
    for y in (0.76, 1.8):
        wood.beam((-0.72, y, 0.0), (0.72, y, 0.0), 0.06, 0.09)
    for i in range(6):
        wood.beam((-0.68, 0.87 + i * 0.17, 0.03), (0.68, 0.87 + i * 0.17, 0.03), 0.022, 0.165)
    for side in (-1, 1):
        for i in range(3):
            z, y = side * (0.06 + i * 0.13), 2.13 - i * 0.075
            wood.beam((-0.98, y, z), (0.98, y, z), 0.16, 0.022, up=(0, 1, side * 0.58), light=0.8)
    face = np.array([[-0.62, 0.84, -0.012], [0.62, 0.84, -0.012], [0.62, 1.74, -0.012], [-0.62, 1.74, -0.012]])
    # Seen from the front, +X is on the left.
    paper = (face, np.tile([0, 0, -1.0], (4, 1)), np.array([[1, 1], [0, 1], [0, 0], [1, 0.0]]), np.ones(4), np.array([[0, 1, 2], [0, 2, 3]]))
    return wood.done(lambda p: np.clip(0.45 + p[:, 1] * 2, 0.45, 1)), paper


def bench():
    wood = Timber(61)
    for x in (-0.62, 0.62):
        wood.beam((x, -0.25, 0.16), (x, 0.8, 0.27), 0.09, 0.07, up=(0, 0, 1))
        wood.beam((x, -0.25, -0.18), (x, 0.42, -0.18), 0.09, 0.07, up=(0, 0, 1))
        wood.beam((x, 0.41, -0.24), (x, 0.41, 0.22), 0.06, 0.08)
    for z in (-0.2, -0.05, 0.1):
        wood.beam((-0.84, 0.47, z), (0.84, 0.47, z), 0.135, 0.04)
    for y in (0.62, 0.77):
        wood.beam((-0.84, y, 0.2 + (y - 0.6) * 0.1), (0.84, y, 0.2 + (y - 0.6) * 0.1), 0.03, 0.11)
    return wood.done(lambda p: np.clip(0.4 + p[:, 1] * 1.5, 0.4, 1))


def tent():
    """A low dome for two on two crossed poles, zipped up, its door along -Z, pegged down with guy lines."""
    d = np.random.default_rng(71)
    wide, long, high = 1.12, 1.42, 1.12
    n, m = 64, 20
    turn = np.linspace(0, 2 * np.pi, n + 1)
    at = []
    for j in range(m + 1):
        up = np.sin(j / m * np.pi / 2)
        r = np.cos(j / m * np.pi / 2) ** 0.72
        # Tight over the poles, which run corner to corner, and slack between them.
        slack = (0.5 - 0.5 * np.cos(4 * (turn - np.pi / 4)))
        corner = 1 / np.maximum(np.abs(np.cos(turn)), np.abs(np.sin(turn))) ** 0.62
        reach = r * corner * (1 - 0.055 * slack * np.sin(np.pi * min(up * 1.1, 1)))
        ripple = 0.006 * np.sin(turn * 23 + up * 9) * (1 - up) + 0.005 * np.sin(turn * 9 + up * 31)
        at.append(np.stack([np.sin(turn) * wide * (reach + ripple), np.full(n + 1, high * up) * (1 - 0.05 * slack * (1 - r)), -np.cos(turn) * long * (reach + ripple)], 1))
    at = np.concatenate(at)
    a = (np.arange(m)[:, None] * (n + 1) + np.arange(n)[None, :]).ravel()
    tris = np.concatenate([np.stack([a, a + n + 1, a + 1], 1), np.stack([a + 1, a + n + 1, a + n + 2], 1)])
    faces = np.cross(at[tris[:, 1]] - at[tris[:, 0]], at[tris[:, 2]] - at[tris[:, 0]])
    if (np.einsum("ij,ij->i", faces, at[tris].mean(1) - [0, 0.2, 0]) > 0).mean() > 0.5:
        tris = tris[:, [0, 2, 1]]  # Godot draws what goes round clockwise
    else:
        faces = -faces
    normal = np.zeros_like(at)
    for i in range(3):
        np.add.at(normal, tris[:, i], faces)
    row = np.arange(m + 1) * (n + 1)
    normal[row] = normal[row + n] = normal[row] + normal[row + n]
    normal /= np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1e-9)
    uv = np.stack([np.tile(turn / (2 * np.pi), m + 1), np.repeat(np.arange(m + 1) / m, n + 1)], 1)
    fly = (at, normal, uv, np.clip(0.5 + at[:, 1] * 1.8, 0.5, 1), tris)
    ropes = Timber(72)
    for x in (-1, 1):
        for z in (-1, 1):
            peg = np.array([x * 1.75, 0.02, z * 2.05])
            ropes.beam((x * 0.82, 0.62, z * 1.02), peg, 0.006, 0.006)
            ropes.beam(peg + [0, 0.05, 0], peg - [x * 0.03, 0.1, z * 0.03], 0.012, 0.012, up=(0, 0, 1))
    return fly, ropes.done()
