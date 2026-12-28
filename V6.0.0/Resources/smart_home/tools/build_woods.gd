extends SceneTree
## Turns what woods.py wrote into a scene the game loads as it is, without importing anything. It needs a screen,
## because without one Godot forgets where each tree was put:
##   godot --path . -s res://tools/build_woods.gd -- <what woods_scans.py wrote> <what woods.py wrote>

const Meshes := preload("res://tools/meshes.gd")
const TO := "res://assets/woods/woods.scn"
## Trees are drawn in full up to NEAR, with fewer sides and twigs up to MIDDLE, and as pictures from there on.
const NEAR := 15.0
const MIDDLE := 40.0
## From how far away other things can be seen, and in squares of what size they come.
const REACH := {"leaves": [9.5, 6.0], "grass": [20.0, 6.0], "branch": [24.0, 12.0], "bracken": [36.0, 12.0], "fern": [26.0, 12.0], "stone": [40.0, 12.0],
	"sapling": [40.0, 12.0], "holly": [70.0, 12.0], "hazel": [50.0, 12.0], "rock": [80.0, 24.0], "stump": [70.0, 24.0], "log": [80.0, 24.0], "hearth": [80.0, 24.0]}
## Pictures of trees, in rows of so many.
const ROW := 5

var _pack: RefCounted
var _scans: RefCounted
var _root := Node3D.new()
var _dice := RandomNumberGenerator.new()
var _single := {}


func _initialize() -> void:
	var from := OS.get_cmdline_user_args()
	_scans = Meshes.new(from[0])
	_pack = Meshes.new(from[1])
	_dice.seed = 5
	_root.name = "Woods"
	DirAccess.make_dir_recursive_absolute(TO.get_base_dir())
	var about: Dictionary = _pack.about
	for square: String in about.squares:
		_stand(square, _pack.mesh(square, true, false), Transform3D.IDENTITY).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stand("creek", _pack.mesh("creek", false, false), Transform3D.IDENTITY).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for thing: String in about.built:
		var spot: Array = about.built[thing]
		_stand(thing, _pack.mesh(thing), Transform3D(Basis(Vector3.UP, spot[3]), Vector3(spot[0], spot[1], spot[2])))
	for model: String in about.things:
		_plant(model)
	_plant_pictures()
	var cover: Dictionary = about.cover
	_root.set_meta("cover", Image.create_from_data(cover.wide, cover.wide, false, Image.FORMAT_RGBA8, _pack.bytes(cover.bytes)))
	_root.set_meta("reach", cover.reach)
	_root.set_meta("heights", _pack.floats(about.land.heights))
	for key: String in ["trail", "access", "creek"]:
		_root.set_meta(key, about[key].map(func(p: Array) -> Vector4: return Vector4(p[0], p[1], p[2] if p.size() > 2 else 0.0, p[3] if p.size() > 3 else 0.0)))
	_root.set_meta("trunks", about.trunks.map(func(p: Array) -> Vector3: return Vector3(p[0], p[1], p[2])))
	_root.set_meta("bridge", about.bridge)
	_root.set_meta("ford", Vector2(about.ford[0], about.ford[1]))
	var land := {"step": about.land.step, "from": about.land.from, "wide": int(about.land.wide)}
	_root.set_meta("land", land)
	var scene := PackedScene.new()
	scene.pack(_root)
	var problem := ResourceSaver.save(scene, TO, ResourceSaver.FLAG_COMPRESS)
	print(error_string(problem), " ", FileAccess.get_file_as_bytes(TO).size() / 1024, " KB, ", _root.get_child_count(), " nodes")
	_root.free()
	quit()


func _stand(called: String, mesh: Mesh, at: Transform3D) -> MeshInstance3D:
	var looks: Array = _pack.about.materials[called]
	for i in looks.size():
		mesh.surface_set_name(i, looks[i])
	var thing := MeshInstance3D.new()
	thing.name = called
	thing.mesh = mesh
	thing.transform = at
	_root.add_child(thing)
	thing.owner = _root
	return thing


func _frames(model: String) -> Array[Transform3D]:
	var all: Array[Transform3D] = []
	var n: PackedFloat32Array = _pack.floats(_pack.about.things[model].frames)
	for i in range(0, n.size(), 12):
		all.append(Transform3D(Vector3(n[i], n[i + 4], n[i + 8]), Vector3(n[i + 1], n[i + 5], n[i + 9]), Vector3(n[i + 2], n[i + 6], n[i + 10]), Vector3(n[i + 3], n[i + 7], n[i + 11])))
	return all


## The parts of a model, one mesh for each kind of surface.
func _parts(model: String) -> Array:
	if _single.has(model):
		return _single[model]
	var from := _pack if _pack.about.meshes.has(model) else _scans
	var looks: Array = _pack.about.materials[model] if from == _pack else [_scans.about.pictures[model]]
	var parts := []
	var whole: Array = from.about.meshes[model]
	for i in looks.size():
		from.about.meshes["part"] = [whole[i]]
		var bumpy: bool = looks[i] in ["bark_oak", "bark_beech", "bark_rough", "rock", "stone", "stump_1", "stump_2", "log_1", "log_2", "hearth"]
		var mesh: ArrayMesh = from.mesh("part", false, bumpy)
		mesh.surface_set_name(0, looks[i])
		parts.append(mesh)
	_single[model] = parts
	return parts


func _is_tree(model: String) -> bool:
	return _pack.about.trees.has(model)


func _plant(model: String) -> void:
	var kind := model.get_slice("_", 0)
	var inner: float = _pack.about.inner
	var wide: float = _pack.about.chunk if _is_tree(model) else REACH[kind][1]
	var squares := {}
	for frame in _frames(model):
		if maxf(absf(frame.origin.x), absf(frame.origin.z)) > inner:
			continue  # only ever seen as a picture
		var square := Vector2i((Vector2(frame.origin.x, frame.origin.z) / wide).floor())
		squares.get_or_add(square, []).append(frame)
	for square: Vector2i in squares:
		if _is_tree(model):
			_many(_parts(model), squares[square], 0.0, NEAR, model)
			_many(_parts(model + "_mid"), squares[square], NEAR, MIDDLE, model)
		else:
			_many(_parts(model), squares[square], 0.0, REACH[kind][0], model)


func _many(parts: Array, frames: Array, from: float, to: float, model: String) -> void:
	var tints := frames.map(func(_f: Transform3D) -> Color: return Color(_dice.randf_range(0.72, 1.0), 1, 1))
	for mesh: Mesh in parts:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_colors = true
		many.mesh = mesh
		many.instance_count = frames.size()
		for i in frames.size():
			many.set_instance_transform(i, frames[i])
			many.set_instance_color(i, tints[i])
		_place(many, from, to, model, mesh.surface_get_name(0))


func _place(many: MultiMesh, from: float, to: float, model: String, look: String) -> void:
	var drawn := MultiMeshInstance3D.new()
	drawn.name = "%s %s %d" % [model, look, _root.get_child_count()]
	drawn.multimesh = many
	drawn.visibility_range_begin = from
	drawn.visibility_range_end = to
	if look in ["twigs", "twigs_birch", "leaves", "grass", "branch", "copper", "fern", "bracken", "far"]:
		drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(drawn)
	drawn.owner = _root


## Trees from far away: flat pictures that turn towards whoever looks. See photograph_trees.gd.
func _plant_pictures() -> void:
	var trees: Dictionary = _pack.about.trees
	var card := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(0.5, 1, 0), Vector3(-0.5, 1, 0)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	card.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	card.surface_set_name(0, "far")
	# They turn, so they take up more room than the card does.
	card.custom_aabb = AABB(Vector3(-0.5, 0, -0.5), Vector3.ONE)
	var inner: float = _pack.about.inner
	var squares := {}
	for model: String in trees:
		var cell: int = trees.keys().find(model)
		for frame in _frames(model):
			var outside := maxf(absf(frame.origin.x), absf(frame.origin.z)) > inner
			var wide: float = 36.0 if outside else _pack.about.chunk
			var square := Vector3i(int(outside), floori(frame.origin.x / wide), floori(frame.origin.z / wide))
			var size := frame.basis.get_scale().y
			squares.get_or_add(square, []).append([Transform3D(Basis.from_scale(Vector3(trees[model][0] * size, trees[model][1] * size, trees[model][0] * size)), frame.origin), cell])
	for square: Vector3i in squares:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_custom_data = true
		many.mesh = card
		many.instance_count = squares[square].size()
		for i in many.instance_count:
			var cell: int = squares[square][i][1]
			many.set_instance_transform(i, squares[square][i][0])
			many.set_instance_custom_data(i, Color(cell % ROW, floorf(cell / float(ROW)), signf(_dice.randf() - 0.5), _dice.randf_range(0.75, 1.0)))
		_place(many, 0.0 if square.x else MIDDLE, 0.0, "far", "far")
