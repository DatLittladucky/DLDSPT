extends "res://tests/house_test.gd"
## What there is to see outside.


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
