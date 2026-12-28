"""Trees for a garden: the same kinds as in the woods, but younger, and pruned so that nothing hangs into the windows.

  python tools/garden.py <what woods.py wrote> <where to put it>
"""
import json, sys
import numpy as np
from pack import Pack
from trees import KINDS, Tree

SIZES = {
    "oak": dict(height=(5.2, 6.2), radius=(0.13, 0.17), per=(5.0, 4.2), first=(0.34, 0.14), lean=(56, 50), share=(0.56, 0.46), wander=(0.08, 0.24, 0.3), least=0.2, spray=(0.45, 0.8), sprays=5.0, tile=0.7),
    "birch": dict(height=(6.0, 7.2), radius=(0.06, 0.085), per=(5.2, 4.2), first=(0.28, 0.12), lean=(46, 42), share=(0.3, 0.5), least=0.18, spray=(0.42, 0.7), sprays=5.0, tile=0.5),
}
SEEDS = {"oak": 501, "birch": 540}
COUNT = 3
CLUMPS = 13  # of leaves, in summer


def crown(tree, seed):
    """Where the leaves go: what is closest together of the twigs makes one clump. Each is a middle and half a size."""
    tips = np.array([on + along / np.linalg.norm(along) * size * 0.6 for on, along, size, _ in tree.sprays])
    middles = tips[np.random.default_rng(seed).choice(len(tips), CLUMPS, replace=False)]
    for _ in range(25):
        nearest = np.linalg.norm(tips[:, None] - middles[None], axis=2).argmin(1)
        middles = np.array([tips[nearest == i].mean(0) if (nearest == i).any() else middles[i] for i in range(CLUMPS)])
    return [[*middles[i], *np.maximum(tips[nearest == i].std(0) * 1.5, 0.25)] for i in range(CLUMPS) if (nearest == i).any()]


def main(woods, to):
    pack = Pack()
    looks, crowns, sizes = {}, {}, {}
    for kind, changes in SIZES.items():
        for i in range(1, COUNT + 1):
            tree, name = Tree(kind, SEEDS[kind] + i, **changes), f"{kind}_{i}"
            looks[name] = [f"bark_{KINDS[kind]['bark']}", "twigs_birch" if kind == "birch" else "twigs"]
            pack.mesh(name, tree.wood((10, 5, 3), 3), tree.twigs())
            pack.mesh(name + "_mid", tree.wood((6, 4, 3), 2, 2), tree.twigs(0.4, 1.45))
            looks[name + "_mid"] = looks[name]
            crowns[name] = crown(tree, i)
            points = np.concatenate([p for _, p, _ in tree.limbs] + [np.array([s[0] for s in tree.sprays])])
            sizes[name] = float(points[:, 1].max())
            low = points[(points[:, 1] < 3.0)]
            print(name, "%.1f m tall, %.1f m wide, below 3 m it reaches %.1f m; %d + %d triangles, %d twigs" % (sizes[name], np.abs(points[:, [0, 2]]).max() * 2,
                  np.linalg.norm(low[:, [0, 2]], axis=1).max(), *[p["tris"][1] // 3 for p in pack.about["meshes"][name]], len(tree.sprays)))
    # The pictures of the trees in the woods will do for trees far away: which one it is, how wide and how tall.
    pictures = {name: [i, *size] for i, (name, size) in enumerate(json.load(open(woods + ".json"))["trees"].items())}
    pack.about.update(materials=looks, crowns=crowns, tall=sizes, pictures=pictures)
    print(pack.write(to) // 1024, "KB")


if __name__ == "__main__":
    main(*sys.argv[1:3])
