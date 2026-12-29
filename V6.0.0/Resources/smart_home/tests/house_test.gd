extends Node
## What every test gets: a house of its own, and ways to use it and check it.

var home: Node3D
var problems: Array[String] = []
var heard: Array[Dictionary] = []


## Residents move about as they please, so most tests are better off without them.
func prepare() -> void:
	home = _open()
	for somebody in home.living():
		somebody.free()
	await seconds(0.2)


func _open(scene := "main") -> Node3D:
	var house: Node3D = load("res://scenes/%s.tscn" % scene).instantiate()
	add_child(house)
	if scene == "forest":  # nobody has all evening, and most tests want people who do as expected
		house.trouble.crews.response = Vector2(20, 40)
		house.trouble.crews.kit_up = Vector2.ZERO
		for odds: String in ["pair_odds", "turn_odds", "rest_odds", "no_show_odds"]:
			house.set(odds, 0.0)
	house.happened.connect(func(event: String, data: Dictionary, alert: bool) -> void:
		heard.append({"event": event, "data": data, "alert": alert}))
	return house


# ---------- checking ----------
func check(fine: bool, what: String) -> void:
	if not fine:
		problems.append(what)


func equal(got: Variant, wanted: Variant, what := "") -> void:
	if typeof(got) != typeof(wanted) or got != wanted:
		problems.append("%s: got %s, wanted %s" % [what, got, wanted])


## How often something was reported, optionally only with this data.
func times_heard(event: String, data := {}) -> int:
	return heard.filter(func(h: Dictionary) -> bool:
		return h.event == event and data.keys().all(func(k: String) -> bool: return h.data.get(k) == data[k])).size()


# ---------- waiting ----------
func seconds(count: float) -> void:
	for i in ceili(count * Engine.physics_ticks_per_second / Engine.time_scale):
		await get_tree().physics_frame


## Wait until the condition holds. Records a problem if it doesn't in time.
func until(condition: Callable, limit: float, what: String) -> void:
	for i in ceili(limit * Engine.physics_ticks_per_second / Engine.time_scale):
		if condition.call():
			return
		await get_tree().physics_frame
	problems.append("%s: hadn't happened after %s seconds" % [what, limit])


# ---------- using the house the way Claude does ----------
func ask(action: String, args := {}) -> Dictionary:
	var answer: Dictionary = await home.execute(args.merged({"id": "test", "action": action}))
	if not answer.ok:
		problems.append("%s was refused: %s" % [action, answer.error])
		return {}
	return answer.result


func refusal(action: String, args := {}) -> String:
	var answer: Dictionary = await home.execute(args.merged({"id": "test", "action": action}))
	if answer.ok:
		problems.append("%s should have been refused, but answered %s" % [action, answer.result])
		return ""
	return answer.error
