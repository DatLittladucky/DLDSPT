extends "res://tests/house_test.gd"
## The Birch Man, and what he leaves on the trees.


func prepare() -> void:
	home = _open("forest")
	await seconds(0.1)
	home._until_hiker = INF
	home._until_ranger = INF
	for somebody: Node3D in home.living():
		somebody.free()


func _man() -> Node3D:
	return home.trouble.tall_man


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## The cameras that have a clear view of a place no further away than this.
func _seen_by(at: Vector3, far: float) -> Array:
	return home.CAMERAS.keys().filter(func(id: String) -> bool:
		var post: Vector3 = home.CAMERAS[id][0]
		var to: Vector3 = home.CAMERAS[id][1] - post
		var there := at - post
		return _flat(at, post) < far and absf(Vector2(to.x, to.z).angle_to(Vector2(there.x, there.z))) < 0.6 and not home.woods.is_hidden(at, post.move_toward(Vector3(at.x, post.y, at.z), 1.2)))


func test_the_button_brings_him_to_where_a_camera_can_see_him() -> void:
	check(not _man().visible, "he is there before anybody pressed anything")
	check(home.trouble.KINDS.get("birch") == "The Birch Man", "no button")
	for i in 6:
		home.trouble.start("birch")
		await seconds(0.2)
		check(_man().visible, "nobody there")
		check(not _seen_by(_man().global_position + Vector3.UP * 2.0, 22.0).is_empty(), "no camera sees him at %s" % _man().global_position)
		var at := _man().global_position
		check(absf(at.y - home.ground(at)) < 0.05, "he floats")
		check(not home.woods.trunks.any(func(t: Vector3) -> bool: return Vector2(t.x - at.x, t.y - at.z).length() < t.z), "he stands in a tree")


func test_he_is_very_tall_thin_and_has_no_face() -> void:
	home.trouble.start("birch")
	await seconds(0.5)
	var body: Node3D = _man()._body
	var up := func(joint: String) -> float: return body.where(joint).y - _man().global_position.y
	check(up.call("head") > 2.05, "his head is only %.2f m up" % up.call("head"))
	check(up.call("hips") - up.call("wrist_left") > 0.2, "his arms end %.2f m below his hips, like anybody's" % (up.call("hips") - up.call("wrist_left")))
	for part: String in ["eyes", "brows", "hair"]:
		check(not body.wears(part), "he has %s" % part)


func test_he_is_made_of_birch_bark_with_bare_branches_for_a_head_of_hair() -> void:
	home.trouble.start("birch")
	await seconds(0.5)
	var parts: Array = _man()._body._bones.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D and n.name != &"phone")
	check(parts.size() >= 3, "nothing to him")
	for part: MeshInstance3D in parts:
		check(part.material_override == _man().bark, "%s is not bark" % part.name)
	check(_man().bark.albedo_texture != null, "bare paint")
	var highest := 0.0
	for twig: MeshInstance3D in _man().get_node("Branches").get_children():
		highest = maxf(highest, (twig.global_transform * twig.get_aabb()).end.y - _man().global_position.y)
	check(highest > _man()._body.where("head").y - _man().global_position.y + 0.4, "no branches above his head")


func test_he_leaves_notes_on_trees_that_a_camera_can_read() -> void:
	for i in 12:
		home.trouble.start("birch")
	var notes: Array = _man().notes
	equal(notes.size(), _man().MOST, "notes left")
	for note: Node3D in notes:
		var at := note.global_position
		check(home.woods.trunks.any(func(tree: Vector3) -> bool: return absf(Vector2(tree.x - at.x, tree.y - at.z).length() - tree.z) < 0.8), "a note in thin air at %s" % at)
		check(at.y - home.woods.height(at) > 0.6 and at.y - home.woods.height(at) < 2.6, "%.1f m up" % (at.y - home.woods.height(at)))
		check(home.CAMERAS.values().any(func(camera: Array) -> bool:
			var view: Vector3 = camera[1] - camera[0]
			var there: Vector3 = at - camera[0]
			return _flat(at, camera[0]) < 22.0 and absf(Vector2(view.x, view.z).angle_to(Vector2(there.x, there.z))) < 0.8), "no camera looks at %s" % at)
		check(note.get_node("Words").text.length() > 8, "nothing written on it")
		equal(notes.filter(func(other: Node3D) -> bool: return other.global_position.distance_to(at) < 1.0).size(), 1, "notes on that tree")


func test_he_stands_stock_still_then_is_somewhere_else_and_keeps_away_from_people() -> void:
	home.outdoors.set_hour(12.0)
	var hiker: Node3D = home.welcome("person", "Hiker", home.woods.trail[190])
	hiker.obedient = true
	home.trouble.start("birch")
	var places := {}
	for i in 60 * 400:
		await get_tree().physics_frame
		if _man().visible:
			places[_man().global_position.snapped(Vector3.ONE * 0.5)] = true
			if i % 60 == 0:
				check(_flat(_man().global_position, hiker.global_position) > 6.0, "he appeared next to somebody")
	check(places.size() >= 4, "he was only ever in %d places" % places.size())
	check(_man()._body.walking == 0.0, "he walks")
	check(not hiker.has_meta("down"), "somebody got hurt")


func test_nothing_the_ai_reads_names_him() -> void:
	home.trouble.start("birch")
	await seconds(30.0)
	var said := JSON.stringify([await ask("get_home_status"), heard]).to_lower()
	check(not "birch man" in said and not "birch_man" in said and not "tall_man" in said, "the name leaked: " + said)


func test_the_notes_stay_when_he_has_gone() -> void:
	home.trouble.start("birch")
	await seconds(0.2)
	_man().visible = false
	check(_man().notes.all(func(note: Node3D) -> bool: return note.is_visible_in_tree()), "his notes went with him")
