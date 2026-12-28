@tool
extends Node3D
## A person: who they look like, and how they stand, sit and walk. They face -Z.

const People := preload("res://scripts/people.gd")
const Shapes := preload("res://scripts/shapes.gd")

## The bones, in the order they have in every model. The right side's are the left side's plus RIGHT.
enum {HIPS, TRUNK, CHEST, NECK, HEAD, COLLAR, SHOULDER, ELBOW, WRIST, HIP, KNEE, ANKLE, TOES}
const RIGHT := 8
const BONES := 21
## How far in front of the ankle the ball of the foot is, and how far behind it the heel.
const BALL := 0.148
const HEEL := 0.045
## How much a foot is tilted through one step, toes up being more: on the ground, then in the air.
const ON_THE_GROUND := [0.34, 0.06, 0.0, 0.0, 0.0, -0.02, -0.14, -0.46, -1.02]
const IN_THE_AIR := [-1.02, -1.04, -0.8, -0.48, -0.2, 0.02, 0.18, 0.3, 0.34]

## stand, sit, lie, busy, kneel, phone, reach or fallen.
var pose := "stand"
## How high the thing they sit or lie on is.
var seat := 0.0
## Metres per second, for their stride.
var walking := 0.0
## Holding something in both arms.
var carrying := false
## Gives how high the ground is at a point in the world. It is level if nobody says.
var ground := Callable()
## The phone in their right hand, out only while they look at it.
var phone: MeshInstance3D

var _bones: Skeleton3D
var _joints := {}
var _rest: Array[Vector3] = []  # where each joint is from the one before it
var _straight: Array[Basis] = []  # which way each thigh and shin point when standing
var _leg := 0.9
var _sole := 0.09
var _time := randf() * 100.0
var _stride := randf()  # how far through two steps they are, from 0 to 1

# What they are doing now, what they were doing before, and how far they are from one to the other.
var _hips := Vector3.ZERO
var _now: Array[Quaternion] = []
var _goal_hips := Vector3.ZERO
var _goal: Array[Quaternion] = []
var _from_hips := Vector3.ZERO
var _from: Array[Quaternion] = []
var _doing := ""
var _part := 1.0
var _takes := 0.4


## See People.dressed for what a look can have.
func build_person(look: Dictionary) -> void:
	_bones = People.dressed(look)
	add_child(_bones)
	for i in BONES:
		_rest.append(_bones.get_bone_rest(i).origin)
		_now.append(Quaternion.IDENTITY)
		_goal.append(Quaternion.IDENTITY)
	_hips = _rest[HIPS]
	_leg = _rest[KNEE].length() + _rest[ANKLE].length()
	_sole = (_bones.get_bone_global_rest(ANKLE)).origin.y
	for bone: int in [KNEE, ANKLE]:
		_straight.append(_facing(_rest[bone], Vector3.FORWARD).transposed())
	for called: Array in [["head", HEAD], ["trunk", CHEST], ["hand", WRIST + RIGHT]]:
		var on := BoneAttachment3D.new()
		on.bone_idx = called[1]
		_bones.add_child(on)
		on.bone_name = _bones.get_bone_name(called[1])
		_joints[called[0]] = on
	phone = Shapes.box(_joints.hand, Vector3(0.011, 0.15, 0.072), Vector3(-0.028, -0.115, -0.012), Color("15171c"), 0.004)
	var screen := Shapes.box(phone, Vector3(0.002, 0.136, 0.064), Vector3(-0.0058, 0, 0), Color("9fb6d8"), 0.0)
	screen.material_override = Shapes.paint(Color("9fb6d8"), 0.35)
	phone.visible = false
	_think(0.0)
	_part = 1.0


## Where a joint is in the world. They are called what the bones are called.
func where(joint: String) -> Vector3:
	return _bones.global_transform * _bones.get_bone_global_pose(_bones.find_bone(joint)).origin


func wears(part: String) -> bool:
	return _bones.has_node(part)


func _process(delta: float) -> void:
	if _bones:
		_think(delta)


func _think(delta: float) -> void:
	_time += delta
	var doing := "%s %s %s" % [pose, walking > 0.05, carrying]
	if doing != _doing:
		_takes = 0.8 if pose in ["sit", "lie", "kneel"] or _doing.begins_with("sit") or _doing.begins_with("lie") or _doing.begins_with("kneel") else (0.3 if walking > 0.05 else 0.45)
		_doing = doing
		_part = 0.0
		_from_hips = _hips
		_from.assign(_now)
	_part = minf(1.0, _part + delta / _takes)
	for i in BONES:
		_goal[i] = Quaternion.IDENTITY
	if walking > 0.05 and pose == "stand":
		_walk(delta)
	else:
		call("_" + pose)
	if carrying:
		for side in 2:
			_turn(SHOULDER + RIGHT * side, 0.62, 0.0, 0.0)
			_turn(ELBOW + RIGHT * side, 0.95, 0.12 - 0.24 * side)
	phone.visible = pose == "phone"
	var part := smoothstep(0.0, 1.0, _part)
	_hips = _from_hips.lerp(_goal_hips, part)
	_bones.set_bone_pose_position(HIPS, _hips)
	for i in BONES:
		_now[i] = _from[i].slerp(_goal[i], part) if part < 1.0 else _goal[i]
		_bones.set_bone_pose_rotation(i, _now[i])


## How far a joint is turned from hanging loose. Around x is forwards for limbs and backwards for everything above the hips.
func _turn(bone: int, x: float, y := 0.0, z := 0.0) -> void:
	_goal[bone] = Quaternion.from_euler(Vector3(x, y, z))


## Bends the back: a turn that is shared by all of it.
func _bend(x: float, y := 0.0, z := 0.0) -> void:
	_turn(TRUNK, x * 0.5, y * 0.4, z * 0.5)
	_turn(CHEST, x * 0.5, y * 0.6, z * 0.5)


func _look(x: float, y := 0.0, z := 0.0) -> void:
	_turn(NECK, x * 0.4, y * 0.4, z * 0.4)
	_turn(HEAD, x * 0.6, y * 0.6, z * 0.6)


static func _facing(along: Vector3, front: Vector3) -> Basis:
	var y := along.normalized()
	var z := (front - y * front.dot(y)).normalized()
	return Basis(y.cross(z), y, z)


## Bends a leg so that its ankle is somewhere, turned with the foot. The hips must be set first.
func _step(side: int, ankle: Vector3, foot: Basis) -> void:
	var hip := HIP + RIGHT * side
	var body := Basis(_goal[HIPS])
	var to := ankle - _goal_hips - body * _rest[hip]
	var thigh := _rest[hip + 1].length()
	var shin := _rest[hip + 2].length()
	var far := clampf(to.length(), absf(thigh - shin) + 0.05, (thigh + shin) * 0.9995)
	var way := to.normalized()
	var front := body * Vector3.FORWARD + foot * Vector3.FORWARD * 0.6
	front = (front - way * front.dot(way)).normalized()
	var along := (thigh * thigh - shin * shin + far * far) / (2.0 * far)
	var knee := way * along + front * sqrt(maxf(0.0, thigh * thigh - along * along))
	var upper := _facing(knee, front) * _straight[0]
	var lower := _facing(way * far - knee, front) * _straight[1]
	_goal[hip] = (body.transposed() * upper).get_rotation_quaternion()
	_goal[hip + 1] = (upper.transposed() * lower).get_rotation_quaternion()
	_goal[hip + 2] = (lower.transposed() * foot).get_rotation_quaternion()


## How much higher or lower the ground is at a point near them, seen from where they are.
func _rise(at: Vector3) -> float:
	if not ground.is_valid():
		return 0.0
	var there := global_transform * Vector3(at.x, 0, at.z)
	return clampf(ground.call(there) - global_position.y, -0.35, 0.35)


# ---------- standing about ----------
func _breath() -> float:
	return sin(_time * 1.6) * 0.012


func _glance() -> Vector3:
	return Vector3(0.05 * sin(_time * 0.31), 0.35 * sin(_time * 0.23) * sin(_time * 0.11), 0.04 * sin(_time * 0.17))


## Nobody stands on both legs equally. Which one it is changes every so often: 1 is right, -1 is left.
func _plant(lean: float, wide := 0.1, drop := 0.0) -> void:
	var feet: Array[Vector3] = []
	for side in 2:
		var out := side * 2.0 - 1.0
		var loose := maxf(0.0, -lean * out)
		feet.append(Vector3(out * (wide + 0.02 * loose), _sole, -0.045 * loose + 0.01))
		feet[side].y += _rise(feet[side])
	_goal_hips = Vector3(0.034 * lean, _leg * 0.994 + _sole - 0.004 - drop + minf(feet[0].y, feet[1].y) - _sole, 0.012)
	_turn(HIPS, 0.0, 0.04 * lean, 0.05 * lean)
	for side in 2:
		var out := side * 2.0 - 1.0
		_step(side, feet[side], Basis(Vector3.UP, -out * (0.05 + 0.13 * maxf(0.0, -lean * out))))


func _stand() -> void:
	var lean := smoothstep(-0.25, 0.25, sin(_time * 0.21)) * 2.0 - 1.0
	_plant(lean)
	_bend(_breath() - 0.05, -0.05 * lean, -0.075 * lean)
	var glance := _glance()
	_look(glance.x - 0.07, glance.y, glance.z + 0.02 * lean)
	for side in 2:
		var out := side * 2.0 - 1.0
		_turn(SHOULDER + RIGHT * side, 0.03 * out + _breath() + 0.05, 0.0, out * 0.02)
		_turn(ELBOW + RIGHT * side, 0.1 + 0.06 * sin(_time * 0.19 + side * 2.0))


## Weight on one leg, shoulders rounded, chin down, the phone held in front of the chest.
func _phone() -> void:
	_plant(1.0)
	_bend(_breath() - 0.13, -0.08, -0.08)
	_look(-0.5 + 0.03 * sin(_time * 0.4), -0.1, 0.04)
	_turn(SHOULDER + RIGHT, 0.34, 0.35, 0.02)
	_turn(ELBOW + RIGHT, 1.62, 0.1)
	_turn(WRIST + RIGHT, 0.12, -1.15)
	_turn(SHOULDER, -0.05)
	_turn(ELBOW, 0.3)


func _reach() -> void:
	_plant(-0.6)
	_bend(-0.09, 0.18, 0.02)
	_look(-0.1, -0.1)
	_turn(SHOULDER + RIGHT, 1.25, 0.15)
	_turn(ELBOW + RIGHT, 0.4)
	_turn(WRIST + RIGHT, -0.15)
	_turn(SHOULDER, -0.06)
	_turn(ELBOW, 0.35)


## Both hands at something as high as a kitchen counter.
func _busy() -> void:
	_plant(0.5 * sin(_time * 0.17), 0.12, 0.004)
	_bend(-0.2 + _breath(), 0.06 * sin(_time * 0.9))
	_look(-0.42, 0.12 * sin(_time * 0.5))
	_turn(SHOULDER, 0.62 + 0.1 * sin(_time * 2.3), -0.22)
	_turn(SHOULDER + RIGHT, 0.68 + 0.14 * sin(_time * 3.1), 0.22)
	_turn(ELBOW, 0.95, -0.35)
	_turn(ELBOW + RIGHT, 0.92 + 0.12 * sin(_time * 3.1), 0.35)


## On one knee beside something on the ground.
func _kneel() -> void:
	_goal_hips = Vector3(0.0, 0.5, 0.08)
	_turn(HIPS, -0.12)
	_step(0, Vector3(-0.13, _sole + _rise(Vector3(-0.13, 0, -0.36)), -0.36), Basis(Vector3.UP, 0.15))
	_step(1, Vector3(0.1, 0.15 + _rise(Vector3(0.1, 0, 0.5)), 0.47), Basis(Vector3.RIGHT, -1.05))
	_turn(TOES + RIGHT, 0.8)
	_bend(-0.52 + _breath(), 0.08 * sin(_time * 0.7))
	_look(-0.35, 0.15 * sin(_time * 0.5))
	_turn(SHOULDER, 0.95 + 0.08 * sin(_time * 2.1), -0.15)
	_turn(SHOULDER + RIGHT, 1.0 + 0.1 * sin(_time * 2.7), 0.15)
	_turn(ELBOW, 0.35, -0.2)
	_turn(ELBOW + RIGHT, 0.4 + 0.1 * sin(_time * 2.7), 0.2)


func _sit() -> void:
	_goal_hips = Vector3(0.0, seat + 0.1, 0.05)
	_turn(HIPS, 0.2)
	_step(0, Vector3(-0.13, _sole, -0.39), Basis(Vector3.UP, 0.18))
	_step(1, Vector3(0.12, _sole, -0.33), Basis(Vector3.UP, -0.1))
	_bend(-0.12 + _breath(), 0.0, 0.03 * sin(_time * 0.13))
	var glance := _glance()
	_look(glance.x - 0.12, glance.y, glance.z)
	_turn(SHOULDER, 0.32, -0.12, 0.0)
	_turn(SHOULDER + RIGHT, 0.26, 0.16, 0.0)
	_turn(ELBOW, 0.66, -0.2)
	_turn(ELBOW + RIGHT, 0.72, 0.28)


func _lie() -> void:
	_goal_hips = Vector3(0.0, seat + 0.13, 0.0)
	_turn(HIPS, PI / 2, 0.0, 0.0)
	_bend(_breath(), 0.05, 0.03)
	_look(-0.12, 0.3)
	_turn(SHOULDER, 0.16, -1.15, -0.1)
	_turn(ELBOW, 1.3)
	_turn(SHOULDER + RIGHT, 0.0, 0.0, 0.14)
	_turn(ELBOW + RIGHT, 0.12)
	_turn(HIP, 0.0, 0.1, -0.03)
	_turn(HIP + RIGHT, 0.16, -0.25, 0.06)
	_turn(KNEE + RIGHT, -0.3)
	for side in 2:
		_turn(ANKLE + RIGHT * side, -0.4)


# ---------- walking ----------
func _along(curve: Array, part: float) -> float:
	var at := part * (curve.size() - 1)
	var i := mini(int(at), curve.size() - 2)
	return cubic_interpolate(curve[i], curve[i + 1], curve[maxi(i - 1, 0)], curve[mini(i + 2, curve.size() - 1)], at - i)


## Where an ankle is while its foot is tilted, for a foot that would stand flat with its ankle at `flat`:
## toes up it rests on its heel, heel up it rests on its ball.
func _tilted(flat: float, tilt: float) -> Vector2:
	var forward := Vector2(cos(tilt), sin(tilt))
	var up := Vector2(-sin(tilt), cos(tilt))
	if tilt > 0.0:
		return Vector2(flat - HEEL, 0.0) + forward * HEEL + up * _sole
	var ball := _sole + _rest[TOES].y
	return Vector2(flat + BALL, ball) - forward * BALL + up * (_sole - ball)


func _walk(delta: float) -> void:
	var size := _leg / 0.9
	var running := smoothstep(1.7, 2.3, walking)
	var stride := 1.48 * size * pow(walking / 1.35, 0.45)  # two steps
	_stride = fposmod(_stride + delta * walking / stride, 1.0)
	var down := lerpf(0.62, 0.4, running)  # the part of a stride that a foot is on the ground for
	var strike := (stride * down - BALL + HEEL) / 2.0 - 0.06 * running  # how far in front it comes down
	var turn := (_stride - down / 2.0) * TAU
	var feet: Array[Vector3] = []
	var tilts: Array[float] = []
	for side in 2:
		var part := fposmod(_stride + side * 0.5, 1.0)
		var at: Vector2
		var tilt: float
		if part < down:
			tilt = _along(ON_THE_GROUND, part / down) * lerpf(1.0, 0.8, running)
			at = _tilted(strike - stride * part, tilt)
		else:
			var swing := (part - down) / (1.0 - down)
			tilt = _along(IN_THE_AIR, swing) * lerpf(1.0, 0.8, running)
			var leaves := _tilted(strike - stride * down, ON_THE_GROUND[-1] * lerpf(1.0, 0.8, running))
			var lands := _tilted(strike, ON_THE_GROUND[0] * lerpf(1.0, 0.8, running))
			var s2 := swing * swing
			var s3 := s2 * swing
			var back := -stride * (1.0 - down) * 0.55  # it's already going back again when it lands
			at.x = leaves.x * (2 * s3 - 3 * s2 + 1) + lands.x * (3 * s2 - 2 * s3) + back * (s3 - s2) + stride * (1.0 - down) * 0.12 * (s3 - 2 * s2 + swing)
			at.y = lerpf(leaves.y, lands.y, smoothstep(0.0, 1.0, swing)) + sin(swing * PI) * lerpf(0.034, 0.13, running)
		var out := side * 2.0 - 1.0
		var foot := Vector3(out * lerpf(0.062, 0.045, running), at.y, -at.x)
		foot.y += _rise(foot)
		feet.append(foot)
		tilts.append(tilt)
	var fast := clampf(walking / 1.35, 0.3, 1.5)
	var bob := lerpf(0.016 * fast, -0.032, running)
	var level := _leg * lerpf(0.985, 0.935, running) + _sole - absf(bob) * lerpf(1.0, 0.0, running)
	if ground.is_valid():
		level += minf(_rise(Vector3(0, 0, -strike)), _rise(Vector3(0, 0, strike))) * 0.8
	_goal_hips = Vector3(-0.021 * cos(turn), level + bob * cos(turn * 2.0), 0.0)
	var twist := -0.1 * fast * cos(_stride * TAU)
	_turn(HIPS, -0.03 - 0.1 * running, twist, -0.06 * cos(turn))
	for side in 2:
		_step(side, feet[side], Basis(Vector3.UP, (0.5 - side) * 0.16) * Basis(Vector3.RIGHT, tilts[side]))
		_turn(TOES + RIGHT * side, clampf(-tilts[side], 0.0, 0.75) if fposmod(_stride + side * 0.5, 1.0) < down else clampf(-tilts[side], 0.0, 0.75) * 0.35)
	_bend(-0.045 - 0.14 * running, -twist * 2.2, 0.06 * cos(turn))
	_look(-0.03 + 0.1 * running + 0.02 * cos(turn * 2.0), twist * 1.2 + 0.12 * sin(_time * 0.37), 0.0)
	for side in 2:
		var swing := cos((_stride + side * 0.5) * TAU + 0.25)  # the arm goes with the other leg
		_turn(SHOULDER + RIGHT * side, lerpf(0.02 - swing * 0.32 * fast, 0.05 - swing * 0.6, running), 0.0, (side * 2.0 - 1.0) * 0.03)
		_turn(ELBOW + RIGHT * side, lerpf(0.04 + 0.12 * fast - swing * 0.16 * fast, 1.2 - swing * 0.2, running), (side - 0.5) * 0.3)
