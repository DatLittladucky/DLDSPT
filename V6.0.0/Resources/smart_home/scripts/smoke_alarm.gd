@tool
extends "res://scripts/device.gd"
## A smoke alarm on the ceiling, with a battery of its own. The node sits at ceiling height.

const Shapes := preload("res://scripts/shapes.gd")
const TRIPS_AT := 0.3
const CLEARS_AT := 0.1

var alarm := false
var _light: StandardMaterial3D
var _time := 0.0


func _ready() -> void:
	Shapes.tube(self, 0.065, 0.035, Vector3(0, -0.02, 0), Color("f7f5f0"), 0.075)
	_light = Shapes.paint(Color("39d353"), 1.0)
	Shapes.ball(self, 0.01, Vector3(0.03, -0.038, 0), _light)


func status() -> Dictionary:
	return {"room": room, "alarm": alarm}


## smoke: 0 for clean air, 1 for thick smoke.
func sniff(smoke: float) -> void:
	if not alarm and smoke > TRIPS_AT:
		alarm = true
		reported.emit("smoke_alarm", {"room": room}, true)
	elif alarm and smoke < CLEARS_AT:
		alarm = false
		reported.emit("smoke_cleared", {"room": room}, true)


func _process(delta: float) -> void:
	_time += delta
	var now := Color("39d353")
	if alarm:
		now = Color("ff2a1f") if fmod(_time, 0.5) < 0.25 else Color("4a0f0c")
	if _light.albedo_color != now:
		_light.albedo_color = now
		_light.emission = now
