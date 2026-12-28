"""Makes the people: gives each one a body and a face, dresses them, and rigs them for the game.

    python3 people.py <folder of the ara3d-data package>/assets <folder to write to>

Then build_people.gd turns what this writes into the scenes in assets/people. See assets/CREDITS.md for the sources.
"""
import gzip, json, os, struct, sys
import numpy as np

SKIN = 13380  # the vertices after these only guide the clothes
KINDS = {"Uint32Array": "<u4", "Float32Array": "<f4", "Uint8Array": "u1", "Uint16Array": "<u2"}

# Who there is. Muscle and weight go from 0 to 1 with 0.5 in the middle, tall is in metres.
CAST = {
    "man_1": dict(man=1, age=29, muscle=.56, weight=.47, tall=1.81, race="caucasian", skin="young_caucasian_male", hair="short02", eyes="blue", seed=3),
    "man_2": dict(man=1, age=47, muscle=.50, weight=.66, tall=1.77, race="caucasian", skin="middleage_caucasian_male", hair="short04", eyes="grey", seed=8),
    "man_3": dict(man=1, age=63, muscle=.46, weight=.57, tall=1.75, race="caucasian", skin="old_caucasian_male", hair="short04", eyes="brownlight", seed=21),
    "man_4": dict(man=1, age=33, muscle=.62, weight=.50, tall=1.84, race="african", skin="young_african_male", hair=None, eyes="darkbrown", seed=5),
    "man_5": dict(man=1, age=36, muscle=.50, weight=.52, tall=1.74, race="mixed", skin="middleage_asian_male", hair="short01", eyes="brown", seed=12),
    "woman_1": dict(man=0, age=28, muscle=.50, weight=.45, tall=1.68, race="caucasian", skin="young_caucasian_female", hair="ponytail01", eyes="bluegreen", seed=4),
    "woman_2": dict(man=0, age=49, muscle=.47, weight=.60, tall=1.64, race="caucasian", skin="middleage_caucasian_female", hair="bob01", eyes="green", seed=15),
    "woman_3": dict(man=0, age=34, muscle=.52, weight=.52, tall=1.70, race="african", skin="young_african_female", hair="braid01", eyes="darkbrown", seed=9),
    "woman_4": dict(man=0, age=26, muscle=.48, weight=.43, tall=1.62, race="mixed", skin="young_asian_female", hair="long01", eyes="brown", seed=30),
}
RACES = {"caucasian": (1, 0, 0), "african": (0, 1, 0), "asian": (0, 0, 1), "mixed": (.4, .2, .4)}

# Which of the 163 bones each of ours stands for. A bone nobody names goes with its parent.
BONES = [("hips", None, "root"), ("trunk", "hips", "spine04"), ("chest", "trunk", "spine02"), ("neck", "chest", "neck01"), ("head", "neck", "neck03")]
for _tag, _s in (("left", ".L"), ("right", ".R")):
    BONES += [("collar_" + _tag, "chest", "clavicle" + _s), ("shoulder_" + _tag, "collar_" + _tag, "upperarm01" + _s), ("elbow_" + _tag, "shoulder_" + _tag, "lowerarm01" + _s),
              ("wrist_" + _tag, "elbow_" + _tag, "wrist" + _s), ("hip_" + _tag, "hips", "upperleg01" + _s), ("knee_" + _tag, "hip_" + _tag, "lowerleg01" + _s),
              ("ankle_" + _tag, "knee_" + _tag, "foot" + _s), ("toes_" + _tag, "ankle_" + _tag, "toe3-1" + _s)]


def read(folder, name):
    raw = gzip.decompress(open(os.path.join(folder, name), "rb").read())
    size = struct.unpack("<I", raw[4:8])[0]
    head = json.loads(raw[8:8 + size])
    return head["meta"], {a["name"]: np.frombuffer(raw, KINDS[a["type"]], a["length"], 8 + size + a["offset"]).copy() for a in head["arrays"]}


def quads(d):
    """The faces as rows of four corners: which vertex, and which place on the texture. Triangles repeat their last corner."""
    sizes = d["faceSizes"].astype(int) if "faceSizes" in d else np.full(len(d["faceVerts"]) // 4, 4)
    at = np.concatenate([[0], np.cumsum(sizes)[:-1]])
    corner = at[:, None] + np.minimum(np.arange(4)[None, :], sizes[:, None] - 1)
    return d["faceVerts"][corner].astype(int), d["faceUVs"][corner].astype(int)


def about(axis, angle):
    x, y, z = np.asarray(axis, float) / np.linalg.norm(axis)
    c, s = np.cos(angle), np.sin(angle)
    return np.array([[c + x * x * (1 - c), x * y * (1 - c) - z * s, x * z * (1 - c) + y * s], [y * x * (1 - c) + z * s, c + y * y * (1 - c), y * z * (1 - c) - x * s],
                     [z * x * (1 - c) - y * s, z * y * (1 - c) + x * s, c + z * z * (1 - c)]])


def from_to(a, b):
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    axis = np.cross(a, b)
    return np.eye(3) if np.linalg.norm(axis) < 1e-6 else about(axis, np.arccos(np.clip(a @ b, -1, 1)))


class Maker:
    """The base body with everything that can be done to it. Lengths are in decimetres and it looks along +Z until export."""

    def __init__(self, folder):
        self.folder = folder
        self.meta, self.base = read(folder, "base.pack")
        self.positions = self.base["positions"].reshape(-1, 3).astype(float)
        self.targets_meta, self.targets = read(folder, "targets.pack")
        self.bones = {b["name"]: b for b in self.meta["bones"]}
        self.order = [b["name"] for b in self.meta["bones"]]
        self.weights = np.zeros((len(self.positions), len(self.order)))
        rows = np.repeat(np.arange(len(self.positions)), np.diff(self.base["wOff"].astype(int)))
        np.add.at(self.weights, (rows, self.base["wBone"].astype(int)), self.base["wVal"])
        self.weights /= np.maximum(self.weights.sum(1, keepdims=True), 1e-9)

    # ---------- shape ----------
    def target(self, name):
        start, count, scale = self.targets_meta["targets"][name]
        part = slice(start, start + count)
        t = self.targets
        return np.cumsum(t["idx"][part].astype(int)), np.stack([np.cumsum((t[a + "hi"][part].astype(int) << 8) | t[a + "lo"][part]).astype("<u2").view("<i2") * scale for a in "xyz"], 1)

    def morph(self, shape, name, amount):
        if amount and name in self.targets_meta["targets"]:
            index, change = self.target(name)
            shape[index] += change * amount

    def shape(self, tall, **who):
        """The body of somebody this tall."""
        short, middle, long = (self.sculpt(tall=t, **who) for t in (0, .5, 1))
        height = lambda s: np.ptp(s[:SKIN, 1]) / 10
        other = long if tall > height(middle) else short
        return middle + (other - middle) * (tall - height(middle)) / (height(other) - height(middle))

    def sculpt(self, man, age, muscle, weight, tall, race, seed=0, **_):
        """Everybody is the same body, pushed about by a few hundred sculpted differences."""
        out = self.positions.copy()
        old = max(0.0, (age - 25) / 65.0)
        scale = lambda v, low, middle, high: {low: max(0, 1 - 2 * v), middle: 1 - abs(2 * v - 1), high: max(0, 2 * v - 1)}
        races = dict(zip(("caucasian", "african", "asian"), RACES[race]))
        for sex, a in (("male", man), ("female", 1 - man)):
            for years, b in (("young", 1 - old), ("old", old)):
                for people, c in races.items():
                    self.morph(out, f"macrodetails/{people}-{sex}-{years}", a * b * c)
                for m, d in scale(muscle, "minmuscle", "averagemuscle", "maxmuscle").items():
                    for w, e in scale(weight, "minweight", "averageweight", "maxweight").items():
                        self.morph(out, f"macrodetails/universal-{sex}-{years}-{m}-{w}", a * b * d * e)
                        self.morph(out, f"macrodetails/height/{sex}-{years}-{m}-{w}-maxheight", a * b * d * e * max(0, 2 * tall - 1))
                        self.morph(out, f"macrodetails/height/{sex}-{years}-{m}-{w}-minheight", a * b * d * e * max(0, 1 - 2 * tall))
        # A face of their own: a handful of small differences, and the two halves never quite match.
        dice = np.random.default_rng(seed)
        names = [n for n in self.targets_meta["targets"] if n.split("/")[0] in ("head", "nose", "mouth", "cheek", "chin", "forehead", "eyes", "ears", "eyebrows") and "trans" not in n and "scale-vert" not in n]
        for name in dice.choice(names, 34, replace=False):
            self.morph(out, name, dice.uniform(0.1, 0.45) * (0.5 if name.startswith(("eyes", "head")) else 1))
        return out

    def joints(self, shape):
        return {n: shape[v].mean(0) for n, v in self.meta["joints"].items()}

    # ---------- clothes ----------
    def fit(self, name, shape):
        """Puts a piece of clothing, hair or shoes on this body. Returns its vertices, and whose bones pull them."""
        meta, d = read(self.folder, f"proxies/{name}.pack")
        refs, weights = d["refs"].astype(int).reshape(-1, 3), d["weights"].reshape(-1, 3).astype(float)
        size = np.array([abs(shape[a][i] - shape[b][i]) / den for i, (a, b, den) in enumerate(meta["scale"])])
        at = (shape[refs] * weights[..., None]).sum(1) + d["offsets"].reshape(-1, 3) * size
        pull = np.maximum((self.weights[refs] * weights[..., None]).sum(1), 0)
        verts, places = quads(d)
        return dict(at=at, pull=pull / np.maximum(pull.sum(1, keepdims=True), 1e-9), verts=verts, places=places, uvs=d["uvs"].reshape(-1, 2).astype(float), hides=d["deleteVerts"].astype(int))

    # ---------- standing at ease ----------
    def relax(self, joints, stretch=None, curl=1.0):
        """How each bone turns, and where to, to let the arms hang from the pose the body was sculpted in.

        `stretch` can say how much longer and thicker a bone gets, for what isn't a person, and `curl` how far
        the fingers bend.
        """
        turn = {b: np.eye(3) for b in self.order}
        head = lambda b: joints[self.bones[b]["head"]]
        for side, x in ((".L", 1), (".R", -1)):
            turn["clavicle" + side] = about((0, 0, 1), -x * np.radians(4))
            turn["shoulder01" + side] = about((0, 0, 1), -x * np.radians(9))
            before = turn["shoulder01" + side] @ turn["clavicle" + side]
            upper = before @ (head("lowerarm01" + side) - head("upperarm01" + side))
            turn["upperarm01" + side] = about((0, 1, 0), x * np.radians(-10)) @ from_to(upper, np.array([x * 0.125, -1, -0.04]))
            before = turn["upperarm01" + side] @ before
            fore = before @ (head("wrist" + side) - head("lowerarm01" + side))
            turn["lowerarm01" + side] = from_to(fore, np.array([-x * 0.02, -1, 0.26]))
            before = turn["lowerarm01" + side] @ before
            # The back of the hand looks out to the side, and a little to the front.
            across = before @ (head("finger5-1" + side) - head("finger2-1" + side))
            along = before @ (head("finger3-1" + side) - head("wrist" + side))
            along /= np.linalg.norm(along)
            flat = across - along * (across @ along)
            wanted = np.array([-x * 0.35, 0, -1.0])
            wanted -= along * (wanted @ along)
            turn["wrist" + side] = from_to(along, np.array([-x * 0.06, -1, 0.10])) @ from_to(flat, wanted)
            before = turn["wrist" + side] @ before
            for finger in "2345":
                bend = np.cross(before @ (head(f"finger{finger}-2{side}") - head(f"finger{finger}-1{side}")), before @ (head("finger5-1" + side) - head("finger2-1" + side)))
                knuckle = np.cross(bend, before @ (head(f"finger{finger}-2{side}") - head(f"finger{finger}-1{side}")))
                for part, angle in (("1", 20), ("2", 34), ("3", 22)):
                    turn[f"finger{finger}-{part}{side}"] = about(knuckle * x, np.radians(angle + 3 * int(finger)) * curl)
            # Feet under the hips, toes a little out.
            thigh = head("foot" + side) - head("upperleg01" + side)
            turn["upperleg01" + side] = about((0, 1, 0), x * np.radians(3)) @ from_to(thigh, np.array([-x * 0.004, -1, thigh[2] / -thigh[1]]))
            turn["foot" + side] = np.linalg.inv(from_to(thigh, np.array([-x * 0.004, -1, thigh[2] / -thigh[1]])))
        # Each turn adds to those before it, down the arm.
        total, moved, shaped = {}, {}, {}
        for bone in self.order_down():
            parent = self.bones[bone]["parent"]
            if parent is None:
                total[bone], moved[bone] = turn[bone], head(bone)
            else:
                total[bone] = turn[bone] @ total[parent]
                moved[bone] = moved[parent] + shaped[parent] @ (head(bone) - head(parent))
            shaped[bone] = total[bone]
            if stretch and stretch(bone):
                longer, thicker = stretch(bone)
                along = joints[self.bones[bone]["tail"]] - head(bone)
                along /= max(np.linalg.norm(along), 1e-9)
                shaped[bone] = total[bone] @ (np.eye(3) * thicker + np.outer(along, along) * (longer - thicker))
        return shaped, moved, {b: head(b) for b in self.order}

    def order_down(self):
        done, left = [], list(self.order)
        while left:
            for b in list(left):
                if self.bones[b]["parent"] is None or self.bones[b]["parent"] in done:
                    done.append(b)
                    left.remove(b)
        return done

    def pose(self, at, pull, relaxed):
        total, moved, start = relaxed
        spin = np.stack([total[b] for b in self.order])
        shift = np.stack([moved[b] - total[b] @ start[b] for b in self.order])
        return np.einsum("vb,bij,vj->vi", pull, spin, at) + pull @ shift

    def fewer_bones(self, pull):
        """The weights for our 21 bones: every bone counts for the nearest of ours above it."""
        ours = {source: i for i, (_, _, source) in enumerate(BONES)}
        out = np.zeros((len(pull), len(BONES)))
        for i, bone in enumerate(self.order):
            b = bone
            while b not in ours:
                b = self.bones[b]["parent"] if self.bones[b]["parent"] else "root"
            out[:, ours[b]] += pull[:, i]
        return out


# ---------- getting dressed ----------
# What each piece is cut from, and whether it covers the legs.
CLOTHES = {"tee": ("outfit_male_casualsuit04", False), "tee_woman": ("outfit_female_casualsuit01", False), "long": ("outfit_male_casualsuit02", False),
           "jacket": ("outfit_male_casualsuit05", False), "jeans": ("outfit_male_casualsuit04", True), "jeans_woman": ("outfit_female_casualsuit01", True),
           "trainers": ("shoes_shoes02", None), "leather": ("shoes_shoes01", None)}


def pieces(verts, count):
    """Which vertices hang together."""
    parent = np.arange(count)
    def top(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a
    for q in verts:
        first = top(q[0])
        for v in q[1:]:
            parent[top(v)] = first
    return np.array([top(i) for i in range(count)])


def keep(part, faces):
    """Only these faces, and only the vertices they use."""
    verts, places = part["verts"][faces], part["places"][faces]
    used, again = np.unique(verts, return_inverse=True)
    more = {k: part[k][used] for k in ("outer", "beard") if k in part}
    return dict(part, at=part["at"][used], pull=part["pull"][used], verts=again.reshape(verts.shape), places=places, **more)


def triangles(verts, at):
    """Quads cut along their shorter diagonal. Gives corner numbers into the quad list."""
    q = np.arange(len(verts) * 4).reshape(-1, 4)
    p = at[verts]
    first = (np.linalg.norm(p[:, 0] - p[:, 2], axis=1) <= np.linalg.norm(p[:, 1] - p[:, 3], axis=1))[:, None]
    tris = np.where(np.repeat(first, 6, 1), q[:, [0, 1, 2, 0, 2, 3]], q[:, [1, 2, 3, 1, 3, 0]]).reshape(-1, 3)
    v = verts.ravel()[tris]
    return tris[(v[:, 0] != v[:, 1]) & (v[:, 1] != v[:, 2]) & (v[:, 2] != v[:, 0])]


def normals(at, tris):
    """Smooth ones. Vertices in the same place share theirs, so seams don't show."""
    _, same = np.unique(np.round(at, 3), axis=0, return_inverse=True)
    same = same.ravel()
    faces = np.cross(at[tris[:, 1]] - at[tris[:, 0]], at[tris[:, 2]] - at[tris[:, 0]])
    out = np.zeros((same.max() + 1, 3))
    for i in range(3):
        np.add.at(out, same[tris[:, i]], faces)
    return (out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-9))[same]


class Person:
    def __init__(self, maker, name, who):
        self.maker, self.name, self.who = maker, name, who
        shape = maker.shape(**who)
        self.shape = shape
        self.relaxed = maker.relax(maker.joints(shape))
        self.parts = {}
        woman = not who["man"]
        skin_verts, skin_places = quads(maker.base)
        body = dict(at=shape[:SKIN], pull=maker.weights[:SKIN], verts=skin_verts, places=skin_places, uvs=maker.base["uvs"].reshape(-1, 2).astype(float))
        tops = {"tee": "tee_woman" if woman else "tee", "long": "long", "jacket": "jacket"}
        clothes = {k: maker.fit(CLOTHES[c][0], shape) for k, c in dict(tops, jeans="jeans_woman" if woman else "jeans", trainers="trainers", leather="leather").items()}
        for k, d in clothes.items():
            legs = CLOTHES.get(tops.get(k, k), CLOTHES["jeans"])[1]
            if legs is None:
                self.add(k, d)
                continue
            piece = pieces(d["verts"], len(d["at"]))
            low = np.array([d["at"][piece == piece[q[0]], 1].min() for q in d["verts"]]) if len(np.unique(piece)) < 2 else self.lowest(d, piece)
            # What's worn under a jacket is a different colour. It is the piece that is neither the jacket nor its collar.
            by_size = np.argsort(-np.bincount(piece))
            d["outer"] = (piece != by_size[2]).astype(float) if k == "jacket" else np.ones(len(piece))
            self.add(k, keep(d, (low < shape[:SKIN, 1].min() + 3) == legs))
        # The skin that shows: always the head and hands, the arms below short sleeves, the legs below shorts.
        ours = maker.fewer_bones(body["pull"])
        whose = np.array([BONES[i][0].split("_")[0] for i in ours.argmax(1)])[body["verts"]]
        hidden = {k: np.isin(body["verts"], d["hides"]).all(1) for k, d in clothes.items() if k in tops}
        arm, leg = np.isin(whose, ("shoulder", "elbow")).all(1), np.isin(whose, ("hip", "knee", "ankle")).all(1)
        always = ~(hidden["tee"] & hidden["long"] & hidden["jacket"]) & ~arm & ~np.isin(whose, ("hip", "knee", "ankle", "toes", "hips", "trunk")).any(1)
        self.add("skin", keep(body, always))
        self.add("arms", keep(body, arm & ~hidden["tee"]))
        self.add("legs", keep(body, leg & (shape[body["verts"]][:, :, 1].max(1) < maker.joints(shape)["lowerleg01.L____head"][1] + 0.9)))
        self.add("eyes", maker.fit("eyes_low-poly", shape))
        self.add("brows", maker.fit("eyebrows_eyebrow0%02d" % (1 + who["seed"] % 12), shape))
        if who["hair"]:
            self.add("hair", maker.fit("hair_" + who["hair"], shape))
        self.finish()

    @staticmethod
    def lowest(d, piece):
        low = np.full(len(d["at"]), np.inf)
        np.minimum.at(low, piece, d["at"][:, 1])
        return low[piece[d["verts"][:, 0]]]

    def add(self, name, part):
        self.parts[name] = part

    def finish(self):
        """Stand at ease, on the ground, facing the way things face in the game, in metres."""
        moved = self.relaxed[1]
        for part in self.parts.values():
            part["at"] = self.maker.pose(part["at"], part["pull"], self.relaxed)
            part["pull"] = self.maker.fewer_bones(part["pull"])
        ground = min(self.parts[s]["at"][:, 1].min() for s in ("trainers", "leather"))
        turn = lambda p: (p - [0, ground, 0]) * [-0.1, 0.1, -0.1]
        for part in self.parts.values():
            part["at"] = turn(part["at"])
        self.joints = {name: turn(moved[source]) for name, _, source in BONES}
        self.tall = self.parts["skin"]["at"][:, 1].max()
        middle = (self.joints["hip_left"] + self.joints["hip_right"]) / 2
        self.joints["hips"] = middle * [0, 1, 1]
        face = {n: turn(self.maker.pose(self.shape[v].mean(0)[None], self.maker.weights[v].mean(0)[None], self.relaxed))[0] for n, v in self.maker.meta["joints"].items() if n.startswith(("oris", "special", "levator"))}
        self.marks = {"mouth": face["oris05____tail"], "chin": face["special04____head"], "nose": face["levator06.L____head"]}
        from people_extras import Wardrobe
        Wardrobe(self)
        for part in self.parts.values():
            tris = triangles(part["verts"], part["at"])
            part["normal"] = normals(part["at"], part["verts"].ravel()[tris])
            # A corner for every vertex and place on the texture that go together.
            both = np.stack([part["verts"].ravel(), part["places"].ravel()], 1)
            corners, again = np.unique(both, axis=0, return_inverse=True)
            part["corners"], part["tris"] = corners, again.ravel()[tris]


# What stands in the light of what, where it isn't everything.
NEAR = {"tee": ("skin", "jeans", "hair"), "long": ("skin", "jeans", "hair"), "jacket": ("skin", "jeans", "hair"), "vest": ("skin", "jeans", "hair"), "brows": ("skin",), "eyes": ("skin",), "hair": ("skin", "tee"),
        "cap": ("skin",), "beanie": ("skin",), "peaked": ("skin",), "helmet": ("skin",), "hood": ("skin",), "pack": ("jacket",), "legs": ("shorts", "trainers"), "socks": ("shorts", "trainers"),
        "shorts": ("tee", "legs"), "leather": ("skin", "jeans"), "ankles": ("jeans", "trainers")}


def shade(person):
    """How much sky each vertex sees, so armpits, collars and the backs of knees go dark by themselves."""
    import trimesh
    dice = np.random.default_rng(1)
    rays = dice.normal(size=(48, 3))
    rays /= np.linalg.norm(rays, axis=1, keepdims=True)
    for name, part in person.parts.items():
        about_it = [part] + [person.parts[k] for k in NEAR.get(name.split("_")[0], ("skin", "jeans", "trainers", "hair", "tee")) if k in person.parts and k != name]
        at = np.concatenate([p["at"] for p in about_it])
        start = np.cumsum([0] + [len(p["at"]) for p in about_it])
        tris = np.concatenate([p["verts"].ravel()[triangles(p["verts"], p["at"])] + s for p, s in zip(about_it, start)])
        scene = trimesh.Trimesh(at, tris, process=False).ray
        n, p = part["normal"], part["at"]
        seen = np.zeros(len(p))
        for ray in rays:
            ways = np.where((n @ ray)[:, None] < 0, -ray, ray)
            seen += ~scene.intersects_any(p + n * 0.004 + ways * 0.002, ways) * np.abs(n @ ray)
        part["ao"] = np.clip(seen / np.abs(n @ rays.T).sum(1), 0, 1) ** 0.8


def write(person, folder):
    blob, parts = bytearray(), {}
    def put(array, kind):
        array = np.ascontiguousarray(array, kind)
        blob.extend(b"\0" * (-len(blob) % 4))
        at = len(blob)
        blob.extend(array.tobytes())
        return [at, array.size]
    for name, part in person.parts.items():
        v, u = part["corners"].T
        order = np.argsort(-part["pull"], 1)[:, :4]
        pull = np.take_along_axis(part["pull"], order, 1)
        pull = np.round(pull / pull.sum(1, keepdims=True) * 64) / 64
        pull[:, 0] = 1 - pull[:, 1:].sum(1)  # they must add up, or the skin shifts
        uv = part["uvs"][u] * [1, -1] + [0, 1]
        at = part["at"]
        # Rounded to what can be seen, because round numbers pack smaller.
        fine = lambda v, to: np.round(v * to) / to
        color = np.stack([part["ao"][v], *(part[k][v] if k in part else np.full(len(v), d) for k, d in (("outer", 1.0), ("beard", 0.0))), np.clip(at[v][:, 2] + 0.5, 0, 1)], 1)
        parts[name] = {"at": put(fine(at[v], 8192), "<f4"), "normal": put(fine(part["normal"][v], 128), "<f4"), "uv": put(fine(uv, 4096), "<f4"), "rest": put(fine(at[v][:, :2] * [1, 1.8 / person.tall], 1024), "<f4"),
                       "color": put(fine(color, 64), "<f4"), "bones": put(order[v], "<i4"), "weights": put(pull[v], "<f4"), "tris": put(part["tris"][:, [0, 2, 1]], "<i4")}
    names = [b[0] for b in BONES]
    about_them = {"parts": parts, "bones": [[n, names.index(p) if p else -1, *map(float, person.joints[n])] for n, p, _ in BONES]}
    open(os.path.join(folder, person.name + ".bin"), "wb").write(blob)
    json.dump(about_them, open(os.path.join(folder, person.name + ".json"), "w"))
    print(person.name, "%.2f m," % (person.parts["hair" if "hair" in person.parts else "skin"]["at"][:, 1].max()), sum(len(p["corners"]) for p in person.parts.values()), "vertices,", round(len(blob) / 1e6, 1), "MB")


if __name__ == "__main__":
    maker = Maker(sys.argv[1])
    os.makedirs(sys.argv[2], exist_ok=True)
    for name in sys.argv[3:] or CAST:
        person = Person(maker, name, CAST[name])
        shade(person)
        write(person, sys.argv[2])
