shader_type spatial;
// Planks (0), tiles (1), carpet (2), concrete (3) or a plastered ceiling (4), laid out in world space so they line up.

#include "noise.gdshaderinc"

uniform vec3 color : source_color = vec3(0.6);
uniform int pattern = 0;
// The room's walls as (low x, low z, high x, high z), and the ways through them as (from x, from z, to x, to z).
uniform vec4 walls = vec4(-1000.0, -1000.0, 1000.0, 1000.0);
uniform vec4 ways[8];
uniform int way_count = 0;

varying vec3 world;

// 1 on a seam between cells.
float seam(float v, float width) {
	float edge = abs(fract(v) - 0.5) * 2.0;
	float blur = fwidth(v) * 2.0;
	return smoothstep(1.0 - width - blur, 1.0, edge) * seen(fwidth(v));
}

// Less light gets into the corners between floor and wall, but not in a doorway.
float corners(vec2 at) {
	vec2 low = at - walls.xy;
	vec2 high = walls.zw - at;
	vec4 near = 1.0 - smoothstep(0.0, 0.55, vec4(low, high));
	float dark = 1.0 - (1.0 - near.x) * (1.0 - near.y) * (1.0 - near.z) * (1.0 - near.w);
	for (int i = 0; i < way_count; i++) {
		vec2 along = ways[i].zw - ways[i].xy;
		float t = clamp(dot(at - ways[i].xy, along) / dot(along, along), 0.0, 1.0);
		dark *= smoothstep(0.1, 0.7, distance(at, ways[i].xy + along * t));
	}
	return dark;
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 at = world.xz;
	vec3 c = color;
	float worn = noise(at * 0.9) * 0.5 + noise(at * 2.7 + 9.0) * 0.3 + noise(at * 8.0) * 0.2;
	float fine = length(fwidth(at));
	ROUGHNESS = 0.6;
	SPECULAR = 0.4;
	if (pattern == 0) {
		const float WIDE = 0.13;
		float row = floor(at.y / WIDE);
		float along = at.x / mix(0.8, 1.7, random(vec2(row, 3.0))) + random(vec2(row, 7.0)) * 9.0;
		vec2 plank = vec2(floor(along), row);
		float own = random(plank);
		// Growth rings, cut lengthways: long streaks that wander, different on every plank.
		float wander = noise(vec2(at.x * 1.6 + own * 70.0, at.y * 9.0 + own * 30.0));
		float ring = abs(fract(at.y / WIDE * 3.4 + wander * 2.2 + own * 5.0) - 0.5) * 2.0;
		float fibre = noise(vec2(at.x * 5.0 + own * 40.0, at.y * 120.0));
		c *= mix(0.84, 1.1, own);
		c = mix(c, c * vec3(1.1, 0.94, 0.78), 0.7 * random(plank + 40.0));
		c *= mix(1.0, mix(0.9, 1.04, smoothstep(0.0, 0.8, ring)), seen(fine * 26.0));
		c *= mix(0.88, 1.08, noise(vec2(at.x * 1.1 + own * 50.0, at.y * 24.0)));
		c *= mix(1.0, mix(0.9, 1.07, fibre), seen(fine * 120.0));
		c *= 1.0 - 0.3 * max(seam(at.y / WIDE, 0.02), 0.8 * seam(along, 0.004)) * mix(0.35, 1.0, noise(at * 1.9 + 50.0));
		c *= mix(0.82, 1.1, worn);
		ROUGHNESS = mix(0.34, 0.6, worn);
	} else if (pattern == 1) {
		vec2 tile = at / 0.4;
		float own = random(floor(tile));
		float vein = noise(at * 6.0 + own * 30.0);
		c *= mix(0.94, 1.04, own) * mix(0.93, 1.04, vein);
		float grout = max(seam(tile.x, 0.022), seam(tile.y, 0.022));
		c = mix(c, color * mix(0.55, 0.85, noise(at * 1.3 + 4.0)), grout * 0.8);
		c *= mix(0.87, 1.05, worn);
		ROUGHNESS = mix(0.25, 0.45, worn) + 0.4 * grout;
	} else if (pattern == 2) {
		float pile = noise(at * 55.0) * 0.6 + noise(at * 22.0) * 0.4;
		float trodden = noise(vec2(at.x * 1.1 + 3.0, at.y * 3.5));
		c *= mix(1.0, mix(0.78, 1.14, pile), seen(fine * 40.0)) * mix(0.86, 1.08, trodden) * mix(0.88, 1.05, worn);
		ROUGHNESS = 1.0;
		SPECULAR = 0.05;
	} else if (pattern == 3) {
		c *= mix(0.8, 1.12, worn) * mix(1.0, mix(0.86, 1.1, noise(at * 45.0)), seen(fine * 45.0));
		vec2 joint = abs(fract((at + 0.7) / 2.2) - 0.5) * 2.2;
		c *= 1.0 - 0.45 * smoothstep(1.1 - 0.012 - fine, 1.1 - 0.004, max(joint.x, joint.y)) * min(1.0, 0.02 / fine);
		// One long crack, that weeds have moved into.
		float crack = abs(at.x * 0.55 + at.y * 0.83 - 9.3 + 0.35 * noise(at * 1.3) + 0.08 * noise(at * 9.0));
		c *= 1.0 - 0.5 * smoothstep(0.007 + fine * 0.6, 0.0, crack) * step(0.3, noise(at * 0.9 + 30.0));
		c = mix(c, vec3(0.05, 0.09, 0.03), smoothstep(0.02, 0.0, crack) * step(0.72, noise(at * 5.0)));
		ROUGHNESS = 0.95;
	} else {
		c *= mix(0.93, 1.02, worn);
		c = mix(c, c * vec3(0.93, 0.86, 0.72), 0.5 * smoothstep(0.72, 0.85, noise(at * 0.75 + 17.0)));
		ROUGHNESS = 1.0;
	}
	float dark = corners(at);
	ALBEDO = c * (1.0 - 0.3 * dark);
	AO = skylight(world) * (1.0 - 0.45 * dark);
}
