@tool
extends "res://scripts/device.gd"
## A hinged door with a motor and, if it has one, an electronic lock with its own battery.
## The node sits on the floor at the hinge, and the closed door runs along its +X.

const Shapes := preload("res://scripts/shapes.gd")
const Layers := preload("res://scripts/layers.gd")
const TALL := 2.05
const DEGREES_PER_SECOND := 100.0
const PATIENCE := 2.0
const LEFT_OPEN := 120.0

@export var id := ""
@export var width := 0.9
## How far it opens. Negative swings towards the node's own +Z, positive towards -Z.
@export_range(-110, 110) var swing := 95.0
@export var has_lock := false
@export var locked := false
@export var starts_open := false
@export var color := Color("ece4d4")

## Degrees open, always positive.
var angle := 0.0
var _goal := 0.0
var _held_up := 0.0
var _open_for := 0.0
var _problem := ""
var _leaf: AnimatableBody3D
var _lock_light: StandardMaterial3D
var _probe := BoxShape3D.new()


func _ready() -> void:
	_leaf = AnimatableBody3D.new()
	_leaf.collision_layer = Layers.DOORS
	_leaf.collision_mask = 0
	add_child(_leaf)
	var slab := Vector3(width - 0.02, TALL, 0.045)
	var middle := Vector3(width / 2, TALL / 2 + 0.01, 0)
	Shapes.box(_leaf, slab, middle, color)
	Shapes.collide(_leaf, slab, middle)
	for y in [0.55, 1.5]:
		Shapes.box(_leaf, Vector3(width - 0.3, 0.7, 0.055), Vector3(width / 2, y, 0), color.darkened(0.1))
	for z in [-0.06, 0.06]:
		Shapes.ball(_leaf, 0.035, Vector3(width - 0.09, 0.98, z), Color("cfa348"))
	if has_lock:
		_lock_light = Shapes.paint(Color.RED, 2.0)
		var pad := StaticBody3D.new()
		pad.collision_layer = Layers.TOUCHABLE
		pad.set_meta("lock", true)
		_leaf.add_child(pad)
		Shapes.collide(pad, Vector3(0.12, 0.2, 0.12), Vector3(width - 0.09, 1.2, 0))
		Shapes.box(_leaf, Vector3(0.08, 0.16, 0.09), Vector3(width - 0.09, 1.2, 0), Color("22242a"))
		Shapes.box(_leaf, Vector3(0.04, 0.025, 0.1), Vector3(width - 0.09, 1.25, 0), _lock_light)
		_show_lock()
	Shapes.weld(_leaf)
	_probe.size = Vector3(width - 0.12, TALL - 0.1, 0.05)
	angle = absf(swing) if starts_open else 0.0
	_goal = angle
	_leaf.rotation_degrees.y = angle * signf(swing)


func is_open() -> bool:
	return angle > 1.0


## Wide enough to walk through.
func is_clear() -> bool:
	return angle > 70.0


func status() -> Dictionary:
	var answer := {"door": id, "open": is_open()}
	if has_lock:
		answer.locked = locked
	return answer


## Swing the door and wait for it to stop. Returns what went wrong, or "".
func set_open(want: bool, who: String) -> String:
	if want and locked:
		return "The %s door is locked." % id
	if not mains and who == BY_APP:
		return "The %s door opener isn't responding." % id
	var goal := absf(swing) if want else 0.0
	if _goal != goal:
		_goal = goal
		_problem = ""
		_held_up = 0.0
		reported.emit("door_opened" if want else "door_closed", {"door": id, "by": who}, false)
	while angle != _goal:
		await get_tree().physics_frame
	return _problem


## Turn the bolt and wait for it. Returns what went wrong, or "".
func set_locked(want: bool, who: String) -> String:
	if not has_lock:
		return "The %s door has no lock." % id
	if want == locked:
		return ""
	await get_tree().create_timer(0.5).timeout
	if want and (is_open() or _goal > 0.0):
		reported.emit("lock_jammed", {"door": id}, true)
		return "The %s door isn't closed, so its bolt can't go in." % id
	locked = want
	_show_lock()
	reported.emit("door_locked" if want else "door_unlocked", {"door": id, "by": who}, false)
	return ""


func close_at_once() -> void:
	put_back({"open": false, "locked": locked})


func save() -> Dictionary:
	return {"open": _goal > 0.0, "locked": locked}


func put_back(saved: Dictionary) -> void:
	locked = saved.locked
	_goal = absf(swing) if saved.open else 0.0
	angle = _goal
	_leaf.rotation_degrees.y = angle * signf(swing)
	if has_lock:
		_show_lock()


func touch() -> void:
	set_open(not is_open(), BY_HAND)


func touch_does() -> String:
	return "open or shut it"


## Somebody tries the handle. Returns whether the door would open.
func try_handle() -> bool:
	if locked:
		reported.emit("lock_tampered", {"door": id}, true)
	return not locked


func _show_lock() -> void:
	_lock_light.albedo_color = Color.RED if locked else Color.GREEN
	_lock_light.emission = _lock_light.albedo_color


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if has_lock:
		_mind_how_long(delta)
	if angle == _goal:
		return
	var next := move_toward(angle, _goal, DEGREES_PER_SECOND * delta)
	if _something_at(next):
		_held_up += delta
		if _held_up > PATIENCE:
			_give_up()
		return
	_held_up = 0.0
	angle = next
	_leaf.rotation_degrees.y = angle * signf(swing)


func _mind_how_long(delta: float) -> void:
	var before := _open_for
	_open_for = _open_for + delta if is_open() else 0.0
	if before < LEFT_OPEN and _open_for >= LEFT_OPEN:
		reported.emit("door_left_open", {"door": id}, true)


func _give_up() -> void:
	_problem = "Something is in the way of the %s door." % id
	reported.emit("door_blocked", {"door": id}, true)
	_held_up = 0.0
	# A closing door backs off. An opening one stays as far as it got.
	_goal = angle if _goal > 0.0 else absf(swing)


func _something_at(degrees: float) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _probe
	query.transform = global_transform * Transform3D(Basis(Vector3.UP, deg_to_rad(degrees * signf(swing))), Vector3.ZERO) \
		* Transform3D(Basis.IDENTITY, Vector3(width / 2 + 0.04, TALL / 2 + 0.03, 0))
	query.collision_mask = Layers.FURNITURE
	if _goal == 0.0:
		query.collision_mask |= Layers.LIVING | Layers.ROOMBAS
	return not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()
