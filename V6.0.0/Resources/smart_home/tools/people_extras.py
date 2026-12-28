"""What people wear that isn't cut from ready-made clothes: hats, hoods, helmets, hi-vis vests, backpacks, shorts and beards.

Everything here works on a finished Person: in metres, standing on y = 0, looking along -Z.
"""
import numpy as np
import trimesh

from people import BONES, keep, normals, pieces, triangles

HEAD, NECK, CHEST = (next(i for i, b in enumerate(BONES) if b[0] == n) for n in ("head", "neck", "chest"))
ARMS = [i for i, b in enumerate(BONES) if b[0].split("_")[0] in ("shoulder", "elbow", "wrist")]


def smooth(low, high, v):
    t = np.clip((np.asarray(v, float) - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def grid(rows, columns, closed=False):
    """Quads between rows of points, seen from outside when rows go up and columns go to the left."""
    a = np.arange(rows - 1)[:, None] * columns + np.arange(columns if closed else columns - 1)[None, :]
    right = a + 1 if not closed else a - np.arange(columns) + (np.arange(columns) + 1) % columns
    return np.stack([a, right, right + columns, a + columns], -1).reshape(-1, 4)


def sheet(at, closed=False, only=HEAD, uv=None):
    """A part made of rows of points."""
    rows, columns = at.shape[:2]
    if uv is None:
        uv = np.stack(np.meshgrid(np.linspace(0, 1, columns), np.linspace(1, 0, rows)), -1)
    pull = np.zeros((rows * columns, len(BONES)))
    pull[:, only] = 1
    faces = grid(rows, columns, closed)
    return dict(at=at.reshape(-1, 3), pull=pull, verts=faces, places=faces, uvs=uv.reshape(-1, 2), outer=np.ones(rows * columns))


def join(*parts):
    out, start = {}, np.cumsum([0] + [len(p["at"]) for p in parts])
    places = np.cumsum([0] + [len(p["uvs"]) for p in parts])
    for key in ("at", "pull", "uvs", "outer"):
        out[key] = np.concatenate([p[key] for p in parts])
    out["verts"] = np.concatenate([p["verts"] + s for p, s in zip(parts, start)])
    out["places"] = np.concatenate([p["places"] + s for p, s in zip(parts, places)])
    return out


def shaded(part, outer):
    return dict(part, outer=np.full(len(part["at"]), float(outer)))


def lump(at, half, square=0.35, only=CHEST, rows=9, columns=20):
    """A box with very round corners."""
    bend = lambda v: np.sign(v) * np.abs(v) ** square
    up, turn = np.linspace(-np.pi / 2, np.pi / 2, rows)[:, None], np.linspace(0, -2 * np.pi, columns, endpoint=False)[None, :]
    points = np.stack([bend(np.cos(up)) * bend(np.cos(turn)), np.repeat(bend(np.sin(up)), columns, 1), bend(np.cos(up)) * bend(np.sin(turn))], -1)
    return sheet(points * half + at, True, only)


class Wardrobe:
    def __init__(self, person):
        self.person, self.joints = person, person.joints
        self.skin = person.parts["skin"]
        self.eye = person.parts["eyes"]["at"][:, 1].mean()
        head = self.skin["at"][self.skin["pull"][:, HEAD] > 0.6]
        self.head = head[head[:, 1] > self.eye - 0.13]
        self.top, self.back = self.head[:, 1].max(), self.head[:, 2].max()
        self.middle = np.array([0, self.eye + 0.02, (self.head[:, 2].min() + 0.02 + self.back) / 2])
        self.hats()
        self.hood()
        self.cut()
        self.vest()
        self.pack()
        self.beard()

    # ---------- on the head ----------
    def reach(self, hull, ways, centre):
        """How far the head goes in each of these directions, smoothed."""
        flat = ways.reshape(-1, 3)
        far = np.full(len(flat), 0.1)
        points, rays, _ = hull.ray.intersects_location(np.tile(centre, (len(flat), 1)), flat, multiple_hits=False)
        far[rays] = np.linalg.norm(points - centre, axis=1)
        far = far.reshape(ways.shape[:2])
        for _ in range(3):
            padded = np.pad(far, ((1, 1), (0, 0)), "edge")
            far = (2 * far + np.roll(far, 1, 1) + np.roll(far, -1, 1) + padded[2:] + padded[:-2]) / 6
        return far

    def dome(self, lift, edge, above=None, rows=9, columns=40):
        """A smooth shell over the head. The edge is how high above the eyes it ends: in front, at the sides and at the back."""
        if above is None:  # over the ears, not round them
            wide = np.abs(self.head[self.head[:, 1] > self.eye + 0.05, 0]).max()
            covers = (self.head[:, 1] > self.eye - 0.01) & (np.abs(self.head[:, 0]) < wide)
        else:
            covers = self.head[:, 1] > self.eye + above
        hull = trimesh.convex.convex_hull(self.head[covers])
        turn = np.linspace(0, 2 * np.pi, columns, endpoint=False)
        steep = np.radians(np.linspace(-65, 90, 63))[:, None]
        ways = np.stack([np.cos(steep) * -np.sin(turn), np.repeat(np.sin(steep), columns, 1), np.cos(steep) * -np.cos(turn)], -1)
        shell = self.middle + ways * (self.reach(hull, ways, self.middle)[..., None] + lift)
        front, side, back = edge
        away = np.abs((turn + np.pi) % (2 * np.pi) - np.pi)
        ends = self.eye + np.where(away < np.pi / 2, front + (side - front) * smooth(0.5, 1.4, away), side + (back - side) * smooth(1.7, 2.8, away))
        points = np.zeros((rows, columns, 3))
        for c in range(columns):
            start = np.interp(ends[c], shell[:, c, 1], np.arange(63))
            for r, at in enumerate(start + (62 - start) * np.linspace(0, 1, rows) ** 0.9):
                low = min(int(at), 61)
                points[r, c] = shell[low, c] + (shell[low + 1, c] - shell[low, c]) * (at - low)
        return points, turn, away

    def under(self, name, edge, slack=0.012):
        """The hair that still shows under a hat."""
        hair = self.person.parts.get("hair")
        if hair is None:
            return
        front, side, back = edge
        at = hair["at"]
        away = np.abs(np.arctan2(at[:, 0], -(at[:, 2] - self.middle[2])))
        ends = self.eye + np.where(away < np.pi / 2, front + (side - front) * smooth(0.5, 1.4, away), side + (back - side) * smooth(1.7, 2.8, away))
        shows = at[:, 1] < ends + slack
        faces = shows[hair["verts"]].all(1)
        if faces.sum() > 4:
            self.person.parts["hair_" + name] = keep(hair, faces)

    def hats(self):
        parts = self.person.parts
        # A baseball cap.
        edge = (0.05, 0.036, 0.004)
        shell, turn, away = self.dome(0.009, edge)
        parts["cap"] = join(sheet(shell, True), shaded(self.visor(shell, turn, away, 0.078, 0.95, 0.27, 0.016), 0))
        self.under("cap", edge)
        # A knitted hat, with its edge folded up.
        edge = (0.034, -0.004, -0.03)
        shell, turn, away = self.dome(0.012, edge, 0.0)
        shell[-3:, :, 1] += np.array([0.004, 0.01, 0.013])[:, None]
        fold, _, _ = self.dome(0.017, edge, 0.0)
        out = (fold[0] - self.middle) * [1, 0, 1]
        out /= np.linalg.norm(out, axis=1, keepdims=True)
        cuff = np.stack([shell[0] - out * 0.004, fold[0] + out * 0.002, fold[0] + out * 0.004 + [0, 0.02, 0], fold[0] + out * 0.001 + [0, 0.042, 0], fold[0] - out * 0.012 + [0, 0.044, 0]])
        parts["beanie"] = join(sheet(shell, True), shaded(sheet(cuff, True), 0))
        self.under("beanie", edge)
        # A police officer's flat cap: a chequered band, a wide flat top and a shiny peak.
        edge = (0.05, 0.046, 0.034)
        shell, turn, away = self.dome(0.006, edge)
        ring = shell[0]
        out = (ring - self.middle) * [1, 0, 1]
        out /= np.linalg.norm(out, axis=1, keepdims=True)
        lifted = 0.012 * np.cos(turn)[:, None] * [0, 1, 0]
        band = np.stack([ring, ring + out * 0.002 + [0, 0.036, 0]])
        flat = np.stack([band[1], ring + out * 0.024 + [0, 0.056, 0] + lifted, ring + out * 0.03 + [0, 0.064, 0] + lifted, ring + out * 0.02 + [0, 0.071, 0] + lifted, ring - out * 0.035 + [0, 0.074, 0] + lifted,
                         np.tile(ring.mean(0) + [0, 0.074, 0], (len(turn), 1))])
        parts["peaked"] = join(sheet(flat, True), sheet(band, True, uv=np.stack(np.meshgrid(np.linspace(2, 3, len(turn)), [1, 0]), -1)), shaded(self.visor(ring[None], turn, away, 0.05, 1.0, 0.62, 0.0), 0))
        # A firefighter's helmet: round and hard, down over the ears and the neck, with its visor pushed up.
        edge = (0.062, -0.05, -0.07)
        shell, turn, away = self.dome(0.036, edge, -0.06, rows=12)
        shell[:, :, 1] += 0.010 * smooth(self.eye + 0.05, self.eye + 0.15, shell[:, :, 1])
        tucked = shell[0] + (self.middle - shell[0]) * [0.16, 0, 0.16]
        glass, _, _ = self.dome(0.044, (0.058, 0.07, 0.07), -0.06, rows=12)
        order = np.argsort(np.where(turn > np.pi, turn - 2 * np.pi, turn))
        order = order[away[order] < 1.35]
        parts["helmet"] = join(sheet(np.concatenate([tucked[None], shell]), True), shaded(sheet(glass[:4][:, order][:, ::-1]), 0))

    def visor(self, shell, turn, away, long, wide, down, curl):
        """The peak of a cap: long forward, down by this much for every metre out, its sides curled."""
        order = np.argsort(np.where(turn > np.pi, turn - 2 * np.pi, turn))
        order = order[away[order] < wide]
        ring = shell[0][order]
        across = away[order] / wide
        out = np.sqrt(np.maximum(1 - across ** 2, 0)) * long
        rows = [ring + np.stack([ring[:, 0] * 0.10 * f, -out * f * down - curl * across ** 2 * f - 0.002, -out * f], 1) for f in (0, 0.35, 0.7, 1.0)]
        above = np.stack(rows)
        below = above[::-1] - [0, 0.004, 0]
        return join(sheet(above[:, ::-1]), sheet(below[:, ::-1]))

    def hood(self, rows=9, columns=36):
        """Up, with a round opening for the face, its lower end tucked into the collar."""
        near = self.skin["at"][(self.skin["at"][:, 1] > self.joints["neck"][1] - 0.03) & (np.abs(self.skin["at"][:, 0]) < 0.12)]
        hull = trimesh.convex.convex_hull(near)
        centre = self.middle + [0, -0.03, 0.005]
        turn = np.linspace(0, 2 * np.pi, columns, endpoint=False)
        up, side = np.cos(turn), -np.sin(turn)
        opening = np.stack([side * 0.086, self.eye - 0.02 + np.where(up > 0, 0.118, 0.142) * up, self.middle[2] - 0.075 - 0.03 * up ** 2], 1)
        first = opening - centre
        first /= np.linalg.norm(first, axis=1, keepdims=True)
        backward = np.array([0, 0.18, 1.0]) / np.hypot(0.18, 1)
        part = np.linspace(0, 1, rows)[:, None, None]
        angle = np.arccos(np.clip(first @ backward, -1, 1))[None, :, None]
        ways = (np.sin((1 - part) * angle) * first + np.sin(part * angle) * backward) / np.sin(angle)
        folds = 0.004 * np.sin(turn * 9 + 1) * smooth(0.1, 0.9, -up)[None, :]
        far = self.reach(hull, ways, centre) + 0.021 + folds * np.sin(part[..., 0] * np.pi)
        shell = centre + ways * far[..., None]
        shell[0] = opening
        rim = np.stack([opening + (centre - opening) * 0.12 + [0, 0, 0.012], opening + [0, 0, -0.008], shell[1] * 0.4 + opening * 0.6 + (opening - centre) * 0.05])
        made = join(sheet(shell[::-1][:, ::-1], True), sheet(rim[::-1][:, ::-1], True))
        low = smooth(self.joints["head"][1] - 0.02, self.joints["neck"][1] - 0.01, made["at"][:, 1])
        made["pull"][:] = 0
        made["pull"][:, HEAD], made["pull"][:, NECK], made["pull"][:, CHEST] = 1 - low, low * (1 - low), low * low
        self.person.parts["hood"] = made

    # ---------- cut from what they have ----------
    def cut(self):
        parts = self.person.parts
        for shoe in ("trainers", "leather"):
            part = parts[shoe]
            piece = pieces(part["verts"], len(part["at"]))
            small = np.bincount(piece)[piece] < 400
            if shoe == "trainers":
                socks = keep(part, small[part["verts"]].all(1))
                parts["socks"] = socks
                # Under long trousers they must not poke out.
                slim = socks["at"].copy()
                for side in (-1, 1):
                    whose = np.sign(slim[:, 0]) == side
                    axis = slim[whose & (slim[:, 1] > slim[:, 1].max() - 0.03)].mean(0) * [1, 0, 1]
                    less = 0.3 * smooth(0.05, 0.11, slim[whose, 1])[:, None]
                    slim[whose] += (axis - slim[whose]) * [1, 0, 1] * less
                parts["ankles"] = dict(socks, at=slim)
            parts[shoe] = keep(part, ~small[part["verts"]].all(1))
        jeans = parts["jeans"]
        knee = self.joints["knee_left"][1]
        shorts = keep(jeans, jeans["at"][jeans["verts"]][:, :, 1].min(1) > knee - 0.01)
        n = normals(shorts["at"], shorts["verts"].ravel()[triangles(shorts["verts"], shorts["at"])])
        shorts["at"] = shorts["at"] + n * 0.014 * smooth(knee + 0.3, knee, shorts["at"][:, 1])[:, None]
        parts["shorts"] = shorts

    def vest(self):
        top = self.person.parts["long"]
        arms = top["pull"][:, ARMS].sum(1)
        neck = smooth(self.joints["neck"][1] - 0.05, self.joints["neck"][1] + 0.01, top["at"][:, 1])
        vest = keep(dict(top, beard=np.maximum(arms, neck)), (arms[top["verts"]] < 0.95).all(1))  # the shader cuts it off where this is a half
        n = normals(vest["at"], vest["verts"].ravel()[triangles(vest["verts"], vest["at"])])
        self.person.parts["vest"] = dict(vest, at=vest["at"] + n * 0.012)

    def pack(self):
        coat = self.person.parts["jacket"]["at"]
        y = self.joints["chest"][1] + 0.02
        z = coat[(np.abs(coat[:, 1] - y) < 0.12) & (np.abs(coat[:, 0]) < 0.1), 2].max()
        body = lump(np.array([0, y, z + 0.075]), np.array([0.145, 0.235, 0.09]))
        body["at"][:, 2] -= 0.03 * smooth(y, y + 0.25, body["at"][:, 1])
        pocket = lump(np.array([0, y - 0.09, z + 0.165]), np.array([0.11, 0.11, 0.04]))
        lid = lump(np.array([0, y + 0.2, z + 0.07]), np.array([0.135, 0.055, 0.085]), 0.5)
        self.person.parts["pack"] = join(body, shaded(pocket, 0), shaded(lid, 0))

    def beard(self):
        """Where hair grows on a face, kept in the vertex colours of the skin."""
        at = self.skin["at"]
        marks = self.person.marks
        mouth, chin = marks["mouth"], marks["chin"]
        nose = marks["nose"]
        x, y, z = np.abs(at[:, 0]), at[:, 1], at[:, 2]
        back = smooth(mouth[2] + 0.015, mouth[2] + 0.115, z)  # from the mouth to the ear
        upper = nose[1] - 0.006 - 0.016 * smooth(0.012, 0.034, x) * (1 - back) + 0.05 * back
        lower = chin[1] - 0.014 + 0.028 * back
        grows = smooth(upper + 0.004, upper - 0.005, y) * smooth(lower - 0.008, lower + 0.006, y) * smooth(mouth[2] + 0.142, mouth[2] + 0.125, z)
        lips = smooth(1.25, 0.85, np.hypot(x / 0.027, (y - mouth[1]) / 0.0105)) * smooth(mouth[2] + 0.03, mouth[2] + 0.01, z)
        self.skin["beard"] = np.where(self.skin["pull"][:, HEAD] > 0.3, grows * (1 - lips), 0)
