extends "res://tests/house_test.gd"
## The window you watch and play in, used with a real mouse and keyboard as far as Godot can tell.

var spectator: Node3D


func prepare() -> void:
	await super()
	spectator = home.get_node("Spectator")
	home.outdoors.set_hour(14.0)


# ---------- hands on the mouse and keyboard ----------
func _mouse_to(at: Vector3) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = get_viewport().get_final_transform() * spectator.eye.unproject_position(at)
	motion.global_position = motion.position
	Input.parse_input_event(motion)
	await seconds(0.05)


func _button(which: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = which
	event.pressed = down
	event.position = get_viewport().get_final_transform() * get_viewport().get_mouse_position()
	event.global_position = event.position
	Input.parse_input_event(event)
	await seconds(0.05)


func _click(at: Vector3, from: Vector3) -> void:
	spectator.go_to(from, at)
	await _mouse_to(at)
	await _button(MOUSE_BUTTON_LEFT, true)
	await _button(MOUSE_BUTTON_LEFT, false)


func _drag(from: Vector3, to: Vector3, eye: Vector3) -> void:
	spectator.go_to(eye, from)
	await _mouse_to(from)
	await _button(MOUSE_BUTTON_LEFT, true)
	for i in 30:
		await _mouse_to(from.lerp(to, (i + 1) / 30.0))
	await seconds(0.5)
	await _button(MOUSE_BUTTON_LEFT, false)
	await seconds(0.3)


func _key(key: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = down
	Input.parse_input_event(event)
	await seconds(0.05)


func _press(key: Key) -> void:
	await _key(key, true)
	await _key(key, false)


## Press the button with this text in the panels.
func _push(text: String) -> void:
	for button: Button in spectator.panel.find_children("*", "Button", true, false):
		if button.text == text:
			button.pressed.emit()
			return
	check(false, "there is no button called '%s'" % text)


# ---------- using devices by hand ----------
func test_clicking_a_light_switches_it() -> void:
	var light: Node3D = home.light("kitchen", "ceiling")
	var was: bool = light.on
	await _click(light.global_position + Vector3(0, -0.2, 0), Vector3(12.5, 1.6, 7.2))
	equal(light.on, not was, "power")
	equal(times_heard("light_changed", {"room": "kitchen", "by": "manual"}), 1, "reports")


func test_clicking_a_door_opens_it() -> void:
	await _click(Vector3(6.45, 1.0, 4.5), Vector3(6.45, 1.6, 6.0))
	await seconds(1.5)
	check(home.door("bathroom").is_open(), "the bathroom door should be open")


func test_clicking_the_lock_turns_it() -> void:
	await _click(Vector3(0.0, 1.2, 5.81), Vector3(2.0, 1.6, 5.4))
	await seconds(1.0)
	check(not home.door("front").locked, "the front door should be unlocked")
	check(not home.door("front").is_open(), "but still shut")


func test_clicking_the_thermostat_feeder_and_doorbell() -> void:
	var mode: String = home.thermostat().mode
	await _click(home.thermostat().global_position, Vector3(5.6, 1.6, 6.0))
	check(home.thermostat().mode != mode, "the thermostat should change mode")
	home.feeder("kitchen").hopper = 100.0
	await _click(home.feeder("kitchen").global_position + Vector3(0, 0.4, 0), Vector3(12.0, 1.7, 9.2))
	equal(home.feeder("kitchen").hopper, 1500.0, "food in the feeder")
	await _click(home.doorbell().global_position, Vector3(-1.6, 1.5, 5.6))
	equal(times_heard("doorbell"), 1, "rings")


func test_clicking_a_stuck_roomba_frees_it() -> void:
	var rosie: Node3D = home.roomba("rosie")
	rosie.bin = 60.0
	await _click(rosie.robot.global_position + Vector3(0, 0.05, 0), Vector3(6.0, 2.2, 8.2))
	equal(rosie.bin, 0.0, "what is in the bin")


func test_walls_are_in_the_way() -> void:
	var light: Node3D = home.light("kitchen", "ceiling")
	var was: bool = light.on
	await _click(light.global_position + Vector3(0, -0.2, 0), Vector3(10.7, 1.6, 3.0))
	equal(light.on, was, "you can't reach through a wall")


# ---------- moving things ----------
func test_dragging_moves_furniture() -> void:
	var chair: Node3D = home.furniture("ChairNorthWest")
	var before: int = home.navigation.refresh()
	await _drag(Vector3(10.3, 0.45, 8.0), Vector3(9.0, 0.45, 7.2), Vector3(10.3, 6.0, 9.0))
	check(chair.global_position.distance_to(Vector3(9.0, 0, 7.2)) < 0.4, "the chair is at %s" % chair.global_position)
	equal(chair.global_position.y, 0.0, "height")
	check(home.navigation.refresh() > before, "whoever walks around should know about it")
	equal(spectator.hand.held, null, "in your hand")


func test_furniture_does_not_go_through_walls_or_other_furniture() -> void:
	var chair: Node3D = home.furniture("ChairNorthWest")
	await _drag(Vector3(10.3, 0.45, 8.0), Vector3(13.4, 0.45, 5.0), Vector3(10.3, 9.0, 6.0))
	equal(home.room_at(chair.global_position), "kitchen", "where the chair is")
	check(chair.global_position.z > 6.55, "it's inside the wall at %s" % chair.global_position)
	var table: Node3D = home.furniture("DiningTable")
	await _drag(chair.global_position + Vector3(0, 0.45, 0), table.global_position, Vector3(10.3, 9.0, 8.0))
	check(chair.global_position.distance_to(table.global_position) > 0.45, "it's inside the table")


func test_wheel_turns_what_you_hold() -> void:
	var chair: Node3D = home.furniture("ChairNorthWest")
	spectator.go_to(Vector3(10.3, 6.0, 9.0), Vector3(10.3, 0.45, 8.0))
	await _mouse_to(Vector3(10.3, 0.45, 8.0))
	await _button(MOUSE_BUTTON_LEFT, true)
	await _mouse_to(Vector3(9.2, 0.45, 7.4))
	await seconds(0.3)
	await _button(MOUSE_BUTTON_WHEEL_UP, true)
	await _button(MOUSE_BUTTON_LEFT, false)
	check(absf(rad_to_deg(chair.global_rotation.y)) > 5.0, "it should have turned")


func test_lamp_goes_with_its_table_and_stays_there() -> void:
	var lamp: Node3D = home.light("bedroom", "bedside")
	var table: Node3D = home.furniture("Nightstand")
	var apart := lamp.global_position - table.global_position
	await _drag(table.global_position + Vector3(0, 0.25, 0), Vector3(2.6, 0.25, 0.6), Vector3(4.6, 2.2, 0.6))
	check(table.global_position.x > 2.2, "the table is at %s" % table.global_position)
	check((lamp.global_position - table.global_position).distance_to(apart) < 0.02, "the lamp should be on it")
	var state: Dictionary = home.save_state()
	home.free()
	home = _open()
	home.restore(JSON.parse_string(JSON.stringify(state)))
	table = home.furniture("Nightstand")
	check(table.global_position.x > 2.2, "the table should still be there after a restart")
	check((home.light("bedroom", "bedside").global_position - table.global_position).distance_to(apart) < 0.02, "and so should the lamp")


func test_picking_somebody_up_and_putting_them_down() -> void:
	var cat: Node3D = home.welcome("cat", "Test", Vector3(3, 0, 8))
	await _drag(Vector3(3, 0.2, 8), Vector3(11, 0.2, 7.3), Vector3(6, 9.0, 9.0))
	equal(home.room_at(cat.global_position), "kitchen", "where the cat is")
	equal([cat.carried, cat.global_position.y], [false, 0.0], "on its own feet")


func test_carrying_a_ball_somewhere_else() -> void:
	var ball: RigidBody3D = home.drop("ball", Vector3(3, 0.12, 8))
	await seconds(1)
	await _drag(ball.global_position, Vector3(2.0, 0.1, 9.4), Vector3(3, 6.0, 9.5))
	await seconds(2)
	check(Vector2(ball.global_position.x - 2.0, ball.global_position.z - 9.4).length() < 1.2, "the ball is at %s" % ball.global_position)
	check(ball.global_position.y < 0.2, "it should have dropped to the floor")


func test_delete_removes_guests_and_clutter_but_not_the_house() -> void:
	var guest: Node3D = home.welcome("person", "Test", Vector3(3, 0, 8))
	guest.obedient = true
	spectator.go_to(Vector3(3, 5, 9.5), Vector3(3, 0.9, 8))
	await _mouse_to(Vector3(3, 0.9, 8))
	await _press(KEY_DELETE)
	await seconds(0.1)
	check(not is_instance_valid(guest), "the guest should be gone")
	await _mouse_to(Vector3(4.2, 0.5, 10.0))
	await _press(KEY_DELETE)
	await seconds(0.1)
	check(home.furniture("Couch") != null, "the couch stays")


func test_people_on_duty_can_not_be_deleted() -> void:
	var helper: Node3D = home.trouble.visitor_for("fire")
	helper.put_down(Vector3(3, 0, 8))
	spectator.go_to(Vector3(3, 5, 9.5), Vector3(3, 0.9, 8))
	await _mouse_to(Vector3(3, 0.9, 8))
	equal(spectator.hand.target, helper, "under the pointer")
	check(not "Delete" in spectator.hand.hint(), "it says you can: %s" % spectator.hand.hint())
	await _press(KEY_DELETE)
	await seconds(0.1)
	check(is_instance_valid(helper), "who is going to put the fire out now?")


# ---------- flying and walking ----------
func test_flying_around_goes_unnoticed() -> void:
	spectator.go_to(Vector3(4, 1.6, 9), Vector3(4, 1.4, 5))
	await _key(KEY_W, true)
	await seconds(1)
	await _key(KEY_W, false)
	check(spectator.eye.global_position.z < 7.5, "it should have moved to %s" % spectator.eye.global_position)
	await seconds(1)
	equal(times_heard("motion_detected"), 0, "nobody notices a ghost")


func test_walking_in_first_person() -> void:
	spectator.go_to(Vector3(8, 2, 5.4), Vector3(0, 2, 5.4))
	await _press(KEY_F)
	equal(spectator.walking, true, "in first person")
	await _key(KEY_W, true)
	await seconds(2)
	check(spectator.eye.global_position.x < 6.5, "you should have walked to %s" % spectator.eye.global_position)
	check(absf(spectator.eye.global_position.y - 1.62) < 0.05, "at eye height")
	equal(times_heard("motion_detected", {"room": "hall"}), 1, "sensors notice you")
	await seconds(8)
	await _key(KEY_W, false)
	check(spectator.eye.global_position.x > 0.2, "the front door is shut")
	await _press(KEY_F)
	equal(spectator.walking, false, "flying again")
	await seconds(30)
	equal(times_heard("motion_cleared", {"room": "hall"}), 1, "you are gone")


func test_your_body_is_for_the_cameras_only() -> void:
	spectator.go_to(Vector3(8, 2, 5.4), Vector3(0, 2, 5.4))
	await _press(KEY_F)
	var parts: Array[Node] = spectator.you.find_children("*", "VisualInstance3D", true, false)
	check(parts.size() > 5, "you have a body")
	for part: VisualInstance3D in parts:
		check(part.layers & spectator.eye.cull_mask == 0, "you'd see the inside of your own head")
		check(part.layers & home.camera("hall")._eye.cull_mask != 0, "cameras should see you")


# ---------- the panels ----------
func test_weather_time_and_speed() -> void:
	_push("Snow")
	equal(home.outdoors.weather, "snow", "weather")
	_push("Local weather")
	var back_to_normal := func() -> bool:
		home.outdoors.wait_for_change(0.0)
		return home.outdoors.weather != "snow"
	await until(back_to_normal, 2, "back to local weather")  # in winter that is snow too now and then
	spectator.panel.set_time(6.5)
	check(absf(home.outdoors.hour() - 6.5) < 0.01, "time is %s" % home.outdoors.hour())
	_push("20×")
	equal(Engine.time_scale, 20.0, "speed")
	_push("1×")
	equal([Engine.time_scale, Engine.physics_ticks_per_second], [1.0, 60], "normal speed")


func test_adding_people_pets_and_things() -> void:
	spectator.go_to(Vector3(4, 7, 11), Vector3(4, 0, 8.3))
	for kind: String in ["Person", "Dog", "Cat"]:
		_push(kind)
	equal(home.living().size(), 3, "guests")
	for guest: Node3D in home.living():
		equal(home.room_at(guest.global_position), "living_room", "where you're looking")
	var before := get_tree().get_nodes_in_group("loose").size()
	_push("Sock")
	equal(get_tree().get_nodes_in_group("loose").size(), before + 1, "loose things")


func test_everything_that_can_happen_has_a_button() -> void:
	for title: String in home.trouble.KINDS.values():
		_push(title)
	await seconds(1)
	check(not home.mains, "the power cut should have started")
	equal(home.living().size(), 3, "a courier, a burglar, and the courier before the parcel thief")


func test_commands_and_results_are_listed() -> void:
	await ask("set_light", {"room": "office", "power": true, "brightness": 80})
	await refusal("set_door", {"door": "garage", "open": true})
	var rows: Array[Node] = spectator.panel.log_rows()
	equal(rows.size(), 2, "rows")
	var texts := rows.map(func(row: Node) -> String: return " ".join(row.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)))
	check("set light" in texts[0] and "office" in texts[0] and "80" in texts[0], "what was asked: %s" % texts[0])
	check("online: true" in texts[0], "what came of it: %s" % texts[0])
	check("garage" in texts[1] and "There is no door" in texts[1], "why it was refused: %s" % texts[1])


func test_pictures_are_shown_next_to_their_command() -> void:
	home.command_started.emit("req_9", "camera_snapshot", {"camera": "kitchen"})
	home.command_finished.emit("req_9", {"ok": true, "result": {}, "picture": Image.create_empty(1024, 576, false, Image.FORMAT_RGB8)}, 90)
	await seconds(0.1)
	var pictures: Array[Node] = spectator.panel.log_rows()[0].find_children("*", "TextureRect", true, false)
	equal(pictures.size(), 1, "pictures in the row")


func test_list_of_commands_stays_short() -> void:
	for i in 100:
		await ask("get_home_status")
	await seconds(0.1)
	check(spectator.panel.log_rows().size() <= 60, "%d rows" % spectator.panel.log_rows().size())


func test_shows_whether_claude_is_there() -> void:
	var words: String = spectator.panel.connection_text()
	home.link.connection_changed.emit(true)
	check(spectator.panel.connection_text() != words, "it should say so when Claude connects")


func test_window_goes_easy_on_a_machine_without_a_graphics_card() -> void:
	for adapter: String in ["llvmpipe (LLVM 15.0.7, 256 bits)", "SwiftShader Device", "Microsoft Basic Render Driver"]:
		check(spectator.draws_in_software(adapter), "%s is software" % adapter)
	for adapter: String in ["NVIDIA GeForce RTX 3060", "Intel(R) UHD Graphics 620", "AMD Radeon RX 6600", "Apple M2"]:
		check(not spectator.draws_in_software(adapter), "%s is a graphics card" % adapter)


func test_low_graphics_cheapens_the_window_but_not_the_cameras() -> void:
	var window := get_viewport()
	var sun: DirectionalLight3D = home.outdoors.get("_sun")
	spectator.set_quality("low", false)
	equal(window.scaling_3d_scale, 0.75, "window pixels")
	equal(window.msaa_3d, Viewport.MSAA_DISABLED, "window smoothing")
	equal(Engine.max_fps, 30, "frame cap")
	check(not sun.shadow_enabled, "no sun shadow in the window")
	get_tree().call_group("sunlit", "for_picture", true)
	check(sun.shadow_enabled, "sun shadow while a picture is taken")
	get_tree().call_group("sunlit", "for_picture", false)
	check(not sun.shadow_enabled, "and off again")
	spectator.set_quality("high", false)
	equal(window.scaling_3d_scale, 1.0, "full pixels again")
	equal(Engine.max_fps, 0, "no cap")
	check(sun.shadow_enabled, "shadow back")


func test_low_graphics_turns_lamp_shadows_off_without_breaking_the_lamps() -> void:
	var bulbs: Array = home.find_children("*", "OmniLight3D", true, false) + home.find_children("*", "SpotLight3D", true, false)
	spectator.set_quality("low", false)
	check(get_viewport().positional_shadow_atlas_size > 0, "shadow memory stays, or lit things turn flat grey")
	check(bulbs.all(func(b: Light3D) -> bool: return not b.shadow_enabled), "no lamp shadows in the window")
	get_tree().call_group("sunlit", "for_picture", true)
	check(bulbs.any(func(b: Light3D) -> bool: return b.shadow_enabled), "lamp shadows while a picture is taken")
	get_tree().call_group("sunlit", "for_picture", false)
	spectator.set_quality("high", false)
	check(bulbs.any(func(b: Light3D) -> bool: return b.shadow_enabled), "lamp shadows back")


func test_low_graphics_takes_camera_pictures_more_cheaply() -> void:
	var camera: Node = home.camera("porch")
	var screen: SubViewport = camera.get("_screen")
	spectator.set_quality("low", false)
	equal(screen.msaa_3d, Viewport.MSAA_DISABLED, "camera smoothing")
	equal(camera.get("shadow_size"), 1024, "camera shadows")
	equal(screen.size, Vector2i(960, 540), "the picture is as big as ever")
	spectator.set_quality("high", false)
	equal(screen.msaa_3d, Viewport.MSAA_2X, "smoothing back")
	equal(camera.get("shadow_size"), 4096, "shadows back")


func test_low_graphics_only_shadows_the_lamps_in_the_room_being_photographed() -> void:
	spectator.set_quality("low", false)
	get_tree().call_group("sunlit", "for_picture", true, "kitchen")
	var shadowed := {}
	for lamp: Node in get_tree().get_nodes_in_group("sunlit"):
		if "room" in lamp and lamp.get("_bulb").shadow_enabled:
			shadowed[lamp.room] = true
	equal(shadowed.keys(), ["kitchen"], "rooms with lamp shadows")
	get_tree().call_group("sunlit", "for_picture", false, "")
	spectator.set_quality("high", false)
