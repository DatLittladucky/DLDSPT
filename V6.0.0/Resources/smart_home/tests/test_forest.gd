extends "res://tests/house_test.gd"
## The woods: named cameras, people on the trail, and what comes out at night.


func prepare() -> void:
	home = load("res://scenes/forest.tscn").instantiate()
	add_child(home)
	home.happened.connect(func(event: String, data: Dictionary, alert: bool) -> void:
		heard.append({"event": event, "data": data, "alert": alert}))
	await seconds(0.3)


func test_cameras_have_names_and_it_knows_where_it_is() -> void:
	var status := await ask("get_home_status")
	var names: Array = status.cameras.map(func(c: Dictionary) -> String: return c.camera)
	for wanted: String in ["trailhead", "footbridge", "creek", "campsite", "north_trail", "old_oak", "scout_tower"]:
		check(wanted in names, "no %s camera in %s" % [wanted, names])
	check("Woods" in status.location, str(status.location))


func test_it_only_comes_out_at_night() -> void:
	home.outdoors.set_hour(13.0)
	await seconds(2.0)
	check(not home.trouble.creature.visible, "nothing to see by day")
	home.trouble.start("skinwalker")
	await seconds(1.0)
	check(home.outdoors.daylight() < 0.2, "the button brings the night")
	check(home.trouble.creature.visible, "and then it is out")
	home.outdoors.set_hour(12.0)
	await seconds(1.0)
	check(not home.trouble.creature.visible, "daylight sends it away")


func test_it_attacks_and_leaves_somebody_on_the_ground() -> void:
	home.outdoors.set_hour(23.0)
	home.trouble.start("skinwalker")
	await until(func() -> bool: return times_heard("scream") > 0, 240, "a scream")
	var down: Array = home.living().filter(func(p: Node) -> bool: return p.has_meta("down"))
	equal(down.size(), 1, "people on the ground")
	await seconds(2.0)
	equal(down[0].pose, "lie", "how they are")
	check(down[0].has_node("Scratches"), "with scratches")
	check(absf(down[0].global_position.y) < 0.1, "on the ground")


func test_nothing_the_ai_reads_gives_the_name_away() -> void:
	home.trouble.start("skinwalker")
	await until(func() -> bool: return times_heard("scream") > 0, 240, "a scream")
	var said := JSON.stringify([await ask("get_home_status"), heard]).to_lower()
	check(not "skinwalker" in said and not "creature" in said, "the name leaked: " + said)
