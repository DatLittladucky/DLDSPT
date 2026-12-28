@tool
extends "res://scripts/furniture.gd"
## Whatever stands outside. It works the same as furniture, but some of it lights up in the evening.

const LEAVES := Color("4d6431")
const WARM := Color("ffcf8f")
const CONCRETE := Color("a19b90")

var _lamp: Light3D
var _glow: StandardMaterial3D
## Who is still up late.
var _night_owl := false
## Everything that shares the glow.
var _lit: Array[MeshInstance3D] = []
static var _grown := {}  # the leaves of plants that look the same: [kind, size, variant, colour] -> mesh


static func forget_plants() -> void:
	_grown.clear()


func _enter_tree() -> void:
	super()
	add_to_group("dusk")


func _ready() -> void:
	super()
	# Nobody would miss the shadows of things this far off, and they are a lot of work.
	if Vector2(position.x - 7.0, position.z - 6.0).length() > 16.0:
		for part: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## How dark it is, from 0 to 1. Late at night most people are asleep, but the street lamps stay on.
func dusk(dark: float, late: bool) -> void:
	if _lamp:
		_lamp.visible = dark > 0.35
		_lamp.light_energy = 2.6 * dark
		_glow.emission_energy_multiplier = 3.0 * smoothstep(0.35, 0.6, dark)
	elif _glow:
		_glow.emission_energy_multiplier = 0.0 if late and not _night_owl else 0.75 * dark


func _glowing(color: Color) -> StandardMaterial3D:
	_glow = Shapes.paint(color.darkened(0.75), 0.001)
	_glow.emission = color
	return _glow


# ---------- plants ----------
## Growing leaves takes a while, so plants that look the same share them.
func _leaves(clumps: Array, tint: Color, card: float, variant: Variant) -> void:
	var known := [kind, size, variant, tint]
	if _grown.has(known):
		Shapes.add(self, _grown[known], Vector3.ZERO, Shapes.leaf_look())
	else:
		_grown[known] = Shapes.leaves(self, clumps, tint, card, _dice).mesh


## A limb from one place to another, getting thinner on the way.
func _limb(from: Vector3, to: Vector3, thick: float, thin: float, bend := Vector3.ZERO) -> void:
	var rings := []
	for i in 5:
		var far := i / 4.0
		var at := from.lerp(to, far) + bend * sin(far * PI)
		var wide := lerpf(thick, thin, far)
		rings.append([at.y, wide, wide, at.x, at.z])
	Shapes.loft(self, rings, Vector3.ZERO, Shapes.finish(Color("5b4c3d"), Shapes.BARK), 9, 2)


## A live oak: short, far wider than it is tall, and hung with Spanish moss.
func _build_oak() -> void:
	size = Vector3(0.6, 3.0, 0.6)
	var variant := absi(hash(String(name))) % 3
	_dice.seed = variant * 77 + 5
	var clumps := _grow(Vector3.ZERO, 5.2, 2.6, 80, 0.75)
	_leaves(clumps, _main(LEAVES), 0.5, variant)
	_moss(clumps, 55)


## A sabal palm, the state tree.
func _build_palm() -> void:
	size = Vector3(0.4, 3.0, 0.4)
	var tall := _dice.randf_range(3.8, 5.6)
	var lean := Vector3(_dice.randf_range(-0.25, 0.25), 0, _dice.randf_range(-0.25, 0.25))
	var rings := [[-0.1, 0.24, 0.24]]
	for i in int(tall / 0.22):
		var far := i * 0.22 / tall
		var wide := 0.17 if i % 2 == 0 else 0.145
		rings.append([i * 0.22 + 0.1, wide, wide, lean.x * far * far, lean.z * far * far])
	rings.append([tall + 0.15, 0.22, 0.22, lean.x, lean.z])
	Shapes.loft(self, rings, Vector3.ZERO, Shapes.finish(Color("6e6252"), Shapes.BARK), 9, 1)
	var top := lean + Vector3(0, tall + 0.1, 0)
	_fronds(top, 24, -0.35, 1.3, 0.55, 1.0, Color("4f6b33"))
	_fronds(top - Vector3(0, 0.25, 0), 7, -1.2, -0.7, 0.4, 0.8, Color("8a7248"))  # dead ones


## Saw palmetto, which comes up wherever it likes.
func _build_palmetto() -> void:
	in_the_way = false
	size = Vector3(1.0, 0.8, 1.0)
	_fronds(Vector3(0, 0.05, 0), 11, 0.35, 1.25, 0.35, 0.55, Color("5a7440"))


## Fan leaves on stalks, all round one point. `low` and `high` are how steeply the stalks rise, in radians.
func _fronds(from: Vector3, count: int, low: float, high: float, stalk: float, blade: float, tint: Color) -> void:
	var points := PackedVector3Array()
	var triangles := PackedInt32Array()
	for i in count:
		var turn := TAU * i / count + _dice.randf_range(-0.2, 0.2)
		var rise := _dice.randf_range(low, high)
		var way := Vector3(cos(turn) * cos(rise), sin(rise), sin(turn) * cos(rise))
		var side := way.cross(Vector3.UP).normalized()
		var end := from + way * stalk * _dice.randf_range(0.8, 1.2)
		_leaf_of(points, triangles, from - side * 0.02, end, from + side * 0.02)
		for k in 15:
			var a := lerpf(-1.25, 1.25, k / 14.0)
			var out := way * cos(a) + side * sin(a)
			var long := blade * (1.0 - 0.2 * absf(a)) * _dice.randf_range(0.85, 1.15)
			var across := out.cross(side.cross(way)).normalized() * long * 0.055
			var middle := end + out * long * 0.55
			var tip := end + out * long + Vector3(0, -long * _dice.randf_range(0.2, 0.55), 0)
			_leaf_of(points, triangles, end, middle - across, middle + across)
			_leaf_of(points, triangles, middle - across, tip, middle + across)
	Shapes.add(self, Shapes.smooth(points, triangles), Vector3.ZERO, Shapes.finish(tint, Shapes.PAINT))


## A triangle that can be seen from both sides.
func _leaf_of(points: PackedVector3Array, triangles: PackedInt32Array, a: Vector3, b: Vector3, c: Vector3) -> void:
	var first := points.size()
	points.append_array([a, b, c, a, c, b])
	for i in 6:
		triangles.append(first + i)


## Grey beards hanging under the clumps of leaves.
func _moss(clumps: Array, strands: int) -> void:
	var points := PackedVector3Array()
	var triangles := PackedInt32Array()
	for clump: Array in clumps:
		for i in strands:
			var at: Vector3 = clump[0] + Vector3(_dice.randf_range(-0.8, 0.8), _dice.randf_range(-0.9, -0.3), _dice.randf_range(-0.8, 0.8)) * clump[1]
			var side := Vector3.RIGHT.rotated(Vector3.UP, _dice.randf() * TAU) * _dice.randf_range(0.004, 0.009)
			var long := _dice.randf_range(0.3, 0.95)
			for step in 4:
				var next := at + Vector3(_dice.randf_range(-0.05, 0.05), -long / 4.0, _dice.randf_range(-0.05, 0.05))
				var narrower := side * 0.75
				_leaf_of(points, triangles, at - side, at + side, next + narrower)
				_leaf_of(points, triangles, at - side, next + narrower, next - narrower)
				at = next
				side = narrower
	Shapes.add(self, Shapes.smooth(points, triangles), Vector3.ZERO, Shapes.finish(Color("8c957e"), Shapes.PAINT))


## The neighbours' trees, which are only seen from far away.
func _build_grove() -> void:
	in_the_way = false
	var clumps := []
	for at: Vector2 in [Vector2(-17.6, -1.2), Vector2(-17.8, 14.0), Vector2(-31, -2), Vector2(-33, 13), Vector2(-32, 28), Vector2(-17.6, 29), Vector2(-6.2, 21.5), Vector2(13, 24), Vector2(23.5, 19),
			Vector2(24.5, 9), Vector2(24, -3), Vector2(14, -9), Vector2(-4.5, -8), Vector2(-17.8, -17), Vector2(26, 27), Vector2(-6.4, 33), Vector2(-34, -15)]:
		clumps.append_array(_grow(Vector3(at.x, 0, at.y), _dice.randf_range(5.0, 7.0), _dice.randf_range(2.4, 3.2), 30, 0.75))
	_leaves(clumps, _main(LEAVES), 0.75, 0)
	_moss(clumps, 14)


## The wood of a tree. Returns where its leaves go.
func _grow(foot: Vector3, tall: float, spread: float, cards: int, low := 1.0) -> Array:
	var fork := tall * _dice.randf_range(0.26, 0.34) * low
	var lean := Vector3(_dice.randf_range(-0.15, 0.15), 0, _dice.randf_range(-0.15, 0.15))
	var trunk := Shapes.loft(self, [[-0.1, 0.3, 0.3], [0.08, 0.23, 0.22], [0.35, 0.165, 0.16], [fork * 0.6, 0.14, 0.14, lean.x * 0.5, lean.z * 0.5], [fork, 0.125, 0.125, lean.x, lean.z],
		[lerpf(fork, tall, 0.35), 0.075, 0.075, lean.x * 1.6 + 0.06, lean.z * 1.5], [lerpf(fork, tall, 0.72), 0.025, 0.025, lean.x * 1.3, lean.z * 1.2]], Vector3.ZERO,
		Shapes.finish(Color("5b4c3d"), Shapes.BARK), 12, 3)
	trunk.position = foot
	var top := foot + lean + Vector3(0, fork, 0)
	var clumps := [[top + Vector3(0, (tall - fork) * 0.72, 0), Vector3(0.62, 0.5, 0.62) * spread, int(cards * 1.3)]]
	var limbs := 7
	for i in limbs:
		var turn := TAU * i / limbs + _dice.randf_range(-0.35, 0.35)
		var up := _dice.randf_range(0.18, 0.62)
		var out := Vector3(cos(turn), 0, sin(turn)) * spread * _dice.randf_range(0.5, 0.85) * (1.1 - up * 0.5)
		var end := top + out + Vector3(0, (tall - fork) * up, 0)
		_limb(top + Vector3(0, up * 0.9 - 0.3, 0), end, 0.07, 0.018, out * 0.12)
		clumps.append([end, Vector3(0.42, 0.33, 0.42) * spread * _dice.randf_range(0.8, 1.2), cards])
	return clumps


## A row of shrubs, `wide` metres of it. Somebody trims them, but not very often.
func _build_shrubs() -> void:
	size = Vector3(wide, 0.7, 0.6)
	var clumps := []
	var x := -wide / 2
	while x < wide / 2 - 0.5:
		var across := _dice.randf_range(0.75, 1.15)
		var tall := _dice.randf_range(0.55, 0.78)
		for i in 2:
			clumps.append([Vector3(x + across * (0.3 + 0.4 * i), tall * 0.52, _dice.randf_range(-0.06, 0.06)), Vector3(across * 0.33, tall * 0.5, 0.32), 85])
		_ball(1.0, x + across / 2, tall * 0.42, 0, Shapes.finish(Color("12180d"), Shapes.BARK)).scale = Vector3(across * 0.38, tall * 0.4, 0.22)
		x += across + (_dice.randf_range(0.5, 1.4) if _dice.randf() < 0.45 else 0.1)
	_leaves(clumps, _main(Color("48602f")), 0.17, String(name))


## A tall one, for corners.
func _build_evergreen() -> void:
	size = Vector3(0.8, 2.0, 0.8)
	var clumps := []
	for i in 5:
		clumps.append([Vector3(0, 0.3 + i * 0.42, 0), Vector3(0.46 - i * 0.075, 0.42, 0.46 - i * 0.075), 130 - i * 14])
	_leaves(clumps, _main(Color("33492b")), 0.21, 0)
	_tube(0.26, 1.7, 0, 0.9, 0, Shapes.finish(Color("1c2817"), Shapes.BARK), 0.05)


## A pot with something that has seen better summers.
func _build_planter() -> void:
	size = Vector3(0.44, 0.7, 0.44)
	_tube(0.15, 0.32, 0, 0.17, 0, Shapes.finish(_main(Color("8c5a42")), Shapes.PAINT), 0.2)
	_tube(0.215, 0.05, 0, 0.33, 0, Shapes.finish(_main(Color("8c5a42")).darkened(0.08), Shapes.PAINT))
	_tube(0.19, 0.02, 0, 0.35, 0, Shapes.finish(Color("2c2119"), Shapes.BARK))
	_leaves([[Vector3(0, 0.5, 0), Vector3(0.2, 0.18, 0.2), 46], [Vector3(0.05, 0.62, 0.02), Vector3(0.13, 0.13, 0.13), 20]], Color("55703a"), 0.13, 0)


# ---------- fences and streets ----------
## Boards on three rails, `wide` metres of them. They have gone grey, and a few have warped.
func _build_fence() -> void:
	size = Vector3(wide, 1.8, 0.1)
	var count := int(wide / 0.145)
	for i in count:
		var wood := Color("7d6a55").lerp(Color("8d8375"), _dice.randf()).darkened(_dice.randf_range(0.0, 0.22))
		var board := Shapes.slab(self, Vector3(0.138, 1.76 + _dice.randf_range(-0.02, 0.02), 0.02), Vector3((i + 0.5) * wide / count - wide / 2, 0.9, 0.02), _wood(wood))
		board.rotation = Vector3(_dice.randf_range(-0.006, 0.006), 0, _dice.randf_range(-0.008, 0.008))
	for y: float in [0.3, 0.95, 1.6]:
		Shapes.slab(self, Vector3(wide, 0.085, 0.035), Vector3(0, y, -0.01), _wood(Color("6f5d4a")))
	var posts := maxi(1, int(wide / 2.4))
	for i in posts + 1:
		Shapes.slab(self, Vector3(0.09, 1.8, 0.09), Vector3(i * wide / posts - wide / 2, 0.88, -0.06), _wood(Color("6b5a49")))


## The edge of the street, `wide` metres of it.
func _build_kerb() -> void:
	in_the_way = false
	size = Vector3(wide, 0.1, 0.15)
	var count := int(wide / 3.0)
	for i in count:
		Shapes.box(self, Vector3(wide / count - 0.012, 0.16, 0.15), Vector3((i + 0.5) * wide / count - wide / 2, -0.065, 0), CONCRETE.darkened(_dice.randf_range(0.0, 0.14)), 0.02)


func _build_mailbox() -> void:
	size = Vector3(0.25, 1.25, 0.5)
	_box(0.09, 1.05, 0.09, 0, 0.5, 0, _wood(Color("6f5a45")))
	_box(0.07, 0.07, 0.34, 0, 0.86, 0.05, _wood(Color("6f5a45")))
	var tin := Shapes.finish(_main(Color("2b2d31")), Shapes.GLOSS)
	_box(0.19, 0.12, 0.48, 0, 1.03, 0, tin, 0.01)
	_tube(0.095, 0.48, 0, 1.09, 0, tin).rotation.x = PI / 2
	_box(0.012, 0.12, 0.03, 0.105, 1.16, -0.1, Color("a5332a"))
	_box(0.16, 0.06, 0.006, 0, 1.05, 0.243, METAL)


func _build_street_lamp() -> void:
	size = Vector3(0.25, 4.0, 0.25)
	var steel := _metal(Color("6d7275"))
	_tube(0.13, 0.3, 0, 0.15, 0, steel, 0.1)
	_tube(0.075, 5.4, 0, 2.7, 0, steel, 0.05)
	_tube(0.04, 1.3, 0, 5.42, 0.6, steel).rotation.x = PI / 2 - 0.1
	_box(0.24, 0.09, 0.55, 0, 5.5, 1.35, steel, 0.04)
	_box(0.17, 0.03, 0.34, 0, 5.45, 1.38, _glowing(WARM))
	_lamp = SpotLight3D.new()
	_lamp.position = Vector3(0, 5.35, 1.38)
	_lamp.rotation.x = -PI / 2
	_lamp.light_color = WARM
	_lamp.spot_range = 13.0
	_lamp.spot_angle = 66.0
	_lamp.spot_angle_attenuation = 0.7
	_lamp.visible = false
	add_child(_lamp)


## With wires to the next one, `wide` metres further along +X, and to the one before.
func _build_power_pole() -> void:
	size = Vector3(0.35, 4.0, 0.35)
	_tube(0.16, 8.6, 0, 4.3, 0, Shapes.finish(Color("5e5042"), Shapes.BARK), 0.11)
	_box(0.1, 0.12, 2.3, 0, 7.9, 0, _wood(Color("5b4d3f")))
	_tube(0.2, 0.75, 0.32, 6.7, 0, _metal(Color("8b9092")))
	var rubber := Color("1d1e20")
	for z: float in [-1.05, -0.35, 1.05]:
		_tube(0.04, 0.16, 0, 8.03, z, _glaze(Color("6a4a3a")))
		for way: float in [-1.0, 1.0]:
			_wire(Vector3(0, 8.1, z), Vector3(way * wide / 2, 7.45, z), 0.02, rubber)
	for way: float in [-1.0, 1.0]:
		_wire(Vector3(0, 6.1, 0.1), Vector3(way * wide / 2, 5.35, 0.1), 0.035, rubber)


## Half a span of wire, from where it is tied to where it hangs lowest.
func _wire(from: Vector3, to: Vector3, thick: float, tint: Color) -> void:
	var last := from
	for i in range(1, 5):
		var far := i / 4.0
		var next := Vector3(lerpf(from.x, to.x, far), to.y + (from.y - to.y) * (1.0 - far) * (1.0 - far), from.z)
		var bit := Shapes.slab(self, Vector3(last.distance_to(next) + thick, thick, thick), (last + next) / 2, tint)
		bit.rotation.z = atan2(next.y - last.y, next.x - last.x)
		last = next


func _build_hydrant() -> void:
	size = Vector3(0.35, 0.75, 0.35)
	var iron := _glaze(Color("a33a2c"))
	_tube(0.15, 0.06, 0, 0.03, 0, iron)
	_tube(0.1, 0.5, 0, 0.3, 0, iron)
	_ball(0.115, 0, 0.56, 0, iron)
	_tube(0.03, 0.08, 0, 0.7, 0, iron)
	_tube(0.05, 0.34, 0, 0.42, 0, iron).rotation.z = PI / 2


# ---------- around the patio ----------
func _build_patio_table() -> void:
	size = Vector3(1.05, 0.72, 1.05)
	var iron := _metal(Color("3a3d40"))
	_tube(0.52, 0.025, 0, 0.71, 0, _glaze(Color("59625f")))
	_tube(0.53, 0.03, 0, 0.7, 0, iron)
	for i in 4:
		_limb_of_iron(Vector3(0.42, 0.0, 0).rotated(Vector3.UP, i * PI / 2 + 0.4), Vector3(0.3, 0.7, 0).rotated(Vector3.UP, i * PI / 2 + 0.4), iron)
	# The parasol is closed, and tied up.
	_tube(0.022, 2.35, 0, 1.17, 0, _metal(Color("b0aca2")))
	Shapes.loft(self, [[1.15, 0.1, 0.09], [1.35, 0.075, 0.08], [1.55, 0.05, 0.05], [1.9, 0.055, 0.05], [2.35, 0.02, 0.02]], Vector3.ZERO, _cloth(_main(Color("59715f"))), 11)
	Clutter.little_plant(self, _on(0.2, 0.725, 0.15), _dice)


func _limb_of_iron(from: Vector3, to: Vector3, look: Material) -> void:
	var bar := _tube(0.014, from.distance_to(to), 0, 0, 0, look)
	bar.position = (from + to) / 2
	bar.quaternion = Quaternion(Vector3.UP, (to - from).normalized())


func _build_patio_chair() -> void:
	size = Vector3(0.56, 0.85, 0.56)
	var iron := _metal(Color("3a3d40"))
	for x: float in [-0.25, 0.25]:
		_limb_of_iron(Vector3(x, 0, 0.24), Vector3(x, 0.62, 0.2), iron)
		_limb_of_iron(Vector3(x, 0, -0.27), Vector3(x, 0.44, -0.2), iron)
		_limb_of_iron(Vector3(x, 0.4, -0.18), Vector3(x, 0.9, -0.31), iron)
		_box(0.045, 0.025, 0.46, x, 0.63, -0.02, iron)
	_box(0.5, 0.02, 0.46, 0, 0.42, 0.0, iron)
	_box(0.5, 0.44, 0.015, 0, 0.68, -0.25, iron).rotation.x = -0.24
	_cushion(0.5, 0.09, 0.46, 0, 0.46, 0.01, _main(Color("7b8c84")), 0.4)
	_spot("sit", 0, 0.5, -0.02)


## The grill, under its cover until somebody feels like cooking.
func _build_grill() -> void:
	size = Vector3(1.25, 1.12, 0.6)
	Shapes.loft(self, [[0.03, 0.62, 0.29, 0, 0, 7], [0.4, 0.6, 0.28, 0.01, 0, 6], [0.8, 0.6, 0.27, 0, 0, 6], [0.87, 0.52, 0.27, 0, 0, 5], [0.95, 0.38, 0.25, 0, -0.01, 4], [1.1, 0.33, 0.14, 0, -0.03, 3]],
		Vector3.ZERO, _cloth(_main(Color("2c2e30"))), 26)


func _build_bins() -> void:
	size = Vector3(1.25, 1.05, 0.7)
	for i in 2:
		var plastic := Shapes.finish([Color("2f3b33"), Color("2f4a6b")][i], Shapes.PAINT)
		var x := (i - 0.5) * 0.64 + _dice.randf_range(-0.02, 0.02)
		Shapes.loft(self, [[0.04, 0.22, 0.24, x, 0, 9], [0.5, 0.255, 0.29, x, 0, 9], [0.93, 0.285, 0.33, x, 0.01, 9]], Vector3.ZERO, plastic, 20, 2)
		_box(0.58, 0.05, 0.68, x, 0.97, 0.01, plastic, 0.02).rotation.x = 0.03
		_tube(0.018, 0.5, x, 0.95, -0.35, plastic).rotation.z = PI / 2
		for side: float in [-0.24, 0.24]:
			_tube(0.1, 0.05, x + side, 0.1, -0.24, BLACK).rotation.z = PI / 2


## The outside half of the air conditioning.
func _build_air_unit() -> void:
	size = Vector3(0.8, 0.8, 0.8)
	_box(0.95, 0.06, 0.95, 0, 0.03, 0, CONCRETE)
	_box(0.74, 0.68, 0.74, 0, 0.42, 0, _main(Color("a9a698")), 0.03)
	for i in 9:
		for turn in 4:
			var slat := _box(0.62, 0.02, 0.02, 0, 0.17 + i * 0.062, 0, Color("6f6d63"))
			slat.position = Vector3(0, slat.position.y, 0.372).rotated(Vector3.UP, turn * PI / 2)
			slat.rotation.y = turn * PI / 2
	_tube(0.29, 0.03, 0, 0.77, 0, Color("34352f"))
	for i in 5:
		_box(0.56, 0.015, 0.012, 0, 0.79, -0.2 + i * 0.1, _metal())


## A hose nobody ever puts away properly.
func _build_hose() -> void:
	in_the_way = false
	size = Vector3(0.6, 0.2, 0.6)
	var rubber := _glaze(_main(Color("3f6a45")))
	for i in 5:
		var coil := TorusMesh.new()
		coil.inner_radius = 0.17 + 0.02 * _dice.randf()
		coil.outer_radius = coil.inner_radius + 0.028
		coil.rings = 28
		coil.ring_segments = 8
		Shapes.add(self, coil, Vector3(_dice.randf_range(-0.03, 0.03), 0.02 + i * 0.022, _dice.randf_range(-0.03, 0.03)), rubber).rotation = Vector3(_dice.randf_range(-0.06, 0.06), 0, _dice.randf_range(-0.06, 0.06))
	var loose_end := PackedVector3Array()
	for i in 22:
		loose_end.append(Vector3(0.12 + i * 0.065, 0.012, 0.16 * sin(i * 0.42) + 0.012 * i))
	Clutter.cable(self, _on(0, 0, 0, 0), loose_end, _main(Color("3f6a45")), 0.012)


func _build_shed() -> void:
	size = Vector3(2.2, 2.0, 1.7)
	var walls := Shapes.finish(_main(Color("8b8f86")), Shapes.STUCCO)
	Shapes.slab(self, Vector3(2.1, 1.9, 1.6), Vector3(0, 0.95, 0), walls)
	_roof(2.45, 0.75, 1.95, 0, 1.9, 0, Color("4f4a45"), walls)
	_box(1.06, 1.66, 0.04, 0.0, 0.86, 0.81, WHITE.darkened(0.1))
	for x: float in [-0.25, 0.25]:
		_box(0.48, 1.58, 0.05, x, 0.85, 0.82, _wood(Color("6f6357")))
	_box(0.03, 0.12, 0.03, 0.05, 0.9, 0.86, BLACK)


# ---------- houses ----------
## These are so far away that nobody can see how sharp their edges are.
func _plank(w: float, h: float, d: float, x: float, y: float, z: float, look: Variant) -> MeshInstance3D:
	return Shapes.slab(self, Vector3(w, h, d), Vector3(x, y, z), look)


## A gable roof with its ridge along x, that sticks out a little over the walls and is closed off with siding.
func _roof(long: float, tall: float, deep: float, x: float, y: float, z: float, tiles: Color, walls: Material) -> void:
	var gable := PrismMesh.new()
	gable.size = Vector3(deep - 0.35, tall, long - 0.35)
	Shapes.add(self, gable, Vector3(x, y + tall / 2, z), walls).rotation.y = PI / 2
	var slope := Vector2(deep / 2, tall).length() + 0.12
	for side: float in [-1.0, 1.0]:
		var half := Shapes.slab(self, Vector3(long, 0.09, slope), Vector3(x, y + tall / 2 - 0.02, z + side * deep / 4), Shapes.finish(tiles, Shapes.SHINGLES))
		half.rotation.x = side * atan2(tall, deep / 2)
		_plank(long, 0.16, 0.05, x, y - 0.03, z + side * (deep / 2 + 0.02), WHITE.darkened(0.08))


## A house in the street, with its front towards +Z and the street.
func _build_neighbour() -> void:
	size = Vector3(11.5, 5.4, 8)
	_night_owl = _dice.randf() < 0.3
	var paint := _main(Color("c9bfa8"))
	var walls := Shapes.finish(paint, Shapes.STUCCO)
	var tiles: Color = [Color("8d4f38"), Color("5d5852"), Color("7a4534"), Color("6b5a48")][_dice.randi() % 4]
	var white := WHITE.darkened(0.06)
	var mirror := -1.0 if _dice.randf() < 0.5 else 1.0
	Shapes.slab(self, Vector3(11, 2.9, 7), Vector3(0, 1.45, 0), walls)
	_roof(11.9, 2.1, 7.9, 0, 2.9, 0, tiles, walls)
	# The garage sticks out, and its gable faces the street.
	var x := mirror * -3.0
	Shapes.slab(self, Vector3(4.6, 2.8, 2.4), Vector3(x, 1.4, 4.4), walls)
	var gable := PrismMesh.new()
	gable.size = Vector3(4.6, 1.3, 4.4)
	Shapes.add(self, gable, Vector3(x, 3.45, 3.4), walls)
	for side: float in [-1.0, 1.0]:
		var half := Shapes.slab(self, Vector3(2.95, 0.09, 4.9), Vector3(x + side * 1.22, 3.52, 3.45), Shapes.finish(tiles, Shapes.SHINGLES))
		half.rotation.z = -side * atan2(1.3, 2.3)
		var trim := _plank(2.95, 0.16, 0.05, x + side * 1.22, 3.44, 5.88, white)
		trim.rotation.z = half.rotation.z
	_plank(3.1, 2.25, 0.06, x, 1.13, 5.6, white)
	for row in 4:
		for column in 4:
			_plank(0.68, 0.46, 0.04, x + (column - 1.5) * 0.74, 0.3 + row * 0.54, 5.63, white.darkened(0.04) if row < 3 else Color("39424a"))
	_plank(0.5, 0.06, 0.02, x, 0.12, 5.66, METAL)
	# The front door, under a little porch.
	var door := mirror * 0.75
	_plank(1.12, 2.2, 0.08, door, 1.1, 3.5, white)
	_plank(0.94, 2.05, 0.1, door, 1.05, 3.52, _glaze([Color("5c3a2c"), Color("2f4a4a"), Color("6b2f2c"), Color("33363b")][_dice.randi() % 4]))
	_plank(2.4, 0.14, 1.3, door, 0.07, 4.1, CONCRETE)
	_plank(2.4, 0.1, 1.4, door, 2.6, 4.15, white)
	for side: float in [-1.1, 1.1]:
		_plank(0.12, 2.5, 0.12, door + side, 1.3, 4.7, white)
	var lit := _glowing(Color("ffd79a"))
	_lit = [_ball(0.07, door + 0.75, 1.8, 3.62, lit)]
	for at: float in [2.6, 4.4]:
		var pane := _window(mirror * at, 1.55, 3.5)
		if _dice.randf() < 0.55:
			_lit.append(pane)
	Shapes.join(self, _lit, lit)
	for side: float in [-1.0, 1.0]:
		_plank(0.08, 2.7, 0.08, side * 5.45, 1.4, 3.55, white)
	_plank(0.7, 1.5, 0.7, mirror * 3.4, 4.9, -1.2, Shapes.finish(Color("7d5546"), Shapes.PAINT))
	_tube(0.05, 0.4, mirror * 1.0, 4.6, 1.5, METAL)
	for i in 3:
		_ball(0.42, mirror * (1.9 + i * 1.15), 0.35, 4.0 + 0.1 * (i % 2), Shapes.finish(Color("39492a"), Shapes.FUR)).scale = Vector3(1.2, 0.95 + 0.15 * (i % 2), 0.9)
	# What the neighbours on either side get to see.
	for side: float in [-1.0, 1.0]:
		for at: float in [-1.8, 1.4]:
			_plank(0.08, 1.2, 1.15, side * 5.5, 1.6, at, white)
			_plank(0.1, 1.05, 1.0, side * 5.5, 1.6, at, _glaze(Color("2b343b")))
			_plank(0.11, 0.05, 1.0, side * 5.5, 1.6, at, white)


## Returns the pane.
func _window(x: float, y: float, z: float) -> MeshInstance3D:
	_plank(1.4, 1.35, 0.08, x, y, z, WHITE.darkened(0.06))
	for side: float in [-1.0, 1.0]:
		_plank(0.22, 1.19, 0.11, x + side * 0.5, y, z, _cloth(Color("b9b2a2")))
		_plank(0.32, 1.35, 0.05, x + side * 0.9, y, z, Color("3d4540"))
	_plank(1.24, 0.05, 0.12, x, y, z, WHITE.darkened(0.06))
	return _plank(1.24, 1.19, 0.1, x, y, z, _glaze(Color("2b343b")))


# ---------- the car ----------
## Cross sections of a car, front to back: [z, floor, belt line, top, half the width, half the width of the top].
const CAR := [[2.24, 0.42, 0.62, 0.68, 0.6, 0.5], [2.2, 0.3, 0.74, 0.8, 0.76, 0.66], [2.05, 0.24, 0.84, 0.9, 0.85, 0.74], [1.7, 0.22, 0.91, 0.99, 0.895, 0.78], [1.3, 0.22, 0.95, 1.04, 0.905, 0.79],
	[1.0, 0.22, 0.97, 1.07, 0.91, 0.79], [0.62, 0.22, 0.98, 1.32, 0.91, 0.7], [0.24, 0.22, 0.99, 1.54, 0.91, 0.63], [-0.2, 0.22, 1.0, 1.61, 0.91, 0.63], [-0.8, 0.22, 1.01, 1.62, 0.91, 0.63],
	[-1.4, 0.22, 1.02, 1.59, 0.91, 0.62], [-1.8, 0.22, 1.03, 1.53, 0.9, 0.61], [-2.02, 0.24, 1.04, 1.32, 0.885, 0.63], [-2.16, 0.28, 1.04, 1.1, 0.86, 0.72], [-2.24, 0.36, 0.95, 1.0, 0.8, 0.7], [-2.28, 0.46, 0.8, 0.86, 0.7, 0.6]]
const FIRST_GLASS := 5
const LAST_GLASS := 12


func _build_car() -> void:
	size = Vector3(1.84, 1.5, 4.55)
	var body := _glaze(_main(Color("5a6672")))
	var points := PackedVector3Array()
	for cut: Array in CAR:
		var half := [Vector2(0, cut[1]), Vector2(cut[4] * 0.86, cut[1]), Vector2(cut[4] * 0.985, cut[1] + 0.1), Vector2(cut[4], lerpf(cut[1], cut[2], 0.6)), Vector2(cut[4] * 0.97, cut[2]),
			Vector2(cut[5], cut[3] - 0.055), Vector2(cut[5] * 0.85, cut[3] - 0.012), Vector2(0, cut[3])]
		for i in 14:  # round once: up the right side and down the left
			var corner: Vector2 = half[i] if i < 8 else half[14 - i] * Vector2(-1, 1)
			points.append(Vector3(corner.x, corner.y, cut[0]))
	var paint := PackedInt32Array()
	var glass := PackedInt32Array()
	for row in CAR.size() - 1:
		for i in 14:
			var a := row * 14 + i
			var b := row * 14 + (i + 1) % 14
			var side := i == 4 or i == 9
			var above := i in [5, 6, 7, 8]
			var see_through := row >= FIRST_GLASS and row < LAST_GLASS and (side or above and (row < 7 or row >= 11))
			(glass if see_through else paint).append_array([a, b, a + 14, b, b + 14, a + 14])
	for end in 2:
		var first := 0 if end == 0 else (CAR.size() - 1) * 14
		for i in range(1, 13):
			paint.append_array([first, first + i + 1, first + i] if end == 0 else [first, first + i, first + i + 1])
	Shapes.add(self, Shapes.smooth(points, paint), Vector3.ZERO, body)
	Shapes.add(self, Shapes.smooth(points, glass), Vector3.ZERO, _glaze(Color("12171b")))
	var trim := Shapes.finish(Color("1b1c1e"), Shapes.PAINT)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.36, 1.38]:
			_wheel(x, z, trim)
		for seam: Array in [[0.95, 0.3, 0.98], [-0.12, 0.3, 1.0], [-1.0, 0.42, 1.0]]:
			_box(0.008, seam[2] - seam[1], 0.012, x * 0.906, (seam[1] + seam[2]) / 2, seam[0], BLACK, 0.0)
		for z: float in [-0.12, -1.08]:  # the pillars between the windows, and the handles
			var pillar := _box(0.03, 0.62, 0.075, x * 0.775, 1.27, z, trim, 0.0)
			pillar.rotation.z = x * 0.46
			_box(0.03, 0.025, 0.14, x * 0.905, 0.9, z + 0.14, body)
		_box(0.05, 0.09, 3.3, x * 0.88, 0.26, 0, trim)
		_box(0.17, 0.12, 0.09, x * 1.0, 1.05, 0.78, body, 0.03)
		_ball(0.1, x * 0.64, 0.75, 2.1, _glaze(Color("9fa5a6"))).scale = Vector3(1.6, 0.75, 1.1)
		_ball(0.1, x * 0.74, 0.95, -2.14, _glaze(Color("8d1c1a"))).scale = Vector3(1.0, 1.5, 0.95)
		_box(0.03, 0.03, 1.7, x * 0.56, 1.63, -0.7, trim)
	_box(0.95, 0.13, 0.04, 0, 0.62, 2.225, trim)
	_box(1.15, 0.12, 0.05, 0, 0.42, 2.2, trim)
	_box(1.35, 0.12, 0.06, 0, 0.42, -2.25, trim)
	_box(0.32, 0.13, 0.02, 0, 0.5, 2.26, WHITE)
	_box(0.32, 0.13, 0.02, 0, 0.72, -2.29, WHITE)
	for y: float in [-0.02, 0.0, 0.02]:
		_box(0.26, 0.004, 0.022, 0, 0.72 + y, -2.29, Color("3b4a66"))


func _wheel(side: float, z: float, trim: Material) -> void:
	var out := side * 0.86
	_tube(0.41, 0.12, side * 0.855, 0.36, z, Shapes.finish(Color("0b0b0c"), Shapes.CLOTH)).rotation.z = PI / 2
	var tyre := TorusMesh.new()
	tyre.inner_radius = 0.2
	tyre.outer_radius = 0.345
	tyre.rings = 32
	tyre.ring_segments = 12
	var rubber := Shapes.add(self, tyre, Vector3(out, 0.345, z), trim)
	rubber.rotation.z = PI / 2
	rubber.scale.y = 1.35
	_tube(0.215, 0.06, out + side * 0.03, 0.345, z, _metal(Color("3a3c3f"))).rotation.z = PI / 2
	for i in 5:
		var spoke := _box(0.02, 0.38, 0.05, out + side * 0.065, 0.345, z, _metal(Color("a9adb0")))
		spoke.rotation.x = i * PI / 5
	_tube(0.045, 0.03, out + side * 0.07, 0.345, z, _metal(Color("a9adb0"))).rotation.z = PI / 2
