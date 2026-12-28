shader_type spatial;
// One wall: a paint colour per side, a skirting board indoors, siding outdoors, trim on the edges. Walls get touched,
// scuffed and painted by hand, so no part of them is quite the same colour as the next.

#include "noise.gdshaderinc"

uniform vec3 front : source_color = vec3(0.85);
uniform vec3 back : source_color = vec3(0.85);
uniform bool front_outdoors = false;
uniform bool back_outdoors = false;
// Where other walls meet this one, along it, on either side.
uniform vec4 front_corners = vec4(-1000.0);
uniform vec4 back_corners = vec4(-1000.0);
const vec3 TRIM = vec3(0.8, 0.79, 0.74);
const float TALL = 2.6;
const float SKIRTING = 0.1;

varying vec3 side;
varying vec3 spot;
varying vec3 world;

void vertex() {
	side = NORMAL;
	spot = VERTEX;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 color = TRIM;
	vec2 at = vec2(spot.x + (side.z > 0.0 ? 0.0 : 57.0) + floor(world.x + world.z) * 0.37, spot.y);
	float height = spot.y;
	float dark = 0.0;
	float pixel = fwidth(height);
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	if (abs(side.z) > 0.5) {
		bool facing_front = side.z > 0.0;
		color = facing_front ? front : back;
		if (facing_front ? front_outdoors : back_outdoors) {
			// Red brick, whatever the inside is painted, darkened by years of rain.
			float course = height / 0.075;
			float along = at.x / 0.225 + 0.5 * mod(floor(course), 2.0);
			float mortar = max(step(fract(course), 0.14), step(fract(along), 0.06));
			color = vec3(0.27, 0.09, 0.055) * mix(1.0, mix(0.7, 1.3, noise(floor(vec2(along, course)) * 7.3)), seen(pixel * 9.0));
			color = mix(color, vec3(0.3, 0.26, 0.21), mortar * seen(pixel * 13.0));
			color *= mix(0.9, 1.05, noise(vec2(at.x * 1.3, height * 0.7)));
			color *= 1.0 - 0.08 * smoothstep(0.6, 0.85, noise(vec2(at.x * 6.0, height * 0.5)));
			color *= mix(0.72, 1.0, smoothstep(0.0, 0.7, height + 0.25 * noise(at * 3.0)));  // splashed by rain
			color *= mix(0.86, 1.0, smoothstep(2.6, 2.35, height));
		} else {
			// Rolled on by hand, touched up here and there, and never washed.
			float rolled = noise(at * vec2(1.1, 0.8)) * 0.6 + noise(at * vec2(4.0, 1.6) + 11.0) * 0.4;
			color *= mix(0.9, 1.05, rolled);
			float hands = smoothstep(0.62, 0.9, noise(at * 2.6 + 31.0)) * smoothstep(0.5, 0.95, height) * smoothstep(1.75, 1.2, height);
			color *= 1.0 - 0.13 * hands;
			float scuffs = smoothstep(0.7, 0.95, noise(vec2(at.x * 7.0 + height * 9.0, height * 26.0 - at.x * 2.0))) * smoothstep(0.62, 0.8, noise(at * vec2(0.9, 2.0) + 70.0));
			color *= 1.0 - 0.2 * scuffs * smoothstep(0.9, 0.2, height) * seen(pixel * 20.0);
			color *= mix(0.88, 1.0, smoothstep(0.08, 0.6, height));  // dust
			vec4 near = 1.0 - smoothstep(0.0, 0.5, abs(vec4(spot.x) - (facing_front ? front_corners : back_corners)));
			dark = max(max(near.x, near.y), max(near.z, near.w));
			dark = 1.0 - (1.0 - dark) * smoothstep(-0.1, 0.45, TALL - height) * mix(0.75, 1.0, smoothstep(0.0, 0.35, height));
			if (height < SKIRTING) {
				color = TRIM * mix(0.82, 1.0, noise(vec2(at.x * 5.0, height * 30.0)));
				color *= mix(0.55, 1.0, smoothstep(0.0, 0.03, height));
			} else {
				color *= 1.0 - 0.45 * smoothstep(SKIRTING + 0.012 + pixel, SKIRTING, height);
			}
		}
	}
	ALBEDO = color * (1.0 - 0.28 * dark);
	AO = skylight(world) * (1.0 - 0.4 * dark);
}
