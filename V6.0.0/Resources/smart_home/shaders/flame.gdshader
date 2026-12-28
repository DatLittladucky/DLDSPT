shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never;
// Tongues of fire on a card. UV.x also tells one card from the next.

float speck(vec2 at) {
	return fract(sin(dot(at, vec2(127.1, 311.7))) * 43758.5453);
}

float cloud(vec2 at) {
	vec2 cell = floor(at);
	vec2 part = smoothstep(0.0, 1.0, fract(at));
	return mix(mix(speck(cell), speck(cell + vec2(1, 0)), part.x), mix(speck(cell + vec2(0, 1)), speck(cell + vec2(1, 1)), part.x), part.y);
}

void fragment() {
	float card = floor(UV.x / 3.0);
	vec2 at = vec2(UV.x - card * 3.0, 1.0 - UV.y);
	float rise = TIME * 1.7 + card * 7.0;
	float sway = (cloud(vec2(at.y * 3.0 - rise, card * 5.0)) - 0.5) * 0.35 * at.y;
	float n = cloud(vec2(at.x * 6.0 + card * 9.0, at.y * 4.0 - rise * 1.6)) * 0.6 + cloud(vec2(at.x * 13.0, at.y * 8.0 - rise * 2.7)) * 0.4;
	float shape = 1.0 - abs(at.x - 0.5 + sway) * mix(2.3, 5.2, at.y);
	float heat = clamp(shape * 1.25 - at.y * 1.05 + n * 0.75 - 0.28, 0.0, 1.0);
	ALBEDO = mix(vec3(0.75, 0.10, 0.01), vec3(1.0, 0.62, 0.18), smoothstep(0.2, 0.8, heat)) * smoothstep(0.02, 0.45, heat) * 1.3;
	ALPHA = smoothstep(0.0, 0.3, heat);
}
