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

var _home: Node3D
var _awake := false
var _prey: Node3D
var _wait := 0.0
var _patience := 0.0
var _body: Node3D
var _way: PackedVector3Array = []
var _look_again := 0.0


func _ready() -> void:
	visible = false
	_body = Body.new()
	add_child(_body)
	_body.build()


func summon(home: Node3D) -> void:
	_home = home
	_body.ground = home.ground
	_awake = true
	visible = true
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
	var behind := Vector2(tree.x - near.x, tree.y - near.z).normalized() * (tree.z + 0.5)
	return _home.navigation.closest(Vector3(tree.x + behind.x, 0, tree.y + behind.y), Navigation.PERSON)


func _go(to: Vector3) -> void:
	_way = _home.navigation.path(global_position, to, Navigation.PERSON)


func _physics_process(delta: float) -> void:
	if not _awake:
		return
	if _home.outdoors.daylight() > 0.25:
		_awake = false
		visible = false
		return
	if _prey != null and (not is_instance_valid(_prey) or _prey.is_queued_for_deletion() or _home.is_up(_prey)):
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
	else:
		_stalk(delta)
	_move(delta, CHARGE if _prey != null else CREEP)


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
			if targets.is_empty():
				_home.new_hiker(randi() % _home.woods.trail.size())
			else:
				_prey = targets.pick_random()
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


## Hikers on the trail, and the ranger when not up the tower.
func _targets() -> Array:
	var all: Array = _home.hikers()
	if is_instance_valid(_home.scout) and not _home.scout.has_meta("down") and not _home.is_up(_home.scout):
		all.append(_home.scout)
	return all


func _strike(prey: Node3D) -> void:
	prey.set_meta("down", true)
	prey.obedient = true
	prey.interrupt()
	prey._body.walking = 0.0
	prey._body.fall = randi() % 2
	prey.pose = "fallen"
	prey.collision_layer = 0
	var at := prey.global_position
	at.y = _home.ground(at)
	prey.global_position = at
	if not _home.woods.room_on_bridge(at):  # they lie along the slope
		var tilt := Vector3(_home.woods.height(at + Vector3.LEFT * 0.6) - _home.woods.height(at + Vector3.RIGHT * 0.6), 1.2,
			_home.woods.height(at + Vector3.FORWARD * 0.6) - _home.woods.height(at + Vector3.BACK * 0.6)).normalized()
		prey._body.global_basis = Basis(Quaternion(Vector3.UP, tilt)) * prey.global_basis
	for part in prey._body._bones.get_children():
		if part is MeshInstance3D and part.material_override is ShaderMaterial:
			part.material_override.set_shader_parameter("torn", 1.0)
	prey.add_child(_soaked(at))
	_home.drop_torch(prey)
	_home.report("scream", {"room": _home.room_at(at)}, true)
	_prey = null
	_way = []
	_body.walking = 0.0
	_body.pose = "kneel"  # for a moment it stays with them
	_patience = randf_range(40, 80)
	_wait = randf_range(3, 6)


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
