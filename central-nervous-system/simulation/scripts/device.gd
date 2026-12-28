@tool
extends Node3D
## Something the home hub knows about. It says what happens to it by emitting `reported`.

signal reported(event: String, data: Dictionary)

@export var room := ""

## Whether the house has electricity. Devices without a battery stop working when it goes.
var mains := true:
	set(value):
		mains = value
		mains_changed()


func _enter_tree() -> void:
	add_to_group("devices")


## What the hub reports about this device.
func status() -> Dictionary:
	return {}


## Somebody in the house used the device by hand.
func touch(_who: String) -> void:
	pass


func mains_changed() -> void:
	pass
