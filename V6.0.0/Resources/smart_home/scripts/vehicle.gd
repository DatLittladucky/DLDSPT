@tool
extends RefCounted
## A car or a van: one smooth shell lofted through cross sections, with arches cut for its wheels. +z is the front.

const Shapes := preload("res://scripts/shapes.gd")

## Cross sections, front to back: [z, floor, belt line, top, half the width, half the width of the top].
## "glass" is where the side windows run, "screens" the front and back windows, "pillars" the posts between windows.
const CAR := {
	"rows": [[2.24, 0.42, 0.62, 0.68, 0.6, 0.5], [2.2, 0.3, 0.74, 0.8, 0.76, 0.66], [2.05, 0.24, 0.84, 0.9, 0.85, 0.74], [1.7, 0.22, 0.91, 0.99, 0.895, 0.78], [1.3, 0.22, 0.95, 1.04, 0.905, 0.79],
		[1.0, 0.22, 0.97, 1.07, 0.91, 0.79], [0.62, 0.22, 0.98, 1.32, 0.91, 0.7], [0.24, 0.22, 0.99, 1.54, 0.91, 0.63], [-0.2, 0.22, 1.0, 1.61, 0.91, 0.63], [-0.8, 0.22, 1.01, 1.62, 0.91, 0.63],
		[-1.4, 0.22, 1.02, 1.59, 0.91, 0.62], [-1.8, 0.22, 1.03, 1.53, 0.9, 0.61], [-2.02, 0.24, 1.04, 1.32, 0.885, 0.63], [-2.16, 0.28, 1.04, 1.1, 0.86, 0.72], [-2.24, 0.36, 0.95, 1.0, 0.8, 0.7], [-2.28, 0.46, 0.8, 0.86, 0.7, 0.6]],
	"glass": Vector2(-1.85, 0.8), "screens": [Vector2(0.22, 0.96), Vector2(-2.12, -1.72)], "pillars": [-0.12, -1.08],
	"wheels": [1.38, -1.36], "radius": 0.345, "lamps": 0.74, "doors": [0.95, -0.12, -1.0],
}
const VAN := {
	"rows": [[2.45, 0.55, 0.8, 0.86, 0.7, 0.6], [2.38, 0.4, 0.95, 1.0, 0.86, 0.78], [2.1, 0.34, 1.12, 1.2, 0.95, 0.86], [1.7, 0.34, 1.22, 1.36, 0.98, 0.86], [1.4, 0.34, 1.24, 1.72, 0.98, 0.83], [1.1, 0.34, 1.25, 2.08, 0.98, 0.84],
		[0.75, 0.34, 1.26, 2.24, 0.98, 0.86], [0.2, 0.34, 1.26, 2.3, 0.99, 0.88], [-1.0, 0.34, 1.26, 2.3, 0.99, 0.88], [-2.15, 0.34, 1.26, 2.29, 0.99, 0.88], [-2.3, 0.42, 1.26, 2.18, 0.95, 0.84]],
	"glass": Vector2(0.42, 1.5), "screens": [Vector2(1.08, 1.68)], "pillars": [],
	"wheels": [1.65, -1.4], "radius": 0.38, "lamps": 0.95, "doors": [1.6, 0.35, -0.95],
}
const STEP := 0.05  # how far apart the cross sections are once they are smoothed


## Builds it onto `vehicle`, or onto a new node under `parent`, as a single mesh.
static func build(parent: Node3D, shape: Dictionary, color: Color, vehicle: Node3D = null) -> Node3D:
	var own := vehicle == null  # a node that was handed in gets welded by whoever it belongs to
	if own:
		vehicle = Node3D.new()
		parent.add_child(vehicle)
	var paint := Shapes.finish(color, Shapes.GLOSS)
	var trim := Shapes.finish(Color("1b1c1e"), Shapes.PAINT)
	var skin := shell(shape)
	Shapes.add(vehicle, Shapes.smooth(skin[0], skin[1]), Vector3.ZERO, paint)
	Shapes.add(vehicle, Shapes.smooth(skin[0], skin[2]), Vector3.ZERO, Shapes.finish(Color("12171b"), Shapes.GLOSS))
	var radius: float = shape.radius
	for z: float in shape.wheels:
		for side: float in [-1.0, 1.0]:
			var wide := _at(shape.rows, z)[4] as float
			_wheel(vehicle, Vector3(side * (wide - 0.09), radius, z), side, radius)
			for k in 13:  # the lip round the arch
				var turn := PI * (k + 0.5) / 13.0 - PI / 2
				var lip := Shapes.box(vehicle, Vector3(0.05, 0.06, (radius + 0.08) * PI / 12.5), Vector3(side * (_at(shape.rows, z + sin(turn) * radius)[4] - 0.012), radius + cos(turn) * (radius + 0.075), z + sin(turn) * (radius + 0.075)), trim, 0.015)
				lip.rotation.x = turn
	_details(vehicle, shape, paint, trim)
	if own:
		Shapes.weld(vehicle)
	return vehicle


## The cross section at any distance along, smoothed between the ones that were written down.
static func _at(rows: Array, z: float) -> Array:
	var last := rows.size() - 1
	var i := 0
	while i < last - 1 and z < rows[i + 1][0]:
		i += 1
	var along := clampf(inverse_lerp(rows[i][0], rows[i + 1][0], z), 0.0, 1.0)
	var here := [z]
	for k in range(1, 6):
		var between := cubic_interpolate(rows[i][k], rows[i + 1][k], rows[maxi(i - 1, 0)][k], rows[mini(i + 2, last)][k], along)
		here.append(clampf(between, minf(rows[i][k], rows[i + 1][k]), maxf(rows[i][k], rows[i + 1][k])))  # no overshoot
	return here


## The body's corners, with the triangles of them that are painted and the ones that are windows.
static func shell(shape: Dictionary) -> Array:
	var rows: Array = shape.rows
	var front: float = rows[0][0]
	var back: float = rows[-1][0]
	var count := ceili((front - back) / STEP)
	var points := PackedVector3Array()
	for n in count + 1:
		var cut := _at(rows, lerpf(front, back, float(n) / count))
		var arch := 0.0
		for z: float in shape.wheels:
			var reach: float = shape.radius + 0.07
			if absf(cut[0] - z) < reach:
				arch = maxf(arch, shape.radius + sqrt(reach * reach - (cut[0] - z) ** 2))
		var half := [Vector2(0, cut[1]), Vector2(cut[4] * 0.86, cut[1]), Vector2(cut[4] * 0.985, cut[1] + 0.1), Vector2(cut[4], lerpf(cut[1], cut[2], 0.6)), Vector2(cut[4] * 0.97, cut[2]),
			Vector2(cut[5], cut[3] - 0.055), Vector2(cut[5] * 0.85, cut[3] - 0.012), Vector2(0, cut[3])]
		for i in [1, 2, 3]:
			half[i].y = maxf(half[i].y, minf(arch, cut[2] - 0.03 - 0.01 * (3 - i)))
		for i in 14:  # round once: up the right side and down the left
			var corner: Vector2 = half[i] if i < 8 else half[14 - i] * Vector2(-1, 1)
			points.append(Vector3(corner.x, corner.y, cut[0]))
	var painted := PackedInt32Array()
	var glazed := PackedInt32Array()
	for n in count:
		var z := lerpf(front, back, (n + 0.5) / count)
		var post: bool = shape.pillars.any(func(p: float) -> bool: return absf(z - p) < 0.05)
		var screen: bool = shape.screens.any(func(s: Vector2) -> bool: return z > s.x and z < s.y)
		for i in 14:
			var a := n * 14 + i
			var b := n * 14 + (i + 1) % 14
			var side: bool = (i == 4 or i == 9) and z > shape.glass.x and z < shape.glass.y and not post
			var above := i in [5, 6, 7, 8] and screen
			(glazed if side or above else painted).append_array([a, b, a + 14, b, b + 14, a + 14])
	for end in 2:
		var first := 0 if end == 0 else count * 14
		for i in range(1, 13):
			painted.append_array([first, first + i + 1, first + i] if end == 0 else [first, first + i, first + i + 1])
	return [points, painted, glazed]


static func _wheel(wheel: Node3D, at: Vector3, side: float, radius: float) -> void:
	var rubber := Shapes.finish(Color("0d0d0e"), Shapes.CLOTH)
	var steel := Shapes.finish(Color("a9adb0"), Shapes.METAL)
	var dark := Shapes.finish(Color("34363a"), Shapes.METAL)
	var flat := func(mesh_radius: float, deep: float, out: float, look: Material) -> void:
		Shapes.tube(wheel, mesh_radius, deep, at + Vector3(side * out, 0, 0), look).rotation.z = PI / 2
	var ring := func(inner: float, outer: float, out: float, fat: float, look: Material) -> void:
		var torus := TorusMesh.new()
		torus.inner_radius = inner
		torus.outer_radius = outer
		torus.rings = 40
		torus.ring_segments = 16
		var part := Shapes.add(wheel, torus, at + Vector3(side * out, 0, 0), look)
		part.rotation.z = PI / 2
		part.scale.y = fat
	ring.call(radius * 0.58, radius, 0.0, 1.5, rubber)
	flat.call(radius * 0.86, 0.16, -0.01, rubber)
	flat.call(radius * 0.62, 0.04, 0.07, dark)  # the drum behind the spokes
	ring.call(radius * 0.54, radius * 0.63, 0.1, 1.0, steel)  # the lip of the rim
	for k in 10:  # five pairs of spokes
		var turn := TAU * (k / 2) / 5.0 + (0.16 if k % 2 else -0.16)
		var spoke := Shapes.box(wheel, Vector3(0.025, radius * 0.5, 0.032), at + Vector3(side * 0.105, cos(turn) * radius * 0.32, sin(turn) * radius * 0.32), steel, 0.01)
		spoke.rotation.x = turn
	flat.call(radius * 0.17, 0.05, 0.11, steel)
	for k in 5:
		var turn := TAU * (k + 0.5) / 5.0
		Shapes.ball(wheel, 0.012, at + Vector3(side * 0.14, cos(turn) * radius * 0.11, sin(turn) * radius * 0.11), dark)


static func _details(vehicle: Node3D, shape: Dictionary, paint: Material, trim: Material) -> void:
	var rows: Array = shape.rows
	var front: float = rows[0][0]
	var back: float = rows[-1][0]
	var glass := Shapes.finish(Color("9fa5a6"), Shapes.GLOSS)
	var put := func(size: Vector3, at: Vector3, look: Material, soft: float) -> MeshInstance3D:
		return Shapes.box(vehicle, size, at, look, soft)
	# What you would see up into if there were nothing there.
	put.call(Vector3(rows[4][4] * 1.3, 0.42, (front - back) * 0.8), Vector3(0, 0.5, (front + back) / 2), Shapes.finish(Color("08080a"), Shapes.CLOTH), 0.05)
	var doors: Array = shape.doors
	for x: float in [-1.0, 1.0]:
		var mirror_z: float = doors[0] - 0.12
		var cut := _at(rows, mirror_z)
		put.call(Vector3(0.14, 0.025, 0.04), Vector3(x * (cut[4] + 0.05), cut[2] + 0.06, mirror_z), trim, 0.01)
		put.call(Vector3(0.1, 0.17, 0.11), Vector3(x * (cut[4] + 0.15), cut[2] + 0.1, mirror_z), paint, 0.04)
		put.call(Vector3(0.08, 0.13, 0.01), Vector3(x * (cut[4] + 0.15), cut[2] + 0.1, mirror_z - 0.06), glass, 0.004)
		for z: float in doors:
			var here := _at(rows, z)
			put.call(Vector3(0.006, here[2] - here[1] - 0.14, 0.012), Vector3(x * (here[4] - 0.004), (here[1] + here[2]) / 2 + 0.03, z), trim, 0.0)
		for z: float in doors.slice(1):
			var here := _at(rows, z + 0.16)
			put.call(Vector3(0.03, 0.03, 0.14), Vector3(x * here[4], here[2] - 0.11, z + 0.16), trim, 0.01)
		var wheels: Array = shape.wheels
		var sill: float = wheels[0] - wheels[1] - 2.0 * (shape.radius + 0.1)
		put.call(Vector3(0.06, 0.1, sill), Vector3(x * (_at(rows, 0.0)[4] - 0.03), rows[4][1] + 0.05, (wheels[0] + wheels[1]) / 2.0), trim, 0.02)
		var nose := _at(rows, front - 0.12)
		var tail := _at(rows, back + 0.05)
		var lamp: float = shape.lamps
		put.call(Vector3(0.34, 0.15, 0.1), Vector3(x * nose[4] * 0.66, lamp, front - 0.08), trim, 0.04)
		var lens := Shapes.ball(vehicle, 0.07, Vector3(x * nose[4] * 0.63, lamp, front - 0.035), glass)
		lens.scale = Vector3(1.6, 0.8, 0.6)
		put.call(Vector3(0.07, 0.1, 0.08), Vector3(x * nose[4] * 0.86, lamp, front - 0.09), Shapes.finish(Color("c9791c"), Shapes.GLOSS), 0.025)
		put.call(Vector3(0.13, 0.28, 0.07), Vector3(x * tail[4] * 0.84, lamp + 0.15, back + 0.005), Shapes.finish(Color("8d1c1a"), Shapes.GLOSS), 0.03)
		var wiper: MeshInstance3D = put.call(Vector3(0.5, 0.015, 0.02), Vector3(x * 0.3, _at(rows, shape.screens[0].y - 0.04)[3] + 0.012, shape.screens[0].y - 0.04), trim, 0.0)
		wiper.rotation.z = x * 0.08
	var mouth := _at(rows, front - 0.05)
	put.call(Vector3(mouth[4] * 1.1, 0.14, 0.05), Vector3(0, shape.lamps - 0.12, front - 0.01), trim, 0.02)
	for k in 3:
		put.call(Vector3(mouth[4], 0.012, 0.02), Vector3(0, shape.lamps - 0.16 + k * 0.04, front + 0.015), Shapes.finish(Color("6f7376"), Shapes.METAL), 0.004)
	var low: float = rows[2][1] + 0.16
	put.call(Vector3(_at(rows, front - 0.15)[4] * 1.9, 0.2, 0.24), Vector3(0, low, front - 0.11), trim, 0.09)  # bumpers
	put.call(Vector3(_at(rows, back + 0.1)[4] * 1.9, 0.2, 0.22), Vector3(0, low + 0.04, back + 0.08), trim, 0.08)
	put.call(Vector3(0.42, 0.11, 0.015), Vector3(0, low + 0.01, front + 0.018), Shapes.finish(Color("d9dad4"), Shapes.GLOSS), 0.004)
	put.call(Vector3(0.46, 0.12, 0.015), Vector3(0, shape.lamps - 0.05, back - 0.012), Shapes.finish(Color("e2b81c"), Shapes.GLOSS), 0.004)
	Shapes.tube(vehicle, 0.04, 0.18, Vector3(-0.55, low - 0.12, back + 0.08), Shapes.finish(Color("55585c"), Shapes.METAL)).rotation.x = PI / 2
