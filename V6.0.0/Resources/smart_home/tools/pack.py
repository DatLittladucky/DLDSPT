"""Writes meshes and lists of numbers for tools/meshes.gd to read."""
import json, os
import numpy as np


class Pack:
    def __init__(self):
        self.blob, self.about = bytearray(), {}

    def put(self, array, kind="<f4", fine=None):
        """Where the array ends up: [byte, how many]. Rounded to what can be seen, because round numbers pack smaller."""
        array = np.asarray(array, float) if kind == "<f4" else np.asarray(array)
        assert np.isfinite(array).all(), "one bad number is enough to hang Godot"
        if fine:
            array = np.round(array * fine) / fine
        array = np.ascontiguousarray(array, kind)
        self.blob.extend(b"\0" * (-len(self.blob) % 4))
        at = len(self.blob)
        self.blob.extend(array.tobytes())
        return [at, int(array.size)]

    def mesh(self, name, *surfaces):
        """Each surface: at, normal, uv, colour (or just how much light gets there), triangles."""
        made = []
        for at, normal, uv, color, tris in surfaces:
            color = np.asarray(color, float)
            if color.ndim == 1:
                color = np.stack([color, np.ones(len(color)), np.ones(len(color)), np.ones(len(color))], 1)
            made.append({"at": self.put(at, fine=4096), "normal": self.put(normal, fine=256), "uv": self.put(uv, fine=4096), "color": self.put(np.clip(color, 0, 1), fine=64), "tris": self.put(tris, "<i4")})
        self.about.setdefault("meshes", {})[name] = made

    def write(self, path):
        open(path + ".bin", "wb").write(self.blob)
        json.dump(self.about, open(path + ".json", "w"))
        return len(self.blob)
