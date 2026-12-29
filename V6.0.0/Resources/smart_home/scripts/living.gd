@tool
extends CharacterBody3D
## A person or a pet. Residents decide for themselves what to do next. Nobody tells them to, and the
## home only finds out about them through its sensors and cameras.

const Shapes := preload("res://scripts/shapes.gd")
const Layers := preload("res://scripts/layers.gd")
const Person := preload("res://scripts/person.gd")
const Pet := preload("res://scripts/pet.gd")
const People := preload("res://scripts/people.gd")
const Navigation := preload("res://scripts/navigation.gd")
const HUNGER_PER_SECOND := 1.0 / 40.0
const MOST_DIRT := 60

## Colours for guests nobody described.
const SKINS := ["f1cfb5", "dba783", "b57a55", "8a5639", "5f3b27"]
const HAIRS := ["1e1712", "8f8f8f", "4a3020", "8c5a2e", "c9a25a", "7a2f1b"]
const SHIRTS := ["a8443d", "3d6ea8", "4b8a5c", "c79a3a", "7b5a96", "d6d2c6", "2f3a48"]
const TROUSERS := ["2b3345", "4b4238", "5d6470", "1f2024", "6a5a44"]
const FURS := {"dog": ["b5803f", "3b2b20", "d9c39a", "8a8178"], "cat": ["6d7078", "c98a4a", "2a2a2e", "e6dfd2"]}

signal tick(delta: float)

@export_enum("person", "dog", "cat") var kind := "person"
@export var title := ""
@export var skin := Color("c98f6b")
@export var hair := Color("3a2618")
@export var long_hair := false
@export var long_sleeves := true
@export var beard := false
@export var shirt := Color("3f6fa8")
@export var trousers := Color("2d3444")
@export var fur := Color("b07a45")
@export_range(0, 100) var hunger := 35.0

var home: Node3D
## More about how to look, such as {cap: Color}. People.dressed says what there is.
var extras := {}
## Stays put unless told where to go.
var obedient := false
## Somebody has picked them up.
var carried := false:
	set(value):
		carried = value
		interrupt()
## How fast they walk when nothing is the matter, in metres per second.
var pace := 0.95
## Runs away when a light comes on where they are.
var skittish := false
var scared := false
var pose := "stand":
	set(value):
		pose = value
		if _body:
			_body.pose = value

## How many points of the last way they walked were still ahead of them when they stopped.
var points_left := 0

var _body: Node3D
var _interruptions := 0
var _come_to := Vector3.INF
var _load: Node3D
var _spot := {}
var _floor := Vector3.ZERO
var _door_behind: Node3D
var _mud := 0
var _since_mud := 0.0


func _enter_tree() -> void:
	add_to_group("living")


func _ready() -> void:
	collision_layer = Layers.LIVING
	collision_mask = 0
	_body = Person.new() if is_person() else Pet.new()
	add_child(_body)
	if is_person():
		_body.build_person(_looks())
	else:
		_body.build_pet(kind == "cat", fur)
	var tall := 1.75 if is_person() else (0.35 if kind == "cat" else 0.6)
	var shape := CollisionShape3D.new()
	shape.shape = CylinderShape3D.new()
	shape.shape.radius = 0.2 if is_person() else 0.14
	shape.shape.height = tall
	shape.position.y = tall / 2
	add_child(shape)
	if not Engine.is_editor_hint():
		_live()


func _looks() -> Dictionary:
	return {"skin": skin, "hair": hair, "long_hair": long_hair, "long_sleeves": long_sleeves, "beard": beard,
		"shirt": shirt, "trousers": trousers}.merged(extras)


## Which of all the people they are.
func who() -> String:
	return People.who(_looks())


static func random_looks(kind: String) -> Dictionary:
	if kind != "person":
		return {"fur": Color(FURS[kind].pick_random())}
	var long := randf() < 0.5
	var skin := randi() % SKINS.size()
	var hair: String = HAIRS.pick_random() if skin < 2 else HAIRS[0 if randf() < 0.8 else 1]  # dark skin goes with black hair, or grey
	return {"skin": Color(SKINS[skin]), "hair": Color(hair), "long_hair": long, "beard": not long and randf() < 0.4,
		"long_sleeves": randf() < 0.6, "shirt": Color(SHIRTS.pick_random()), "trousers": Color(TROUSERS.pick_random())}


func is_person() -> bool:
	return kind == "person"


func walker() -> int:
	return Navigation.PERSON if is_person() else Navigation.ROBOT


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	hunger = minf(100.0, hunger + HUNGER_PER_SECOND * delta)
	tick.emit(delta)


## The home passes on what can be seen and heard in it.
func notice(event: String, data: Dictionary) -> void:
	if event == "doorbell" and kind == "dog":
		_come_to = home.doorbell().to_global(Vector3(-0.8, 0, -0.9))
		interrupt()
	elif event == "light_changed" and skittish and data.power and data.room == home.room_at(global_position):
		scared = true
		interrupt()


## Stop walking or waiting.
func interrupt() -> void:
	_interruptions += 1


# ---------- things they can do ----------
## Walk there, opening doors on the way. Returns whether they made it.
func walk_to(target: Vector3) -> bool:
	return await _walk([], target)


## Walk a way that is already known, such as a trail. Returns whether they made it to the end, and `points_left` says how
## much of it is left if they didn't.
func walk_along(way: PackedVector3Array) -> bool:
	return await _walk(way, Vector3.INF)


func _walk(way: PackedVector3Array, target: Vector3) -> bool:
	var before := _interruptions
	await _get_up()
	var finds_the_way := target != Vector3.INF
	if finds_the_way:
		way = home.navigation.path(global_position, target, walker())
	var version: int = home.navigation.version
	var speed := 2.4 if scared else (pace if is_person() else pace * 1.1)
	var look_again := 0.5
	var held_up := 0.0
	var arrived := not way.is_empty()
	while not way.is_empty():
		var delta: float = await tick
		if _interruptions != before:
			arrived = false
			break
		look_again -= delta
		if look_again <= 0.0 and finds_the_way:
			look_again = 0.5
			if home.navigation.refresh() != version:
				version = home.navigation.version
				way = home.navigation.path(global_position, target, walker())
				if way.is_empty():
					arrived = false
					break
		var door := _door_ahead(way)
		if door:
			_body.walking = 0.0
			held_up += delta
			if held_up > 6.0 or not door.try_handle():
				arrived = false
				break
			if not door.is_open():
				door.set_open(true, door.BY_HAND)
				_door_behind = door
			continue
		held_up = 0.0
		_leave_door_behind()
		_body.walking = speed
		_trail_mud(speed * delta)
		var to := way[0] - global_position
		to.y = 0.0
		while to.length() < 0.03 and way.size() > 1:
			way.remove_at(0)
			to = (way[0] - global_position) * Vector3(1, 0, 1)
		if to.length() < 0.03:
			break
		global_position += to.limit_length(speed * delta)
		global_position.y = home.ground(global_position)
		rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-10.0 * delta))
	_body.walking = 0.0
	points_left = way.size()
	return arrived


## The next door on the way that isn't open far enough, once they are close to it.
func _door_ahead(way: PackedVector3Array) -> Node3D:
	if not is_person():
		return null
	for door in home.doors():
		if door.is_clear():
			continue
		var middle: Vector3 = door.to_global(Vector3(door.width / 2, 0, 0))
		if middle.distance_to(global_position) > 1.0:
			continue
		var from := global_position
		for i in mini(3, way.size()):
			var nearest := Geometry3D.get_closest_point_to_segment(middle, from, way[i])
			if Vector2(nearest.x - middle.x, nearest.z - middle.z).length() < 0.4:
				return door
			from = way[i]
	return null


## Some people shut doors after themselves. Everybody shuts the bathroom's.
func _leave_door_behind() -> void:
	if _door_behind == null:
		return
	var middle: Vector3 = _door_behind.to_global(Vector3(_door_behind.width / 2, 0, 0))
	if middle.distance_to(global_position) > 1.15:
		if _door_behind.id == "bathroom" or _door_behind.has_lock or randf() < 0.3:
			_door_behind.set_open(false, _door_behind.BY_HAND)
		_door_behind = null


## Wet shoes and paws leave marks for a few steps.
func _trail_mud(step: float) -> void:
	var place: Node3D = home.room(home.room_at(global_position))
	if place == null or place.outdoors:
		_mud = 4 if home.outdoors.weather in ["rain", "storm", "snow"] else 0
	elif _mud > 0:
		_since_mud += step
		if _since_mud > 0.6:
			_since_mud = 0.0
			_mud -= 1
			home.add_dirt(global_position)


func stay(how_long: float) -> void:
	var before := _interruptions
	while how_long > 0.0 and _interruptions == before:
		how_long -= await tick


## Go and sit, lie or stand at one of a piece of furniture's spots. Returns whether they made it.
func use(piece: Node3D, index: int) -> bool:
	var spot: Dictionary = piece.spots[index]
	if is_instance_valid(spot.get("taken")):
		return false
	spot.taken = self
	var at := piece.to_global(spot.at)
	if not await walk_to(Vector3(at.x, 0, at.z)) or not is_instance_valid(piece):
		spot.erase("taken")
		return false
	at = piece.to_global(spot.at)
	_spot = spot
	_floor = global_position
	_body.seat = at.y
	pose = "busy" if spot.pose == "stand" else (spot.pose if is_person() else "rest")
	await _glide(at if spot.pose != "stand" else global_position, piece.global_rotation.y + spot.yaw + PI)
	return true


func _get_up() -> void:
	if pose == "stand" and _spot.is_empty():
		return
	pose = "stand"
	if not _spot.is_empty():
		_spot.erase("taken")
		_spot = {}
		if not carried:
			await _glide(_floor, rotation.y)


func _glide(to: Vector3, facing: float) -> void:
	var from := Vector2(global_position.x, global_position.z)
	var turned := rotation.y
	var part := 0.0
	while part < 1.0 and not carried:
		part = minf(1.0, part + (await tick) * 1.8)
		var here := from.lerp(Vector2(to.x, to.z), part)
		global_position = Vector3(here.x, home.ground(global_position), here.y)
		rotation.y = lerp_angle(turned, facing, part)


func face(point: Vector3) -> void:
	var to := point - global_position
	rotation.y = atan2(-to.x, -to.z)


## Hold something in both arms.
func carry(thing: RigidBody3D) -> void:
	_load = thing
	_load.freeze = true
	_load.reparent(_body, false)
	_load.position = Vector3(0, 1.08, -0.38)
	_body.carrying = true


## Put it on the floor beside them.
func let_go() -> void:
	if is_instance_valid(_load):
		_load.reparent(home)
		_load.global_position = to_global(Vector3(0.5, 0.14, 0))
		_load.freeze = false
	_load = null
	_body.carrying = false


## Be put down somewhere, by a big hand from above.
func put_down(at: Vector3) -> void:
	if not _spot.is_empty():
		_spot.erase("taken")
		_spot = {}
	pose = "stand"
	global_position = Vector3(at.x, home.ground(at), at.z)
	carried = false


# ---------- making up their minds ----------
func _live() -> void:
	while true:
		await tick
		if home == null or obedient or carried:
			continue
		if _come_to != Vector3.INF:
			var there := _come_to
			_come_to = Vector3.INF
			if await walk_to(there):
				face(home.doorbell().global_position)
				pose = "sit"
				await stay(randf_range(6, 15))
			continue
		if is_person():
			await _live_as_a_person()
		else:
			await _live_as_a_pet()


## How much somebody feels like it at this time of day.
func _appeal(what: String) -> float:
	var hour: float = home.outdoors.hour()
	var night := hour >= 22.5 or hour < 6.5
	var mealtime := (hour >= 6.5 and hour < 9.0) or (hour >= 12.0 and hour < 13.5) or (hour >= 17.5 and hour < 19.5)
	match what:
		"bed":
			return 60.0 if night else 0.2
		"couch":
			return 0.3 if night else (6.0 if hour >= 17.0 else 1.5)
		"armchair":
			return 0.1 if night else 1.0
		"office_chair":
			return 0.1 if night else (5.0 if hour >= 9.0 and hour < 17.0 else 0.6)
		"chair":
			return 0.1 if night else (1.5 if mealtime else 0.3)
		"counter", "sink_counter", "stove":
			return 0.1 if night else (2.0 if mealtime else 0.5)
		"basin":
			return 0.4 if night else 0.8
		"wander":
			return 0.5 if night else 2.5
	return 0.0


func _live_as_a_person() -> void:
	var choices := [[_appeal("wander"), null]]
	var sum: float = choices[0][0]
	for piece in get_tree().get_nodes_in_group("furniture"):
		if "spots" in piece and not piece.spots.is_empty() and _appeal(piece.kind) > 0.0:
			choices.append([_appeal(piece.kind), piece])
			sum += choices[-1][0]
	var pick := randf() * sum
	var chosen: Node3D = null
	for choice: Array in choices:
		pick -= choice[0]
		if pick <= 0.0:
			chosen = choice[1]
			break
	if chosen == null:
		await walk_to(_somewhere(false))
		await stay(randf_range(3, 15))
	elif await use(chosen, randi() % chosen.spots.size()):
		var how_long := {"lie": randf_range(900, 2400), "sit": randf_range(60, 240), "busy": randf_range(15, 45)}
		await stay(how_long[pose] if _appeal(chosen.kind) > 0.2 else 60.0)
	else:
		await stay(2)


func _live_as_a_pet() -> void:
	if hunger > 50.0:
		var bowl := _bowl_with_food()
		if bowl:
			await _eat_from(bowl)
			return
		var empty: Node3D = home.feeders().pick_random()
		if empty and randf() < 0.5 and await walk_to(empty.to_global(empty.bowl_offset() + Vector3(0, 0, 0.6))):
			face(empty.global_position)
			pose = "sit"  # waiting
			await stay(randf_range(8, 20))
			return
	var here: Node3D = home.room(home.room_at(global_position))
	var outside: bool = here == null or here.outdoors
	var mood := randf()
	if mood < 0.35 and hunger < 70.0 and not outside:
		var beds := get_tree().get_nodes_in_group("furniture").filter(func(f: Node) -> bool:
			return "kind" in f and (f.kind == "pet_bed" or f.kind in ["couch", "bed", "armchair"] and kind == "cat"))
		if not beds.is_empty():
			var bed: Node3D = beds.pick_random()
			if await use(bed, randi() % bed.spots.size()):
				await stay(randf_range(40, 160))
				return
	elif mood < 0.5:
		var people: Array = home.living().filter(func(l: Node) -> bool: return l.is_person())
		if not people.is_empty() and await walk_to(people.pick_random().global_position):
			pose = "sit"
			await stay(randf_range(5, 25))
			return
	elif mood < 0.6:
		if await _play():
			return
	elif mood < 0.8:
		if await walk_to(_somewhere(not outside)):
			await stay(randf_range(4, 20))
			return
	if await walk_to(_somewhere(outside)):
		_shed()
	await stay(randf_range(2, 12))


func _bowl_with_food() -> Node3D:
	for feeder: Node3D in home.feeders():
		if feeder.bowl > 1.0 and not home.navigation.path(global_position, feeder.to_global(Vector3(0, 0, 0.8)), walker()).is_empty():
			return feeder
	return null


func _eat_from(feeder: Node3D) -> void:
	var bowl := feeder.to_global(feeder.bowl_offset())
	if not await walk_to(feeder.to_global(feeder.bowl_offset() + Vector3(0, 0, 0.4))):
		return
	face(bowl)
	pose = "eat"
	var before := _interruptions
	while hunger > 5.0 and feeder.bowl > 0.0 and _interruptions == before and global_position.distance_to(bowl) < 1.0:
		hunger -= feeder.eat((await tick) * (2.0 if kind == "cat" else 5.0)) * 1.5
	pose = "stand"
	await stay(2)


## Chase something that rolls. Returns whether there was anything to chase.
func _play() -> bool:
	var toys := get_tree().get_nodes_in_group("loose").filter(func(l: Node3D) -> bool: return l.mass < 0.3 and not l.jams)
	if toys.is_empty():
		return false
	var toy: RigidBody3D = toys.pick_random()
	if not await walk_to(toy.global_position) or not is_instance_valid(toy):
		return false
	face(toy.global_position)
	if global_position.distance_to(toy.global_position) < 0.8:
		toy.apply_central_impulse((-global_basis.z + Vector3(randf_range(-0.5, 0.5), 0.4, 0)) * toy.mass * randf_range(1.0, 2.5))
	await stay(1.5)
	return true


func _shed() -> void:
	if randf() < 0.3 and get_tree().get_nodes_in_group("dirt").size() < MOST_DIRT:
		home.add_dirt(global_position)


func _somewhere(outside: bool) -> Vector3:
	var places: Array = home.rooms().filter(func(r: Node) -> bool: return r.outdoors == outside)
	return home.navigation.somewhere(places.pick_random(), walker())
