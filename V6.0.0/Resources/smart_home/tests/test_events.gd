extends "res://tests/house_test.gd"
## Things nobody planned for.


func prepare() -> void:
	await super()
	Engine.time_scale = 3.0


func _strangers() -> Array:
	return home.living()


func test_delivery_rings_the_bell_and_leaves_a_parcel() -> void:
	home.trouble.start("delivery")
	await until(func() -> bool: return times_heard("doorbell") == 1, 120, "the doorbell")
	check(heard.filter(func(h: Dictionary) -> bool: return h.event == "doorbell")[0].alert, "a doorbell is worth telling")
	equal(_strangers().size(), 1, "somebody is at the door")
	equal(home.room_at(_strangers()[0].global_position), "porch", "where they are")
	await until(func() -> bool: return _strangers().is_empty(), 120, "the courier leaving")
	var parcels := get_tree().get_nodes_in_group("loose").filter(func(l: Node3D) -> bool: return l.kind == "parcel")
	equal(parcels.size(), 1, "parcels")
	equal(home.room_at(parcels[0].global_position), "porch", "where the parcel is")


func test_locks_keep_a_burglar_out() -> void:
	home.trouble.start("burglar")
	var got_in := [false]
	home.happened.connect(func(event: String, data: Dictionary, _alert: bool) -> void:
		if event == "motion_detected" and data.room not in ["backyard", "porch"]:
			got_in[0] = true)
	await until(func() -> bool: return _strangers().size() == 1, 5, "somebody showing up")
	await until(func() -> bool: return _strangers().is_empty(), 300, "giving up")
	check(not got_in[0], "every door was locked")
	check(times_heard("lock_tampered", {"door": "back"}) >= 1, "the lock should have noticed")
	check(times_heard("motion_detected", {"room": "backyard"}) >= 1, "the yard sensor should have noticed")


func test_unlocked_back_door_lets_a_burglar_in() -> void:
	await ask("set_lock", {"door": "back", "locked": false})
	home.trouble.start("burglar")
	await until(func() -> bool: return times_heard("motion_detected", {"room": "kitchen"}) >= 1, 120, "getting in")
	await until(func() -> bool: return _strangers().is_empty(), 400, "leaving again")


func test_light_coming_on_scares_a_burglar_off() -> void:
	await ask("set_lock", {"door": "back", "locked": false})
	home.trouble.start("burglar")
	await until(func() -> bool: return times_heard("motion_detected", {"room": "kitchen"}) >= 1, 120, "getting in")
	await ask("set_light", {"room": "kitchen", "power": true})
	await until(func() -> bool: return _strangers().is_empty(), 25, "running off")
	equal(times_heard("motion_detected", {"room": "living_room"}), 0, "got no further than the kitchen")


func test_dog_comes_to_the_door_when_the_bell_rings() -> void:
	var dog: Node3D = home.welcome("dog", "Test", Vector3(11, 0, 9.9))
	home.doorbell().touch()
	await until(func() -> bool: return home.room_at(dog.global_position) == "hall" and dog.global_position.x < 1.6, 40, "the dog at the front door")


func test_locking_up_mid_burglary_does_not_trap_the_simulation() -> void:
	await ask("set_lock", {"door": "back", "locked": false})
	home.trouble.start("burglar")
	await until(func() -> bool: return times_heard("motion_detected", {"room": "kitchen"}) >= 1, 120, "getting in")
	await seconds(8)
	home.door("back").close_at_once()
	home.door("back").locked = true
	await until(func() -> bool: return _strangers().is_empty(), 400, "letting themselves out")


func test_smoke_sets_off_the_alarm_and_airing_out_helps() -> void:
	home.trouble.start("smoke")
	await until(func() -> bool: return times_heard("smoke_alarm", {"room": "kitchen"}) == 1, 60, "the alarm")
	var status := await ask("get_home_status")
	equal(status.smoke_alarms, [{"room": "kitchen", "alarm": true}], "alarm in the status")
	await seconds(90)
	var stale: float = home.trouble.haze
	await seconds(30)
	var slow: float = stale - home.trouble.haze
	await ask("set_lock", {"door": "back", "locked": false})
	await ask("set_door", {"door": "back", "open": true})
	stale = home.trouble.haze
	await seconds(30)
	var fast: float = stale - home.trouble.haze
	check(fast > slow * 3.0 and slow > 0.0, "cleared %.2f shut and %.2f open" % [slow, fast])
	await until(func() -> bool: return times_heard("smoke_cleared", {"room": "kitchen"}) == 1, 300, "the all clear")


func test_power_cut_ends_after_a_while() -> void:
	home.trouble.start("power_cut")
	check(not home.mains, "the power should be out")
	await until(func() -> bool: return home.mains, 200, "the power coming back")


func test_mess_makes_dirt() -> void:
	var before := get_tree().get_nodes_in_group("dirt").size()
	home.trouble.start("mess")
	check(get_tree().get_nodes_in_group("dirt").size() >= before + 8, "there should be dirt to clean up")


func test_dropped_sock_is_on_the_floor() -> void:
	home.trouble.start("sock")
	await seconds(3)
	var socks := get_tree().get_nodes_in_group("loose").filter(func(l: Node3D) -> bool: return l.kind == "sock")
	check(socks.size() >= 1 and socks[-1].global_position.y < 0.1, "a sock on the floor")


func test_nobody_can_say_who_is_there_but_the_camera() -> void:
	home.trouble.start("delivery")
	await until(func() -> bool: return times_heard("doorbell") == 1, 120, "the doorbell")
	var told := str(await ask("get_home_status")) + str(heard)
	for word: String in ["courier", "delivery", "person", "burglar", "parcel"]:
		check(word not in told.to_lower(), "'%s' gives away what only a camera can show" % word)


func test_courier_rings_then_checks_their_phone() -> void:
	Engine.time_scale = 5.0
	home.trouble.start("delivery")
	var courier: Node3D = home.living()[0]
	var poses := {}
	var look := func() -> bool:
		if is_instance_valid(courier):
			poses[courier.pose] = courier._body.phone.visible
		return poses.has("phone")
	await until(look, 120, "looking at the phone")
	check(poses.has("reach"), "should reach for the bell first: %s" % [poses.keys()])
	check(poses.get("phone", false) and not poses.get("stand", true), "a phone in the hand only then: %s" % [poses])


func test_people_bend_forwards_to_look_at_things() -> void:
	const People := preload("res://scripts/people.gd")
	for model: String in People.MEN.keys() + People.WOMEN.keys():
		var person: Node3D = home.welcome("person", "Reader", Vector3(3, 0, 8.5), {"extras": {"model": model}})
		person.obedient = true
		for pose: String in ["phone", "busy", "stand"]:
			person.pose = pose
			await seconds(1.5)
			var head: Node3D = person._body._joints.head
			check(-head.global_basis.z.y < (-0.25 if pose != "stand" else 0.05), "%s, %s: looking %.2f up" % [model, pose, -head.global_basis.z.y])
			var lean: float = person._body._joints.trunk.global_basis.y.dot(-person.global_basis.z)
			check(lean > 0.01, "%s, %s: leaning %.2f forward" % [model, pose, lean])
			if pose == "phone":
				var seen: Vector3 = person.to_local(person._body.phone.global_position)
				var chin: float = person.to_local(head.global_position).y
				check(seen.y > chin * 0.6 and seen.y < chin * 0.9 and seen.z < -0.15, "%s: phone held at %s, chin at %.2f" % [model, seen, chin])
		person.free()


func test_calling_999_brings_them_to_the_door() -> void:
	var answer := await ask("call_999", {"service": "fire", "reason": "smoke in the kitchen"})
	equal(answer.service, "fire", "who was asked for")
	check("999" in answer.note, "it must say it is no substitute for a real call: %s" % answer)
	check("already" in await refusal("call_999", {"service": "fire", "reason": "again"}), "asking twice")
	await until(func() -> bool: return times_heard("emergency_vehicle_arrived", {"service": "fire"}) == 1, 90, "a fire engine")
	await until(func() -> bool: return times_heard("doorbell") == 1, 120, "a knock at the door")
	await until(func() -> bool: return _strangers().is_empty() and not home.has_node("Responder_fire"), 300, "them leaving")


func test_999_needs_a_service_and_a_reason() -> void:
	check("service" in await refusal("call_999", {"service": "coastguard", "reason": "x"}), "unknown service")
	check("reason" in await refusal("call_999", {"service": "police"}), "no reason")


func test_firefighters_get_in_past_a_locked_door_and_put_the_fire_out() -> void:
	await ask("set_lock", {"door": "front", "locked": true})
	home.trouble.start("smoke")
	await ask("call_999", {"service": "fire", "reason": "smoke in the kitchen"})
	await until(func() -> bool: return times_heard("emergency_help", {"service": "fire", "outcome": "fire_put_out"}) == 1, 200, "the fire going out")
	check(home.trouble.haze < 0.3, "the smoke should be clearing: %.2f" % home.trouble.haze)
	await until(func() -> bool: return not home.has_node("Responder_fire"), 300, "them leaving")
	check(home.door("front").locked, "and locking up behind them")


func test_police_catch_a_burglar() -> void:
	await ask("set_lock", {"door": "back", "locked": false})
	await ask("call_999", {"service": "police", "reason": "someone in the garden"})
	await until(func() -> bool: return times_heard("emergency_vehicle_arrived", {"service": "police"}) == 1, 90, "a police car")
	home.trouble.start("burglar")
	await until(func() -> bool: return times_heard("emergency_help", {"service": "police", "outcome": "intruder_arrested"}) == 1, 200, "an arrest")
	await get_tree().process_frame
	check(_strangers().all(func(s: Node) -> bool: return s.title != "Burglar"), "the burglar is gone")


func test_paramedic_comes_in_to_see_somebody() -> void:
	home.welcome("person", "Alex", home.navigation.somewhere(home.room("living_room"), 0))
	await ask("call_999", {"service": "ambulance", "reason": "someone fell"})
	await until(func() -> bool: return times_heard("emergency_help", {"service": "ambulance", "outcome": "patient_seen"}) == 1, 250, "the paramedic")


func test_a_patient_who_is_gone_does_not_hold_up_the_paramedic() -> void:
	var patient: Node3D = home.welcome("person", "Alex", home.navigation.somewhere(home.room("office"), 0))
	home.trouble.send_help("ambulance")
	await until(func() -> bool: return home.living().any(func(b: Node3D) -> bool: return b.title == "Paramedic" and home.room_at(b.global_position) not in ["", "porch"]), 150, "the paramedic coming in")
	patient.free()
	await until(func() -> bool: return not home.has_node("Responder_ambulance"), 150, "the ambulance leaving again")


func test_a_courier_copes_when_the_parcel_is_gone() -> void:
	home.trouble.start("delivery")
	await seconds(1.0)
	var courier: Node3D = home.living()[-1]
	courier._load.free()
	await until(func() -> bool: return times_heard("doorbell") == 1, 90, "the doorbell")
	check(not courier._body.carrying, "they still hold their arms as if they had it")


func test_whoever_comes_is_dressed_for_it() -> void:
	for service: Array in [["police", ["peaked", "vest", "leather"]], ["fire", ["helmet", "jacket", "leather"]], ["ambulance", ["long", "leather"]]]:
		var helper: Node3D = home.trouble.visitor_for(service[0])
		for part: String in service[1]:
			check(helper._body.wears(part), "%s without %s" % [service[0], part])
			if part == "leather" and helper._body.wears(part):
				var dye: Vector3 = helper._body._bones.get_node("leather").material_override.get_shader_parameter("dye")
				check(dye.length() < 0.15, "%s in brown shoes" % service[0])
		helper.free()
	home.trouble.start("burglar")
	check(home.living()[-1]._body.wears("hood"), "a burglar with their face on show")
