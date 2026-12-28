extends SceneTree
## Turns what people.py wrote into scenes the game loads as they are, without importing anything:
##   godot --headless --path . -s res://tools/build_people.gd -- <folder people.py wrote to>

const TO := "res://assets/people/"


func _initialize() -> void:
	var from: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(TO)
	for file in DirAccess.get_files_at(from):
		if file.get_extension() == "json":
			_person(from.path_join(file.get_basename()), file.get_basename())
	quit()


func _person(path: String, called: String) -> void:
	var about: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path + ".json"))
	var blob := FileAccess.get_file_as_bytes(path + ".bin")
	var bones := Skeleton3D.new()
	bones.name = "Bones"
	var skin := Skin.new()
	var places: Array[Vector3] = []
	for i in about.bones.size():
		var bone: Array = about.bones[i]
		var at := Vector3(bone[2], bone[3], bone[4])
		places.append(at)
		bones.add_bone(bone[0])
		if bone[1] >= 0:
			bones.set_bone_parent(i, int(bone[1]))
			at -= places[int(bone[1])]
		bones.set_bone_rest(i, Transform3D(Basis.IDENTITY, at))
		skin.add_bind(i, Transform3D(Basis.IDENTITY, -places[i]))
	bones.reset_bone_poses()
	for part: String in about.parts:
		var shape := MeshInstance3D.new()
		shape.name = part
		shape.mesh = _mesh(about.parts[part], blob)
		shape.skin = skin
		bones.add_child(shape)
		shape.owner = bones
		shape.skeleton = NodePath("..")
	var scene := PackedScene.new()
	scene.pack(bones)
	var problem := ResourceSaver.save(scene, TO + called + ".scn", ResourceSaver.FLAG_COMPRESS)
	print(called, " ", error_string(problem), " ", FileAccess.get_file_as_bytes(TO + called + ".scn").size() / 1024, " KB")
	bones.free()


func _mesh(part: Dictionary, blob: PackedByteArray) -> ArrayMesh:
	var numbers := func(key: String) -> PackedFloat32Array: return blob.slice(int(part[key][0]), int(part[key][0] + part[key][1] * 4)).to_float32_array()
	var whole := func(key: String) -> PackedInt32Array: return blob.slice(int(part[key][0]), int(part[key][0] + part[key][1] * 4)).to_int32_array()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _threes(numbers.call("at"))
	arrays[Mesh.ARRAY_NORMAL] = _threes(numbers.call("normal"))
	arrays[Mesh.ARRAY_TEX_UV] = _twos(numbers.call("uv"))
	arrays[Mesh.ARRAY_TEX_UV2] = _twos(numbers.call("rest"))
	var colors := PackedColorArray()
	var c: PackedFloat32Array = numbers.call("color")
	for i in range(0, c.size(), 4):
		colors.append(Color(c[i], c[i + 1], c[i + 2], c[i + 3]))
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_BONES] = whole.call("bones")
	arrays[Mesh.ARRAY_WEIGHTS] = numbers.call("weights")
	arrays[Mesh.ARRAY_INDEX] = whole.call("tris")
	var tangents := SurfaceTool.new()
	tangents.create_from_arrays(arrays)
	tangents.generate_tangents()
	arrays = tangents.commit_to_arrays()
	var draft := ImporterMesh.new()
	# Not compressed: with bones, that turns the normals the wrong way.
	draft.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	draft.generate_lods(25.0, 60.0, [])
	return draft.get_mesh()


func _threes(from: PackedFloat32Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(0, from.size(), 3):
		out.append(Vector3(from[i], from[i + 1], from[i + 2]))
	return out


func _twos(from: PackedFloat32Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, from.size(), 2):
		out.append(Vector2(from[i], from[i + 1]))
	return out
