@tool
extends MultiMeshInstance3D
## Rain and snow. The shader does all the falling, around whichever camera is looking.

const LOOK := preload("res://shaders/falling.gdshader")
const KINDS := {
	"rain": {"amount": 1100, "box": Vector3(13, 9, 13), "speed": 9.0, "size": Vector2(0.005, 0.30), "wind": Vector2(0.9, 0.4), "wander": 0.0, "strength": 0.5},
	"storm": {"amount": 2200, "box": Vector3(13, 9, 13), "speed": 10.0, "size": Vector2(0.006, 0.36), "wind": Vector2(3.4, 1.5), "wander": 0.0, "strength": 0.55},
	"snow": {"amount": 3200, "box": Vector3(9, 7, 9), "speed": 1.1, "size": Vector2(0.025, 0.025), "wind": Vector2(0.25, 0.1), "wander": 0.35, "strength": 0.95},
}


func _init() -> void:
	name = "Falling"
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = QuadMesh.new()
	multimesh.instance_count = KINDS.values().reduce(func(most: int, kind: Dictionary) -> int: return maxi(most, kind.amount), 0)
	for i in multimesh.instance_count:
		multimesh.set_instance_transform(i, Transform3D.IDENTITY)
		multimesh.set_instance_custom_data(i, Color(randf(), randf(), randf(), randf()))
	material_override = ShaderMaterial.new()
	material_override.shader = LOOK
	custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)  # it's wherever you are
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


## `dry` is where there is a roof: from x and z to x and z.
func keep_out_of(dry: Vector4) -> void:
	material_override.set_shader_parameter("dry", dry)


func show_weather(weather: String) -> void:
	visible = KINDS.has(weather)
	if visible:
		multimesh.visible_instance_count = KINDS[weather].amount
		for setting: String in KINDS[weather]:
			if setting != "amount":
				material_override.set_shader_parameter(setting, KINDS[weather][setting])
