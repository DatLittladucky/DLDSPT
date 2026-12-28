@tool
extends "res://scripts/device.gd"
## A small sensor on the wall that feels warm bodies moving, and how warm the room is. It can't tell
## who it is, and it doesn't notice roombas. Runs on a battery. The node faces +Z.

const Shapes := preload("res://scripts/shapes.gd")
const Layers := preload("res://scripts/layers.gd")
const CHECK_EVERY := 0.25
const SMALLEST_MOVE := 0.03
const HOLD := 20.0

var home: Node3D
var clock := func() -> String: return ""
var motion := false
var last_motion := ""
var _area: Area3D
var _seen := {}       # body -> where it was
var _until_check := 0.0
var _quiet_for := 0.0
var _light: StandardMaterial3D


func _ready() -> void:
	Shapes.box(self, Vector3(0.06, 0.09, 0.03), Vector3(0, 0, 0.015), Color("f5f4f0"))
	Shapes.ball(self, 0.022, Vector3(0, -0.01, 0.03), Color("d5dbe0"))
	_light = Shapes.paint(Color("3a3d42"), 1.0)
	Shapes.ball(self, 0.005, Vector3(0, 0.03, 0.03), _light)


func status() -> Dictionary:
	return {"room": room, "motion": motion, "last_motion": last_motion if last_motion else null,
		"temperature_f": roundf(home.climate.temperature(room))}


func _watch_room() -> void:
	var covered: Rect2 = home.room(room).area()
	_area = Area3D.new()
	_area.collision_layer = 0
	_area.collision_mask = Layers.LIVING
	_area.top_level = true
	Shapes.collide(_area, Vector3(covered.size.x, 2.4, covered.size.y), Vector3.ZERO)
	add_child(_area)
	_area.global_transform = Transform3D(Basis.IDENTITY, Vector3(covered.get_center().x, 1.2, covered.get_center().y))


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or home == null:
		return
	if _area == null:
		_watch_room()
	_until_check -= delta
	_quiet_for += delta
	if _until_check > 0.0:
		return
	_until_check = CHECK_EVERY
	var here := {}
	var moved := false
	for body in _area.get_overlapping_bodies():
		here[body] = body.global_position
		if not _seen.has(body) or body.global_position.distance_to(_seen[body]) > SMALLEST_MOVE:
			moved = true
	_seen = here
	if moved:
		_quiet_for = 0.0
		last_motion = clock.call()
	if moved and not motion:
		motion = true
		reported.emit("motion_detected", {"room": room}, false)
	elif motion and _quiet_for > HOLD:
		motion = false
		reported.emit("motion_cleared", {"room": room}, false)
	_light.albedo_color = Color("ff5340") if moved else Color("3a3d42")
	_light.emission = _light.albedo_color
