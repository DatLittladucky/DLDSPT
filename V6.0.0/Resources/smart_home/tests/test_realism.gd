extends "res://tests/house_test.gd"
## Things that gave the woods away: it was too black and too bold, help came too fast, everybody walked alike.


func prepare() -> void:
	home = _open("forest")
	await seconds(0.1)
	home._until_hiker = INF
	home._until_ranger = INF
	for somebody: Node3D in home.living():
		somebody.free()


func _crew() -> Array:
	return home.living().filter(func(b: Node3D) -> bool: return b.has_meta("duty"))


func test_help_takes_a_quarter_of_an_hour_and_its_blue_lights_come_first() -> void:
	var fresh: Node = load("res://scripts/crews.gd").new()
	check(fresh.response.x >= 600.0 and fresh.response.y <= 1140.0 and fresh.kit_up.x >= 30.0, "too quick: %s %s" % [fresh.response, fresh.kit_up])
	fresh.free()
	var crews: Node = home.trouble.crews
	crews.response = Vector2(10, 10)
	crews.kit_up = Vector2(6, 6)
	home.trouble.send_help("ambulance", "at the old oak")
	await seconds(8.0)
	check((crews.beacons == null or not crews.beacons.visible) and _crew().is_empty(), "somebody is there already")
	await seconds(4.0)
	check(crews.beacons.visible, "no blue lights")
	check(_crew().is_empty(), "they set off before the lights showed")
	await until(func() -> bool: return _crew().size() == 2, 30, "the crew")


func _from_van(at: Vector3) -> float:
	var van: Vector3 = home.trouble.crews.VAN
	return Vector2(at.x - van.x, at.z - van.z).length()


func test_the_van_drives_in_and_the_crew_get_out_of_it() -> void:
	var crews: Node = home.trouble.crews
	crews.response = Vector2(2, 2)
	crews.kit_up = Vector2(1, 1)
	home.trouble.send_help("fire", "at the campsite")
	await seconds(3.0)
	check(crews.beacons.visible and _from_van(crews.beacons.global_position) > 10.0, "it was there all at once")
	var before: Vector3 = crews.beacons.global_position
	await seconds(1.0)
	var moved: float = crews.beacons.global_position.distance_to(before)
	check(moved > 1.0 and moved < 9.0, "it went %.1f m in a second" % moved)
	check(_crew().is_empty(), "somebody got out of a moving van")
	await until(func() -> bool: return _crew().size() == 2, 30, "them getting out")
	check(_from_van(crews.beacons.global_position) < 1.0, "it hadn't parked")
	for who: Node3D in _crew():
		check(_from_van(who.global_position) < 8.0, "they turned up %.0f m from it" % _from_van(who.global_position))
	var crew := _crew()
	var last := [Vector3.ZERO, Vector3.ZERO]
	await until(func() -> bool:
		for i in 2:
			if is_instance_valid(crew[i]):
				last[i] = crew[i].global_position
		return _crew().is_empty(), 400, "them leaving")
	for at: Vector3 in last:
		check(_from_van(at) < 6.0, "they vanished %.0f m from the van" % _from_van(at))
	await until(func() -> bool: return not crews.beacons.visible, 30, "the van going")
	check(_from_van(crews.beacons.global_position) > 10.0, "it disappeared where it stood")


func test_a_picture_of_it_is_the_last_one_it_is_in() -> void:
	home.outdoors.set_hour(23.0)
	var it: Node3D = home.trouble.creature
	it.summon(home)
	home._until_hiker = INF
	for somebody: Node3D in home.living():
		somebody.free()
	var camera: Node3D = home.camera("creek")
	var post: Vector3 = home.CAMERAS.creek[0]
	var at: Vector3 = post.lerp(home.CAMERAS.creek[1], 0.8)
	it.global_position = Vector3(at.x, home.ground(at), at.z)
	await seconds(0.1)
	get_tree().call_group("shy", "photographed", camera)
	await seconds(0.3)
	check(not it.visible or not camera.sees(it.global_position), "still standing there")
	await seconds(20.0)
	check(it.visible, "it never came back")


func test_it_stands_half_behind_a_tree_from_the_nearest_camera() -> void:
	var it: Node3D = home.trouble.creature
	it._home = home
	var half := 0
	for i in 40:
		var at: Vector3 = it._among_trees(home.woods.trail[i * 6 % home.woods.trail.size()], 3.0, 13.0)
		var post: Vector3 = home.CAMERAS.values().map(func(c: Array) -> Vector3: return c[0]).reduce(
			func(a: Vector3, b: Vector3) -> Vector3: return a if a.distance_to(at) < b.distance_to(at) else b)
		var from := Vector2(post.x, post.z)
		half += int(home.woods.trunks.any(func(t: Vector3) -> bool:
			var middle := Vector2(t.x, t.y)
			return middle.distance_to(Vector2(at.x, at.z)) < 1.3 and Geometry2D.get_closest_point_to_segment(middle, from, Vector2(at.x, at.z)).distance_to(middle) < t.z + 0.15))
	check(half >= 28, "only %d of 40 places have a tree in the way" % half)


func test_it_blurs_like_anybody_else_when_it_moves() -> void:
	home.outdoors.set_hour(23.0)
	var it: Node3D = home.trouble.creature
	it.summon(home)
	it.set_physics_process(false)
	var camera: Node3D = home.camera("creek")
	var at: Vector3 = home.CAMERAS.creek[0].lerp(home.CAMERAS.creek[1], 0.8)
	it.global_position = Vector3(at.x, home.ground(at), at.z)
	it._body.walking = 5.0
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(it in camera.movers(), "no blur")


func test_two_walk_together() -> void:
	home.pair_odds = 1.0
	home.new_hiker(120)
	await seconds(25.0)
	var out: Array = home.hikers()
	equal(out.size(), 2, "hikers")
	check(out.size() == 2 and out[0].global_position.distance_to(out[1].global_position) < 5.0, "they drifted apart")


func test_some_turn_back() -> void:
	home.turn_odds = 1.0
	var hiker: Node3D = home.welcome("person", "Hiker", home.woods.trail[60])
	home.hike(hiker, false)
	var furthest := 0
	var back := false
	for i in 200:
		await seconds(1.0)
		if not is_instance_valid(hiker):
			back = true
			break
		var along: int = home.woods.closest(hiker.global_position)
		furthest = maxi(furthest, along)
		if furthest < 200 and along < furthest - 15:
			back = true
			break
	check(back, "they carried straight on to %d" % furthest)


func test_some_never_turn_up() -> void:
	home.no_show_odds = 1.0
	home._until_hiker = 0.1
	await seconds(1.0)
	equal(home.hikers().size(), 0, "hikers")


func test_somebody_has_been_camping() -> void:
	for thing: String in ["GuyLines", "Rucksack", "Mug"]:
		var node: Node3D = home.find_child(thing, true, false)
		check(node != null and node.global_position.distance_to(home.TENT) < 5.0, "no %s by the tent" % thing)


func test_the_bodies_of_vehicles_are_smooth_with_arches_for_their_wheels() -> void:
	const Vehicle := preload("res://scripts/vehicle.gd")
	for shape: Dictionary in [Vehicle.CAR, Vehicle.VAN]:
		var points: PackedVector3Array = Vehicle.shell(shape)[0]
		check(points.size() > 1000, "only %d corners to the whole body" % points.size())
		var over := 0
		for at in points:
			for z: float in shape.wheels:
				if absf(at.x) > 0.75 and Vector2(at.z - z, at.y - shape.radius).length() < shape.radius:
					over += 1
		check(over == 0, "%d corners of the body are where a wheel is" % over)
