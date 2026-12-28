extends "res://tests/house_test.gd"
## Keeping the house light enough for an ordinary laptop.


func _meshes(node: Node) -> int:
	return node.find_children("*", "MeshInstance3D", true, false).size()


func test_furniture_is_drawn_in_one_go() -> void:
	for piece: Node3D in get_tree().get_nodes_in_group("furniture"):
		if not "hopper" in piece:
			check(_meshes(piece) <= 3, "%s has %d separate parts" % [piece.name, _meshes(piece)])


func test_house_is_not_made_of_too_many_parts() -> void:
	check(_meshes(home) < 450, "%d separate parts" % _meshes(home))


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
