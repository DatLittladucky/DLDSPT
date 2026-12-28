extends Node
## Opens the house at a moment of your choice, for tests that look through its cameras:
##   godot --path simulation res://tests/staged.tscn -- hour=12 weather=clear trouble=delivery speed=3 empty


func _ready() -> void:
	var home: Node3D = load("res://scenes/main.tscn").instantiate()
	add_child(home)
	for arg in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"hour": home.outdoors.set_hour(float(value))
			"weather": home.outdoors.set_weather(value)
			"trouble": home.trouble.start(value)
			"speed": Engine.time_scale = float(value)
			"empty":
				for being in home.living():
					being.free()
