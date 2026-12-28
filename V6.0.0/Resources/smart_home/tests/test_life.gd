extends "res://tests/house_test.gd"
## People and pets, and what notices them.

const OFFICE := Vector3(11, 0, 3)
const HALL := Vector3(7, 0, 5.4)


func prepare() -> void:
	await super()
	home.free()
	home = _open()  # with everybody who lives there
	heard.clear()
	Engine.time_scale = 3.0
	seed(7)
	home.outdoors.set_hour(14.0)


func _empty_the_house() -> void:
	for somebody in home.living():
		somebody.free()


## Somebody without a will of their own.
func _somebody(kind: String, at: Vector3) -> Node3D:
	_empty_the_house()
	var being: Node3D = home.welcome(kind, "Test", at)
	being.obedient = true
	return being


func _indoors(being: Node3D) -> bool:
	var room: String = home.room_at(being.global_position)
	return room != "" and not home.room(room).outdoors


func test_sensor_notices_people_but_not_roombas() -> void:
	_empty_the_house()
	await seconds(30)
	await ask("roomba_clean", {"roomba": "dusty", "room": "hall"})
	await seconds(30)
	check(not home.sensor("hall").motion, "roombas are too cold to notice")
	await ask("roomba_dock", {"roomba": "dusty"})
	var alex := _somebody("person", HALL)
	await alex.walk_to(Vector3(3, 0, 5.4))
	check(home.sensor("hall").motion, "somebody walked through the hall")
	check(not home.sensor("bedroom").motion, "but not the bedroom")
	equal(times_heard("motion_detected", {"room": "hall"}), 1, "reports")


func test_sensor_settles_when_nobody_moves() -> void:
	var alex := _somebody("person", HALL)
	await alex.walk_to(Vector3(5, 0, 5.4))
	await seconds(35)
	check(not home.sensor("hall").motion, "standing still isn't motion")
	equal(times_heard("motion_cleared", {"room": "hall"}), 1, "reports")
	var status := await ask("get_home_status")
	var hall: Dictionary = status.motion_sensors.filter(func(m: Dictionary) -> bool: return m.room == "hall")[0]
	check(hall.last_motion != null, "but it remembers when")


func test_person_opens_the_door_on_the_way() -> void:
	home.door("office").close_at_once()
	var alex := _somebody("person", HALL)
	check(await alex.walk_to(OFFICE), "should get there")
	check(alex.global_position.distance_to(OFFICE) < 0.3, "ended up at %s" % alex.global_position)
	equal(times_heard("door_opened", {"door": "office", "by": "manual"}), 1, "door reports")


func test_locked_door_keeps_people_in() -> void:
	var alex := _somebody("person", HALL)
	check(not await alex.walk_to(home.room("porch").center()), "the front door is locked")
	check(_indoors(alex), "ended up at %s" % alex.global_position)


func test_person_sits_down_and_gets_up() -> void:
	var alex := _somebody("person", HALL)
	var couch: Node3D = home.furniture("Couch")
	check(await alex.use(couch, 1), "should reach the couch")
	equal(alex.pose, "sit", "pose")
	check(alex.global_position.distance_to(couch.global_position) < 0.5, "should be on the couch")
	check(not await _somebody_else().use(couch, 1), "that seat is taken")
	check(await alex.walk_to(HALL), "should get up again")
	equal(alex.pose, "stand", "pose")
	check(alex.global_position.distance_to(HALL) < 0.3, "should be back in the hall")


func _somebody_else() -> Node3D:
	var other: Node3D = home.welcome("person", "Other", Vector3(5, 0, 5.4))
	other.obedient = true
	return other


func test_hungry_dog_finds_its_food() -> void:
	_empty_the_house()
	var dog: Node3D = home.welcome("dog", "Test", Vector3(3, 0, 8))
	dog.hunger = 90.0
	home.feeder("living_room").bowl = 0.0
	home.feeder("kitchen").bowl = 0.0
	await seconds(60)
	await ask("feed_pets", {"feeder": "kitchen", "portions": 2.0})
	await until(func() -> bool: return home.feeder("kitchen").bowl < 1.0, 300, "the bowl being emptied")
	check(dog.hunger < 60.0, "hunger is %d" % dog.hunger)


func test_dog_cannot_eat_through_a_shut_door() -> void:
	_empty_the_house()
	home.door("bedroom").close_at_once()
	var dog: Node3D = home.welcome("dog", "Test", Vector3(3, 0, 3))
	dog.hunger = 90.0
	home.feeder("kitchen").bowl = 50.0
	await seconds(200)
	equal(home.feeder("kitchen").bowl, 50.0, "food in the bowl")
	equal(home.room_at(dog.global_position), "bedroom", "where the dog is")


func test_pets_only_get_out_through_an_open_door() -> void:
	_empty_the_house()
	var dog: Node3D = home.welcome("dog", "Test", Vector3(3, 0, 8))
	for i in 300:
		await seconds(3)
		if not _indoors(dog):
			check(false, "it got out through a shut door at %s" % dog.global_position)
			return
	await ask("set_lock", {"door": "front", "locked": false})
	await ask("set_door", {"door": "front", "open": true})
	await until(func() -> bool: return not _indoors(dog), 1800, "the dog slipping out")


func test_life_goes_on_for_an_hour() -> void:
	Engine.time_scale = 6.0
	var visited := {}
	var poses := {}
	for i in 1200:
		await seconds(3)
		for being: Node3D in home.living():
			visited.get_or_add(being.title, {})[home.room_at(being.global_position)] = true
			poses[being.pose] = true
			if being.pose == "stand" and _in_a_wall(being.global_position):
				check(false, "%s walked into a wall at %s" % [being.title, being.global_position])
				return
	for who: String in visited:
		check(visited[who].size() >= 3, "%s only went to %s" % [who, visited[who].keys()])
	check(poses.has("sit") and poses.has("rest"), "poses seen: %s" % [poses.keys()])


func _in_a_wall(at: Vector3) -> bool:
	for wall: Node3D in get_tree().get_nodes_in_group("walls"):
		var here := wall.to_local(at)
		for span: Vector2 in wall.solid_spans:
			if absf(here.z) < 0.07 and here.x > span.x and here.x < span.y:
				return true
	return false


func test_people_go_to_bed_at_night() -> void:
	home.outdoors.set_hour(23.5)
	await until(func() -> bool: return home.living().any(func(b: Node3D) -> bool: return b.pose == "lie"), 1200, "going to bed")
