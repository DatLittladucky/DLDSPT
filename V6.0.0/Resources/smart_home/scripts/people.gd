@tool
extends RefCounted
## The people in assets/people, dressed the way somebody looks. tools/ makes them; assets/CREDITS.md says out of what.

const FROM := "res://assets/people/"
const CLOTH := preload("res://shaders/person.gdshader")
const HAIR := preload("res://shaders/person_hair.gdshader")
const BROWS := preload("res://shaders/person_brows.gdshader")
## How light the things that can be dyed are before their colour.
const GREY := 0.35
## Everybody there is: the colour of their skin in their picture, their eyes, their brows, their hair and whether they are old.
const MEN := {
	"man_1": {"skin": Color("e2aa89"), "eyes": "blue", "brows": "04", "hair": "short02"},
	"man_2": {"skin": Color("d4a383"), "eyes": "grey", "brows": "09", "hair": "short04", "old": true},
	"man_3": {"skin": Color("e3aa82"), "eyes": "brownlight", "brows": "10", "hair": "short04", "old": true},
	"man_4": {"skin": Color("513424"), "eyes": "darkbrown", "brows": "06", "hair": ""},
	"man_5": {"skin": Color("d6a483"), "eyes": "brown", "brows": "01", "hair": "short01"},
}
const WOMEN := {
	"woman_1": {"skin": Color("e0b89c"), "eyes": "bluegreen", "brows": "05", "hair": "ponytail01"},
	"woman_2": {"skin": Color("d9ac8f"), "eyes": "green", "brows": "04", "hair": "bob01", "old": true},
	"woman_3": {"skin": Color("6a3e2c"), "eyes": "darkbrown", "brows": "10", "hair": "braid01"},
	"woman_4": {"skin": Color("e6b798"), "eyes": "brown", "brows": "07", "hair": "long01"},
}

## Hair that hangs loose, which nobody wears on duty.
const LOOSE := ["bob01", "long01"]

static var _scenes := {}
static var _pictures := {}


## Let go of everything loaded, so nothing is left when the game ends.
static func forget() -> void:
	_scenes.clear()
	_pictures.clear()


## Who fits this look best. The same look always gets the same person.
static func who(look: Dictionary) -> String:
	if look.has("model"):
		return look.model
	var all: Dictionary = WOMEN if look.get("long_hair", false) else MEN
	var grey: bool = look.hair.s < 0.12 and look.hair.v > 0.35
	var best := ""
	var least := INF
	for one: String in all:
		if look.has("says") and all[one].hair in LOOSE:
			continue
		var skin: Color = all[one].skin
		var off := absf(skin.get_luminance() - look.skin.get_luminance()) * 4.0
		if all[one].get("old", false) != grey:
			off += 0.5
		off += absf(hash([one, look.hair, look.shirt, look.trousers]) % 100) / 250.0
		if off < least:
			least = off
			best = one
	return best


## The same clothes, on somebody who isn't one of `these` as long as there is anybody left.
static func somebody_else(looks: Dictionary, these: Array) -> Dictionary:
	var on: Dictionary = looks.get("extras", {})
	var all := MEN.merged(WOMEN)
	var left := all.keys().filter(func(one: String) -> bool: return not one in these and not (on.has("says") and all[one].hair in LOOSE))
	if left.is_empty():
		return looks
	var one: String = left.pick_random()
	var about: Dictionary = all[one]
	var hair := Color("8f8f8f") if about.get("old", false) else (Color("1e1712") if about.skin.v < 0.5 else Color("4a3020"))
	return looks.merged({"skin": about.skin, "hair": hair, "long_hair": one in WOMEN, "beard": looks.beard and one in MEN, "extras": on.merged({"model": one})}, true)


## Somebody's bones, with everything they wear on them.
## look: skin, hair, shirt and trousers are colours. It can also have
##   long_hair, long_sleeves, beard, shorts: true or false
##   top: "tee", "long" or "jacket", and under: the colour of what's under the jacket
##   shoes: "trainers" or "leather", which is black if they are in uniform
##   cap, beanie, peaked, helmet, hood, vest, pack, gloves: what colour theirs is
##   bands: the heights of two reflective bands on their coat, says: a word on their back
##   model: who exactly, one of MEN or WOMEN
static func dressed(look: Dictionary) -> Skeleton3D:
	var called := who(look)
	var about: Dictionary = MEN.get(called, WOMEN.get(called, {}))
	if not _scenes.has(called):
		_scenes[called] = load(FROM + called + ".scn")
	var bones: Skeleton3D = _scenes[called].instantiate()
	var on := _outfit(called, about, look)
	for part in bones.get_children():
		if on.has(String(part.name)):
			(part as MeshInstance3D).material_override = on[String(part.name)]
		else:
			bones.remove_child(part)
			part.free()
	return bones


## What they wear: the name of each part, and the material it is made of.
static func _outfit(called: String, about: Dictionary, look: Dictionary) -> Dictionary:
	var cut := "tee_woman" if called.begins_with("woman") else "tee"
	var top: String = look.get("top", "long" if look.get("long_sleeves", false) else "tee")
	var shoes: String = look.get("shoes", "trainers")
	var on := {"skin": _skin(called, about, look), "eyes": _plain("eyes_" + about.eyes, 0.15, 0.6), shoes: _plain(shoes, 0.6, 0.3),
		"brows": _paint(BROWS, "brows_" + about.brows, look.hair.darkened(0.2)),
		top: _cloth(cut if top == "tee" else top, look.shirt, look.get("under", Color("3a3d42")))}
	on.eyes.set_shader_parameter("pale", 0.0)
	if shoes == "leather":  # it's rather orange as it comes, and black boots go with a uniform
		on.leather.set_shader_parameter("dye", Vector3(0.05, 0.05, 0.055) if look.has("says") else Vector3(0.2, 0.18, 0.165))
		on.leather.set_shader_parameter("pale", 0.7 if look.has("says") else 0.16)
	if top == "tee":
		on["arms"] = on.skin
	var legs := _cloth(cut, look.trousers, look.trousers)
	if look.get("shorts", false):
		on.merge({"shorts": legs, "legs": on.skin, "socks": _woven("knit", Color("c9c6bd"), 6.0)})
	else:
		on.merge({"jeans": legs, "ankles": _woven("knit", Color("2c2d31"), 6.0)})
	if look.has("bands"):
		on[top].set_shader_parameter("bands", Vector4(look.bands.x, look.bands.y, 0.022, 0.0))
		legs.set_shader_parameter("bands", Vector4(0.3, -1.0, 0.022, 0.0))
	var hair := "hair"
	if look.has("hood"):
		hair = ""
		on["hood"] = _woven("weave", look.hood, 5.0)
	elif look.has("helmet"):
		hair = "hair_beanie" if look.get("long_hair", false) else ""
		on["helmet"] = _woven("weave", look.helmet, 1.0, Color("1d1a12"))
		on.helmet.set_shader_parameter("rough", 0.25)
	elif look.has("peaked"):
		hair = "hair_cap"
		on["peaked"] = _woven("weave", look.peaked, 5.0, Color("050506"))
		on.peaked.set_shader_parameter("chequered", true)
	elif look.has("beanie"):
		hair = "hair_beanie"
		on["beanie"] = _woven("knit", look.beanie, 5.0, look.beanie.darkened(0.1))
	elif look.has("cap"):
		hair = "hair_cap"
		on["cap"] = _woven("weave", look.cap, 5.0, look.cap.darkened(0.12))
	if about.hair and hair:
		on[hair] = _paint(HAIR, "hair_" + about.hair, look.hair)
	if look.has("vest"):
		on["vest"] = _woven("weave", look.vest, 5.0)
		on.vest.set_shader_parameter("trimmed", true)
		on.vest.set_shader_parameter("bands", Vector4(1.02, 1.22, 0.024, 1.0))
	if look.has("pack"):
		on["pack"] = _woven("weave", look.pack, 4.0, look.pack.darkened(0.25))
		on[top].set_shader_parameter("straps", Color("17181b"))
	if look.has("says"):
		var back: ShaderMaterial = on.get("vest", on[top])
		back.set_shader_parameter("says", true)
		back.set_shader_parameter("word", picture("word_" + look.says))
	return on


static func picture(called: String) -> ImageTexture:
	if not _pictures.has(called):
		var image := Image.new()
		image.load_webp_from_buffer(FileAccess.get_file_as_bytes(FROM + called + ".webp"))
		image.generate_mipmaps()
		_pictures[called] = ImageTexture.create_from_image(image)
	return _pictures[called]


static func _paint(shader: Shader, called: String, dye: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("picture", picture(called))
	material.set_shader_parameter("dye", _dye(dye))
	return material


## Real cloth is never as bright or as black as a colour picked on a screen.
static func _dye(color: Color) -> Vector3:
	var light := color.srgb_to_linear()
	light = light.lerp(Color.WHITE * light.get_luminance(), 0.3)
	return Vector3(light.r + 0.012, light.g + 0.012, light.b + 0.012) / GREY


static func _cloth(called: String, dye: Color, under: Color) -> ShaderMaterial:
	var material := _paint(CLOTH, called, dye)
	material.set_shader_parameter("under", _dye(under))
	material.set_shader_parameter("bumps", picture(called + "_bumps"))
	material.set_shader_parameter("bumpy", 1.0)
	return material


## Cloth that isn't cut to any size, so its threads repeat.
static func _woven(called: String, color: Color, often: float, second := color) -> ShaderMaterial:
	var material := _paint(CLOTH, called, color)
	material.set_shader_parameter("under", _dye(second))
	material.set_shader_parameter("tiles", Vector2(often, often * 0.5))
	return material


static func _plain(called: String, rough: float, shine: float) -> ShaderMaterial:
	var material := _paint(CLOTH, called, Color.WHITE)
	material.set_shader_parameter("dye", Vector3.ONE)
	material.set_shader_parameter("rough", rough)
	material.set_shader_parameter("shine", shine)
	return material


## Their own skin, a little nearer to the colour asked for.
static func _skin(called: String, about: Dictionary, look: Dictionary) -> ShaderMaterial:
	var material := _plain("skin_" + called, 0.62, 0.35)
	material.set_shader_parameter("pale", 0.5)
	var has: Color = about.skin.srgb_to_linear()
	var wanted: Color = look.skin.srgb_to_linear()
	material.set_shader_parameter("dye", Vector3(wanted.r / has.r, wanted.g / has.g, wanted.b / has.b).clamp(Vector3.ONE * 0.6, Vector3.ONE * 1.25))
	if look.get("beard", false):
		material.set_shader_parameter("beard", look.hair.darkened(0.15))
	if look.has("gloves"):
		material.set_shader_parameter("gloves", look.gloves)
	return material
