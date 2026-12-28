extends "res://scripts/home.gd"
## A stretch of woodland with a trail through it, a lookout tower and cameras, watched like a home.

const Room := preload("res://scripts/room.gd")
const Camera := preload("res://scripts/security_camera.gd")

const PLACE := "Ryburn Woods, near Manchester, UK"
## The trail goes round through these.
const TRAIL: Array[Vector3] = [Vector3(-22, 0, 20), Vector3(-10, 0, 14), Vector3(-2, 0, 16), Vector3(10, 0, 12), Vector3(18, 0, 2),
	Vector3(12, 0, -10), Vector3(0, 0, -16), Vector3(-14, 0, -12), Vector3(-19, 0, 2), Vector3(-22, 0, 20)]
## Each camera's name, where its post stands and what it looks at.
const CAMERAS := {
	"trailhead": [Vector3(-23, 2.6, 24), Vector3(-17, 0, 17)],
	"footbridge": [Vector3(-7, 2.6, 19), Vector3(-1, 0, 15)],
	"creek": [Vector3(22, 2.6, 6), Vector3(15, 0, 0)],
	"campsite": [Vector3(3, 2.8, 8), Vector3(-2, 0, 1)],
	"north_trail": [Vector3(5, 2.6, -20), Vector3(-1, 0, -15)],
	"old_oak": [Vector3(-24, 2.6, -8), Vector3(-17, 0, -3)],
	"scout_tower": [Vector3(7.0, 6.2, -6.0), Vector3(14, 0, -12)],
}
const TOWER := Vector3(5, 0, -4)
const DECK := 4.6

var scout: Node3D

var _until_hiker := 5.0
var _seen_in := {}  # area -> when movement was last reported there


func _enter_tree() -> void:
	untouched = false  # the house's saved things are none of the woods' business
	var areas := _group("Rooms")
	var cameras_here := _group("Cameras")
	for id: String in CAMERAS:
		var post: Vector3 = CAMERAS[id][0]
		var at: Vector3 = CAMERAS[id][1]
		var area := Room.new()
		area.name = id.to_pascal_case()
		area.id = id
		area.outdoors = true
		area.bare = true
		area.size = Vector2(10, 10)
		area.position = at - Vector3(5, 0, 5)
		areas.add_child(area)
		var camera := Camera.new()
		camera.name = id.to_pascal_case() + "Camera"
		camera.id = id
		camera.room = id
		camera.position = post
		camera.rotation.y = atan2(post.x - at.x, post.z - at.z)
		camera.tilt = -rad_to_deg(atan((post.y - 0.6) / Vector2(at.x - post.x, at.z - post.z).length()))
		cameras_here.add_child(camera)
		if id != "scout_tower":
			Shapes.tube(self, 0.09, post.y, Vector3(post.x, post.y / 2, post.z), Color("4a3b2b"), 0.07)
	_build_trail()
	_build_trees()
	_build_tower()
	_build_camp()


func _ready() -> void:
	super()
	scout = welcome("person", "Ranger", TOWER + Vector3(0, DECK, 0), {"skin": Color("c99574"), "hair": Color("3b3530"), "long_hair": false,
		"beard": true, "long_sleeves": true, "shirt": Color("4d5a34"), "trousers": Color("3a3527"), "extras": {"cap": Color("2f3a22")}})
	scout.position.y = DECK
	_patrol()
	var eyes := get_node_or_null("Spectator")
	if eyes != null:
		eyes.go_to(Vector3(-6, 24, 34), Vector3(0, 0, -2))


func _group(called: String) -> Node3D:
	var group := Node3D.new()
	group.name = called
	add_child(group)
	return group


func _save() -> void:
	pass


func _get_home_status(args: Dictionary) -> Dictionary:
	var answer := super(args)
	if answer.ok:
		answer.result.location = PLACE
		answer.result.erase("mains_power")
	return answer


## Whoever turns up walks the trail. Anything added with the panel does too.
func welcome(kind: String, title: String, at: Vector3, looks := Living.random_looks(kind)) -> Node3D:
	var being := super(kind, title, at, looks)
	being.obedient = true
	if title == "Guest":
		hike(being)
	return being


func hike(hiker: Node3D) -> void:
	var start := 0
	for i in TRAIL.size():
		if TRAIL[i].distance_to(hiker.global_position) < TRAIL[start].distance_to(hiker.global_position):
			start = i
	for i in range(start, TRAIL.size()):
		if not is_instance_valid(hiker) or hiker.has_meta("down"):
			return
		await hiker.walk_to(TRAIL[i])
	if is_instance_valid(hiker) and not hiker.has_meta("down"):
		hiker.queue_free()


func new_hiker(from := 0) -> Node3D:
	var hiker := welcome("person", "Hiker", TRAIL[from])
	hike(hiker)
	return hiker


func hikers() -> Array:
	return living().filter(func(b: Node) -> bool: return b != scout and not b.has_meta("down") and not b.is_queued_for_deletion())


## The ranger watches from the tower, and now and then walks a round.
func _patrol() -> void:
	while is_instance_valid(scout) and not scout.has_meta("down"):
		await get_tree().create_timer(randf_range(60, 140), false, true).timeout
		if not is_instance_valid(scout) or scout.has_meta("down"):
			return
		scout.global_position = TOWER + Vector3(0, 0, 2.2)  # down the ladder
		for point: Vector3 in [TRAIL[3], TRAIL[4], TRAIL[5], TRAIL[6], TOWER + Vector3(0, 0, -2.5), TOWER + Vector3(0, 0, 2.2)]:
			if scout.has_meta("down"):
				return
			await scout.walk_to(point)
		if not scout.has_meta("down"):
			scout.global_position = TOWER + Vector3(0, DECK, 0)


func _physics_process(delta: float) -> void:
	_until_hiker -= delta
	if _until_hiker <= 0.0:
		var day: bool = outdoors.daylight() > 0.2
		_until_hiker = randf_range(40, 90) if day else randf_range(120, 300)
		if hikers().size() < 2:
			new_hiker()
	var now := Time.get_ticks_msec() / 1000.0
	var moving: Array = living().filter(func(b: Node) -> bool: return not b.has_meta("down") and b.global_position.y < 1.0)
	if trouble.creature.visible:
		moving.append(trouble.creature)
	for body: Node3D in moving:
		var area := room_at(body.global_position)
		if area and now - _seen_in.get(area, -100.0) > 45.0:
			_seen_in[area] = now
			report("motion_detected", {"room": area})


# ---------- the woods themselves ----------
func _build_trail() -> void:
	for i in TRAIL.size() - 1:
		var from := TRAIL[i]
		var to := TRAIL[i + 1]
		var piece := Shapes.slab(self, Vector3(1.7, 0.03, from.distance_to(to) + 0.9), (from + to) / 2 + Vector3(0, -0.035 + 0.001 * i, 0), Color("6b5339"))
		piece.rotation.y = atan2(to.x - from.x, to.z - from.z)
	# The footbridge over the creek.
	for i in 9:
		Shapes.box(self, Vector3(2.0, 0.06, 0.28), Vector3(-1.0, 0.02, 14.4 + i * 0.32), Color("5d4630"))
	Shapes.slab(self, Vector3(60, 0.02, 1.6), Vector3(0, -0.033, 15.7), Color("1d2b2c"))


func _near_trail(spot: Vector3, clear: float) -> bool:
	for i in TRAIL.size() - 1:
		if Geometry3D.get_closest_point_to_segment(spot, TRAIL[i], TRAIL[i + 1]).distance_to(spot) < clear:
			return true
	# Every camera can see what it is there to see.
	for id: String in CAMERAS:
		var post: Vector3 = CAMERAS[id][0] * Vector3(1, 0, 1)
		if Geometry3D.get_closest_point_to_segment(spot, post, CAMERAS[id][1]).distance_to(spot) < clear + 1.0:
			return true
	return spot.distance_to(TOWER) < 5.0 or spot.distance_to(Vector3(-2, 0, 1)) < 5.0


## Pines, hundreds of them, drawn all at once so slow computers can cope.
func _build_trees() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 13
	var places: Array[Transform3D] = []
	while places.size() < 420:
		var spot := Vector3(dice.randf_range(-36, 36), 0, dice.randf_range(-36, 36))
		if not _near_trail(spot, 2.2):
			places.append(Transform3D(Basis(Vector3.UP, dice.randf() * TAU).scaled(Vector3.ONE * dice.randf_range(0.7, 1.35)), spot))
	var bark := CylinderMesh.new()
	bark.bottom_radius = 0.18
	bark.top_radius = 0.08
	bark.height = 3.0
	bark.radial_segments = 7
	_plant(bark, Vector3(0, 1.5, 0), Color("3a2b1e"), places)
	for tier: Array in [[1.5, 2.2, 2.6], [1.15, 2.0, 3.8], [0.75, 1.7, 4.9]]:
		var needles := CylinderMesh.new()
		needles.bottom_radius = tier[0]
		needles.top_radius = 0.0
		needles.height = tier[1]
		needles.radial_segments = 9
		_plant(needles, Vector3(0, tier[2], 0), Color("1e3020"), places)


func _plant(mesh: Mesh, lift: Vector3, tint: Color, places: Array[Transform3D]) -> void:
	var look := StandardMaterial3D.new()
	look.albedo_color = tint
	look.roughness = 1.0
	mesh.surface_set_material(0, look)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = places.size()
	for i in places.size():
		many.set_instance_transform(i, places[i].translated_local(lift))
	var drawn := MultiMeshInstance3D.new()
	drawn.multimesh = many
	add_child(drawn)


func _build_tower() -> void:
	var wood := Color("5b4634")
	for x: float in [-1.4, 1.4]:
		for z: float in [-1.4, 1.4]:
			Shapes.box(self, Vector3(0.2, DECK + 2.2, 0.2), TOWER + Vector3(x, (DECK + 2.2) / 2, z), wood)
	Shapes.box(self, Vector3(3.2, 0.14, 3.2), TOWER + Vector3(0, DECK - 0.08, 0), wood)
	for side: float in [-1.5, 1.5]:
		Shapes.box(self, Vector3(3.1, 0.08, 0.08), TOWER + Vector3(0, DECK + 1.0, side), wood)
		Shapes.box(self, Vector3(0.08, 0.08, 3.1), TOWER + Vector3(side, DECK + 1.0, 0), wood)
	Shapes.box(self, Vector3(3.6, 0.12, 3.6), TOWER + Vector3(0, DECK + 2.3, 0), Color("2f2a26"))
	for i in 14:
		Shapes.box(self, Vector3(0.6, 0.05, 0.06), TOWER + Vector3(0, 0.3 + i * 0.32, 1.65), wood)
	_lamp(TOWER + Vector3(0, DECK + 2.0, 0), Color("ffc98a"), 7.0, 0.8)


func _build_camp() -> void:
	var at := Vector3(-2, 0, 1)
	for i in 8:
		Shapes.ball(self, 0.14, at + Vector3(cos(i * TAU / 8), 0.02, sin(i * TAU / 8)) * Vector3(0.55, 1, 0.55), Color("6d6a64"))
	var ember := Shapes.paint(Color("ff7a1a"), 1.0)
	ember.emission_enabled = true
	ember.emission = Color("ff5a10")
	ember.emission_energy_multiplier = 2.0
	Shapes.ball(self, 0.18, at + Vector3(0, 0.06, 0), ember)
	_lamp(at + Vector3(0, 0.7, 0), Color("ff8a3a"), 7.0, 1.6)
	var tent := PrismMesh.new()
	tent.size = Vector3(2.0, 1.3, 2.4)
	Shapes.add(self, tent, at + Vector3(-2.4, 0.65, -1.0), Shapes.paint(Color("8a3b24"))).rotation.y = 0.5


func _lamp(at: Vector3, color: Color, reach: float, energy: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = color
	lamp.omni_range = reach
	lamp.light_energy = energy
	add_child(lamp)
