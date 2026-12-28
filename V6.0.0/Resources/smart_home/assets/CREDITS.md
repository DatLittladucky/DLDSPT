# Where the models and pictures come from

Everything in this folder is free of copyright ([CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/)): you can use it for anything and don't have to credit anybody. We do anyway.

| What | Made from | By |
| --- | --- | --- |
| `people/` | The MakeHuman base body, its shapes, clothes, hair and skins, in the packing of the npm package [`ara3d-data` 1.4.0](https://www.npmjs.com/package/ara3d-data) | [MakeHuman](http://www.makehumancommunity.org): Data Collection AB, Joel Palmius, Jonas Hauquier and others |

The hats, hoods, helmets, hi-vis vests, backpacks and beards are our own, and so is the way everybody moves. The programs in `tools/` make these files again:

```bash
python3 tools/people.py <ara3d-data>/assets /tmp/people
python3 tools/people_paint.py <ara3d-data>/assets assets/people
godot --headless --path . -s res://tools/build_people.gd -- /tmp/people
```

They need `numpy`, `trimesh`, `embreex` and `pillow`. The game itself needs none of this.
