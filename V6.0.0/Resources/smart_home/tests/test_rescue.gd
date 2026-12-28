extends "res://tests/house_test.gd"
## Somebody lies in the woods: who finds them, who comes for them, and whether anybody looks for others.

## From here the trail is straight for 13 metres, with nothing in the way.
const STRAIGHT := 190

var trail: Array


## Nobody is about but whoever a test brings.
func prepare() -> void:
	home = _open("forest")
	await seconds(0.3)
	home._until_hiker = INF
	home._until_ranger = INF
	for hiker: Node3D in home.hikers():
		hiker.free()
	home.outdoors.set_hour(12.0)
	home.trouble.creature._home = home
	trail = home.woods.trail


func _hiker(along: int) -> Node3D:
	return home.welcome("person", "Hiker", trail[along])


## Somebody who was attacked, so many metres to the right of a point of the trail.
func _victim(along: int, beside := 0.0) -> Node3D:
	var right: Vector3 = (trail[along + 1] - trail[along]).normalized().cross(Vector3.UP)
	var body: Node3D = home.welcome("person", "Hiker", trail[along] + right * beside)
	await seconds(0.1)
	home.trouble.creature._strike(body)
	await seconds(1.0)
	return body


func _crew(title: String) -> Array:
	return home.living().filter(func(b: Node3D) -> bool: return b.title == title)


func _apart(a: Node3D, b: Node3D) -> float:
	return Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length()


## Kneeling next to somebody's chest or head.
func _is_with(who: Node3D, body: Node3D) -> bool:
	var chest: Vector3 = body._body.where("chest")
	return who.pose == "kneel" and Vector2(who.global_position.x - chest.x, who.global_position.z - chest.z).length() < 1.3


## Wait until somebody has been taken out of the woods.
func _gone(who: Node3D, limit: float, what: String) -> void:
	var id := who.get_instance_id()
	await until(func() -> bool: return not is_instance_id_valid(id), limit, what)


func _rang(service: String) -> int:
	return times_heard("emergency_call", {"service": service, "by": "phone"})


func test_what_somebody_on_the_trail_notices() -> void:
	var body := await _victim(STRAIGHT + 26)
	var who := _hiker(STRAIGHT)
	var sees := func(along: int, hour: float) -> bool:
		home.outdoors.set_hour(hour)
		who.global_position = trail[along]
		who.face(body.global_position)
		return home.trouble.witnesses.sees(who, body)
	check(sees.call(STRAIGHT, 12.0), "nothing 13 m ahead by day")
	check(not sees.call(STRAIGHT, 23.0), "something 13 m ahead, further than their torch reaches")
	check(sees.call(STRAIGHT + 14, 23.0), "nothing 6 m ahead by torchlight")
	who.rotate_y(PI)
	check(not home.trouble.witnesses.sees(who, body), "something behind their back")
	var tree: Vector3 = home.woods.trunks.filter(func(t: Vector3) -> bool: return t.z > 0.35 and absf(t.x) < 25.0 and absf(t.y) < 25.0)[0]
	home.outdoors.set_hour(12.0)
	body.global_position = Vector3(tree.x, 0, tree.y + tree.z + 1.4)  # they lie along Z
	body.global_rotation = Vector3.ZERO
	who.global_position = Vector3(tree.x, 0, tree.y - tree.z - 0.8)
	who.face(body.global_position)
	await seconds(0.1)
	check(not home.trouble.witnesses.sees(who, body), "something behind a tree")


func test_a_hiker_who_finds_somebody_rings_999_and_stays_with_them() -> void:
	var body := await _victim(STRAIGHT + 10)
	var hiker := _hiker(STRAIGHT - 14)
	home.hike(hiker, false)
	await until(func() -> bool: return _is_with(hiker, body), 60, "them kneeling down beside them")
	equal(times_heard("emergency_call"), 0, "calls before they even had a look")
	await until(func() -> bool: return hiker._body.calling, 20, "them getting their phone out")
	await until(func() -> bool: return _rang("ambulance") == 1 and _rang("police") == 1, 30, "them ringing 999")
	check(heard.any(func(h: Dictionary) -> bool: return h.event == "emergency_call" and h.alert and h.data.room == "old_oak"), "it isn't said where: %s" % [heard])
	check("already" in await refusal("call_999", {"service": "ambulance", "reason": "Somebody is lying on the trail"}), "one is on its way")
	var furthest := 0.0
	while not home.trouble.crews.is_near(body.global_position, 9.0) and furthest < 9.0:
		furthest = maxf(furthest, _apart(hiker, body))
		await get_tree().physics_frame
	check(furthest < 2.5, "they were %.1f m away while they waited" % furthest)
	await until(func() -> bool: return _crew("Paramedic").all(func(p: Node3D) -> bool: return p.pose == "kneel"), 120, "the paramedics seeing to them")
	check(is_instance_valid(hiker) and _apart(hiker, body) > 2.4 and _apart(hiker, body) < 7.0, "in the paramedics' way, or gone")
	await _gone(body, 200, "them being taken away")
	await _gone(hiker, 200, "the hiker going home")


func test_two_who_find_the_same_body_ring_once() -> void:
	var body := await _victim(STRAIGHT + 20)
	var one := _hiker(STRAIGHT)
	var other := _hiker(STRAIGHT + 36)
	home.hike(one, false)
	home.hike(other, true)
	var close := INF
	for i in 60 * 45:
		await get_tree().physics_frame
		close = minf(close, _apart(one, other))
	equal([_rang("ambulance"), _rang("police")], [1, 1], "calls")
	check(_apart(one, body) < 3.0 and _apart(other, body) < 3.0, "one of them left")
	check(close > 0.7, "they were %.2f m from each other" % close)


func test_the_ranger_comes_down_and_helps_too() -> void:
	var body := await _victim(122)  # below the tower
	await until(func() -> bool: return _is_with(home.scout, body), 90, "the ranger beside them")
	await until(func() -> bool: return _rang("ambulance") == 1, 40, "the ranger ringing 999")
	await _gone(body, 300, "them being taken away")
	await until(func() -> bool: return home.is_up(home.scout), 200, "the ranger going back up")


func test_nobody_goes_near_while_it_is_still_there() -> void:
	home.outdoors.set_hour(23.0)
	var body := await _victim(STRAIGHT + 20)
	var it: Node3D = home.trouble.creature
	it.visible = true
	it.set_physics_process(false)
	it._put(body.global_position + Vector3(0.8, 0, 0))
	var hiker := _hiker(STRAIGHT)
	home.hike(hiker, false)
	for i in 60 * 20:
		await get_tree().physics_frame
	check(_apart(hiker, it) > 4.0, "they walked right up to it: %.1f m" % _apart(hiker, it))
	it.visible = false
	await until(func() -> bool: return _is_with(hiker, body), 30, "them going to look once it has gone")


## Logs to sit on aren't trees.
func test_somebody_who_fell_over_a_log_is_seen() -> void:
	home.scout.free()
	var hiker: Node3D = home.welcome("person", "Hiker", home.CAMP + Vector3(4, 0, 4))
	hiker.obedient = true
	for turn in 4:
		var body: Node3D = home.welcome("person", "Hiker", home.CAMP + Vector3(1.5, 0, 1.5))
		body.rotation.y = turn * PI / 2
		await seconds(0.1)
		home.trouble.creature._strike(body)
		await seconds(1.5)
		var unseen := 0
		for i in 12:
			hiker.global_position = body.global_position + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 12) * 2.2
			hiker.look_at(body.global_position * Vector3(1, 0, 1) + Vector3.UP * hiker.global_position.y)
			unseen += int(not home.trouble.witnesses.sees(hiker, body))
		equal(unseen, 0, "sides from which nobody would see them")
		body.free()


# ---------- looking for others ----------
func _taken() -> int:
	return times_heard("emergency_help", {"service": "ambulance", "outcome": "casualty_taken_to_hospital"})


func _call(service: String, reason := "Somebody is lying on the trail") -> void:
	await ask("call_999", {"service": service, "reason": reason})


## Everybody who came has gone again, and each service can be called again.
func _all_over(limit: float) -> void:
	await until(func() -> bool: return not home.living().any(func(b: Node3D) -> bool: return b.has_meta("duty")), limit, "everybody leaving")
	await seconds(1.0)
	equal(home.trouble.crews._out, {}, "services that think they are still out")
	equal(home.trouble.down().size(), 0, "people still lying there")


func test_paramedics_come_back_for_everybody_they_are_told_about() -> void:
	home.scout.free()
	home.trouble.crews._out["police"] = Vector3.ZERO  # they stay out of it
	await _victim(121)
	await _victim(46)
	await _call("ambulance", "Someone collapsed next to the scout tower")
	var first: Array = home.trouble.down().filter(func(b: Node3D) -> bool: return b.has_meta("reported"))
	check(first.size() == 1 and home.far_from("scout_tower", first[0].global_position) < 8.0, "nobody was sent to the tower")
	await _call("ambulance", "There is a second one by the footbridge")
	check("already" in await refusal("call_999", {"service": "ambulance", "reason": "Hurry up"}), "both are known")
	await until(func() -> bool: return _taken() == 2, 700, "two people taken to hospital")
	home.trouble.crews._out.erase("police")
	await _all_over(60)


func test_paramedics_look_round_for_others() -> void:
	home.scout.free()
	home.trouble.crews._out["police"] = Vector3.ZERO
	var one := await _victim(60)
	var other := await _victim(64, 8.0)
	home.trouble.crews.tell("ambulance", one)
	await until(func() -> bool: return times_heard("emergency_help", {"service": "ambulance", "outcome": "another_casualty_found"}) == 1, 200, "them finding the other one")
	check(is_instance_valid(other) and other.has_meta("reported"), "it was somebody else they found")
	await until(func() -> bool: return _taken() == 2, 500, "both being taken to hospital")
	home.trouble.crews._out.erase("police")
	await _all_over(60)


func test_police_search_the_woods_and_everybody_is_taken() -> void:
	await _victim(60)
	await _victim(180)
	home.scout.free()
	var camper: Node3D = home.welcome("person", "Hiker", home.CAMP + Vector3(1.5, 0, 1.5))
	await seconds(0.1)
	home.trouble.creature._strike(camper)
	await _call("police", "A person is lying near the footbridge")
	await until(func() -> bool: return times_heard("emergency_call", {"service": "ambulance", "by": "police"}) == 1, 200, "the police asking for an ambulance")
	var in_the_way := 0
	for i in 60 * 1000:
		await get_tree().physics_frame
		if _taken() == 3:
			break
		for body: Node3D in home.living().filter(func(b: Node3D) -> bool: return b.has_meta("down") and b.has_meta("crew")):
			in_the_way += home.living().filter(func(b: Node3D) -> bool: return b != body and not b.has_meta("down") and b.get_meta("duty", "") != "ambulance" and _apart(b, body) < 1.8).size()
	equal(_taken(), 3, "people taken to hospital")
	equal(times_heard("emergency_help", {"outcome": "another_casualty_found"}), 2, "others who were found")
	check(in_the_way < 60, "for %d moments somebody was in the paramedics' way" % in_the_way)
	await until(func() -> bool: return times_heard("emergency_help", {"service": "police", "outcome": "area_secured"}) == 1, 300, "the police being done")
	await _all_over(200)


func test_whoever_searches_goes_on_where_they_were_held_up() -> void:
	home.scout.free()
	var officer: Node3D = _hiker(20)
	officer.set_meta("crew", true)
	officer.set_meta("duty", "police")
	var way: Array = home.woods.trail.slice(20, 200)
	var over := [false]
	var search := func() -> void:
		await home.trouble.crews._search(officer, way)
		over[0] = true
	search.call()
	var furthest := 0
	var back := 0
	for i in 60 * 120:
		await get_tree().physics_frame
		if over[0]:
			break
		if i == 60 * 50:
			officer.interrupt()
		var at: int = home.woods.closest(officer.global_position)
		furthest = maxi(furthest, at)
		back = maxi(back, furthest - at)
	check(over[0] and furthest >= 198, "they gave up at %d" % furthest)
	check(back < 4, "they went back %d points" % back)


func test_the_police_want_to_know_what_the_hiker_saw() -> void:
	home.scout.free()
	await _victim(60)
	var hiker := _hiker(52)
	home.hike(hiker, false)
	var talked := 0
	var looks := 0
	for i in 60 * 300:
		await get_tree().physics_frame
		if not is_instance_valid(hiker):
			break
		for officer: Node3D in _crew("Police officer"):
			var to := (officer.global_position - hiker.global_position) * Vector3(1, 0, 1)
			# Not whoever just stands near with their notebook out: the one who is asking them.
			if officer.get_meta("asking", 0) == hiker.get_instance_id() and to.length() < 1.8 and officer.pose == "phone" and hiker.pose == "stand":
				talked += 1
				looks += int(-hiker.global_basis.z.dot(to) > to.length() * 0.9 and officer.global_basis.z.dot(to) > to.length() * 0.9)
	check(talked > 60 * 10, "nobody asked them anything (%d)" % talked)
	check(looks > talked * 0.8, "they looked at each other for %d of %d moments" % [looks, talked])
	check(not is_instance_valid(hiker), "they never went home")


func test_paramedics_bring_the_police() -> void:
	home.scout.free()
	await _victim(130)  # far enough away that the police meet them there
	await _call("ambulance")
	await until(func() -> bool: return times_heard("emergency_call", {"service": "police", "by": "paramedics"}) == 1, 200, "the paramedics asking for the police")
	await until(func() -> bool: return times_heard("emergency_help", {"service": "police", "outcome": "area_secured"}) == 1, 500, "the police having a look round")


func test_whoever_is_called_for_nothing_looks_round_where_they_were_sent() -> void:
	home.scout.free()
	await _call("ambulance", "I think someone fell at the old oak")
	var closest := [INF]
	await until(func() -> bool:
		for medic: Node3D in _crew("Paramedic"):
			closest[0] = minf(closest[0], home.far_from("old_oak", medic.global_position))
		return times_heard("emergency_help", {"service": "ambulance", "outcome": "nobody_found"}) == 1, 400, "them giving up")
	check(closest[0] < 6.0, "they never got closer to the oak than %.1f m" % closest[0])
	await _all_over(60)


# ---------- while it is about ----------
func test_it_keeps_away_from_whoever_came_to_help() -> void:
	home.scout.free()
	var it: Node3D = home.trouble.creature
	home.outdoors.set_hour(23.0)
	it.summon(home)
	for hiker: Node3D in home.hikers():
		hiker.free()
	var hiker := _hiker(60)
	var other := _hiker(180)
	hiker.obedient = true
	other.obedient = true
	equal(it._targets().size(), 2, "people it could go after")
	var officer: Node3D = home.welcome("person", "Police officer", home.woods.trail[66])
	home.trouble.crews._out["police"] = {}
	officer.set_meta("crew", true)
	officer.set_meta("duty", "police")
	equal(it._targets(), [other], "people it could go after with an officer there")
	other.free()
	it._put(home.woods.trail[74])
	it._prey = hiker
	it._patience = -100.0
	await seconds(20.0)
	equal(times_heard("scream"), 0, "screams next to an officer")
	equal(home.hikers().size(), 1, "hikers, as nobody new turns up")
	check(_apart(it, officer) > 9.0, "it is only %.1f m from the officer" % _apart(it, officer))


func test_whoever_sees_it_runs_and_rings_from_further_away() -> void:
	home.scout.free()
	home.outdoors.set_hour(23.0)
	var it: Node3D = home.trouble.creature
	it.summon(home)
	for hiker: Node3D in home.hikers():
		hiker.free()
	var body := await _victim(STRAIGHT + 8)
	it._wait = 1000.0
	it._way = []
	it._patience = 1000.0
	it._put(body.global_position + Vector3(0.8, 0, 0))
	var hiker := _hiker(STRAIGHT - 8)
	home.hike(hiker, false)
	await until(func() -> bool: return hiker.has_meta("found"), 20, "them noticing")
	var before := _apart(hiker, it)
	var quickest := 0.0
	for i in 60 * 40:
		await get_tree().physics_frame
		quickest = maxf(quickest, hiker._body.walking)
		if hiker._body.calling:
			break
	check(hiker._body.calling, "they never rang")
	check(quickest > 2.5, "they strolled off at %.1f m/s" % quickest)
	check(_apart(hiker, it) > before + 5.0, "they rang %.1f m from it, and saw it from %.1f m" % [_apart(hiker, it), before])
	await until(func() -> bool: return _rang("ambulance") == 1, 30, "them ringing 999")
	it._put(home.woods.trail[60])
	await until(func() -> bool: return _is_with(hiker, body), 60, "them going back to help")


func test_nobody_falls_across_somebody_else_or_into_a_tree() -> void:
	home.scout.free()
	var tree: Vector3 = home.woods.trunks.filter(func(t: Vector3) -> bool: return t.z > 0.3 and t.z < 0.4 and absf(t.x) < 20.0 and absf(t.y) < 20.0)[0]
	var joints := ["head", "chest", "hips", "ankle_left", "ankle_right"]
	var closest := INF
	var trunk := INF
	for turn in 6:
		var body := await _victim(60)
		var chest: Vector3 = body._body.where("chest")
		var helper: Node3D = home.welcome("person", "Hiker", chest + Vector3.FORWARD.rotated(Vector3.UP, turn * TAU / 6) * 0.74)
		var walker: Node3D = home.welcome("person", "Hiker", Vector3(tree.x, 0, tree.y) + Vector3.FORWARD.rotated(Vector3.UP, turn * TAU / 6) * (tree.z + 0.35))
		walker.rotation.y = turn * 1.3
		await seconds(0.1)
		helper.face(chest)
		helper._body.calling = true
		home.trouble.creature._strike(helper)
		home.trouble.creature._strike(walker)
		await seconds(2.0)
		check(not helper._body.calling, "they are still on the phone")
		check(_apart(helper, body) < 2.2, "they were thrown %.1f m" % _apart(helper, body))
		for one: String in joints:
			var at: Vector3 = helper._body.where(one)
			var by: Vector3 = walker._body.where(one)
			trunk = minf(trunk, Vector2(by.x - tree.x, by.z - tree.y).length() - tree.z)
			for other: String in joints:
				var to: Vector3 = body._body.where(other)
				closest = minf(closest, Vector2(at.x - to.x, at.z - to.z).length())
		for somebody: Node3D in [body, helper, walker]:
			somebody.free()
	check(closest > 0.4, "somebody lies across somebody else: %.2f m" % closest)
	check(trunk > 0.05, "somebody lies in a tree: %.2f m" % trunk)


func test_whoever_hears_a_scream_stops_and_looks_that_way() -> void:
	home.scout.free()
	var hiker := _hiker(60)
	home.hike(hiker, false)
	await seconds(2.0)
	var body := await _victim(110)
	var stood := 0
	var looked := 0
	for i in 60 * 12:
		await get_tree().physics_frame
		if hiker._body.walking < 0.05:
			var to := (body.global_position - hiker.global_position) * Vector3(1, 0, 1)
			stood += 1
			looked += int(hiker._body.searching and -hiker.global_basis.z.dot(to.normalized()) > 0.95)
	check(stood > 60 * 3 and looked > stood * 0.7, "they stood there for %d moments and looked that way for %d" % [stood, looked])
	await until(func() -> bool: return hiker._body.walking > 0.5, 10, "them walking on")


## Such as when somebody picked them up and put them down again.
func test_a_hiker_who_is_somewhere_else_walks_back_to_the_trail_round_the_trees() -> void:
	home.scout.free()
	var into := 0
	for along: int in [30, 90, 150]:
		var hiker := _hiker(along)
		home.hike(hiker, false)
		await seconds(3.0)
		hiker.global_position = home.CAMP + Vector3(1.2, 0, -1.2)
		hiker.interrupt()
		var back := false
		for i in 60 * 40:
			await get_tree().physics_frame
			var at := hiker.global_position
			into += int(home.woods.trunks.any(func(t: Vector3) -> bool: return Vector2(t.x - at.x, t.y - at.z).length() < t.z))
			if home.woods.trail.any(func(p: Vector3) -> bool: return p.distance_to(at) < 0.4) and i > 60:
				back = true
				break
		check(back, "they never got back to the trail")
		hiker.free()
	equal(into, 0, "moments in a tree")


# ---------- leaving ----------
func test_nobody_hangs_about_in_the_car_park() -> void:
	home.scout.free()
	await _call("police", "Somebody is screaming at the creek")
	var waits := {}
	var longest := 0
	for i in 60 * 400:
		await get_tree().physics_frame
		for officer: Node3D in _crew("Police officer"):
			var id := officer.get_instance_id()
			if officer.global_position.distance_to(home.woods.access[0]) < 1.5 and officer._body.walking < 0.05:
				waits[id] = waits.get(id, 0) + 1
				longest = maxi(longest, waits[id])
		if home.trouble.crews._out.is_empty():
			break
	equal(home.trouble.crews._out, {}, "services still out")
	check(longest < 60 * 3, "somebody stood there for %d s" % (longest / 60))


func test_an_officer_who_is_carried_off_still_walks_out() -> void:
	home.scout.free()
	await _call("police", "Somebody is screaming near the footbridge")
	await until(func() -> bool: return times_heard("emergency_help", {"service": "police"}) == 1, 300, "the police being done")
	await seconds(4.0)
	var officer: Node3D = _crew("Police officer")[0]
	officer.carried = true
	officer.global_position = home.CAMP + Vector3(1.2, 0, -1.2)
	await seconds(1.0)
	officer.carried = false
	var last := Vector3.ZERO
	for i in 60 * 200:
		await get_tree().physics_frame
		if not is_instance_valid(officer) or officer.is_queued_for_deletion():
			break
		last = officer.global_position
	check(last.distance_to(home.woods.access[0]) < 2.0, "they vanished %.0f m from the car park" % last.distance_to(home.woods.access[0]))


func test_whoever_they_have_found_cant_be_taken_away_from_them() -> void:
	home.scout.free()
	home.trouble.crews._out["police"] = {}
	home.trouble.crews.tell("ambulance", null, home.woods.trail[60])
	await until(func() -> bool: return _crew("Paramedic").size() == 2, 60, "the paramedics")
	var body := await _victim(60, 6.0)
	await until(func() -> bool: return not is_instance_valid(body) or body.has_meta("reported"), 200, "them finding somebody")
	await until(func() -> bool: return _crew("Paramedic").all(func(p: Node3D) -> bool: return p._body.bearing), 90, "them fetching the stretcher")
	check(body.has_meta("crew"), "somebody could still delete them")
	await until(func() -> bool: return _taken() == 1, 300, "them being taken to hospital")


# ---------- how the evening goes ----------
func test_the_ranger_goes_to_see_who_screamed() -> void:
	var body := await _victim(STRAIGHT)
	check(not home.trouble.witnesses.sees(home.scout, body), "the ranger can see them from up there")
	await until(func() -> bool: return _is_with(home.scout, body), 120, "the ranger beside them")
	await until(func() -> bool: return _rang("ambulance") == 1, 40, "the ranger ringing 999")


func test_hikers_go_to_see_who_screamed_or_get_out() -> void:
	home.scout.free()
	for brave: float in [1.0, 0.0]:
		home.trouble.witnesses.brave = brave
		var hiker := _hiker(60)
		home.hike(hiker, false)
		await seconds(1.0)
		var body := await _victim(130)
		if brave:
			await until(func() -> bool: return _is_with(hiker, body), 90, "the hiker beside them")
			hiker.free()
		else:
			for i in 60 * 90:
				await get_tree().physics_frame
				if not is_instance_valid(hiker) or hiker.has_meta("found"):
					break
			check(not is_instance_valid(hiker), "they stayed about")
		body.free()


func test_police_who_hear_a_scream_go_to_see() -> void:
	home.scout.free()
	home.outdoors.set_hour(23.0)
	await _call("police", "Somebody is screaming at the creek")
	await until(func() -> bool: return _crew("Police officer").size() == 2 and _crew("Police officer").all(func(o: Node3D) -> bool: return o._body.searching), 120, "them searching")
	await seconds(35.0)
	await _victim(99)  # right where they began
	check(_crew("Police officer").all(func(o: Node3D) -> bool: return o.global_position.distance_to(home.woods.trail[99]) > 16.0), "they are still there")
	await until(func() -> bool: return times_heard("emergency_help", {"service": "police", "outcome": "another_casualty_found"}) == 1, 240, "the police finding them")
	equal(times_heard("emergency_help", {"outcome": "searched_nobody_found"}), 0, "times they gave up before that")
	await until(func() -> bool: return _taken() == 1, 300, "them being taken to hospital")


func test_it_gets_more_careful_every_time() -> void:
	home.outdoors.set_hour(23.0)
	home.scout.free()
	var it: Node3D = home.trouble.creature
	it.summon(home)
	for hiker: Node3D in home.hikers():
		hiker.free()
	var waits: Array[float] = []
	for i in 4:
		await _victim(40 + i * 40)
		waits.append(it._patience)
	check(waits[0] < 110.0 and waits[3] > 180.0, "it waits %s seconds" % [waits])


func test_nobody_appears_out_of_nowhere() -> void:
	home.outdoors.set_hour(23.0)
	home.scout.free()
	var it: Node3D = home.trouble.creature
	it.summon(home)
	for hiker: Node3D in home.hikers():
		hiker.free()
	it._patience = -100.0
	home._until_hiker = 500.0
	var where := Vector3.INF
	for i in 60 * 30:
		await get_tree().physics_frame
		if home.hikers():
			where = home.hikers()[0].global_position
			break
	check(where.distance_to(home.woods.access[0]) < 1.0, "somebody appeared at %s" % where)


func test_another_ranger_comes_in_the_morning() -> void:
	home._until_ranger = 5.0
	home.outdoors.set_hour(2.0)
	home.scout.free()
	await seconds(5.0)
	check(not is_instance_valid(home.scout), "there is one in the middle of the night")
	home.outdoors.set_hour(10.0)
	await until(func() -> bool: return is_instance_valid(home.scout), 60, "another ranger")
	if is_instance_valid(home.scout):
		check(home.scout.global_position.distance_to(home.woods.access[0]) < 2.0, "they appeared at %s" % home.scout.global_position)
		await until(func() -> bool: return home.is_up(home.scout), 200, "them going up the tower")


func test_somebody_who_never_made_it_to_the_trail_is_found_too() -> void:
	home.outdoors.set_hour(23.0)
	home.trouble.creature._home = home
	var outermost: Array = home.woods.access.filter(func(at: Vector3) -> bool: return home.trouble.creature.is_far_enough_in(at))
	check(outermost[0].distance_to(home.woods.trail[0]) > 8.0, "that is nearly on the trail: %.1f m" % outermost[0].distance_to(home.woods.trail[0]))
	var body: Node3D = home.welcome("person", "Hiker", outermost[0])
	await seconds(0.1)
	home.trouble.creature._strike(body)
	check(heard.any(func(h: Dictionary) -> bool: return h.event == "scream" and h.data.get("near", h.data.get("room", "")) == "trailhead"), "it isn't said where the scream came from")
	await until(func() -> bool: return _is_with(home.scout, body), 150, "the ranger beside them")
	await until(func() -> bool: return _taken() == 1, 400, "them being taken to hospital")


func test_whoever_reaches_the_car_park_is_safe() -> void:
	home.outdoors.set_hour(23.0)
	home.scout.free()
	var it: Node3D = home.trouble.creature
	it.summon(home)
	for hiker: Node3D in home.hikers():
		hiker.free()
	# The last few metres before it, that it could still get to.
	var last: Array = home.woods.access.filter(func(at: Vector3) -> bool: return home.navigation.plot.has_point(Vector2(at.x, at.z)))
	var hiker: Node3D = home.welcome("person", "Hiker", last[0])
	hiker.obedient = true
	it._put(home.woods.access[-1])
	it._prey = hiker
	it._patience = -100.0
	home._until_hiker = INF
	for i in 60 * 15:
		await get_tree().physics_frame
		home._until_hiker = INF
	check(not hiker.has_meta("down"), "it got them in the car park")
