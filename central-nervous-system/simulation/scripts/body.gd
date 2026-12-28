@tool
extends Node3D
## What a person or pet looks like, and how their limbs move. It faces -Z.

const Shapes := preload("res://scripts/shapes.gd")

## People: stand, sit, lie. Pets: stand, sit, rest, eat.
var pose := "stand"
## How high the thing they sit or lie on is.
var seat := 0.0
## Metres per second, for the length of their stride.
var walking := 0.0
## Holding something in both arms.
var carrying := false

var _is_person := true
var _joints := {}
var _stand_height := 0.0
var _stride := 0.0
var _time := randf() * 10.0


func _joint(parent: Node3D, called: String, at: Vector3) -> Node3D:
	var joint := Node3D.new()
	joint.position = at
	parent.add_child(joint)
	_joints[called] = joint
	return joint


## look: skin, hair, shirt, trousers, and optionally long_hair, cap or hood.
func build_person(look: Dictionary) -> void:
	_stand_height = 0.92
	var skin: Color = look.skin
	var hips := _joint(self, "hips", Vector3(0, _stand_height, 0))
	Shapes.capsule(hips, 0.15, 0.32, Vector3(0, 0.02, 0), look.trousers).scale = Vector3(1.08, 0.9, 0.75)
	var trunk := _joint(hips, "trunk", Vector3.ZERO)
	Shapes.capsule(trunk, 0.17, 0.62, Vector3(0, 0.3, 0), look.shirt).scale = Vector3(1.08, 1, 0.7)
	Shapes.capsule(trunk, 0.075, 0.42, Vector3(0, 0.52, 0), look.shirt).rotation.z = PI / 2
	var head := _joint(trunk, "head", Vector3(0, 0.66, 0))
	Shapes.tube(head, 0.048, 0.12, Vector3(0, -0.03, 0.005), skin)
	Shapes.ball(head, 0.11, Vector3(0, 0.11, 0), skin).scale = Vector3(0.9, 1.15, 0.98)
	Shapes.ball(head, 0.017, Vector3(0, 0.09, -0.108), skin.darkened(0.08))
	Shapes.box(head, Vector3(0.05, 0.01, 0.01), Vector3(0, 0.045, -0.095), skin.darkened(0.4))
	for x in [-0.037, 0.037]:
		Shapes.ball(head, 0.017, Vector3(x, 0.125, -0.092), Color.WHITE)
		Shapes.ball(head, 0.01, Vector3(x, 0.125, -0.103), Color("20242c"))
		Shapes.ball(head, 0.022, Vector3(x * 2.65, 0.1, 0), skin)
	if look.has("hood"):
		Shapes.ball(head, 0.135, Vector3(0, 0.115, 0.022), look.hood).scale = Vector3(0.95, 1.1, 0.95)
		Shapes.box(head, Vector3(0.17, 0.09, 0.03), Vector3(0, 0.055, -0.1), look.hood)
	else:
		Shapes.ball(head, 0.118, Vector3(0, 0.145, 0.018), look.hair).scale = Vector3(0.95, 1.0, 1.0)
	if look.get("long_hair", false):
		Shapes.capsule(head, 0.095, 0.36, Vector3(0, 0.03, 0.05), look.hair).scale.z = 0.7
	if look.has("cap"):
		Shapes.tube(head, 0.12, 0.08, Vector3(0, 0.2, 0.01), look.cap, 0.1)
		Shapes.box(head, Vector3(0.17, 0.015, 0.11), Vector3(0, 0.168, -0.13), look.cap)
	for side in [-1, 1]:
		var tag := "left" if side < 0 else "right"
		var shoulder := _joint(trunk, "shoulder_" + tag, Vector3(side * 0.205, 0.52, 0))
		shoulder.rotation.z = side * 0.1
		Shapes.capsule(shoulder, 0.055, 0.36, Vector3(0, -0.14, 0), look.shirt)
		var elbow := _joint(shoulder, "elbow_" + tag, Vector3(0, -0.29, 0))
		Shapes.capsule(elbow, 0.042, 0.3, Vector3(0, -0.12, 0), skin)
		Shapes.ball(elbow, 0.048, Vector3(0, -0.28, 0), skin).scale = Vector3(0.7, 1.2, 1)
		var hip := _joint(hips, "hip_" + tag, Vector3(side * 0.09, 0, 0))
		Shapes.capsule(hip, 0.078, 0.5, Vector3(0, -0.21, 0), look.trousers)
		var knee := _joint(hip, "knee_" + tag, Vector3(0, -0.43, 0))
		Shapes.capsule(knee, 0.06, 0.46, Vector3(0, -0.2, 0), look.trousers)
		Shapes.box(knee, Vector3(0.095, 0.075, 0.26), Vector3(0, -0.45, -0.05), Color("2a2522"))
	_weld_limbs()


func build_pet(cat: bool, fur: Color) -> void:
	_is_person = false
	_stand_height = 0.36
	var pale := fur.lerp(Color.WHITE, 0.55)
	var hips := _joint(self, "hips", Vector3(0, _stand_height, 0))
	Shapes.capsule(hips, 0.1 if cat else 0.115, 0.58, Vector3.ZERO, fur).rotation.x = PI / 2
	Shapes.ball(hips, 0.12 if cat else 0.135, Vector3(0, -0.01, -0.17), fur)
	Shapes.ball(hips, 0.08, Vector3(0, -0.045, -0.23), pale)
	var head := _joint(hips, "head", Vector3(0, 0.07, -0.25))
	Shapes.capsule(head, 0.065, 0.24, Vector3(0, 0.05, -0.03), fur).rotation.x = -0.5
	Shapes.tube(head, 0.072, 0.03, Vector3(0, 0.06, -0.035), Color("b03a3a") if not cat else Color("2f7fae")).rotation.x = -0.5
	Shapes.ball(head, 0.1, Vector3(0, 0.17, -0.09), fur)
	var snout := 0.055 if cat else 0.11
	Shapes.capsule(head, 0.042, snout + 0.08, Vector3(0, 0.14, -0.14 - snout / 2), pale).rotation.x = PI / 2
	Shapes.ball(head, 0.017, Vector3(0, 0.155, -0.18 - snout), Color("1b1b1d") if not cat else Color("d98a94"))
	for side in [-1, 1]:
		Shapes.ball(head, 0.016, Vector3(side * 0.045, 0.2, -0.172), Color("9ac14a") if cat else Color("241a12"))
		if cat:
			Shapes.tube(head, 0.035, 0.08, Vector3(side * 0.055, 0.275, -0.08), fur.darkened(0.1), 0.0)
		else:
			var ear := Shapes.box(head, Vector3(0.025, 0.13, 0.075), Vector3(side * 0.1, 0.16, -0.07), fur.darkened(0.35))
			ear.rotation.z = side * 0.25
		for end in [-1, 1]:
			var leg := _joint(hips, "leg_%d_%d" % [side, end], Vector3(side * 0.075, -0.03, end * 0.2))
			Shapes.capsule(leg, 0.034, 0.34, Vector3(0, -0.14, 0), fur)
			Shapes.ball(leg, 0.04, Vector3(0, -0.295, -0.02), pale)
	var tail := _joint(hips, "tail", Vector3(0, 0.05, 0.27))
	Shapes.capsule(tail, 0.022, 0.4 if cat else 0.27, Vector3(0, 0.16 if cat else 0.1, 0.05), fur.darkened(0.1)).rotation.x = 0.35
	_weld_limbs()
	if cat:
		scale = Vector3.ONE * 0.68


func _weld_limbs() -> void:
	for joint: Node3D in _joints.values():
		Shapes.weld(joint)


func _process(delta: float) -> void:
	if _joints.is_empty():
		return
	_time += delta
	_stride = _stride + delta * walking * (5.4 if _is_person else 11.0) if walking > 0.05 else 0.0
	var goal := _person_goal() if _is_person else _pet_goal()
	if carrying:
		goal.merge({"shoulder_left": 0.55, "shoulder_right": 0.55, "elbow_left": 1.0, "elbow_right": 1.0}, true)
	var ease := 1.0 - exp(-9.0 * delta)
	for joint: String in _joints:
		if joint != "hips":
			_joints[joint].rotation.x = lerp_angle(_joints[joint].rotation.x, goal.get(joint, 0.0), ease)
	var hips: Node3D = _joints.hips
	hips.position = hips.position.lerp(Vector3(0, goal.height, 0), ease)
	hips.rotation.x = lerp_angle(hips.rotation.x, goal.get("pitch", 0.0), ease)
	if _joints.has("tail"):
		_joints.tail.rotation.z = sin(_time * goal.wag) * 0.45


func _person_goal() -> Dictionary:
	var breath := sin(_time * 1.6) * 0.012
	if pose == "sit":
		return {"height": seat + 0.1, "trunk": -0.08 + breath, "hip_left": 1.5, "hip_right": 1.45, "knee_left": -1.45,
			"knee_right": -1.4, "shoulder_left": 0.45, "shoulder_right": 0.5, "elbow_left": 0.75, "elbow_right": 0.7}
	if pose == "lie":
		return {"height": seat + 0.13, "pitch": PI / 2, "trunk": breath, "elbow_left": 0.5, "shoulder_left": 0.15, "hip_right": 0.06}
	if pose == "busy":
		return {"height": _stand_height, "trunk": 0.12 + breath, "head": 0.25, "shoulder_left": 0.75 + 0.12 * sin(_time * 2.3),
			"shoulder_right": 0.8 + 0.15 * sin(_time * 3.1), "elbow_left": 0.8, "elbow_right": 0.75}
	if walking <= 0.05:
		return {"height": _stand_height, "trunk": breath, "elbow_left": 0.12, "elbow_right": 0.12}
	var swing := sin(_stride)
	return {"height": _stand_height - 0.02 + absf(cos(_stride)) * 0.025, "trunk": 0.04,
		"hip_left": swing * 0.5, "hip_right": -swing * 0.5,
		"knee_left": -0.12 - 0.75 * maxf(0.0, cos(_stride)), "knee_right": -0.12 - 0.75 * maxf(0.0, -cos(_stride)),
		"shoulder_left": -swing * 0.45, "shoulder_right": swing * 0.45, "elbow_left": 0.3, "elbow_right": 0.3}


func _pet_goal() -> Dictionary:
	if pose == "rest":
		return {"height": seat + 0.12, "head": -0.55, "leg_-1_-1": 1.35, "leg_1_-1": 1.35, "leg_-1_1": -1.35, "leg_1_1": -1.35, "wag": 0.8}
	if pose == "sit":
		return {"height": seat + 0.29, "pitch": 0.75, "head": -0.6, "leg_-1_-1": -0.75, "leg_1_-1": -0.75,
			"leg_-1_1": 0.8, "leg_1_1": 0.8, "wag": 5.0}
	if pose == "eat":
		return {"height": _stand_height - 0.04, "pitch": -0.12, "head": -1.25 + 0.08 * sin(_time * 9.0), "wag": 7.0}
	if walking <= 0.05:
		return {"height": _stand_height, "wag": 3.0}
	var swing := sin(_stride) * 0.55
	return {"height": _stand_height + absf(sin(_stride)) * 0.015, "leg_-1_-1": swing, "leg_1_1": swing, "leg_1_-1": -swing,
		"leg_-1_1": -swing, "wag": 6.0}
