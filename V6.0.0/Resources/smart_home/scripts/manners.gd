extends Node
## People who meet in the woods get past each other: they keep left when they come towards each other, overtake on the
## right, and go round whoever stands or lies there. Only their bodies step aside. The way they walk stays the same.

const Navigation := preload("res://scripts/navigation.gd")
## How many metres ahead they look, and how many metres a second they step aside.
const AHEAD := 5.5
const STEP := 0.9
## How much room two people need to pass, and how much somebody who walks past needs from a body on the ground.
const ROOM := 0.84
const FROM_BODY := 0.74
const EDGE := 0.24  # how close to the edge of the footbridge they go

var home: Node3D
var _until_look := 0.0
var _aims := {}  # how far to the right of their way each of them wants to be, by id


func _physics_process(delta: float) -> void:
	_until_look -= delta
	var looks := _until_look <= 0.0
	if looks:
		_until_look = 0.15
		_aims.clear()
	var people: Array = home.living().filter(func(b: Node3D) -> bool: return b.is_person() and not b.is_queued_for_deletion())
	for who: Node3D in people:
		if who.pose != "stand" or who.has_meta("down") or home.is_up(who):
			continue
		var id := who.get_instance_id()
		var body: Node3D = who._body
		var walks: bool = body.walking > 0.05
		if looks and walks and not body.bearing:  # with a stretcher between them they hold their line
			_aims[id] = _aside(who, people)
		var speed := 0.0
		if walks:  # nobody slides to the side while they stand there
			speed = clampf((_aims.get(id, 0.0) - body.position.x) * 3.0, -STEP, STEP)
		if absf(speed) < 0.001 and absf(body.rotation.y) < 0.001:
			continue
		body.position.x += speed * delta
		body.position.y = home.ground(body.global_position) - who.global_position.y
		if not body.bearing:  # which way they face then is the stretcher's business
			body.rotation.y = lerpf(body.rotation.y, -0.7 * atan2(speed, maxf(body.walking, 0.6)), 1.0 - exp(-6.0 * delta))


## How far to the right of their way somebody had better be, or to the left if it's below zero.
func _aside(who: Node3D, people: Array) -> float:
	var in_the_way: Array[Vector3] = []
	for other: Node3D in people:
		if other != who and other.global_position.distance_to(who.global_position) < AHEAD + 1.0:
			in_the_way.append_array(_seen(who, other))
	if in_the_way.is_empty():
		return 0.0
	var now: float = who._body.position.x
	# Where they walk anyway is never a reason to go somewhere else.
	var checks: Array = [0.0, 0.8].filter(func(further: float) -> bool: return _is_clear(who.global_transform * Vector3(0, 0, -further)))
	var best := 0.0
	var least := INF
	for i in range(-17, 18):
		var aside := i * 0.1
		var cost := aside * aside * 0.7 + absf(aside - now) * 0.1
		for other in in_the_way:
			cost += maxf(0.0, other.z - absf(other.x - aside)) * (7.0 - other.y)
			if other.y < 1.2 and (other.x - aside) * (other.x - now) < 0.0:
				cost += 5.0  # it's too late to change sides
		for further: float in checks:
			if not _is_clear(who.global_transform * Vector3(aside, 0, -further)):
				cost += 9.0
		if cost < least:
			least = cost
			best = aside
	return best


## Whether there is no tree and no creek.
func _is_clear(place: Vector3) -> bool:
	return not home.woods.is_beside_bridge(place, EDGE) and home.navigation.is_free(home.navigation.cell_of(place), Navigation.PERSON)


## Where somebody else will be when they meet: how far to the right (x), how far away they are now (y), and how much room
## they need (z). Nothing if they won't be in the way.
func _seen(who: Node3D, other: Node3D) -> Array[Vector3]:
	if other.has_meta("down"):
		if who.has_meta("found") or who.get_meta("patient", 0) == other.get_instance_id():
			return []  # that's where they are going
		var parts: Array[Vector3] = []
		for joint: String in ["head", "chest", "hips", "ankle_left"]:
			var at: Vector3 = who.global_transform.affine_inverse() * other._body.where(joint)
			if at.z < 0.5 and at.z > -4.0:
				parts.append(Vector3(at.x, maxf(0.0, -at.z), FROM_BODY))
		return parts
	var to: Vector3 = who.global_transform.affine_inverse() * other.global_position
	var far := -to.z
	var same_way: float = other.global_basis.z.dot(who.global_basis.z)
	var together: bool = who.has_meta("duty") and who.get_meta("duty") == other.get_meta("duty", "")
	if other._body.walking < 0.05:
		if together or other.pose == "lie" or far < -0.5 or far > 3.2:
			return []
		return [Vector3(to.x + other._body.position.x, absf(far), ROOM)]
	if same_way < -0.2 and far > -0.6 and far < AHEAD and absf(to.x) < 0.9 + 0.35 * far:
		if together and who.get_meta("duty") == "ambulance":
			return []
		# The trail bends, so where they are only says something once they are close.
		var theirs := 0.1 if other._body.bearing else ROOM / 2  # who carries can't give way, so all of it is up to us
		return [Vector3(to.x * smoothstep(3.5, 0.8, far) + theirs, maxf(0.0, far), ROOM)]
	var quicker: float = who._body.walking - other._body.walking
	if same_way > 0.2 and not together and absf(quicker) > 0.15 and absf(to.x) < 1.2:
		if quicker > 0.0 and far > -0.6 and far < 4.0:
			return [Vector3(to.x - 0.24, absf(far), ROOM)]
		if quicker < 0.0 and far < 0.6 and far > -4.0:
			return [Vector3(to.x + 0.6, absf(far), ROOM)]
	return []
