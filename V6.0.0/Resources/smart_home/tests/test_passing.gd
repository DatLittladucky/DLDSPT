extends "res://tests/house_test.gd"
## Nobody walks through anybody in the woods.

const STRAIGHT := 190  # a point of the trail with a dozen metres of straight way on


func prepare() -> void:
	home = _open("forest")
	await seconds(0.1)
	home.outdoors.set_weather("cloudy")
	home.outdoors.set_hour(12.0)
	home._until_hiker = INF
	home._until_ranger = INF
	home.scout.free()
	for hiker: Node3D in home.hikers():
		hiker.free()


func _somebody(along: int, pace := 1.2) -> Node3D:
	var hiker: Node3D = home.welcome("person", "Hiker", home.woods.trail[along])
	hiker.pace = pace
	return hiker


func _walks(who: Node3D, from: int, to: int) -> void:
	var way: Array = range(from, to, 1 if to > from else -1).map(func(i: int) -> Vector3: return home.woods.trail[i])
	who.walk_along(PackedVector3Array(way))


func _flat(way: Vector3) -> float:
	return Vector2(way.x, way.z).length()


## How close two of them get, and where the second one is then, seen by the first: to the right (x), and in front (y).
func _closest(one: Node3D, other: Node3D, how_long: float) -> Array:
	var least := INF
	var seen := Vector2.ZERO
	for i in int(how_long * 60):
		await get_tree().physics_frame
		var to: Vector3 = other._body.global_position - one._body.global_position
		if _flat(to) < least:
			least = _flat(to)
			seen = Vector2(to.dot(one.global_basis.x), -to.dot(one.global_basis.z))
	return [least, seen]


func test_two_who_meet_keep_left() -> void:
	var one := _somebody(STRAIGHT)
	var other := _somebody(STRAIGHT + 20)
	_walks(one, STRAIGHT, STRAIGHT + 24)
	_walks(other, STRAIGHT + 20, STRAIGHT - 4)
	var met := await _closest(one, other, 6.5)
	check(met[0] > 0.7, "they were %.2f m apart" % met[0])
	check(met[1].x > 0.6, "they didn't pass on the left: %s" % met[1])
	for who: Node3D in [one, other]:
		var is_at: Vector3 = who._body.global_position
		check(absf(is_at.y - home.ground(is_at)) < 0.03, "their feet are %.2f m off the ground" % (is_at.y - home.ground(is_at)))
	await seconds(2.0)
	check(absf(one._body.position.x) < 0.08 and absf(other._body.position.x) < 0.08, "they never went back to the middle: %.2f and %.2f" % [one._body.position.x, other._body.position.x])


func test_somebody_quicker_goes_round() -> void:
	var slow := _somebody(STRAIGHT + 5, 0.8)
	var quick := _somebody(STRAIGHT - 2, 1.75)
	_walks(slow, STRAIGHT + 5, STRAIGHT + 28)
	_walks(quick, STRAIGHT - 2, STRAIGHT + 28)
	var met := await _closest(quick, slow, 7.0)
	check(met[0] > 0.65, "they were %.2f m apart" % met[0])
	check(met[1].x < -0.55, "they didn't overtake on the right: %s" % met[1])


func test_they_go_round_whoever_is_in_the_way() -> void:
	home.trouble.creature._home = home
	for turn: float in [-1.0, 0.0, 0.8, 1.6, 2.4, 3.2]:  # below zero they stand
		var lies := turn >= 0.0
		var still := _somebody(STRAIGHT + 12)
		still.obedient = true
		still.rotation.y = turn
		await seconds(0.1)
		if lies:
			home.trouble.creature._strike(still)
			await seconds(1.5)
		var walker := _somebody(STRAIGHT)
		walker.set_meta("knows", [still.get_instance_id()])
		_walks(walker, STRAIGHT, STRAIGHT + 26)
		var least := INF
		for i in 60 * 11:
			await get_tree().physics_frame
			for joint: String in ["hips", "chest", "head"]:
				least = minf(least, _flat(still._body.where(joint) - walker._body.global_position))
		check(least > (0.45 if lies else 0.6), "%.2f m from them%s" % [least, " on the ground, turned by %.1f" % turn if lies else ""])
		walker.free()
		still.free()


func test_two_who_meet_on_the_footbridge_stay_on_it() -> void:
	var middle: int = home.woods.closest(Vector3(home.woods.bridge.at[0], 0, home.woods.bridge.at[1]))
	var one := _somebody(middle - 8)
	var other := _somebody(middle + 8)
	_walks(one, middle - 8, middle + 12)
	_walks(other, middle + 8, middle - 12)
	var least := INF
	var off := 0.0
	for i in 60 * 7:
		await get_tree().physics_frame
		least = minf(least, _flat(one._body.global_position - other._body.global_position))
		for who: Node3D in [one, other]:
			var at: Vector2 = home.woods._from_bridge(who._body.global_position).abs()
			if at.x < home.woods.bridge.long:
				off = maxf(off, at.y)
	check(least > 0.55, "they were %.2f m apart" % least)
	check(off < home.woods.bridge.wide - 0.15, "somebody was %.2f m from the middle, and it's %.2f m to the edge" % [off, home.woods.bridge.wide])


func test_nobody_steps_into_a_tree() -> void:
	var into := 0
	var least := INF
	for from: int in [20, 70, 120, 160]:
		var one := _somebody(from)
		var other := _somebody(from + 30)
		_walks(one, from, from + 34)
		_walks(other, from + 30, from - 4)
		for i in 60 * 9:
			await get_tree().physics_frame
			least = minf(least, _flat(one._body.global_position - other._body.global_position))
			for who: Node3D in [one, other]:
				var at: Vector3 = who._body.global_position
				into += int(home.woods.trunks.any(func(t: Vector3) -> bool: return Vector2(t.x - at.x, t.y - at.z).length() < t.z + 0.15))
		one.free()
		other.free()
	equal(into, 0, "moments in a tree")
	check(least > 0.55, "somebody was %.2f m from somebody else" % least)


## Those who carry somebody out together don't dodge each other, and those who come in make room for them.
func test_a_stretcher_and_the_police_get_past_each_other() -> void:
	var medics: Array = [_somebody(STRAIGHT + 24), _somebody(STRAIGHT + 29)]
	for medic: Node3D in medics:
		medic.set_meta("crew", true)
		medic.set_meta("duty", "ambulance")
		medic._body.bearing = true  # hands full of stretcher
	var officer := _somebody(STRAIGHT - 4, 1.75)
	officer.set_meta("crew", true)
	officer.set_meta("duty", "police")
	_walks(officer, STRAIGHT - 4, STRAIGHT + 34)
	var way: Array = home.woods.trail.slice(STRAIGHT - 6, STRAIGHT + 24)
	way.reverse()
	var moved := [0.0]
	home.trouble.crews._one_behind_the_other(medics[0], medics[1], way)
	var least := INF
	for i in 60 * 9:
		await get_tree().physics_frame
		for medic: Node3D in medics:
			least = minf(least, _flat(medic._body.global_position - officer._body.global_position))
			moved[0] = maxf(moved[0], absf(medic._body.position.x))
	check(least > 0.7, "they were %.2f m apart" % least)
	check(moved[0] < 0.05, "with a stretcher between them they stepped aside, by %.2f m" % moved[0])
