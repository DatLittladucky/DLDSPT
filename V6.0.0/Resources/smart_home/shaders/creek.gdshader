shader_type spatial;
render_mode cull_disabled;
// Shallow water, brown from the peat it comes through. Across it UV.x goes from -1 to 1, along it UV.y is in metres.

#include "infrared.gdshaderinc"

uniform sampler2D ripples : filter_linear_mipmap, repeat_enable;
global uniform vec3 sky_light;
global uniform float snow;

void fragment() {
	float edge = abs(UV.x);
	vec2 a = vec2(UV.x * 0.42, UV.y * 0.4 - TIME * 0.2);
	vec2 b = vec2(UV.x * 0.7 + 0.37, UV.y * 0.63 - TIME * 0.33);
	vec2 slope = texture(ripples, a).xy + texture(ripples, b).xy - 1.0;
	vec3 bumped = normalize(vec3(slope.x * 0.35, 1.0, slope.y * 0.35));
	NORMAL = normalize((VIEW_MATRIX * vec4(bumped, 0.0)).xyz);
	float glance = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	float quick = smoothstep(0.30, 0.46, slope.y * 0.7 + 0.12 * sin(UV.y * 1.7) * sin(UV.y * 0.61));
	ALBEDO = mix(vec3(0.030, 0.021, 0.010), vec3(0.42, 0.42, 0.38), quick * 0.5);
	ROUGHNESS = 0.08;
	SPECULAR = 0.5;
	EMISSION = sky_light * (0.03 + 0.62 * glance);
	ALPHA = clamp(mix(0.72, 0.25, smoothstep(0.45, 1.0, edge)) + glance * 0.5 + quick * 0.2, 0.0, 0.96);
	if ((CAMERA_VISIBLE_LAYERS & SEES_INFRARED) != 0u) {
		// A camera's own light shows the stones through it, and comes back off the ripples in broken streaks.
		float streak = smoothstep(0.12, 0.42, slope.x * 0.8 + slope.y * 0.5);
		float ragged = texture(ripples, vec2(UV.x * 0.23, UV.y * 0.17)).x;
		ALBEDO = vec3(0.10);
		EMISSION = vec3(0.018 + 0.11 * streak + 0.05 * glance);
		ALPHA = (0.45 + 0.25 * streak) * (1.0 - smoothstep(0.35, 1.0, edge + (ragged - 0.5) * 1.1));
	}
}
