@tool
extends "res://scripts/device.gd"
## A pan, tilt and zoom security camera. It renders a picture only when somebody asks for one.
## The node sits on the wall or ceiling, and its -Z is where the camera looks at pan 0.

const Shapes := preload("res://scripts/shapes.gd")
const Layers := preload("res://scripts/layers.gd")
const LENS := preload("res://shaders/security_camera.gdshader")
const INFRARED := preload("res://shaders/infrared_sky.gdshader")
const PICTURE := Vector2i(960, 540)
## The size of a look that is only to judge the light by.
const PREVIEW := Vector2i(240, 135)
const WIDE_ANGLE := 66.0
const PAN_LIMIT := 170.0
const TILT_LOW := -85.0
const TILT_HIGH := 30.0
const MAX_ZOOM := 6.0
const DEGREES_PER_SECOND := 120.0
## Mean brightness (0 to 1) below which "auto" switches to infrared.
const TOO_DARK := 0.14
## Share of the picture that may be brighter than WHITE (0 to 255) before it closes the shutter. The lens shader
## washes out the colours, so plain white ends up not far above this.
const GLARE := 0.04
const WHITE := 216
const DARKEST_EXPOSURE := 0.1
## How much longer the shutter can stay open than on an ordinary day, and the mean brightness below which it does.
const LONGEST_EXPOSURE := 8.0
## The same where it's really too dark for it, and somebody has turned its night vision off.
const LONGEST_IN_THE_DARK := 4.0
const DIM := 0.36
## The same when it lights the scene itself.
const LONGEST_AT_NIGHT := 4.5
const DIM_AT_NIGHT := 0.31
## Moments before the picture, in seconds, that a moving body still leaves on it.
const SHUTTER := [0.03, 0.0]

var cheap := false
var shadow_size := 4096

@export var id := ""
## Degrees to the right of straight ahead.
@export_range(-170, 170) var pan := 0.0
## Degrees above level.
@export_range(-85, 30) var tilt := -25.0
@export_range(1, 6) var zoom := 1.0
@export_enum("auto", "on", "off") var night_vision := "auto"
## How strong its infrared LEDs are. Outdoors there are no walls to throw the light back, so it takes more of them.
@export var leds := 1.0

## Printed on the picture. The house sets it from its own clock.
var clock := func() -> String: return Time.get_datetime_string_from_system(false, true)

var _aim := Vector3(0, 0, 1)  # where the motors are now: pan, tilt, zoom
var _neck: Node3D
var _head: Node3D
var _recording: StandardMaterial3D
var _screen: SubViewport
var _eye: Camera3D
var _night: Environment
var _filter: ColorRect
var _caption: Label
var _busy := false
var _was_night := false  # how the last picture that chose for itself came out
var _exposure := 1.0
var _right := {false: 1.0, true: 1.0}  # the exposure that was right last time, without and with night vision
var _seed := 0.0


func _ready() -> void:
	_aim = Vector3(pan, tilt, zoom)
	_build_body()
	if not Engine.is_editor_hint():
		_build_eye()
	_point()


func _build_body() -> void:
	Shapes.tube(self, 0.06, 0.05, Vector3(0, 0.1, 0), Color("dcdcdc"))
	_neck = Node3D.new()
	add_child(_neck)
	Shapes.tube(_neck, 0.02, 0.1, Vector3(0, 0.05, 0), Color("dcdcdc"))
	_head = Node3D.new()
	_neck.add_child(_head)
	Shapes.box(_head, Vector3(0.09, 0.09, 0.17), Vector3(0, 0, 0), Color("f2f2f2"))
	Shapes.tube(_head, 0.036, 0.03, Vector3(0, 0, -0.095), Color("0d0e12")).rotation.x = PI / 2
	Shapes.weld(_head)
	_recording = Shapes.paint(Color("2f6fff"), 1.5)
	Shapes.ball(_head, 0.008, Vector3(0.032, 0.034, -0.088), _recording)


func _build_eye() -> void:
	_screen = SubViewport.new()
	_screen.size = PICTURE
	_screen.msaa_3d = Viewport.MSAA_2X
	add_to_group("cheapable")
	_screen.positional_shadow_atlas_size = 0
	_screen.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_screen)
	_eye = Camera3D.new()
	_eye.near = 0.03
	_eye.far = 200.0
	_screen.add_child(_eye)
	_eye.current = true

	var light := ShaderMaterial.new()
	light.shader = INFRARED
	_night = Environment.new()
	_night.background_mode = Environment.BG_SKY
	_night.sky = Sky.new()
	_night.sky.sky_material = light
	_night.sky.radiance_size = Sky.RADIANCE_SIZE_64
	_night.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_night.background_energy_multiplier = leds
	light.set_shader_parameter("leds", leds)
	_night.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_night.fog_enabled = true
	_night.fog_light_color = Color.BLACK
	_night.fog_density = 0.07 + 0.012 * (leds - 1.0)
	_night.fog_sky_affect = 0.0

	var paper := CanvasLayer.new()
	_screen.add_child(paper)
	_filter = ColorRect.new()
	_filter.size = PICTURE
	_filter.material = ShaderMaterial.new()
	_filter.material.shader = LENS
	paper.add_child(_filter)
	_caption = Label.new()
	_caption.position = Vector2(12, 6)
	_caption.add_theme_font_size_override("font_size", 22)
	_caption.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	_caption.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_caption.add_theme_constant_override("outline_size", 7)
	paper.add_child(_caption)


## For slow computers: the same size of picture, with rougher edges and shadows. Smoothing the edges costs as much as
## all the rest of an outdoor picture, and at this size the lens hides most of them anyway.
func set_cheap(on: bool) -> void:
	cheap = on
	shadow_size = 1024 if on else 4096
	_screen.msaa_3d = Viewport.MSAA_DISABLED if on else Viewport.MSAA_2X


func status() -> Dictionary:
	return {"camera": id, "room": room, "online": mains, "pan": roundf(pan), "tilt": roundf(tilt),
		"zoom": snappedf(zoom, 0.1), "night_vision": night_vision}


## Turn towards whatever isn't null, and wait for the motors.
func aim(new_pan: Variant, new_tilt: Variant, new_zoom: Variant) -> String:
	if not mains:
		return "The %s camera is offline." % id
	if new_pan != null:
		pan = clampf(new_pan, -PAN_LIMIT, PAN_LIMIT)
	if new_tilt != null:
		tilt = clampf(new_tilt, TILT_LOW, TILT_HIGH)
	if new_zoom != null:
		zoom = clampf(new_zoom, 1.0, MAX_ZOOM)
	while not _aim.is_equal_approx(Vector3(pan, tilt, zoom)):
		await get_tree().process_frame
	return ""


func save() -> Dictionary:
	return {"pan": pan, "tilt": tilt, "zoom": zoom, "night_vision": night_vision}


func put_back(saved: Dictionary) -> void:
	pan = saved.pan
	tilt = saved.tilt
	zoom = saved.zoom
	night_vision = saved.night_vision
	_aim = Vector3(pan, tilt, zoom)


func _process(delta: float) -> void:
	var turn := DEGREES_PER_SECOND * delta
	_aim.x = move_toward(_aim.x, pan, turn)
	_aim.y = move_toward(_aim.y, tilt, turn)
	_aim.z = move_toward(_aim.z, zoom, delta * 6.0)
	_point()


func _point() -> void:
	_neck.rotation_degrees.y = -_aim.x
	_head.rotation_degrees.x = _aim.y


## Whether somebody of ordinary height standing there would show in the picture, at least in part.
func sees(place: Vector3) -> bool:
	_aim_eye()
	var space := _eye.get_world_3d().direct_space_state
	return [1.9, 1.2, 0.5].any(func(high: float) -> bool:
		var point := place + Vector3.UP * high
		return _eye.is_position_in_frustum(point) and space.intersect_ray(PhysicsRayQueryParameters3D.create(_eye.global_position, point, Layers.STRUCTURE | Layers.DOORS)).is_empty())


## Who is walking about where this camera can see them.
func movers() -> Array:
	_aim_eye()
	var space := _eye.get_world_3d().direct_space_state
	var about := get_tree().get_nodes_in_group("living") + get_tree().get_nodes_in_group("blurs")
	return about.filter(func(being: Node3D) -> bool:
		if not being.visible:
			return false
		var upright: bool = not being.has_method("is_person") or being.is_person()
		var middle := being.global_position + Vector3.UP * (0.9 if upright else 0.25)
		if being._body.walking <= 0.05 or not _eye.is_position_in_frustum(middle):
			return false
		return space.intersect_ray(PhysicsRayQueryParameters3D.create(_eye.global_position, middle, Layers.STRUCTURE | Layers.DOORS)).is_empty())


## The tint of a cheap sensor's white balance: every camera is off in its own way, and it wanders.
func cast(seconds: float) -> Color:
	var own := hash(id)
	var warm := (own % 97 / 96.0 - 0.5) * 0.04 + 0.015 * sin(seconds / (700.0 + own % 300) + own % 7) + 0.005 * sin(seconds / 190.0 + own % 5)
	return Color(1.0 + warm, 1.0 + 0.012 * sin(seconds / 500.0 + own % 11), 1.0 - warm)


## The average of two pictures. Byte by byte in a script takes as long as drawing one of them, so they are laid out as the
## two rows of a very wide image, which the engine then squashes into one.
func blend(images: Array[Image]) -> Image:
	var rows := images[0].get_data()
	var bytes := rows.size()
	rows.append_array(images[1].get_data())
	var both := Image.create_from_data(bytes, 2, false, Image.FORMAT_L8, rows)
	both.resize(bytes, 1, Image.INTERPOLATE_BILINEAR)
	return Image.create_from_data(images[0].get_width(), images[0].get_height(), false, images[0].get_format(), both.get_data())


## Expose as long as the shutter is open, with whoever moves a little further back each time.
func _smear(night: bool, moving: Array) -> Image:
	var images: Array[Image] = []
	var exposure := _exposure
	for back: float in SHUTTER:
		_put_back(moving, back)
		images.append(await _expose(night, exposure))
	_put_back(moving, 0.0)
	return blend(images)


## Move everybody to where they were this many seconds ago. Some may be gone by now, and a loop over them can't say
## that they are bodies, because Godot stops at the first one that no longer exists.
func _put_back(moving: Array, seconds: float) -> void:
	for being in moving:
		if is_instance_valid(being):
			being._body.position.z = being._body.walking * seconds


## Take a picture. Returns {image, night_vision, moving}, or {error}. `mode` overrides the night vision setting.
func snapshot(mode: String) -> Dictionary:
	while _busy:
		await get_tree().process_frame
	if not mains:
		return {"error": "The %s camera is offline." % id}
	_busy = true
	_recording.albedo_color = Color.RED
	_recording.emission = Color.RED
	_seed = randf() * 100.0
	var night := mode == "on"
	_exposure = _right[night]
	var image: Image
	# After a night picture it is likely still night, so a small look by day is enough to make sure.
	if mode == "auto" and _was_night:
		_resize(PREVIEW)
		night = is_too_dark(_mean_light(await _expose(false, _right[false])), _right[false])
		_resize(PICTURE)
		_exposure = _right[night]
	image = await _expose(night, _exposure)
	if mode == "auto":
		if not night and is_too_dark(_mean_light(image), _exposure):
			night = true
			_exposure = _right[night]
			image = await _expose(night, _exposure)
		_was_night = night
	image = await _settle(image, night)
	var moving := movers()
	if moving:
		image = await _smear(night, moving)
	_recording.albedo_color = Color("2f6fff")
	_recording.emission = Color("2f6fff")
	_busy = false
	get_tree().call_group.call_deferred("shy", "photographed", self)
	return {"image": image, "night_vision": night, "moving": not moving.is_empty()}


## What to try after a picture this bright (0 to 1) with highlights like these (0 to 255): long enough that it isn't dim,
## but never so long that the bright spots turn plain white. Twice the light makes a picture about 1.37 times as bright.
static func next_exposure(mean: float, highlights: int, exposure: float, night := false) -> float:
	var enough := exposure * pow((DIM_AT_NIGHT if night else DIM) / maxf(mean, 0.01), 2.2)
	var too_much := exposure * (0.6 if highlights > WHITE + 8 else pow((WHITE - 2.0) / maxf(highlights, 1.0), 2.2))
	var longest := LONGEST_AT_NIGHT if night else (LONGEST_IN_THE_DARK if is_too_dark(mean, exposure) else LONGEST_EXPOSURE)
	return clampf(minf(maxf(1.0, enough), too_much), DARKEST_EXPOSURE, longest)


## Whether it's so dark that only night vision helps, whatever the exposure has made of it.
static func is_too_dark(mean: float, exposure: float) -> bool:
	return mean / pow(exposure, 0.4545) < TOO_DARK


## Look again until the light is right, then take it. The next picture starts from there, so most of them take one go.
func _settle(image: Image, night: bool) -> Image:
	var first := _exposure
	var look := image
	for attempt in 6:
		var better := next_exposure(_mean_light(look), _highlights(look), _exposure, night)
		if absf(better / _exposure - 1.0) < 0.06:
			break
		_exposure = better
		_resize(PREVIEW)
		look = await _expose(night, better)
	_resize(PICTURE)
	_right[night] = _exposure
	return image if _exposure == first else await _expose(night, _exposure)


func _resize(size: Vector2i) -> void:
	_screen.size = size
	_filter.size = size


func _aim_eye() -> void:
	_eye.global_transform = _head.global_transform.translated_local(Vector3(0, 0, -0.12))
	_eye.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(WIDE_ANGLE) / 2.0) / _aim.z))


## Get ready for a picture.
func _tune(night: bool, exposure: float) -> void:
	_aim_eye()
	_eye.cull_mask = _eye.cull_mask | Layers.SEE_INFRARED if night else _eye.cull_mask & ~Layers.SEE_INFRARED
	_eye.environment = _night if night else null
	var world := _eye.get_world_3d().environment
	if not night and world and not is_equal_approx(exposure, world.tonemap_exposure):
		_eye.environment = world.duplicate()
	if _eye.environment:
		_eye.environment.tonemap_exposure = exposure
	_night.sky.sky_material.set_shader_parameter("toward_camera", _eye.global_basis.z + Vector3(0, 0.35, 0))
	_filter.material.set_shader_parameter("infrared", night)
	_filter.material.set_shader_parameter("noise_seed", _seed)
	var tint := cast(Time.get_ticks_msec() / 1000.0)
	_filter.material.set_shader_parameter("cast", Vector3(tint.r, tint.g, tint.b))
	_caption.text = "%s   %s%s" % [id.to_upper().replace("_", " "), clock.call(), "   IR" if night else ""]


## Shadows, and trees that are as detailed as it can see, but only while it takes a picture.
func _everything_sharp(on: bool) -> void:
	get_tree().call_group("sunlit", "for_picture", on, room if cheap and on else "", _aim.z)


func _expose(night: bool, exposure: float) -> Image:
	_tune(night, exposure)
	# Sharp shadow maps are big, so each camera only holds them while it needs them.
	_screen.positional_shadow_atlas_size = shadow_size
	_everything_sharp(true)
	# Redrawing your window in the same frame doubles the work, so on a slow computer it holds still for it.
	var window := get_tree().root.get_viewport_rid()
	if cheap:
		RenderingServer.viewport_set_update_mode(window, RenderingServer.VIEWPORT_UPDATE_DISABLED)
	_screen.render_target_update_mode = SubViewport.UPDATE_ONCE
	if DisplayServer.window_can_draw():
		await RenderingServer.frame_post_draw
	else:
		RenderingServer.force_draw(false)  # minimised: nothing gets drawn unless we insist
	_screen.positional_shadow_atlas_size = 0
	_everything_sharp(false)
	if cheap:
		RenderingServer.viewport_set_update_mode(window, RenderingServer.VIEWPORT_UPDATE_WHEN_VISIBLE)
	return _screen.get_texture().get_image()


## The picture's brightness, boiled down to 64 x 36 values from 0 to 255.
func _meter(image: Image) -> PackedByteArray:
	var small: Image = image.duplicate()
	small.convert(Image.FORMAT_L8)
	small.resize(64, 36, Image.INTERPOLATE_TRILINEAR)
	return small.get_data()


func _mean_light(image: Image) -> float:
	var values := _meter(image)
	var sum := 0
	for value in values:
		sum += value
	return sum / (255.0 * values.size())


## What the brightest GLARE of the picture starts at, 0 to 255.
func _highlights(image: Image) -> int:
	var values := _meter(image)
	values.sort()
	return values[int(values.size() * (1.0 - GLARE))]
