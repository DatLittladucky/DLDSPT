@tool
extends "res://scripts/furniture.gd"
## Whatever stands outside. It works the same as furniture, but some of it lights up in the evening.

const Trees := preload("res://scripts/trees.gd")
const Manchester := preload("res://scripts/manchester.gd")

const LEAVES := Color("4d6431")
const GOLD := Color("8e6129")
const WARM := Color("ffcf8f")
const CONCRETE := Color("a19b90")

## What day it is. The trees go by it.
var today := Manchester.now()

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


## Its wood, and whatever leaves the month has left on it.
func _tree(called: String, green: Color, gold: Color, card: float, cards: int) -> void:
	var variant := absi(hash(String(name))) % Trees.COUNT
	_dice.seed = variant * 77 + 5
	_in_leaf(Trees.plant(self, called, variant), green, gold, card, cards, variant)


func _in_leaf(crown: Array, green: Color, gold: Color, card: float, cards: int, variant: int) -> void:
	var left := Manchester.leaves(today)
	if left > 0.04:
		# A clump is where most of its twigs end, so its leaves reach a bit further.
		_leaves(crown.map(func(clump: Array) -> Array: return [clump[0], clump[1] * 1.35, int(cards * left)]), _main(green).lerp(gold, Manchester.turned(today)), card, variant)


## An oak: short and broad.
func _build_oak() -> void:
	size = Vector3(0.6, 3.0, 0.6)
	_tree("oak", LEAVES, GOLD, 0.48, 66)


## A silver birch: thin, pale and a bit see-through.
func _build_birch() -> void:
	size = Vector3(0.4, 3.0, 0.4)
	_tree("birch", Color("5b6b34"), Color("a98a2f"), 0.27, 54)


## A bush that has been left to it.
func _build_bush() -> void:
	in_the_way = false
	size = Vector3(1.0, 0.8, 1.0)
	_leaves([[Vector3(0, 0.34, 0), Vector3(0.5, 0.38, 0.5), 130], [Vector3(0.25, 0.5, 0.1), Vector3(0.28, 0.26, 0.28), 50]], _main(Color("3c5529")), 0.14, String(name))


## The neighbours' trees, which are only seen from far away.
func _build_grove() -> void:
	in_the_way = false
	var places := []
	for at: Vector2 in [Vector2(-17.6, -1.2), Vector2(-17.8, 14.0), Vector2(-31, -2), Vector2(-33, 13), Vector2(-32, 28), Vector2(-17.6, 29), Vector2(-6.2, 21.5), Vector2(13, 24), Vector2(23.5, 19),
			Vector2(24.5, 9), Vector2(24, -3), Vector2(14, -9), Vector2(-4.5, -8), Vector2(-17.8, -17), Vector2(26, 27), Vector2(-6.4, 33), Vector2(-34, -15)]:
		var turned := Basis(Vector3.UP, _dice.randf() * TAU).scaled(Vector3.ONE * _dice.randf_range(0.95, 1.35))
		places.append(["birch", 1] if _dice.randf() < 0.25 else ["oak", _dice.randi() % 2])
		places[-1].append(Transform3D(turned, Vector3(at.x, 0, at.y)))
	_in_leaf(Trees.plant_many(self, places), LEAVES, GOLD, 0.75, 20, 0)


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


func _build_pillar_box() -> void:
	size = Vector3(0.5, 1.5, 0.5)
	var red := _glaze(Color("9e1b1b"))
	_tube(0.23, 0.14, 0, 0.07, 0, BLACK)
	_tube(0.21, 1.15, 0, 0.71, 0, red)
	_tube(0.25, 0.07, 0, 1.31, 0, red)
	_ball(0.23, 0, 1.34, 0, red).scale = Vector3(1.0, 0.4, 1.0)
	_box(0.24, 0.035, 0.02, 0, 1.12, 0.205, BLACK)
	_box(0.14, 0.18, 0.02, 0, 0.82, 0.205, WHITE)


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


## For the garden, as if it needed any more water.
func _build_water_butt() -> void:
	size = Vector3(0.6, 0.95, 0.6)
	var plastic := Shapes.finish(_main(Color("2c4634")), Shapes.PAINT)
	Shapes.loft(self, [[0.14, 0.24, 0.24], [0.55, 0.3, 0.3], [0.95, 0.26, 0.26]], Vector3.ZERO, plastic, 20, 2)
	_tube(0.28, 0.05, 0, 0.97, 0, plastic)
	_box(0.4, 0.13, 0.4, 0, 0.065, 0, CONCRETE)
	_tube(0.02, 0.09, 0, 0.3, 0.31, BLACK).rotation.x = PI / 2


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
	var walls := Shapes.finish(paint, Shapes.BRICK)
	var tiles: Color = [Color("43444a"), Color("55534f"), Color("5e3d34"), Color("3a3c44")][_dice.randi() % 4]
	var white := WHITE.darkened(0.06)
	var mirror := -1.0 if _dice.randf() < 0.5 else 1.0
	Shapes.slab(self, Vector3(11, 2.9, 7), Vector3(0, 1.45, 0), walls)
	_roof(11.9, 2.1, 7.9, 0, 2.9, 0, tiles, walls)
	# A semi: two houses sharing a wall, each with a bay window that has its own gable.
	var x := mirror * -3.0
	var bays: Array[MeshInstance3D] = []
	for bay: float in [-3.6, 3.6]:
		Shapes.slab(self, Vector3(2.5, 2.9, 0.7), Vector3(bay, 1.45, 3.8), walls)
		var gable := PrismMesh.new()
		gable.size = Vector3(2.7, 0.9, 1.0)
		Shapes.add(self, gable, Vector3(bay, 3.35, 3.75), walls)
		bays.append(_window(bay, 1.5, 4.16))
	_plank(0.06, 2.9, 0.06, 0.0, 1.45, 3.52, Color("2b2b2b"))  # the drainpipe between them
	# The front door, under a little porch.
	var doors: Array = [-1.1, 1.1]
	var paints: Array = [Color("20314f"), Color("5a1f1c"), Color("24392b"), Color("1f2022"), Color("d8d5cc")]
	var lit := _glowing(Color("ffd79a"))
	_lit = []
	for door: float in doors:
		_plank(1.12, 2.2, 0.08, door, 1.1, 3.5, white)
		_plank(0.94, 2.05, 0.1, door, 1.05, 3.52, _glaze(paints[_dice.randi() % paints.size()]))
		_plank(0.26, 0.05, 0.03, door, 1.05, 3.59, METAL)  # letterbox
		_plank(1.4, 0.12, 0.7, door, 2.35, 3.8, Color("43444a"))
		_plank(1.3, 0.12, 0.6, door, 0.06, 3.8, CONCRETE)
		_lit.append(_ball(0.06, door + 0.7, 1.8, 3.58, lit))
	for pane: MeshInstance3D in bays:
		if _dice.randf() < 0.55:
			_lit.append(pane)
	Shapes.join(self, _lit, lit)
	for side: float in [-1.0, 1.0]:
		_plank(0.08, 2.7, 0.08, side * 5.45, 1.4, 3.55, white)
	for stack: float in [-5.0, 0.0, 5.0]:
		_plank(0.55, 1.6, 0.8, stack, 4.9, 0.0, walls)
	_tube(0.05, 0.4, mirror * 1.0, 4.6, 1.5, METAL)
	for i in 2:
		_ball(0.3, mirror * (-0.25 + i * 0.5), 0.25, 3.9 + 0.1 * (i % 2), Shapes.finish(Color("39492a"), Shapes.FUR)).scale = Vector3(1.2, 0.95 + 0.15 * (i % 2), 0.9)
	# What the neighbours on either side get to see.
	for side: float in [-1.0, 1.0]:
		for at: float in [-1.8, 1.4]:
			_plank(0.08, 1.2, 1.15, side * 5.5, 1.6, at, white)
			_plank(0.1, 1.05, 1.0, side * 5.5, 1.6, at, _glaze(Color("2b343b")))
			_plank(0.11, 0.05, 1.0, side * 5.5, 1.6, at, white)


## The rest of the estate: `wide` metres of semis that are only seen over fences and between other houses, so only the
## side towards +Z has windows. The ones further off have two floors.
func _build_row() -> void:
	in_the_way = false
	size = Vector3(wide, 7.0, 8.0)
	var floors := 2 if absf(position.x - 7.0) > 45.0 else 1
	var lit := _glowing(Color("ffd79a"))
	var count := roundi(wide / 15.0)
	for i in count:
		var before := get_child_count()
		var walls := Shapes.finish(Color("8a4a38").lerp(Color("a5694f"), _dice.randf()).darkened(_dice.randf_range(0.0, 0.25)), Shapes.BRICK)
		var tall := 2.9 + 2.4 * (floors - 1)
		_plank(11, tall, 7, 0, tall / 2, 0, walls)
		_roof(11.9, 2.2, 7.9, 0, tall, 0, [Color("43444a"), Color("55534f"), Color("5e3d34"), Color("3a3c44")][_dice.randi() % 4], walls)
		for stack: float in [-5.0, 0.0, 5.0]:
			_plank(0.55, 1.6, 0.8, stack, tall + 2.0, 0.0, walls)
		for up in floors:
			for x: float in [-4.1, -1.6, 1.6, 4.1]:
				_plank(1.45, 1.25, 0.08, x, 1.55 + up * 2.5, 3.52, WHITE.darkened(0.1))
				var pane := _plank(1.25, 1.05, 0.1, x, 1.55 + up * 2.5, 3.53, _glaze(Color("2b343b")))
				if _dice.randf() < 0.16:
					_lit.append(pane)
		var place := Transform3D(Basis(Vector3.UP, _dice.randf_range(-0.03, 0.03)), Vector3((i + 0.5) * wide / count - wide / 2, 0, _dice.randf_range(-1.2, 1.2)))
		for part: Node3D in get_children().slice(before):
			part.transform = place * part.transform
	if not _lit.is_empty():
		Shapes.join(self, _lit, lit)


## Returns the pane.
func _window(x: float, y: float, z: float) -> MeshInstance3D:
	_plank(1.4, 1.35, 0.08, x, y, z, WHITE.darkened(0.06))
	for side: float in [-1.0, 1.0]:
		_plank(0.22, 1.19, 0.11, x + side * 0.5, y, z, _cloth(Color("b9b2a2")))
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
	_box(0.5, 0.11, 0.02, 0, 0.72, -2.29, Color("e2b81c"))
	_box(0.4, 0.035, 0.022, 0, 0.72, -2.29, Color("1b1c1e"))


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
