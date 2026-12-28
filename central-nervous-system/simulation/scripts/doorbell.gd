@tool
extends "res://scripts/device.gd"
## The button next to the front door. The node sits on the wall, facing +Z.

const Shapes := preload("res://scripts/shapes.gd")
const Layers := preload("res://scripts/layers.gd")

@export var door := "front"


func _ready() -> void:
	Shapes.box(self, Vector3(0.06, 0.14, 0.025), Vector3(0, 0, 0.012), Color("1d1f24"))
	Shapes.tube(self, 0.018, 0.012, Vector3(0, -0.025, 0.027), Shapes.paint(Color("7fc4ff"), 1.5)).rotation.x = PI / 2
	var pad := StaticBody3D.new()
	pad.collision_layer = Layers.TOUCHABLE
	Shapes.collide(pad, Vector3(0.16, 0.2, 0.12), Vector3(0, 0, 0.05))
	add_child(pad)


func touch() -> void:
	reported.emit("doorbell", {"door": door, "room": room}, true)


func touch_does() -> String:
	return "ring it"
