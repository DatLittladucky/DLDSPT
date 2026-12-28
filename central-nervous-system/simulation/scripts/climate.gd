extends Node
## The air in every room. Heat leaks out through walls, pours out through open doors, spreads between
## rooms, and is added or taken away by whatever the thermostat has running.

## Seconds for a room to close most of the gap to its neighbour, by what separates them.
const THROUGH_OUTSIDE_WALL := 14400.0
const THROUGH_INSIDE_WALL := 6000.0
const THROUGH_OPENING := 400.0
const THROUGH_OUTSIDE_DOOR := 300.0
const HEATING := 0.5 / 60.0  # degrees F per second
const COOLING := 0.4 / 60.0

var home: Node3D
var _air := {}      # room -> degrees F
var _links := []    # [room, room or "" for outside, door or null]


func start() -> void:
	for room in home.rooms():
		if not room.outdoors:
			_air[room.id] = 69.5
	for wall in get_tree().get_nodes_in_group("walls"):
		var beside: Vector3 = wall.global_basis.z * 0.5
		for gap: Vector4 in wall.openings:
			if gap.z > 0.0:
				continue  # a window
			var middle: Vector3 = wall.to_global(Vector3((gap.x + gap.y) / 2, 0, 0))
			_connect(home.room_at(middle + beside), home.room_at(middle - beside), _door_near(middle))
		var center: Vector3 = wall.to_global(Vector3(wall.length / 2, 0, 0))
		var a: String = home.room_at(center + beside)
		var b: String = home.room_at(center - beside)
		if _air.has(a) and _air.has(b):
			_links.append([a, b, THROUGH_INSIDE_WALL, null])


func _connect(a: String, b: String, door: Node) -> void:
	if not _air.has(a):
		var swap := a
		a = b
		b = swap
	_links.append([a, b if _air.has(b) else "", THROUGH_OPENING if _air.has(b) else THROUGH_OUTSIDE_DOOR, door])


func _door_near(at: Vector3) -> Node:
	for door in home.doors():
		if door.global_transform.translated_local(Vector3(door.width / 2, 0, 0)).origin.distance_to(at) < 0.5:
			return door
	return null


## Degrees Fahrenheit in a room, or outside if it isn't one.
func temperature(room: String) -> float:
	return _air.get(room, home.outdoors.temperature())


func _physics_process(delta: float) -> void:
	var outside: float = home.outdoors.temperature()
	var change := {}
	for room: String in _air:
		change[room] = (outside - _air[room]) / THROUGH_OUTSIDE_WALL
	for link: Array in _links:
		var door: Node = link[3]
		if door != null and not door.is_open():
			continue
		var a: String = link[0]
		var b: String = link[1]
		var flow: float = ((_air[b] if b else outside) - _air[a]) / link[2]
		if door != null:
			flow *= door.angle / 95.0
		change[a] += flow
		if b:
			change[b] -= flow
	var running: String = home.thermostat().running if home.thermostat() else "idle"
	for room: String in _air:
		if running == "heating":
			change[room] += HEATING
		elif running == "cooling":
			change[room] -= COOLING
		_air[room] += change[room] * delta
