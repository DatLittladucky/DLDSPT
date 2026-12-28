// What the ground around the house looks like. Shared by the ground itself and the grass that grows on it.

const float KERB = -9.0;
const float FAR_KERB = -14.0;

bool inside(vec2 p, vec2 low, vec2 high) {
	return all(greaterThan(p, low)) && all(lessThan(p, high));
}

// How far a point is into a rectangle. Negative outside.
float into(vec2 p, vec2 low, vec2 high) {
	vec2 d = min(p - low, high - p);
	return min(d.x, d.y);
}

// How far a point is into the flower beds.
float into_beds(vec2 at) {
	float d = into(at, vec2(-1.05, -0.2), vec2(0.0, 3.85));
	d = max(d, into(at, vec2(-1.05, 6.95), vec2(0.0, 11.9)));
	d = max(d, into(at, vec2(0.0, 11.8), vec2(14.0, 12.85)));
	d = max(d, into(at, vec2(0.3, 15.4), vec2(20.4, 16.6)));
	d = max(d, into(at, vec2(0.9, -3.5), vec2(20.4, -2.5)));
	d = max(d, 0.8 - distance(at, vec2(-5.5, 1.2)));
	return d;
}

vec3 lawn(vec2 at) {
	float broad = noise(at * 0.23) * 0.5 + noise(at * 0.9 + 7.0) * 0.5;
	float fine = noise(at * 6.0) * 0.5 + noise(at * 23.0) * 0.5;
	vec3 green = mix(vec3(0.052, 0.098, 0.026), vec3(0.13, 0.175, 0.052), broad * 0.65 + fine * 0.35);
	// Dry patches, and darker clover.
	green = mix(green, vec3(0.2, 0.17, 0.085), 0.65 * smoothstep(0.6, 0.85, noise(at * 0.55 + 30.0)) * mix(0.4, 1.0, fine));
	return mix(green, vec3(0.04, 0.1, 0.035), 0.55 * smoothstep(0.66, 0.8, noise(at * 1.1 + 60.0)));
}
