@tool
extends Node3D
## A ceiling vent. While the heating or cooling runs, the strip tied to it flutters in the draught.
## The node sits at ceiling height.

const Shapes := preload("res://scripts/shapes.gd")

var _strip: Node3D
var _draught := 0.0
var _goal := 0.0
var _time := 0.0


func _enter_tree() -> void:
	add_to_group("vents")


func _ready() -> void:
	Shapes.box(self, Vector3(0.5, 0.02, 0.25), Vector3(0, -0.01, 0), Color("f3f1ec"))
	for i in 5:
		Shapes.box(self, Vector3(0.44, 0.015, 0.012), Vector3(0, -0.025, -0.08 + i * 0.04), Color("8d9095"))
	Shapes.weld(self)
	_strip = Node3D.new()
	_strip.position = Vector3(0.12, -0.03, 0)
	add_child(_strip)
	Shapes.box(_strip, Vector3(0.012, 0.09, 0.003), Vector3(0, -0.045, 0), Color("c9d2da"))


func blow(running: String) -> void:
	_goal = 0.0 if running == "idle" else 1.0


func _process(delta: float) -> void:
	_draught = move_toward(_draught, _goal, delta * 0.7)
	_time += delta
	_strip.rotation.x = _draught * (0.9 + 0.35 * sin(_time * 11.0))
