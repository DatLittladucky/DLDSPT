@tool
extends Node3D
## What a person or pet looks like, and how their limbs move. It faces -Z.

const Shapes := preload("res://scripts/shapes.gd")
const Clutter := preload("res://scripts/clutter.gd")

## People: stand, sit, lie, busy. Pets: stand, sit, rest, eat.
var pose := "stand"
## How high the thing they sit or lie on is.
var seat := 0.0
## Metres per second, for the length of their stride.
var walking := 0.0
## Holding something in both arms.
var carrying := false

var _is_person := true
## The phone in their right hand, out only while they look at it.
var phone: MeshInstance3D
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


# ---------- people ----------
## look: skin, hair, shirt, trousers, and optionally long_hair, long_sleeves, beard, cap, hood, shorts or uniform.
func build_person(look: Dictionary) -> void:
	_stand_height = 0.92
	var skin: Color = look.skin
	var shirt: Color = look.shirt
	var trousers: Color = look.trousers
	# People with long hair get narrower shoulders and wider hips here. It's crude, but nobody should have the same outline.
	var slim: bool = look.get("long_hair", false)
	var shoulder := 0.18 if slim else 0.202
	var hips := _joint(self, "hips", Vector3(0, _stand_height, 0))
	var hip := 1.07 if slim else 1.0
	_loft(hips, [[-0.13, 0.1, 0.08, 0, 0.012, 2.3], [-0.07, 0.15 * hip, 0.112, 0, 0.018, 2.5], [0.01, 0.163 * hip, 0.12, 0, 0.016, 2.5], [0.09, 0.15, 0.108, 0, 0.006, 2.4],
		[0.15, 0.138, 0.1, 0, 0, 2.3]], trousers, Shapes.CLOTH)
	var trunk := _joint(hips, "trunk", Vector3.ZERO)
	var waist := 0.133 if slim else 0.148
	_loft(trunk, [[-0.02, 0.181 * hip, 0.139, 0, 0.014, 2.5], [0.05, 0.176 * hip, 0.133, 0, 0.012, 2.5], [0.15, waist + 0.012, 0.115, 0, 0.002, 2.4], [0.24, waist, 0.107, 0, -0.004, 2.4],
		[0.35, shoulder * 0.83, 0.122 if slim else 0.117, 0, -0.012 if slim else -0.006, 2.5], [0.44, shoulder * 0.9, 0.108, 0, 0.002, 2.6], [0.495, shoulder * 0.95, 0.088, 0, 0.01, 2.3],
		[0.54, shoulder * 0.66, 0.072, 0, 0.014, 2.1], [0.58, 0.068, 0.064, 0, 0.012]], shirt, Shapes.CLOTH, Vector3.ZERO, 20)
	Shapes.tube(trunk, 0.068, 0.022, Vector3(0, 0.582, 0.01), Shapes.finish(shirt.darkened(0.18), Shapes.CLOTH), 0.062)
	_head(_joint(trunk, "head", Vector3(0, 0.66, 0)), look, slim)
	for side: float in [-1.0, 1.0]:
		var tag := "left" if side < 0.0 else "right"
		_arm(_joint(trunk, "shoulder_" + tag, Vector3(side * shoulder, 0.472, 0.008), Vector3(0, 0, side * 0.11)), tag, side, look)
		_leg(_joint(hips, "hip_" + tag, Vector3(side * 0.088, 0, 0.012), Vector3(0, -side * 0.08, side * 0.02)), tag, trousers, look)
	_dress(hips, trunk, look)
	_weld_limbs()
	phone = Shapes.box(_joints.elbow_right, Vector3(0.036, 0.13, 0.014), Vector3(-0.015, -0.36, -0.045), Color("15171c"))
	phone.material_override = Shapes.paint(Color("9fb6d8"), 0.35)
	phone.visible = false


func _head(head: Node3D, look: Dictionary, slim: bool) -> void:
	var skin: Color = look.skin
	var hair: Color = look.hair
	var jaw := 0.92 if slim else 1.0
	_loft(head, [[-0.13, 0.062, 0.06, 0, 0.012], [-0.07, 0.05, 0.053, 0, 0.008], [0.0, 0.05, 0.054, 0, 0.002], [0.05, 0.052, 0.054, 0, 0.004]], skin, Shapes.SKIN)
	_loft(head, [[0.0, 0.026 * jaw, 0.026, 0, -0.06], [0.018, 0.045 * jaw, 0.05, 0, -0.036], [0.05, 0.06 * jaw, 0.074, 0, -0.014, 2.2], [0.09, 0.068, 0.087, 0, -0.004, 2.1],
		[0.13, 0.073, 0.093, 0, 0.004, 2.1], [0.17, 0.072, 0.093, 0, 0.008], [0.205, 0.058, 0.078, 0, 0.01], [0.228, 0.03, 0.042, 0, 0.012]], skin, Shapes.SKIN, Vector3.ZERO, 18)
	_loft(head, [[0.066, 0.011, 0.007, 0, -0.092], [0.076, 0.016, 0.018, 0, -0.095], [0.092, 0.011, 0.015, 0, -0.095], [0.122, 0.0075, 0.009, 0, -0.088]], skin, Shapes.SKIN, Vector3.ZERO, 10)  # nose
	_ball(head, 0.02, Vector3(0, 0.041, -0.078), skin.lerp(Color("8f3f3a"), 0.4), Shapes.SKIN, Vector3(1.05, 0.3, 0.45))  # lips
	for x: float in [-0.031, 0.031]:
		_ball(head, 0.019, Vector3(x, 0.118, -0.079), skin.darkened(0.28), Shapes.SKIN, Vector3(1.0, 0.72, 0.6))
		_ball(head, 0.0125, Vector3(x, 0.117, -0.083), Color("dcd7cf"), Shapes.GLOSS, Vector3(1.0, 0.62, 0.7))
		_ball(head, 0.0065, Vector3(x * 0.98, 0.117, -0.0895), Color("2a211c"), Shapes.GLOSS, Vector3(1, 1, 0.6))
		var brow := Shapes.box(head, Vector3(0.034, 0.007, 0.01), Vector3(x * 1.08, 0.139, -0.086), Shapes.finish(hair.darkened(0.15), Shapes.FUR))
		brow.rotation = Vector3(0, -x * 9.0, -x * 4.0)
		_ball(head, 0.022, Vector3(x * 2.38, 0.1, 0.008), skin.darkened(0.06), Shapes.SKIN, Vector3(0.32, 1.25, 0.8))
	if look.get("beard", false):
		_loft(head, [[-0.008, 0.03, 0.03, 0, -0.06], [0.014, 0.05, 0.054, 0, -0.036], [0.034, 0.059, 0.071, 0, -0.018, 2.2], [0.06, 0.066, 0.07, 0, -0.001, 2.2]], hair, Shapes.FUR, Vector3.ZERO, 16)
		_ball(head, 0.021, Vector3(0, 0.056, -0.0815), hair, Shapes.FUR, Vector3(1.15, 0.32, 0.5))
	if look.has("hood"):
		_loft(head, [[-0.11, 0.13, 0.11, 0, 0.025], [-0.04, 0.085, 0.09, 0, 0.022], [0.04, 0.084, 0.092, 0, 0.022], [0.13, 0.09, 0.1, 0, 0.019], [0.2, 0.077, 0.095, 0, 0.012], [0.25, 0.04, 0.05, 0, 0.012]],
			look.hood, Shapes.CLOTH, Vector3.ZERO, 18)
		_loft(head, [[-0.005, 0.04, 0.05, 0, -0.045], [0.04, 0.064, 0.082, 0, -0.018], [0.088, 0.07, 0.092, 0, -0.008]], look.hood.darkened(0.2), Shapes.CLOTH, Vector3.ZERO, 16)
		return
	_loft(head, [[0.055, 0.06, 0.04, 0, 0.05], [0.1, 0.077, 0.066, 0, 0.036], [0.15, 0.081, 0.09, 0, 0.018], [0.185, 0.079, 0.1, 0, 0.007], [0.222, 0.063, 0.083, 0, 0.007], [0.246, 0.032, 0.042, 0, 0.01]],
		hair, Shapes.FUR, Vector3.ZERO, 18)
	if look.get("long_hair", false):
		_loft(head, [[-0.17, 0.05, 0.018, 0.006, 0.085], [-0.1, 0.08, 0.034, 0, 0.076], [0.0, 0.088, 0.05, 0, 0.056], [0.09, 0.086, 0.07, 0, 0.034], [0.16, 0.078, 0.07, 0, 0.022]], hair, Shapes.FUR, Vector3.ZERO, 16)
		for x: float in [-1.0, 1.0]:
			_loft(head, [[-0.09, 0.012, 0.022, x * 0.082, -0.012], [0.0, 0.018, 0.034, x * 0.079, -0.012], [0.1, 0.016, 0.044, x * 0.071, -0.014], [0.17, 0.014, 0.04, x * 0.05, -0.02]], hair, Shapes.FUR, Vector3.ZERO, 10)
	if look.has("cap"):
		_loft(head, [[0.155, 0.083, 0.1, 0, 0.008], [0.19, 0.083, 0.1, 0, 0.008], [0.23, 0.07, 0.085, 0, 0.012], [0.256, 0.03, 0.04, 0, 0.012]], look.cap, Shapes.CLOTH, Vector3.ZERO, 18)
		var peak := Shapes.cushion(head, Vector3(0.15, 0.02, 0.15), Vector3(0, 0.163, -0.115), Shapes.finish(look.cap.darkened(0.12), Shapes.CLOTH), 0.3)
		peak.rotation.x = 0.16


func _arm(arm: Node3D, tag: String, side: float, look: Dictionary) -> void:
	var skin: Color = look.skin
	var shirt: Color = look.shirt
	var covered: bool = look.get("long_sleeves", false)
	var hem := -0.31 if covered else -0.17
	_loft(arm, [[hem, 0.047 if covered else 0.055, 0.052 if covered else 0.061], [-0.09, 0.051, 0.058], [-0.02, 0.052, 0.062, -side * 0.006], [0.025, 0.041, 0.052, -side * 0.016], [0.05, 0.02, 0.03, -side * 0.03]], shirt, Shapes.CLOTH)
	if not covered:
		_loft(arm, [[-0.3, 0.037, 0.04], [-0.22, 0.04, 0.044], [-0.1, 0.044, 0.048]], skin, Shapes.SKIN)
	var elbow := _joint(arm, "elbow_" + tag, Vector3(0, -0.29, 0), Vector3(0, -side * 0.25, -side * 0.06))
	if covered:
		_loft(elbow, [[-0.235, 0.033, 0.036], [-0.2, 0.034, 0.038], [-0.08, 0.043, 0.047], [0.0, 0.044, 0.048], [0.03, 0.03, 0.034]], shirt, Shapes.CLOTH)
		_loft(elbow, [[-0.25, 0.021, 0.027], [-0.2, 0.024, 0.029]], skin, Shapes.SKIN, Vector3.ZERO, 10)
	else:
		_loft(elbow, [[-0.25, 0.021, 0.027], [-0.17, 0.028, 0.032], [-0.07, 0.038, 0.042], [0.0, 0.037, 0.04], [0.03, 0.028, 0.03]], skin, Shapes.SKIN)
	# A hand with its fingers a little curled and the thumb in front.
	_loft(elbow, [[-0.41, 0.008, 0.02, -side * 0.022], [-0.385, 0.011, 0.03, -side * 0.013], [-0.34, 0.013, 0.038, -side * 0.003], [-0.29, 0.016, 0.039], [-0.245, 0.02, 0.027]], skin, Shapes.SKIN, Vector3.ZERO, 12)
	var thumb := _loft(elbow, [[-0.065, 0.007, 0.007], [-0.03, 0.0095, 0.0105], [0.0, 0.011, 0.013]], skin, Shapes.SKIN, Vector3(-side * 0.004, -0.278, -0.03), 8)
	thumb.rotation = Vector3(0.45, 0, -side * 0.15)


## The small things that make clothes read as clothes: a belt, and for a uniform a collar, placket and pocket.
func _dress(hips: Node3D, trunk: Node3D, look: Dictionary) -> void:
	var leather := Shapes.finish(Color("241d18"), Shapes.GLOSS)
	_loft(hips, [[0.085, 0.155, 0.113, 0, 0.006, 2.4], [0.125, 0.146, 0.106, 0, 0.003, 2.4]], Color("241d18"), Shapes.PAINT)
	Shapes.box(hips, Vector3(0.045, 0.035, 0.012), Vector3(0, 0.105, -0.108), Shapes.finish(Color("9a9486"), Shapes.METAL))
	if not look.get("uniform", false):
		return
	var shirt: Color = look.shirt
	var dark := Shapes.finish(shirt.darkened(0.35), Shapes.CLOTH)
	Shapes.box(trunk, Vector3(0.016, 0.36, 0.008), Vector3(0, 0.31, -0.126), dark).rotation.x = -0.04
	Shapes.box(trunk, Vector3(0.062, 0.058, 0.008), Vector3(0.078, 0.39, -0.12), dark).rotation.x = -0.1
	Shapes.box(trunk, Vector3(0.05, 0.022, 0.012), Vector3(-0.072, 0.41, -0.122), Shapes.finish(Color("d9d4c4"), Shapes.PAINT)).rotation.x = -0.1  # name badge
	for side: float in [-1.0, 1.0]:
		var flap := Shapes.box(trunk, Vector3(0.07, 0.012, 0.045), Vector3(side * 0.045, 0.562, -0.055), dark, 0.004)
		flap.rotation = Vector3(0.5, side * 0.5, side * 0.3)


func _leg(leg: Node3D, tag: String, trousers: Color, look: Dictionary) -> void:
	_loft(leg, [[-0.44, 0.058, 0.062, 0, 0.002], [-0.32, 0.066, 0.073, 0, 0.004], [-0.17, 0.079, 0.089, 0, 0.004], [-0.05, 0.088, 0.1, 0, 0.002], [0.03, 0.08, 0.095, 0, 0]], trousers, Shapes.CLOTH)
	var knee := _joint(leg, "knee_" + tag, Vector3(0, -0.43, 0))
	if look.get("shorts", false):
		_loft(knee, [[-0.06, 0.066, 0.07, 0, 0.0], [0.0, 0.062, 0.066], [0.03, 0.05, 0.053]], trousers, Shapes.CLOTH)
		_loft(knee, [[-0.4, 0.034, 0.038, 0, 0.004], [-0.27, 0.044, 0.05, 0, 0.012], [-0.14, 0.052, 0.06, 0, 0.012], [-0.03, 0.047, 0.05, 0, 0.0]], look.skin, Shapes.SKIN)
		_loft(knee, [[-0.445, 0.042, 0.047], [-0.34, 0.043, 0.048, 0, 0.008]], Color("c9c6bd"), Shapes.CLOTH)  # socks
	else:
		_loft(knee, [[-0.435, 0.058, 0.066, 0, 0.0], [-0.4, 0.056, 0.063, 0, 0.004], [-0.27, 0.056, 0.062, 0, 0.01], [-0.14, 0.059, 0.067, 0, 0.011], [-0.03, 0.057, 0.061, 0, 0.002], [0.03, 0.05, 0.053]], trousers, Shapes.CLOTH)
	Clutter.shoe(knee, Transform3D(Basis.IDENTITY, Vector3(0, -0.49, -0.045)), look.get("shoes", Color("3b3735")))


# ---------- pets ----------
func build_pet(cat: bool, fur: Color) -> void:
	_is_person = false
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
	_stride = _stride + delta * walking * (5.4 if _is_person else 11.0) if walking > 0.05 else 0.0
	var goal := _person_goal() if _is_person else _pet_goal()
	if phone:
		phone.visible = pose == "phone"
	if carrying:
		goal.merge({"shoulder_left": Vector3(0.55, 0, 0.06), "shoulder_right": Vector3(0.55, 0, -0.06), "elbow_left": 1.0, "elbow_right": 1.0}, true)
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


func _person_goal() -> Dictionary:
	var breath := sin(_time * 1.6) * 0.012
	var glance := Vector3(0.05 * sin(_time * 0.31), 0.35 * sin(_time * 0.23) * sin(_time * 0.11), 0.04 * sin(_time * 0.17))
	if pose == "sit":
		return {"height": seat + 0.095, "pitch": 0.12, "trunk": Vector3(-0.02 + breath, 0, 0.03 * sin(_time * 0.13)), "head": glance + Vector3(-0.05, 0, 0),
			"hip_left": Vector3(1.36, 0.16, -0.07), "hip_right": Vector3(1.3, -0.2, 0.1), "knee_left": -1.32, "knee_right": -1.12,
			"shoulder_left": Vector3(0.42, 0, 0.02), "shoulder_right": Vector3(0.5, 0, 0.04), "elbow_left": Vector3(0.8, -0.35, 0), "elbow_right": Vector3(0.72, 0.4, 0)}
	if pose == "phone":  # weight on one leg, shoulders rounded, chin down
		return {"height": _stand_height - 0.012, "shift": 0.028, "pitch": Vector3(0, 0.05, 0.05), "trunk": Vector3(-0.1 + breath, -0.06, -0.07), "head": Vector3(-0.42, -0.14, 0.05),
			"hip_left": Vector3(0.12, 0.16, -0.05), "knee_left": -0.22, "hip_right": Vector3(0, 0, -0.04),
			"shoulder_right": Vector3(0.14, 0, -0.06), "elbow_right": Vector3(1.7, 0.5, 0), "shoulder_left": Vector3(-0.04, 0, 0), "elbow_left": 0.3}
	if pose == "reach":
		return {"height": _stand_height - 0.01, "trunk": Vector3(-0.09, -0.14, 0.02), "head": Vector3(-0.08, 0.08, 0), "knee_left": -0.12, "hip_left": 0.08,
			"shoulder_right": Vector3(1.3, 0, -0.1), "elbow_right": 0.3, "shoulder_left": Vector3(-0.06, 0, 0), "elbow_left": 0.35}
	if pose == "lie":
		return {"height": seat + 0.12, "pitch": PI / 2, "trunk": Vector3(breath, 0.06, 0.04), "head": Vector3(0.12, 0.5, 0.0), "elbow_left": Vector3(1.1, -0.7, 0), "shoulder_left": Vector3(0.25, 0, -0.12),
			"shoulder_right": Vector3(0.02, 0, 0.12), "elbow_right": 0.25, "hip_right": Vector3(0.1, -0.12, 0.1), "knee_right": -0.2, "hip_left": Vector3(0.0, 0, -0.06)}
	if pose == "busy":
		return {"height": _stand_height, "trunk": Vector3(-0.14 + breath, 0.05 * sin(_time * 0.9), 0), "head": Vector3(-0.34, 0.12 * sin(_time * 0.5), 0), "knee_right": -0.14, "hip_right": 0.1,
			"shoulder_left": Vector3(0.62 + 0.1 * sin(_time * 2.3), 0, 0.03), "shoulder_right": Vector3(0.68 + 0.14 * sin(_time * 3.1), 0, -0.03), "elbow_left": Vector3(0.95, -0.4, 0), "elbow_right": Vector3(0.9 + 0.1 * sin(_time * 3.1), 0.4, 0)}
	if walking <= 0.05:
		# Nobody stands on both legs equally. Which one it is changes every so often.
		var lean := smoothstep(-0.25, 0.25, sin(_time * 0.21)) * 2.0 - 1.0
		return {"height": _stand_height - 0.008, "shift": 0.022 * lean, "pitch": Vector3(0, 0.03 * lean, 0.035 * lean), "trunk": Vector3(breath - 0.055, -0.04 * lean, -0.06 * lean), "head": glance + Vector3(-0.08, 0, 0),
			"hip_left": Vector3(0.09 * maxf(lean, 0.0), 0.12 * maxf(lean, 0.0), -0.035 * lean), "hip_right": Vector3(0.09 * maxf(-lean, 0.0), -0.12 * maxf(-lean, 0.0), -0.035 * lean),
			"knee_left": -0.17 * maxf(lean, 0.0), "knee_right": -0.17 * maxf(-lean, 0.0),
			"shoulder_left": Vector3(0.03 + breath, 0, 0), "shoulder_right": Vector3(-0.02 + breath, 0, 0), "elbow_left": 0.28, "elbow_right": 0.22}
	var swing := sin(_stride)
	return {"height": _stand_height - 0.022 + absf(cos(_stride)) * 0.025, "pitch": Vector3(0, swing * 0.1, cos(_stride) * 0.03), "trunk": Vector3(-0.12, -swing * 0.17, -cos(_stride) * 0.04), "head": Vector3(-0.08, swing * 0.07, 0.04),
		"hip_left": swing * 0.48 + 0.04, "hip_right": -swing * 0.48 + 0.04,
		"knee_left": -0.12 - 0.8 * maxf(0.0, cos(_stride)), "knee_right": -0.12 - 0.8 * maxf(0.0, -cos(_stride)),
		"shoulder_left": -swing * 0.42, "shoulder_right": swing * 0.42, "elbow_left": 0.32 + maxf(0.0, -swing) * 0.25, "elbow_right": 0.32 + maxf(0.0, swing) * 0.25}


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
