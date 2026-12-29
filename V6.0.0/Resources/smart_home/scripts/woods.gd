@tool
extends Node3D
## The woods in assets/woods: the land, the creek, everything that grows there and what people have put up.
## tools/ makes them; assets/CREDITS.md says out of what.

const Layers := preload("res://scripts/layers.gd")
const FROM := "res://assets/woods/"
const SOLID := preload("res://shaders/woods.gdshader")
const LEAFY := preload("res://shaders/woods_leaves.gdshader")
const GROUND := preload("res://shaders/woods_ground.gdshader")
const WATER := preload("res://shaders/creek.gdshader")
const FAR := preload("res://shaders/far_trees.gdshader")
## Settings of each solid surface. `bumps` says whether there is a picture of its bumps too.
const SOLIDS := {
	"bark_oak": {"mossy": 1.0, "bumps": true}, "bark_beech": {"mossy": 0.75, "bumps": true}, "bark_rough": {"mossy": 0.85, "bumps": true}, "bark_birch": {"mossy": 0.62, "tint": Vector3(0.76, 0.75, 0.7)},
	"rock": {"mossy": 0.95, "bumps": true}, "stone": {"mossy": 0.6, "bumps": true, "rough": 0.7}, "stump_1": {"mossy": 0.9, "bumps": true}, "stump_2": {"mossy": 0.9, "bumps": true},
	"log_1": {"mossy": 0.8, "bumps": true}, "log_2": {"mossy": 1.0, "bumps": true}, "branch": {"mossy": 0.5}, "hearth": {"bumps": true},
	"timber": {"mossy": 0.55}, "board": {"rough": 0.5, "tint": Vector3(0.6, 0.6, 0.6)}, "tent": {"rough": 0.75, "crumple": 1.0}, "rope": {"picture": "timber", "tint": Vector3(1.6, 0.8, 0.3)},
}
const LEAVES := {"twigs": {}, "twigs_birch": {}, "copper": {"rough": 0.8}, "holly": {"rough": 0.42}, "ivy": {"rough": 0.5}, "bracken": {"buried": 0.08}, "fern": {"rough": 0.7}, "leaves": {"rough": 0.75, "buried": 0.09, "patchy": 1.0}, "grass": {"wide": 64.0, "edge": 0.0}}
const FLOOR := ["litter", "litter_bumps", "mould", "mould_bumps", "mud", "mud_bumps", "moss", "pebbles", "pebbles_bumps"]
## How high up the tower its floor is, and half as wide as people can walk on it.
const DECK := 4.6
const ON_DECK := 1.5

## Trunks as thick as this aren't trees but logs and stones, which you can look over unless they are really big.
const LOW := 0.44
const BIG := 0.9

static var _scene: PackedScene
static var _pictures := {}
static var _looks := {}

## The way round, as points half a metre apart, and the way in from outside.
var trail: Array[Vector3] = []
var access: Array[Vector3] = []
## What nobody can walk through: where it is (x and z) and how thick (as z).
var trunks: Array = []
## Where the footbridge is, which way it goes and how high its deck is.
var bridge: Dictionary
var ford: Vector3
var tower: Vector3

var _heights: PackedFloat32Array
var _from: float
var _step: float
var _wide: int
var _creek: Array = []  # x, z, how high the water is and half its width
var _ranges: Array = []  # [what, from how far, to how far] it is drawn
var _own_reach := 1.0


static func forget() -> void:
	_scene = null
	_pictures.clear()
	_looks.clear()


func _init() -> void:
	name = "Woods"
	if _scene == null:
		_scene = load(FROM + "woods.scn")
	var all: Node3D = _scene.instantiate()
	add_child(all)
	_heights = all.get_meta("heights")
	var land: Dictionary = all.get_meta("land")
	_from = land.from
	_step = land.step
	_wide = land.wide
	_creek = all.get_meta("creek")
	trunks = all.get_meta("trunks")
	bridge = all.get_meta("bridge")
	var over: Vector2 = all.get_meta("ford")
	ford = Vector3(over.x, height(Vector3(over.x, 0, over.y)), over.y)
	tower = all.get_node("tower").position
	for point: Vector4 in all.get_meta("trail"):
		trail.append(_on_ground(point))
	for point: Vector4 in all.get_meta("access"):
		access.append(_on_ground(point))
	_paint(all)
	for thing in all.get_children():
		if thing is MultiMeshInstance3D:
			_ranges.append([thing, thing.visibility_range_begin, thing.visibility_range_end])


func _ready() -> void:
	add_to_group("sunlit")
	add_to_group("cheapable")
	_make_solid()


func _on_ground(point: Vector4) -> Vector3:
	return Vector3(point.x, ground(Vector3(point.x, 0, point.y)), point.y)


# ---------- how high things are ----------
## The land itself, without anything on it.
func height(at: Vector3) -> float:
	var x := clampf((at.x - _from) / _step, 0.0, _wide - 1.001)
	var z := clampf((at.z - _from) / _step, 0.0, _wide - 1.001)
	var i := int(z) * _wide + int(x)
	var fx := x - int(x)
	return lerpf(lerpf(_heights[i], _heights[i + 1], fx), lerpf(_heights[i + _wide], _heights[i + _wide + 1], fx), z - int(z))


## Where somebody's feet are: on the land, on the footbridge, or on the tower if that's how high up they are.
func ground(at: Vector3) -> float:
	var land := height(at)
	if maxf(absf(at.x - tower.x), absf(at.z - tower.z)) < ON_DECK and at.y > tower.y + DECK - 1.0:
		return tower.y + DECK
	var from := _from_bridge(at).abs()
	if from.x < bridge.long + 0.3 and from.y < bridge.wide + 0.1:
		return maxf(land, lerpf(bridge.deck, land, smoothstep(bridge.long - 0.05, bridge.long + 0.3, from.x)))
	return land


## How far somewhere is from the middle of the footbridge, along it and to the side.
func _from_bridge(at: Vector3) -> Vector2:
	var from := Vector2(at.x - bridge.at[0], at.z - bridge.at[1])
	var way := Vector2(bridge.way[0], bridge.way[1])
	return Vector2(from.dot(way), from.dot(way.orthogonal()))


## Whether somewhere is next to the footbridge, or on it but closer to its edge than this.
func is_beside_bridge(at: Vector3, edge: float) -> bool:
	var from := _from_bridge(at).abs()
	return from.x < bridge.long + 0.2 and from.y > bridge.wide - edge and from.y < 2.0


## How much room there is to either side on the footbridge. Nothing if somewhere isn't on it.
func room_on_bridge(at: Vector3) -> float:
	var from := _from_bridge(at).abs()
	return maxf(0.0, bridge.wide - from.y) if from.x < bridge.long else 0.0


## How high the water is, or far down where there is none.
func water_at(at: Vector3) -> float:
	for point: Vector4 in _creek:
		if Vector2(at.x - point.x, at.z - point.y).length() < point.w:
			return point.z
	return -INF


## The land is something to stand on and to hide behind, and so are the trees.
## Whether a tree, a boulder or the tent is in the way of somebody looking at a place. They look over anything lower.
func is_hidden(at: Vector3, from: Vector3) -> bool:
	var eye := Vector2(from.x, from.z)
	var place := Vector2(at.x, at.z)
	return trunks.any(func(trunk: Vector3) -> bool:
		var middle := Vector2(trunk.x, trunk.y)
		return (trunk.z < LOW or trunk.z >= BIG) and Geometry2D.get_closest_point_to_segment(middle, eye, place).distance_to(middle) < trunk.z)


## Which point of the trail is closest, or of some other way.
func closest(at: Vector3, way := trail) -> int:
	var best := 0
	for i in way.size():
		if way[i].distance_squared_to(at) < way[best].distance_squared_to(at):
			best = i
	return best


## The way in from outside and then along the trail, whichever way round is shorter, to where that is closest to a point.
func way_in(to: Vector3) -> Array:
	var there := closest(to)
	var along := trail.slice(0, there + 1)
	if there > trail.size() / 2:
		along = trail.slice(there)
		along.reverse()
	return access + along


## Along the trail from where it is closest to one place to where it is closest to another, whichever way round is
## shorter, and out towards the car park if that's where the other place is.
func way_along(from: Vector3, to: Vector3) -> Array:
	var many := trail.size()
	var start := closest(from)
	var end := closest(to)
	var outside := closest(to, access)
	var is_outside := access[outside].distance_to(to) < trail[end].distance_to(to) - 0.5
	var steps := wrapi((0 if is_outside else end) - start, -many / 2, many / 2)
	var way: Array = range(absi(steps) + 1).map(func(i: int) -> Vector3: return trail[posmod(start + i * signi(steps), many)])
	if is_outside:
		var out := access.slice(outside)
		out.reverse()
		way += out
	return way


func way_out(from: Vector3) -> Array:
	var way := way_in(from)
	way.reverse()
	return way


func _make_solid() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.STRUCTURE
	add_child(body)
	var land := CollisionShape3D.new()
	var shape := HeightMapShape3D.new()
	shape.map_width = _wide
	shape.map_depth = _wide
	var heights := _heights.duplicate()
	for i in heights.size():
		heights[i] /= _step  # it can only be made smaller evenly, so it starts out taller
	shape.map_data = heights
	land.shape = shape
	land.scale = Vector3.ONE * _step
	body.add_child(land)
	for trunk: Vector3 in trunks:
		var around := CollisionShape3D.new()
		around.shape = CylinderShape3D.new()
		around.shape.radius = trunk.z
		around.shape.height = 5.0 if trunk.z < LOW else 1.0
		around.position = Vector3(trunk.x, height(Vector3(trunk.x, 0, trunk.y)) + around.shape.height / 2 - 0.4, trunk.y)
		body.add_child(around)


# ---------- how things look ----------
## Pictures take a while to unpack, so every core gets some.
static func _unpack(names: Array) -> void:
	names = names.filter(func(n: String) -> bool: return not _pictures.has(n))
	var images: Array[Image] = []
	images.resize(names.size())
	var one := func(i: int) -> void:
		var image := Image.new()
		image.load_webp_from_buffer(FileAccess.get_file_as_bytes(FROM + names[i] + ".webp"))
		image.generate_mipmaps()
		images[i] = image
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(one, names.size()))
	for i in names.size():
		_pictures[names[i]] = ImageTexture.create_from_image(images[i])


func _paint(all: Node3D) -> void:
	var meshes := {}
	for thing in all.get_children():
		meshes[thing.mesh if thing is MeshInstance3D else thing.multimesh.mesh] = true
	if not _looks.has("ground"):
		var needs := FLOOR + ["far"] + LEAVES.keys()
		for called: String in SOLIDS:
			needs.append_array(_pictures_for(called))
		_unpack(needs)
		var cover: Image = all.get_meta("cover").duplicate()
		cover.generate_mipmaps()
		_looks.ground = _look(GROUND, {"cover": ImageTexture.create_from_image(cover), "reach": all.get_meta("reach")})
		for picture: String in FLOOR:
			_looks.ground.set_shader_parameter(picture, _pictures[picture])
		_looks.water = _look(WATER, {"ripples": _pictures.mould_bumps})
	for mesh: ArrayMesh in meshes:
		for i in mesh.get_surface_count():
			mesh.surface_set_material(i, look(mesh.surface_get_name(i)))


## What a surface with this name looks like.
static func look(called: String) -> ShaderMaterial:
	if not _looks.has(called):
		_unpack(_pictures_for(called))
		if called == "far":
			_looks.far = _look(FAR, {"picture": _pictures.far, "size": _pictures.far.get_size()})
		elif LEAVES.has(called):
			_looks[called] = _look(LEAFY, {"picture": _pictures[called]}.merged(LEAVES[called]))
		else:
			var settings: Dictionary = SOLIDS[called].duplicate()
			settings.picture = _pictures[settings.get("picture", called)]
			if settings.has("bumps"):
				settings.bumps = _pictures[called + "_bumps"]
			else:
				settings.bumpy = 0.0
			_looks[called] = _look(SOLID, settings)
	return _looks[called]


static func _pictures_for(called: String) -> Array:
	var settings: Dictionary = SOLIDS.get(called, {})
	return [settings.get("picture", called)] + ([called + "_bumps"] if settings.has("bumps") else [])


static func _look(shader: Shader, settings: Dictionary) -> ShaderMaterial:
	var look := ShaderMaterial.new()
	look.shader = shader
	for setting: String in settings:
		look.set_shader_parameter(setting, settings[setting])
	return look


## For slow computers: from your window, less is drawn in full.
func set_cheap(on: bool) -> void:
	_own_reach = 0.62 if on else 1.0
	_draw_up_to(_own_reach)


func set_window_shadows(_on: bool) -> void:
	pass


func _draw_up_to(part: float) -> void:
	for range_: Array in _ranges:
		range_[0].visibility_range_begin = range_[1] * part
		range_[0].visibility_range_end = range_[2] * part


## A camera that zooms in sees further than one that doesn't.
func for_picture(taking: bool, _only := "", zoom := 1.0) -> void:
	_draw_up_to(maxf(1.0, zoom * 0.75) if taking else _own_reach)
