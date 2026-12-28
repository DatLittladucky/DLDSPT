extends "res://tests/house_test.gd"

const Layers := preload("res://scripts/layers.gd")
const Shapes := preload("res://scripts/shapes.gd")
const Loose := preload("res://scripts/loose.gd")
const LONG_ENOUGH := 1500.0


func prepare() -> void:
	await super()
	Engine.time_scale = 4.0
	for litter in get_tree().get_nodes_in_group("dirt") + get_tree().get_nodes_in_group("loose"):
		litter.free()
	for somebody in get_tree().get_nodes_in_group("living"):
		somebody.free()


func _state(id: String) -> String:
	return home.roomba(id).state


func _dirt_in(room: String) -> int:
	return get_tree().get_nodes_in_group("dirt").filter(func(d: Node3D) -> bool:
		return home.room_at(d.global_position) == room and not d.is_queued_for_deletion()).size()


func _drop(kind: String, at: Vector3) -> Node3D:
	var thing := Loose.new()
	thing.kind = kind
	home.add_child(thing)
	thing.global_position = at
	return thing


func _finished(id: String) -> void:
	await until(func() -> bool: return _state(id) == "docked" and not home.roomba(id).will_resume, LONG_ENOUGH, id + " finishing")


## Whether the robot is inside something solid, with a little slack.
func _inside_something(id: String) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = SphereShape3D.new()
	query.shape.radius = 0.1
	query.transform.origin = home.roomba(id).robot.global_position + Vector3(0, 0.12, 0)
	query.collision_mask = Layers.STRUCTURE | Layers.FURNITURE | Layers.LIVING
	return not home.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func test_cleans_a_room_and_goes_home() -> void:
	for at: Vector3 in [Vector3(9, 0, 7.5), Vector3(12.9, 0, 9.8), Vector3(9.4, 0, 10.6), Vector3(11.9, 0, 7.2)]:
		home.add_dirt(at)
	home.add_dirt(Vector3(2, 0, 8.5))
	var answer := await ask("roomba_clean", {"roomba": "rosie", "room": "kitchen"})
	equal(answer.state, "cleaning", "state")
	await seconds(40)
	check(_state("rosie") == "cleaning", "a room takes a while")
	await _finished("rosie")
	equal(_dirt_in("kitchen"), 0, "dirt left in the kitchen")
	equal(_dirt_in("living_room"), 1, "dirt left in the living room")
	check(home.roomba("rosie").bin > 0.0, "the dirt went into the bin")
	equal(times_heard("roomba_finished", {"roomba": "rosie", "room": "kitchen"}), 1, "reports of finishing")


func test_shut_door_keeps_it_out() -> void:
	home.door("office").close_at_once()
	check("door" in await refusal("roomba_clean", {"roomba": "dusty", "room": "office"}), "should suggest the door")


func test_goes_around_furniture_put_in_its_way() -> void:
	await ask("roomba_clean", {"roomba": "rosie", "room": "kitchen"})
	await seconds(30)
	var robot: Node3D = home.roomba("rosie").robot
	var chair: Node3D = home.furniture("DeskChair")
	chair.global_position = robot.global_position - robot.global_basis.z * 0.6
	for i in 3000:
		if _state("rosie") == "docked":
			break
		check(not _inside_something("rosie"), "drove into something at %s" % robot.global_position)
		await seconds(0.5)
	equal(_state("rosie"), "docked", "it should have finished")


func test_finds_a_parcel_by_bumping_into_it() -> void:
	var parcel := _drop("parcel", Vector3(12.4, 0.2, 9.6))
	await ask("roomba_clean", {"roomba": "rosie", "room": "kitchen"})
	await _finished("rosie")
	check(home.roomba("rosie").bumps > 0, "it should have bumped into the parcel")
	check(parcel.global_position.distance_to(Vector3(12.4, 0.2, 9.6)) < 0.5, "a parcel is too heavy to push far")


func test_rolls_a_ball_aside() -> void:
	var ball := _drop("ball", Vector3(12.4, 0.1, 9.6))
	await seconds(1)
	var start: Vector3 = ball.global_position
	await ask("roomba_clean", {"roomba": "rosie", "room": "kitchen"})
	await _finished("rosie")
	check(ball.global_position.distance_to(start) > 0.15, "the ball should have moved")


func test_sock_jams_it_until_somebody_helps() -> void:
	_drop("sock", Vector3(11.8, 0.05, 7.3))
	await ask("roomba_clean", {"roomba": "rosie", "room": "kitchen"})
	await until(func() -> bool: return _state("rosie") == "stuck", LONG_ENOUGH, "getting stuck")
	equal(heard.filter(func(h: Dictionary) -> bool: return h.event == "roomba_stuck" and h.alert).size(), 1, "alerts")
	check("brush" in await refusal("roomba_dock", {"roomba": "rosie"}), "should say what is wrong")
	home.roomba("rosie").touch("Alex")
	equal(_state("rosie"), "cleaning", "carries on where it was")
	await _finished("rosie")
	equal(get_tree().get_nodes_in_group("loose").size(), 0, "the sock was picked up")


func test_does_not_run_anyone_over() -> void:
	var somebody := CharacterBody3D.new()
	somebody.collision_layer = Layers.LIVING
	Shapes.collide(somebody, Vector3(0.4, 1.7, 0.4), Vector3(0, 0.85, 0))
	home.add_child(somebody)
	somebody.global_position = Vector3(12.5, 0, 9.4)
	await ask("roomba_clean", {"roomba": "rosie", "room": "kitchen"})
	for i in 3000:
		if _state("rosie") == "docked":
			break
		check(not _inside_something("rosie"), "ran into somebody")
		await seconds(0.5)
	equal(_state("rosie"), "docked", "it should have finished")


func test_recharges_and_then_finishes_the_job() -> void:
	var rosie: Node = home.roomba("rosie")
	rosie.battery = 16.0
	await ask("roomba_clean", {"roomba": "rosie", "room": "kitchen"})
	await until(func() -> bool: return rosie.will_resume and _state("rosie") == "docked", LONG_ENOUGH, "going back to charge")
	check(rosie.status().job.progress_percent < 100, "the job isn't done")
	rosie.battery = 90.0
	await seconds(2)
	equal(_state("rosie"), "cleaning", "back to work")
	await _finished("rosie")


func test_full_bin_ends_the_job() -> void:
	home.roomba("rosie").bin = 99.5
	for i in 12:
		home.add_dirt(Vector3(9.0 + i * 0.35, 0, 7.2))
	await ask("roomba_clean", {"roomba": "rosie", "room": "kitchen"})
	await until(func() -> bool: return times_heard("roomba_bin_full") == 1, LONG_ENOUGH, "filling up")
	await until(func() -> bool: return _state("rosie") == "docked", 300, "going home")
	check("bin" in await refusal("roomba_clean", {"roomba": "rosie", "room": "kitchen"}), "should ask to be emptied")
	home.roomba("rosie").touch("Alex")
	await ask("roomba_clean", {"roomba": "rosie", "room": "kitchen"})


func test_both_can_work_in_the_same_room() -> void:
	await ask("roomba_clean", {"roomba": "rosie", "room": "living_room"})
	await ask("roomba_clean", {"roomba": "dusty", "room": "living_room"})
	await _finished("rosie")
	await _finished("dusty")


func test_shut_in_a_room_it_asks_for_help() -> void:
	var dusty: Node = home.roomba("dusty")
	await ask("roomba_clean", {"roomba": "dusty", "room": "office"})
	await until(func() -> bool: return dusty.robot.global_position.z < 3.0, 600, "getting into the office")
	await ask("set_door", {"door": "office", "open": false})
	await until(func() -> bool: return times_heard("roomba_lost") == 1, LONG_ENOUGH, "noticing it can't get out")
	check("way back" in str(dusty.status().error), "should say what is wrong")
	await ask("set_door", {"door": "office", "open": true})
	await ask("roomba_dock", {"roomba": "dusty"})
	await until(func() -> bool: return _state("dusty") == "docked", 600, "getting home")
	equal(dusty.status().error, null, "all is well again")


func test_waiting_ends_when_it_is_done_or_time_is_up() -> void:
	await ask("roomba_clean", {"roomba": "rosie", "room": "kitchen"})
	var answer := await ask("roomba_wait", {"roomba": "rosie", "seconds": 5.0})
	equal(answer.state, "cleaning", "still going when time is up")
	await ask("roomba_dock", {"roomba": "rosie"})
	answer = await ask("roomba_wait", {"roomba": "rosie", "seconds": 50.0})
	equal(answer.state, "docked", "done")


func test_stop_means_stop() -> void:
	await ask("roomba_clean", {"roomba": "rosie", "room": "kitchen"})
	await seconds(20)
	var answer := await ask("roomba_stop", {"roomba": "rosie"})
	equal([answer.state, answer.job], ["idle", null], "answer")
	var at: Vector3 = home.roomba("rosie").robot.global_position
	await seconds(5)
	equal(home.roomba("rosie").robot.global_position, at, "it shouldn't move")


func test_whole_home() -> void:
	home.door("bathroom").close_at_once()
	Engine.time_scale = 6.0
	home.add_dirt(Vector3(1.0, 0, 5.2))
	home.add_dirt(Vector3(2.8, 0, 3.0))
	home.add_dirt(Vector3(12.0, 0, 3.4))
	var answer := await ask("roomba_clean", {"roomba": "rosie", "room": "all"})
	check(answer.job.room == "all", "job")
	await until(func() -> bool: return _state("rosie") == "docked" and not home.roomba("rosie").will_resume, 6000, "the whole home")
	equal(_dirt_in("hall") + _dirt_in("bedroom") + _dirt_in("office"), 0, "dirt left")
