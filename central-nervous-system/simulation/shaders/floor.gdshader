shader_type spatial;
// Planks (0), tiles (1), carpet (2) or concrete (3), laid out in world space so they line up everywhere.

uniform vec3 color : source_color = vec3(0.6);
uniform int pattern = 0;

varying vec2 at;

float random(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// 1 on a seam between cells, fading out with distance so it never shimmers.
float seam(float v, float width) {
	float edge = abs(fract(v) - 0.5) * 2.0;
	float blur = fwidth(v) * 2.0;
	return smoothstep(1.0 - width - blur, 1.0, edge) * clamp(1.0 - fwidth(v) * 1.5, 0.0, 1.0);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec3 c = color;
	ROUGHNESS = 0.6;
	if (pattern == 0) {
		float row = floor(at.y / 0.18);
		float along = at.x / 1.7 + random(vec2(row, 7.0));
		c *= 0.8 + 0.35 * random(vec2(floor(along), row));
		c *= 1.0 - 0.45 * max(seam(at.y / 0.18, 0.04), seam(along, 0.006));
	} else if (pattern == 1) {
		vec2 tile = at / 0.45;
		c *= 0.93 + 0.12 * random(floor(tile));
		c *= 1.0 - 0.3 * max(seam(tile.x, 0.03), seam(tile.y, 0.03));
		ROUGHNESS = 0.35;
	} else if (pattern == 2) {
		c *= 0.88 + 0.22 * random(floor(at * 45.0));
		ROUGHNESS = 1.0;
	} else {
		c *= 0.94 + 0.1 * random(floor(at * 14.0));
		ROUGHNESS = 0.95;
	}
	ALBEDO = c;
}
