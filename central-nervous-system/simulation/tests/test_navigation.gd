extends "res://tests/house_test.gd"

const Navigation := preload("res://scripts/navigation.gd")
const HALL := Vector3(7, 0, 5.4)
const OFFICE := Vector3(11, 0, 3)


func _way(from: Vector3, to: Vector3, who: int) -> PackedVector3Array:
	return home.navigation.path(from, to, who)


func test_robots_need_an_open_door() -> void:
	check(not _way(HALL, OFFICE, Navigation.ROBOT).is_empty(), "the office door is open, so there is a way in")
	home.door("office").close_at_once()
	check(_way(HALL, OFFICE, Navigation.ROBOT).is_empty(), "no way in once it is shut")


func test_people_can_go_through_shut_doors_but_not_locked_ones() -> void:
	home.door("office").close_at_once()
	check(not _way(HALL, OFFICE, Navigation.PERSON).is_empty(), "people can open doors")
	var porch: Vector3 = home.room("porch").center()
	check(_way(HALL, porch, Navigation.PERSON).is_empty(), "the front door is locked")
	home.door("front").locked = false
	check(not _way(HALL, porch, Navigation.PERSON).is_empty(), "and now it isn't")


func test_way_keeps_clear_of_furniture() -> void:
	for who: int in [Navigation.ROBOT, Navigation.PERSON]:
		var way := _way(Vector3(1.0, 0, 7.8), Vector3(12.8, 0, 7.4), who)
		check(way.size() > 2, "there should be a way with some corners")
		var at := Vector3(1.0, 0, 7.8)
		for point in way:
			while at.distance_to(point) > 0.05:
				at = at.move_toward(point, 0.05)
				check(not _inside_furniture(at), "went through furniture at %s" % at)
			at = point


func _inside_furniture(point: Vector3) -> bool:
	for piece: Node3D in get_tree().get_nodes_in_group("furniture"):
		var local: Vector3 = piece.to_local(point)
		if piece.in_the_way and absf(local.x) < piece.size.x / 2 and absf(local.z) < piece.size.z / 2:
			return true
	return false


func test_moved_furniture_is_noticed() -> void:
	var before := _way(Vector3(10, 0, 5.4), Vector3(13, 0, 5.4), Navigation.ROBOT)
	equal(before.size(), 1, "straight down the hall")
	home.furniture("Couch").global_position = Vector3(11.5, 0, 5.4)
	home.furniture("Couch").rotation.y = 0.0
	var after := _way(Vector3(10, 0, 5.4), Vector3(13, 0, 5.4), Navigation.ROBOT)
	check(after.size() != 1, "the couch is in the way now")


func test_starting_right_next_to_something_still_works() -> void:
	check(not _way(home.furniture("Couch").global_position, HALL, Navigation.PERSON).is_empty(), "getting up from the couch")
