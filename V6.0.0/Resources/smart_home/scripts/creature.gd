extends Node3D
## Something black and much too thin. It keeps among the trees at night, and sometimes it doesn't.

const Living := preload("res://scripts/living.gd")
const Body := preload("res://scripts/creature_body.gd")
const Navigation := preload("res://scripts/navigation.gd")
const BLOOD := preload("res://shaders/blood.gdshader")
const CREEP := 1.1
const CHARGE := 5.5
const NOTICES := 11.0  # metres from which somebody is worth going after
const REACH := 1.15
const SLIP := 3.2
const SHY := 12.0  # metres it keeps from whoever has come to help

var _home: Node3D
var _awake := false
var _prey: Node3D
var _wait := 0.0
var _patience := 0.0
var _body: Node3D
var _way: PackedVector3Array = []
var _look_again := 0.0
var _slips_away := false
var _struck := 0
var _gone := 0.0  # how long before it shows itself again


func _ready() -> void:
	visible = false
	_body = Body.new()
	add_child(_body)
	_body.build()
	add_to_group("shy")
	add_to_group("blurs")


func summon(home: Node3D) -> void:
	_home = home
	_body.ground = home.ground
	_awake = true
	visible = true
	_gone = 0.0
	_struck = 0
	_prey = null
	_way = []
	_wait = 0.0
	_body.pose = "stand"
	_patience = randf_range(12, 30)
	_put(_among_trees(home.woods.trail[randi() % home.woods.trail.size()], 7.0, 16.0))
	if _home.hikers().is_empty():
		_home.new_hiker(randi() % home.woods.trail.size())


func _put(at: Vector3) -> void:
	global_position = Vector3(at.x, _home.ground(at), at.z)


## Beside a big tree this far from something, on the side away from it.
func _among_trees(near: Vector3, closest: float, furthest: float) -> Vector3:
	var hiding: Array = _home.woods.trunks.filter(func(t: Vector3) -> bool:
		var away := Vector2(t.x - near.x, t.y - near.z).length()
		return t.z > 0.24 and t.z < 0.6 and away > closest and away < furthest and maxf(absf(t.x), absf(t.y)) < 28.0)
	if hiding.is_empty():
		return _home.navigation.closest(near, Navigation.PERSON)
	var tree: Vector3 = hiding.pick_random()
	# Behind it as the nearest camera sees it, and a little to one side, so that a limb or half a head shows.
	var eye := Vector2.INF
	for camera: Array in _home.CAMERAS.values():
		var post := Vector2(camera[0].x, camera[0].z)
		if post.distance_to(Vector2(tree.x, tree.y)) < eye.distance_to(Vector2(tree.x, tree.y)):
			eye = post
	var away := (Vector2(tree.x, tree.y) - eye).normalized()
	var spot := Vector2(tree.x, tree.y) + away * (tree.z + 0.35) + away.orthogonal() * tree.z * (0.9 if randf() < 0.5 else -0.9)
	return _home.navigation.closest(Vector3(spot.x, 0, spot.y), Navigation.PERSON)


## A camera has just had a look. What it saw is not there for the next one.
func photographed(camera: Node3D) -> void:
	if not _awake or not visible or _prey != null or not camera.sees(global_position):
		return
	visible = false
	_gone = randf_range(6, 18)
	for attempt in 12:
		var place := _among_trees(global_position, 6.0, 24.0)
		if not camera.sees(place) and not _is_watched(place):
			_put(place)
			break
	_way = []
	_body.walking = 0.0


func _go(to: Vector3) -> void:
	_way = _home.navigation.path(global_position, to, Navigation.PERSON)


func _physics_process(delta: float) -> void:
	if not _awake:
		return
	if _home.outdoors.daylight() > 0.25:
		_awake = false
		visible = false
		return
	if _gone > 0.0:
		_gone -= delta
		visible = _gone <= 0.0
		return
	if _prey != null and (not is_instance_valid(_prey) or _prey.is_queued_for_deletion() or _home.is_up(_prey) or _is_watched(_prey.global_position) or not is_far_enough_in(_prey.global_position)):
		_prey = null
		_way = []
	if _prey != null:
		if _prey.global_position.distance_to(global_position) < REACH:
			_strike(_prey)
			return
		_look_again -= delta
		if _look_again <= 0.0 or _way.is_empty():
			_look_again = 0.4
			_go(_prey.global_position)
	elif _is_watched(global_position):
		_look_again -= delta
		if _look_again <= 0.0 and (not _slips_away or _way.is_empty()):
			_look_again = 1.0
			_slips_away = true
			_body.pose = "stand"
			_go(_out_of_sight())
	else:
		_slips_away = _slips_away and not _way.is_empty()
		_stalk(delta)
	_move(delta, CHARGE if _prey != null else (SLIP if _slips_away else CREEP))


## It never goes near the car park.
func is_far_enough_in(at: Vector3) -> bool:
	return _home.navigation.plot.grow(-2.0).has_point(Vector2(at.x, at.z))


## Whether somebody who has come to help is close to a place. They have bright lights, and there are too many of them.
func _is_watched(at: Vector3) -> bool:
	return _home.trouble.crews.is_near(at, SHY)


## Behind some tree that is well away from all of them.
func _out_of_sight() -> Vector3:
	var place := global_position
	for attempt in 8:
		place = _among_trees(global_position, 6.0, 24.0)
		if not _home.trouble.crews.is_near(place, SHY + 3.0):
			break
	return place


## It closes in on whoever is about from tree to tree, and stops to watch.
func _stalk(delta: float) -> void:
	_patience -= delta
	var targets := _targets()
	if _way.is_empty():
		_wait -= delta
		if _wait <= 0.0:
			_body.pose = "stand"
			_wait = randf_range(3, 9)
			var near: Vector3 = _home.woods.trail.pick_random() if targets.is_empty() else targets.pick_random().global_position
			_go(_among_trees(near, 3.0, 13.0))
		elif not targets.is_empty():
			var at: Vector3 = targets[0].global_position - global_position
			rotation.y = lerp_angle(rotation.y, atan2(-at.x, -at.z), 1.0 - exp(-2.0 * delta))
	if _patience <= 0.0:
		var close := targets.filter(func(p: Node3D) -> bool: return p.global_position.distance_to(global_position) < NOTICES)
		if not close.is_empty():
			_prey = close.pick_random()
		elif _patience < -25.0:  # nobody came close, so it goes looking
			if not targets.is_empty():
				_prey = targets.pick_random()
			else:
				_home.somebody_comes()
		if _prey != null:
			_way = []
			_look_again = 0.0


func _move(delta: float, speed: float) -> void:
	var left := speed * delta
	while left > 0.0 and not _way.is_empty():
		var to := (_way[0] - global_position) * Vector3(1, 0, 1)
		if to.length() <= left:
			left -= to.length()
			_put(_way[0])
			_way.remove_at(0)
			continue
		_put(global_position + to.normalized() * left)
		rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-9.0 * delta))
		left = 0.0
	_body.walking = 0.0 if _way.is_empty() else speed


## Hikers, and the ranger when not up the tower. Nobody who is with those who have come to help, or as good as gone.
func _targets() -> Array:
	var all: Array = _home.hikers()
	if is_instance_valid(_home.scout) and not _home.scout.has_meta("down") and not _home.is_up(_home.scout):
		all.append(_home.scout)
	return all.filter(func(b: Node3D) -> bool: return is_far_enough_in(b.global_position) and not _is_watched(b.global_position))


func _strike(prey: Node3D) -> void:
	prey.set_meta("down", true)
	prey.obedient = true
	prey.interrupt()
	prey.remove_meta("witness")
	prey._body.walking = 0.0
	prey._body.calling = false
	prey._body.searching = false
	prey._body.fall = randi() % 2
	prey.pose = "fallen"
	prey.collision_layer = 0
	var at: Vector3 = prey._body.global_position  # they may have been stepping aside
	at.y = _home.ground(at)
	prey._body.transform = Transform3D.IDENTITY
	prey.global_position = at
	var there := _where_they_fall(prey, at)
	if there.origin != at or there.basis != prey.global_basis:
		prey.create_tween().tween_property(prey, "global_transform", there, 0.3)
	at = there.origin
	if not _home.woods.room_on_bridge(at):  # they lie along the slope
		var tilt := Vector3(_home.woods.height(at + Vector3.LEFT * 0.6) - _home.woods.height(at + Vector3.RIGHT * 0.6), 1.2,
			_home.woods.height(at + Vector3.FORWARD * 0.6) - _home.woods.height(at + Vector3.BACK * 0.6)).normalized()
		prey._body.basis = there.basis.inverse() * Basis(Quaternion(Vector3.UP, tilt)) * there.basis
	for part in prey._body._bones.get_children():
		if part is MeshInstance3D and part.material_override is ShaderMaterial:
			part.material_override.set_shader_parameter("torn", 1.0)
	prey.add_child(_soaked(at))
	_home.drop_torch(prey)
	_home.report("scream", _home.nearby(at), true)
	_home.trouble.witnesses.hear(at)
	_home.trouble.crews.hear(at)
	_prey = null
	_way = []
	_body.walking = 0.0
	_body.pose = "kneel"  # for a moment it stays with them
	_struck += 1
	_patience = randf_range(45, 85) * _struck  # it gets more careful every time
	_wait = randf_range(3, 6)


## Where somebody ends up: right there, or thrown clear of whoever lies there already, and of trees, logs and the fire.
func _where_they_fall(prey: Node3D, at: Vector3) -> Transform3D:
	var others: Array[Vector3] = []  # where something is (x and z), and how far from it they have to be (as z)
	for body: Node3D in _home.trouble.down():
		if body != prey and body.global_position.distance_to(at) < 4.0:
			for joint: String in ["head", "chest", "hips", "ankle_left", "ankle_right"]:
				var part: Vector3 = body._body.where(joint)
				others.append(Vector3(part.x, part.z, 0.62))
	for trunk: Vector3 in _home.woods.trunks:
		if Vector2(trunk.x - at.x, trunk.y - at.z).length() < trunk.z + 2.6:
			others.append(trunk + Vector3(0, 0, 0.25))
	var head := prey.global_basis.z * (1.0 if prey._body.fall == 0 else -1.0)
	var on_bridge: bool = _home.woods.room_on_bridge(at) > 0.0
	var best := Transform3D(prey.global_basis, at)
	var least := INF
	for far: float in [0.0, 0.3, 0.6, 0.9, 1.2]:
		for way in (8 if far else 1):
			var place := at + Vector3.FORWARD.rotated(Vector3.UP, way * TAU / 8) * far
			for turn: float in [0.0, 0.4, -0.4, 0.8, -0.8, 1.2, -1.2, 1.6, -1.6, 2.2, -2.2, 2.8]:
				var bad := 0.0
				var along := head.rotated(Vector3.UP, turn)
				# How far towards their head, and how far to a side: from their feet, which lie apart, up to their head.
				for part: Vector2 in [Vector2(-0.95, -0.28), Vector2(-0.95, 0.28), Vector2(-0.5, -0.28), Vector2(-0.5, 0.28), Vector2(0, 0), Vector2(0.4, 0), Vector2(0.75, 0)]:
					var point := place + along * part.x + along.cross(Vector3.UP) * part.y
					if on_bridge and not _home.woods.room_on_bridge(point):
						bad += 1.0
					for other in others:
						bad += maxf(0.0, other.z - Vector2(point.x - other.x, point.z - other.y).length())
				if bad < least - 0.001:
					least = bad
					best = Transform3D(prey.global_basis.rotated(Vector3.UP, turn), Vector3(place.x, _home.ground(place), place.z))
				if bad == 0.0:
					return best
	return best


## The ground around them, which goes up and down like the rest of it, or the planks of the bridge from one side to the other.
func _soaked(at: Vector3) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cells := 12
	var room: float = _home.woods.room_on_bridge(at)
	var way := Vector3(_home.woods.bridge.way[0], 0, _home.woods.bridge.way[1]) if room else Vector3.RIGHT
	var across := way.cross(Vector3.DOWN) * (minf(1.7, 2.0 * room) if room else 1.7)
	for i in cells + 1:
		for j in cells + 1:
			var spot := way * (i / float(cells) - 0.5) * 1.7 + across * (j / float(cells) - 0.5)
			tool.set_uv(Vector2(i, j) / cells)
			tool.set_normal(Vector3.UP)
			tool.add_vertex(Vector3(spot.x, (0.0 if room else _home.woods.height(at + spot) - at.y) + 0.022, spot.z))
	for i in cells:
		for j in cells:
			var a := i * (cells + 1) + j
			for corner: int in [a, a + cells + 1, a + 1, a + 1, a + cells + 1, a + cells + 2]:
				tool.add_index(corner)
	var patch := MeshInstance3D.new()
	patch.name = "Scratches"
	patch.mesh = tool.commit()
	patch.material_override = ShaderMaterial.new()
	patch.material_override.shader = BLOOD
	patch.material_override.set_shader_parameter("seed", randf() * 50.0)
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	patch.top_level = true
	patch.position = at
	return patch
