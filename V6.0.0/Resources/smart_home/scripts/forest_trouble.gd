extends Node3D
## What can go wrong in the woods, and who comes to help.

const Living := preload("res://scripts/living.gd")
const Navigation := preload("res://scripts/navigation.gd")
const Town := preload("res://scripts/trouble.gd")
const Creature := preload("res://scripts/creature.gd")
const Stretcher := preload("res://scripts/stretcher.gd")
const KINDS := {"skinwalker": "The Skinwalker"}
const HURRY := 1.75
## How many points of the trail one of a crew walks behind the other.
const BEHIND := 5

var home: Node3D
var creature: Node3D
var _out := {}  # services that have been sent for


func _ready() -> void:
	creature = Creature.new()
	add_child(creature)


func start(kind: String) -> void:
	if kind != "skinwalker":
		return
	if home.outdoors.daylight() > 0.2:
		home.outdoors.set_hour(23.0)  # it only comes out at night
	creature.summon(home)


# ---------- help ----------
## Sends a crew of two in along the trail. False if that service is already out.
func send_help(service: String) -> bool:
	if _out.has(service):
		return false
	_out[service] = true
	_attend(service)
	return true


func _attend(service: String) -> void:
	await get_tree().create_timer(randf_range(20, 40), false, true).timeout
	home.report("emergency_vehicle_arrived", {"service": service}, true)
	var looks: Dictionary = Town.SERVICES[service]
	var crew: Array[Node3D] = []
	for i in 2:
		var helper: Node3D = home.welcome("person", looks.who, home.woods.access[BEHIND * (1 - i)], Living.random_looks("person").merged(looks.wears, true))
		helper.set_meta("crew", true)
		helper.pace = HURRY
		crew.append(helper)
	var outcome: String = await call("_help_from_" + service, crew)
	home.report("emergency_help", {"service": service, "outcome": outcome}, true)
	if service != "ambulance":
		await _all_go(crew, func(helper: Node3D) -> Array: return _way_out(helper.global_position))
	for helper in crew:
		helper.queue_free()
	_out.erase(service)


func _down() -> Node3D:
	return home.living().filter(func(b: Node) -> bool: return b.has_meta("down") and not b.is_queued_for_deletion()).pop_front()


## Which point of the trail is closest.
func _closest(at: Vector3) -> int:
	var trail: Array = home.woods.trail
	var best := 0
	for i in trail.size():
		if trail[i].distance_squared_to(at) < trail[best].distance_squared_to(at):
			best = i
	return best


## The way in from outside and then along the trail, whichever way round is shorter, to where that is closest to a point.
func _way_in(to: Vector3) -> Array:
	var trail: Array = home.woods.trail
	var there := _closest(to)
	var along: Array = trail.slice(0, there + 1)
	if there > trail.size() / 2:
		along = trail.slice(there)
		along.reverse()
	return home.woods.access + along


func _way_out(from: Vector3) -> Array:
	var way := _way_in(from)
	way.reverse()
	return way


func _between(from: Vector3, to: Vector3) -> Array:
	return Array(home.navigation.path(from, to, Navigation.PERSON))


## All of them walk, each along their own way, and it's over when the last one has got there.
func _all_go(crew: Array, way: Callable) -> void:
	var left := [crew.size()]
	for helper: Node3D in crew:
		var go := func() -> void:
			await helper.walk_along(PackedVector3Array(way.call(helper)))
			left[0] -= 1
		go.call()
	while left[0] > 0:
		await get_tree().physics_frame


## The first walks, and the second comes along behind it like a trailer, always as far away.
func _one_behind_the_other(first: Node3D, second: Node3D, way: Array, apart := 2.0 * Stretcher.REACH) -> void:
	var there := [false]
	var go := func() -> void:
		await first.walk_along(PackedVector3Array(way))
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


func _bearing(crew: Array, on: bool) -> void:
	for helper: Node3D in crew:
		helper._body.bearing = on


## Where to put a stretcher down: along whoever lies there, their head at +Z, on the side with the most room.
func _alongside(patient: Node3D) -> Transform3D:
	var head: Vector3 = patient.global_basis.z * (1.0 if patient._body.fall == 0 else -1.0)
	var side: Vector3 = patient.global_basis.x * 0.85
	var room := func(at: Vector3) -> float:
		return home.woods.trunks.reduce(func(least: float, t: Vector3) -> float: return minf(least, Vector2(t.x - at.x, t.y - at.z).length() - t.z), INF)
	if room.call(patient.global_position - side) > room.call(patient.global_position + side):
		side = -side
	return _on_the_ground(patient.global_position + side, head)


func _on_the_ground(at: Vector3, head: Vector3) -> Transform3D:
	var up := at + head * 0.8
	var down := at - head * 0.8
	up.y = home.ground(up)
	down.y = home.ground(down)
	return Transform3D(Basis.looking_at(down - up), (up + down) / 2 + Vector3.UP * 0.02)


## They bring a stretcher, see to whoever is down, and carry them out.
func _help_from_ambulance(crew: Array[Node3D]) -> String:
	var stretcher := Stretcher.new()
	home.add_child(stretcher)
	_bearing(crew, true)
	stretcher.in_hands(crew)
	var patient := _down()
	var way := _way_in(patient.global_position if patient else home.woods.trail[0])
	var place := _alongside(patient) if patient else _on_the_ground(way[-6], (way[-8] - way[-5]).normalized())
	var ends := [place * Vector3(0, 0, -Stretcher.REACH), place * Vector3(0, 0, Stretcher.REACH)]
	# They leave the trail before they are there, and walk along where it's going to lie instead of turning back.
	var along: Vector3 = way[-1] - way[-5]
	var near := 1 if (ends[0] - ends[1]).dot(along) > 0.0 else 0
	while way.size() > 2 * BEHIND and (way[-1] - ends[near]).dot(along.normalized()) > -0.8:
		way.pop_back()
	way = way.slice(BEHIND + 1)
	await _one_behind_the_other(crew[0], crew[1], way + _between(way[-1], ends[near]) + [ends[1 - near]])
	var by_the_feet := crew[1 - near]  # the first of them went on to the far end
	var by_the_head := crew[near]
	stretcher.bearers = [by_the_feet, by_the_head]
	await stretcher.put_down(place)
	_bearing(crew, false)
	var outcome := "nobody_found"
	if patient and is_instance_valid(patient):
		await _see_to(patient, place, by_the_feet, by_the_head)
		patient.remove_meta("down")
		patient.set_meta("crew", true)
		await stretcher.take(patient)
		outcome = "casualty_taken_to_hospital"
	else:
		by_the_head.pose = "phone"
		await by_the_head.stay(9.0)
	await _all_go(crew, func(helper: Node3D) -> Array: return [ends[0] if helper == by_the_feet else ends[1]])
	var out := _way_out(place.origin)
	var further: Vector3 = out[mini(8, out.size() - 1)]
	var leads := by_the_feet if ends[0].distance_to(further) < ends[1].distance_to(further) else by_the_head
	for helper in crew:
		helper.face(helper.global_position + (leads.global_position - place.origin) * Vector3(1, 0, 1))
		helper.pace = HURRY * 0.72  # carefully
	_bearing(crew, true)
	await stretcher.pick_up(by_the_feet, by_the_head)
	await _one_behind_the_other(leads, by_the_head if leads == by_the_feet else by_the_feet, _between(leads.global_position, out[0]) + out)
	stretcher.queue_free()
	return outcome


## One kneels at their head, and the other at the side the stretcher isn't on.
func _see_to(patient: Node3D, place: Transform3D, by_the_feet: Node3D, by_the_head: Node3D) -> void:
	var at := patient.global_position
	var head := (place.basis.z * Vector3(1, 0, 1)).normalized()
	var side := at + ((at - place.origin) * Vector3(1, 0, 1)).normalized() * 0.66
	await _all_go([by_the_feet, by_the_head], func(helper: Node3D) -> Array:
		return [side - head * Stretcher.REACH, side + head * 0.2] if helper == by_the_feet else [at + head * 1.25])
	for helper: Node3D in [by_the_feet, by_the_head]:
		helper.face(at + head * 0.35)
		helper.pose = "kneel"
	await by_the_head.stay(18.0)


## They look after the place until whoever is down has been taken away, or else walk all the way round.
func _help_from_police(crew: Array[Node3D]) -> String:
	var body := _down()
	if body == null:
		await _one_behind_the_other(crew[0], crew[1], home.woods.access.slice(BEHIND + 1) + home.woods.trail)
		return "searched_nobody_found"
	var way := _way_in(body.global_position).slice(BEHIND + 1)
	await _one_behind_the_other(crew[0], crew[1], way.slice(0, -3))
	if is_instance_valid(body) and body.has_meta("down"):
		await crew[0].walk_to(body.global_position + (crew[0].global_position - body.global_position).normalized() * 1.5)
		crew[0].face(body.global_position)
		crew[0].pose = "kneel"
		crew[1].pose = "phone"
		await crew[0].stay(12.0)
		crew[0].pose = "stand"
	for i in 24:
		if not is_instance_valid(body) or not body.has_meta("down"):
			break
		await crew[0].stay(5.0)
	return "area_secured"


func _help_from_fire(crew: Array[Node3D]) -> String:
	var fire: Node3D = home.get_node("Campfire")
	var way := _way_in(fire.global_position).slice(BEHIND + 1)
	await _one_behind_the_other(crew[0], crew[1], way)
	await _all_go(crew, func(helper: Node3D) -> Array:
		return _between(helper.global_position, fire.global_position + Vector3(1.2 if helper == crew[0] else -1.2, 0, 1.0)))
	for helper in crew:
		helper.face(fire.global_position)
		helper.pose = "busy"
	var burning: bool = fire.is_lit()
	await crew[0].stay(9.0)
	fire.put_out()
	return "fire_put_out" if burning else "no_fire_found"
