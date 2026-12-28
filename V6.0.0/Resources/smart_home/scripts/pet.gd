@tool
extends Node3D
## What a cat or dog looks like, and how its limbs move. It faces -Z.

const Shapes := preload("res://scripts/shapes.gd")

## stand, sit, rest or eat.
var pose := "stand"
## How high the thing it lies on is.
var seat := 0.0
## Metres per second, for its stride.
var walking := 0.0

var _joints := {}
var _rest := {}  # how each joint is turned when nothing is going on
var _stand_height := 0.0
var _stride := 0.0
var _time := randf() * 100.0


func _joint(parent: Node3D, called: String, at: Vector3, turned := Vector3.ZERO) -> Node3D:
	var joint := Node3D.new()
	joint.position = at
	joint.rotation = turned
	parent.add_child(joint)
	_joints[called] = joint
	_rest[called] = turned
	return joint


func _loft(on: Node3D, rings: Array, color: Color, made_of: float, at := Vector3.ZERO, sides := 14) -> MeshInstance3D:
	return Shapes.loft(on, rings, at, Shapes.finish(color, made_of), sides, 3)


func _ball(on: Node3D, radius: float, at: Vector3, color: Color, made_of: float, stretch := Vector3.ONE) -> void:
	Shapes.ball(on, radius, at, Shapes.finish(color, made_of)).scale = stretch


func build_pet(cat: bool, fur: Color) -> void:
	_stand_height = 0.36
	var pale := fur.lerp(Color("efe7da"), 0.6)
	var thin := 0.86 if cat else 1.0
	var hips := _joint(self, "hips", Vector3(0, _stand_height, 0))
	# Lofts go up, so everything that runs along the body is laid down: up becomes forward, and depth becomes height.
	var forward := Vector3(-PI / 2, 0, 0)
	_loft(hips, [[-0.31, 0.04, 0.045, 0, 0.02], [-0.25, 0.082 * thin, 0.092 * thin, 0, 0.004], [-0.12, 0.084 * thin, 0.088 * thin, 0, 0.012], [0.0, 0.09 * thin, 0.104 * thin, 0, 0.0],
		[0.12, 0.099 * thin, 0.126 * thin, 0, -0.014], [0.2, 0.09 * thin, 0.12 * thin, 0, -0.006], [0.275, 0.05, 0.07, 0, 0.022]], fur, Shapes.FUR, Vector3.ZERO, 18).rotation = forward
	_loft(hips, [[-0.05, 0.04, 0.03, 0, -0.072 * thin], [0.08, 0.068, 0.06, 0, -0.075 * thin], [0.2, 0.07, 0.075, 0, -0.048 * thin], [0.272, 0.04, 0.05, 0, -0.005]], pale, Shapes.FUR).rotation = forward
	var head := _joint(hips, "head", Vector3(0, 0.07, -0.25))
	_loft(head, [[-0.1, 0.075 * thin, 0.095 * thin, 0, 0.06], [0.0, 0.062 * thin, 0.078 * thin, 0, 0.012], [0.08, 0.052 * thin, 0.062 * thin, 0, -0.03], [0.16, 0.045, 0.05, 0, -0.06]], fur, Shapes.FUR)
	var collar := Shapes.tube(head, 0.066 * thin, 0.022, Vector3(0, 0.055, -0.018), Shapes.finish(Color("9e3431") if not cat else Color("2f6f96"), Shapes.CLOTH))
	collar.scale.z = 1.15
	collar.rotation.x = -0.42
	_ball(head, 0.012, Vector3(0, 0.012, -0.082), Color("c9a94a"), Shapes.METAL)
	if cat:
		_cat_face(head, fur, pale, forward)
	else:
		_dog_face(head, fur, pale, forward)
	for side: float in [-1.0, 1.0]:
		for end in [-1, 1]:
			var leg := _joint(hips, "leg_%d_%d" % [side, end], Vector3(side * 0.066, -0.03, end * 0.2))
			if end < 0:
				_loft(leg, [[-0.31, 0.021, 0.024, 0, -0.004], [-0.2, 0.019, 0.022], [-0.12, 0.024, 0.031, 0, 0.006], [-0.03, 0.031, 0.05, 0, 0.004], [0.05, 0.026, 0.05, 0, 0.0]], fur, Shapes.FUR)
			else:
				_loft(leg, [[-0.31, 0.02, 0.023, 0, 0.014], [-0.22, 0.017, 0.021, 0, 0.042], [-0.16, 0.02, 0.028, 0, 0.044], [-0.08, 0.033, 0.055, 0, 0.012], [0.0, 0.042, 0.075, 0, 0.0], [0.06, 0.032, 0.06, 0, 0.0]], fur, Shapes.FUR)
			_ball(leg, 0.029, Vector3(0, -0.312, -0.018 + (0.012 if end > 0 else 0.0)), pale, Shapes.FUR, Vector3(0.95, 0.62, 1.35))
	var tail := _joint(hips, "tail", Vector3(0, 0.04, 0.28))
	if cat:
		_loft(tail, [[0.0, 0.017, 0.017], [0.12, 0.017, 0.017, 0, 0.07], [0.24, 0.016, 0.016, 0, 0.09], [0.36, 0.013, 0.013, 0, 0.05], [0.42, 0.006, 0.006, 0, 0.02]], fur.darkened(0.12), Shapes.FUR, Vector3.ZERO, 10)
		scale = Vector3.ONE * 0.68
	else:
		_loft(tail, [[0.0, 0.024, 0.024], [0.09, 0.024, 0.026, 0, 0.055], [0.2, 0.021, 0.026, 0, 0.075], [0.29, 0.008, 0.01, 0, 0.055]], fur.lerp(pale, 0.25), Shapes.FUR, Vector3.ZERO, 10)
	_weld_limbs()


func _dog_face(head: Node3D, fur: Color, pale: Color, forward: Vector3) -> void:
	var skull := Vector3(0, 0.175, -0.07)
	_loft(head, [[-0.07, 0.035, 0.038, 0, 0.0], [-0.03, 0.062, 0.062, 0, 0.004], [0.03, 0.066, 0.062, 0, 0.004], [0.075, 0.05, 0.046, 0, -0.008], [0.1, 0.037, 0.036, 0, -0.018]], fur, Shapes.FUR, skull, 16).rotation = forward
	_loft(head, [[0.06, 0.042, 0.036, 0, -0.022], [0.11, 0.035, 0.034, 0, -0.022], [0.165, 0.031, 0.028, 0, -0.022], [0.195, 0.022, 0.02, 0, -0.02]], pale, Shapes.FUR, skull).rotation = forward
	_ball(head, 0.017, skull + Vector3(0, -0.006, -0.2), Color("17161a"), Shapes.GLOSS, Vector3(1.1, 0.75, 0.8))
	_ball(head, 0.026, skull + Vector3(0, -0.046, -0.14), Color("2b2220"), Shapes.PAINT, Vector3(0.95, 0.22, 1.9))  # mouth
	for side: float in [-1.0, 1.0]:
		_ball(head, 0.0125, skull + Vector3(side * 0.034, 0.02, -0.079), Color("1f150f"), Shapes.GLOSS)
		var ear := _loft(head, [[-0.13, 0.008, 0.02, 0, 0.0], [-0.09, 0.011, 0.038], [-0.04, 0.011, 0.036], [0.0, 0.01, 0.022]], fur.darkened(0.32), Shapes.FUR, skull + Vector3(side * 0.062, 0.045, 0.0), 10)
		ear.rotation = Vector3(-0.15, 0, side * 0.24)


func _cat_face(head: Node3D, fur: Color, pale: Color, forward: Vector3) -> void:
	var skull := Vector3(0, 0.175, -0.075)
	_loft(head, [[-0.075, 0.035, 0.038], [-0.03, 0.07, 0.065], [0.025, 0.075, 0.068], [0.065, 0.058, 0.05, 0, -0.008], [0.09, 0.036, 0.032, 0, -0.018]], fur, Shapes.FUR, skull, 16).rotation = forward
	_ball(head, 0.032, skull + Vector3(0, -0.028, -0.08), pale, Shapes.FUR, Vector3(1.15, 0.8, 0.85))
	_ball(head, 0.009, skull + Vector3(0, -0.01, -0.108), Color("c98a90"), Shapes.GLOSS, Vector3(1.1, 0.8, 0.8))
	for side: float in [-1.0, 1.0]:
		_ball(head, 0.0165, skull + Vector3(side * 0.036, 0.012, -0.071), Color("a5b04a"), Shapes.GLOSS, Vector3(1, 1, 0.7))
		_ball(head, 0.008, skull + Vector3(side * 0.037, 0.012, -0.082), Color("12120f"), Shapes.GLOSS, Vector3(0.55, 1.2, 0.5))
		var ear := _loft(head, [[-0.01, 0.034, 0.014], [0.03, 0.024, 0.01], [0.075, 0.004, 0.004]], fur.darkened(0.12), Shapes.FUR, skull + Vector3(side * 0.047, 0.055, 0.0), 8)
		ear.rotation = Vector3(0.1, side * 0.3, -side * 0.22)


func _weld_limbs() -> void:
	for joint: Node3D in _joints.values():
		Shapes.weld(joint)


# ---------- moving ----------
func _process(delta: float) -> void:
	if _joints.is_empty():
		return
	_time += delta
	_stride = _stride + delta * walking * 11.0 if walking > 0.05 else 0.0
	var goal := _pet_goal()
	var ease := 1.0 - exp(-9.0 * delta)
	for joint: String in _joints:
		if joint != "hips" and joint != "tail":
			_turn(joint, goal.get(joint, 0.0), ease)
	var hips: Node3D = _joints.hips
	hips.position = hips.position.lerp(Vector3(goal.get("shift", 0.0), goal.height, 0), ease)
	_turn("hips", goal.get("pitch", 0.0), ease)
	if _joints.has("tail"):
		_joints.tail.rotation.z = sin(_time * goal.wag) * 0.45


## A goal is how far a joint is turned from its rest: around x, or around all three.
func _turn(joint: String, goal: Variant, ease: float) -> void:
	var wanted: Vector3 = _rest[joint] + (goal if goal is Vector3 else Vector3(goal, 0, 0))
	var node: Node3D = _joints[joint]
	node.rotation = Vector3(lerp_angle(node.rotation.x, wanted.x, ease), lerp_angle(node.rotation.y, wanted.y, ease), lerp_angle(node.rotation.z, wanted.z, ease))


func _pet_goal() -> Dictionary:
	var sniff := Vector3(0.05 * sin(_time * 0.7), 0.3 * sin(_time * 0.4) * sin(_time * 0.17), 0)
	if pose == "rest":
		return {"height": seat + 0.12, "head": Vector3(-0.6, 0.25, 0), "leg_-1_-1": 1.35, "leg_1_-1": 1.3, "leg_-1_1": -1.35, "leg_1_1": -1.3, "wag": 0.8}
	if pose == "sit":
		return {"height": seat + 0.29, "pitch": 0.75, "head": sniff + Vector3(-0.6, 0, 0), "leg_-1_-1": -0.75, "leg_1_-1": -0.75,
			"leg_-1_1": 0.8, "leg_1_1": 0.8, "wag": 5.0}
	if pose == "eat":
		return {"height": _stand_height - 0.04, "pitch": -0.12, "head": -1.25 + 0.08 * sin(_time * 9.0), "wag": 7.0}
	if walking <= 0.05:
		return {"height": _stand_height, "head": sniff, "wag": 3.0}
	var swing := sin(_stride) * 0.55
	return {"height": _stand_height + absf(sin(_stride)) * 0.015, "head": 0.05 * sin(_stride * 2.0), "leg_-1_-1": swing, "leg_1_1": swing, "leg_1_-1": -swing,
		"leg_-1_1": -swing, "wag": 6.0}
