shader_type spatial;
render_mode depth_draw_opaque;
// Soaked ground: a dark patch with a ragged edge and a few spots around it. UV goes from 0 to 1 across it.

#include "infrared.gdshaderinc"

uniform float seed = 0.0;

float speck(vec2 at) {
	return fract(sin(dot(at, vec2(127.1, 311.7)) + seed) * 43758.5453);
}

float cloud(vec2 at) {
	vec2 cell = floor(at);
	vec2 part = smoothstep(0.0, 1.0, fract(at));
	return mix(mix(speck(cell), speck(cell + vec2(1, 0)), part.x), mix(speck(cell + vec2(0, 1)), speck(cell + vec2(1, 1)), part.x), part.y);
}

void fragment() {
	float away = length(UV - 0.5) * 2.0;
	float ragged = cloud(UV * 7.0) * 0.55 + cloud(UV * 19.0) * 0.3 + cloud(UV * 53.0) * 0.15;
	float deep = smoothstep(0.05, 0.4, ragged * 1.15 - away * 0.95 + 0.12);
	ALBEDO = mix(vec3(0.050, 0.006, 0.004), vec3(0.020, 0.002, 0.002), deep);
	ROUGHNESS = mix(0.75, 0.28, deep);
	SPECULAR = 0.45;
	ALPHA = deep * 0.93;
	if ((CAMERA_VISIBLE_LAYERS & SEES_INFRARED) != 0u) {
		// To an infrared camera it is only wet ground: darker than the rest, with leaves still showing, and not a hole.
		ALBEDO = mix(vec3(0.13), vec3(0.07), deep);
		ALPHA = deep * (0.45 + 0.25 * cloud(UV * 31.0));
	}
}
