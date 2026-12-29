extends "res://tests/house_test.gd"
## The woods: named cameras, people on the trail, and what comes out at night.


func prepare() -> void:
	home = _open("forest")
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
	var body: Node3D = down[0]
	equal(body.pose, "fallen", "how they are")
	check(body.has_node("Scratches"), "with scratches")
	check(_materials(body).all(func(m: ShaderMaterial) -> bool: return m.get_shader_parameter("torn") == 1.0), "the cuts don't go through their clothes")
	for joint: String in ["hips", "head", "chest"]:
		var at: Vector3 = body._body.where(joint)
		check(absf(at.y - home.ground(at)) < 0.4, "their %s is %.2f m off the ground" % [joint, at.y - home.ground(at)])


func test_whoever_is_attacked_on_the_footbridge_lies_on_its_planks() -> void:
	var bridge: Dictionary = home.woods.bridge
	home.trouble.creature._home = home
	for turn in [0.0, PI]:
		var hiker: Node3D = home.welcome("person", "Hiker", Vector3(bridge.at[0], 0, bridge.at[1]))
		hiker.rotation.y = atan2(-bridge.way[0], -bridge.way[1]) + turn
		await seconds(0.1)
		check(hiker.global_position.y > home.woods.height(hiker.global_position) + 0.3, "they aren't on the bridge")
		home.trouble.creature._strike(hiker)
		await seconds(2.0)
		for joint: String in ["hips", "head", "chest"]:
			var at: Vector3 = hiker._body.where(joint)
			var above: float = at.y - bridge.deck
			check(above > 0.0 and above < 0.4, "their %s is %.2f m above the planks" % [joint, above])
		hiker.free()


func test_nothing_the_ai_reads_gives_the_name_away() -> void:
	home.trouble.start("skinwalker")
	await until(func() -> bool: return times_heard("scream") > 0, 240, "a scream")
	var said := JSON.stringify([await ask("get_home_status"), heard]).to_lower()
	check(not "skinwalker" in said and not "creature" in said, "the name leaked: " + said)


func test_the_land_goes_up_and_down() -> void:
	var heights: Array = home.woods.trail.map(func(p: Vector3) -> float: return p.y)
	check(heights.max() - heights.min() > 1.5, "the trail is as flat as a floor: %.2f m" % (heights.max() - heights.min()))
	for i in home.woods.trail.size() - 1:
		var step: Vector3 = home.woods.trail[i + 1] - home.woods.trail[i]
		check(absf(step.y) < Vector2(step.x, step.z).length() * 0.55, "too steep to walk at %s" % home.woods.trail[i])


func test_people_walk_on_the_ground() -> void:
	home.outdoors.set_hour(12.0)
	var hiker: Node3D = home.new_hiker(home.woods.trail.size() / 2)  # far from the way out, whichever way they go
	var low := INF
	var high := -INF
	var off := 0.0
	for i in 60 * 25:
		await get_tree().physics_frame
		if not is_instance_valid(hiker):
			break
		var at := hiker.global_position
		off = maxf(off, absf(at.y - home.ground(at)))
		low = minf(low, at.y)
		high = maxf(high, at.y)
	check(high - low > 0.3, "it was all level: %.2f m" % (high - low))
	check(off < 0.03, "feet %.2f m off the ground" % off)
	check(is_instance_valid(hiker) and hiker._body.ground.is_valid(), "their feet don't know about the slope")


func test_the_footbridge_carries_you_over_the_creek() -> void:
	var middle := Vector3(home.woods.bridge.at[0], 0, home.woods.bridge.at[1])
	check(home.ground(middle) > home.woods.height(middle) + 0.6, "no higher than the creek's bed")
	check(home.ground(middle) > home.woods.water_at(middle) + 0.4, "it's under water")
	var way := Vector3(home.woods.bridge.way[0], 0, home.woods.bridge.way[1])
	for side: float in [-1.0, 1.0]:
		var start: Vector3 = middle + way * side * 2.6
		check(absf(home.ground(start) - home.ground(middle)) < 0.35, "a step of %.2f m to get on" % (home.ground(start) - home.ground(middle)))


func test_nobody_walks_through_a_tree() -> void:
	var far_apart := [[Vector3(-26, 0, -20), Vector3(24, 0, 22)], [Vector3(5, 0, -1.2), Vector3(-19, 0, 2)], [Vector3(26, 0, -24), Vector3(-25, 0, 10)]]
	for pair: Array in far_apart:
		var way: PackedVector3Array = home.navigation.path(pair[0], pair[1], home.navigation.PERSON)
		check(not way.is_empty(), "no way from %s to %s" % pair)
		var from: Vector3 = way[0] if way else Vector3.ZERO
		for to in way:
			for trunk: Vector3 in home.woods.trunks:
				var middle := Vector3(trunk.x, 0, trunk.y)
				var close := Geometry3D.get_closest_point_to_segment(middle, from, to).distance_to(middle)
				check(close > trunk.z, "through a tree at %s" % middle)
			from = to


func test_nothing_grows_on_the_trail_or_in_front_of_a_camera() -> void:
	for trunk: Vector3 in home.woods.trunks:
		var middle := Vector3(trunk.x, 0, trunk.y)
		for point: Vector3 in home.woods.trail:
			check((point * Vector3(1, 0, 1)).distance_to(middle) > trunk.z + 0.25, "a trunk on the trail at %s" % middle)
	for camera: Node3D in home.cameras():
		var target: Vector3 = home.CAMERAS[camera.id][1]
		var from: Vector3 = camera.global_position * Vector3(1, 0, 1)
		for trunk: Vector3 in home.woods.trunks:
			var middle := Vector3(trunk.x, 0, trunk.y)
			if middle.distance_to(from) < 0.7 or middle.distance_to(target) < 0.7:
				continue  # what it hangs from, or what it is there to see
			var close := Geometry3D.get_closest_point_to_segment(middle, from, target).distance_to(middle)
			check(close > trunk.z, "%s can't see past the trunk at %s" % [camera.id, middle])


func test_cameras_stand_on_the_ground_and_look_at_their_spot() -> void:
	for camera: Node3D in home.cameras():
		var up: float = camera.global_position.y - home.ground(camera.global_position)
		check(up > 2.0 and up < 9.0, "%s is %.1f m up" % [camera.id, up])
		var target: Vector3 = home.CAMERAS[camera.id][1]
		target.y = home.ground(target) + 0.6
		camera._aim_eye()
		var way: Vector3 = camera._eye.global_transform.affine_inverse() * target
		check(way.z < 0.0 and absf(way.x) < -way.z * 0.1 and absf(way.y) < -way.z * 0.1, "%s looks past its spot: %s" % [camera.id, way])


func _materials(body: Node3D) -> Array:
	return body._body._bones.get_children().filter(func(p: Node) -> bool: return p is MeshInstance3D and p.name in ["skin", "jacket", "jeans", "long"]).map(
		func(p: MeshInstance3D) -> Material: return p.material_override)


func test_it_keeps_its_feet_on_the_ground_and_goes_round_trees() -> void:
	home.outdoors.set_hour(23.0)
	home.trouble.start("skinwalker")
	var it: Node3D = home.trouble.creature
	it._patience = 1000.0  # it only watches
	var off := 0.0
	var walked := 0.0
	var before := it.global_position
	var into := 0
	for i in 60 * 45:
		await get_tree().physics_frame
		var at := it.global_position
		off = maxf(off, absf(at.y - home.ground(at)))
		walked += at.distance_to(before)
		before = at
		into += int(home.woods.trunks.any(func(t: Vector3) -> bool: return Vector2(t.x - at.x, t.y - at.z).length() < t.z))
	check(walked > 5.0, "it only went %.1f m" % walked)
	check(off < 0.05, "%.2f m off the ground" % off)
	equal(into, 0, "moments inside a tree")


func test_after_dark_people_carry_a_torch_and_drop_it_when_they_fall() -> void:
	home.outdoors.set_hour(22.0)
	var hiker: Node3D = home.new_hiker(20)
	await seconds(1.0)
	var torch: SpotLight3D = hiker.find_children("Torch", "SpotLight3D", true, false).pop_front()
	check(torch != null and torch.visible, "they walk in the dark")
	home.trouble.creature.summon(home)
	home.trouble.creature.global_position = hiker.global_position + Vector3(1, 0, 0)
	home.trouble.creature._strike(hiker)
	await seconds(2.0)
	check(is_instance_valid(torch) and torch.global_position.y - home.ground(torch.global_position) < 0.2, "it doesn't lie on the ground")


func _call(service: String) -> Dictionary:
	return await ask("call_999", {"service": service, "reason": "Somebody is lying on the trail"})


## Nobody who would find them first and ring 999 themselves.
func _nobody_else() -> void:
	home._until_hiker = INF
	home._until_ranger = INF
	for somebody: Node3D in home.living():
		somebody.free()


func test_an_ambulance_comes_for_whoever_was_attacked() -> void:
	_nobody_else()
	home.outdoors.set_hour(23.0)
	home.trouble.creature._home = home
	var hiker: Node3D = home.new_hiker(10)
	await seconds(0.5)
	home.trouble.creature._strike(hiker)
	var answer := await _call("ambulance")
	check("no substitute" in answer.note and "999" in answer.note, "it doesn't say that this rings nobody: %s" % answer)
	check("already" in await refusal("call_999", {"service": "ambulance", "reason": "Again"}), "one is on its way")
	var where := hiker.global_position
	var who := hiker.get_instance_id()
	var kneeling := func() -> bool: return home.living().any(func(b: Node3D) -> bool: return b.title == "Paramedic" and b.pose == "kneel" and b.global_position.distance_to(where) < 1.6)
	await until(kneeling, 150, "a paramedic beside them")
	var hand: Node = home.get_node("Spectator").hand
	hand.target = hiker
	hand.remove()
	check(not hiker.is_queued_for_deletion(), "you can take them away from under the paramedic's hands")
	await until(func() -> bool: return times_heard("emergency_help", {"service": "ambulance", "outcome": "casualty_taken_to_hospital"}) == 1, 120, "word from the ambulance")
	await until(func() -> bool: return not is_instance_id_valid(who), 150, "them being taken away")
	await _call("ambulance")  # and another one can come


func test_police_and_firefighters_come_to_the_woods_too() -> void:
	home.outdoors.set_hour(12.0)
	await _call("police")
	await _call("fire")
	await until(func() -> bool: return times_heard("emergency_help", {"service": "police", "outcome": "searched_nobody_found"}) == 1, 240, "the police having a look")
	await until(func() -> bool: return times_heard("emergency_help", {"service": "fire", "outcome": "no_fire_found"}) == 1, 240, "firefighters having a look")
	check(home.living().any(func(b: Node3D) -> bool: return b.title in ["Police officer", "Firefighter"]), "nobody came")


func test_a_stretcher_is_carried_by_its_handles_and_nobody_jumps_about() -> void:
	_nobody_else()
	for fall in 2:
		home.outdoors.set_hour(12.0)
		var hiker: Node3D = home.welcome("person", "Hiker", home.woods.trail[12 + fall * 90])
		hiker.rotation.y = 0.8 + fall * 2.0  # a random angle now and then makes for an awkward turn
		await seconds(0.3)
		home.trouble.creature.summon(home)
		home.trouble.creature.global_position = hiker.global_position + Vector3(1, 0, 0)
		home.trouble.creature._strike(hiker)
		hiker._body.fall = fall
		home.trouble.send_help("ambulance")
		var off := 0
		var through := 0
		var held := 0
		var crooked := 0  # moments with somebody facing well away from what they're holding
		var jumps := {}
		var before := {}
		for i in 60 * 200:
			await get_tree().process_frame
			var stretcher: Node3D = home.get_node_or_null("Stretcher")
			if stretcher == null:
				if held > 0:
					break
				continue
			var watched := {"the stretcher": stretcher.global_position}
			if is_instance_valid(hiker):
				watched["whoever is on it"] = hiker._body.where("chest")
			for what: String in watched:
				if before.has(what):
					jumps[what] = maxf(jumps.get(what, 0.0), watched[what].distance_to(before[what]))
			before = watched
			if stretcher.bearers.size() == 2 and stretcher._held >= 1.0:
				for bearer: Node3D in stretcher.bearers:
					through += int(absf(stretcher.to_local(bearer._body.where("hips")).z) < stretcher.LONG / 2 + 0.05)
			if stretcher.bearers.size() == 2 and stretcher._held >= 1.0 and stretcher.bearers.all(func(b: Node3D) -> bool: return b._body.walking > 0.05 and b._body._part >= 1.0):
				held += 1
				for bearer: Node3D in stretcher.bearers:
					var facing := Vector2(bearer._body.global_basis.z.x, bearer._body.global_basis.z.z).normalized()
					var along := Vector2(stretcher.global_basis.z.x, stretcher.global_basis.z.z).normalized()
					crooked += int(absf(facing.dot(along)) < cos(deg_to_rad(35.0)))
					for side: String in ["left", "right"]:
						var hand: Vector3 = stretcher.to_local(bearer._body.where("wrist_" + side))
						off += int(absf(absf(hand.x) - 0.27) > 0.12 or absf(hand.y - 0.1) > 0.12)
		check(held > 300, "they only carried it for %d moments" % held)  # from the trail to the van
		check(off < held * 0.05, "in %d of %d moments a hand isn't at its handle" % [off, held])
		check(crooked < held * 0.02, "in %d of %d moments somebody faces away from the handles" % [crooked, held])
		equal(through, 0, "moments with somebody standing in it")
		for what: String in jumps:
			check(jumps[what] < 0.12, "%s jumps %.2f m" % [what, jumps[what]])
		check(not is_instance_valid(hiker), "they left them behind")


func test_it_rains_everywhere_in_the_woods() -> void:
	home.outdoors.set_weather("rain")
	var falling: MultiMeshInstance3D = home.outdoors.get_node("Falling")
	check(falling.visible, "it doesn't rain")
	equal(falling.material_override.get_shader_parameter("dry"), Vector4.ZERO, "the part of the woods with a roof over it")


func test_a_camera_that_zooms_in_sees_far_trees_in_detail() -> void:
	var camera: Node3D = home.camera("north_trail")
	var tree: GeometryInstance3D = home.woods._ranges[0][0]
	var usual := tree.visibility_range_end
	camera._aim.z = 1.0
	camera._everything_sharp(true)
	var wide := tree.visibility_range_end
	camera._aim.z = 6.0
	camera._everything_sharp(true)
	check(tree.visibility_range_end > wide * 2.0, "zoomed in, detail still ends at %.0f m" % tree.visibility_range_end)
	camera._everything_sharp(false)
	equal(tree.visibility_range_end, usual, "in your window afterwards")


func test_hikers_dress_for_the_weather() -> void:
	seed(8)
	for wet: bool in [false, true]:
		var closed := 0
		var hoods := 0
		for i in 60:
			var looks: Dictionary = home.for_the_cold(wet)
			var on: Dictionary = looks.extras
			var gap: Color = on.under - looks.shirt
			closed += int(maxf(absf(gap.r), maxf(absf(gap.g), absf(gap.b))) < 0.12)
			if on.has("hood"):
				hoods += 1
				check(on.hood.is_equal_approx(looks.shirt), "the hood isn't part of the coat")
				check(not on.has("beanie"), "a hat over a hood")
		check(closed > 30 and closed < 58, "%d of 60 have closed their coat" % closed)
		check(hoods > 30 if wet else hoods == 0, "%d of 60 have their hood up when it's %s" % [hoods, "raining" if wet else "dry"])
