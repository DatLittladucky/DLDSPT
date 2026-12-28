extends "res://tests/house_test.gd"
## What people look like, and how they move.

const People := preload("res://scripts/people.gd")
const LAWN := Vector3(3, 0, 12)


func _somebody(looks := {}) -> Node3D:
	var person: Node3D = home.welcome("person", "Somebody", LAWN, {"skin": Color("dba783"), "hair": Color("4a3020"), "shirt": Color("3d6ea8"), "trousers": Color("2b3345")}.merged(looks, true))
	person.obedient = true
	return person


## Walk straight on. Gives how fast each foot slides while it is on the ground, and the lowest and highest anything got.
func _walk(person: Node3D, speed: float, how_long: float) -> Dictionary:
	person._body.walking = speed
	await seconds(1.0)
	var slid := 0.0
	var planted := 0.0
	var lowest := INF
	var knees := [INF, -INF]
	var before := {}
	for i in int(how_long * 60):
		person.global_position += -person.global_basis.z * speed / 60.0
		await get_tree().process_frame
		for side: String in ["left", "right"]:
			var ball: Vector3 = person._body.where("toes_" + side)
			var heel: Vector3 = person._body.where("ankle_" + side)
			lowest = minf(lowest, minf(ball.y, heel.y))
			if ball.y < 0.05 and before.get(side, Vector3.INF).y < 0.05:
				slid += Vector2(ball.x - before[side].x, ball.z - before[side].z).length()
				planted += 1.0 / 60.0
			before[side] = ball
			var knee: float = (person._body.where("hip_" + side) - person._body.where("knee_" + side)).angle_to(heel - person._body.where("knee_" + side))
			knees = [minf(knees[0], 180.0 - rad_to_deg(knee)), maxf(knees[1], 180.0 - rad_to_deg(knee))]
	return {"slides": slid / maxf(planted, 0.001), "on_the_ground": planted / how_long, "lowest": lowest, "knees": knees}


func test_feet_stay_where_they_are_put() -> void:
	for speed: float in [0.6, 0.95, 1.4]:
		var person := _somebody()
		var steps := await _walk(person, speed, 3.0)
		check(steps.slides < 0.1, "at %.1f m/s a foot on the ground slides at %.2f m/s" % [speed, steps.slides])
		check(steps.on_the_ground > 0.8, "at %.1f m/s one foot or the other is down %.2f of the time" % [speed, steps.on_the_ground])
		check(steps.lowest > 0.02, "at %.1f m/s a foot goes %.3f into the ground" % [speed, steps.lowest])
		check(steps.knees[0] < 15.0 and steps.knees[1] > 45.0 and steps.knees[1] < 80.0, "at %.1f m/s knees bend from %.0f to %.0f degrees" % [speed, steps.knees[0], steps.knees[1]])
		person.free()


func test_sitting_on_a_seat_with_feet_on_the_floor() -> void:
	for seat: float in [0.4, 0.5]:
		var person := _somebody()
		person._body.seat = seat
		person.pose = "sit"
		await seconds(2.0)
		var hip: float = person._body.where("hip_left").y - seat
		check(hip > 0.05 and hip < 0.16, "hips %.2f above a seat of %.1f" % [hip, seat])
		for side: String in ["left", "right"]:
			var ankle: Vector3 = person.to_local(person._body.where("ankle_" + side))
			check(ankle.y > 0.05 and ankle.y < 0.13, "%s ankle at %.2f" % [side, ankle.y])
			check(ankle.z < -0.2, "%s foot in front of the seat: %.2f" % [side, ankle.z])
		person.free()


func test_lying_on_their_back() -> void:
	var person := _somebody()
	person._body.seat = 0.5
	person.pose = "lie"
	await seconds(3.0)
	for joint: String in ["head", "chest", "hips", "knee_left", "knee_right", "ankle_left"]:
		var up: float = person._body.where(joint).y
		check(up > 0.5 and up < 0.85, "%s %.2f up on a bed of 0.5" % [joint, up])
	check(-person._body._joints.head.global_basis.z.y > 0.6, "looking at the ceiling")


func test_getting_up_takes_a_moment() -> void:
	var person := _somebody()
	await seconds(1.0)
	person._body.seat = 0.45
	person.pose = "sit"
	var last: float = person._body.where("hips").y
	var fastest := 0.0
	for i in 90:
		await get_tree().process_frame
		var now: float = person._body.where("hips").y
		fastest = maxf(fastest, absf(now - last) * 60.0)
		last = now
	check(last < 0.62, "sat down: hips at %.2f" % last)
	check(fastest < 2.0, "hips moved at %.1f m/s" % fastest)


# ---------- looks ----------
const PLAIN := {"skin": Color("dba783"), "hair": Color("4a3020"), "shirt": Color("3d6ea8"), "trousers": Color("2b3345")}


func test_who_fits_a_look() -> void:
	for tone: Array in [["f1cfb5", 0.5, 1.0], ["5f3b27", 0.0, 0.35]]:
		for long: bool in [false, true]:
			var called := People.who(PLAIN.merged({"skin": Color(tone[0]), "long_hair": long}, true))
			var about: Dictionary = People.WOMEN[called] if long else People.MEN[called]
			var light: float = about.skin.get_luminance()
			check(light >= tone[1] and light <= tone[2], "%s for skin %s: %.2f" % [called, tone[0], light])
	equal(People.who(PLAIN), People.who(PLAIN.duplicate()), "the same look")


func test_they_wear_what_they_are_given() -> void:
	var wanted := {
		"cap": [{"cap": Color.RED}, ["cap", "tee", "jeans", "arms"], ["hair", "legs"]],
		"hood": [{"hood": Color.BLACK, "long_sleeves": true}, ["hood", "long"], ["hair", "hair_cap", "arms", "tee"]],
		"shorts": [{"shorts": true}, ["shorts", "legs", "socks"], ["jeans", "ankles"]],
		"officer": [{"peaked": Color.BLACK, "vest": Color.YELLOW, "says": "police", "long_sleeves": true}, ["peaked", "vest", "long"], ["hair"]],
		"walker": [{"top": "jacket", "beanie": Color.BLUE, "pack": Color.GREEN}, ["jacket", "beanie", "pack"], ["hair", "tee", "long"]],
		"firefighter": [{"top": "jacket", "helmet": Color.YELLOW, "bands": Vector2(1.0, 1.3)}, ["helmet", "jacket"], ["hair"]],
	}
	for model: String in People.MEN.keys() + People.WOMEN.keys():
		for what: String in wanted:
			var bones := People.dressed(PLAIN.merged(wanted[what][0]).merged({"model": model}))
			for part: String in wanted[what][1] + ["skin", "eyes", "brows", "trainers"]:
				var worn := bones.get_node_or_null(part)
				check(worn != null and worn.material_override != null, "%s as %s has no %s" % [model, what, part])
			for part: String in wanted[what][2]:
				check(not bones.has_node(part), "%s as %s still has %s" % [model, what, part])
			bones.free()


func test_somebody_who_fell_has_every_limb_on_the_ground() -> void:
	var everybody := People.MEN.keys() + People.WOMEN.keys()
	for i in 2 * everybody.size():
		var fall := i % 2
		var model: String = everybody[i / 2]
		var person := _somebody({"model": model})
		person._body.fall = fall
		person.pose = "fallen"
		await seconds(3.0)
		var highest := {"hip": 0.3, "knee": 0.3, "ankle": 0.2, "shoulder": 0.34, "elbow": 0.3, "wrist": 0.32}
		for joint: String in highest:
			for side: String in ["left", "right"]:
				var at: Vector3 = person._body.where("%s_%s" % [joint, side])
				check(at.y > 0.0 and at.y < highest[joint], "%s fallen %s, their %s %s is %.2f m up" % [model, "on their front" if fall else "on their back", side, joint, at.y])
		person.free()


func test_hair_goes_with_the_skin() -> void:
	const Living := preload("res://scripts/living.gd")
	seed(3)
	var seen := {}
	for i in 300:
		var looks := Living.random_looks("person")
		seen[looks.hair.to_html(false)] = true
		if looks.skin.get_luminance() < 0.4:
			check(looks.hair.get_luminance() < 0.12 or looks.hair.s < 0.05, "%s hair with %s skin" % [looks.hair.to_html(false), looks.skin.to_html(false)])
	equal(seen.size(), Living.HAIRS.size(), "colours of hair")


func test_no_two_people_look_alike() -> void:
	const Town := preload("res://scripts/trouble.gd")
	for round_ in 8:
		seed(round_)
		var here: Array[Node3D] = []
		var faces := []
		for i in 9:  # as many as there are bodies
			var looks: Dictionary = {} if i > 4 else home.stranger(Town.SERVICES.ambulance.wears)
			here.append(home.welcome("person", "Guest", Vector3(-4, 0, i), looks))
			here[-1].obedient = true
			check(not here[-1].who() in faces, "there are two of %s" % here[-1].who())
			faces.append(here[-1].who())
		here.map(func(somebody: Node3D) -> void: somebody.free())


func test_nobody_in_uniform_has_their_hair_in_their_face() -> void:
	const Living := preload("res://scripts/living.gd")
	var women := 0
	for i in 300:
		var called := People.who(Living.random_looks("person").merged({"says": "police"}))
		women += int(called in People.WOMEN)
		check(People.WOMEN.get(called, {}).get("hair", "") not in ["bob01", "long01"], "%s on duty with loose hair" % called)
	check(women > 60, "only %d women in 300 officers" % women)


func test_the_phone_is_at_their_ear_when_they_ring_somebody() -> void:
	for model: String in People.MEN.keys() + People.WOMEN.keys():
		var person := _somebody({"extras": {"model": model}})
		await seconds(0.1)
		check(not person._body.phone.visible, "%s: holding a phone for no reason" % model)
		person._body.calling = true
		for pose: String in ["stand", "kneel"]:
			person.pose = pose
			await seconds(1.5)
			var head: Node3D = person._body._joints.head
			var phone: Node3D = person._body.phone
			check(phone.visible, "%s, %s: no phone" % [model, pose])
			var ear := head.to_local(phone.to_global(Vector3(0, -0.075, 0)))
			var mouth := head.to_local(phone.to_global(Vector3(0, 0.075, 0)))
			check(ear.distance_to(Vector3(0.095, 0.065, 0.0)) < 0.03, "%s, %s: its top is at %s of their head" % [model, pose, ear])
			check(mouth.y < 0.0 and mouth.z < -0.03 and mouth.x > 0.06, "%s, %s: its other end is at %s of their head" % [model, pose, mouth])
			var elbow: Vector3 = person.to_local(person._body.where("elbow_right"))
			var shoulder: Vector3 = person.to_local(person._body.where("shoulder_right"))
			check(elbow.y < shoulder.y, "%s, %s: their elbow is up at %.2f, and their shoulder at %.2f" % [model, pose, elbow.y, shoulder.y])
		person.free()


func test_whoever_searches_looks_to_both_sides() -> void:
	for speed: float in [0.0, 1.4]:
		var person := _somebody()
		person._body.walking = speed
		person._body.searching = true
		var least := INF
		var most := -INF
		for i in 60 * 9:
			await get_tree().physics_frame
			var ahead: Vector3 = person.global_basis.inverse() * -person._body._joints.head.global_basis.z
			var turned := rad_to_deg(atan2(ahead.x, -ahead.z))
			least = minf(least, turned)
			most = maxf(most, turned)
		check(least < -35.0 and most > 35.0, "at %.1f m/s they only looked from %.0f to %.0f degrees" % [speed, least, most])
		person.free()
