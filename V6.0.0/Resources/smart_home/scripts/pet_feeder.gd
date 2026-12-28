@tool
extends "res://scripts/device.gd"
## A feeder with a hopper on top and a bowl on a scale in front, towards +Z.

const Shapes := preload("res://scripts/shapes.gd")
const Layers := preload("res://scripts/layers.gd")
const PORTION := 25.0
const HOPPER := 1500.0
const BOWL := 200.0

@export var id := ""
@export_range(0, 1500) var hopper := 1100.0
@export_range(0, 200) var bowl := 0.0
@export var color := Color("f0efec")

var clock := func() -> String: return ""
var last_fed := ""
## Footprint, for whoever has to walk around it.
var size := Vector3(0.3, 0.7, 0.32)
var in_the_way := true
var _stock: MeshInstance3D
var _mound: MeshInstance3D
var _busy := false


func _enter_tree() -> void:
	super()
	add_to_group("furniture")


func _ready() -> void:
	Shapes.box(self, Vector3(0.28, 0.42, 0.3), Vector3(0, 0.21, 0), color)
	Shapes.box(self, Vector3(0.12, 0.06, 0.05), Vector3(0, 0.2, 0.16), Color("2b2d33"))
	Shapes.box(self, Vector3(0.26, 0.26, 0.28), Vector3(0, 0.55, 0), Color(0.75, 0.85, 0.95, 0.35))
	Shapes.box(self, Vector3(0.28, 0.03, 0.3), Vector3(0, 0.69, 0), color)
	_stock = Shapes.box(self, Vector3(0.24, 1.0, 0.26), Vector3.ZERO, Color("7a4a26"))
	Shapes.tube(self, 0.11, 0.05, bowl_offset() + Vector3(0, 0.025, 0), Color("3c6fb0"), 0.14)
	Shapes.tube(self, 0.125, 0.004, bowl_offset() + Vector3(0, 0.049, 0), Color("23272f"))
	_mound = Shapes.ball(self, 0.12, bowl_offset() + Vector3(0, 0.045, 0), Color("8a5a30"))
	var body := StaticBody3D.new()
	body.collision_layer = Layers.FURNITURE
	Shapes.collide(body, size, Vector3(0, size.y / 2, 0))
	add_child(body)
	_show_food()


func bowl_offset() -> Vector3:
	return Vector3(0, 0, 0.3)


func status() -> Dictionary:
	return {"feeder": id, "room": room, "hopper_percent": roundi(100.0 * hopper / HOPPER), "bowl_g": roundi(bowl),
		"last_fed": last_fed if last_fed else null, "online": mains}


## Drop food into the bowl, a portion at a time. Returns what went wrong, or "".
func dispense(portions: int, who: String) -> String:
	while _busy:
		await get_tree().physics_frame
	if not mains:
		return "The %s feeder isn't responding." % id
	if hopper < PORTION:
		return "The %s feeder is empty." % id
	_busy = true
	var dropped := 0
	var problem := ""
	while dropped < portions:
		if hopper < PORTION:
			problem = "The %s feeder ran empty after %d of %d portions." % [id, dropped, portions]
			break
		if bowl + PORTION > BOWL:
			problem = "The %s feeder stopped after %d of %d portions: the bowl is full." % [id, dropped, portions]
			break
		hopper -= PORTION
		_drop_kibble()
		await get_tree().create_timer(0.8).timeout
		bowl += PORTION
		dropped += 1
		_show_food()
	_busy = false
	if dropped:
		last_fed = clock.call()
		reported.emit("pets_fed", {"feeder": id, "room": room, "grams": dropped * PORTION, "by": who}, false)
	return problem


## Somebody eats from the bowl. Returns how much there was to eat.
func eat(grams: float) -> float:
	var eaten := minf(grams, bowl)
	bowl -= eaten
	_show_food()
	return eaten


## Fill it up.
func touch() -> void:
	hopper = HOPPER
	_show_food()
	reported.emit("feeder_refilled", {"feeder": id, "room": room}, false)


func touch_does() -> String:
	return "fill it up"


func save() -> Dictionary:
	return {"hopper": hopper, "bowl": bowl, "last_fed": last_fed}


func put_back(saved: Dictionary) -> void:
	hopper = saved.hopper
	bowl = saved.bowl
	last_fed = saved.last_fed
	_show_food()


func _show_food() -> void:
	var full := hopper / HOPPER
	_stock.visible = full > 0.01
	_stock.scale.y = maxf(0.01, 0.24 * full)
	_stock.position.y = 0.43 + 0.12 * full
	_mound.visible = bowl > 0.5
	_mound.scale = Vector3.ONE.lerp(Vector3(0.45, 0.1, 0.45), 1.0 - minf(1.0, bowl / 120.0)) * Vector3(1, 0.6, 1)


func _drop_kibble() -> void:
	for i in 7:
		var bit := Shapes.ball(self, 0.012, Vector3(randf_range(-0.04, 0.04), 0.18, 0.2), Color("8a5a30"))
		var fall := create_tween()
		fall.tween_interval(i * 0.07)
		fall.tween_property(bit, "position", bowl_offset() + Vector3(randf_range(-0.05, 0.05), 0.06, randf_range(-0.05, 0.05)), 0.25)
		fall.tween_callback(bit.queue_free)
