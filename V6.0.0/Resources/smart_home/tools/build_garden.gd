extends SceneTree
## Turns what garden.py wrote into a scene the game loads as it is, without importing anything:
##   godot --headless --path . -s res://tools/build_garden.gd -- <what garden.py wrote>

const Meshes := preload("res://tools/meshes.gd")
const TO := "res://assets/woods/garden.scn"


func _initialize() -> void:
	var pack := Meshes.new(OS.get_cmdline_user_args()[0])
	var root := Node3D.new()
	root.name = "Garden"
	for called: String in pack.about.meshes.keys():
		var tree := MeshInstance3D.new()
		tree.name = called
		var looks: Array = pack.about.materials[called]
		tree.mesh = _mesh(pack, called)
		for i in looks.size():
			tree.mesh.surface_set_name(i, looks[i])
		if pack.about.crowns.has(called):
			tree.set_meta("tall", pack.about.tall[called])
			tree.set_meta("crown", pack.about.crowns[called].map(func(c: Array) -> Array: return [Vector3(c[0], c[1], c[2]), Vector3(c[3], c[4], c[5])]))
		root.add_child(tree)
		tree.owner = root
	root.set_meta("pictures", pack.about.pictures)
	var scene := PackedScene.new()
	scene.pack(root)
	var problem := ResourceSaver.save(scene, TO, ResourceSaver.FLAG_COMPRESS)
	print(error_string(problem), " ", FileAccess.get_file_as_bytes(TO).size() / 1024, " KB")
	root.free()
	quit()


## Bark has bumps, twigs don't, so each surface is packed in its own way.
func _mesh(pack: RefCounted, called: String) -> ArrayMesh:
	var whole: Array = pack.about.meshes[called]
	var mesh := ArrayMesh.new()
	for i in whole.size():
		pack.about.meshes["part"] = [whole[i]]
		var part: ArrayMesh = pack.mesh("part", false, i == 0 and pack.about.materials[called][0] != "bark_birch")
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part.surface_get_arrays(0), [], {}, part.surface_get_format(0) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	pack.about.meshes.erase("part")
	return mesh
