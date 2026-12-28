@tool
extends "res://scripts/device.gd"
## The thermostat on the wall. It only knows the temperature of the room it hangs in.
## The node sits on the wall, facing +Z.

const Shapes := preload("res://scripts/shapes.gd")
const Layers := preload("res://scripts/layers.gd")
const MODES := ["heat", "cool", "auto", "off"]
const LOWEST := 50.0
const HIGHEST := 85.0

@export_range(10, 30) var target := 20.0
@export_enum("heat", "cool", "auto", "off") var mode := "auto"

var home: Node3D
## What the equipment is doing: heating, cooling or idle.
var running := "idle"
var _screen: StandardMaterial3D
var _digits: Label3D


func _ready() -> void:
	Shapes.tube(self, 0.065, 0.025, Vector3(0, 0, 0.012), Color("d9dadc")).rotation.x = PI / 2
	_screen = Shapes.paint(Color("15181f"), 1.0)
	Shapes.tube(self, 0.055, 0.028, Vector3(0, 0, 0.013), _screen).rotation.x = PI / 2
	_digits = Label3D.new()
	_digits.pixel_size = 0.0011
	_digits.font_size = 48
	_digits.position.z = 0.03
	add_child(_digits)
	var pad := StaticBody3D.new()
	pad.collision_layer = Layers.TOUCHABLE
	Shapes.collide(pad, Vector3(0.18, 0.18, 0.08), Vector3(0, 0, 0.03))
	add_child(pad)


func status() -> Dictionary:
	return {"room": room, "temperature_c": roundf(home.climate.temperature(room)), "target_c": target, "mode": mode,
		"running": running, "online": mains}


func adjust(new_target: Variant, new_mode: Variant, who: String) -> String:
	if not mains:
		return "The thermostat isn't responding."
	if new_target != null:
		target = roundf(new_target * 2.0) / 2.0
	if new_mode != null:
		mode = new_mode
	reported.emit("thermostat_changed", {"room": room, "target_c": target, "mode": mode, "by": who}, false)
	_decide()
	return ""


## Pressing it steps through the modes.
func touch() -> void:
	adjust(null, MODES[(MODES.find(mode) + 1) % MODES.size()], BY_HAND)


func touch_does() -> String:
	return "change its mode"


func save() -> Dictionary:
	return {"target": target, "mode": mode}


func put_back(saved: Dictionary) -> void:
	# Houses saved before this one went over to Celsius.
	target = saved.target if saved.target <= 35.0 else roundf((saved.target - 32.0) / 1.8 * 2.0) / 2.0
	mode = saved.mode


func _decide() -> void:
	var here: float = home.climate.temperature(room)
	var want := running
	if not mains or mode == "off":
		want = "idle"
	elif running == "heating":
		want = "heating" if mode in ["heat", "auto"] and here < target + 0.2 else "idle"
	elif running == "cooling":
		want = "cooling" if mode in ["cool", "auto"] and here > target - 0.2 else "idle"
	if want == "idle" and mains:
		# In auto it leaves a wider gap, so heating and cooling don't fight.
		if mode in ["heat", "auto"] and here < target - 0.3:
			want = "heating"
		elif mode in ["cool", "auto"] and here > target + (1.1 if mode == "auto" else 0.3):
			want = "cooling"
	if want != running:
		running = want
		get_tree().call_group("vents", "blow", running)


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_decide()
	_digits.text = "%d°" % roundi(home.climate.temperature(room)) if mains else ""
	var glow: Color = {"heating": Color("d9622b"), "cooling": Color("2b7fd9"), "idle": Color("15181f")}[running]
	_screen.albedo_color = glow
	_screen.emission = glow
