extends "res://tests/house_test.gd"
## Keeping the house light enough for an ordinary laptop.


func _meshes(node: Node) -> int:
	return node.find_children("*", "MeshInstance3D", true, false).size()


func test_furniture_is_drawn_in_one_go() -> void:
	for piece: Node3D in get_tree().get_nodes_in_group("furniture"):
		if not "hopper" in piece:
			check(_meshes(piece) <= 3, "%s has %d separate parts" % [piece.name, _meshes(piece)])


func test_house_is_not_made_of_too_many_parts() -> void:
	check(_meshes(home) < 470, "%d separate parts" % _meshes(home))


func test_welding_keeps_shapes_and_colours() -> void:
	const Shapes := preload("res://scripts/shapes.gd")
	var thing := Node3D.new()
	add_child(thing)
	Shapes.box(thing, Vector3(1, 1, 1), Vector3(2, 0, 0), Color.RED)
	Shapes.box(thing, Vector3(1, 2, 1), Vector3(-2, 0, 0), Color.BLUE).rotation.z = PI / 2
	Shapes.ball(thing, 0.5, Vector3(0, 3, 0), Color(1, 1, 1, 0.5))
	Shapes.weld(thing)
	equal(thing.get_child_count(), 2, "parts: the see-through one stays apart")
	var arrays: Array = thing.get_child(1).mesh.surface_get_arrays(0)
	var box := AABB(arrays[Mesh.ARRAY_VERTEX][0], Vector3.ZERO)
	for i in arrays[Mesh.ARRAY_VERTEX].size():
		var at: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
		box = box.expand(at)
		check(arrays[Mesh.ARRAY_COLOR][i].is_equal_approx(Color.RED if at.x > 0 else Color.BLUE), "colour at %s" % at)
	check(box.is_equal_approx(AABB(Vector3(-3, -0.5, -0.5), Vector3(5.5, 1, 1))), "size %s" % box)
	thing.free()


func _bounds(thing: Node3D) -> AABB:
	var arrays: Array = thing.get_child(0).mesh.surface_get_arrays(0)
	var box := AABB(arrays[Mesh.ARRAY_VERTEX][0], Vector3.ZERO)
	for at: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		box = box.expand(at)
	return box


func test_edges_are_rounded_without_changing_the_size() -> void:
	const Shapes := preload("res://scripts/shapes.gd")
	for size: Vector3 in [Vector3(1.6, 0.05, 0.9), Vector3(0.06, 0.7, 0.06), Vector3(0.5, 0.5, 0.5)]:
		var thing := Node3D.new()
		add_child(thing)
		Shapes.box(thing, size, Vector3.ZERO, Color.RED)
		Shapes.weld(thing)
		check(_bounds(thing).is_equal_approx(AABB(-size / 2, size)), "%s became %s" % [size, _bounds(thing)])
		for at: Vector3 in thing.get_child(0).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			check(not at.abs().is_equal_approx(size / 2), "there is still a sharp corner on %s" % size)
		thing.free()


func test_a_finish_goes_along_with_the_colour() -> void:
	const Shapes := preload("res://scripts/shapes.gd")
	var thing := Node3D.new()
	add_child(thing)
	Shapes.box(thing, Vector3.ONE, Vector3(2, 0, 0), Shapes.finish(Color.RED, Shapes.WOOD))
	Shapes.box(thing, Vector3.ONE, Vector3(-2, 0, 0), Color.RED)
	Shapes.weld(thing)
	equal(thing.get_child_count(), 1, "parts")
	var arrays: Array = thing.get_child(0).mesh.surface_get_arrays(0)
	for i in arrays[Mesh.ARRAY_VERTEX].size():
		var wooden: bool = arrays[Mesh.ARRAY_VERTEX][i].x > 0.0
		var made_of: float = arrays[Mesh.ARRAY_COLOR][i].a
		check(absf(made_of - (Shapes.WOOD if wooden else Shapes.PAINT)) < 0.01, "finish %.2f" % made_of)
	thing.free()


func test_soft_shapes_face_outwards() -> void:
	const Shapes := preload("res://scripts/shapes.gd")
	var thing := Node3D.new()
	add_child(thing)
	var line := PackedVector2Array([Vector2(-0.5, 0), Vector2(-0.4, 0.5), Vector2(0.4, 0.5), Vector2(0.5, 0)])
	for part: MeshInstance3D in [Shapes.cushion(thing, Vector3(0.5, 0.2, 0.5), Vector3.ZERO, Color.RED), Shapes.loft(thing, [[-0.2, 0.1, 0.1], [0.2, 0.1, 0.1]], Vector3.ZERO, Color.RED),
			Shapes.box(thing, Vector3(0.4, 0.4, 0.4), Vector3.ZERO, Color.RED), Shapes.drape(thing, line, 0.5, Vector3.ZERO, Color.RED), Shapes.pleats(thing, 0.5, 0.5, Vector3(0, 0.25, 0), Color.RED)]:
		check(_volume(part.mesh) > 0.0, "part %d is inside out" % part.get_index())
	thing.free()


## Only positive if the triangles face outwards.
func _volume(mesh: Mesh) -> float:
	var arrays: Array = mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var volume := 0.0
	for i in range(0, corners.size(), 3):
		volume += points[corners[i + 2]].cross(points[corners[i + 1]]).dot(points[corners[i]]) / 6.0
	return volume


func test_the_car_on_the_drive_is_properly_modelled() -> void:
	var car: Node3D = home.get_node("Yard/Car")
	var biggest: MeshInstance3D = car.find_children("*", "MeshInstance3D", true, false)[0]
	var corners: int = biggest.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
	check(corners > 12000, "the car is only %d corners" % corners)
	var colours: PackedColorArray = biggest.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var white := 0
	for colour in colours:
		white += 1 if colour.get_luminance() > 0.95 else 0
	check(white < colours.size() / 2, "it has lost its paint")


func test_cars_are_not_inside_out() -> void:
	var car: Node3D = home.get_node("Yard/Car")
	var biggest: MeshInstance3D = car.find_children("*", "MeshInstance3D", true, false)[0]
	check(_volume(biggest.mesh) > 3.0, "the car holds %.1f cubic metres" % _volume(biggest.mesh))
