extends Node
## Whoever comes across somebody lying in the woods, and what they do about it.

const Navigation := preload("res://scripts/navigation.gd")
## From how far away you notice somebody on the ground, by day and by the light of a torch.
const BY_DAY := 16.0
const BY_TORCH := 9.0
const RUN := 2.3
const FLEE := 3.1
const BRISK := 1.7
## How far from somebody on the ground you keep out of the way, and how close a crew is when you make room for it.
const ASIDE := 3.4
const COMING := 9.0
## Nobody goes to help while what did it is still this close.
const TOO_CLOSE := 8.0
const EARSHOT := 70.0
const ATTACKED := "Something came out of the trees and attacked somebody"
## How many seconds they stay if nobody comes.
const PATIENCE := 600.0

var home: Node3D:
	get:
		return get_parent().home
## How likely a hiker is to go and see who screamed, instead of getting out of there.
var brave := 0.7
var _until_look := 0.0


# ---------- noticing ----------
func _physics_process(delta: float) -> void:
	_until_look -= delta
	if _until_look > 0.0:
		return
	_until_look = 0.25
	var down: Array = get_parent().down()
	if down.is_empty():
		return
	for who: Node3D in home.living():
		if not _has_eyes_open(who):
			continue
		for body: Node3D in down:
			if _is_new(who, body) and sees(who, body):
				who.set_meta("found", body)
				who.interrupt()
				break


## Hikers, the ranger unless on the ladder, and whoever of a crew is searching. Not while they are with somebody already.
func _has_eyes_open(who: Node3D) -> bool:
	if who.has_meta("found") or not is_fine(who):
		return false
	return who._body.searching if who.has_meta("crew") else who.pose != "climb"


## Whether they'd stop for this one. Paramedics go on past whoever will be fetched anyway, and officers past whoever is
## being looked after.
func _is_new(who: Node3D, body: Node3D) -> bool:
	if body.get_instance_id() in who.get_meta("knows", []):
		return false
	match who.get_meta("duty", ""):
		"":
			return true
		"ambulance":
			return not body.has_meta("reported")
	return not body.has_meta("guarded") and not body.has_meta("crew")


## Whether somebody would notice a body from where they are, looking the way they do.
func sees(who: Node3D, body: Node3D) -> bool:
	var to := (body.global_position - who.global_position) * Vector3(1, 0, 1)
	var far := to.length()
	if far > (BY_DAY if home.outdoors.daylight() > 0.35 else BY_TORCH):
		return false
	if far > 2.0 and -who.global_basis.z.dot(to) < far * (0.0 if who._body.searching else 0.4):
		return false
	return ["head", "hips"].any(func(joint: String) -> bool: return not home.woods.is_hidden(body._body.where(joint), who.global_position))


## Still about, and unhurt.
func is_fine(who: Variant) -> bool:
	return is_instance_valid(who) and not who.has_meta("down") and not who.is_queued_for_deletion()


## Whether there is still something they can do for whoever is down.
func matters(who: Variant, body: Variant) -> bool:
	return is_fine(who) and is_instance_valid(body) and body.has_meta("down")


## Hikers and the ranger stop when they hear a scream, unless they are busy with somebody.
func hear(at: Vector3) -> void:
	for who: Variant in home.hikers() + [home.scout]:
		if is_fine(who) and not who.has_meta("found") and who.global_position.distance_to(at) < EARSHOT:
			who.set_meta("heard", at)
			who.interrupt()


## They look that way for a moment.
func listen(who: Node3D) -> void:
	var at: Vector3 = who.get_meta("heard")
	who.remove_meta("heard")
	who.pose = "stand"
	await who.stay(randf_range(0.1, 0.6))
	if not is_fine(who):
		return
	who.face(at)
	who._body.searching = true
	await who.stay(randf_range(4, 9))
	if is_instance_valid(who):
		who._body.searching = false


## They follow the trail to where a scream came from, and have a look round if they haven't found anybody by then.
func go_and_look(who: Node3D, at: Vector3) -> void:
	var pace: float = who.pace
	who.pace = BRISK
	var way: Array = home.woods.way_along(who.global_position, at)
	if way[0].distance_to(who.global_position) < 1.0 or await who.walk_to(way[0]):
		if await who.walk_along(PackedVector3Array(way)):
			who._body.searching = true
			await who.stay(randf_range(5, 9))
	if is_instance_valid(who):
		who._body.searching = false
		who.pace = pace


# ---------- helping ----------
## They can't believe it, run over, see how bad it is and ring 999. Then they wait there until somebody has taken over.
func help(who: Node3D) -> void:
	var body: Variant = who.get_meta("found")
	var pace: float = who.pace
	who.pose = "stand"
	if matters(who, body) and get_parent().crews.is_near(body.global_position, COMING):
		who.face(body.global_position)
		await who.stay(randf_range(3, 7))  # somebody is seeing to them, so they have a look and turn back
	else:
		if _is_dangerous(body):
			await _run_for_it(who)
			await _ring(who, body, ATTACKED)
		await go_and_see(who, body)
		await _ring(who, body)
		await wait_with(who, body)
		await _tell_the_police(who)
	if is_fine(who):
		who.pace = pace
		done_with(who, body)


## They go on with whatever they were doing, and don't stop for the same body again.
func done_with(who: Node3D, body: Variant) -> void:
	who.pose = "stand"
	who.set_meta("knows", who.get_meta("knows", []) + ([body.get_instance_id()] if is_instance_valid(body) else [0]))
	who.remove_meta("found")
	who.remove_meta("spot")


## Run over and kneel down beside them, once it looks safe.
func go_and_see(who: Node3D, body: Variant, shocked := true) -> void:
	if shocked and matters(who, body):
		who.face(body.global_position)
		await who.stay(randf_range(0.8, 1.6))
	while matters(who, body) and _is_dangerous(body):
		who.face(body.global_position)
		await who.stay(0.5)
	who.pace = maxf(who.pace, RUN)
	for attempt in 3:
		if not matters(who, body):
			return
		var spot := _beside(who, body)
		who.set_meta("spot", spot)
		if await who.walk_to(spot):
			break
	if matters(who, body):
		who.face(body._body.where("chest"))
		who.pose = "kneel"
		for moment in randi_range(6, 12):
			if _wanted_elsewhere(who, body):
				break
			await who.stay(0.5)


## An officer gets up out of the paramedics' way as soon as those are there.
func _wanted_elsewhere(who: Node3D, body: Variant) -> bool:
	return is_instance_valid(body) and who.get_meta("duty", "") == "police" and get_parent().crews.is_near(body.global_position, 5.0, "ambulance")


func _is_dangerous(body: Variant) -> bool:
	var it: Node3D = get_parent().creature
	return is_instance_valid(body) and it.visible and it.global_position.distance_to(body.global_position) < TOO_CLOSE


## They see what did it, freeze, and then run along the trail until they are well away from it.
func _run_for_it(who: Node3D) -> void:
	var it: Node3D = get_parent().creature
	who.pose = "stand"
	who._body.calling = false
	who._body.searching = false
	who.face(it.global_position)
	await who.stay(randf_range(0.4, 1.1))
	if not is_fine(who):
		return
	who.pace = FLEE
	var trail: Array = home.woods.trail
	var here: int = home.woods.closest(who.global_position)
	var ways: Array = [1, -1].map(func(turn: int) -> Array: return range(2, 44).map(func(i: int) -> Vector3: return trail[posmod(here + i * turn, trail.size())]))
	ways.sort_custom(func(a: Array, b: Array) -> bool: return a[16].distance_to(it.global_position) > b[16].distance_to(it.global_position))
	await who.walk_along(PackedVector3Array(ways[0]))
	if is_fine(who):
		who.face(it.global_position)


## From up the tower they ring at once, and wait until it has gone.
func watch(who: Node3D) -> void:
	if not who.has_meta("found"):
		return
	var body: Variant = who.get_meta("found")
	if not matters(who, body) or not _is_dangerous(body):
		return
	who.pose = "stand"
	who.face(body.global_position)
	await _ring(who, body, ATTACKED)
	while matters(who, body) and _is_dangerous(body):
		who.face(body.global_position)
		await who.stay(0.5)


## Only the first of them rings, and they stay on the line for a while.
func _ring(who: Node3D, body: Variant, says := "") -> void:
	if not matters(who, body) or body.has_meta("rung"):
		return
	body.set_meta("rung", true)
	who._body.calling = true
	await who.stay(randf_range(5, 9))
	if matters(who, body):
		for service: String in ["ambulance", "police"]:
			if get_parent().crews.tell(service, body):
				home.report("emergency_call", {"service": service, "reason": says if says else get_parent().crews.HURT, "by": "phone"}.merged(home.nearby(body.global_position)), true)
		await who.stay(randf_range(6, 12))
	if is_instance_valid(who):
		who._body.calling = false


## Kneel with them, get up now and then to look out for help, and keep out of its way when it comes.
func wait_with(who: Node3D, body: Variant, left := PATIENCE, help_is := "") -> void:
	var change := randf_range(6, 14)
	while matters(who, body) and left > 0.0 and not get_parent().crews.is_near(body.global_position, COMING, help_is):
		if not who.has_meta("duty") and _is_dangerous(body):  # it has come back
			await _run_for_it(who)
			await go_and_see(who, body, false)
			continue
		change -= 0.5
		left -= 0.5
		if change <= 0.0:
			change = randf_range(8, 18)
			var looks_out: bool = who.pose == "kneel"
			who.pose = "stand" if looks_out else "kneel"
			who._body.searching = looks_out
			who.face(home.woods.way_out(who.global_position)[8] if looks_out else body._body.where("chest"))
		await who.stay(0.5)
	if not is_fine(who):
		return
	who._body.searching = false
	who.pose = "stand"
	if matters(who, body) and left > 0.0:
		var spot := aside(who, body.global_position)
		who.set_meta("spot", spot)
		await who.walk_to(spot)
	var place := who.global_position
	while matters(who, body) and left > 0.0:
		place = body.global_position
		who.face(place)
		await who.stay(1.0)
		left -= 1.0
	for i in 60:  # they see them off
		if not is_fine(who) or not get_parent().crews.is_near(place, COMING, "ambulance"):
			break
		await who.stay(1.0)


## If an officer is there, they wait until they have been asked what they saw.
func _tell_the_police(who: Node3D) -> void:
	if not is_fine(who):
		return
	who.set_meta("witness", true)
	for i in 90:
		if not is_fine(who) or not who.has_meta("witness") or not get_parent().crews.is_near(who.global_position, COMING, "police"):
			break
		await who.stay(1.0)
	if is_instance_valid(who):
		who.remove_meta("witness")


# ---------- where to be ----------
## Next to their chest on either side, or at their head.
func _beside(who: Node3D, body: Node3D) -> Vector3:
	var chest: Vector3 = body._body.where("chest")
	var up: Vector3 = ((chest - body._body.where("hips")) * Vector3(1, 0, 1)).normalized()
	var side := up.cross(Vector3.UP)
	return _best(who, [chest + side * 0.74, chest - side * 0.74, chest + up * 1.15], 0.95)


## Off the trail and away from where the crew comes along, with a view of what is going on.
func aside(who: Node3D, at: Vector3) -> Vector3:
	var trail: Array = home.woods.trail
	var spots: Array = range(16).map(func(i: int) -> Vector3: return at + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 16.0) * ASIDE)
	var clear := spots.filter(func(spot: Vector3) -> bool:
		return trail.all(func(point: Vector3) -> bool: return Vector2(point.x - spot.x, point.z - spot.z).length() > 1.5))
	return _best(who, clear if clear else spots, 1.3)


## The closest of these places that isn't inside a tree and leaves everybody else enough room.
func _best(who: Node3D, spots: Array, apart: float) -> Vector3:
	var best: Vector3 = spots[0]
	var least := INF
	for spot: Vector3 in spots:
		var cost := spot.distance_to(who.global_position)
		if not home.navigation.is_free(home.navigation.cell_of(spot), Navigation.PERSON):
			cost += 50.0
		for other: Node3D in home.living():
			if other != who:
				var theirs: Vector3 = other.get_meta("spot", other.global_position)
				cost += 30.0 * maxf(0.0, apart - Vector2(theirs.x - spot.x, theirs.z - spot.z).length())
		if cost < least:
			least = cost
			best = spot
	return best
