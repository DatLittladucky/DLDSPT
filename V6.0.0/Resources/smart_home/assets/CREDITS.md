# Where the models and pictures come from

Everything in this folder is free of copyright ([CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/)): you can use it for anything and don't have to credit anybody. We do anyway.

| What | Made from | By |
| --- | --- | --- |
| `people/` | The MakeHuman base body, its shapes, clothes, hair and skins, in the packing of the npm package [`ara3d-data` 1.4.0](https://www.npmjs.com/package/ara3d-data) | [MakeHuman](http://www.makehumancommunity.org): Data Collection AB, Joel Palmius, Jonas Hauquier and others |
| `woods/`: barks | [Tree Bark 03](https://polyhaven.com/a/tree_bark_03), [Bark Brown 02](https://polyhaven.com/a/bark_brown_02), [Chinese Hackberry Bark](https://polyhaven.com/a/chinese_hackberry_bark) | Rob Tuytel, Charlotte Baglioni ([Poly Haven](https://polyhaven.com)) |
| `woods/`: the ground | [Dry Decay Leaves](https://polyhaven.com/a/dry_decay_leaves), [Winter Leaves](https://polyhaven.com/a/winter_leaves), [Mud Forest](https://polyhaven.com/a/mud_forest), [Forest Ground 01](https://polyhaven.com/a/forrest_ground_01), [Dry River Pebbles](https://polyhaven.com/a/dry_river_pebbles) | Amal Kumar, Dimitrios Savva, eye-candy.xyz, Rob Tuytel (Poly Haven) |
| `woods/`: rocks, stumps, logs, fallen branches, the ring of stones | [Rock Moss Set 01](https://polyhaven.com/a/rock_moss_set_01) and [02](https://polyhaven.com/a/rock_moss_set_02), [Tree Stump 01](https://polyhaven.com/a/tree_stump_01) and [02](https://polyhaven.com/a/tree_stump_02), [Dead Tree Trunk](https://polyhaven.com/a/dead_tree_trunk) and [02](https://polyhaven.com/a/dead_tree_trunk_02), [Dry Branches Medium 01](https://polyhaven.com/a/dry_branches_medium_01), [Stone Fire Pit](https://polyhaven.com/a/stone_fire_pit) | Kless Gyzen, Rob Tuytel, Jenelle van Heerden, Rico Cilliers, Sebastian Platen (Poly Haven) |
| `woods/`: planks | [Rough Wood](https://polyhaven.com/a/rough_wood) | Rob Tuytel (Poly Haven) |
| `woods/`: fallen leaves, the last leaves on the beeches, ivy | [LeafSet011](https://ambientcg.com/a/LeafSet011), [012](https://ambientcg.com/a/LeafSet012), [015](https://ambientcg.com/a/LeafSet015), [017](https://ambientcg.com/a/LeafSet017) | [ambientCG](https://ambientcg.com) |

The hats, hoods, helmets, hi-vis vests, backpacks and beards are our own, and so is the way everybody moves. In the woods the land itself, the trees and their twigs, the holly, bracken, ferns and grass, the bridge, the tower, the sign and the tent are ours too.

## Making them again

The programs in `tools/` make these files. The game itself needs none of this.

The people need `numpy`, `trimesh`, `embreex` and `pillow`:

```bash
python3 tools/people.py <ara3d-data>/assets /tmp/people
python3 tools/creature.py <ara3d-data>/assets /tmp/people
python3 tools/people_paint.py <ara3d-data>/assets assets/people
godot --headless --path . -s res://tools/build_people.gd -- /tmp/people
```

The woods need `numpy`, `scipy`, `pillow` and `bpy` as well, and a copy of the scans above. Ours came from the mirrors at [github.com/zuujis-cc0](https://github.com/zuujis-cc0), all cloned into one folder. The places in `scripts/forest.gd` (the trail, the creek, the cameras, the tower and so on) decide where the hills go and what grows where, so make the woods again after changing one:

```bash
python3 tools/woods_paint.py <scans> assets/woods
python3 tools/woods_scans.py <scans> /tmp/scans
python3 tools/woods.py /tmp/scans /tmp/woods
godot --path . -s res://tools/build_woods.gd -- /tmp/scans /tmp/woods
godot --path . -s res://tools/photograph_trees.gd -- /tmp/scans /tmp/woods
python3 tools/garden.py /tmp/woods /tmp/garden
godot --headless --path . -s res://tools/build_garden.gd -- /tmp/garden
```

The last two of those grow the trees around the house. The two before them need a window, because without one Godot forgets where all the plants stand. Use Godot 4.5 for everything that ends in `.gd`, or people with 4.5 can't open the result.
