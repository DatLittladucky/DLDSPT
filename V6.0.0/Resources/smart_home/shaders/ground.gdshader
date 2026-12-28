shader_type spatial;
// The plot: a lawn, flower beds, a street with pavements, a driveway and a path to the porch. Snow settles on all of it.

#include "noise.gdshaderinc"
#include "lawn.gdshaderinc"
#include "infrared.gdshaderinc"

global uniform float snow;
uniform float wet : hint_range(0.0, 1.0) = 0.0;

varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

// Slabs with a joint every `slab` metres, stained and never quite the same colour.
vec3 concrete(vec2 p, float slab, float pixel) {
	vec2 cell = floor(p / slab);
	vec2 joint = abs(fract(p / slab) - 0.5) * slab;
	float line = smoothstep(slab * 0.5 - 0.012 - pixel, slab * 0.5 - 0.004, max(joint.x, joint.y));
	vec3 c = vec3(0.37, 0.355, 0.33) * mix(0.88, 1.06, random(cell)) * mix(0.82, 1.08, noise(p * 2.3) * 0.6 + noise(p * 14.0) * 0.4);
	c *= mix(0.92, 1.05, mix(0.5, noise(p * 60.0), seen(pixel * 60.0)));
	return c * (1.0 - 0.5 * line * min(1.0, 0.02 / pixel));
}

void fragment() {
	float pixel = length(fwidth(at));
	float ragged = (noise(at * 5.0) - 0.5) * 0.14 + (noise(at * 21.0) - 0.5) * 0.08;
	vec3 c = as_lit(lawn(at), 0.40, CAMERA_VISIBLE_LAYERS);
	c *= mix(1.0, mix(0.62, 1.4, noise(at * vec2(55.0, 47.0))), seen(pixel * 50.0));  // the blades themselves

	// Leaves nobody has raked up yet.
	vec2 leaf = fract(at * 5.0) - 0.5 + (vec2(random(floor(at * 5.0)), random(floor(at * 5.0) + 9.0)) - 0.5) * 0.5;
	float fallen = step(0.9 - 0.12 * noise(at * 0.35 + 5.0), random(floor(at * 5.0) + 3.0)) * step(length(leaf * vec2(1.0, 1.8)), 0.17);

	float mulch = smoothstep(-0.03, 0.05, into_beds(at) + ragged);
	c = mix(c, vec3(0.17, 0.085, 0.035) * mix(0.4, 1.7, noise(at * vec2(60.0, 14.0)) * 0.5 + noise(at * vec2(13.0, 55.0)) * 0.5), mulch);

	float path = into(at, vec2(-9.0, 4.75), vec2(-2.3, 6.05));
	float driveway = into(at, vec2(-9.0, 8.1), vec2(-1.1, 11.5));
	float pavement = max(into(at, vec2(-8.85, -400.0), vec2(-7.6, 400.0)), into(at, vec2(-15.5, -400.0), vec2(-14.15, 400.0)));
	float slabs = max(max(path, driveway), pavement);
	float paved = smoothstep(-0.02, 0.03, slabs + ragged * 0.35);
	if (paved > 0.0) {
		vec3 stone = concrete(at + vec2(0.0, 0.3), driveway > 0.0 && pavement < 0.0 ? 2.6 : 1.3, pixel);
		// The car has been leaking a little, for years.
		stone *= 1.0 - 0.5 * smoothstep(0.55, 0.0, length((at - vec2(-4.6, 9.75)) * vec2(0.7, 1.0)) + ragged) - 0.25 * smoothstep(0.3, 0.0, distance(at, vec2(-6.2, 9.9)));
		c = mix(c, stone, paved);
	}
	c *= 1.0 - 0.45 * smoothstep(0.1, 0.0, abs(slabs) + ragged * 0.5) * (1.0 - step(0.06, slabs));  // earth along the edges
	c = mix(c, mix(vec3(0.23, 0.12, 0.04), vec3(0.3, 0.2, 0.09), random(floor(at * 5.0))), fallen * seen(pixel * 5.0) * (1.0 - 0.6 * paved));

	if (at.x < KERB && at.x > FAR_KERB) {
		paved = 1.0;
		float worn = noise(at * vec2(1.4, 0.16));
		c = vec3(0.105, 0.104, 0.106) * mix(0.8, 1.2, worn) * mix(0.8, 1.2, mix(0.5, noise(at * 45.0), seen(pixel * 45.0)));
		float tar = abs(noise(at * 0.75 + 3.0) + 0.25 * noise(at * 3.0) - 0.62);
		c *= 1.0 - 0.55 * smoothstep(0.02 + pixel * 0.4, 0.0, tar) * step(0.45, noise(at * 0.2 + 12.0));  // cracks, sealed
		if (inside(at, vec2(-12.7, -6.5), vec2(-10.9, -2.4)) || inside(at, vec2(-11.2, 14.0), vec2(-9.6, 16.3))) {
			c *= 0.68;  // the water company was here
		}
		float gutter = smoothstep(0.45, 0.0, min(KERB - at.x, at.x - FAR_KERB));
		c = mix(c, vec3(0.2, 0.17, 0.13), 0.45 * gutter * noise(at * 7.0));
		float line = smoothstep(0.075 + pixel * 0.5, 0.055, abs(at.x + 11.5)) * step(fract(at.y / 6.0), 0.6);
		c = mix(c, vec3(0.6, 0.6, 0.57), line * mix(0.35, 0.9, noise(at * 8.0)));
	}
	c *= 1.0 - 0.35 * wet;
	float puddle = wet * paved * smoothstep(0.55, 0.75, noise(at * 0.8 + 90.0));
	c *= 1.0 - 0.4 * puddle;
	float cover = smoothstep(0.35, 0.75, snow * 1.2 + (noise(at * 0.6) * 0.6 + noise(at * 7.0) * 0.4 - 0.5) * 0.4 - paved * 0.15);
	ALBEDO = mix(c, vec3(0.8, 0.84, 0.9), cover);
	ROUGHNESS = mix(mix(0.95, 0.5, wet * paved), 0.12, puddle * (1.0 - cover));
	SPECULAR = 0.3;
}
