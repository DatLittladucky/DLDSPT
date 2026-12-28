extends "res://scripts/person.gd"
## The body of what walks in the woods at night. It has the bones of a person, only longer, and goes on all fours when
## it's in a hurry.

const LOOK := preload("res://shaders/creature.gdshader")
const FROM := "res://assets/people/creature.scn"
## Metres per second from which it uses its hands.
const RUNS := 2.6


func build() -> void:
	var bones: Skeleton3D = load(FROM).instantiate()
	for part: MeshInstance3D in bones.get_children():
		var look := ShaderMaterial.new()
		look.shader = LOOK
		look.set_shader_parameter("bumps", People.picture("weave"))
		if part.name != &"skin":
			look.set_shader_parameter(part.name, true)
		part.material_override = look
	_stoop = 0.86
	_take(bones)


## Drawn up to its full height, but bent over, with its head to one side.
func _stand() -> void:
	_plant(0.4 * sin(_time * 0.13), 0.13, 0.10)
	_bend(-0.52 + _breath() * 2.0, 0.08 * sin(_time * 0.21), 0.05)
	_look(0.42, 0.25 * sin(_time * 0.17), 0.34 * smoothstep(-0.3, 0.3, sin(_time * 0.29)))
	for side in 2:
		var out := side * 2.0 - 1.0
		_turn(SHOULDER + RIGHT * side, 0.62 + 0.05 * sin(_time * 0.7 + side), 0.0, out * 0.10)
		_turn(ELBOW + RIGHT * side, 0.42 + 0.06 * sin(_time * 0.9 + side * 2.0))
		_turn(WRIST + RIGHT * side, 0.3, out * -0.5)


func _walk(delta: float) -> void:
	if walking > RUNS:
		_run(delta)
		return
	super(delta)
	_bend(-0.85, 0.12 * sin(_stride * TAU), 0.05 * cos(_stride * TAU))
	_look(0.78, -0.1 * sin(_stride * TAU), 0.12)
	for side in 2:
		var out := side * 2.0 - 1.0
		var swing := cos((_stride + side * 0.5) * TAU)
		_turn(SHOULDER + RIGHT * side, 0.95 - swing * 0.22, 0.0, out * 0.10)
		_turn(ELBOW + RIGHT * side, 0.35 - swing * 0.12)
		_turn(WRIST + RIGHT * side, 0.25, out * -0.5)


## Where a hand or a foot is in a gallop, forwards and upwards: on the ground for the first third, then through the air.
func _bound(part: float, reach: float, high: float) -> Vector2:
	if part < 0.34:
		return Vector2(lerpf(reach, -reach, part / 0.34), 0.0)
	var through := (part - 0.34) / 0.66
	return Vector2(lerpf(-reach, reach, smoothstep(0.0, 1.0, through)), sin(through * PI) * high)


## On all fours, both hands and then both feet.
func _run(delta: float) -> void:
	var stride := 2.9
	_stride = fposmod(_stride + delta * walking / stride, 1.0)
	var gather := sin(_stride * TAU)
	_goal_hips = Vector3(0.0, 0.84 + 0.07 * sin(_stride * TAU + 0.9), 0.30)
	_turn(HIPS, -1.18 - 0.14 * gather)
	_bend(-0.18 * gather - 0.05)
	_look(1.05 + 0.14 * gather, 0.0, 0.0)
	for side in 2:
		var out := side * 2.0 - 1.0
		var foot := _bound(fposmod(_stride + 0.08 * side, 1.0), 0.48, 0.30)
		var hand := _bound(fposmod(_stride + 0.52 + 0.09 * side, 1.0), 0.48, 0.26)
		var ankle := Vector3(out * 0.17, _sole + 0.05 + foot.y, 0.22 - foot.x)
		var wrist := Vector3(out * 0.20, 0.13 + hand.y, -0.72 - hand.x)
		ankle.y += _rise(ankle)
		wrist.y += _rise(wrist)
		_step(side, ankle, Basis(Vector3.RIGHT, -0.5))
		_hold(side, wrist, Basis(Vector3.RIGHT, 1.1), Vector3.FORWARD + Vector3(out * 0.3, 0, 0))


## Reared up, with its claws out.
func _reach() -> void:
	_plant(0.0, 0.16, 0.06)
	_bend(0.1)
	_look(-0.25)
	for side in 2:
		var out := side * 2.0 - 1.0
		_turn(SHOULDER + RIGHT * side, 2.35, 0.0, out * 0.45)
		_turn(ELBOW + RIGHT * side, 0.55)
		_turn(WRIST + RIGHT * side, 0.7)
