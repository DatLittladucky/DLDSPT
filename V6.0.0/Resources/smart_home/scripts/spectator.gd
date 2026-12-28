extends Node3D
## You, in the house: flying around like a ghost, or walking through it where everybody can see you.

const Person := preload("res://scripts/person.gd")
const Hand := preload("res://scripts/spectator_hand.gd")
const Layers := preload("res://scripts/layers.gd")
const Navigation := preload("res://scripts/navigation.gd")
const Panels := preload("res://scripts/spectator_panel.gd")
const Room := preload("res://scripts/room.gd")
const EYE_HEIGHT := 1.62
const WALK := 1.6            # metres per second
const FLY := 4.5
const HURRY := 2.5           # times faster with Shift
const ARMS_LENGTH := 2.6
const RADIANS_PER_PIXEL := 0.0035

var home: Node3D
var eye: Camera3D
var hand: Node3D
## Your body, while you are walking. Cameras and motion sensors notice it.
var you: CharacterBody3D
var panel: CanvasLayer
var walking := false

var _body: Node3D
var _yaw := 0.0
var _pitch := 0.0
var _looking := false
var _pace := 1.0
var _drift := Vector3.ZERO


## Names of "graphics cards" that are really the processor doing the drawing.
const SOFTWARE := ["llvmpipe", "softpipe", "swiftshader", "software", "basic render"]


func draws_in_software(adapter: String) -> bool:
	return SOFTWARE.any(func(name_part: String) -> bool: return adapter.to_lower().contains(name_part))


## How good your window looks: "low" or "high". Camera pictures are always taken in full quality.
var quality := "high"

const SAVED := "user://graphics.cfg"


func set_quality(name: String, keep := true) -> void:
	quality = name
	var low := name == "low"
	var window := get_viewport()
	window.scaling_3d_scale = 0.75 if low else 1.0
	window.msaa_3d = Viewport.MSAA_DISABLED if low else Viewport.MSAA_2X
	Engine.max_fps = 30 if low else 0
	# Never size the shadow atlas to 0: lamps that still cast shadows then paint everything flat grey.
	get_tree().call_group("sunlit", "set_window_shadows", not low)
	get_tree().call_group("cheapable", "set_cheap", low)
	if keep:
		var file := ConfigFile.new()
		file.set_value("window", "quality", name)
		file.save(SAVED)


func _saved_quality() -> String:
	var file := ConfigFile.new()
	var usual := "low" if draws_in_software(RenderingServer.get_video_adapter_name()) else "high"
	if file.load(SAVED) != OK:
		return usual
	return file.get_value("window", "quality", usual)


func _ready() -> void:
	home = get_parent()
	home.eyes = self
	eye = Camera3D.new()
	eye.fov = 70.0
	eye.near = 0.04
	eye.far = 250.0
	eye.attributes = CameraAttributesPractical.new()
	add_child(eye)
	eye.make_current()
	go_to(Vector3(6.6, 11.5, 17.5), Vector3(6.9, 0, 6.6))
	await home.ready
	set_quality(_saved_quality(), false)
	_build_you()
	hand = Hand.new()
	hand.home = home
	add_child(hand)
	panel = Panels.new()
	panel.home = home
	panel.spectator = self
	add_child(panel)


func _build_you() -> void:
	you = CharacterBody3D.new()
	you.collision_layer = 0
	you.collision_mask = Layers.STRUCTURE | Layers.FURNITURE | Layers.DOORS | Layers.LOOSE
	you.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var shape := CollisionShape3D.new()
	shape.shape = CylinderShape3D.new()
	shape.shape.radius = 0.2
	shape.shape.height = 1.6
	shape.position.y = 0.9
	you.add_child(shape)
	_body = Person.new()
	you.add_child(_body)
	_body.build_person({"skin": Color("d9a27e"), "hair": Color("3b3530"), "shirt": Color("8a8f98"), "trousers": Color("34405a")})
	for part: VisualInstance3D in _body.find_children("*", "VisualInstance3D", true, false):
		part.layers = Layers.SEE_YOUR_BODY
	you.visible = false
	add_child(you)


## Fly to a point and look at another.
func go_to(from: Vector3, at: Vector3) -> void:
	eye.global_position = from
	var way := from.direction_to(at)
	_yaw = atan2(-way.x, -way.z)
	_pitch = asin(way.y)
	_aim()


func _aim() -> void:
	eye.rotation = Vector3(_pitch, _yaw, 0)


## Somewhere to put new things: on the floor in the middle of your view.
func focus() -> Vector3:
	var way := -eye.global_basis.z
	var far := 3.0
	if way.y <= -0.1:
		far = 0.0
		for look in 8:  # the ground may go up and down, so it takes a few tries to find
			var spot := eye.global_position + way * far
			far = clampf(far + (home.ground(spot) - spot.y) / way.y, 0.0, 14.0)
	return (eye.global_position + way * far) * Vector3(1, 0, 1)


func set_walking(on: bool) -> void:
	if on == walking:
		return
	walking = on
	_looking = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE
	you.visible = on
	you.collision_layer = Layers.LIVING if on else 0
	hand.reach = ARMS_LENGTH if on else 100.0
	hand.ignored.assign([you.get_rid()] if on else [])
	if on:
		var ground := eye.global_position if home.room_at(eye.global_position) else focus()
		you.global_position = home.navigation.closest(ground, Navigation.PERSON)
		_pitch = 0.0
	else:
		eye.global_position.y = home.ground(eye.global_position) + 2.2
	_aim()


# ---------- mouse and keyboard ----------
func _unhandled_input(event: InputEvent) -> void:
	if hand == null:
		return
	if event is InputEventMouseMotion:
		if walking or _looking:
			_yaw -= event.relative.x * RADIANS_PER_PIXEL
			_pitch = clampf(_pitch - event.relative.y * RADIANS_PER_PIXEL, -1.5, 1.5)
			_aim()
	elif event is InputEventMouseButton:
		_on_mouse_button(event.button_index, event.pressed)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_F:
				set_walking(not walking)
			KEY_ESCAPE:
				set_walking(false)
			KEY_TAB:
				panel.visible = not panel.visible
			KEY_DELETE, KEY_BACKSPACE:
				hand.remove()


func _on_mouse_button(button: MouseButton, pressed: bool) -> void:
	match button:
		MOUSE_BUTTON_LEFT:
			if pressed:
				hand.press()
			else:
				hand.release()
		MOUSE_BUTTON_RIGHT:
			if not walking:
				_looking = pressed
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if pressed else Input.MOUSE_MODE_VISIBLE
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			var way := 1 if button == MOUSE_BUTTON_WHEEL_UP else -1
			if not pressed:
				return
			if hand.held:
				hand.turn(way)
			else:
				_pace = clampf(_pace * pow(1.2, way), 0.2, 5.0)


func _keys(back: Key, forth: Key) -> float:
	return float(Input.is_physical_key_pressed(forth)) - float(Input.is_physical_key_pressed(back))


func _process(delta: float) -> void:
	if panel == null:
		return
	delta /= Engine.time_scale  # you don't get any faster when time does
	var hurry := HURRY if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0
	var steer := Vector3(_keys(KEY_A, KEY_D), 0, _keys(KEY_W, KEY_S)).limit_length()
	if walking:
		_walk(steer * WALK * hurry)
	else:
		var way := eye.global_basis * steer + Vector3.UP * _keys(KEY_Q, KEY_E)
		_drift = _drift.lerp(way * FLY * hurry * _pace, 1.0 - exp(-10.0 * delta))
		eye.global_position = (eye.global_position + _drift * delta).clamp(Vector3(-50, -20, -45), Vector3(60, 40, 55))
		eye.global_position.y = maxf(eye.global_position.y, home.ground(eye.global_position) + 0.2)
	eye.cull_mask = Layers.SEE_HOUSE | Layers.SEE_SMOKE
	if eye.global_position.y < Room.CEILING_HEIGHT:
		eye.cull_mask |= Layers.SEE_CEILINGS
	eye.attributes.exposure_multiplier = lerpf(1.0, 0.6, home.outdoors.daylight())
	_point()


func _walk(speed: Vector3) -> void:
	you.velocity = Basis(Vector3.UP, _yaw) * speed / Engine.time_scale
	you.move_and_slide()
	for i in you.get_slide_collision_count():
		var hit := you.get_slide_collision(i)
		if hit.get_collider() is RigidBody3D:
			hit.get_collider().apply_central_impulse(-hit.get_normal() * 0.25)
	you.global_position.y = home.ground(you.global_position)
	you.rotation.y = _yaw
	_body.walking = you.get_real_velocity().length() * Engine.time_scale
	eye.global_position = you.global_position + Vector3(0, EYE_HEIGHT, 0)


func _point() -> void:
	if walking or _looking:
		hand.point(eye.global_position, -eye.global_basis.z)
	elif get_viewport().gui_get_hovered_control() and hand.held == null:
		hand.point_at_nothing()
	else:
		var mouse := get_viewport().get_mouse_position()
		hand.point(eye.project_ray_origin(mouse), eye.project_ray_normal(mouse))
