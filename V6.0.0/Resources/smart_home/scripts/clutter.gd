@tool
extends RefCounted
## The small stuff that piles up wherever people live. `place` is where it stands and which way it is turned.

const Shapes := preload("res://scripts/shapes.gd")

const PAPER := Color("e9e6dc")
const STEEL := Color("b4b8bc")
const BLACK := Color("1c1d21")
const CARDBOARD := Color("a9825a")


static func _put(place: Transform3D, part: MeshInstance3D) -> MeshInstance3D:
	part.transform = place * part.transform
	return part


static func _box(on: Node3D, place: Transform3D, size: Vector3, at: Vector3, color: Color, kind := Shapes.PAINT, soft := -1.0) -> MeshInstance3D:
	return _put(place, Shapes.box(on, size, at, Shapes.finish(color, kind), soft))


static func _tube(on: Node3D, place: Transform3D, radius: float, height: float, at: Vector3, color: Color, kind := Shapes.PAINT, top := -1.0) -> MeshInstance3D:
	return _put(place, Shapes.tube(on, radius, height, at, Shapes.finish(color, kind), top))


static func _loft(on: Node3D, place: Transform3D, rings: Array, color: Color, kind := Shapes.PAINT, sides := 12) -> MeshInstance3D:
	return _put(place, Shapes.loft(on, rings, Vector3.ZERO, Shapes.finish(color, kind), sides, 2))


static func _ring(on: Node3D, place: Transform3D, radius: float, thick: float, at: Vector3, tilt: Vector3, color: Color, kind := Shapes.PAINT) -> void:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - thick
	mesh.outer_radius = radius
	mesh.rings = 16
	mesh.ring_segments = 8
	var part := Shapes.add(on, mesh, at, Shapes.finish(color, kind))
	part.rotation = tilt
	_put(place, part)


# ---------- paper ----------
## A pile of books or magazines lying flat, none of them quite on top of the other.
static func books(on: Node3D, place: Transform3D, count: int, dice: RandomNumberGenerator, thin := false) -> void:
	var y := 0.0
	for i in count:
		var thick := dice.randf_range(0.004, 0.008) if thin else dice.randf_range(0.018, 0.045)
		var size := Vector3(dice.randf_range(0.14, 0.19) if not thin else 0.21, thick, dice.randf_range(0.2, 0.25) if not thin else 0.28)
		var turned := place * Transform3D(Basis(Vector3.UP, dice.randf_range(-0.35, 0.35)), Vector3(dice.randf_range(-0.015, 0.015), y + thick / 2, 0))
		var cover := Color.from_hsv(dice.randf(), dice.randf_range(0.1, 0.5), dice.randf_range(0.25, 0.75))
		_box(on, turned, size, Vector3.ZERO, cover)
		if not thin:
			_box(on, turned, size * Vector3(0.98, 0.8, 0.98), Vector3(0.004, 0, 0), PAPER)
		y += thick


static func papers(on: Node3D, place: Transform3D, count: int, dice: RandomNumberGenerator) -> void:
	for i in count:
		var turned := place * Transform3D(Basis(Vector3.UP, dice.randf_range(-0.6, 0.6)), Vector3(dice.randf_range(-0.05, 0.05), 0.002 + i * 0.0018, dice.randf_range(-0.04, 0.04)))
		_put(turned, Shapes.slab(on, Vector3(0.21, 0.0015, 0.297), Vector3.ZERO, PAPER.darkened(dice.randf() * 0.12)))


# ---------- kitchen ----------
static func mug(on: Node3D, place: Transform3D, color: Color) -> void:
	_tube(on, place, 0.036, 0.092, Vector3(0, 0.046, 0), color, Shapes.GLOSS, 0.04)
	_tube(on, place, 0.034, 0.003, Vector3(0, 0.092, 0), Color("35211a"))
	_ring(on, place, 0.026, 0.008, Vector3(0.045, 0.05, 0), Vector3(PI / 2, 0, 0), color, Shapes.GLOSS)


static func glass(on: Node3D, place: Transform3D) -> void:
	_tube(on, place, 0.028, 0.11, Vector3(0, 0.055, 0), Color("bccbd0"), Shapes.GLOSS, 0.034)


static func plate(on: Node3D, place: Transform3D, color := Color("e8e5dd")) -> void:
	_tube(on, place, 0.07, 0.014, Vector3(0, 0.007, 0), color, Shapes.GLOSS, 0.125)
	_tube(on, place, 0.08, 0.002, Vector3(0, 0.0145, 0), color.darkened(0.12), Shapes.GLOSS)


static func fruit_bowl(on: Node3D, place: Transform3D, dice: RandomNumberGenerator) -> void:
	_loft(on, place, [[0.0, 0.06, 0.06], [0.02, 0.09, 0.09], [0.06, 0.15, 0.15], [0.085, 0.165, 0.165]], Color("d9d3c6"), Shapes.GLOSS, 20)
	for i in 6:
		var fruit := _put(place, Shapes.ball(on, dice.randf_range(0.036, 0.044), Vector3(cos(i * 1.05) * 0.075, 0.105 + 0.02 * (i % 2), sin(i * 1.05) * 0.075),
			Shapes.finish([Color("c4661f"), Color("a3281f"), Color("8ba336"), Color("c98a22")][i % 4], Shapes.SKIN)))
		fruit.scale.y = 0.9
	for i in 2:  # and a couple of bananas
		var banana := _loft(on, place * Transform3D(Basis.from_euler(Vector3(0.3, 0.5 + i * 0.35, PI / 2 + 0.1)), Vector3(0.06, 0.155 + i * 0.012, 0.01)),
			[[-0.08, 0.008, 0.008, 0.03], [-0.05, 0.017, 0.017, 0.008], [0.0, 0.019, 0.019, 0], [0.05, 0.017, 0.017, 0.008], [0.085, 0.006, 0.006, 0.034]], Color("d3ad2f"), Shapes.SKIN, 8)
		banana.scale *= 1.1


static func kettle(on: Node3D, place: Transform3D) -> void:
	_tube(on, place, 0.085, 0.02, Vector3(0, 0.01, 0), BLACK)
	_loft(on, place, [[0.02, 0.08, 0.08], [0.06, 0.085, 0.085], [0.15, 0.072, 0.072], [0.2, 0.058, 0.058]], STEEL, Shapes.METAL, 20)
	_tube(on, place, 0.05, 0.02, Vector3(0, 0.21, 0), BLACK)
	_box(on, place, Vector3(0.025, 0.17, 0.03), Vector3(0.115, 0.14, 0), BLACK)
	_box(on, place, Vector3(0.07, 0.022, 0.03), Vector3(0.085, 0.215, 0), BLACK)
	_box(on, place * Transform3D(Basis(Vector3.BACK, 0.7), Vector3(-0.08, 0.175, 0)), Vector3(0.05, 0.022, 0.028), Vector3.ZERO, STEEL, Shapes.METAL)


static func toaster(on: Node3D, place: Transform3D) -> void:
	_box(on, place, Vector3(0.27, 0.17, 0.16), Vector3(0, 0.095, 0), Color("a7a39a"), Shapes.METAL, 0.035)
	for z: float in [-0.03, 0.03]:
		_box(on, place, Vector3(0.18, 0.006, 0.022), Vector3(0, 0.18, z), BLACK)
	_box(on, place, Vector3(0.012, 0.03, 0.03), Vector3(0.14, 0.12, 0), BLACK)
	for x: float in [-0.35, -0.55]:  # crumbs
		_box(on, place, Vector3(0.008, 0.004, 0.006), Vector3(x * 0.4, 0.002, 0.11 + x * 0.05), Color("9c6a35"))


static func knife_block(on: Node3D, place: Transform3D) -> void:
	var tilted := place * Transform3D(Basis(Vector3.RIGHT, 0.3), Vector3(0, 0.02, 0))
	_box(on, tilted, Vector3(0.1, 0.2, 0.13), Vector3(0, 0.1, 0), Color("6b4a30"), Shapes.WOOD)
	for i in 5:
		_box(on, tilted, Vector3(0.016, 0.09, 0.024), Vector3(-0.03 + (i % 3) * 0.03, 0.235, -0.035 + floorf(i / 3.0) * 0.06), BLACK)


static func paper_roll(on: Node3D, place: Transform3D) -> void:
	_tube(on, place, 0.075, 0.015, Vector3(0, 0.008, 0), Color("7b5a3c"), Shapes.WOOD)
	_tube(on, place, 0.058, 0.24, Vector3(0, 0.135, 0), Color("ece9e1"), Shapes.CLOTH)
	_tube(on, place, 0.008, 0.29, Vector3(0, 0.15, 0), Color("7b5a3c"))


static func bottle(on: Node3D, place: Transform3D, color: Color, tall := 0.26) -> void:
	_loft(on, place, [[0.0, 0.032, 0.032], [tall * 0.55, 0.033, 0.033], [tall * 0.72, 0.015, 0.015], [tall * 0.94, 0.012, 0.012]], color, Shapes.GLOSS, 14)
	_tube(on, place, 0.0145, 0.022, Vector3(0, tall * 0.97, 0), color.darkened(0.5))
	_tube(on, place, 0.0335, tall * 0.24, Vector3(0, tall * 0.3, 0), PAPER.darkened(0.1))


static func packet(on: Node3D, place: Transform3D, color: Color, size := Vector3(0.19, 0.28, 0.06)) -> void:
	_box(on, place, size, Vector3(0, size.y / 2, 0), color)
	_box(on, place, Vector3(size.x * 0.75, size.y * 0.22, size.z + 0.002), Vector3(0, size.y * 0.72, 0), PAPER)
	_box(on, place, Vector3(size.x * 0.5, size.y * 0.3, size.z + 0.002), Vector3(0.01, size.y * 0.33, 0), color.lightened(0.35))


static func jar(on: Node3D, place: Transform3D, color: Color) -> void:
	_tube(on, place, 0.045, 0.13, Vector3(0, 0.065, 0), color, Shapes.GLOSS)
	_tube(on, place, 0.047, 0.025, Vector3(0, 0.14, 0), Color("7b5a3c"), Shapes.WOOD)


static func chopping_board(on: Node3D, place: Transform3D) -> void:
	_box(on, place * Transform3D(Basis(Vector3.RIGHT, -0.2), Vector3.ZERO), Vector3(0.24, 0.36, 0.018), Vector3(0, 0.18, 0), Color("a37a4c"), Shapes.WOOD)


static func dish_rack(on: Node3D, place: Transform3D, dice: RandomNumberGenerator) -> void:
	_box(on, place, Vector3(0.4, 0.015, 0.3), Vector3(0, 0.01, 0), Color("cfd0cd"), Shapes.METAL)
	for z: float in [-0.145, 0.145]:
		_box(on, place, Vector3(0.4, 0.012, 0.01), Vector3(0, 0.1, z), STEEL, Shapes.METAL)
		for x: float in [-0.19, 0.0, 0.19]:
			_box(on, place, Vector3(0.01, 0.1, 0.01), Vector3(x, 0.055, z), STEEL, Shapes.METAL)
	for i in 5:
		var upright := place * Transform3D(Basis.from_euler(Vector3(0, 0, PI / 2 - 0.12 - dice.randf() * 0.1)), Vector3(-0.15 + i * 0.045, 0.14, 0))
		plate(on, upright, Color("e4e0d6") if i % 3 else Color("8ea6ad"))
	mug(on, place * Transform3D(Basis(Vector3.RIGHT, PI), Vector3(0.12, 0.11, 0.05)), Color("567085"))
	glass(on, place * Transform3D(Basis(Vector3.RIGHT, PI), Vector3(0.13, 0.13, -0.07)))


static func pan(on: Node3D, place: Transform3D, color: Color) -> void:
	_tube(on, place, 0.1, 0.045, Vector3(0, 0.023, 0), color, Shapes.PAINT, 0.12)
	_tube(on, place, 0.108, 0.003, Vector3(0, 0.0455, 0), color.darkened(0.5))
	_box(on, place, Vector3(0.18, 0.016, 0.026), Vector3(0.2, 0.045, 0), BLACK)


static func pot(on: Node3D, place: Transform3D, color: Color) -> void:
	_tube(on, place, 0.1, 0.12, Vector3(0, 0.06, 0), color, Shapes.GLOSS, 0.104)
	_loft(on, place, [[0.12, 0.106, 0.106], [0.135, 0.08, 0.08], [0.145, 0.03, 0.03]], color.darkened(0.15), Shapes.GLOSS, 20)
	_tube(on, place, 0.014, 0.025, Vector3(0, 0.155, 0), BLACK)
	for x: float in [-0.115, 0.115]:
		_box(on, place, Vector3(0.03, 0.018, 0.06), Vector3(x, 0.09, 0), color.darkened(0.3))


# ---------- gadgets ----------
static func phone(on: Node3D, place: Transform3D) -> void:
	_box(on, place, Vector3(0.072, 0.009, 0.15), Vector3(0, 0.005, 0), BLACK, Shapes.GLOSS)


static func remote(on: Node3D, place: Transform3D) -> void:
	_box(on, place, Vector3(0.045, 0.018, 0.17), Vector3(0, 0.009, 0), BLACK, Shapes.PAINT, 0.007)
	for i in 4:
		_box(on, place, Vector3(0.026, 0.004, 0.008), Vector3(0, 0.0185, -0.05 + i * 0.022), Color("6e7178"))


static func keyboard(on: Node3D, place: Transform3D) -> void:
	_box(on, place, Vector3(0.43, 0.018, 0.13), Vector3(0, 0.009, 0), Color("2b2d32"))
	for row in 5:
		_box(on, place, Vector3(0.41, 0.006, 0.018), Vector3(0, 0.02, -0.046 + row * 0.023), Color("4a4d55"))


static func mouse(on: Node3D, place: Transform3D) -> void:
	_box(on, place, Vector3(0.24, 0.003, 0.2), Vector3(0, 0.0015, 0), Color("24262b"), Shapes.CLOTH)
	_put(place, Shapes.ball(on, 0.05, Vector3(0.02, 0.012, 0.01), BLACK)).scale = Vector3(0.6, 0.45, 1.0)


static func headphones(on: Node3D, place: Transform3D) -> void:
	_ring(on, place, 0.095, 0.014, Vector3(0, 0.02, 0), Vector3.ZERO, BLACK)
	for x: float in [-0.085, 0.085]:
		_put(place, Shapes.ball(on, 0.042, Vector3(x, 0.035, 0.03), Shapes.finish(Color("2c2d31"), Shapes.CLOTH))).scale = Vector3(0.55, 0.85, 1)


static func controller(on: Node3D, place: Transform3D) -> void:
	_box(on, place, Vector3(0.1, 0.035, 0.06), Vector3(0, 0.02, 0), Color("dadbde"), Shapes.PAINT, 0.016)
	for x: float in [-1.0, 1.0]:
		var grip := _loft(on, place * Transform3D(Basis(Vector3.RIGHT, PI / 2 + 0.2), Vector3(x * 0.055, 0.02, -0.02)), [[0.0, 0.022, 0.02], [0.05, 0.02, 0.018, x * 0.01], [0.085, 0.012, 0.012, x * 0.018]], Color("dadbde"))
		grip.set_meta("grip", x)
		_tube(on, place, 0.011, 0.018, Vector3(x * 0.024, 0.043, 0.012), BLACK)


## A cable lying around, through points on the floor or a table.
static func cable(on: Node3D, place: Transform3D, points: PackedVector3Array, color := BLACK, thick := 0.0035) -> void:
	for i in points.size() - 1:
		var way := points[i + 1] - points[i]
		var part := _tube(on, Transform3D.IDENTITY, thick, way.length() + 0.004, Vector3.ZERO, color)
		part.mesh.radial_segments = 5
		part.transform = place * Transform3D(Basis(Quaternion(Vector3.UP, way.normalized())), (points[i] + points[i + 1]) / 2)


# ---------- cloth ----------
static func folded(on: Node3D, place: Transform3D, count: int, dice: RandomNumberGenerator) -> void:
	for i in count:
		var turned := place * Transform3D(Basis(Vector3.UP, dice.randf_range(-0.15, 0.15)), Vector3(dice.randf_range(-0.01, 0.01), 0.025 + i * 0.042, 0))
		var color := Color.from_hsv(dice.randf(), dice.randf_range(0.05, 0.45), dice.randf_range(0.3, 0.85))
		_put(turned, Shapes.cushion(on, Vector3(0.3, 0.055, 0.24), Vector3.ZERO, Shapes.finish(color, Shapes.CLOTH), 0.9))


## Clothes or a towel dropped in a heap.
static func heap(on: Node3D, place: Transform3D, wide: float, dice: RandomNumberGenerator, count := 4) -> void:
	for i in count:
		var color := Color.from_hsv(dice.randf(), dice.randf_range(0.05, 0.5), dice.randf_range(0.25, 0.85))
		var turned := place * Transform3D(Basis.from_euler(Vector3(dice.randf_range(-0.3, 0.3), dice.randf() * TAU, dice.randf_range(-0.3, 0.3))),
			Vector3(dice.randf_range(-0.2, 0.2) * wide, 0.05 + i * 0.045, dice.randf_range(-0.2, 0.2) * wide))
		_put(turned, Shapes.cushion(on, Vector3(wide * dice.randf_range(0.6, 0.9), 0.14, wide * dice.randf_range(0.4, 0.7)), Vector3.ZERO, Shapes.finish(color, Shapes.CLOTH), 0.1))


static func shoe(on: Node3D, place: Transform3D, color: Color, size := 1.0) -> void:
	var lying := place * Transform3D(Basis(Vector3.RIGHT, -PI / 2).scaled(Vector3.ONE * size), Vector3(0, 0.052 * size, 0))
	_loft(on, lying, [[-0.13, 0.028, 0.034, 0, 0.0, 2.6], [-0.09, 0.038, 0.05, 0, 0.004, 2.6], [-0.02, 0.036, 0.045, 0, 0.0, 2.6], [0.05, 0.044, 0.032, 0, -0.014, 2.6],
		[0.11, 0.044, 0.024, 0.004, -0.024, 2.6], [0.14, 0.03, 0.016, 0.006, -0.03, 2.6]], color, Shapes.CLOTH, 14)
	_loft(on, lying, [[-0.135, 0.032, 0.012, 0, -0.042, 3.0], [-0.02, 0.038, 0.012, 0, -0.042, 3.0], [0.06, 0.047, 0.012, 0, -0.042, 3.0], [0.145, 0.032, 0.012, 0.006, -0.04, 3.0]],
		Color("d8d5cc") if color.v < 0.5 else Color("4a4540"), Shapes.PAINT, 14)


static func pair_of_shoes(on: Node3D, place: Transform3D, color: Color, dice: RandomNumberGenerator, size := 1.0) -> void:
	shoe(on, place * Transform3D(Basis(Vector3.UP, dice.randf_range(-0.2, 0.05)), Vector3(-0.06, 0, dice.randf_range(-0.03, 0.03))), color, size)
	shoe(on, place * Transform3D(Basis(Vector3.UP, dice.randf_range(-0.05, 0.35)), Vector3(0.06, 0, dice.randf_range(-0.05, 0.05))), color, size)


# ---------- odds and ends ----------
static func frame(on: Node3D, place: Transform3D, dice: RandomNumberGenerator) -> void:
	var leaning := place * Transform3D(Basis(Vector3.RIGHT, -0.22), Vector3.ZERO)
	_box(on, leaning, Vector3(0.14, 0.19, 0.014), Vector3(0, 0.095, 0), Color("3a2a1f"), Shapes.WOOD)
	_box(on, leaning, Vector3(0.115, 0.165, 0.004), Vector3(0, 0.095, 0.007), PAPER)
	_box(on, leaning, Vector3(0.085, 0.12, 0.004), Vector3(0, 0.095, 0.0085), Color.from_hsv(dice.randf(), 0.25, 0.5))
	_put(leaning, Shapes.ball(on, 0.018, Vector3(-0.012, 0.11, 0.009), Color("b98a6c"))).scale.z = 0.2
	_put(leaning, Shapes.ball(on, 0.017, Vector3(0.02, 0.1, 0.009), Color("d5ab8d"))).scale.z = 0.2


static func candle(on: Node3D, place: Transform3D) -> void:
	_tube(on, place, 0.04, 0.075, Vector3(0, 0.038, 0), Color("c9b79c"), Shapes.GLOSS)
	_tube(on, place, 0.036, 0.004, Vector3(0, 0.076, 0), Color("ece3cd"))
	_tube(on, place, 0.0015, 0.014, Vector3(0, 0.084, 0), BLACK)


static func vase(on: Node3D, place: Transform3D, color: Color, tall := 0.24) -> void:
	_loft(on, place, [[0.0, 0.035, 0.035], [tall * 0.35, 0.065, 0.065], [tall * 0.7, 0.035, 0.035], [tall * 0.95, 0.028, 0.028], [tall, 0.036, 0.036]], color, Shapes.GLOSS, 18)


## A pot plant small enough for a shelf.
static func little_plant(on: Node3D, place: Transform3D, dice: RandomNumberGenerator) -> void:
	_tube(on, place, 0.04, 0.08, Vector3(0, 0.04, 0), Color("a9694a"), Shapes.PAINT, 0.052)
	_tube(on, place, 0.047, 0.004, Vector3(0, 0.079, 0), Color("2f2219"))
	for i in 11:
		leaf(on, place * Transform3D(Basis(Vector3.UP, i * 2.4), Vector3(0, 0.075, 0)), dice.randf_range(0.1, 0.19), 0.02, dice.randf_range(0.3, 1.1), Color("4f7a3f").lightened(dice.randf() * 0.15))


## A leaf that grows out of `place` and bends over towards +X. `droop` is how far it leans.
static func leaf(on: Node3D, place: Transform3D, long: float, wide: float, droop: float, color: Color) -> void:
	var rings := []
	for i in 5:
		var far := i / 4.0
		var lean := droop * (0.35 + 0.8 * far)
		rings.append([long * far * cos(lean * 0.75), wide * sin(PI * pow(far * 0.93 + 0.05, 0.75)) + 0.001, 0.0022, 0.0, long * far * sin(lean)])
	_loft(on, place * Transform3D(Basis(Vector3.UP, PI / 2), Vector3.ZERO), rings, color, Shapes.PAINT, 6)


static func cardboard_box(on: Node3D, place: Transform3D, size: Vector3, open := true) -> void:
	_box(on, place, size, Vector3(0, size.y / 2, 0), CARDBOARD, Shapes.PAINT, 0.006)
	_box(on, place, Vector3(0.05, size.y * 0.35, size.z + 0.003), Vector3(0, size.y * 0.825, 0), Color("c8b083"))
	if open:
		_box(on, place, Vector3(size.x - 0.02, 0.004, size.z - 0.02), Vector3(0, size.y, 0), CARDBOARD.darkened(0.6))
		for side: float in [-1.0, 1.0]:
			_box(on, place * Transform3D(Basis(Vector3.RIGHT, side * 0.75), Vector3(0, size.y, side * size.z / 2)), Vector3(size.x, 0.005, size.z * 0.45), Vector3(0, 0, side * size.z * 0.22), CARDBOARD.lightened(0.06))
			_box(on, place * Transform3D(Basis(Vector3.BACK, -side * 0.5), Vector3(side * size.x / 2, size.y, 0)), Vector3(size.x * 0.4, 0.005, size.z), Vector3(side * size.x * 0.2, 0, 0), CARDBOARD.lightened(0.03))


## A basket with odds and ends in it.
static func basket_of(on: Node3D, place: Transform3D, dice: RandomNumberGenerator) -> void:
	_tube(on, place, 0.13, 0.14, Vector3(0, 0.07, 0), Color("8f7049"), Shapes.CLOTH, 0.155)
	_tube(on, place, 0.157, 0.016, Vector3(0, 0.14, 0), Color("6f5434"), Shapes.CLOTH)
	for i in 4:
		packet(on, place * Transform3D(Basis.from_euler(Vector3(0.2, i * 1.5, 0.1)), Vector3(cos(i * 1.6) * 0.05, 0.05, sin(i * 1.6) * 0.05)),
			Color.from_hsv(dice.randf(), 0.5, 0.6), Vector3(0.08, dice.randf_range(0.14, 0.2), 0.03))
