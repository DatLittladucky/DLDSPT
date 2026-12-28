extends "res://tests/house_test.gd"
## How the cameras behave like the cheap things they are.


func _walker(at: Vector3, speed: float) -> Node3D:
	var person: Node3D = home.welcome("person", "Walker", at)
	person.obedient = true
	await seconds(0.1)
	person._body.walking = speed
	return person


func test_only_movement_the_camera_can_see_counts() -> void:
	var camera: Node = home.camera("living_room")
	var standing := await _walker(Vector3(4, 0, 9), 0.0)
	equal(camera.movers().size(), 0, "somebody standing still")
	standing._body.walking = 1.2
	equal(camera.movers(), [standing], "somebody walking")
	await _walker(Vector3(11, 0, 11), 1.2)  # in the kitchen, behind the wall
	equal(camera.movers(), [standing], "somebody behind a wall")


func test_white_balance_is_a_little_off_and_wanders() -> void:
	var seen := {}
	for camera: Node in home.cameras():
		var cast: Color = camera.cast(1000.0)
		seen[cast.to_html(false)] = true
		for channel: float in [cast.r, cast.g, cast.b]:
			check(absf(channel - 1.0) < 0.09, "%s tints too much: %s" % [camera.id, cast])
		check(absf(camera.cast(1001.0).r - cast.r) < 0.002, "%s jumps" % camera.id)
		var far := 0.0
		for minute in 60:
			far = maxf(far, absf(camera.cast(1000.0 + minute * 60.0).r - cast.r))
		check(far > 0.01, "%s never changes: %.4f" % [camera.id, far])
	check(seen.size() >= 4, "cameras should not all match: %s" % [seen.keys()])


func test_pictures_of_movement_are_squeezed_harder() -> void:
	check(home.picture_quality(true) < home.picture_quality(false) - 0.1, "moving pictures should be blockier")


func test_blur_is_the_average_of_the_exposures() -> void:
	var images: Array[Image] = []
	for tone: float in [0.0, 0.0, 0.6]:
		var image := Image.create(4, 4, false, Image.FORMAT_RGB8)
		image.fill(Color(tone, tone, tone))
		images.append(image)
	check(absf(home.camera("hall").blend(images).get_pixel(2, 2).r - 0.2) < 0.01, "blend")
