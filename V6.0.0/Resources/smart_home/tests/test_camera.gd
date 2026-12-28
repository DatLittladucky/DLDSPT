extends "res://tests/house_test.gd"
## How the cameras behave like the cheap things they are.

const Layers := preload("res://scripts/layers.gd")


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
	for tone: float in [0.2, 0.6]:
		var image := Image.create(960, 540, false, Image.FORMAT_RGB8)
		image.fill(Color(tone, tone * 0.5, 0.0))
		image.set_pixel(959, 539, Color(tone, tone, tone))
		images.append(image)
	var camera: Node = home.camera("hall")
	var started := Time.get_ticks_usec()
	var mixed: Image = camera.blend(images)
	var took := (Time.get_ticks_usec() - started) / 1000.0
	equal(mixed.get_size(), Vector2i(960, 540), "size")
	for at: Array in [[Vector2i(2, 2), Color(0.4, 0.2, 0.0)], [Vector2i(959, 539), Color(0.4, 0.4, 0.4)]]:
		var got := mixed.get_pixelv(at[0])
		check(absf(got.r - at[1].r) < 0.01 and absf(got.g - at[1].g) < 0.01 and absf(got.b - at[1].b) < 0.01, "blend at %s: %s" % [at[0], got])
	check(took < 40.0, "mixing them took %.0f ms" % took)


## A camera that only notes how big each look was, at a scene of a given brightness.
class Metered:
	extends "res://scripts/security_camera.gd"
	var light := 0.3
	var looks: Array[Vector2i] = []

	func _expose(night: bool, exposure: float) -> Image:
		looks.append(_screen.size)
		await get_tree().process_frame
		var tone := pow(minf((0.25 if night else light) * exposure, 1.0), 0.4545)
		var image := Image.create(64, 36, false, Image.FORMAT_RGB8)
		image.fill(Color(tone, tone, tone))
		return image

	func full() -> int:
		return looks.count(PICTURE)


func test_the_light_is_judged_on_small_looks_and_only_the_picture_is_full_size() -> void:
	var camera := Metered.new()
	camera.id = "metered"
	home.add_child(camera)
	camera.light = 0.04  # dim, so the shutter has to be found
	await camera.snapshot("auto")
	check(camera.full() <= 2, "%d full-size looks by day: %s" % [camera.full(), camera.looks])
	check(camera.looks.size() > camera.full(), "no small looks: %s" % [camera.looks])
	equal(camera.looks[-1], camera.PICTURE, "the picture itself")
	camera.light = 0.0005  # night
	await camera.snapshot("auto")
	camera.looks.clear()
	var shot: Dictionary = await camera.snapshot("auto")
	check(shot.night_vision, "infrared")
	equal(camera.full(), 1, "full-size looks for another picture in the dark: %s" % [camera.looks])
	camera.light = 0.3  # morning
	shot = await camera.snapshot("auto")
	check(not shot.night_vision, "day again")
	equal(camera.looks[-1], camera.PICTURE, "the picture itself")
	camera.free()


## A scene with so much light on it, on average and where it is brightest, as the sensor shows it.
func _seen(mean: float, bright: float, exposure: float) -> Array:
	return [pow(minf(mean * exposure, 1.0), 0.4545), int(228.0 * pow(minf(bright * exposure, 1.0), 0.4545))]


func test_the_shutter_opens_when_it_is_dim_and_never_more_than_it_has_to() -> void:
	var camera: Node3D = home.camera("porch")
	for scene: Array in [[0.03, 0.12, "a gloomy wood"], [0.2, 0.6, "an ordinary day"], [0.05, 0.75, "dark, with a bright sky"], [0.004, 0.01, "nearly night"]]:
		var exposure := 1.0
		for picture in 5:
			var seen := _seen(scene[0], scene[1], exposure)
			exposure = camera.next_exposure(seen[0], seen[1], exposure)
		var seen := _seen(scene[0], scene[1], exposure)
		var again: float = camera.next_exposure(seen[0], seen[1], exposure)
		check(absf(again / exposure - 1.0) < 0.05, "%s: it can't make up its mind, %.2f then %.2f" % [scene[2], exposure, again])
		var longest: float = camera.LONGEST_IN_THE_DARK if camera.is_too_dark(seen[0], exposure) else camera.LONGEST_EXPOSURE
		check(exposure <= longest, "%s: %.2f is longer than it can stay open" % [scene[2], exposure])
		check(seen[1] <= camera.WHITE + 2, "%s: the bright parts are plain white" % scene[2])
		check(seen[0] > camera.DIM - 0.03 or exposure > longest * 0.95 or seen[1] > camera.WHITE - 8, "%s: still dim at %.2f, mean %.2f" % [scene[2], exposure, seen[0]])
		if scene[2] == "an ordinary day":
			equal(exposure, 1.0, "with enough light it stays as it was")


func test_nothing_is_too_light_for_night_vision_and_too_dark_without_it() -> void:
	var camera: Node3D = home.camera("porch")
	var dimmest: float = camera.TOO_DARK * pow(camera.LONGEST_EXPOSURE, 0.4545)
	check(dimmest > camera.DIM - 0.02, "at its longest exposure a gloomy wood is still dim: %.2f" % dimmest)


func test_without_night_vision_the_dark_stays_dark() -> void:
	var camera: Node3D = home.camera("porch")
	var exposure := 1.0
	for picture in 6:
		var seen := _seen(0.006, 0.03, exposure)
		exposure = camera.next_exposure(seen[0], seen[1], exposure)
	check(exposure <= 4.5, "it can see in the dark at %.1f" % exposure)


func test_a_long_exposure_does_not_hide_that_it_is_dark() -> void:
	var camera: Node3D = home.camera("porch")
	for exposure: float in [0.5, 1.0, 3.0]:
		check(camera.is_too_dark(_seen(0.008, 0.03, exposure)[0], exposure), "should use its night vision at %.1f" % exposure)
		check(not camera.is_too_dark(_seen(0.03, 0.1, exposure)[0], exposure), "no need for night vision at %.1f" % exposure)


func test_night_vision_turns_itself_up_but_not_in_a_room_it_lights_well() -> void:
	var camera: Node3D = home.camera("porch")
	var exposure := 1.0
	for picture in 5:
		var seen := _seen(0.02, 0.1, exposure)
		exposure = camera.next_exposure(seen[0], seen[1], exposure, true)
	check(exposure > 1.5 and exposure <= camera.LONGEST_AT_NIGHT, "still black among the trees: %.2f" % exposure)
	var room := _seen(0.08, 0.5, 1.0)
	equal(camera.next_exposure(room[0], room[1], 1.0, true), 1.0, "a room is bright enough")


func test_only_night_vision_sees_things_the_way_infrared_does() -> void:
	var camera: Node3D = home.camera("porch")
	for night: bool in [true, false, true]:
		camera._tune(night, 1.0)
		equal(camera._eye.cull_mask & Layers.SEE_INFRARED != 0, night, "infrared, at night %s" % night)
	check(home.get_node("Spectator").eye.cull_mask & Layers.SEE_INFRARED == 0, "your own eyes don't")
	var any := Camera3D.new()
	check(any.cull_mask & Layers.SEE_INFRARED == 0, "nor does any other camera, like the one in the editor")
	any.free()
	var code: String = load("res://shaders/infrared.gdshaderinc").code
	check("SEES_INFRARED = %du;" % Layers.SEE_INFRARED in code, "the shaders look for another layer")


func test_how_bright_your_window_is_does_not_change_the_pictures() -> void:
	var camera: Node3D = home.camera("porch")
	var world: Environment = camera._eye.get_world_3d().environment
	var was := world.tonemap_exposure
	for exposure: float in [1.0, 2.0]:
		world.tonemap_exposure = 2.0
		camera._tune(false, exposure)
		var used: Environment = camera._eye.environment if camera._eye.environment else world
		equal(used.tonemap_exposure, exposure, "exposure")
	world.tonemap_exposure = was


## A camera that needs no screen, and where somebody disappears as soon as it has seen them move.
class Quick extends "res://scripts/security_camera.gd":
	var leaving: Node3D
	var _seen := false

	func movers() -> Array:
		_seen = leaving != null
		return [leaving] if leaving else []

	func _expose(_night: bool, _exposure: float) -> Image:
		await get_tree().process_frame
		if _seen and leaving:
			leaving.free()
			leaving = null
		return Image.create_empty(16, 9, false, Image.FORMAT_RGB8)


func test_somebody_leaving_during_a_picture_does_not_break_the_camera() -> void:
	var camera := Quick.new()
	camera.id = "quick"
	home.add_child(camera)
	camera.leaving = home.welcome("person", "Guest", Vector3(-4, 0, 4))
	var taken := []
	var take := func() -> void: taken.append(await camera.snapshot("off"))
	take.call()
	await until(func() -> bool: return taken.size() == 1, 3.0, "a picture of somebody on their way out")
	check(camera.leaving == null, "nobody left")
	check(taken[0].get("image") is Image, "there was nothing on it: %s" % taken[0])
	camera.free()
