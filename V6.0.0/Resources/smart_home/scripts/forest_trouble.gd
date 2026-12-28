extends Node3D
## The one thing that can go wrong in the woods.

const Shapes := preload("res://scripts/shapes.gd")
const Creature := preload("res://scripts/creature.gd")
const KINDS := {"skinwalker": "The Skinwalker"}

var home: Node3D
var creature: Node3D


func _ready() -> void:
	creature = Creature.new()
	add_child(creature)


func start(kind: String) -> void:
	if kind != "skinwalker":
		return
	if home.outdoors.daylight() > 0.2:
		home.outdoors.set_hour(23.0)  # it only comes out at night
	creature.summon(home)
