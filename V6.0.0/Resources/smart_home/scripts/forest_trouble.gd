extends Node3D
## What can go wrong in the woods. Its children see to the rest: who did it, who comes across it, and who comes to help.

const Creature := preload("res://scripts/creature.gd")
const Witnesses := preload("res://scripts/witnesses.gd")
const Crews := preload("res://scripts/crews.gd")
const TallMan := preload("res://scripts/tall_man.gd")
const KINDS := {"skinwalker": "The Skinwalker", "slender": "Slender Man"}

var home: Node3D
var creature: Node3D
var tall_man: Node3D
var witnesses: Node
var crews: Node


func _ready() -> void:
	creature = Creature.new()
	add_child(creature)
	tall_man = TallMan.new()
	add_child(tall_man)
	witnesses = Witnesses.new()
	add_child(witnesses)
	crews = Crews.new()
	add_child(crews)


func start(kind: String) -> void:
	if kind == "slender":
		tall_man.summon(home)
		return
	if kind != "skinwalker":
		return
	if home.outdoors.daylight() > 0.2:
		home.outdoors.set_hour(23.0)  # it only comes out at night
	creature.summon(home)


## Everybody who was attacked and still lies there.
func down() -> Array:
	return home.living().filter(func(b: Node) -> bool: return b.has_meta("down") and not b.is_queued_for_deletion())


## Somebody rings and says what is the matter. False if that service knew already.
func send_help(service: String, reason := "") -> bool:
	return crews.send(service, reason)
