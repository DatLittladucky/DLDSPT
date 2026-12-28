extends Node3D
## Your hand in the house. A click works whatever is under the pointer, and holding on picks it up.

const Device := preload("res://scripts/device.gd")
const Layers := preload("res://scripts/layers.gd")
const EVERYTHING := 127
const LONG_PRESS := 0.25     # seconds before a press turns into picking up
const NUDGE := 0.02          # radians the pointer may move before it does, too
const STEP := 0.05
const SLACK := 0.04          # how much smaller furniture is taken to be, so it can stand against a wall
const FASTEST_THROW := 6.0

var home: Node3D
## Metres. A ghost reaches everything it sees, a person doesn't.
var reach := 100.0
var ignored: Array[RID] = []
## What is under the pointer: a device, furniture, somebody or something. May be null.
var target: Node3D
var on_lock := false
var held: Node3D

var _from := Vector3.ZERO
var _way := Vector3.FORWARD
var _hit := Vector3.ZERO
var _pressed: Node3D
var _pressed_for := 0.0
var _pressed_way := Vector3.FORWARD
var _grip := Vector3.ZERO    # from the spot under the pointer to the middle of what is held
var _grip_height := 0.0
var _not_in_the_way: Array[RID] = []
var _speed := Vector3.ZERO


# ---------- pointing ----------
func point(from: Vector3, way: Vector3) -> void:
	_from = from
	_way = way
	if held:
		return
	var hit := _cast(EVERYTHING, ignored)
	target = _owner_of(hit.collider) if hit else null
	on_lock = not hit.is_empty() and hit.collider.has_meta("lock")
	_hit = hit.get("position", Vector3.ZERO)


func point_at_nothing() -> void:
	target = null


func _cast(layers: int, except: Array[RID]) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(_from, _from + _way * reach, layers, except)
	return get_world_3d().direct_space_state.intersect_ray(ray)


func _owner_of(node: Node) -> Node3D:
	while node:
		for group: String in ["devices", "living", "loose", "furniture"]:
			if node.is_in_group(group):
				return node
		node = node.get_parent()
	return null


## What the thing under the pointer is, and what you can do with it.
func hint() -> String:
	var thing := held if held else target
	if not is_instance_valid(thing):
		return ""
	var title := String(thing.name).capitalize()
	if thing.is_in_group("living"):
		title = thing.title
	elif thing.is_in_group("loose"):
		title = thing.kind.capitalize()
	if held:
		return title + ": let go to put it down" + (", wheel to turn it" if held.is_in_group("furniture") else "")
	var ways: Array[String] = []
	if on_lock:
		ways.append("click to turn the lock")
	elif thing is Device:
		ways.append("click to " + thing.touch_does())
	if is_movable(thing):
		ways.append("drag to move")
	if is_removable(thing):
		ways.append("Delete to remove")
	return title + (": " + ", ".join(ways) if ways else "")


# ---------- clicking and holding ----------
func press() -> void:
	_pressed = target
	_pressed_for = 0.0
	_pressed_way = _way
	_grip_height = _hit.y
	if target:
		_grip = (target.global_position - _spot()) * Vector3(1, 0, 1)


func release() -> void:
	if held:
		_put_down()
	elif is_instance_valid(_pressed) and _pressed == target and _pressed is Device:
		home.untouched = false
		if on_lock:
			_pressed.set_locked(not _pressed.locked, Device.BY_HAND)
		else:
			_pressed.touch()
	_pressed = null


## Take a guest, a pet or a small thing out of the house.
func remove() -> void:
	if held == null and is_instance_valid(target) and is_removable(target):
		target.queue_free()
		target = null


## Whoever came because of a 999 call stays until they are done.
func is_removable(thing: Node3D) -> bool:
	return (thing.is_in_group("living") or thing.is_in_group("loose")) and not thing.has_meta("crew")


func is_movable(thing: Node3D) -> bool:
	if thing.is_in_group("living") or thing.is_in_group("loose"):
		return true
	return thing.is_in_group("furniture") and thing.in_the_way and home.room_at(thing.global_position) != ""


func _process(delta: float) -> void:
	delta /= Engine.time_scale
	if held == null and is_instance_valid(_pressed) and is_movable(_pressed):
		_pressed_for += delta
		if _pressed_for > LONG_PRESS or _way.angle_to(_pressed_way) > NUDGE:
			_pick_up(_pressed)
	if not is_instance_valid(held):
		held = null
	elif held.is_in_group("loose"):
		_carry(delta)
	elif held.is_in_group("living"):
		held.global_position = _spot() + _grip + Vector3(0, 0.3, 0)
	else:
		_slide_to(_spot() + _grip)


# ---------- moving things ----------
func _pick_up(thing: Node3D) -> void:
	held = thing
	home.untouched = false
	if thing.is_in_group("living"):
		thing.carried = true
		return
	_not_in_the_way = []
	for body: CollisionObject3D in [thing] + thing.find_children("*", "CollisionObject3D", true, false):
		_not_in_the_way.append(body.get_rid())
	if thing.is_in_group("loose"):
		thing.freeze = true
		return
	# A chair may be tucked under a table. That has to let it out again.
	for touching in _touching(thing.global_transform, Layers.FURNITURE):
		_not_in_the_way.append(touching.rid)
	for spot: Dictionary in thing.get("spots") if thing.get("spots") else []:
		if is_instance_valid(spot.get("taken")):
			spot.taken.interrupt()


## Where the pointer is at the height you took hold of it.
func _spot() -> Vector3:
	var far := minf(reach, 30.0)
	if absf(_way.y) > 0.001 and (_grip_height - _from.y) / _way.y > 0.0:
		far = minf(far, (_grip_height - _from.y) / _way.y)
	return (_from + _way * far) * Vector3(1, 0, 1)


func _carry(delta: float) -> void:
	var hit := _cast(Layers.STRUCTURE | Layers.FURNITURE | Layers.DOORS, _not_in_the_way + ignored)
	var goal: Vector3 = hit.position + hit.normal * 0.25 if hit else _from + _way * minf(reach, 3.0)
	var next := held.global_position.lerp(goal, 1.0 - exp(-14.0 * delta))
	_speed = _speed.lerp((next - held.global_position) / maxf(delta, 0.001), 0.5)
	held.global_position = next


## Push furniture along the floor in small steps, sliding along whatever it runs into.
func _slide_to(goal: Vector3) -> void:
	for i in 100:
		var left := goal - held.global_position * Vector3(1, 0, 1)
		var step := left.limit_length(STEP)
		if left.length() < 0.005 or not (_shift(step) or _shift(Vector3(step.x, 0, 0)) or _shift(Vector3(0, 0, step.z))):
			return


func _shift(by: Vector3) -> bool:
	return by.length() > 0.001 and _move_to(held.global_transform.translated(by))


func _move_to(there: Transform3D) -> bool:
	if not _touching(there, Layers.STRUCTURE | Layers.FURNITURE | Layers.LIVING).is_empty():
		return false
	home.move_furniture(held, there)
	return true


## Turn what you hold, a bit at a time.
func turn(steps: int) -> void:
	if held and held.is_in_group("furniture"):
		_move_to(held.global_transform.rotated_local(Vector3.UP, deg_to_rad(15.0 * steps)))


func _touching(there: Transform3D, layers: int) -> Array[Dictionary]:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = BoxShape3D.new()
	query.shape.size = (held.size - Vector3.ONE * SLACK).maxf(0.02)
	query.transform = there.translated_local(Vector3(0, held.size.y / 2 + SLACK / 2, 0))
	query.collision_mask = layers
	query.exclude = _not_in_the_way
	return get_world_3d().direct_space_state.intersect_shape(query, 8)


func _put_down() -> void:
	if held.is_in_group("living"):
		held.put_down(home.navigation.closest(held.global_position, held.walker()))
	elif held.is_in_group("loose"):
		held.freeze = false
		held.linear_velocity = _speed.limit_length(FASTEST_THROW)
	held = null
