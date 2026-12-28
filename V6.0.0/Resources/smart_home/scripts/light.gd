@tool
extends "res://scripts/device.gd"
## A light with a smart bulb: on or off, brightness, and how warm it looks.

const Shapes := preload("res://scripts/shapes.gd")
const Layers := preload("res://scripts/layers.gd")
const WARMEST := 2200
const COOLEST := 6500

@export var id := "ceiling"
@export_enum("ceiling", "table_lamp", "floor_lamp", "lantern") var style := "ceiling"
@export var on := false
@export_range(1, 100) var brightness := 80
@export_range(2200, 6500) var kelvin := 2700
@export var reach := 6.5

var _window_shadows := true
var _bulb: OmniLight3D
var _bounce: OmniLight3D  # a hint of the light that walls and floors would throw back
var _glass: StandardMaterial3D
var _level := 0.0


func _ready() -> void:
	_glass = Shapes.paint(Color("fff4e0"))
	_glass.emission_enabled = true
	_bulb = OmniLight3D.new()
	_bulb.shadow_enabled = _window_shadows
	add_to_group("sunlit")
	_bulb.shadow_bias = 0.05
	_bulb.omni_range = reach
	_bulb.omni_attenuation = 1.1
	_bulb.light_cull_mask &= ~Layers.SEE_SMOKE  # smoke right next to a bulb would turn plain white
	add_child(_bulb)
	_bounce = OmniLight3D.new()
	_bounce.omni_range = reach * 0.8
	_bounce.light_specular = 0.0
	_bulb.add_child(_bounce)
	call("_build_" + style)
	var switch := StaticBody3D.new()
	switch.collision_layer = Layers.TOUCHABLE
	Shapes.collide(switch, Vector3(0.45, 0.45, 0.45), _bulb.position)
	add_child(switch)
	_level = _goal()
	_show_level()


func _lit(part: MeshInstance3D) -> void:
	part.material_override = _glass
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Hangs from the ceiling: put the node at ceiling height.
func _build_ceiling() -> void:
	Shapes.tube(self, 0.09, 0.04, Vector3(0, -0.02, 0), Color("f0ede6"))
	_lit(Shapes.tube(self, 0.19, 0.07, Vector3(0, -0.07, 0), _glass, 0.23))
	_bulb.position.y = -0.22


func _build_table_lamp() -> void:
	Shapes.tube(self, 0.07, 0.03, Vector3(0, 0.015, 0), Color("8c6a3f"))
	Shapes.tube(self, 0.02, 0.22, Vector3(0, 0.13, 0), Color("8c6a3f"))
	_lit(Shapes.tube(self, 0.14, 0.18, Vector3(0, 0.32, 0), _glass, 0.09))
	_bulb.position.y = 0.36


func _build_floor_lamp() -> void:
	Shapes.tube(self, 0.15, 0.03, Vector3(0, 0.015, 0), Color("26272b"))
	Shapes.tube(self, 0.018, 1.45, Vector3(0, 0.75, 0), Color("26272b"))
	_lit(Shapes.tube(self, 0.2, 0.26, Vector3(0, 1.55, 0), _glass, 0.14))
	_bulb.position.y = 1.62


## Sticks out of a wall towards +Z.
func _build_lantern() -> void:
	Shapes.box(self, Vector3(0.1, 0.2, 0.03), Vector3(0, 0, 0.015), Color("1f2024"))
	Shapes.box(self, Vector3(0.16, 0.03, 0.16), Vector3(0, 0.12, 0.11), Color("1f2024"))
	_lit(Shapes.box(self, Vector3(0.12, 0.2, 0.12), Vector3(0, 0, 0.11), _glass))
	_bulb.position = Vector3(0, 0, 0.3)


func status() -> Dictionary:
	return {"room": room, "light": id, "power": on, "brightness": brightness, "color_temp_k": kelvin, "online": mains}


## Change whatever isn't null, then wait for the bulb to get there.
func change(power: Variant, level: Variant, warmth: Variant, who: String) -> String:
	if not mains and who == BY_APP:
		return "The %s %s light isn't responding." % [room, id]
	if level != null:
		brightness = clampi(roundi(level), 1, 100)
		on = true
	if warmth != null:
		kelvin = clampi(roundi(warmth), WARMEST, COOLEST)
	if power != null:
		on = power
	_show_level()
	reported.emit("light_changed", {"room": room, "light": id, "power": on, "brightness": brightness, "by": who}, false)
	while _level != _goal():
		await get_tree().process_frame
	return ""


## Whether it is giving any light at the moment.
func is_lit() -> bool:
	return _level > 0.0


func save() -> Dictionary:
	return {"on": on, "brightness": brightness, "kelvin": kelvin}


func put_back(saved: Dictionary) -> void:
	on = saved.on
	brightness = int(saved.brightness)
	kelvin = int(saved.kelvin)
	_level = _goal()
	_show_level()


func touch() -> void:
	change(not on, null, null, BY_HAND)


func touch_does() -> String:
	return "switch it on or off"


func _goal() -> float:
	return brightness / 100.0 if on and mains else 0.0


func _process(delta: float) -> void:
	if _level != _goal():
		_level = move_toward(_level, _goal(), delta * 4.0)
		_show_level()


func _show_level() -> void:
	var tint := _tint()
	_bulb.visible = _level > 0.0
	_bulb.light_color = tint
	_bulb.light_energy = _level * 1.5
	_bounce.light_color = tint
	_bounce.light_energy = _level * 0.55
	_glass.emission = tint
	_glass.emission_energy_multiplier = _level * 1.6


func _tint() -> Color:
	var stops := {2200: Color("ffb46e"), 2700: Color("ffd9ac"), 4000: Color("fff1e0"), 6500: Color("dfeaff")}
	var below := WARMEST
	for stop: int in stops:
		if kelvin <= stop:
			return stops[below].lerp(stops[stop], inverse_lerp(below, stop, kelvin) if stop > below else 0.0)
		below = stop
	return stops[COOLEST]


func set_window_shadows(on: bool) -> void:
	_window_shadows = on
	_bulb.shadow_enabled = on


## `only` names the one room whose lamps need shadows, or is empty for all of them.
func for_picture(taking: bool, only := "", _zoom := 1.0) -> void:
	_bulb.shadow_enabled = _window_shadows or (taking and only in ["", room])
