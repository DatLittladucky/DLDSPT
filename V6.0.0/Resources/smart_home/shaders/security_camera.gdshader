shader_type canvas_item;
// What a cheap security camera makes of the view: a wide plastic lens, a small sensor with some noise that loses some
// colour, and a chip that sharpens what it gets. At night it sees one infrared channel, lit by its own LEDs.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform bool infrared = false;
uniform float noise_seed = 0.0;
uniform vec3 cast = vec3(1.0);

const float BULGE = 0.55;
const float FRINGE = 0.004;

float grain(vec2 cell) {
	return fract(sin(dot(cell, vec2(12.9898, 78.233)) + noise_seed) * 43758.5453) - 0.5;
}

vec3 grain3(vec2 cell) {
	return vec3(grain(cell), grain(cell + 17.0), grain(cell + 41.0));
}

// The lens bends straight lines, and bends red less than blue.
vec3 view(vec2 off, float lod) {
	vec2 bent = off * (1.0 + BULGE * dot(off, off)) / (1.0 + BULGE * 0.5);
	return vec3(textureLod(screen, 0.5 + bent * (1.0 - FRINGE), lod).r, textureLod(screen, 0.5 + bent, lod).g,
		textureLod(screen, 0.5 + bent * (1.0 + FRINGE), lod).b);
}

vec3 around(vec2 off, vec2 reach) {
	return (view(off + reach, 0.0) + view(off - reach, 0.0) + view(off + vec2(reach.x, -reach.y), 0.0)
		+ view(off - vec2(reach.x, -reach.y), 0.0)) * 0.25;
}

void fragment() {
	vec2 off = UV - 0.5;
	vec3 soft = mix(view(off, 0.0), around(off, SCREEN_PIXEL_SIZE * 1.0), 0.45);
	vec3 c = soft + (soft - around(off, SCREEN_PIXEL_SIZE * 3.2)) * 0.45;
	c += max(view(off, 4.0) - 0.62, 0.0) * 0.7;  // bright spots bleed
	float light = clamp(dot(c, vec3(0.3, 0.59, 0.11)), 0.0, 1.0);
	float dark = (1.0 - light) * (1.0 - light);
	float speckle = grain(floor(FRAGCOORD.xy)) * 0.6 + grain(floor(FRAGCOORD.xy / 2.0) + 5.0) * 0.4;
	float edge = smoothstep(0.12, 0.72, length(off));
	if (infrared) {
		float v = pow(clamp(dot(c, vec3(0.36, 0.34, 0.3)) * 1.35, 0.0, 1.0), 0.85) * mix(1.1, 0.3, edge);
		c = (0.035 + v * 0.95 + speckle * 0.13) * vec3(0.96, 1.0, 0.97);
	} else {
		c = mix(vec3(light), c, 0.30);
		c = min(c * 1.06, 1.0) * vec3(0.86, 0.87, 0.82) + vec3(0.055, 0.06, 0.06);
		c += speckle * mix(0.0, 0.3, dark) + grain3(floor(FRAGCOORD.xy / 6.0)) * mix(0.006, 0.05, dark);
		c *= mix(1.0, 0.68, edge);
	}
	COLOR = vec4(infrared ? c : c * cast, 1.0);
}
