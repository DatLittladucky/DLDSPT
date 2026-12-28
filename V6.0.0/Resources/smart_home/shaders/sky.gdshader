shader_type sky;
// The sky as the weather has it: a haze near the horizon, clouds that close up when it turns grey, the sun and the stars.

#include "noise.gdshaderinc"

uniform vec3 top : source_color = vec3(0.2, 0.4, 0.7);
uniform vec3 horizon : source_color = vec3(0.7, 0.8, 0.9);
uniform vec3 cloud : source_color = vec3(0.6);
uniform float grey : hint_range(0.0, 1.0) = 0.0;
uniform float day : hint_range(0.0, 1.0) = 1.0;
// How far the clouds have drifted.
uniform float drift = 0.0;

float layers(vec2 p) {
	float sum = 0.0;
	float share = 0.5;
	for (int i = 0; i < 5; i++) {
		sum += noise(p) * share;
		p = p * 2.03 + vec2(17.0, 9.0);
		share *= 0.5;
	}
	return sum;
}

void sky() {
	float up = EYEDIR.y;
	vec3 color = mix(horizon, top, pow(clamp(up, 0.0, 1.0), 0.6));
	if (up > 0.0) {
		vec2 at = EYEDIR.xz / (up + 0.16) * 1.1 + vec2(drift, drift * 0.4);
		float thick = layers(at);
		float cover = smoothstep(mix(0.5, 0.12, grey), mix(0.72, 0.5, grey), thick);
		float shade = layers(at + 0.12) - thick;  // lighter on one side
		vec3 white = mix(cloud, mix(vec3(1.0), horizon, 0.25) * mix(0.03, 0.95, day), 1.0 - grey) * (1.0 + 1.6 * shade);
		float stars = step(0.9985, random(floor(EYEDIR.xz / (up + 0.4) * 260.0))) * (1.0 - day) * (1.0 - grey);
		color += stars * 0.35 * smoothstep(0.05, 0.3, up);
		color = mix(color, white, cover * 0.9 * smoothstep(0.0, 0.16, up));
	}
	if (LIGHT0_ENABLED) {
		float near = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
		color += LIGHT0_COLOR * LIGHT0_ENERGY * (1.0 - grey) * (smoothstep(0.99985, 0.99996, near) * 4.0 + pow(near, 350.0) * 0.35 + pow(near, 14.0) * 0.07);
	}
	COLOR = color;
}
