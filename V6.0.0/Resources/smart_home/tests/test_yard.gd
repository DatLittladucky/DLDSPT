extends "res://tests/house_test.gd"
## What there is to see outside.

const Yard := preload("res://scripts/yard.gd")
const Shapes := preload("res://scripts/shapes.gd")
const WINTER := "2026-12-28T12:00:00"
const SUMMER := "2026-07-15T12:00:00"


func _boxes_outside() -> Array[AABB]:
	var boxes: Array[AABB] = []
	for thing: VisualInstance3D in home.get_node("Yard").find_children("*", "VisualInstance3D", true, false):
		if not thing is Light3D:
			boxes.append(thing.global_transform * thing.get_aabb())
	return boxes


## The share of the view out of a window that has more in it than lawn, seen from where a camera would hang.
func _filled(wall: Node3D, window: Vector4, boxes: Array[AABB]) -> float:
	var out := 1.0 if wall.front_outdoors else -1.0
	var eye: Vector3 = wall.to_global(Vector3((window.x + window.y) / 2, 2.35, -4.0 * out))
	var filled := 0
	for across in 5:
		for up in 3:
			var pane: Vector3 = wall.to_global(Vector3(lerpf(window.x, window.y, (across + 0.5) / 5), lerpf(window.z, window.w, (up + 0.5) / 3), 0.0))
			var way := (pane - eye).normalized()
			var reach := minf(45.0, eye.y / maxf(-way.y, 0.001))  # as far as the ground
			if boxes.any(func(box: AABB) -> bool: return box.intersects_segment(pane, eye + way * reach) != null):
				filled += 1
	return filled / 15.0


func test_every_window_has_a_view() -> void:
	var boxes := _boxes_outside()
	var windows := 0
	for wall: Node3D in get_tree().get_nodes_in_group("walls"):
		for gap: Vector4 in wall.openings:
			if gap.z > 0.0 and wall.front_outdoors != wall.back_outdoors:
				windows += 1
				var share := _filled(wall, gap, boxes)
				check(share >= 0.6, "there is little but lawn outside %s: %.0f %%" % [wall.name, share * 100])
	equal(windows, 9, "windows")


func test_by_day_a_window_is_the_brightest_thing_in_a_room() -> void:
	for hour: float in [12.5, 23.0]:
		home.outdoors.set_weather("cloudy")
		home.outdoors.set_hour(hour)
		var windows := 0
		for wall: Node3D in get_tree().get_nodes_in_group("walls"):
			if wall.front_outdoors != wall.back_outdoors and wall.openings.any(func(gap: Vector4) -> bool: return gap.z > 0.0):
				for part: MeshInstance3D in wall.find_children("*", "MeshInstance3D", true, false):
					var look: Material = part.material_override
					if look is ShaderMaterial and look.shader.resource_path.ends_with("window.gdshader"):
						windows += 1
						equal(look.get_shader_parameter("outside"), 1.0 if wall.front_outdoors else -1.0, "which side of %s is outdoors" % wall.name)
						var veil: float = look.get_shader_parameter("daylight")
						check(veil > 0.4 if hour < 20.0 else veil < 0.02, "%.2f daylight in the windows of %s at %s" % [veil, wall.name, hour])
		check(windows >= 5, "walls with windows: %d" % windows)


func test_street_lights_up_after_dark() -> void:
	var lamps := home.get_node("Yard").find_children("*", "Light3D", true, false)
	check(lamps.size() > 0, "there are no lamps in the street")
	home.outdoors.set_hour(12.0)
	check(lamps.all(func(lamp: Light3D) -> bool: return not lamp.visible), "a street lamp is on at noon")
	home.outdoors.set_hour(22.0)
	check(lamps.all(func(lamp: Light3D) -> bool: return lamp.visible and lamp.light_energy > 0.1), "a street lamp is off at night")


func test_yard_looks_like_an_english_one() -> void:
	var count := {}
	for piece: Node3D in home.get_node("Yard").get_children():
		count[piece.kind] = count.get(piece.kind, 0) + 1
	for kind: String in {"oak": 3, "birch": 4, "bush": 3, "pillar_box": 1}:
		check(count.get(kind, 0) >= {"oak": 3, "birch": 4, "bush": 3, "pillar_box": 1}[kind], "%d of %s" % [count.get(kind, 0), kind])
	for kind: String in ["palm", "palmetto", "hydrant", "mailbox", "air_unit"]:
		equal(count.get(kind, 0), 0, "of " + kind)


func _parts(of: Node) -> Array[Node]:
	return of.find_children("*", "GeometryInstance3D", true, false)


func _has_leaves(plant: Node) -> bool:
	return _parts(plant).any(func(part: GeometryInstance3D) -> bool: return part.material_override == Shapes.leaf_look())


func test_trees_are_bare_in_winter_and_green_in_summer() -> void:
	for kind: String in ["oak", "birch", "grove", "bush", "evergreen"]:
		for day: String in [WINTER, SUMMER]:
			var plant: Node3D = Yard.new()
			plant.name = "Plant"
			plant.kind = kind
			plant.today = Time.get_unix_time_from_datetime_string(day)
			add_child(plant)
			equal(_has_leaves(plant), day == SUMMER or kind in ["bush", "evergreen"], "leaves on a %s on %s" % [kind, day.left(10)])
			check(_parts(plant).size() > 0, "there is no %s at all on %s" % [kind, day.left(10)])
			plant.free()
	for day: String in [WINTER, SUMMER]:
		home.outdoors.get_node("TreeLine").free()
		home.outdoors.tree_line(Time.get_unix_time_from_datetime_string(day))
		equal(_has_leaves(home.outdoors.get_node("TreeLine")), day == SUMMER, "leaves on the horizon on %s" % day.left(10))


func test_no_branch_grows_into_the_house() -> void:
	var inside := AABB(Vector3(0, 0, 0), Vector3(14.0, 3.0, 11.8))
	var trees := 0
	for tree: Node3D in home.get_node("Yard").get_children():
		if tree.kind in ["oak", "birch"]:
			trees += 1
			var wood := 0
			for part: MeshInstance3D in tree.find_children("*", "MeshInstance3D", true, false):
				for i in part.mesh.get_surface_count():
					if part.mesh.surface_get_name(i).begins_with("bark"):
						for at: Vector3 in part.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
							wood += 1
							if inside.has_point(part.global_transform * at):
								check(false, "%s has a branch in the house at %s" % [tree.name, part.global_transform * at])
								return
			check(wood > 500, "%s has hardly any branches: %d" % [tree.name, wood])
	check(trees >= 8, "only %d trees" % trees)


func test_there_are_houses_whichever_way_you_look() -> void:
	var ways := {}
	for piece: Node3D in home.get_node("Yard").get_children():
		if piece.kind in ["neighbour", "row"]:
			for part: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
				for at: Vector3 in part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
					var from_here := part.global_transform * at - Vector3(7, 0, 6)
					if from_here.y > 2.0 and Vector2(from_here.x, from_here.z).length() < 100.0:
						ways[int(fposmod(rad_to_deg(atan2(from_here.z, from_here.x)), 360.0) / 10.0)] = true
	var empty := range(36).filter(func(way: int) -> bool: return not ways.has(way))
	check(empty.size() <= 3, "nothing but fields at %s" % [empty.map(func(way: int) -> int: return way * 10)])
	var glowing := 0
	home.outdoors.set_hour(20.0)
	for piece: Node3D in home.get_node("Yard").get_children():
		if piece.kind == "row":
			for part: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
				if part.material_override is StandardMaterial3D and part.material_override.emission_energy_multiplier > 0.3:
					glowing += part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() / 24
	check(glowing >= 12, "%d lit windows at eight in the evening" % glowing)


func test_rain_and_snow_fall_outside_only() -> void:
	var falling: MultiMeshInstance3D = home.outdoors.get_node("Falling")
	var amounts := {}
	for weather: String in ["clear", "rain", "storm", "snow", "fog"]:
		home.outdoors.set_weather(weather)
		equal(falling.visible, weather in ["rain", "storm", "snow"], "something falls when it's %s" % weather)
		amounts[weather] = falling.multimesh.visible_instance_count
	check(amounts.storm > amounts.rain and amounts.rain > 200, "a storm is wetter than rain: %s" % amounts)
	var dry: Vector4 = falling.material_override.get_shader_parameter("dry")
	for room: Node3D in home.rooms():
		if not room.outdoors:
			var at := room.global_position
			check(at.x > dry.x - 0.01 and at.z > dry.y - 0.01 and at.x + room.size.x < dry.z + 0.01 and at.z + room.size.y < dry.w + 0.01, "it rains in the %s" % room.id)
