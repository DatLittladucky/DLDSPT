extends RefCounted
## Reads what pack.py wrote.

var about: Dictionary
var _blob: PackedByteArray


func _init(path: String) -> void:
	about = JSON.parse_string(FileAccess.get_file_as_string(path + ".json"))
	_blob = FileAccess.get_file_as_bytes(path + ".bin")


func floats(where: Array) -> PackedFloat32Array:
	return _blob.slice(int(where[0]), int(where[0] + where[1] * 4)).to_float32_array()


func integers(where: Array) -> PackedInt32Array:
	return _blob.slice(int(where[0]), int(where[0] + where[1] * 4)).to_int32_array()


func bytes(where: Array) -> PackedByteArray:
	return _blob.slice(int(where[0]), int(where[0] + where[1]))


## A mesh with all of its surfaces. With `simpler`, it also gets coarser versions for further away.
func mesh(called: String, simpler := false, bumpy := true) -> ArrayMesh:
	var draft := ImporterMesh.new()
	for part: Dictionary in about.meshes[called]:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _threes(floats(part.at))
		arrays[Mesh.ARRAY_NORMAL] = _threes(floats(part.normal))
		arrays[Mesh.ARRAY_TEX_UV] = _twos(floats(part.uv))
		var colors := PackedColorArray()
		var c := floats(part.color)
		for i in range(0, c.size(), 4):
			colors.append(Color(c[i], c[i + 1], c[i + 2], c[i + 3]))
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = integers(part.tris)
		if bumpy:
			var tangents := SurfaceTool.new()
			tangents.create_from_arrays(arrays)
			tangents.generate_tangents()
			arrays = tangents.commit_to_arrays()
		draft.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, null, "", Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if bumpy else 0)
	if simpler:
		draft.generate_lods(25.0, 60.0, [])
	return draft.get_mesh()


static func _threes(from: PackedFloat32Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(0, from.size(), 3):
		out.append(Vector3(from[i], from[i + 1], from[i + 2]))
	return out


static func _twos(from: PackedFloat32Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, from.size(), 2):
		out.append(Vector2(from[i], from[i + 1]))
	return out
