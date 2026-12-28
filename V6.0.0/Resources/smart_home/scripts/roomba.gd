@tool
extends "res://scripts/device.gd"
## A robot vacuum and its dock. It plans on the map of the house and finds out about everything else by
## bumping into it. The node is the dock: on the floor, its back to a wall, facing +Z.

const Shapes := preload("res://scripts/shapes.gd")
const Layers := preload("res://scripts/layers.gd")
const SPEED := 0.32             # metres per second
const TURN := 3.0               # radians per second
const RADIUS := 0.17
const REACH := 0.22             # how far from its middle it picks things up
const BATTERY_PER_METRE := 0.15
const CHARGE_PER_SECOND := 0.05
const LOW := 15.0
const ENOUGH := 80.0
const BIN_PER_DIRT := 2.0
const RESTING_PLACE := Vector3(0, 0, 0.26)
const FOR_GOOD := INF

@export var id := ""
@export var color := Color("2c2e35")

var home: Node3D
var robot: CharacterBody3D
## docked, cleaning, returning, idle, stuck or out_of_battery.
var state := "docked"
var battery := 100.0
var bin := 0.0
var error := ""
## It broke off a job to recharge and will carry on by itself.
var will_resume := false
var bumps := 0

var _job := ""
var _todo := {}        # cells still to clean
var _total := 0
var _missed: Array[String] = []
var _way := PackedVector3Array()
var _avoid := {}       # cell -> when it can be tried again
var _tries := {}       # cell -> how often something kept it from getting there
var _wait := 0.0
var _backing := 0.0    # metres left to back away from what it bumped into
var _away := Vector3.ZERO
var _time := 0.0
var _lost_tries := 0
var _caught: Node3D
var _light: StandardMaterial3D


func _ready() -> void:
	Shapes.box(self, Vector3(0.3, 0.16, 0.06), Vector3(0, 0.08, 0.03), Color("17181c"))
	Shapes.box(self, Vector3(0.26, 0.015, 0.22), Vector3(0, 0.007, 0.16), Color("17181c"))
	robot = CharacterBody3D.new()
	robot.collision_layer = Layers.ROOMBAS
	robot.collision_mask = Layers.STRUCTURE | Layers.FURNITURE | Layers.DOORS | Layers.LIVING | Layers.ROOMBAS | Layers.LOOSE
	robot.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	add_child(robot)
	var shape := CollisionShape3D.new()
	shape.shape = CylinderShape3D.new()
	shape.shape.radius = RADIUS - 0.01
	shape.shape.height = 0.08
	shape.position.y = 0.06
	robot.add_child(shape)
	Shapes.tube(robot, RADIUS, 0.075, Vector3(0, 0.05, 0), color)
	Shapes.tube(robot, RADIUS - 0.012, 0.01, Vector3(0, 0.09, 0), color.lightened(0.18))
	Shapes.tube(robot, 0.045, 0.02, Vector3(0, 0.1, 0.03), Color("0d0e11"))
	Shapes.box(robot, Vector3(0.2, 0.03, 0.02), Vector3(0, 0.045, -RADIUS + 0.004), Color("0d0e11"))
	Shapes.weld(self)
	Shapes.weld(robot)
	_light = Shapes.paint(Color.WHITE, 2.0)
	Shapes.tube(robot, 0.016, 0.006, Vector3(0, 0.097, -0.07), _light)
	robot.top_level = true
	_park()


func _resting_place() -> Vector3:
	return to_global(RESTING_PLACE)


func _park() -> void:
	robot.global_transform = Transform3D(global_basis, _resting_place())
	state = "docked"


func status() -> Dictionary:
	return {"roomba": id, "state": state, "room": home.room_at(robot.global_position),
		"battery_percent": roundi(battery), "charging": state == "docked" and mains and battery < 100.0,
		"bin_percent": roundi(bin), "job": {"room": _job, "progress_percent": _progress()} if _job else null,
		"will_resume": will_resume, "error": error if error else null}


func _progress() -> int:
	return floori(100.0 * (_total - _todo.size()) / _total) if _total else 0


func save() -> Dictionary:
	return {"battery": battery, "bin": bin}


func put_back(saved: Dictionary) -> void:
	battery = saved.battery
	bin = saved.bin


# ---------- being told what to do ----------
func _why_not() -> String:
	if state in ["stuck", "out_of_battery"]:
		return "%s can't move: %s Someone has to go and help it." % [id.capitalize(), error]
	return ""


func clean(room_wanted: String) -> String:
	if _why_not():
		return _why_not()
	if bin >= 100.0:
		return "%s's bin is full. Someone has to empty it first." % id.capitalize()
	if battery <= LOW:
		return "%s's battery is too low to start (%d%%)." % [id.capitalize(), roundi(battery)]
	var there: Dictionary = home.navigation.reachable(robot.global_position)
	var cells := {}
	var found := {}
	for cell: Vector2i in there:
		var place: String = home.room_at(home.navigation.point_of(cell))
		if place == room_wanted or (room_wanted == "all" and place and not home.room(place).outdoors):
			cells[cell] = true
			found[place] = true
	if cells.is_empty():
		return "%s can't get to the %s. Is a door shut?" % [id.capitalize(), room_wanted.replace("_", " ")]
	_forget_job()
	_job = room_wanted
	_todo = cells
	_total = cells.size()
	for place in home.rooms():
		if room_wanted == "all" and not place.outdoors and not found.has(place.id):
			_missed.append(place.id)
	error = ""
	state = "cleaning"
	reported.emit("roomba_started", {"roomba": id, "room": room_wanted}, false)
	return ""


func stop() -> String:
	if _why_not():
		return _why_not()
	_forget_job()
	if state != "docked":
		state = "idle"
	return ""


func go_home() -> String:
	if _why_not():
		return _why_not()
	_forget_job()
	error = ""
	if state != "docked":
		state = "returning"
	return ""


func _forget_job() -> void:
	_job = ""
	_todo = {}
	_total = 0
	_missed = []
	_way.clear()
	_avoid = {}
	_tries = {}
	_lost_tries = 0
	_wait = 0.0
	will_resume = false


## Somebody comes over: empties the bin, clears the brush, and carries it home if it needs that.
func touch() -> void:
	bin = 0.0
	error = ""
	if is_instance_valid(_caught):
		_caught.free()
	_caught = null
	if state == "stuck":
		state = "cleaning" if _job else "idle"
	elif state in ["idle", "out_of_battery"]:
		_forget_job()
		_park()
	_way.clear()
	reported.emit("roomba_serviced", {"roomba": id}, false)


func touch_does() -> String:
	return "empty and untangle it"


# ---------- getting on with it ----------
func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_time += delta
	_show_light()
	if state == "docked":
		if mains:
			battery = minf(100.0, battery + CHARGE_PER_SECOND * delta)
		if will_resume and battery >= ENOUGH:
			will_resume = false
			state = "cleaning"
	elif state in ["cleaning", "returning"]:
		if _backing > 0.0:
			_backing -= SPEED * delta
			robot.move_and_collide(_away * SPEED * delta)
			return
		_wait -= delta
		if _wait <= 0.0:
			_work(delta)


func _show_light() -> void:
	var now := Color.WHITE
	if error:
		now = Color("ff3b30")
	elif state in ["cleaning", "returning"]:
		now = Color("35d07f")
	if _light.albedo_color != now:
		_light.albedo_color = now
		_light.emission = now


func _work(delta: float) -> void:
	if state == "cleaning":
		if battery <= LOW:
			will_resume = true
			state = "returning"
			_way.clear()
			reported.emit("roomba_recharging", {"roomba": id, "room": home.room_at(robot.global_position)}, false)
			return
		_pick_up()
		if state != "cleaning":
			return
		if _way.is_empty():
			_plan_next()
	elif _way.is_empty():
		_plan_home()
	if not _way.is_empty():
		_drive(delta)


func _cells_to_avoid() -> Dictionary:
	for cell: Vector2i in _avoid.keys():
		if _avoid[cell] < _time:
			_avoid.erase(cell)
	return _avoid


func _heading() -> Vector3:
	return -robot.global_basis.z


func _plan_next() -> void:
	if not _todo.is_empty():
		_way = home.navigation.to_closest(robot.global_position, _heading(), _todo, _cells_to_avoid())
		if not _way.is_empty():
			return
		if _avoid.values().any(func(until: float) -> bool: return until != FOR_GOOD):
			_wait = 1.0  # somebody is in the way: see whether they move
			return
	var cleaned := _progress()
	reported.emit("roomba_finished", {"roomba": id, "room": _job, "cleaned_percent": cleaned, "missed_rooms": _missed.duplicate()}, false)
	_forget_job()
	state = "returning"


func _plan_home() -> void:
	var place := _resting_place()
	if robot.global_position.distance_to(place) < 0.35:
		_park()
		reported.emit("roomba_docked", {"roomba": id}, false)
		return
	var goal := {home.navigation.cell_of(place): true}
	_way = home.navigation.to_closest(robot.global_position, _heading(), goal, _cells_to_avoid())
	if not _way.is_empty():
		return
	_lost_tries += 1
	_avoid.clear()
	_wait = 1.0
	if _lost_tries > 5:
		var here: String = home.room_at(robot.global_position).replace("_", " ")
		_forget_job()
		state = "idle"
		error = "It can't find the way back to its dock from the %s." % here
		reported.emit("roomba_lost", {"roomba": id, "room": here}, true)


func _drive(delta: float) -> void:
	var goal := _way[0]
	var to := Vector3(goal.x - robot.global_position.x, 0, goal.z - robot.global_position.z)
	if to.length() < 0.02:
		_way.remove_at(0)
		return
	var off := angle_difference(robot.rotation.y, atan2(-to.x, -to.z))
	robot.rotation.y += clampf(off, -TURN * delta, TURN * delta)
	if absf(off) > 0.35:
		return  # turn on the spot first
	var step := to.limit_length(SPEED * delta)
	var hit := robot.move_and_collide(step)
	robot.global_position.y = global_position.y
	battery = maxf(0.0, battery - step.length() * BATTERY_PER_METRE)
	if battery <= 0.0:
		_give_up("out_of_battery", "The battery is empty.", "roomba_out_of_battery")
	elif hit:
		_bump(hit)


func _bump(hit: KinematicCollision3D) -> void:
	bumps += 1
	var thing := hit.get_collider()
	if thing is RigidBody3D and thing.mass < 1.0:
		thing.apply_central_impulse(-hit.get_normal() * thing.mass * 1.2)
		_wait = 0.2
		return
	var alive: bool = thing is CharacterBody3D
	_wait = 1.0 if alive else 0.3
	_backing = 0.05
	_away = (hit.get_normal() * Vector3(1, 0, 1)).normalized()
	var target: Vector2i = home.navigation.cell_of(_way[-1])
	_tries[target] = _tries.get(target, 0) + 1
	if _tries[target] > 3:
		_todo.erase(target)
	_way.clear()
	# Its middle can't get any closer to that spot than its own radius.
	var spot: Vector2i = home.navigation.cell_of(hit.get_position())
	for x in range(-2, 3):
		for y in range(-2, 3):
			var cell := spot + Vector2i(x, y)
			var there: Vector3 = home.navigation.point_of(cell)
			if Vector2(there.x - hit.get_position().x, there.z - hit.get_position().z).length() > RADIUS + 0.04:
				continue
			_avoid[cell] = _time + 4.0 if alive else FOR_GOOD
			if not alive:
				_todo.erase(cell)


func _give_up(new_state: String, why: String, event: String) -> void:
	state = new_state
	error = why
	_way.clear()
	reported.emit(event, {"roomba": id, "room": home.room_at(robot.global_position)}, true)


func _pick_up() -> void:
	var at := robot.global_position
	for thing in get_tree().get_nodes_in_group("loose"):
		if thing.jams and Vector2(thing.global_position.x - at.x, thing.global_position.z - at.z).length() < 0.15 \
				and thing.global_position.y < 0.2:
			_caught = thing
			_give_up("stuck", "Something is caught in its brush.", "roomba_stuck")
			return
	var still_dirty := {}  # cells it may not cross off yet
	for litter in get_tree().get_nodes_in_group("dirt"):
		if litter.is_queued_for_deletion():
			continue
		if Vector2(litter.global_position.x - at.x, litter.global_position.z - at.z).length() > REACH:
			still_dirty[home.navigation.cell_of(litter.global_position)] = true
			continue
		if bin >= 100.0:
			_forget_job()
			state = "returning"
			error = "The bin is full."
			reported.emit("roomba_bin_full", {"roomba": id, "room": home.room_at(at)}, true)
			return
		litter.queue_free()
		bin = minf(100.0, bin + BIN_PER_DIRT)
	var here: Vector2i = home.navigation.cell_of(at)
	for x in range(-1, 2):
		for y in range(-1, 2):
			var cell := here + Vector2i(x, y)
			var there: Vector3 = home.navigation.point_of(cell)
			if not still_dirty.has(cell) and Vector2(there.x - at.x, there.z - at.z).length() < REACH:
				_todo.erase(cell)
