"""Makes what walks in the woods at night, out of the same body as the people:

    python3 creature.py <folder of the ara3d-data package>/assets <folder to write to>

Then build_people.gd turns it into assets/people/creature.scn.
"""
import os, sys
import numpy as np
from people import BONES, SKIN, Maker, normals, quads, shade, triangles, write

# How much longer and thicker each bone gets.
BONE = {"upperarm": (1.62, .66), "lowerarm": (2.0, .60), "wrist": (1.05, .85), "metacarpal": (1.45, .82), "finger": (1.6, .72), "upperleg": (1.14, .60), "lowerleg": (1.26, .62), "foot": (1.3, .82), "toe": (1.6, .8),
        "neck": (1.7, .66), "head": (1.0, .92), "jaw": (1.12, .95), "spine": (1.0, .82), "clavicle": (.94, .8), "shoulder": (1.0, .8), "pelvis": (1.0, .72)}


def stretch(bone):
    if bone.startswith("finger") and bone.split(".")[0].endswith("-3"):
        return 2.2, .5  # claws
    return next((how for name, how in BONE.items() if bone.startswith(name)), None)


class Creature:
    def __init__(self, maker):
        self.name = "creature"
        shape = maker.shape(tall=1.92, man=1, age=74, muscle=.30, weight=0.0, race="caucasian", seed=6)
        both = lambda name, amount: [maker.morph(shape, name.replace("?", s), amount) for s in "lr"]
        for name in ("upperarm-fat-decr", "lowerarm-fat-decr", "upperleg-fat-decr", "lowerleg-fat-decr", "upperarm-muscle-decr", "lowerarm-muscle-decr", "upperleg-muscle-decr", "lowerleg-muscle-decr", "upperarm-shoulder-muscle-decr"):
            both("armslegs/?-" + name, .8)
        both("armslegs/?-hand-fingers-diameter-decr", 1)
        both("armslegs/?-hand-fingers-length-incr", 1)
        both("armslegs/?-hand-fingers-distance-incr", .5)
        for name in ("cheek-volume-decr", "cheek-inner-decr", "cheek-bones-incr"):
            both("cheek/?-" + name, 1)
        both("eyes/?-eye-scale-incr", .7)
        both("eyes/?-eye-bag-incr", .8)
        both("eyes/?-eye-push1-in", 1)
        both("ears/?-ear-scale-decr", 1)
        both("ears/?-ear-shape-pointed", 1)
        for name, amount in (("torso/torso-muscle-pectoral-decr", 1), ("torso/torso-muscle-dorsi-decr", 1), ("torso/torso-scale-horiz-decr", .5), ("stomach/stomach-pregnant-decr", 1), ("stomach/stomach-tone-incr", 1), ("hip/hip-scale-horiz-decr", 1), ("hip/hip-scale-depth-decr", 1),
                             ("neck/neck-scale-horiz-decr", 1), ("neck/neck-scale-depth-decr", 1), ("head/head-fat-decr", 1), ("head/head-scale-vert-incr", .8), ("head/head-scale-horiz-decr", .7), ("forehead/forehead-temple-decr", 1),
                             ("nose/nose-scale-depth-decr", 1), ("nose/nose-volume-decr", 1), ("nose/nose-trans-backward", .5), ("mouth/mouth-scale-horiz-incr", 1), ("mouth/mouth-upperlip-volume-decr", 1), ("mouth/mouth-lowerlip-volume-decr", 1),
                             ("chin/chin-jaw-drop-incr", 1), ("chin/chin-width-decr", 1), ("expression/units/caucasian/mouth-open", .55), ("expression/units/caucasian/mouth-retraction", .5)):
            maker.morph(shape, name, amount)
        relaxed = maker.relax(maker.joints(shape), stretch, .45)
        verts, places = quads(maker.base)
        self.parts = {"skin": dict(at=shape[:SKIN], pull=maker.weights[:SKIN], verts=verts, places=places, uvs=maker.base["uvs"].reshape(-1, 2).astype(float)),
                      "eyes": maker.fit("eyes_low-poly", shape), "teeth": maker.fit("teeth_teeth_shape03", shape)}
        for part in self.parts.values():
            part["at"] = maker.pose(part["at"], part["pull"], relaxed)
            part["pull"] = maker.fewer_bones(part["pull"])
        ground = self.parts["skin"]["at"][:, 1].min()
        turn = lambda p: (p - [0, ground, 0]) * [-0.1, 0.1, -0.1]
        for part in self.parts.values():
            part["at"] = turn(part["at"])
            tris = triangles(part["verts"], part["at"])
            part["normal"] = normals(part["at"], part["verts"].ravel()[tris])
            corners, again = np.unique(np.stack([part["verts"].ravel(), part["places"].ravel()], 1), axis=0, return_inverse=True)
            part["corners"], part["tris"] = corners, again.ravel()[tris]
        self.joints = {name: turn(relaxed[1][source]) for name, _, source in BONES}
        self.joints["hips"] = (self.joints["hip_left"] + self.joints["hip_right"]) / 2 * [0, 1, 1]
        self.tall = self.parts["skin"]["at"][:, 1].max()


if __name__ == "__main__":
    os.makedirs(sys.argv[2], exist_ok=True)
    it = Creature(Maker(sys.argv[1]))
    shade(it)
    write(it, sys.argv[2])
    print({n: np.round(j, 2).tolist() for n, j in it.joints.items() if not n.endswith("right")})
