extends Node
## Plans ways through the house and yard from what is really standing in them.

enum {ROBOT, PERSON}

const CELL := 0.2
## The ground that can be walked on.
@export var plot := Rect2(-14, -6, 34, 24)
## Half the width of whoever is walking, and a little to spare.
const CLEARANCE := {ROBOT: 0.21, PERSON: 0.24}
const NOWHERE := Vector2i(-1, -1)
const STEPS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]

var home: Node3D
## Goes up whenever the house has changed, so walkers know to think again.
var version := 0
var _maps := {}
var _seen := 0


## Take another look at the house. Cheap unless something has moved.
func refresh() -> int:
	var facts := []
	for door in home.doors():
		facts.append_array([door.is_open(), door.is_clear(), door.locked])
	for piece: Node3D in get_tree().get_nodes_in_group("furniture"):
		facts.append(piece.global_transform)
	var fingerprint := hash(facts)
	if fingerprint != _seen or version == 0:
		_seen = fingerprint
		version += 1
		_maps = {}
	return version


func _map(who: int) -> AStarGrid2D:
	if not _maps.has(who):
		_maps[who] = _draw(who)
	return _maps[who]


func _draw(who: int) -> AStarGrid2D:
	var map := AStarGrid2D.new()
	map.region = Rect2i(Vector2i.ZERO, Vector2i(plot.size / CELL))
	map.cell_size = Vector2(CELL, CELL)
	map.offset = plot.position + map.cell_size / 2
	map.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	map.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	map.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	map.update()
	var spare: float = CLEARANCE[who]
	for wall in get_tree().get_nodes_in_group("walls"):
		for span: Vector2 in wall.solid_spans:
			_block(map, wall.global_transform, Vector3((span.x + span.y) / 2, 0, 0), Vector2((span.y - span.x) / 2, 0.07), spare)
	for piece in get_tree().get_nodes_in_group("furniture"):
		if piece.in_the_way:
			_block(map, piece.global_transform, Vector3.ZERO, Vector2(piece.size.x, piece.size.z) / 2, spare)
	for door in home.doors():
		var leaf: Transform3D = door.global_transform
		if door.is_clear():
			leaf = leaf.rotated_local(Vector3.UP, deg_to_rad(door.angle * signf(door.swing)))
		elif who == PERSON and not door.locked:
			continue  # they will open it when they get there
		_block(map, leaf, Vector3(door.width / 2, 0, 0), Vector2(door.width / 2, 0.03), spare)
	for thing: Vector3 in home.obstacles():
		_block_round(map, Vector2(thing.x, thing.y), thing.z + spare)
	return map


## Mark everything this close to a point as solid.
func _block_round(map: AStarGrid2D, middle: Vector2, away: float) -> void:
	var low := cell_at(middle - Vector2(away, away)).max(Vector2i.ZERO)
	var high := cell_at(middle + Vector2(away, away)).min(map.region.end - Vector2i.ONE)
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			if _middle_of(Vector2i(x, y)).distance_to(middle) < away:
				map.set_point_solid(Vector2i(x, y))


## Mark a turned rectangle, and `spare` around it, as solid.
func _block(map: AStarGrid2D, frame: Transform3D, offset: Vector3, half: Vector2, spare: float) -> void:
	var middle := _flat(frame * offset)
	var along := _flat(frame.basis.x.normalized())
	var across := _flat(frame.basis.z.normalized())
	var reach := half + Vector2(spare, spare)
	var bounds := along.abs() * reach.x + across.abs() * reach.y
	var low := cell_at(middle - bounds).max(Vector2i.ZERO)
	var high := cell_at(middle + bounds).min(map.region.end - Vector2i.ONE)
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			var away := _middle_of(Vector2i(x, y)) - middle
			if absf(away.dot(along)) < reach.x and absf(away.dot(across)) < reach.y:
				map.set_point_solid(Vector2i(x, y))


func _flat(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)


func cell_at(point: Vector2) -> Vector2i:
	return Vector2i(((point - plot.position) / CELL).floor())


func cell_of(point: Vector3) -> Vector2i:
	return cell_at(_flat(point))


func _middle_of(cell: Vector2i) -> Vector2:
	return plot.position + (Vector2(cell) + Vector2(0.5, 0.5)) * CELL


func point_of(cell: Vector2i) -> Vector3:
	var middle := _middle_of(cell)
	return Vector3(middle.x, 0, middle.y)


func is_free(cell: Vector2i, who: int) -> bool:
	return _is_free(_map(who), cell)


func _is_free(map: AStarGrid2D, cell: Vector2i) -> bool:
	return map.is_in_boundsv(cell) and not map.is_point_solid(cell)


## Somewhere in a room with nothing in the way.
func somewhere(room: Node3D, who: int) -> Vector3:
	refresh()
	var area: Rect2 = room.area().grow(-0.3)
	for attempt in 40:
		var spot := Vector3(randf_range(area.position.x, area.end.x), 0, randf_range(area.position.y, area.end.y))
		if is_free(cell_of(spot), who):
			return spot
	return room.center()


## The closest place to a point where somebody can stand.
func closest(point: Vector3, who: int) -> Vector3:
	refresh()
	var cell := _free_cell(_map(who), point)
	return point if cell == NOWHERE or cell == cell_of(point) else point_of(cell)


## The free cell closest to a point, preferring the same room. Furniture has none of its own.
func _free_cell(map: AStarGrid2D, point: Vector3) -> Vector2i:
	var cell := cell_of(point)
	if _is_free(map, cell):
		return cell
	var room: String = home.room_at(point)
	var best := NOWHERE
	var best_distance := INF
	for x in range(-8, 9):
		for y in range(-8, 9):
			var other := cell + Vector2i(x, y)
			if not _is_free(map, other):
				continue
			var there := point_of(other)
			var distance := there.distance_to(Vector3(point.x, 0, point.z))
			if home.room_at(there) != room:
				distance += 10.0
			if distance < best_distance:
				best_distance = distance
				best = other
	return best


## Corners to walk to, one after the other. Empty if there is no way.
func path(from: Vector3, to: Vector3, who: int) -> PackedVector3Array:
	refresh()
	var map := _map(who)
	var start := _free_cell(map, from)
	var end := _free_cell(map, to)
	if start == NOWHERE or end == NOWHERE:
		return []
	var cells: Array[Vector2i] = map.get_id_path(start, end)
	return _straighten(map, from, cells, {})


## Leave out every point that can be skipped by walking straight on.
func _straighten(map: AStarGrid2D, from: Vector3, cells: Array[Vector2i], avoid: Dictionary) -> PackedVector3Array:
	var way := PackedVector3Array()
	var at := _flat(from)
	var i := 0
	while i < cells.size():
		var last := i
		while last + 1 < cells.size() and _is_clear(map, at, _middle_of(cells[last + 1]), avoid):
			last += 1
		at = _middle_of(cells[last])
		way.append(Vector3(at.x, 0, at.y))
		i = last + 1
	return way


func _is_clear(map: AStarGrid2D, from: Vector2, to: Vector2, avoid: Dictionary) -> bool:
	var pieces := ceili(from.distance_to(to) / 0.06)
	for i in pieces + 1:
		var cell := cell_at(from.lerp(to, float(i) / maxi(pieces, 1)))
		if cell != cell_at(from) and (not _is_free(map, cell) or avoid.has(cell)):
			return false
	return true


## Every cell a robot can get to from here.
func reachable(from: Vector3) -> Dictionary:
	refresh()
	var map := _map(ROBOT)
	var start := _free_cell(map, from)
	var found := {}
	if start == NOWHERE:
		return found
	found[start] = true
	var queue: Array[Vector2i] = [start]
	var next := 0
	while next < queue.size():
		for step in STEPS:
			var cell := queue[next] + step
			if not found.has(cell) and _is_free(map, cell):
				found[cell] = true
				queue.append(cell)
		next += 1
	return found


## The way to the closest of the wanted cells, carrying straight on where there's a choice.
func to_closest(from: Vector3, heading: Vector3, wanted: Dictionary, avoid: Dictionary) -> PackedVector3Array:
	refresh()
	var map := _map(ROBOT)
	var start := _free_cell(map, from)
	if start == NOWHERE:
		return []
	var steps := STEPS.duplicate()
	var ahead := _flat(heading)
	steps.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return ahead.dot(a) > ahead.dot(b))
	var came := {start: start}
	var queue: Array[Vector2i] = [start]
	var next := 0
	while next < queue.size():
		var cell := queue[next]
		next += 1
		if wanted.has(cell):
			var cells: Array[Vector2i] = [cell]
			while came[cell] != cell:
				cell = came[cell]
				cells.push_front(cell)
			return _straighten(map, from, cells, avoid)
		for step: Vector2i in steps:
			var other := cell + step
			if not came.has(other) and not avoid.has(other) and _is_free(map, other):
				came[other] = cell
				queue.append(other)
	return []
