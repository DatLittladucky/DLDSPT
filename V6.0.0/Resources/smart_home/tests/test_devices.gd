extends "res://tests/house_test.gd"

const Layers := preload("res://scripts/layers.gd")


func test_one_lamp_can_be_switched_alone() -> void:
	await ask("set_light", {"room": "bedroom", "power": false})
	var answer := await ask("set_light", {"room": "bedroom", "light": "bedside", "brightness": 30.0})
	equal(answer.lights.size(), 1, "lights in the answer")
	check(home.light("bedroom", "bedside").on, "the bedside lamp should be on")
	equal(home.light("bedroom", "bedside").brightness, 30, "brightness")
	check(not home.light("bedroom", "ceiling").on, "the ceiling light should have stayed off")


func test_all_lights_at_once() -> void:
	await ask("set_light", {"room": "all", "power": true})
	check(home.lights().all(func(l: Node) -> bool: return l.on), "every light should be on")
	await ask("set_light", {"room": "all", "power": false})
	check(home.lights().all(func(l: Node) -> bool: return not l.on), "every light should be off")


func test_locked_door_stays_shut() -> void:
	await ask("set_lock", {"door": "front", "locked": true})
	check("locked" in await refusal("set_door", {"door": "front", "open": true}), "should say it is locked")
	check(not home.door("front").is_open(), "the front door should still be shut")
	await ask("set_lock", {"door": "front", "locked": false})
	var answer := await ask("set_door", {"door": "front", "open": true})
	equal(answer, {"door": "front", "open": true, "locked": false}, "answer")
	check(home.door("front").is_clear(), "the front door should be wide open")


func test_open_door_cannot_be_locked() -> void:
	await ask("set_lock", {"door": "back", "locked": false})
	await ask("set_door", {"door": "back", "open": true})
	check("isn't closed" in await refusal("set_lock", {"door": "back", "locked": true}), "should say why")
	check(not home.door("back").locked, "the bolt can't be out")
	equal(times_heard("lock_jammed", {"door": "back"}), 1, "jams reported")


func test_inside_doors_have_no_lock() -> void:
	check("no lock" in await refusal("set_lock", {"door": "office", "locked": true}), "should say there is none")


func test_furniture_in_the_way_stops_a_door() -> void:
	await ask("set_door", {"door": "office", "open": false})
	home.furniture("DeskChair").global_position = Vector3(9.3, 0, 3.9)
	await seconds(0.1)
	check("in the way" in await refusal("set_door", {"door": "office", "open": true}), "should say what happened")
	check(home.door("office").angle < 70.0, "it can't have swung through the chair")


func test_closing_door_backs_off_from_somebody() -> void:
	await ask("set_door", {"door": "bedroom", "open": true})
	var somebody := StaticBody3D.new()
	somebody.collision_layer = Layers.LIVING
	preload("res://scripts/shapes.gd").collide(somebody, Vector3(0.4, 1.7, 0.4), Vector3(0, 0.85, 0))
	home.add_child(somebody)
	somebody.global_position = Vector3(4.05, 0, 4.4)
	await seconds(0.1)
	check("in the way" in await refusal("set_door", {"door": "bedroom", "open": false}), "should say what happened")
	await until(func() -> bool: return home.door("bedroom").is_clear(), 3, "the door opening again")


func test_power_cut_takes_out_what_runs_on_mains() -> void:
	await ask("set_light", {"room": "kitchen", "power": true})
	home.set_mains(false)
	await seconds(1)
	equal(times_heard("power_lost"), 1, "power cuts reported")
	check(not home.light("kitchen", "ceiling").is_lit(), "the kitchen should be dark")
	check("respond" in await refusal("set_light", {"room": "kitchen", "power": true}), "bulb without power")
	check("respond" in await refusal("set_door", {"door": "office", "open": true}), "door motor without power")
	check("offline" in await refusal("camera_snapshot", {"camera": "kitchen"}), "camera without power")
	check("respond" in await refusal("feed_pets", {"feeder": "kitchen"}), "feeder without power")
	await ask("set_lock", {"door": "front", "locked": true})  # has a battery
	home.set_mains(true)
	await seconds(1)
	check(home.light("kitchen", "ceiling").is_lit(), "the kitchen light should be back")


func test_feeder_moves_food_from_hopper_to_bowl() -> void:
	var feeder: Node = home.feeder("kitchen")
	var hopper: float = feeder.hopper
	var bowl: float = feeder.bowl
	var answer := await ask("feed_pets", {"feeder": "kitchen", "portions": 2.0})
	equal(feeder.hopper, hopper - 2 * feeder.PORTION, "hopper")
	equal(feeder.bowl, bowl + 2 * feeder.PORTION, "bowl")
	equal(answer.bowl_g, roundi(feeder.bowl), "bowl in the answer")


func test_empty_feeder_says_so() -> void:
	home.feeder("kitchen").hopper = 5.0
	check("empty" in await refusal("feed_pets", {"feeder": "kitchen"}), "should say it is empty")


func test_camera_turns_no_further_than_it_can() -> void:
	var answer := await ask("move_camera", {"camera": "hall", "pan": 40.0, "tilt": -10.0, "zoom": 3.0})
	equal([answer.pan, answer.tilt, answer.zoom], [40.0, -10.0, 3.0], "where it points")
	answer = await ask("move_camera", {"camera": "hall", "pan": 900.0, "zoom": 50.0})
	equal([answer.pan, answer.tilt, answer.zoom], [170.0, -10.0, 6.0], "limits")


func test_odd_arguments_are_refused() -> void:
	check("power" in await refusal("set_light", {"room": "kitchen", "power": "yes"}), "wrong type")
	check("colour" in await refusal("set_light", {"room": "kitchen", "colour": "red"}), "unknown setting")
	check("brightness" in await refusal("set_light", {"room": "kitchen", "brightness": 500.0}), "out of range")
	check("room" in await refusal("set_light", {"power": true}), "missing")
	check("portions" in await refusal("feed_pets", {"feeder": "kitchen", "portions": 0.0}), "too few")
	check("launch" in await refusal("launch"), "unknown command")


func test_outside_door_left_open_raises_an_alert() -> void:
	Engine.time_scale = 4.0
	await ask("set_lock", {"door": "back", "locked": false})
	await ask("set_door", {"door": "back", "open": true})
	await ask("set_door", {"door": "office", "open": true})
	await seconds(60)
	equal(times_heard("door_left_open"), 0, "too early to worry")
	await seconds(80)
	equal(times_heard("door_left_open", {"door": "back"}), 1, "alerts about the back door")
	equal(times_heard("door_left_open"), 1, "inside doors don't matter")


func test_app_or_by_hand_is_reported() -> void:
	await ask("set_lock", {"door": "back", "locked": false})
	home.light("hall", "west").touch()
	equal(times_heard("door_unlocked", {"door": "back", "by": "app"}), 1, "from the app")
	equal(times_heard("light_changed", {"room": "hall", "light": "west", "by": "manual"}), 1, "by hand")


func test_house_comes_back_the_way_it_was_left() -> void:
	check(home.untouched, "nobody has touched anything yet")
	await ask("set_light", {"room": "office", "light": "desk", "power": true, "brightness": 35.0, "color_temp_k": 5000.0})
	check(not home.untouched, "a command counts as touching it")
	await ask("set_lock", {"door": "front", "locked": true})
	await ask("set_thermostat", {"target_f": 64.0, "mode": "auto"})
	await ask("feed_pets", {"feeder": "kitchen", "portions": 1.0})
	await ask("move_camera", {"camera": "porch", "pan": 25.0, "night_vision": "on"})
	home.furniture("DeskChair").global_position = Vector3(12.5, 0, 2.0)
	# Through JSON and back, as it would be stored.
	var saved: Dictionary = JSON.parse_string(JSON.stringify(home.save_state()))
	var before := await ask("get_home_status")
	home.free()
	home = _open()
	home.restore(saved)
	await seconds(0.2)
	var after := await ask("get_home_status")
	for kind: String in ["lights", "doors", "cameras", "feeders", "thermostat"]:
		equal(after[kind], before[kind], kind)
	equal(home.furniture("DeskChair").global_position, Vector3(12.5, 0, 2.0), "the chair")
	check(home.untouched, "putting it back isn't touching it")


## A camera in front of a made-up view: a few bright spots in a dim room, `glow` times as bright as usual.
class CameraOnTheEdge extends "res://scripts/security_camera.gd":
	var glow := 1.0

	func _expose(_night: bool, exposure: float) -> Image:
		var image := Image.create(64, 36, false, Image.FORMAT_RGB8)
		for x in 64:
			var light := 1.0 - exp(-glow * exposure * pow((x + 1) / 64.0, 4.0))
			image.fill_rect(Rect2i(x, 0, 1, 36), Color(light, light, light))
		return image


func test_camera_exposure_follows_the_light_without_jumps() -> void:
	var eye := CameraOnTheEdge.new()
	home.add_child(eye)
	var before := -1.0
	var worst := 0.0
	for step in 100:
		eye.glow = 0.5 * pow(1.05, step)
		var shot: Dictionary = await eye.snapshot("off")
		var light: float = eye._mean_light(shot.image) * 255.0
		if before >= 0.0:
			worst = maxf(worst, absf(light - before))
		before = light
	check(worst < 3.0, "5%% more light changed the picture by %.1f levels" % worst)
	eye.free()
