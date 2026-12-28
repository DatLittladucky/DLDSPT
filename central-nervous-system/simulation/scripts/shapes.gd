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


static func collide(body: CollisionObject3D, size: Vector3, at: Vector3) -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	var solid := BoxShape3D.new()
	solid.size = size
	shape.shape = solid
	shape.position = at
	body.add_child(shape)
	return shape
