extends Node3D
## The house itself. It finds its devices, carries out commands, and passes on what happens.
## This is the one source of truth: everything Claude is told is read from the scene as it is now.

signal happened(event: String, data: Dictionary, alert: bool)
signal command_started(id: String, action: String, args: Dictionary)
signal command_finished(id: String, error: String, picture: Image, milliseconds: int)

const JPEG_QUALITY := 0.85

## True until somebody changes something, so a saved house can still be put back.
var untouched := true

var _commands := {
	"get_home_status": _get_home_status,
	"set_light": _set_light,
	"set_door": _set_door,
	"camera_snapshot": _camera_snapshot,
}


func _ready() -> void:
	for device in get_tree().get_nodes_in_group("devices"):
		device.reported.connect(report)
		if "clock" in device:
			device.clock = time_text


func time_text() -> String:
	return Time.get_datetime_string_from_system(false, true)


func report(event: String, data: Dictionary, alert := false) -> void:
	happened.emit(event, data, alert)


func restore(_state: Dictionary) -> void:
	pass


## Devices of one kind, told apart by what only they have.
func _devices(property: String) -> Array[Node]:
	return get_tree().get_nodes_in_group("devices").filter(func(d: Node) -> bool: return property in d)


func lights() -> Array[Node]:
	return _devices("kelvin")


func doors() -> Array[Node]:
	return _devices("swing")


func cameras() -> Array[Node]:
	return _devices("night_vision")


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
		answer = _refuse("Unknown command '%s'." % action)
	var picture: Image = answer.get("picture")
	answer.erase("picture")
	command_finished.emit(id, answer.get("error", ""), picture, Time.get_ticks_msec() - started)
	return answer


func _done(result: Dictionary) -> Dictionary:
	return {"ok": true, "result": result}


func _refuse(why: String) -> Dictionary:
	return {"ok": false, "error": why}


## Check arguments against {name: type}. Returns what is wrong, or "".
func _check(args: Dictionary, types: Dictionary, required: Array) -> String:
	for key: String in required:
		if args.get(key) == null:
			return "'%s' is missing." % key
	for key: String in args:
		if not types.has(key):
			return "'%s' isn't something this command takes." % key
		var kind := typeof(args[key])
		if kind == TYPE_INT:
			kind = TYPE_FLOAT
		if kind != TYPE_NIL and kind != types[key]:
			return "'%s' has the wrong type." % key
	return ""


## The device whose `property` is `wanted`, or null.
func _find(among: Array[Node], property: String, wanted: Variant) -> Node:
	var name_wanted := str(wanted).to_lower().strip_edges().replace(" ", "_")
	for node in among:
		if node.get(property) == name_wanted:
			return node
	return null


func _names(among: Array[Node], property: String) -> String:
	var names := {}
	for node in among:
		names[node.get(property)] = true
	return ", ".join(names.keys())


func _no_such(what: String, wanted: Variant, among: Array[Node], property: String) -> Dictionary:
	return _refuse("There is no %s called '%s'. There is: %s." % [what, wanted, _names(among, property)])


func _get_home_status(_args: Dictionary) -> Dictionary:
	var status := {"time": time_text()}
	for kind: String in ["lights", "doors", "cameras"]:
		status[kind] = call(kind).map(func(d: Node) -> Dictionary: return d.status())
	return _done(status)


func _set_light(args: Dictionary) -> Dictionary:
	var wrong := _check(args, {"room": TYPE_STRING, "light": TYPE_STRING, "power": TYPE_BOOL,
		"brightness": TYPE_FLOAT, "color_temp_k": TYPE_FLOAT}, ["room"])
	if wrong:
		return _refuse(wrong)
	if _find(lights(), "room", args.room) == null:
		return _no_such("lit room", args.room, lights(), "room")
	var room := str(args.room).to_lower().strip_edges().replace(" ", "_")
	var here := lights().filter(func(l: Node) -> bool: return l.room == room)
	if args.get("light") != null:
		var one := _find(here, "id", args.light)
		if one == null:
			return _no_such("light in the %s" % room, args.light, here, "id")
		here = [one]
	untouched = false
	var problem := ""
	for i in range(here.size() - 1, -1, -1):  # all fade together: only the last one is waited for
		if i > 0:
			here[i].change(args.get("power"), args.get("brightness"), args.get("color_temp_k"), "app")
		else:
			problem = await here[i].change(args.get("power"), args.get("brightness"), args.get("color_temp_k"), "app")
	if problem:
		return _refuse(problem)
	return _done({"lights": here.map(func(l: Node) -> Dictionary: return l.status())})


func _set_door(args: Dictionary) -> Dictionary:
	var wrong := _check(args, {"door": TYPE_STRING, "open": TYPE_BOOL}, ["door", "open"])
	if wrong:
		return _refuse(wrong)
	var door := _find(doors(), "id", args.door)
	if door == null:
		return _no_such("door", args.door, doors(), "id")
	untouched = false
	var problem: String = await door.set_open(args.open, "app")
	return _refuse(problem) if problem else _done(door.status())


func _camera_snapshot(args: Dictionary) -> Dictionary:
	var wrong := _check(args, {"camera": TYPE_STRING, "night_vision": TYPE_STRING}, ["camera"])
	if wrong:
		return _refuse(wrong)
	var camera := _find(cameras(), "id", args.camera)
	if camera == null:
		return _no_such("camera", args.camera, cameras(), "id")
	var mode: String = args.night_vision if args.get("night_vision") != null else camera.night_vision
	if mode not in ["auto", "on", "off"]:
		return _refuse("night_vision must be auto, on or off.")
	var shot: Dictionary = await camera.snapshot(mode)
	if shot.has("error"):
		return _refuse(shot.error)
	var info: Dictionary = camera.status()
	info.night_vision = "on" if shot.night_vision else "off"
	info.time = time_text()
	var answer := _done(info)
	answer.jpeg = shot.image.save_jpg_to_buffer(JPEG_QUALITY)
	answer.picture = shot.image
	return answer
