shader_type spatial;
// The plot: grass, a street, a driveway and a path to the porch. Snow settles on all of it.

uniform float snow : hint_range(0.0, 1.0) = 0.0;
uniform float wet : hint_range(0.0, 1.0) = 0.0;

varying vec2 at;

float random(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(random(cell), random(cell + vec2(1, 0)), f.x),
		mix(random(cell + vec2(0, 1)), random(cell + vec2(1, 1)), f.x), f.y);
}

bool inside(vec2 p, vec2 low, vec2 high) {
	return all(greaterThan(p, low)) && all(lessThan(p, high));
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float patches = noise(at * 0.6) * 0.6 + noise(at * 7.0) * 0.4;
	vec3 c = mix(vec3(0.05, 0.13, 0.025), vec3(0.14, 0.25, 0.06), patches);
	float paved = 0.0;
	if (at.x < -9.0 && at.x > -14.0) {
		paved = 1.0;
		c = vec3(0.09, 0.09, 0.1) * (0.85 + 0.3 * noise(at * 20.0));
		if (abs(at.x + 11.5) < 0.07 && fract(at.y / 3.0) < 0.5) {
			c = vec3(0.7, 0.62, 0.3);
		}
	} else if (inside(at, vec2(-9.0, 4.8), vec2(-2.3, 6.0)) || inside(at, vec2(-9.0, 8.2), vec2(-2.6, 11.4))) {
		paved = 1.0;
		c = vec3(0.42, 0.41, 0.39) * (0.9 + 0.15 * noise(at * 15.0));
	}
	c *= 1.0 - 0.35 * wet;
	float cover = smoothstep(0.35, 0.75, snow * 1.2 + (patches - 0.5) * 0.4 - paved * 0.15);
	ALBEDO = mix(c, vec3(0.82, 0.86, 0.92), cover);
	ROUGHNESS = mix(0.95, 0.3, wet * paved * (1.0 - cover));
}
