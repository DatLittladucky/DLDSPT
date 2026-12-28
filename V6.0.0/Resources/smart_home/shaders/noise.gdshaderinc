// Randomness for the other shaders, and what they need to know about the house.

float random(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(random(cell), random(cell + vec2(1.0, 0.0)), f.x),
		mix(random(cell + vec2(0.0, 1.0)), random(cell + vec2(1.0, 1.0)), f.x), f.y);
}

float random3(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float noise3(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = smoothstep(0.0, 1.0, fract(p));
	vec2 o = vec2(0.0, 1.0);
	return mix(mix(mix(random3(cell), random3(cell + o.yxx), f.x), mix(random3(cell + o.xyx), random3(cell + o.yyx), f.x), f.y),
		mix(mix(random3(cell + o.xxy), random3(cell + o.yxy), f.x), mix(random3(cell + o.xyy), random3(cell + o.yyy), f.x), f.y), f.z);
}

// Fades a pattern out once it gets finer than the pixels, or it would shimmer. `size` is how much of the pattern
// goes into a pixel.
float seen(float size) {
	return clamp(1.6 - size * 2.2, 0.0, 1.0);
}

// How much of the sky's light gets somewhere: all of it outside, less inside the house, and least down in the corners.
float skylight(vec3 world) {
	vec2 inside = min(world.xz, vec2(14.0, 11.8) - world.xz);
	float indoors = smoothstep(-0.05, 0.05, min(inside.x, inside.y)) * smoothstep(2.75, 2.6, world.y);
	return mix(1.0, mix(0.42, 0.62, smoothstep(0.0, 1.6, world.y)), indoors);
}
