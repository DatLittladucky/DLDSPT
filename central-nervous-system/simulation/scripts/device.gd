@tool
extends Node3D
## Something the home hub knows about. It says what happens to it by emitting `reported`.
## An alert is something somebody should do something about.

signal reported(event: String, data: Dictionary, alert: bool)

## Who did it. A switch can't tell whose finger it was.
const BY_APP := "app"
const BY_HAND := "manual"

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
func touch() -> void:
	pass


## What that does, to finish the sentence "click to ...".
func touch_does() -> String:
	return ""


func mains_changed() -> void:
	pass


## What should still be true the next time the house opens.
func save() -> Dictionary:
	return {}


## Go straight back to what save() returned, without telling anyone.
func put_back(_saved: Dictionary) -> void:
	pass
