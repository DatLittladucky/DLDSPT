@tool
extends RefCounted
## The trees around the house, out of assets/woods/garden.scn. What gets put up is only the wood: bare, as in winter.

const Woods := preload("res://scripts/woods.gd")
## How many different ones there are of each kind.
const COUNT := 3
## Up to how many metres away a tree is drawn with everything on it.
const NEAR := 13.0

static var _models := {}  # name -> {mesh, crown}
static var _pictures := {}  # of the trees in the woods: name -> [which one, how wide it is, how tall]


static func forget() -> void:
	_models.clear()
	_pictures.clear()
	Woods.forget()


static func _load() -> void:
	if not _models.is_empty():
		return
	var all: Node3D = load(Woods.FROM + "garden.scn").instantiate()
	for tree: MeshInstance3D in all.get_children():
		_models[String(tree.name)] = {"mesh": tree.mesh, "crown": tree.get_meta("crown", [])}
		for i in tree.mesh.get_surface_count():
			tree.mesh.surface_set_material(i, Woods.look(tree.mesh.surface_get_name(i)))
	_pictures = all.get_meta("pictures")
	all.free()


## Returns where its leaves would go: [middle, half the size] of every clump.
static func plant(parent: Node3D, kind: String, which: int) -> Array:
	_load()
	var called := "%s_%d" % [kind, which % COUNT + 1]
	var holder := Node3D.new()  # so that it doesn't get welded to anything
	parent.add_child(holder)
	for far: bool in [false, true]:
		var tree := MeshInstance3D.new()
		tree.mesh = _models[called + ("_mid" if far else "")].mesh
		tree.visibility_range_begin = NEAR if far else 0.0
		tree.visibility_range_end = 0.0 if far else NEAR
		holder.add_child(tree)
	return _models[called].crown


## Trees that are never seen from close by. Each of `places` is [kind, which one, where]. Returns what plant() does.
static func plant_many(parent: Node3D, places: Array) -> Array:
	_load()
	var crowns := []
	var same := {}
	for place: Array in places:
		var called := "%s_%d" % [place[0], place[1] % COUNT + 1]
		var at: Transform3D = place[2]
		same.get_or_add(called, []).append(at)
		crowns.append_array(_models[called].crown.map(func(clump: Array) -> Array: return [at * clump[0], clump[1] * at.basis.get_scale()]))
	for called: String in same:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = _models[called + "_mid"].mesh
		many.instance_count = same[called].size()
		for i in same[called].size():
			many.set_instance_transform(i, same[called][i])
		var trees := MultiMeshInstance3D.new()
		trees.multimesh = many
		parent.add_child(trees)
	return crowns


## Trees so far off that a picture of each will do, all around `middle`.
static func ring(parent: Node3D, middle: Vector3, nearest: float, furthest: float, count: int, dice: RandomNumberGenerator) -> void:
	_load()
	var kinds := _pictures.keys().filter(func(called: String) -> bool: return not called.begins_with("pole") and called != "oak_old")
	var card := QuadMesh.new()
	card.center_offset = Vector3(0, 0.5, 0)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = card
	many.instance_count = count
	for i in count:
		var turn := TAU * (i + dice.randf()) / count
		var picture: Array = _pictures[kinds[dice.randi() % kinds.size()]]
		var tall := dice.randf_range(7.5, 12.5) + 2.5 * sin(turn * 3.0 + 1.0)
		var wide: float = tall * picture[1] / picture[2]
		many.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(wide, tall, wide)), middle + Vector3(cos(turn), 0, sin(turn)) * dice.randf_range(nearest, furthest)))
		many.set_instance_custom_data(i, Color(int(picture[0]) % 5, int(picture[0]) / 5, 1.0 if dice.randf() < 0.5 else -1.0, dice.randf_range(0.75, 1.1)))
	var trees := MultiMeshInstance3D.new()
	trees.multimesh = many
	trees.material_override = Woods.look("far")
	trees.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(trees)
