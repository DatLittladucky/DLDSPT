extends Node3D
## Something black and much too thin. It keeps among the trees at night, and sometimes it doesn't.

const Shapes := preload("res://scripts/shapes.gd")
const CREEP := 1.1
const CHARGE := 5.5
const NOTICES := 11.0  # metres from which somebody is worth going after

var _home: Node3D
var _awake := false
var _prey: Node3D
var _goal := Vector3.ZERO
var _wait := 0.0
var _patience := 0.0
var _limbs: Array[Node3D] = []
var _stride := 0.0


func _ready() -> void:
	visible = false
	var skin := Shapes.paint(Color("050505"))
	skin.roughness = 1.0
	Shapes.tube(self, 0.1, 0.9, Vector3(0, 1.65, 0), Color("050505"), 0.14).material_override = skin
	Shapes.ball(self, 0.15, Vector3(0, 2.22, -0.08), skin).scale = Vector3(0.8, 1.25, 1.0)
	var eyes := Shapes.paint(Color("f4f4e8"), 1.0)
	eyes.emission_enabled = true
	eyes.emission = Color("f4f4e8")
	eyes.emission_energy_multiplier = 3.0
	for side: float in [-0.045, 0.045]:
		Shapes.ball(self, 0.018, Vector3(side, 2.25, -0.2), eyes)
	# Legs, then arms that hang past the knees.
	for limb: Array in [[-0.11, 1.22, 1.22, 0.055], [0.11, 1.22, 1.22, 0.055], [-0.2, 2.0, 1.55, 0.038], [0.2, 2.0, 1.55, 0.038]]:
		var joint := Node3D.new()
		joint.position = Vector3(limb[0], limb[1], 0)
		add_child(joint)
		Shapes.tube(joint, limb[3] * 0.6, limb[2], Vector3(0, -limb[2] / 2, 0), Color("050505"), limb[3]).material_override = skin
		_limbs.append(joint)


func summon(home: Node3D) -> void:
	_home = home
	_awake = true
	visible = true
	_prey = null
	_patience = randf_range(12, 30)
	global_position = _among_trees(Vector3(2, 0, 2))
	_goal = global_position
	if _home.hikers().is_empty():
		_home.new_hiker(randi() % 6)


func _among_trees(near: Vector3) -> Vector3:
	var turn := randf() * TAU
	return (near + Vector3(cos(turn), 0, sin(turn)) * randf_range(9, 16)).clamp(Vector3(-28, 0, -28), Vector3(28, 0, 28))


func _physics_process(delta: float) -> void:
	if not _awake:
		return
	if _home.outdoors.daylight() > 0.25:
		_awake = false
		visible = false
		return
	var speed := CREEP
	if _prey != null:
		if not is_instance_valid(_prey) or _prey.is_queued_for_deletion():
			_prey = null
			return
		_goal = _prey.global_position * Vector3(1, 0, 1)
		speed = CHARGE
		if global_position.distance_to(_goal) < 1.0:
			_strike(_prey)
			return
	else:
		_patience -= delta
		_wait -= delta
		if global_position.distance_to(_goal) < 0.3 and _wait <= 0.0:
			var targets := _targets()
			# Stalking: it closes in on whoever is about, and stops to watch.
			_goal = _among_trees(Vector3.ZERO) if targets.is_empty() else targets.pick_random().global_position.lerp(global_position, randf_range(0.3, 0.6))
			_goal.y = 0.0
			_wait = randf_range(2, 6)
		if _patience <= 0.0:
			var near := _targets().filter(func(p: Node3D) -> bool: return p.global_position.distance_to(global_position) < NOTICES)
			if not near.is_empty():
				_prey = near.pick_random()
			elif _patience < -25.0:  # nobody came close, so it goes looking
				var anyone := _targets()
				if anyone.is_empty():
					_home.new_hiker(randi() % 6)
				else:
					_prey = anyone.pick_random()
	var to := _goal - global_position
	to.y = 0.0
	if to.length() > 0.05:
		global_position += to.limit_length(speed * delta)
		rotation.y = atan2(-to.x, -to.z)
		_stride += speed * delta * 2.4
	for i in _limbs.size():
		_limbs[i].rotation.x = sin(_stride + (PI if i in [1, 2] else 0.0)) * (0.5 if to.length() > 0.05 else 0.04)


## Hikers on the trail, and the ranger when not up the tower.
func _targets() -> Array:
	var all: Array = _home.hikers()
	if is_instance_valid(_home.scout) and not _home.scout.has_meta("down") and _home.scout.global_position.y < 1.0:
		all.append(_home.scout)
	return all


func _strike(prey: Node3D) -> void:
	prey.set_meta("down", true)
	prey.obedient = true
	prey.interrupt()
	prey.pose = "lie"
	prey.global_position.y = 0.0
	var marks := Node3D.new()
	marks.name = "Scratches"
	prey.add_child(marks)
	for i in 4:  # three or four long cuts across the chest and back
		var cut := Shapes.slab(marks, Vector3(0.4, 0.012, 0.03), Vector3(0.02 * i - 0.03, 0.31, 0.3 + i * 0.075), Color("5c0a0a"))
		cut.rotation.y = 0.5
	Shapes.tube(marks, 0.34, 0.006, Vector3(0.18, 0.004, 0.4), Color("2a0505"))
	_home.report("scream", {"room": _home.room_at(prey.global_position)}, true)
	_prey = null
	_patience = randf_range(30, 60)
	_goal = _among_trees(global_position)
	_wait = 3.0
