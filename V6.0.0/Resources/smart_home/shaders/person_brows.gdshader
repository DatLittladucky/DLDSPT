shader_type spatial;
render_mode depth_draw_never;
// Eyebrows, which are too fine to be cut out.

uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 dye = vec3(1.0);

void fragment() {
	vec4 strand = texture(picture, UV);
	ALBEDO = strand.rgb * dye;
	ALPHA = strand.a * 0.8;
	ROUGHNESS = 0.8;
	SPECULAR = 0.2;
}
