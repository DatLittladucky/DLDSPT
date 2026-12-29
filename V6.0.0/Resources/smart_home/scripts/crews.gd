extends Node
## Who comes to the woods when somebody rings 999, and what they do there. Nobody leaves before they have looked for
## others who are hurt, and everybody they know of has been taken to hospital.

const Vehicle := preload("res://scripts/vehicle.gd")
const Shapes := preload("res://scripts/shapes.gd")
const Navigation := preload("res://scripts/navigation.gd")
const Town := preload("res://scripts/trouble.gd")
const Stretcher := preload("res://scripts/stretcher.gd")
const HURRY := 1.75
const SEARCHING := 1.45
const CAREFULLY := 1.26  # with somebody on the stretcher
## How many points of the trail one of a crew walks behind the other.
const BEHIND := 5
## How far from whoever they are seeing to the paramedics look for others.
const ROUND := 6.5
const HURT := "Somebody is lying here, badly hurt"

var home: Node3D:
	get:
		return get_parent().home
var witnesses: Node:
	get:
		return get_parent().witnesses
## Services that have been sent for: where to, and whether that was for somebody who is down.
var _out := {}
## Seconds from the call until a vehicle gets out here, and from then until its crew sets off on foot.
var response := Vector2(600, 1020)
var kit_up := Vector2(45, 110)
var beacons: Node3D  # the van with the blue lights
var _track := Curve3D.new()  # the way the van comes, up the track to where it stops
var _along := 0.0  # how far along that it is
var _lit: Array[Node3D] = []  # its headlights, which are only on while it is moving
var _parked := 0
const VAN := Vector3(-23.3, 0, 17.0)
const LONG := 1.5  # from the middle of the van to either axle, more or less
var _screams: Array[Vector3] = []  # that nobody has gone to see about since the police came


# ---------- being called ----------
## Somebody rings and says what is the matter. False if that service knew already.
func send(service: String, reason: String) -> bool:
	var said := reason.to_lower().replace("_", " ")
	var area := ""
	for one: String in home.CAMERAS:
		if one.replace("_", " ") in said:
			area = one
	return tell(service, _meant(area), home.CAMERAS[area][1] if area else home.woods.trail[0])


## Who a call is about: somebody close to the area it names, or else the first nobody has rung about yet.
func _meant(area: String) -> Node3D:
	var all: Array = get_parent().down()
	if area:
		var close := all.filter(func(b: Node3D) -> bool: return home.far_from(area, b.global_position) < 15.0)
		close.sort_custom(func(a: Node3D, b: Node3D) -> bool: return home.far_from(area, a.global_position) < home.far_from(area, b.global_position))
		if close:
			return close[0]
	var news := all.filter(func(b: Node3D) -> bool: return not b.has_meta("reported"))
	return news[0] if news else (all[0] if all else null)


## Sends a crew of two in along the trail to whoever is down, or else to a place. False if that service knew already.
func tell(service: String, body: Node3D, to := Vector3.ZERO) -> bool:
	var is_news := body != null and not body.has_meta("reported")
	if body != null:
		body.set_meta("reported", true)
	if _out.has(service):
		return is_news and service == "ambulance"  # they come back for everybody they are told about
	_out[service] = {"to": body.global_position if body else to, "for_somebody": body != null}
	_attend(service)
	return true


## Whether anybody on duty is this close to a place.
func is_near(at: Vector3, near: float, service := "") -> bool:
	return home.living().any(func(b: Node3D) -> bool:
		return b.has_meta("duty") and (service == "" or b.get_meta("duty") == service) and b.global_position.distance_to(at) < near)


## Nobody has been sent for, or they have all left again.
func is_quiet() -> bool:
	return _out.is_empty()


## Officers who hear a scream go there next.
func hear(at: Vector3) -> void:
	_screams.append(at)


func _attend(service: String) -> void:
	await get_tree().create_timer(randf_range(response.x, response.y), false, true).timeout
	_park(1)
	while _along < _stop():
		await get_tree().physics_frame
	await get_tree().create_timer(randf_range(kit_up.x, kit_up.y), false, true).timeout
	var access: Array = home.woods.access
	for wait in 20:  # one crew at a time gets out, but nobody waits for one that is standing about
		if not is_near(access[-1], 3.0):
			break
		await get_tree().create_timer(1.0, false, true).timeout
	home.report("emergency_vehicle_arrived", {"service": service}, true)
	var looks: Dictionary = Town.SERVICES[service]
	var crew: Array[Node3D] = []
	for i in 2:
		var helper: Node3D = home.welcome("person", looks.who, access[-1 - BEHIND * i], home.stranger(looks.wears))
		helper.set_meta("crew", true)
		helper.set_meta("duty", service)
		helper.pace = HURRY
		crew.append(helper)
	_report(service, await call("_help_from_" + service, crew))
	if service == "ambulance":  # they left together, with the stretcher
		for medic in crew:
			medic.queue_free()
	else:
		await _at_once([_leave.bind(crew[0], 0.0), _leave.bind(crew[1], 2.0)])
	_out.erase(service)
	_park(-1)
	if service == "ambulance" and _next() != null:
		tell(service, _next())  # somebody was found just as they left


## A van comes up the track with its lights going and stops half in the trailhead camera's picture. When nobody is left
## who came in it, it backs out the way it came.
func _park(change: int) -> void:
	_parked += change
	if beacons == null:
		for point: Vector3 in home.woods.access:
			_track.add_point(point)
		var on: Vector3 = (VAN - home.woods.access[-1]) * Vector3(1, 0, 1)
		_track.add_point(VAN)
		_track.add_point(VAN + on.normalized() * LONG)
		beacons = _van()
		_stand()
	beacons.visible = _parked > 0 or _along > 0.0


## How far along the track the middle of the van is once it has stopped.
func _stop() -> float:
	return _track.get_baked_length() - LONG


func _physics_process(delta: float) -> void:
	if beacons == null:
		return
	var goal := _stop() if _parked > 0 else 0.0
	for lamp in _lit:
		lamp.visible = _along != goal
	if _along == goal:
		beacons.visible = _parked > 0
		return
	var slowing := clampf(absf(goal - _along) * 0.7, 1.0, 5.0)
	_along = move_toward(_along, goal, slowing * delta)
	beacons.visible = true
	_stand()


## Puts the van where it has got to, sat on the slope.
func _stand() -> void:
	var here := _track.sample_baked(_along)
	var nose := (_track.sample_baked(_along + LONG) - _track.sample_baked(_along - LONG)) * Vector3(1, 0, 1)
	nose = nose.normalized()
	var side_on := nose.cross(Vector3.UP)
	var on := func(at: Vector3) -> Vector3: return Vector3(at.x, home.ground(at), at.z)
	var front: Vector3 = on.call(here + nose * LONG)
	var back: Vector3 = on.call(here - nose * LONG)
	var up: Vector3 = (on.call(here - side_on) - on.call(here + side_on)).cross(front - back).normalized()
	if up.y < 0:
		up = -up
	up = up.lerp(Vector3.UP, 0.6).normalized()  # its springs take up most of a bank
	beacons.basis = Basis.looking_at(-(front - back).slide(up).normalized(), up)
	beacons.position = (front + back) / 2 - up * 0.07


func _van() -> Node3D:
	var van := Node3D.new()
	add_child(van)
	_lit.clear()
	for x: float in [-0.62, 0.62]:
		var beam := SpotLight3D.new()
		beam.position = Vector3(x, 0.95, 2.5)
		beam.rotation = Vector3(-0.08, PI, 0)
		beam.spot_range = 30.0
		beam.spot_angle = 28.0
		beam.light_energy = 5.0
		beam.light_color = Color("fff0d0")
		van.add_child(beam)
		var lens := Shapes.box(van, Vector3(0.24, 0.11, 0.04), Vector3(x, 0.95, 2.47), _glowing(Color("fffbe8")), 0.02)
		lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_lit.append_array([beam, lens])
	Vehicle.build(van, Vehicle.VAN, Color("7d8285"))
	# Reflective squares along the side, which throw a camera's own light straight back.
	for k in 9:
		for x: float in [-0.96, 0.96]:
			var square := Shapes.box(van, Vector3(0.02, 0.2, 0.42), Vector3(x * 1.04, 0.93 + 0.1 * (k % 2), -1.85 + k * 0.45), _glowing(Color("f4f7d0") if k % 2 == 0 else Color("6d7a4a")), 0.0)
			square.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for z: float in [-1.9, 0.6]:
		Shapes.box(van, Vector3(1.3, 0.08, 0.3), Vector3(0, 2.33, z), Color("23262b"), 0.03)
	for side: float in [-0.45, 0.45]:
		var lamp := OmniLight3D.new()
		lamp.light_color = Color("2a6bff")
		lamp.omni_range = 26.0
		lamp.position = Vector3(side, 2.44, -1.9)  # at the back, to be seen from behind
		var lens := Shapes.box(lamp, Vector3(0.34, 0.16, 0.24), Vector3.ZERO, _glowing(Color("8fb4ff")), 0.05)
		lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		van.add_child(lamp)
		var flash := lamp.create_tween().set_loops()
		flash.tween_callback(lens.show)
		flash.tween_property(lamp, "light_energy", 6.0, 0.12).from(0.6)
		flash.tween_property(lamp, "light_energy", 0.6, 0.25)
		flash.tween_callback(lens.hide)
		flash.tween_interval(0.15 + side * 0.2)
	return van


func _glowing(color: Color) -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.albedo_color = color
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return look


func _report(service: String, outcome: String, body: Node3D = null) -> void:
	home.report("emergency_help", {"service": service, "outcome": outcome}.merged(home.nearby(body.global_position) if body else {}), true)


## Whoever they get to first on their way in to somebody they were told about. Nobody if there is nobody left to fetch.
func _next() -> Node3D:
	var waiting: Array = get_parent().down().filter(func(b: Node3D) -> bool: return not b.has_meta("crew"))
	var told := waiting.filter(func(b: Node3D) -> bool: return b.has_meta("reported"))
	if told.is_empty():
		return null
	for point: Vector3 in home.woods.way_in(told[0].global_position):
		for body: Node3D in waiting:
			if body.global_position.distance_to(point) < 3.0:
				body.set_meta("reported", true)
				return body
	return told[0]


# ---------- getting about ----------
## Does all of this at the same time. It's over when the last of it is.
func _at_once(things: Array) -> void:
	var left := [things.size()]
	for thing: Callable in things:
		var go := func() -> void:
			await thing.call()
			left[0] -= 1
		go.call()
	while left[0] > 0:
		await get_tree().physics_frame


func _between(from: Vector3, to: Vector3) -> Array:
	return Array(home.navigation.path(from, to, Navigation.PERSON))


func _walk(who: Node3D, way: Array) -> void:
	await who.walk_along(PackedVector3Array(way))


## The way out, only as far as where they got out.
func _to_the_van(from: Vector3) -> Array:
	var out: Array = home.woods.way_out(from)
	return out.slice(0, out.size() - home.woods.access.size() + 1)


## Back to the van, from wherever they are.
func _leave(who: Node3D, after: float) -> void:
	await who.stay(after)
	var out := _to_the_van(who.global_position)
	await _search(who, _between(who.global_position, out[0]) + out)
	who.queue_free()  # got in


## The first walks, and the second comes along behind it like a trailer, always as far away.
func _one_behind_the_other(first: Node3D, second: Node3D, way: Array, apart := 2.0 * Stretcher.REACH) -> void:
	var there := [false]
	var go := func() -> void:
		await _walk(first, way)
		there[0] = true
	go.call()
	while not there[0]:
		await get_tree().physics_frame
		var to := (first.global_position - second.global_position) * Vector3(1, 0, 1)
		var step := maxf(0.0, to.length() - apart)
		var at := second.global_position + to.normalized() * step
		second.global_position = Vector3(at.x, home.ground(at), at.z)
		second.rotation.y = lerp_angle(second.rotation.y, atan2(-to.x, -to.z), 0.2)
		second._body.walking = lerpf(second._body.walking, step * Engine.physics_ticks_per_second, 0.15)
	second._body.walking = 0.0


# ---------- searching ----------
## Goes along a way with their eyes open, and sees to whoever they come across.
func _search(who: Node3D, way: Array) -> void:
	for attempt in 60:  # there can always be something that stops them
		who.pose = "stand"
		who.pace = SEARCHING
		who._body.searching = true
		if _flat(who.global_position - way[0]) < 1.0 or await who.walk_to(way[0]):
			if await who.walk_along(PackedVector3Array(way)):
				break
			way = way.slice(-who.points_left)
		elif not who.has_meta("found"):
			way = way.slice(mini(10, way.size() - 1))  # there is no getting there, so on to the next bit
		if who.has_meta("found"):
			if who.get_meta("duty") == "ambulance":
				await _check_on(who)
			else:
				await _look_after(who)
		await who.stay(0.2)
	who._body.searching = false
	who.pace = HURRY


func _flat(way: Vector3) -> float:
	return Vector2(way.x, way.z).length()


## To wherever somebody has screamed since the police came, until it stays quiet.
func _follow_screams(officers: Array) -> void:
	while not _screams.is_empty():
		var at: Vector3 = _screams.pop_back()
		await _at_once(officers.map(func(who: Node3D) -> Callable: return _search_near.bind(who, at)))


func _search_near(who: Node3D, at: Vector3) -> void:
	await _search(who, home.woods.way_along(who.global_position, at))
	await _look_round(who, at)


## All the way round a place, one way or the other.
func _look_round(who: Node3D, middle: Vector3, turn := 1.0) -> void:
	var from := ((who.global_position - middle) * Vector3(1, 0, 1)).normalized()
	var way: Array = []
	var at := who.global_position
	for part: float in [0.17, 0.5, 0.83]:
		var next: Vector3 = home.navigation.closest(middle + from.rotated(Vector3.UP, turn * part * TAU) * ROUND, Navigation.PERSON)
		way += _between(at, next)
		at = next
	await _search(who, way)


## A paramedic sees how somebody else is, and has them fetched next.
func _check_on(who: Node3D) -> void:
	var body: Variant = who.get_meta("found")
	who._body.searching = false
	await witnesses.go_and_see(who, body, false)
	await _radio(who)
	if witnesses.matters(who, body):
		_report("ambulance", "another_casualty_found", body)
		tell("ambulance", body)
	witnesses.done_with(who, body)


## An officer stays with somebody until the paramedics have taken them.
func _look_after(who: Node3D) -> void:
	var body: Variant = who.get_meta("found")
	who._body.searching = false
	if witnesses.matters(who, body):
		body.set_meta("guarded", true)
		if not is_near(body.global_position, witnesses.COMING, "ambulance"):
			await witnesses.go_and_see(who, body, false)
			if not is_near(body.global_position, witnesses.COMING, "ambulance"):
				await _radio(who)
	if witnesses.matters(who, body):
		if not body.has_meta("reported"):
			_report("police", "another_casualty_found", body)
		_ask_for("ambulance", body, "police")
	await witnesses.wait_with(who, body, INF, "ambulance")
	witnesses.done_with(who, body)


func _radio(who: Node3D) -> void:
	who._body.calling = true
	await who.stay(randf_range(3, 5))
	who._body.calling = false


## Those who are here send for another service, if it isn't on its way yet.
func _ask_for(service: String, body: Node3D, by: String) -> void:
	var is_new := not _out.has(service)
	tell(service, body)
	if is_new:
		home.report("emergency_call", {"service": service, "reason": HURT, "by": by}.merged(home.nearby(body.global_position)), true)


# ---------- paramedics ----------
## They carry out one after the other, for as long as they know of anybody.
func _help_from_ambulance(crew: Array[Node3D]) -> String:
	var outcome := await _fetch(crew)
	while _next() != null:
		_report("ambulance", outcome)
		await crew[0].stay(5.0)  # for another stretcher
		outcome = await _fetch(crew)
	return outcome


## In with a stretcher, and out again with whoever they were told about, or whoever they find.
func _fetch(crew: Array[Node3D]) -> String:
	var inside: Vector3 = home.woods.access[-1]
	crew.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(inside) < b.global_position.distance_to(inside))
	var stretcher := Stretcher.new()
	home.add_child(stretcher)
	_bearing(crew, true)
	stretcher.in_hands(crew)
	var patient := _next()
	_is_for(crew, patient)
	var way: Array = home.woods.way_in(patient.global_position if patient else _out.ambulance.to)  # long enough to measure back along
	var place := _alongside(patient) if patient else _on_the_ground(way[-6], (way[-8] - way[-5]).normalized())
	var ends := await _bring(stretcher, crew, way.slice(home.woods.access.size() - 1), place)
	if not (is_instance_valid(patient) and patient.has_meta("down")):
		await _at_once([_look_round.bind(crew[0], place.origin, 1.0), _look_round.bind(crew[1], place.origin, -1.0)])
		patient = _next()
		if patient:
			_is_for(crew, patient)
			patient.set_meta("crew", true)  # from now on they belong together
			await _lift(stretcher, ends, place)
			crew.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(patient.global_position) < b.global_position.distance_to(patient.global_position))
			stretcher.in_hands(crew)
			place = _alongside(patient)
			ends = await _bring(stretcher, crew, _between(crew[0].global_position, patient.global_position), place)
	if patient:
		patient.set_meta("crew", true)
		await _see_to(patient, place, ends[0], ends[1])
		patient.remove_meta("down")
		await stretcher.take(patient)
	await _lift(stretcher, ends, place)
	for medic in crew:
		medic.pace = CAREFULLY if patient else HURRY
	var out := _to_the_van(place.origin)
	var further: Vector3 = out[mini(8, out.size() - 1)]
	if ends[1].global_position.distance_to(further) < ends[0].global_position.distance_to(further):
		ends.reverse()
	await _one_behind_the_other(ends[0], ends[1], _onto(out, ends[0], ends[1]))
	stretcher.queue_free()
	for medic in crew:
		medic.pace = HURRY
	_bearing(crew, false)
	return "casualty_taken_to_hospital" if patient else "nobody_found"


## Whom the paramedics are going to, so that they don't step aside for them.
func _is_for(crew: Array[Node3D], patient: Node3D) -> void:
	for medic in crew:
		medic.set_meta("patient", patient.get_instance_id() if patient else 0)


## They walk a stretcher along a way and put it down at a place. Returns who is at its foot end, and who at its head end.
func _bring(stretcher: Node3D, crew: Array[Node3D], way: Array, place: Transform3D) -> Array[Node3D]:
	var ends := _ends_of(place)
	# They leave the trail before they are there, and walk along where it's going to lie instead of turning back.
	var along: Vector3 = way[-1] - way[maxi(0, way.size() - 5)]
	var near := 1 if (ends[0] - ends[1]).dot(along) > 0.0 else 0
	while way.size() > BEHIND and (way[-1] - ends[near]).dot(along.normalized()) > -0.8:
		way.pop_back()
	await _one_behind_the_other(crew[0], crew[1], way + _between(way[-1], ends[near]) + [ends[1 - near]])
	await stretcher.put_down(place)
	_bearing(crew, false)
	return [crew[1 - near], crew[near]]  # the first of them went on to the far end


## Onto the way out, at the first point of it that whoever leads can get to without turning back through the stretcher.
func _onto(out: Array, leads: Node3D, follows: Node3D) -> Array:
	var ahead := ((leads.global_position - follows.global_position) * Vector3(1, 0, 1)).normalized()
	var first := 0
	while first < mini(10, out.size() - 1) and ((out[first] - leads.global_position) * Vector3(1, 0, 1)).normalized().dot(ahead) < -0.25:
		first += 1
	return _between(leads.global_position, out[first]) + out.slice(first)


## Each goes back to their end of it, and they pick it up.
func _lift(stretcher: Node3D, ends: Array[Node3D], place: Transform3D) -> void:
	var at := _ends_of(place)
	await _at_once([_walk.bind(ends[0], [at[0]]), _walk.bind(ends[1], [at[1]])])
	var out: Array = home.woods.way_out(place.origin)
	var way: Vector3 = (out[mini(8, out.size() - 1)] - place.origin) * Vector3(1, 0, 1)
	var facing := (at[0] - at[1]) * signf((at[0] - at[1]).dot(way))
	for medic in ends:
		medic.pose = "stand"
		medic.face(medic.global_position + facing * Vector3(1, 0, 1))
	_bearing(ends, true)
	await stretcher.pick_up(ends[0], ends[1])


func _bearing(crew: Array, on: bool) -> void:
	for medic: Node3D in crew:
		medic._body.bearing = on


func _ends_of(place: Transform3D) -> Array[Vector3]:
	return [place * Vector3(0, 0, -Stretcher.REACH), place * Vector3(0, 0, Stretcher.REACH)]


## Where to put a stretcher down: along whoever lies there, their head at +Z, on the side with the most room.
func _alongside(patient: Node3D) -> Transform3D:
	var head: Vector3 = patient.global_basis.z * (1.0 if patient._body.fall == 0 else -1.0)
	var side: Vector3 = patient.global_basis.x * 0.85
	var others: Array = get_parent().down().filter(func(b: Node3D) -> bool: return b != patient)
	var room := func(at: Vector3) -> float:
		var least: float = home.woods.trunks.reduce(func(so_far: float, t: Vector3) -> float: return minf(so_far, Vector2(t.x - at.x, t.y - at.z).length() - t.z), INF)
		return others.reduce(func(so_far: float, b: Node3D) -> float: return minf(so_far, _flat(b.global_position - at) - 0.6), least)
	if room.call(patient.global_position - side) > room.call(patient.global_position + side):
		side = -side
	return _on_the_ground(patient.global_position + side, head)


func _on_the_ground(at: Vector3, head: Vector3) -> Transform3D:
	var up := at + head * 0.8
	var down := at - head * 0.8
	up.y = home.ground(up)
	down.y = home.ground(down)
	return Transform3D(Basis.looking_at(down - up), (up + down) / 2 + Vector3.UP * 0.02)


## One kneels at their head. The other helps from the side the stretcher isn't on, and then looks round for others.
func _see_to(patient: Node3D, place: Transform3D, by_the_feet: Node3D, by_the_head: Node3D) -> void:
	var at := patient.global_position
	var head := (place.basis.z * Vector3(1, 0, 1)).normalized()
	var side := at + ((at - place.origin) * Vector3(1, 0, 1)).normalized() * 0.66
	await _at_once([_walk.bind(by_the_feet, [side - head * Stretcher.REACH, side + head * 0.2]), _walk.bind(by_the_head, [at + head * 1.25])])
	for medic: Node3D in [by_the_feet, by_the_head]:
		medic.face(at + head * 0.35)
		medic.pose = "kneel"
	await by_the_head.stay(8.0)
	if not _out.has("police"):
		await _radio(by_the_head)
		_ask_for("police", patient, "paramedics")
	var looks := func() -> void:
		await _look_round(by_the_feet, at)
		await by_the_feet.walk_to(side - head * Stretcher.REACH)
	var treats := func() -> void: await by_the_head.stay(14.0)
	await _at_once([looks, treats])


# ---------- police and firefighters ----------
## One of them stays where somebody is down while the other searches the woods. If nobody is there, both search.
func _help_from_police(crew: Array[Node3D]) -> String:
	_screams.clear()
	var body := _next()
	var to: Vector3 = body.global_position if body else _out.police.to
	var way: Array = home.woods.way_in(to).slice(home.woods.access.size() - 1)
	await _one_behind_the_other(crew[0], crew[1], way.slice(0, maxi(1, way.size() - 8)))
	var there: int = home.woods.closest(to)
	var many: int = home.woods.trail.size()
	var onwards := -1 if there > many / 2 else 1
	var camp: Vector3 = home.CAMP + Vector3(1.7, 0, 1.7)
	var tower: Vector3 = home.TOWER + Vector3(0, 0, 3.4)
	if is_instance_valid(body) and body.has_meta("down"):
		crew[0].set_meta("found", body)
		var round_ := _past(crew[1], to, there + 9 * onwards) + _along_trail(there, 9 * onwards, (many - 9) * onwards)
		var over := [false]
		var search := func() -> void:
			await _search(crew[1], _by_way_of(round_, [camp, tower]))
			await _follow_screams([crew[1]])
			over[0] = true
		var stay := func() -> void:
			while not over[0]:
				await _keep_watch(crew[0], to)
		await _at_once([search, stay])
	else:
		var ahead := _past(crew[0], to, there + 9 * onwards) + _along_trail(there, 9 * onwards, many / 2 * onwards)
		var back := _along_trail(there, -9 * onwards, -many / 2 * onwards)
		await _at_once([_search.bind(crew[0], _by_way_of(ahead, [camp])), _search.bind(crew[1], _by_way_of(back, [tower]))])
		await _follow_screams(crew)
	return "area_secured" if _out.police.for_somebody or crew.any(func(b: Node3D) -> bool: return b.has_meta("knows")) else "searched_nobody_found"


## Where it happened, an officer sees to whoever is down, asks whoever found them, and then looks about and at the ground.
func _keep_watch(who: Node3D, place: Vector3) -> void:
	if who.has_meta("found"):
		await _look_after(who)
		return
	var close: Array = home.living().filter(func(b: Node3D) -> bool: return b.has_meta("witness") and witnesses.is_fine(b) and b.global_position.distance_to(place) < 12.0)
	if close:
		await _ask(who, close[0])
		return
	var does := randi() % 3
	if does == 0:
		await who.walk_to(home.navigation.closest(place + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * 1.1, Navigation.PERSON))
	who.face(place if does < 2 else who.global_position + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU))
	who.pose = ["kneel", "phone", "stand"][does]
	who._body.searching = does == 2
	await who.stay(randf_range(7, 16))
	who._body.searching = false
	who.pose = "stand"


## They stand in front of each other, and the officer writes down what is said.
func _ask(who: Node3D, witness: Node3D) -> void:
	var apart := ((who.global_position - witness.global_position) * Vector3(1, 0, 1)).normalized() * 1.25
	await who.walk_to(home.navigation.closest(witness.global_position + apart, Navigation.PERSON))
	who.pose = "phone"
	who.set_meta("asking", witness.get_instance_id() if is_instance_valid(witness) else 0)
	for i in randi_range(16, 28):
		if not witnesses.is_fine(witness):
			break
		who.face(witness.global_position)
		witness.face(who.global_position)
		await who.stay(1.0)
	who.remove_meta("asking")
	who.pose = "stand"
	if is_instance_valid(witness):
		witness.remove_meta("witness")


## The points of the trail from so many after one of them to so many after it. It goes round, so there is always a next one.
func _along_trail(from: int, first: int, last: int) -> Array:
	var trail: Array = home.woods.trail
	return range(first, last, 1 if last > first else -1).map(func(i: int) -> Vector3: return trail[posmod(from + i, trail.size())])


## Not over whoever lies on the trail and through those who are seeing to them, but round them to a point further on.
func _past(who: Node3D, scene: Vector3, further: int) -> Array:
	var trail: Array = home.woods.trail
	var on: Vector3 = trail[posmod(further, trail.size())]
	var round_: Vector3 = witnesses.aside(who, scene)
	return _between(who.global_position, round_) + _between(round_, on)


func _by_way_of(way: Array, places: Array) -> Array:
	for place: Vector3 in places:
		way = way + _between(way[-1], place)
	return way


func _help_from_fire(crew: Array[Node3D]) -> String:
	var fire: Node3D = home.get_node("Campfire")
	await _one_behind_the_other(crew[0], crew[1], home.woods.way_in(fire.global_position).slice(home.woods.access.size() - 1))
	await _at_once(crew.map(func(helper: Node3D) -> Callable:
		return _walk.bind(helper, _between(helper.global_position, fire.global_position + Vector3(1.2 if helper == crew[0] else -1.2, 0, 1.0)))))
	for helper in crew:
		helper.face(fire.global_position)
		helper.pose = "busy"
	var burning: bool = fire.is_lit()
	await crew[0].stay(9.0)
	fire.put_out()
	return "fire_put_out" if burning else "no_fire_found"
