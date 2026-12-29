@tool
extends Node3D
## Things nobody planned for: visitors, smoke, power cuts and mess. The node sits on the stove.

const Shapes := preload("res://scripts/shapes.gd")
const Layers := preload("res://scripts/layers.gd")
const Navigation := preload("res://scripts/navigation.gd")
## What can happen, and what to call it on a button.
const KINDS := {
	"delivery": "Delivery",
	"burglar": "Burglar",
	"smoke": "Kitchen smoke",
	"power_cut": "Power cut",
	"mess": "Spill",
	"sock": "Dropped sock",
	"parcel_thief": "Parcel thief",
}
const STREET := Vector3(-13, 0, 5.4)
const Yard := preload("res://scripts/yard.gd")
## Where they pull up, and what arrives.
const KERB_SIDE := Vector3(-10.1, 0, 8.0)
const SERVICES := {
	"police": {"who": "Police officer", "paint": Color("d9dde0"), "stripe": Color("c8e52b"), "wears": {"shirt": Color("1d2127"), "trousers": Color("17191d"), "long_sleeves": true,
		"extras": {"peaked": Color("14161c"), "vest": Color("c3d92e"), "says": "police", "shoes": "leather"}}},
	"fire": {"who": "Firefighter", "paint": Color("b3121b"), "stripe": Color("e8d02a"), "wears": {"shirt": Color("a8874a"), "trousers": Color("a8874a"),
		"extras": {"top": "jacket", "helmet": Color("d6c23a"), "bands": Vector2(1.0, 1.3), "says": "fire", "shoes": "leather"}}},
	"ambulance": {"who": "Paramedic", "paint": Color("e2d422"), "stripe": Color("1f7a3a"), "wears": {"shirt": Color("2c5c3d"), "trousers": Color("24402c"), "long_sleeves": true,
		"extras": {"bands": Vector2(1.04, 1.24), "says": "ambulance", "shoes": "leather"}}},
}
const OVER_THE_FENCE := Vector3(19.4, 0, 13.0)
## How fast smoke clears per second in a closed house, and how much an open door adds.
const STUFFY := 0.002
const AIRED := 0.014

var home: Node3D
## Smoke in the kitchen, from 0 (none) to 1 (can't see a thing).
var haze := 0.0
var _burning := 0.0
var _dark := 0.0
var _plume: CPUParticles3D
var _cloud: CPUParticles3D


func _ready() -> void:
	Shapes.tube(self, 0.12, 0.05, Vector3(0, 0.025, 0), Color("26272b"), 0.14)
	Shapes.box(self, Vector3(0.03, 0.02, 0.2), Vector3(0, 0.04, 0.22), Color("26272b"))
	_plume = _puffs(Vector3(0.05, 0.02, 0.05), 40, 3.0, 0.5)
	_plume.position.y = 0.08
	_plume.initial_velocity_min = 0.4
	_plume.initial_velocity_max = 0.7
	_cloud = _puffs(Vector3(2.6, 0.6, 2.2), 70, 9.0, 1.7)
	_cloud.position = Vector3(1.2, 0.95, -2.7)
	_cloud.initial_velocity_min = 0.02
	_cloud.initial_velocity_max = 0.1


func _puffs(spread_over: Vector3, amount: int, lasting: float, wide: float) -> CPUParticles3D:
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	var soft := GradientTexture2D.new()
	soft.gradient = fade
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	var look := Shapes.paint(Color(0.55, 0.55, 0.57, 0.99))
	look.albedo_texture = soft
	look.vertex_color_use_as_albedo = true
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	look.proximity_fade_enabled = false
	var quad := QuadMesh.new()
	quad.size = Vector2(wide, wide)
	quad.material = look
	var coming_and_going := Gradient.new()
	coming_and_going.offsets = [0.0, 0.25, 0.6, 1.0]
	coming_and_going.colors = [Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)]
	var growing := Curve.new()
	growing.add_point(Vector2(0, 0.45))
	growing.add_point(Vector2(1, 1))
	var emitter := CPUParticles3D.new()
	emitter.mesh = quad
	emitter.amount = amount
	emitter.lifetime = lasting
	emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	emitter.emission_box_extents = spread_over
	emitter.direction = Vector3.UP
	emitter.spread = 20.0
	emitter.gravity = Vector3.ZERO
	emitter.color_ramp = coming_and_going
	emitter.scale_amount_curve = growing
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emitter.layers = Layers.SEE_SMOKE
	emitter.emitting = false
	add_child(emitter)
	return emitter


func start(kind: String) -> void:
	call("_" + kind)


# ---------- visitors ----------
## Their clothes are given, their face is anybody's.
func _visitor(title: String, from: Vector3, wears: Dictionary) -> Node3D:
	var visitor: Node3D = home.welcome("person", title, from, home.stranger(wears))
	visitor.obedient = true
	return visitor


## Someone brings a parcel, rings, waits a moment and leaves.
func _delivery() -> void:
	var courier := _visitor("Courier", STREET, {"shirt": Color("7a5530"), "trousers": Color("3f3426"), "long_sleeves": false, "extras": {"cap": Color("5e4024"), "shorts": true}})
	courier.carry(home.drop("parcel", STREET))
	var bell: Node3D = home.doorbell()
	if await courier.walk_to(bell.to_global(Vector3(0, 0, 0.6))):
		courier.face(bell.global_position)
		await courier.stay(1.0)
		courier.let_go()
		await courier.stay(1.0)
		courier.pose = "reach"
		await courier.stay(0.8)
		bell.touch()
		await courier.stay(0.5)
		courier.face(STREET)
		courier.pose = "phone"
		await courier.stay(randf_range(8, 15))
		courier.pose = "stand"
	await courier.walk_to(STREET)
	courier.queue_free()


## Someone tries the doors, and goes in if one isn't locked. A light coming on scares them off.
func _burglar() -> void:
	var burglar := _visitor("Burglar", OVER_THE_FENCE, {"shirt": Color("1c1d21"), "trousers": Color("17181c"), "long_sleeves": true, "extras": {"hood": Color("1c1d21"), "gloves": Color("101114")}})
	burglar.skittish = true
	for id: String in ["back", "front"]:
		var door: Node3D = home.door(id)
		if burglar.scared or not await burglar.walk_to(_step(door, 1.0)):
			continue
		burglar.face(_step(door, 0.0))
		if await _force(burglar, door):
			await _ransack(burglar)
			break
	if not await burglar.walk_to(OVER_THE_FENCE):
		# Shut in. From the inside the bolt turns by hand.
		var way_out: Node3D = home.door("back")
		if await burglar.walk_to(_step(way_out, -1.0)):
			await way_out.set_locked(false, "manual")
			await burglar.walk_to(OVER_THE_FENCE)
	burglar.queue_free()


## The spot in front of the middle of a door: 1 for outside, -1 for inside, 0 for on the threshold.
func _step(door: Node3D, side: float) -> Vector3:
	return door.to_global(Vector3(door.width / 2, 0, side * 0.7 * signf(door.swing)))


func _force(burglar: Node3D, door: Node3D) -> bool:
	for attempt in 2:
		await burglar.stay(2.5)
		if burglar.scared:
			return false
		if door.try_handle():
			return true
	return false


func _ransack(burglar: Node3D) -> void:
	for room: String in ["kitchen", "living_room", "office"]:
		if burglar.scared:
			return
		if await burglar.walk_to(home.navigation.somewhere(home.room(room), Navigation.PERSON)):
			burglar.pose = "busy"
			await burglar.stay(randf_range(5, 10))


## A delivery, and somebody who was watching it.
func _parcel_thief() -> void:
	await _delivery()
	await get_tree().create_timer(randf_range(10, 20), false, true).timeout
	var parcels := get_tree().get_nodes_in_group("loose").filter(func(l: Node3D) -> bool: return l.kind == "parcel")
	if parcels.is_empty():
		return
	var parcel: RigidBody3D = parcels.back()
	var thief := _visitor("Stranger", STREET, {"shirt": Color("24262c"), "trousers": Color("1b1c20"), "long_sleeves": true, "extras": {"hood": Color("24262c")}})
	if await thief.walk_to(_beside(parcel.global_position)) and is_instance_valid(parcel):
		thief.carry(parcel)
		await thief.walk_to(STREET)
		if is_instance_valid(parcel):
			parcel.queue_free()
	thief.queue_free()


# ---------- help ----------
## Sends a vehicle and somebody to the door. False if that service is already out.
func send_help(service: String, _reason := "") -> bool:
	if home.has_node("Responder_" + service):
		return false
	var vehicle := StaticBody3D.new()
	vehicle.set_script(Yard)
	vehicle.name = "Responder_" + service
	vehicle.kind = "car"
	vehicle.color = SERVICES[service].paint
	vehicle.position = KERB_SIDE + Vector3(0, 0, SERVICES.keys().find(service) * 5.5)
	vehicle.visible = false
	home.add_child(vehicle)
	_attend(service, vehicle)
	return true


## Somebody from a service, dressed for work, still out on the street.
func visitor_for(service: String) -> Node3D:
	var helper := _visitor(SERVICES[service].who, STREET, SERVICES[service].wears)
	helper.set_meta("crew", true)
	return helper


func _attend(service: String, vehicle: Node3D) -> void:
	var looks: Dictionary = SERVICES[service]
	await get_tree().create_timer(randf_range(20, 40), false, true).timeout
	vehicle.visible = true
	Shapes.box(vehicle, Vector3(1.86, 0.16, 3.6), Vector3(0, 0.62, 0), looks.stripe)
	var lamp := Shapes.box(vehicle, Vector3(1.0, 0.12, 0.3), Vector3(0, 1.7, -0.3), Color("2a6bff"))
	var blue := Shapes.paint(Color("2a6bff"))
	blue.emission_enabled = true
	blue.emission = Color("2a6bff")
	lamp.material_override = blue
	var flash := create_tween().bind_node(vehicle).set_loops()
	flash.tween_property(blue, "emission_energy_multiplier", 4.0, 0.25)
	flash.tween_property(blue, "emission_energy_multiplier", 0.0, 0.25)
	home.report("emergency_vehicle_arrived", {"service": service}, true)
	var helper := visitor_for(service)
	var bell: Node3D = home.doorbell()
	if await helper.walk_to(bell.to_global(Vector3(0, 0, 0.6))):
		helper.face(bell.global_position)
		helper.pose = "reach"
		await helper.stay(0.8)
		bell.touch()
		helper.pose = "stand"
		await helper.stay(3.0)
	# It's an emergency, so they don't wait to be let in.
	var front: Node3D = home.door("front")
	var was_locked: bool = front.locked
	if was_locked:
		await front.set_locked(false, "manual")
	var outcome: String = await call("_help_from_" + service, helper)
	if outcome:
		home.report("emergency_help", {"service": service, "outcome": outcome}, true)
	await helper.stay(5.0)
	await helper.walk_to(STREET)
	if was_locked:
		await front.set_open(false, "manual")
		await front.set_locked(true, "manual")
	helper.queue_free()
	vehicle.queue_free()


## Each of these returns what was done, or nothing if they couldn't get there.
func _help_from_fire(helper: Node3D) -> String:
	if not await helper.walk_to(_beside(global_position)):
		return ""
	helper.face(global_position)
	helper.pose = "busy"
	await helper.stay(4.0)
	helper.pose = "stand"
	var was_burning := _burning > 0.0 or haze > 0.05
	_burning = 0.0
	haze *= 0.25
	return "fire_put_out" if was_burning else "no_fire_found"


func _help_from_police(helper: Node3D) -> String:
	for attempt in 12:  # a burglar moves about, so keep after them
		var burglar := _somebody(func(b: Node) -> bool: return b.title == "Burglar")
		if burglar == null:
			break
		if await helper.walk_to(_beside(burglar.global_position)) and is_instance_valid(burglar):
			if helper.global_position.distance_to(burglar.global_position) < 3.0:
				burglar.queue_free()
				return "intruder_arrested"
		await helper.stay(1.0)
	return "searched_nobody_found" if await helper.walk_to(_beside(home.door("front").global_position)) else ""


func _help_from_ambulance(helper: Node3D) -> String:
	var patient := _somebody(func(b: Node) -> bool: return b.is_person() and not b.obedient)
	if patient == null or not await helper.walk_to(_beside(patient.global_position)) or not is_instance_valid(patient):
		return ""
	helper.face(patient.global_position)
	helper.pose = "busy"
	await helper.stay(10.0)
	helper.pose = "stand"
	return "patient_seen"


func _somebody(wanted: Callable) -> Node3D:
	var found: Array = home.living().filter(func(b: Node) -> bool: return not b.is_queued_for_deletion() and wanted.call(b))
	return found[0] if found else null


## Somewhere to stand next to a thing.
func _beside(at: Vector3) -> Vector3:
	return home.navigation.closest(at * Vector3(1, 0, 1), Navigation.PERSON)


# ---------- accidents ----------
func _smoke() -> void:
	_burning = 45.0


func _power_cut() -> void:
	home.set_mains(false)
	_dark = randf_range(60, 150)


func _indoors() -> Node3D:
	return home.rooms().filter(func(r: Node) -> bool: return not r.outdoors).pick_random()


func _mess() -> void:
	var middle: Vector3 = home.navigation.somewhere(_indoors(), Navigation.ROBOT)
	var left := randi_range(8, 12)
	while left > 0:
		var spot := middle + Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.6, 0.6))
		if home.navigation.is_free(home.navigation.cell_of(spot), Navigation.ROBOT):
			home.add_dirt(spot)
			left -= 1


func _sock() -> void:
	home.drop("sock", home.navigation.somewhere(_indoors(), Navigation.ROBOT) + Vector3(0, 0.4, 0))


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if _dark > 0.0:
		_dark -= delta
		if _dark <= 0.0:
			home.set_mains(true)
	_burning = maxf(0.0, _burning - delta)
	if _burning > 0.0:
		haze = minf(1.0, haze + delta / 40.0)
	haze *= exp(-delta * (STUFFY + AIRED * _draught()))
	for alarm: Node3D in home.smoke_alarms():
		alarm.sniff(haze)
	_plume.emitting = _burning > 0.0
	_cloud.emitting = haze > 0.03
	_plume.mesh.material.albedo_color.a = 0.8
	_cloud.mesh.material.albedo_color.a = minf(0.99, haze * 0.75)


## How much fresh air comes in: the back door leads straight into the kitchen, the front door doesn't.
func _draught() -> float:
	var air := 0.0
	for door: Node3D in home.doors():
		if door.has_lock:
			air += door.angle / absf(door.swing) * (1.0 if door.room == "kitchen" else 0.3)
	return air
