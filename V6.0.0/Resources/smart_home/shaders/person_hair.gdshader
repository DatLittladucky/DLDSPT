shader_type spatial;
render_mode cull_disabled;
// Hair on see-through strips.

uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 dye = vec3(1.0);

void fragment() {
	vec4 strand = texture(picture, UV);
	ALBEDO = strand.rgb * dye * mix(0.35, 1.0, COLOR.r);
	ALPHA = strand.a;
	ALPHA_SCISSOR_THRESHOLD = 0.32;
	ROUGHNESS = 0.62;
	SPECULAR = 0.35;
}
