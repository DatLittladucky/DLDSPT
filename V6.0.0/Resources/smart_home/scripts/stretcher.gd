extends Node3D
## What a crew carries somebody out on. While two people have hold of its handles it goes where their hands go, and
## otherwise it lies on the ground. Whoever is on it has their head at +Z.

const Shapes := preload("res://scripts/shapes.gd")
const LONG := 1.95
## How far from its middle the two who carry it walk.
const REACH := 1.25

## Who has hold of the handles at -Z and at +Z, or nobody.
var bearers: Array = []
var _place := Transform3D.IDENTITY  # where it lies
var _hands := Transform3D.IDENTITY  # where they have it
var _held := 0.0
var _blanket: MeshInstance3D


func _init() -> void:
	name = "Stretcher"
	for side: float in [-0.27, 0.27]:
		var pole := Shapes.tube(self, 0.016, 2.0 * REACH + 0.24, Vector3(side, 0.07, 0), Color("b9bcc0"), 0.016)
		pole.rotation.x = PI / 2
	Shapes.cushion(self, Vector3(0.52, 0.05, LONG), Vector3(0, 0.07, 0), Color("c2571f"), 0.6)
	for end: float in [-0.7, 0.7]:
		Shapes.tube(self, 0.013, 0.54, Vector3(0, 0.03, end), Color("8d9196"), 0.013).rotation.z = PI / 2
	_blanket = Shapes.cushion(self, Vector3(0.58, 0.27, LONG * 0.7), Vector3(0, 0.21, -0.27), Color("5d6a72"), 0.12)
	_blanket.visible = false


## They walk in with it.
func in_hands(crew: Array) -> void:
	bearers = crew.duplicate()
	_held = 1.0
	_follow_hands()
	global_transform = _hands


func put_down(place: Transform3D) -> void:
	_place = place
	bearers = []
	while _held > 0.0:
		await get_tree().process_frame


func pick_up(feet_end: Node3D, head_end: Node3D) -> void:
	bearers = [feet_end, head_end]
	while _held < 1.0:
		await get_tree().process_frame


## Somebody is moved onto it and covered up.
func take(patient: Node3D) -> void:
	for mark in patient.find_children("Scratches", "", false, false):
		mark.reparent(get_parent())
	patient.reparent(self)
	if patient._body.fall == 1:
		patient._body.roll_over()
	patient.pose = "lie"
	var from := patient.transform
	var tilt: Transform3D = patient._body.transform
	var part := 0.0
	while part < 1.0:
		part = minf(1.0, part + (await patient.tick) / 1.8)
		var so_far := smoothstep(0.0, 1.0, part)
		patient.transform = from.interpolate_with(Transform3D(Basis.IDENTITY, Vector3(0, 0.09, 0.05)), so_far)
		patient.position.y += 0.16 * sin(part * PI)
		patient._body.transform = tilt.interpolate_with(Transform3D.IDENTITY, so_far)
	_blanket.visible = true


## Feet go where the way goes, but whoever has hold of the handles faces along them, or their hands would come off.
func _face_along(delta: float) -> void:
	var line: Vector3 = bearers[1].global_position - bearers[0].global_position
	var along := atan2(-line.x, -line.z)
	for bearer: Node3D in bearers:
		var faces: float = bearer._body.global_rotation.y
		var goal := along if absf(angle_difference(faces, along)) < PI / 2 else along + PI  # forwards or backwards
		bearer._body.rotation.y = lerp_angle(bearer._body.rotation.y, angle_difference(bearer.rotation.y, goal), 1.0 - exp(-12.0 * delta))


func _follow_hands() -> void:
	var ends := bearers.map(func(b: Node3D) -> Vector3: return (b._body.where("wrist_left") + b._body.where("wrist_right")) / 2 + Vector3.DOWN * 0.13)
	if ends[0].distance_to(ends[1]) > 0.5:
		_hands = Transform3D(Basis.looking_at(ends[0] - ends[1]), (ends[0] + ends[1]) / 2)


func _process(delta: float) -> void:
	var held := bearers.size() == 2 and bearers.all(func(b: Variant) -> bool: return is_instance_valid(b))
	if held:
		_face_along(delta)
		_follow_hands()
	_held = move_toward(_held, 1.0 if held else 0.0, delta / 0.9)
	global_transform = _place.interpolate_with(_hands, smoothstep(0.0, 1.0, _held))
