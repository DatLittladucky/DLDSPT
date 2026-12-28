@tool
extends RefCounted
## Builds models out of soft-edged boxes, cylinders, balls, cushions, cloth and lofts. A look is a Color, a Material,
## or a Color with a finish().

const SURFACE := preload("res://shaders/surface.gdshader")
const CONTACT := preload("res://shaders/contact_shadow.gdshader")
const FOLIAGE := preload("res://shaders/foliage.gdshader")

## What something is made of. It travels to the shader as the alpha of the vertex colours.
const PAINT := 1.0
const GLOSS := 0.9
const WOOD := 0.8
const CLOTH := 0.7
const METAL := 0.6
const FUR := 0.5
const SKIN := 0.4
const BARK := 0.3
const STUCCO := 0.2
const BRICK := 0.15
const SHINGLES := 0.1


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


## A colour on wood, cloth, metal and so on. It shows once the part is welded.
static func finish(color: Color, kind: float) -> StandardMaterial3D:
	var material := paint(color)
	material.set_meta("finish", kind)
	return material


static func add(parent: Node3D, mesh: Mesh, at: Vector3, look: Variant) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.material_override = look if look is Material else paint(look)
	parent.add_child(part)
	return part


## A box with slightly rounded edges, like anything anyone ever made. `soft` is how far they are rounded.
static func box(parent: Node3D, size: Vector3, at: Vector3, look: Variant, soft := -1.0) -> MeshInstance3D:
	var thin := minf(size.x, minf(size.y, size.z))
	var radius := minf(soft if soft >= 0.0 else minf(thin * 0.25, 0.012), thin * 0.5)
	if radius < 0.002:
		return slab(parent, size, at, look)
	return add(parent, _soft_box(size, radius, 1 if radius < 0.03 else 3), at, look)


## A box with sharp edges.
static func slab(parent: Node3D, size: Vector3, at: Vector3, look: Variant) -> MeshInstance3D:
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


## Something stuffed. `firm` is 0 for a pillow with pinched edges and 1 for a block of foam.
static func cushion(parent: Node3D, size: Vector3, at: Vector3, look: Variant, firm := 0.0) -> MeshInstance3D:
	const N := 13
	var points := PackedVector3Array()
	var triangles := PackedInt32Array()
	var lumps := _dice(at + size)
	var lump := Vector2(lumps.randf_range(-0.3, 0.3), lumps.randf_range(-0.3, 0.3))
	var power := lerpf(2.6, 7.0, firm)
	for side: float in [1.0, -1.0]:
		var first := points.size()
		for i in N:
			for j in N:
				var u := sin((i / (N - 1.0) * 2.0 - 1.0) * PI / 2)
				var v := sin((j / (N - 1.0) * 2.0 - 1.0) * PI / 2)
				var full := pow((1.0 - pow(absf(u), power)) * (1.0 - pow(absf(v), power)), lerpf(0.55, 0.3, firm))
				var sag := 1.0 - 0.18 * exp(-8.0 * (Vector2(u, v) - lump).length_squared()) if side > 0.0 else 1.0
				var pinch := 1.0 - 0.07 * (1.0 - firm) * (u * u * (1.0 - v * v) + v * v * (1.0 - u * u))
				points.append(Vector3(u * size.x * pinch, side * full * sag * size.y, v * size.z * pinch) / 2.0)
		_grid(triangles, first, N, N, side > 0.0)
	return add(parent, smooth(points, triangles), at, look)


## A sheet of cloth that hangs over something. `line` is the way it goes seen from the side, as (z, y), up the back and
## down the front, and it is `wide` along x. `folds` is how deep it creases.
static func drape(parent: Node3D, line: PackedVector2Array, wide: float, at: Vector3, look: Variant, folds := 0.015) -> MeshInstance3D:
	const ACROSS := 17
	var curve := Curve2D.new()
	for point in line:
		curve.add_point(point)
	var along := maxi(6, int(curve.get_baked_length() / 0.05))
	var dice := _dice(at)
	var bumps := FastNoiseLite.new()
	bumps.seed = dice.randi()
	bumps.frequency = 3.5
	var points := PackedVector3Array()
	var triangles := PackedInt32Array()
	for face: float in [1.0, -1.0]:
		var first := points.size()
		for i in along + 1:
			var far := i / float(along)
			var here := curve.sample_baked(far * curve.get_baked_length())
			var next := curve.sample_baked(minf(far + 0.02, 1.0) * curve.get_baked_length())
			var back := curve.sample_baked(maxf(far - 0.02, 0.0) * curve.get_baked_length())
			var out := -(next - back).normalized().orthogonal()
			for j in ACROSS:
				var x := (j / (ACROSS - 1.0) - 0.5) * wide
				var crease := bumps.get_noise_2d(x, far * 0.6) * folds * 2.0 + folds
				var hem := bumps.get_noise_2d(x * 0.7 + 9.0, face * 0.0) * 0.05 * absf(far * 2.0 - 1.0)
				var lift := out * (crease + face * 0.004)
				points.append(Vector3(x * (1.0 + 0.03 * bumps.get_noise_1d(far * 2.0)), here.y + lift.y + hem, here.x + lift.x))
		_grid(triangles, first, along + 1, ACROSS, face < 0.0)
	return add(parent, smooth(points, triangles), at, look)


## Cloth that hangs down in pleats, like a curtain. `at` is the middle of its top edge.
static func pleats(parent: Node3D, wide: float, tall: float, at: Vector3, look: Variant, deep := 0.035) -> MeshInstance3D:
	const ROWS := 7
	var columns := maxi(9, int(wide / 0.02))
	var bumps := FastNoiseLite.new()
	bumps.seed = _dice(at).randi()
	bumps.frequency = 1.5
	var points := PackedVector3Array()
	var triangles := PackedInt32Array()
	for face: float in [1.0, -1.0]:
		var first := points.size()
		for i in ROWS:
			var down := i / (ROWS - 1.0)
			for j in columns:
				var x := (j / (columns - 1.0) - 0.5) * wide
				var turn := x / 0.1 * TAU + bumps.get_noise_2d(x * 2.0, down * 0.5) * 3.0
				points.append(at + Vector3(x * (1.0 + 0.12 * down * bumps.get_noise_1d(down)) + 0.012 * sin(turn * 0.5), -tall * down,
					sin(turn) * deep * lerpf(0.55, 1.0, down) + face * 0.003))
		_grid(triangles, first, ROWS, columns, face < 0.0)
	return add(parent, smooth(points, triangles), Vector3.ZERO, look)


## A smooth body through a row of rings, bottom to top. A ring is [y, half width, half depth, x, z, squareness], where the
## last three may be left out. Squareness 2 is an ellipse, and more is boxier. The ends are closed and rounded.
static func loft(parent: Node3D, rings: Array, at: Vector3, look: Variant, sides := 16, steps := 3) -> MeshInstance3D:
	var known := [rings, sides, steps]
	if not _lofts.has(known):
		_lofts[known] = _work_out_loft(rings, sides, steps)
	return add(parent, _lofts[known], at, look)


static func _work_out_loft(rings: Array, sides: int, steps: int) -> ArrayMesh:
	var full: Array[PackedFloat32Array] = []
	for ring: Array in rings:
		var usual := [0.0, 0.1, 0.1, 0.0, 0.0, 2.0]
		for i in ring.size():
			usual[i] = ring[i]
		full.append(PackedFloat32Array(usual))
	var points := PackedVector3Array()
	var count := 0
	for i in full.size():
		for step in steps if i < full.size() - 1 else 1:
			var here := PackedFloat32Array()
			for k in 6:
				here.append(cubic_interpolate(full[i][k], full[mini(i + 1, full.size() - 1)][k], full[maxi(i - 1, 0)][k],
					full[mini(i + 2, full.size() - 1)][k], step / float(steps)))
			for side in sides:
				var turn := TAU * side / sides
				var c := cos(turn)
				var s := sin(turn)
				points.append(Vector3(here[3] + signf(c) * pow(absf(c), 2.0 / here[5]) * here[1], here[0],
					here[4] + signf(s) * pow(absf(s), 2.0 / here[5]) * here[2]))
			count += 1
	var triangles := PackedInt32Array()
	for i in count - 1:
		for side in sides:
			var a := i * sides + side
			var b := i * sides + (side + 1) % sides
			triangles.append_array([a, b, a + sides, b, b + sides, a + sides])
	for end in 2:
		var middle := points.size()
		var ring := full[0] if end == 0 else full[-1]
		points.append(Vector3(ring[3], ring[0] + (-1.0 if end == 0 else 1.0) * minf(ring[1], ring[2]) * 0.35, ring[4]))
		var first := 0 if end == 0 else (count - 1) * sides
		for side in sides:
			var a := first + side
			var b := first + (side + 1) % sides
			triangles.append_array([a, middle, b] if end == 0 else [a, b, middle])
	return smooth(points, triangles)


## Leaves, as little cards all over some clumps. A clump is [middle, radii, number of cards]. Together they are lit as one
## round crown, and it gets darker inside and underneath.
static func leaves(parent: Node3D, clumps: Array, tint: Color, card: float, dice: RandomNumberGenerator) -> MeshInstance3D:
	var crown := AABB(clumps[0][0], Vector3.ZERO)
	for clump: Array in clumps:
		crown = crown.expand(clump[0] - clump[1]).expand(clump[0] + clump[1])
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var places := PackedVector2Array()
	var triangles := PackedInt32Array()
	for clump: Array in clumps:
		var own := tint * dice.randf_range(0.86, 1.12)
		for i: int in clump[2]:
			var way := Vector3(dice.randfn(), dice.randfn(), dice.randfn()).normalized()
			if way.y < -0.2 and dice.randf() < 0.6:
				way.y = -way.y
			var at: Vector3 = clump[0] + way * clump[1] * dice.randf_range(0.7, 1.05)
			var out: Vector3 = (way + (at - crown.get_center()) / crown.size * 2.0).normalized()
			var facing := (way + Vector3(dice.randfn(), dice.randfn(), dice.randfn()) * 0.45).normalized()
			var frame := Basis.looking_at(facing, Vector3.UP if absf(facing.y) < 0.9 else Vector3.RIGHT).rotated(facing, dice.randf() * TAU)
			frame = frame.scaled(Vector3.ONE * card * dice.randf_range(0.35, 0.6))
			var light := clampf((at.y - crown.position.y) / crown.size.y * 0.65 + 0.35 * (way.y * 0.5 + 0.5), 0.0, 1.0)
			var color := own * lerpf(0.45, 1.08, light)
			color.a = 1.0
			var first := points.size()
			for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
				points.append(at + frame.x * (corner.x * 2.0 - 1.0) + frame.y * (corner.y * 2.0 - 1.0))
				normals.append(out)
				colors.append(color)
				places.append(Vector2(first / 4, i) + corner * 0.998 + Vector2.ONE * 0.001)
			triangles.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = places
	arrays[Mesh.ARRAY_INDEX] = triangles
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return add(parent, mesh, Vector3.ZERO, leaf_look())


static func leaf_look() -> ShaderMaterial:
	if _foliage == null:
		_foliage = ShaderMaterial.new()
		_foliage.shader = FOLIAGE
	return _foliage


## The soft dark patch where something stands on the floor. Without it, things seem to float.
static func contact(parent: Node3D, footprint: Vector2, strength := 0.5) -> MeshInstance3D:
	const SPREAD := 0.16
	if _contact == null:
		_contact = ShaderMaterial.new()
		_contact.shader = CONTACT
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var reach := footprint / 2 + Vector2.ONE * SPREAD
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-reach.x, 0, -reach.y), Vector3(reach.x, 0, -reach.y),
		Vector3(reach.x, 0, reach.y), Vector3(-reach.x, 0, reach.y)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([-reach, Vector2(reach.x, -reach.y), reach, Vector2(-reach.x, reach.y)])
	arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([footprint / 2, footprint / 2, footprint / 2, footprint / 2])
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([Color(0, 0, 0, strength), Color(0, 0, 0, strength), Color(0, 0, 0, strength), Color(0, 0, 0, strength)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var patch := add(parent, mesh, Vector3(0, 0.018, 0), _contact)
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return patch


# ---------- meshes ----------
static var _contact: ShaderMaterial


## Let go of everything that is kept for reuse. Godot 4.5 complains at exit about whatever is still held.
static func forget() -> void:
	_contact = null
	_foliage = null
	_shared_surface = null
	_lofts.clear()
	_corners.clear()
static var _foliage: ShaderMaterial
static var _lofts := {}
static var _corners := {}  # bends per edge -> {directions: the way out for each point, by corner; triangles}


## Every point of a rounded box belongs to one of its eight corners, which are eighths of a ball. Moving those apart
## makes a box of any size, so the points and triangles only have to be worked out once.
static func _soft_box(size: Vector3, radius: float, bends: int) -> ArrayMesh:
	if not _corners.has(bends):
		_corners[bends] = _work_out_corners(bends)
	var known: Dictionary = _corners[bends]
	var inner := size / 2 - Vector3.ONE * radius
	var points := PackedVector3Array()
	for corner in 8:
		var way := Vector3(1 if corner & 1 else -1, 1 if corner & 2 else -1, 1 if corner & 4 else -1)
		points.append_array(Transform3D(Basis.from_scale(Vector3.ONE * radius), inner * way) * known.directions[corner])
	return _mesh(points, known.normals, known.triangles)


static func _work_out_corners(bends: int) -> Dictionary:
	var directions: Array[PackedVector3Array] = []
	for corner in 8:
		directions.append(PackedVector3Array())
	var half := bends + 1
	var faces := []
	for axis in 3:
		for end: int in [-1, 1]:
			var spots: Array[Vector2i] = []
			for i in 2 * half:
				for j in 2 * half:
					var way := Vector3.ZERO
					way[axis] = end
					way[(axis + 1) % 3] = -1 if i < half else 1
					way[(axis + 2) % 3] = -1 if j < half else 1
					var corner := int(way.x > 0) + 2 * int(way.y > 0) + 4 * int(way.z > 0)
					way[(axis + 1) % 3] *= tan(PI / 4 * (half - 1 - i if i < half else i - half) / bends)
					way[(axis + 2) % 3] *= tan(PI / 4 * (half - 1 - j if j < half else j - half) / bends)
					spots.append(Vector2i(corner, directions[corner].size()))
					directions[corner].append(way.normalized())
			faces.append([spots, end])
	var firsts := [0]
	var normals := PackedVector3Array()
	for corner in 8:
		firsts.append(firsts[-1] + directions[corner].size())
		normals.append_array(directions[corner])
	var triangles := PackedInt32Array()
	for face: Array in faces:
		var flat := PackedInt32Array()
		for spot: Vector2i in face[0]:
			flat.append(firsts[spot.x] + spot.y)
		for i in 2 * half - 1:
			for j in 2 * half - 1:
				var a := flat[i * 2 * half + j]
				var b := flat[(i + 1) * 2 * half + j]
				var c := flat[(i + 1) * 2 * half + j + 1]
				var d := flat[i * 2 * half + j + 1]
				triangles.append_array([a, c, b, a, d, c] if face[1] > 0 else [a, b, c, a, c, d])
	return {"directions": directions, "normals": normals, "triangles": triangles}


## The triangles of a sheet of rows x columns points.
static func _grid(triangles: PackedInt32Array, first: int, rows: int, columns: int, turned: bool) -> void:
	for i in rows - 1:
		for j in columns - 1:
			var a := first + i * columns + j
			var b := a + columns
			triangles.append_array([a, b, a + 1, a + 1, b, b + 1] if turned else [a, a + 1, b, a + 1, b + 1, b])


## A mesh whose normals are averaged over the triangles around each point.
static func smooth(points: PackedVector3Array, triangles: PackedInt32Array) -> ArrayMesh:
	var normals := PackedVector3Array()
	normals.resize(points.size())
	for i in range(0, triangles.size(), 3):
		var a := triangles[i]
		var b := triangles[i + 1]
		var c := triangles[i + 2]
		var out := (points[c] - points[a]).cross(points[b] - points[a])
		normals[a] += out
		normals[b] += out
		normals[c] += out
	for i in normals.size():
		normals[i] = normals[i].normalized()
	return _mesh(points, normals, triangles)


static func _mesh(points: PackedVector3Array, normals: PackedVector3Array, triangles: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = triangles
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## The same thing always looks the same, but no two things do.
static func _dice(about: Vector3) -> RandomNumberGenerator:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(about.snappedf(0.001))
	return dice


# ---------- welding ----------
## Weld a node's own parts into one mesh, so they get drawn in one go instead of one by one.
## Leaves, glowing and see-through parts, and those with parts of their own, are left alone.
static func weld(parent: Node3D) -> void:
	var groups := {}  # material -> parts
	for part in parent.get_children():
		if part is MeshInstance3D and part.get_child_count() == 0:
			var look: Material = part.material_override
			if look == leaf_look():
				continue
			if look is ShaderMaterial:
				groups.get_or_add(look, []).append(part)
			elif not look.emission_enabled and look.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
				groups.get_or_add(_surface(), []).append(part)
	for look: Material in groups:
		join(parent, groups[look], look)


static var _shared_surface: ShaderMaterial


## One material for everything that isn't special: the colours and finishes are in the mesh.
static func _surface() -> ShaderMaterial:
	if _shared_surface == null:
		_shared_surface = ShaderMaterial.new()
		_shared_surface.shader = SURFACE
	return _shared_surface


## Make one part out of several.
static func join(parent: Node3D, parts: Array, look: Material) -> void:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var corners := PackedInt32Array()
	var spots := PackedVector3Array()
	for part: MeshInstance3D in parts:
		var arrays := part.mesh.surface_get_arrays(0)
		var first := points.size()
		var count: int = arrays[Mesh.ARRAY_VERTEX].size()
		points.append_array(part.transform * arrays[Mesh.ARRAY_VERTEX])
		normals.append_array(Transform3D(part.basis.inverse().transposed(), Vector3.ZERO) * arrays[Mesh.ARRAY_NORMAL])
		var color := Color.WHITE
		if part.material_override is StandardMaterial3D:
			color = Color(part.material_override.albedo_color, part.material_override.get_meta("finish", PAINT))
		var same := PackedColorArray()
		same.resize(count)
		same.fill(color)
		colors.append_array(same)
		spots.append_array(Transform3D(_along_the_grain(part), Vector3(1.7, 2.9, 4.3) * fmod(first * 0.137, 9.0)) * arrays[Mesh.ARRAY_VERTEX])
		for corner in arrays[Mesh.ARRAY_INDEX]:
			corners.append(first + corner)
		part.free()
	var welded := []
	welded.resize(Mesh.ARRAY_MAX)
	welded[Mesh.ARRAY_VERTEX] = points
	welded[Mesh.ARRAY_NORMAL] = normals
	welded[Mesh.ARRAY_COLOR] = colors
	welded[Mesh.ARRAY_INDEX] = corners
	welded[Mesh.ARRAY_CUSTOM0] = spots.to_byte_array().to_float32_array()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, welded, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	add(parent, mesh, Vector3.ZERO, look)


## Turns a part so that x runs along its longest side, which is the way the grain goes.
static func _along_the_grain(part: MeshInstance3D) -> Basis:
	var size := part.mesh.get_aabb().size * part.scale.abs()
	var turn := Basis.IDENTITY
	if size.y >= size.x and size.y >= size.z:
		turn = Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0))
	elif size.z >= size.x:
		turn = Basis(Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0))
	return turn * Basis.from_scale(part.scale)


static func collide(body: CollisionObject3D, size: Vector3, at: Vector3) -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	var solid := BoxShape3D.new()
	solid.size = size
	shape.shape = solid
	shape.position = at
	body.add_child(shape)
	return shape
