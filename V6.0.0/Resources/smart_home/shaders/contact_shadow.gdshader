shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, ambient_light_disabled;
// Darkens the floor under something. UV is the distance to its middle in metres, UV2 half its size.

void fragment() {
	vec2 over = max(abs(UV) - UV2, 0.0) / 0.16;
	float near = clamp(1.0 - length(over), 0.0, 1.0);
	ALBEDO = vec3(0.0);
	ALPHA = COLOR.a * near * near;
}
