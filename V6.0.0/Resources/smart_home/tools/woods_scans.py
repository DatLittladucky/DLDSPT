"""Slims down photo scans of rocks, logs, stumps and branches, which have far more triangles than anybody can see.

    python3 woods_scans.py <folder with the scans, see CREDITS.md> <file to write, without its ending>

This one needs Blender's Python module: pip install bpy
"""
import glob, os, sys
import bpy
import numpy as np
from pack import Pack

# What to call it: which scan, which part of it, how many triangles to leave, and which picture it uses.
SCANS = {
    **{f"rock_{i}": ("rock_moss_set_01", f"rock0{i}", 420, "rock") for i in range(1, 7)},
    **{f"stone_{i}": ("rock_moss_set_02", f"rock{n}", 300, "stone") for i, n in enumerate(("08", "09", "12", "13"), 1)},
    "stump_1": ("tree_stump_01", "", 900, "stump_1"), "stump_2": ("tree_stump_02", "", 900, "stump_2"),
    "log_1": ("dead_tree_trunk", "", 420, "log_1"), "log_2": ("dead_tree_trunk_02", "", 1000, "log_2"),
    **{f"branch_{i}": ("dry_branches_medium_01", f"_{n}", 240, "branch") for i, n in enumerate("abc", 1)},
    "hearth": ("stone_fire_pit", "", 1000, "hearth"),
}


def load(folder, scan):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=glob.glob(os.path.join(folder, "*", scan, "1k", scan + "_1k.gltf"))[0])
    return [o for o in bpy.data.objects if o.type == "MESH"]


def slim(thing, wanted):
    """The mesh with fewer triangles: positions with Y up, smooth normals, places on the picture, triangles."""
    bpy.context.view_layer.objects.active = thing
    thing.select_set(True)
    have = sum(len(p.vertices) - 2 for p in thing.data.polygons)
    if have > wanted:
        less = thing.modifiers.new("less", "DECIMATE")
        less.ratio = wanted / have
        less.use_collapse_triangulate = True
    mesh = thing.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    mesh.calc_loop_triangles()
    turned = np.array(thing.matrix_world)
    at = np.array([v.co for v in mesh.vertices]) @ turned[:3, :3].T + turned[:3, 3]
    corners = np.array([t.loops for t in mesh.loop_triangles])
    loops = np.array([l.vertex_index for l in mesh.loops])
    uvs = np.array([l.uv for l in mesh.uv_layers.active.data])
    tris = loops[corners]
    faces = np.cross(at[tris[:, 1]] - at[tris[:, 0]], at[tris[:, 2]] - at[tris[:, 0]])
    normal = np.zeros_like(at)
    for i in range(3):
        np.add.at(normal, tris[:, i], faces)
    normal /= np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1e-12)
    both, again = np.unique(np.concatenate([loops[:, None], np.round(uvs * 8192)], 1), axis=0, return_inverse=True)
    v = both[:, 0].astype(int)
    up = lambda p: p[:, [0, 2, 1]] * [1, 1, -1]
    return up(at[v]), up(normal[v]), both[:, 1:] / 8192 * [1, -1] + [0, 1], again.ravel()[corners][:, [0, 2, 1]]


if __name__ == "__main__":
    pack, before = Pack(), None
    for name, (scan, part, wanted, picture) in SCANS.items():
        if scan != before:
            things, before = load(sys.argv[1], scan), scan
        thing = next(t for t in things if t.name.endswith(part))
        at, normal, uv, tris = slim(thing, wanted)
        low, high = at.min(0), at.max(0)
        at = at - [(low[0] + high[0]) / 2, low[1], (low[2] + high[2]) / 2]
        # Dark where it meets the ground.
        light = np.clip(0.4 + (at[:, 1] - at[:, 1].min()) / max(0.12, np.ptp(at[:, 1]) * 0.3), 0.4, 1)
        pack.mesh(name, (at, normal, uv, light, tris))
        pack.about.setdefault("pictures", {})[name] = picture
        print(name, len(tris), "triangles", np.round(high - low, 2))
    print(pack.write(sys.argv[2]) // 1024, "KB")
