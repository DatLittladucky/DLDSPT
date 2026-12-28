@tool
extends RefCounted
## Builds models out of boxes, cylinders and balls. Looks can be a Color or a Material.


static func paint(color: Color, glow := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.8
	if color.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if glow > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = glow
	return material


static func add(parent: Node3D, mesh: Mesh, at: Vector3, look: Variant) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.material_override = look if look is Material else paint(look)
	parent.add_child(part)
	return part


static func box(parent: Node3D, size: Vector3, at: Vector3, look: Variant) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return add(parent, mesh, at, look)


## Give `top` to make a cone or a lampshade.
static func tube(parent: Node3D, radius: float, height: float, at: Vector3, look: Variant, top := -1.0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top < 0.0 else top
	mesh.height = height
	mesh.radial_segments = 24
	mesh.rings = 1
	return add(parent, mesh, at, look)


static func ball(parent: Node3D, radius: float, at: Vector3, look: Variant) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 24
	mesh.rings = 12
	return add(parent, mesh, at, look)


static func capsule(parent: Node3D, radius: float, height: float, at: Vector3, look: Variant) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 16
	mesh.rings = 4
	return add(parent, mesh, at, look)


## Weld a node's own parts into one mesh, so they get drawn in one go instead of one by one.
## Glowing and see-through parts, and those with parts of their own, are left alone.
static func weld(parent: Node3D) -> void:
	var groups := {}  # material -> parts
	for part in parent.get_children():
		if part is MeshInstance3D and part.get_child_count() == 0:
			var look: Material = part.material_override
			if look is ShaderMaterial:
				groups.get_or_add(look, []).append(part)
			elif not look.emission_enabled and look.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
				groups.get_or_add(_painted(), []).append(part)
	for look: Material in groups:
		if groups[look].size() > 1:
			_weld_together(parent, groups[look], look)


static var _shared_paint: StandardMaterial3D


## One material for everything that is painted: the colours are in the mesh.
static func _painted() -> StandardMaterial3D:
	if _shared_paint == null:
		_shared_paint = paint(Color.WHITE)
		_shared_paint.vertex_color_use_as_albedo = true
		_shared_paint.vertex_color_is_srgb = true
	return _shared_paint


static func _weld_together(parent: Node3D, parts: Array, look: Material) -> void:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var corners := PackedInt32Array()
	for part: MeshInstance3D in parts:
		var arrays := part.mesh.surface_get_arrays(0)
		var first := points.size()
		points.append_array(part.transform * arrays[Mesh.ARRAY_VERTEX])
		normals.append_array(Transform3D(part.basis.inverse().transposed(), Vector3.ZERO) * arrays[Mesh.ARRAY_NORMAL])
		var color: Color = part.get_meta("tint", Color.WHITE)
		if part.material_override is StandardMaterial3D:
			color = part.material_override.albedo_color
		for i in points.size() - first:
			colors.append(color)
		for corner in arrays[Mesh.ARRAY_INDEX]:
			corners.append(first + corner)
		part.free()
	var welded := []
	welded.resize(Mesh.ARRAY_MAX)
	welded[Mesh.ARRAY_VERTEX] = points
	welded[Mesh.ARRAY_NORMAL] = normals
	welded[Mesh.ARRAY_COLOR] = colors
	welded[Mesh.ARRAY_INDEX] = corners
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, welded)
	add(parent, mesh, Vector3.ZERO, look)


static func collide(body: CollisionObject3D, size: Vector3, at: Vector3) -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	var solid := BoxShape3D.new()
	solid.size = size
	shape.shape = solid
	shape.position = at
	body.add_child(shape)
	return shape
