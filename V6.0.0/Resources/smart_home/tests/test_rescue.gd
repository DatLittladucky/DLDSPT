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
	while _crew("Paramedic").is_empty() and furthest < 9.0:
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
