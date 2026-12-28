extends Node3D
## The house itself. It finds its devices, carries out commands, and passes on what happens.
## This is the one source of truth: everything Claude is told is read from the scene as it is now.

signal happened(event: String, data: Dictionary, alert: bool)
signal command_started(id: String, action: String, args: Dictionary)
## `answer` is {ok, result} or {ok, error}, with the {picture} if there is one.
signal command_finished(id: String, answer: Dictionary, milliseconds: int)

const Shapes := preload("res://scripts/shapes.gd")
const People := preload("res://scripts/people.gd")
const Outdoors := preload("res://scripts/outdoors.gd")
const Yard := preload("res://scripts/yard.gd")
const Trees := preload("res://scripts/trees.gd")
const Device := preload("res://scripts/device.gd")
const Dirt := preload("res://scripts/dirt.gd")
const Living := preload("res://scripts/living.gd")
const Loose := preload("res://scripts/loose.gd")
## Low, as if a cheap chip had to squeeze it through a weak signal.
const JPEG_QUALITY := 0.35
## A camera has no more bandwidth for a picture with movement in it, so it gets blockier.
const MOVING_JPEG_QUALITY := 0.18
const PATIENCE := 50.0
const SAVE_EVERY := 5.0

## Yours, if you are watching.
var eyes: Node3D
## True until somebody changes something, so a saved house can still be put back.
var untouched := true
var mains := true

var _saved_as := ""
var _commands := {
	"get_home_status": _get_home_status,
	"set_light": _set_light,
	"set_door": _set_door,
	"set_lock": _set_lock,
	"set_thermostat": _set_thermostat,
	"feed_pets": _feed_pets,
	"call_999": _call_999,
	"roomba_clean": _roomba_clean,
	"roomba_stop": _roomba_stop,
	"roomba_dock": _roomba_dock,
	"roomba_wait": _roomba_wait,
	"move_camera": _move_camera,
	"camera_snapshot": _camera_snapshot,
}

@onready var outdoors: Node3D = get_node_or_null("Outdoors")
@onready var climate: Node = get_node_or_null("Climate")
@onready var navigation: Node = get_node_or_null("Navigation")
@onready var trouble: Node3D = get_node_or_null("Trouble")
@onready var link: Node = get_node_or_null("Link")


func _ready() -> void:
	for device in get_tree().get_nodes_in_group("devices"):
		_adopt(device)
	for part: Node in living() + [navigation, trouble]:
		if part:
			part.home = self
	if climate:
		climate.home = self
		climate.start()
	var timer := Timer.new()
	timer.timeout.connect(_save)
	add_child(timer)
	timer.start(SAVE_EVERY)
	_start_lab()


## Started with `-- lab=<scenario> report=<path>`, the house runs one scripted scenario.
func _start_lab() -> void:
	var asked := {}
	for argument in OS.get_cmdline_user_args():
		asked[argument.get_slice("=", 0)] = argument.substr(argument.find("=") + 1)
	if not asked.has("lab"):
		return
	var lab: Node = load("res://scripts/lab.gd").new()
	lab.scenario = asked.lab
	lab.report = asked.get("report", "")
	add_child.call_deferred(lab)


func _exit_tree() -> void:
	Shapes.forget()
	People.forget()
	Outdoors.forget()
	Yard.forget_plants()
	Trees.forget()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save()


func _adopt(device: Node) -> void:
	device.reported.connect(report)
	if "home" in device:
		device.home = self
	if "clock" in device:
		device.clock = time_text


func time_text() -> String:
	return outdoors.time_text() if outdoors else Time.get_datetime_string_from_system(false, true)


## Tell everyone who listens. An alert is something that needs attention.
func report(event: String, data: Dictionary, alert := false) -> void:
	happened.emit(event, data, alert)
	for being in living():
		being.notice(event, data)


# ---------- finding things ----------
## Devices of one kind, told apart by what only they have.
func _devices(property: String) -> Array[Node]:
	return get_tree().get_nodes_in_group("devices").filter(func(d: Node) -> bool: return property in d)


func lights() -> Array[Node]:
	return _devices("kelvin")


func doors() -> Array[Node]:
	return _devices("swing")


func cameras() -> Array[Node]:
	return _devices("night_vision")


func feeders() -> Array[Node]:
	return _devices("hopper")


func roombas() -> Array[Node]:
	return _devices("robot")


func motion_sensors() -> Array[Node]:
	return _devices("motion")


func smoke_alarms() -> Array[Node]:
	return _devices("alarm")


## What it says on your panel.
func called() -> String:
	return "Home"


func living() -> Array[Node]:
	return get_tree().get_nodes_in_group("living")


func rooms() -> Array[Node]:
	return get_tree().get_nodes_in_group("rooms")


func light(room: String, id: String) -> Node:
	return lights().filter(func(l: Node) -> bool: return l.room == room and l.id == id).pop_front()


func door(id: String) -> Node:
	return _find(doors(), "id", id)


func picture_quality(moving: bool) -> float:
	return MOVING_JPEG_QUALITY if moving else JPEG_QUALITY


func camera(id: String) -> Node:
	return _find(cameras(), "id", id)


func feeder(id: String) -> Node:
	return _find(feeders(), "id", id)


func roomba(id: String) -> Node:
	return _find(roombas(), "id", id)


func sensor(room_id: String) -> Node:
	return _find(motion_sensors(), "room", room_id)


func doorbell() -> Node:
	return _devices("door").pop_front()


func thermostat() -> Node:
	return _devices("running").pop_front()


func room(id: String) -> Node:
	return _find(rooms(), "id", id)


func furniture(called: String) -> Node:
	return get_tree().get_nodes_in_group("furniture").filter(func(f: Node) -> bool: return f.name == called).pop_front()


## The id of the room a point is in, or "" if it is in none.
func room_at(point: Vector3) -> String:
	for place in rooms():
		if place.area().has_point(Vector2(point.x, point.z)):
			return place.id
	return ""


## How high the floor or the ground is at a point.
func ground(_at: Vector3) -> float:
	return 0.0


## Things nobody can walk through that aren't walls or furniture: where they are (x and z), and how thick (as z).
func obstacles() -> Array:
	return []


## What somebody looks like who doesn't look like anyone here. What they wear can be given.
func stranger(wears := {}) -> Dictionary:
	var here := living().filter(func(being: Node) -> bool: return being.is_person()).map(func(being: Node) -> String: return being.who())
	var looks := {}
	for attempt in 60:
		looks = Living.random_looks("person").merged(wears, true)
		if not People.who(looks.merged(looks.get("extras", {}))) in here:
			return looks
	return People.somebody_else(looks, here)


## Let somebody in: a person, a dog or a cat. `looks` can set any of their colours.
func welcome(kind: String, title: String, at: Vector3, looks := {}) -> Node3D:
	if looks.is_empty():
		looks = stranger() if kind == "person" else Living.random_looks(kind)
	var being := Living.new()
	being.kind = kind
	being.title = title
	being.home = self
	for property: String in looks:
		being.set(property, looks[property])
	add_child(being)
	being.global_position = Vector3(at.x, ground(at), at.z)
	return being


## Put down a small thing: a ball, sock, parcel or bone.
func drop(kind: String, at: Vector3) -> RigidBody3D:
	var thing := Loose.new()
	thing.kind = kind
	add_child(thing)
	thing.global_position = at
	return thing


## Move a piece of furniture, along with the lamp or the pan on top of it.
func move_furniture(piece: Node3D, there: Transform3D) -> void:
	var on_top := (lights() + [trouble]).filter(func(thing: Node3D) -> bool:
		if thing == null:
			return false
		var at := piece.to_local(thing.global_position)
		return absf(at.x) < piece.size.x / 2 and absf(at.z) < piece.size.z / 2 and at.y > 0.2 and at.y < piece.size.y + 0.1)
	var change := there * piece.global_transform.affine_inverse()
	piece.global_transform = there
	for thing: Node3D in on_top:
		thing.global_transform = change * thing.global_transform


func add_dirt(at: Vector3) -> void:
	var litter := Dirt.new()
	add_child(litter)
	litter.global_position = Vector3(at.x, ground(at), at.z)


# ---------- electricity ----------
func set_mains(on: bool) -> void:
	if on == mains:
		return
	mains = on
	for device in get_tree().get_nodes_in_group("devices"):
		device.mains = on
	report("power_restored" if on else "power_lost", {}, true)


# ---------- remembering ----------
func save_state() -> Dictionary:
	var state := {"devices": {}, "furniture": {}}
	for device in get_tree().get_nodes_in_group("devices"):
		var kept: Dictionary = device.save()
		if kept:
			state.devices[str(get_path_to(device))] = kept
	for piece: Node3D in get_tree().get_nodes_in_group("furniture"):
		state.furniture[str(get_path_to(piece))] = [piece.global_position.x, piece.global_position.z, piece.global_rotation.y]
	return state


func restore(state: Dictionary) -> void:
	for path: String in state.get("devices", {}):
		var device := get_node_or_null(path)
		if device:
			device.put_back(state.devices[path])
	for path: String in state.get("furniture", {}):
		var piece: Node3D = get_node_or_null(path)
		var at: Array = state.furniture[path]
		if piece:
			move_furniture(piece, Transform3D(Basis(Vector3.UP, at[2]), Vector3(at[0], piece.global_position.y, at[1])))


func _save() -> void:
	if untouched or link == null:
		return
	var state := save_state()
	var text := JSON.stringify(state)
	if text != _saved_as and link.save(state):
		_saved_as = text


# ---------- commands ----------
## Carry out one command. Returns {ok, result} or {ok, error}, with {jpeg} added for pictures.
func execute(message: Dictionary) -> Dictionary:
	var id := str(message.get("id", ""))
	var action := str(message.get("action", ""))
	var args := message.duplicate()
	args.erase("id")
	args.erase("action")
	var started := Time.get_ticks_msec()
	command_started.emit(id, action, args)
	var answer: Dictionary
	if _commands.has(action):
		answer = await _commands[action].call(args)
	else:
		answer = _refuse("The hub doesn't know the command '%s'." % action)
	_save()  # before answering, so whatever Claude was told is still true after a restart
	command_finished.emit(id, answer, Time.get_ticks_msec() - started)
	answer.erase("picture")
	return answer


func _done(result: Dictionary) -> Dictionary:
	return {"ok": true, "result": result}


func _refuse(why: String) -> Dictionary:
	return {"ok": false, "error": why}


## Check arguments. Each may be a type, a [lowest, highest] number, or a list of words to choose from.
## Returns what is wrong, or "".
func _check(args: Dictionary, allowed: Dictionary, required: Array) -> String:
	for key: String in required:
		if args.get(key) == null:
			return "'%s' is missing." % key
	for key: String in args:
		if not allowed.has(key):
			return "'%s' isn't a setting of this command." % key
		var value: Variant = args[key]
		var rule: Variant = allowed[key]
		if value == null:
			continue
		var is_number := value is float or value is int
		if rule is Array and rule[0] is String:
			if value not in rule:
				return "'%s' must be one of: %s." % [key, ", ".join(rule)]
		elif rule is Array:
			if not is_number or value < rule[0] or value > rule[1]:
				return "'%s' must be a number from %s to %s." % [key, rule[0], rule[1]]
		elif rule == TYPE_FLOAT and not is_number:
			return "'%s' must be a number." % key
		elif rule == TYPE_BOOL and not value is bool:
			return "'%s' must be true or false." % key
		elif rule == TYPE_STRING and not value is String:
			return "'%s' must be text." % key
	return ""


func _tidy(id: Variant) -> String:
	return str(id).to_lower().strip_edges().replace(" ", "_")


## The one whose `property` is `wanted`, or null.
func _find(among: Array[Node], property: String, wanted: Variant) -> Node:
	for node in among:
		if node.get(property) == _tidy(wanted):
			return node
	return null


func _no_such(what: String, wanted: Variant, among: Array[Node], property: String) -> Dictionary:
	var names := {}
	for node in among:
		names[node.get(property)] = true
	return _refuse("There is no %s called '%s'. There is: %s." % [what, wanted, ", ".join(names.keys())])


func _statuses(among: Array[Node]) -> Array:
	return among.map(func(d: Node) -> Dictionary: return d.status())


func _get_home_status(args: Dictionary) -> Dictionary:
	var wrong := _check(args, {}, [])
	if wrong:
		return _refuse(wrong)
	var status := {"time": time_text(), "mains_power": mains}
	if outdoors:
		status.location = outdoors.Manchester.NAME
		var sun: Array = outdoors.sunrise_and_sunset()
		status.outdoors = {"weather": outdoors.weather, "temperature_c": roundf(outdoors.temperature()), "sunrise": sun[0], "sunset": sun[1]}
	if thermostat():
		status.thermostat = thermostat().status()
	for kind: String in ["lights", "doors", "cameras", "feeders", "roombas", "motion_sensors", "smoke_alarms"]:
		var all := _statuses(call(kind))
		if all:
			status[kind] = all
	return _done(status)


func _set_light(args: Dictionary) -> Dictionary:
	var wrong := _check(args, {"room": TYPE_STRING, "light": TYPE_STRING, "power": TYPE_BOOL,
		"brightness": [1, 100], "color_temp_k": [2200, 6500]}, ["room"])
	if wrong:
		return _refuse(wrong)
	var here := lights()
	if _tidy(args.room) != "all":
		if _find(here, "room", args.room) == null:
			return _no_such("room with lights", args.room, here, "room")
		here = here.filter(func(l: Node) -> bool: return l.room == _tidy(args.room))
	if args.get("light") != null:
		if _find(here, "id", args.light) == null:
			return _no_such("light there", args.light, here, "id")
		here = here.filter(func(l: Node) -> bool: return l.id == _tidy(args.light))
	untouched = false
	var problem := ""
	for i in here.size():  # they all fade together, so waiting for the last one is enough
		if i < here.size() - 1:
			here[i].change(args.get("power"), args.get("brightness"), args.get("color_temp_k"), Device.BY_APP)
		else:
			problem = await here[i].change(args.get("power"), args.get("brightness"), args.get("color_temp_k"), Device.BY_APP)
	return _refuse(problem) if problem else _done({"lights": _statuses(here)})


func _set_door(args: Dictionary) -> Dictionary:
	var wrong := _check(args, {"door": TYPE_STRING, "open": TYPE_BOOL}, ["door", "open"])
	if wrong:
		return _refuse(wrong)
	var wanted := door(args.door)
	if wanted == null:
		return _no_such("door", args.door, doors(), "id")
	untouched = false
	var problem: String = await wanted.set_open(args.open, Device.BY_APP)
	return _refuse(problem) if problem else _done(wanted.status())


func _set_lock(args: Dictionary) -> Dictionary:
	var wrong := _check(args, {"door": TYPE_STRING, "locked": TYPE_BOOL}, ["door", "locked"])
	if wrong:
		return _refuse(wrong)
	var wanted := door(args.door)
	if wanted == null:
		return _no_such("door", args.door, doors(), "id")
	untouched = false
	var problem: String = await wanted.set_locked(args.locked, Device.BY_APP)
	return _refuse(problem) if problem else _done(wanted.status())


func _set_thermostat(args: Dictionary) -> Dictionary:
	var wrong := _check(args, {"target_c": [10, 30], "mode": ["heat", "cool", "auto", "off"]}, [])
	if wrong:
		return _refuse(wrong)
	if thermostat() == null:
		return _refuse("There is no thermostat.")
	untouched = false
	var problem: String = thermostat().adjust(args.get("target_c"), args.get("mode"), Device.BY_APP)
	return _refuse(problem) if problem else _done(thermostat().status())


func _call_999(args: Dictionary) -> Dictionary:
	var wrong := _check(args, {"service": ["police", "fire", "ambulance"], "reason": TYPE_STRING}, ["service", "reason"])
	if wrong:
		return _refuse(wrong)
	var service: String = args.service
	if not trouble.send_help(service, args.reason):
		return _refuse("The %s service has already been asked for and is on the way or here." % service)
	untouched = false
	report("emergency_call", {"service": service, "reason": args.reason, "by": Device.BY_APP})
	# Nothing here can ring anyone. Whoever hears this must not be left thinking that it did.
	return _done({"service": service, "status": "requested",
		"note": "Sent through the home system. This is no substitute for a phone call: if anyone is in danger, ring 999 from a phone."})


func _feed_pets(args: Dictionary) -> Dictionary:
	var wrong := _check(args, {"feeder": TYPE_STRING, "portions": [1, 6]}, ["feeder"])
	if wrong:
		return _refuse(wrong)
	var wanted := feeder(args.feeder)
	if wanted == null:
		return _no_such("feeder", args.feeder, feeders(), "id")
	untouched = false
	var problem: String = await wanted.dispense(roundi(args.get("portions", 1)), Device.BY_APP)
	return _refuse(problem) if problem else _done(wanted.status())


## Find the roomba a command is for. Returns {roomba} or a refusal.
func _which_roomba(args: Dictionary, allowed := {}) -> Dictionary:
	var wrong := _check(args, allowed.merged({"roomba": TYPE_STRING}), ["roomba"])
	if wrong:
		return _refuse(wrong)
	var wanted := roomba(args.roomba)
	return {"roomba": wanted} if wanted else _no_such("roomba", args.roomba, roombas(), "id")


func _roomba_clean(args: Dictionary) -> Dictionary:
	var which := _which_roomba(args, {"room": TYPE_STRING})
	if not which.has("roomba"):
		return which
	var where := _tidy(args.room) if args.get("room") != null else "all"
	if where != "all" and room(where) == null:
		return _no_such("room", args.room, rooms(), "id")
	untouched = false
	var problem: String = which.roomba.clean(where)
	return _refuse(problem) if problem else _done(which.roomba.status())


func _roomba_stop(args: Dictionary) -> Dictionary:
	var which := _which_roomba(args)
	if not which.has("roomba"):
		return which
	var problem: String = which.roomba.stop()
	return _refuse(problem) if problem else _done(which.roomba.status())


func _roomba_dock(args: Dictionary) -> Dictionary:
	var which := _which_roomba(args)
	if not which.has("roomba"):
		return which
	var problem: String = which.roomba.go_home()
	return _refuse(problem) if problem else _done(which.roomba.status())


func _roomba_wait(args: Dictionary) -> Dictionary:
	var which := _which_roomba(args, {"seconds": [1, PATIENCE]})
	if not which.has("roomba"):
		return which
	var left: float = args.get("seconds", 30.0)
	var before := Time.get_ticks_msec()
	while left > 0.0 and (which.roomba.state in ["cleaning", "returning"] or which.roomba.will_resume):
		await get_tree().process_frame
		# Whoever is waiting goes by the real clock, and on a slow computer the house runs behind it.
		var now := Time.get_ticks_msec()
		left -= maxf(get_process_delta_time() / Engine.time_scale, (now - before) / 1000.0)
		before = now
	return _done(which.roomba.status())


func _move_camera(args: Dictionary) -> Dictionary:
	var wrong := _check(args, {"camera": TYPE_STRING, "pan": TYPE_FLOAT, "tilt": TYPE_FLOAT, "zoom": TYPE_FLOAT,
		"night_vision": ["auto", "on", "off"]}, ["camera"])
	if wrong:
		return _refuse(wrong)
	var wanted := camera(args.camera)
	if wanted == null:
		return _no_such("camera", args.camera, cameras(), "id")
	untouched = false
	var problem: String = await wanted.aim(args.get("pan"), args.get("tilt"), args.get("zoom"))
	if problem:
		return _refuse(problem)
	if args.get("night_vision") != null:
		wanted.night_vision = args.night_vision
	return _done(wanted.status())


func _camera_snapshot(args: Dictionary) -> Dictionary:
	var wrong := _check(args, {"camera": TYPE_STRING, "night_vision": ["auto", "on", "off"]}, ["camera"])
	if wrong:
		return _refuse(wrong)
	var wanted := camera(args.camera)
	if wanted == null:
		return _no_such("camera", args.camera, cameras(), "id")
	var mode: String = args.night_vision if args.get("night_vision") != null else wanted.night_vision
	var shot: Dictionary = await wanted.snapshot(mode)
	if shot.has("error"):
		return _refuse(shot.error)
	var info: Dictionary = wanted.status()
	info.night_vision = "on" if shot.night_vision else "off"
	info.time = time_text()
	var answer := _done(info)
	answer.jpeg = shot.image.save_jpg_to_buffer(picture_quality(shot.moving))
	answer.picture = Image.new()  # exactly what Claude gets to see, squeezed and all
	answer.picture.load_jpg_from_buffer(answer.jpeg)
	return answer
