extends "res://scripts/home.gd"
## A stretch of woodland with a trail through it, a lookout tower and cameras, watched like a home.

const Room := preload("res://scripts/room.gd")
const Camera := preload("res://scripts/security_camera.gd")
const Woods := preload("res://scripts/woods.gd")
const Campfire := preload("res://scripts/campfire.gd")
const Manners := preload("res://scripts/manners.gd")
const Navigation := preload("res://scripts/navigation.gd")

const PLACE := "Ryburn Woods, near Manchester, UK"
# tools/woods.py reads the places below, and shapes the land and plants the trees around them. After changing one,
# make the woods again: assets/CREDITS.md says how.

## The trail goes round through these.
const TRAIL: Array[Vector3] = [Vector3(-22, 0, 20), Vector3(-10, 0, 14), Vector3(-2, 0, 16), Vector3(10, 0, 12), Vector3(18, 0, 2),
	Vector3(12, 0, -10), Vector3(0, 0, -16), Vector3(-14, 0, -12), Vector3(-19, 0, 2), Vector3(-22, 0, 20)]
## The way in, from where people park to the start of the trail.
const ACCESS: Array[Vector3] = [Vector3(-34, 0, 46), Vector3(-29.5, 0, 36), Vector3(-26.5, 0, 28), Vector3(-22, 0, 20)]
## Where the creek comes from and goes to. It runs through a ford near the creek camera, and under the footbridge.
const CREEK: Array[Vector3] = [Vector3(100, 0, 6), Vector3(60, 0, 1), Vector3(38, 0, -1.5), Vector3(27, 0, -2.5), Vector3(21, 0, -0.4), Vector3(16.6, 0, -0.9),
	Vector3(13, 0, 2.5), Vector3(9, 0, 6.5), Vector3(4.6, 0, 9.4), Vector3(1.2, 0, 12.2), Vector3(-1, 0, 15.7), Vector3(-2.6, 0, 19), Vector3(-6, 0, 25), Vector3(-9, 0, 37), Vector3(-14, 0, 60), Vector3(-20, 0, 100)]
## Each camera's name, where its post stands, how high up it is and what it looks at.
const CAMERAS := {
	"trailhead": [Vector3(-23, 2.6, 24), Vector3(-17, 0, 17)],
	"footbridge": [Vector3(-7, 2.6, 19), Vector3(-1, 0, 15)],
	"creek": [Vector3(22, 2.6, 6), Vector3(15, 0, 0)],
	"campsite": [Vector3(3, 2.8, 8), Vector3(-2, 0, 1)],
	"north_trail": [Vector3(5, 2.6, -20), Vector3(-1, 0, -15)],
	"old_oak": [Vector3(-24, 2.6, -8), Vector3(-17, 0, -3)],
	"scout_tower": [Vector3(7.0, 6.2, -6.0), Vector3(14, 0, -12)],
}
const TOWER := Vector3(5, 0, -4)
const CAMP := Vector3(-2, 0, 1)
const OAK := Vector3(-14, 0, -1.4)
const SIGN := Vector3(-19.4, 0, 15.6)
const BENCH := Vector3(-14.2, 0, 17.6)
const TENT := Vector3(-4.7, 0, -0.6)
## Coats and hats for a cold day out.
const COATS := ["7d2f2a", "2f4a63", "3c5a3a", "b5762c", "4a4a50", "5b3a5e", "1f2a3a", "a03a34"]
const JUMPERS := ["8c8f94", "2b2e35", "5a3b2e", "6d7357", "b8ab8e", "394a63"]
const HATS := ["2a2d33", "6b2a2a", "3a4a5e", "8a7a5a", "44503a"]
const PACKS := ["2f3338", "3d4a34", "7a2a26", "27405a"]
const HIKING := 1.3
const UNIFORM := {"shirt": Color("46522f"), "trousers": Color("3a3527"),
	"extras": {"top": "jacket", "under": Color("2f3338"), "shoes": "leather", "cap": Color("2f3a22")}}

var scout: Node3D
var woods: Node3D

var _until_hiker := 5.0
## How often people who come out for a walk do something other than walk round: come as two, turn back, sit about for a
## while, or not come after all.
var pair_odds := 0.25
var turn_odds := 0.12
var rest_odds := 0.12
var no_show_odds := 0.25
var _until_ranger := 45.0  # if there isn't one
var _seen_in := {}  # area -> when movement was last reported there


func _enter_tree() -> void:
	untouched = false  # the house's saved things are none of the woods' business
	woods = Woods.new()
	add_child(woods)
	var areas := _group("Rooms")
	var cameras_here := _group("Cameras")
	for id: String in CAMERAS:
		var post: Vector3 = CAMERAS[id][0]
		var at: Vector3 = CAMERAS[id][1]
		var area := Room.new()
		area.name = id.to_pascal_case()
		area.id = id
		area.outdoors = true
		area.bare = true
		area.size = Vector2(10, 10)
		area.position = at - Vector3(5, 0, 5)
		areas.add_child(area)
		var camera := Camera.new()
		camera.name = id.to_pascal_case() + "Camera"
		camera.id = id
		camera.room = id
		camera.leds = 2.4
		camera.position = post + Vector3.UP * (woods.tower.y if id == "scout_tower" else woods.height(post))
		camera.rotation.y = atan2(post.x - at.x, post.z - at.z)
		var drop: float = camera.position.y - woods.height(at) - 0.6
		camera.tilt = -rad_to_deg(atan(drop / Vector2(at.x - post.x, at.z - post.z).length()))
		cameras_here.add_child(camera)
	var fire := Campfire.new()
	fire.name = "Campfire"
	fire.position = _on_land(CAMP)
	add_child(fire)
	var lantern := _lamp(woods.tower + Vector3(0, Woods.DECK + 1.85, 0), Color("ffc98a"), 7.0, 0.8)
	lantern.add_to_group("lanterns")


func _ready() -> void:
	super()
	var manners := Manners.new()
	manners.home = self
	add_child(manners)
	_leave_things_about()
	scout = welcome("person", "Ranger", woods.tower + Vector3(0.6, Woods.DECK, -0.6),
		{"skin": Color("c99574"), "hair": Color("3b3530"), "long_hair": false, "beard": true}.merged(UNIFORM))
	scout.pace = 1.15
	_patrol()
	if eyes != null:
		eyes.go_to(_on_land(Vector3(-11, 0, 9)) + Vector3.UP * 3.4, _on_land(CAMP) + Vector3.UP * 1.6)


func _exit_tree() -> void:
	super()
	Woods.forget()


func _group(called: String) -> Node3D:
	var group := Node3D.new()
	group.name = called
	add_child(group)
	return group


func _on_land(at: Vector3) -> Vector3:
	return Vector3(at.x, woods.height(at), at.z)


## How many metres somewhere is from the middle of an area.
func far_from(area: String, at: Vector3) -> float:
	var middle: Vector3 = CAMERAS[area][1]
	return Vector2(middle.x - at.x, middle.z - at.z).length()


## What to say about where something happened: the area it is in, or the closest one.
func nearby(at: Vector3) -> Dictionary:
	var area := room_at(at)
	if area:
		return {"room": area}
	var areas := CAMERAS.keys()
	areas.sort_custom(func(a: String, b: String) -> bool: return far_from(a, at) < far_from(b, at))
	return {"near": areas[0]}


func called() -> String:
	return PLACE.get_slice(",", 0)


func ground(at: Vector3) -> float:
	return woods.ground(at)


func obstacles() -> Array:
	return woods.trunks


func _save() -> void:
	pass


func _get_home_status(args: Dictionary) -> Dictionary:
	var answer := super(args)
	if answer.ok:
		answer.result.location = PLACE
		answer.result.erase("mains_power")
	return answer


# ---------- who is about ----------
## Whoever turns up walks the trail. Anything added with the panel does too.
func welcome(kind: String, title: String, at: Vector3, looks := {}) -> Node3D:
	if kind == "person" and not looks.has("extras"):
		looks = stranger(looks.merged(for_the_cold(outdoors.weather in ["rain", "storm", "snow"]), true))
	var being := super(kind, title, at, looks)
	being.obedient = true
	if being.is_person():
		being.pace = HIKING * randf_range(0.88, 1.1)
		being._body.ground = ground
		_give_torch(being)
	if title == "Guest":
		hike(being)
	return being


## What a tent that somebody sleeps in has about it.
func _leave_things_about() -> void:
	var lines := Node3D.new()
	lines.name = "GuyLines"
	add_child(lines)
	var middle := Vector3(TENT.x, ground(TENT), TENT.z)
	lines.position = middle
	for k in 6:
		var out := Vector3(1, 0, 0).rotated(Vector3.UP, k * TAU / 6 + 0.3)
		var peg := out * 2.1
		peg.y = ground(middle + peg) - middle.y
		var top := out * 0.95 + Vector3.UP * 0.8
		var line := Shapes.tube(lines, 0.008, top.distance_to(peg), (top + peg) / 2, Color("6f6d60"))
		line.quaternion = Quaternion(Vector3.UP, (top - peg).normalized())
		Shapes.tube(lines, 0.012, 0.14, peg + Vector3.UP * 0.04, Color("55524a"))
	var toward := (CAMP - TENT).normalized()
	var bag := Node3D.new()
	bag.name = "Rucksack"
	add_child(bag)
	bag.position = middle + toward.rotated(Vector3.UP, 0.7) * 2.0
	bag.position.y = ground(bag.position)
	bag.rotation = Vector3(-1.25, 0.7, 0.1)  # dropped on its back, straps up
	Shapes.cushion(bag, Vector3(0.34, 0.62, 0.22), Vector3(0, 0.22, 0.12), Color("47553a"), 0.09)
	Shapes.cushion(bag, Vector3(0.26, 0.24, 0.09), Vector3(0, 0.1, 0.26), Color("333d2a"), 0.04)
	Shapes.cushion(bag, Vector3(0.3, 0.16, 0.2), Vector3(0, 0.56, 0.12), Color("3d4a32"), 0.07)
	for side: float in [-0.1, 0.1]:
		Shapes.box(bag, Vector3(0.05, 0.46, 0.025), Vector3(side, 0.24, -0.02), Color("1b1d18"), 0.008)
	var mug := Node3D.new()
	mug.name = "Mug"
	add_child(mug)
	mug.position = middle + toward.rotated(Vector3.UP, -0.35) * 1.85
	mug.position.y = ground(mug.position)
	Shapes.tube(mug, 0.045, 0.1, Vector3(0, 0.05, 0), Color("c9c4b4"))
	Shapes.box(mug, Vector3(0.022, 0.06, 0.014), Vector3(0.058, 0.055, 0), Color("c9c4b4"), 0.006)


## A light on their forehead, for after dark.
func _give_torch(being: Node3D) -> void:
	var torch := SpotLight3D.new()
	torch.name = "Torch"
	torch.light_color = Color("e8f0ff")
	torch.light_energy = 2.4
	torch.spot_range = 13.0
	torch.spot_angle = 34.0
	torch.spot_attenuation = 1.2
	torch.position = Vector3(0, 0.14, -0.125)
	torch.rotation.x = -0.2
	Shapes.ball(torch, 0.014, Vector3.ZERO, Shapes.paint(Color("f4f8ff"), 4.0))
	torch.add_to_group("torches")
	torch.visible = false
	being._body._joints.head.add_child(torch)


## It comes off, and lies there shining at nothing.
func drop_torch(being: Node3D) -> void:
	for torch: Node3D in being.find_children("Torch", "SpotLight3D", true, false):
		var at := being.global_position + Vector3(0.9, 0, 0).rotated(Vector3.UP, randf() * TAU)
		torch.reparent(being)
		torch.global_transform = Transform3D(Basis(Vector3.UP, randf() * TAU), Vector3(at.x, ground(at) + 0.07, at.z))


## What to wear for a winter's walk. Most have their coat closed, and in the rain their hood up.
static func for_the_cold(wet := false) -> Dictionary:
	var coat := Color(COATS.pick_random())
	var on := {"top": "jacket", "under": coat.darkened(0.12) if randf() < 0.75 else Color(JUMPERS.pick_random()), "shoes": "leather"}
	if wet and randf() < 0.75:
		on.hood = coat
	elif randf() < 0.55:
		on.beanie = Color(HATS.pick_random())
	if randf() < 0.6:
		on.pack = Color(PACKS.pick_random())
	if randf() < 0.4:
		on.gloves = Color("1d1e21")
	return {"shirt": coat, "extras": on}


## All the way from outside, round the trail one way or the other, and out again.
func _way_round(backwards: bool) -> Array:
	var round_: Array = woods.trail.duplicate()
	if backwards:
		round_.reverse()
	var out: Array = woods.access.duplicate()
	out.reverse()
	return woods.access + round_ + out


## Joins the trail where it is closest, follows it all the way and leaves. Whoever comes across somebody who is hurt
## helps them, and has had enough after that.
func hike(hiker: Node3D, backwards := randf() < 0.5) -> void:
	var witnesses: Node = trouble.witnesses
	var way := _way_round(backwards)
	var start := await _join(hiker, way)
	var goes_home := false
	while witnesses.is_fine(hiker) and start < way.size():
		if hiker.has_meta("found"):
			await witnesses.help(hiker)
			if witnesses.is_fine(hiker):
				goes_home = true
				way = woods.way_out(hiker.global_position)
				start = await _join(hiker, way)
			continue
		if hiker.has_meta("heard"):
			var at: Vector3 = hiker.get_meta("heard")
			await witnesses.listen(hiker)
			if witnesses.is_fine(hiker) and not hiker.has_meta("found") and randf() < witnesses.brave:
				await witnesses.go_and_look(hiker, at)
			if witnesses.is_fine(hiker) and not hiker.has_meta("found"):
				goes_home = true
				hiker.pace = witnesses.BRISK
				way = woods.way_out(hiker.global_position)
				start = await _join(hiker, way)
			continue
		if way[start].distance_to(hiker.global_position) > 1.5 and not await hiker.walk_to(way[start]):
			if witnesses.is_fine(hiker):
				await hiker.stay(0.5)
			continue
		# Every now and then they stop to look at something.
		var next := way.size() if goes_home else mini(start + randi_range(30, 110), way.size())
		if not await hiker.walk_along(PackedVector3Array(way.slice(start, next))):
			if witnesses.is_fine(hiker):
				start = next - maxi(1, hiker.points_left)
				await hiker.stay(0.1)
			continue
		start = next
		if start < way.size() - 30:
			hiker.pose = "phone" if randf() < 0.3 else "stand"
			await hiker.stay(randf_range(40, 120) if randf() < rest_odds else randf_range(3, 9))
			if not goes_home and randf() < turn_odds:  # that's far enough: back the way they came
				way = way.duplicate()
				way.reverse()
				start = way.size() - start
				goes_home = true
	if witnesses.is_fine(hiker):
		hiker.queue_free()


## Walks to the closest point of a way. Returns which one that is.
func _join(hiker: Node3D, way: Array) -> int:
	var start := 0
	for i in way.size():
		if way[i].distance_to(hiker.global_position) < way[start].distance_to(hiker.global_position):
			start = i
	if way[start].distance_to(hiker.global_position) > 1.0:
		await hiker.walk_to(way[start])
	return start


## Somebody new, on their way in, or already so many steps along the trail.
func new_hiker(along := -1) -> Node3D:
	var at: Vector3 = woods.access[0] if along < 0 else woods.trail[along % woods.trail.size()]
	var hiker := welcome("person", "Hiker", at)
	hike(hiker)
	if along >= -1 and randf() < pair_odds:
		_keep_company(welcome("person", "Hiker", at + Vector3(0.8, 0, 0.3)), hiker)
	return hiker


## Somebody who came with somebody else walks along behind them, until something happens to one of the two.
func _keep_company(friend: Node3D, leader: Node3D) -> void:
	var witnesses: Node = trouble.witnesses
	while witnesses.is_fine(friend) and is_instance_valid(leader) and witnesses.is_fine(leader) and not friend.has_meta("found") and not friend.has_meta("heard"):
		friend.pace = leader.pace
		if friend.global_position.distance_to(leader.global_position) < 1.7:
			await friend.stay(0.3)
		else:
			var behind: Vector3 = leader.global_position + leader.global_basis.z * 1.2
			if not await friend.walk_to(navigation.closest(behind, Navigation.PERSON)):
				await friend.stay(0.3)
	if witnesses.is_fine(friend):
		hike(friend)


## The next one won't be long.
func somebody_comes() -> void:
	_until_hiker = minf(_until_hiker, 8.0)


## People out for a walk, not whoever has come to help.
func hikers() -> Array:
	return living().filter(func(b: Node) -> bool: return b != scout and not b.has_meta("down") and not b.has_meta("crew") and not b.is_queued_for_deletion())


## Whether somebody is up the tower, or on its ladder.
func is_up(being: Node3D) -> bool:
	return being.global_position.y - woods.height(being.global_position) > 1.2


## Whether there is a ranger, and nothing has come up.
func _on_duty() -> bool:
	return trouble.witnesses.is_fine(scout) and not scout.has_meta("found") and not scout.has_meta("heard")


## Somebody else takes over, once it's light.
func _relieve() -> void:
	scout = welcome("person", "Ranger", woods.access[0], stranger(UNIFORM))
	scout.pace = 1.15
	await scout.walk_along(PackedVector3Array(woods.way_in(_foot_of_the_ladder())))
	while _on_duty() and not is_up(scout):
		if await scout.walk_to(_foot_of_the_ladder()):
			await _climb(true)
		elif _on_duty():
			await scout.stay(0.5)
	_patrol()


## The ranger does the rounds, goes to see who screamed, and drops everything for somebody who is hurt.
func _patrol() -> void:
	var witnesses: Node = trouble.witnesses
	while witnesses.is_fine(scout):
		await _rounds()
		var at: Vector3 = scout.get_meta("heard", Vector3.INF) if witnesses.is_fine(scout) else Vector3.INF
		if at != Vector3.INF:
			await witnesses.listen(scout)
		if not witnesses.is_fine(scout):
			return
		if is_up(scout):
			await witnesses.watch(scout)
			await _climb(false)
		if at != Vector3.INF and _on_duty():
			await witnesses.go_and_look(scout, at)
		if witnesses.is_fine(scout) and scout.has_meta("found"):
			await witnesses.help(scout)
		if _on_duty():
			await scout.walk_to(_foot_of_the_ladder())
		if _on_duty():
			await _climb(true)


## Looks out from the tower, and now and then walks a round and sits by the fire, until something comes up.
func _rounds() -> void:
	while _on_duty():
		for i in randi_range(4, 8):
			var side := Vector3.FORWARD.rotated(Vector3.UP, randi() % 4 * PI / 2 + randf_range(-0.5, 0.5))
			await scout.walk_along(PackedVector3Array([woods.tower + side * 1.05]))
			if not _on_duty():
				return
			scout.face(woods.tower + side * 5.0)
			scout.pose = ["stand", "stand", "phone", "busy"].pick_random()
			await scout.stay(randf_range(8, 24))
			if not _on_duty():
				return
		await _climb(false)
		if not _on_duty():
			return
		var onto: Vector3 = woods.trail[randi() % woods.trail.size()]
		await scout.walk_to(onto)
		if _on_duty():
			var start: int = woods.trail.find(onto)
			var round_: Array = woods.trail.slice(start) + woods.trail.slice(0, start)
			await scout.walk_along(PackedVector3Array(round_.slice(0, randi_range(80, round_.size()))))
		if _on_duty():
			await scout.walk_to(CAMP + Vector3(1.2, 0, -1.2))
		if _on_duty():
			scout.face(CAMP)
			scout.pose = "kneel"  # sees to the fire
			await scout.stay(randf_range(10, 25))
		if _on_duty():
			await scout.walk_to(_foot_of_the_ladder())
		if _on_duty():
			await _climb(true)


func _foot_of_the_ladder() -> Vector3:
	return woods.tower + Vector3(0, 0, 2.75)


## Up or down the ladder, which leans against the +Z side.
func _climb(up: bool) -> void:
	var foot := _foot_of_the_ladder()
	foot.y = woods.height(foot)
	var head: Vector3 = woods.tower + Vector3(0, Woods.DECK, 1.95)
	var on_deck: Vector3 = woods.tower + Vector3(0, Woods.DECK, 1.0)
	if not up:
		await scout.walk_along(PackedVector3Array([on_deck]))
	var from := foot if up else head
	var to := head if up else foot
	scout.face(scout.global_position + Vector3.FORWARD)
	scout.pose = "climb"
	var part := 0.0
	while part < 1.0 and _on_duty():
		scout.global_position = from.lerp(to, part)
		part += (await scout.tick) * 0.42 / (head.y - foot.y)
	if not _on_duty():
		return
	scout.pose = "stand"
	scout.global_position = on_deck if up else foot


func _physics_process(delta: float) -> void:
	if not is_instance_valid(scout) and outdoors.daylight() > 0.4:
		_until_ranger -= delta
		if _until_ranger <= 0.0:
			_until_ranger = 45.0
			_relieve()
	_until_hiker -= delta
	if _until_hiker <= 0.0:
		var day: bool = outdoors.daylight() > 0.2
		_until_hiker = randf_range(40, 90) if day else randf_range(120, 300)
		var here: bool = living().any(func(b: Node) -> bool: return b.has_meta("duty"))
		if hikers().size() < 2 and not here and randf() >= no_show_odds:  # nobody is let in while the police are there
			new_hiker()
	var now := Time.get_ticks_msec() / 1000.0
	var moving: Array = living().filter(func(b: Node) -> bool: return not b.has_meta("down") and not is_up(b))
	if trouble.creature.visible:
		moving.append(trouble.creature)
	for body: Node3D in moving:
		var area := room_at(body.global_position)
		if area and now - _seen_in.get(area, -100.0) > 45.0:
			_seen_in[area] = now
			report("motion_detected", {"room": area})
	var dark: bool = outdoors.daylight() < 0.35
	for light: Node3D in get_tree().get_nodes_in_group("lanterns") + get_tree().get_nodes_in_group("torches"):
		light.visible = dark


func _lamp(at: Vector3, color: Color, reach: float, energy: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = color
	lamp.omni_range = reach
	lamp.light_energy = energy
	add_child(lamp)
	return lamp
