extends Node3D
## The Birch Man: far too tall and far too thin, made of the same bark as the birches, so that he passes for one until
## you see the arms. Nobody ever sees him move. He is somewhere among the trees, looking into one of the cameras, and
## then he isn't. Notes turn up on the trunks.

const Person := preload("res://scripts/person.gd")
const Navigation := preload("res://scripts/navigation.gd")
const BARK := "res://assets/woods/bark_birch.webp"
const REACH := 1.45  # how much longer than a person's his arms are
const MOST := 8  # notes at a time, and then the oldest has blown away
const CLOSE := 7.5  # metres: nobody gets nearer to him than this
const WORDS: Array[String] = [
	"IT IS NOT THE TREES THAT MOVE", "YOU TOOK ME FOR A TREE", "COUNT THEM AGAIN", "I WAS HERE BEFORE THE PATH", "WHO IS BEHIND THE GLASS",
	"SEVEN EYES AND NOT ONE SEES ME", "I KNOW YOU ARE LOOKING", "THE PATH GOES ROUND SO DO YOU", "DO NOT LOOK AWAY",
	"HE KEEPS WHAT WALKS ALONE", "YOU SAW ME FIRST", "NO ONE LEFT THE TOWER", "STILL WATCHING?",
]
## Where paper on a trunk is in plain view of a camera: the camera, the place and which way it faces. Measured against
## the bark and leaves as they are drawn, which are fatter than what stops people walking.
const SPOTS: Array = [
	["trailhead", Vector3(-15.142, 0.635, 9.815), -0.504],
	["trailhead", Vector3(-9.148, 0.650, 12.921), -0.897],
	["footbridge", Vector3(5.648, 1.597, 19.980), -1.654],
	["footbridge", Vector3(5.579, 0.984, 5.973), -0.767],
	["creek", Vector3(10.524, 1.019, 3.463), 1.358],
	["creek", Vector3(9.096, 1.583, -0.209), 1.124],
	["north_trail", Vector3(-8.326, 2.679, -18.106), 1.707],
	["north_trail", Vector3(-15.993, 2.741, -18.642), 1.632],
	["old_oak", Vector3(-10.989, 2.323, -8.618), -1.518],
	["old_oak", Vector3(-8.293, 1.398, -5.038), -1.754],
	["scout_tower", Vector3(19.663, 2.810, -15.178), -0.944],
]

var home: Node3D
var notes: Array[Node3D] = []
var bark: StandardMaterial3D
var _body: Node3D
var _awake := false
var _until := 0.0
var _said: Array = []


func _ready() -> void:
	visible = false


func _build() -> void:
	_body = Person.new()
	add_child(_body)
	_body.build_person({"model": "man_1", "skin": Color.WHITE, "hair": Color.WHITE, "shirt": Color.WHITE, "trousers": Color.WHITE,
		"long_hair": false, "beard": false, "long_sleeves": true, "shoes": "leather"})
	_body.scale = Vector3(0.84, 1.3, 0.84)
	bark = _bark(Color("aaa79b"))
	for part: Node in _body._bones.get_children():
		if not part is MeshInstance3D:
			continue
		if String(part.name) in ["eyes", "brows", "hair"]:
			_body._bones.remove_child(part)
			part.free()
		else:
			part.material_override = bark
	_body.phone.free()
	_body.phone = null
	for bone: int in [_body.ELBOW, _body.WRIST]:
		for side in 2:
			var i: int = bone + _body.RIGHT * side
			_body._bones.set_bone_pose_position(i, _body._rest[i] * REACH)
	_body.set_process(false)  # not so much as a breath


func _bark(tint: Color) -> StandardMaterial3D:
	var picture := Image.new()
	picture.load_webp_from_buffer(FileAccess.get_file_as_bytes(BARK))
	picture.adjust_bcs(0.95, 1.5, 1.0)  # black knots that still show from across a clearing
	picture.generate_mipmaps()
	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(picture)
	material.albedo_color = tint
	material.roughness = 0.95
	material.uv1_triplanar = true  # wrapped round him like round a trunk, whatever he's shaped like
	material.uv1_scale = Vector3(1.6, 0.8, 1.6)
	return material


## A limb of a tree from one place to another, thinner at the far end.
func _limb(to: Node3D, from: Vector3, end: Vector3, thick: float, material: Material) -> void:
	var twig := MeshInstance3D.new()
	var shape := CylinderMesh.new()
	shape.bottom_radius = thick
	shape.top_radius = thick * 0.45
	shape.height = from.distance_to(end)
	shape.radial_segments = 6
	shape.rings = 0
	twig.mesh = shape
	twig.material_override = material
	var along := (end - from).normalized()
	var across := along.cross(Vector3.FORWARD if absf(along.z) < 0.9 else Vector3.RIGHT).normalized()
	twig.transform = Transform3D(Basis(across, along, across.cross(along)), (from + end) / 2)
	to.add_child(twig)


## A crooked branch that forks, and forks again, no two sides alike.
func _branch(to: Node3D, from: Vector3, way: Vector3, long: float, thick: float, forks: int, random: RandomNumberGenerator, material: Material) -> void:
	var kink := from + way.normalized() * long * 0.55 + Vector3(random.randf_range(-1, 1), random.randf_range(-0.4, 0.4), random.randf_range(-1, 1)) * long * 0.16
	var end := from + way.normalized() * long
	_limb(to, from, kink, thick, material)
	_limb(to, kink, end, thick * 0.7, material)
	if forks == 0:
		return
	var first := -1.0 if random.randf() < 0.5 else 1.0
	for fork: Array in [[end, first, 0.75], [kink if random.randf() < 0.5 else end, -first, 0.55]]:
		var next := way.normalized() + Vector3(fork[1] * random.randf_range(0.3, 1.1), random.randf_range(-0.35, 0.6), random.randf_range(-0.7, 0.7))
		_branch(to, fork[0], next, long * fork[2] * random.randf_range(0.75, 1.15), thick * 0.55, forks - 1, random, material)


## Bare branches out of the top of him, twigs where his fingers would be, and a split in the bark where a face would.
## Made once he is standing where he was built, at the origin and facing north.
func _grow() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 1009
	var wood := _bark(Color("55504a"))
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("120e0b")
	dark.roughness = 1.0
	var branches := Node3D.new()
	branches.name = "Branches"
	add_child(branches)
	var head: Vector3 = to_local(_body.where("head"))
	var crown := head + Vector3(0, 0.2, 0)
	for limb: Array in [[Vector3(-0.9, 0.8, 0.1), 0.46], [Vector3(0.45, 1.2, 0.0), 0.34], [Vector3(0.1, 1.0, 0.4), 0.2], [Vector3(-0.15, 1.0, -0.2), 0.26]]:
		_branch(branches, crown - Vector3(0, 0.06, 0), limb[0], limb[1], 0.042, 3, random, wood)
	for side: String in ["left", "right"]:
		var wrist: Vector3 = to_local(_body.where("wrist_" + side))
		var out := signf(wrist.x - head.x)
		for finger in 4:
			var spread := Vector3(out * (0.03 + finger * 0.035), -1.0, (finger - 1.5) * 0.09)
			_branch(branches, wrist + Vector3(0, -0.03, (finger - 1.5) * 0.02), spread, random.randf_range(0.2, 0.34), 0.015, 1, random, wood)
	# The split: a few dark slivers down the front of the head, not quite in line.
	var from := head + Vector3(0, 0.2, -0.118)
	for step: Array in [[Vector3(0.012, -0.07, -0.014), 0.007], [Vector3(-0.022, -0.075, -0.004), 0.016], [Vector3(0.014, -0.085, 0.012), 0.009]]:
		_limb(branches, from, from + step[0], step[1], dark)
		from += step[0]


## Somebody pressed the button: there he is, and there is something new on a tree.
func summon(to: Node3D) -> void:
	home = to
	if _body == null:
		_build()
		var stood := global_transform
		global_transform = Transform3D.IDENTITY
		_grow()
		global_transform = stood
	_awake = true
	_leave_note()
	_appear()


func _physics_process(delta: float) -> void:
	if not _awake:
		return
	_until -= delta
	if visible and _somebody_near(global_position):
		visible = false
		_until = minf(_until, randf_range(4, 10))
	if _until > 0.0:
		return
	if visible and randf() < 0.4:
		visible = false
		_until = randf_range(5, 25)
		return
	if randf() < 0.3:
		_leave_note()
	_appear()


func _somebody_near(at: Vector3) -> bool:
	return home.living().any(func(b: Node3D) -> bool: return Vector2(b.global_position.x - at.x, b.global_position.z - at.z).length() < CLOSE)


## The cameras are strapped to trees, so what they look past begins a little way out from them.
func _is_hidden(at: Vector3, post: Vector3) -> bool:
	return home.woods.is_hidden(at, post.move_toward(Vector3(at.x, post.y, at.z), 1.2))


## A place a camera has a view of, this far from it at least and at most.
func _in_view(id: String, nearest: float, furthest: float) -> Vector3:
	var post: Vector3 = home.CAMERAS[id][0]
	var to: Vector3 = home.CAMERAS[id][1] - post
	var way := Vector3(to.x, 0, to.z).normalized().rotated(Vector3.UP, randf_range(-0.4, 0.4))
	var at := Vector3(post.x, 0, post.z) + way * randf_range(nearest, furthest)
	at.y = home.ground(at)
	return at


func _appear() -> void:
	_until = randf_range(25, 60)
	var cameras: Array = home.CAMERAS.keys()
	for attempt in 120:
		var id: String = cameras.pick_random()
		var at := _in_view(id, 7.0, 19.0)
		var post: Vector3 = home.CAMERAS[id][0]
		if not home.navigation.is_free(home.navigation.cell_of(at), Navigation.PERSON) or _somebody_near(at):
			continue
		if _is_hidden(at + Vector3.UP * 2.0, post):
			continue
		global_position = at
		rotation.y = atan2(at.x - post.x, at.z - post.z)  # facing the camera
		visible = true
		return
	visible = false


## Pins a sheet of paper to a trunk that hasn't got one yet, on the side a camera looks at.
func _leave_note() -> void:
	var free := SPOTS.filter(func(spot: Array) -> bool: return not notes.any(func(n: Node3D) -> bool: return n.global_position.distance_to(spot[1]) < 1.2))
	if not free.is_empty():
		var spot: Array = free.pick_random()
		_pin(spot[1], spot[2])


func _pin(at: Vector3, turn: float) -> void:
	var note := Node3D.new()
	get_parent().add_child(note)  # not his own child: it stays when he goes
	note.global_position = at
	note.rotation = Vector3(0, turn, randf_range(-0.12, 0.12))
	var paper := MeshInstance3D.new()
	paper.mesh = QuadMesh.new()
	paper.mesh.size = Vector2(0.56, 0.72)
	var white := StandardMaterial3D.new()
	white.albedo_color = Color("c9c3b0")
	white.roughness = 1.0
	paper.material_override = white
	paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	note.add_child(paper)
	if _said.is_empty():
		_said = WORDS.duplicate()
		_said.shuffle()
	var words := Label3D.new()
	words.name = "Words"
	words.text = _said.pop_back()
	words.font_size = 68
	words.pixel_size = 0.0016
	words.width = 330.0
	words.autowrap_mode = TextServer.AUTOWRAP_WORD
	words.modulate = Color("14100e")
	words.outline_size = 3
	words.outline_modulate = Color("14100e")
	words.shaded = true
	words.double_sided = false
	words.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	words.position.z = 0.006
	note.add_child(words)
	notes.append(note)
	if notes.size() > MOST:
		notes.pop_front().queue_free()
