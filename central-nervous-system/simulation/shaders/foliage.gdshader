shader_type spatial;
// Turns smooth balls into something that passes for leaves. The vertex colour says which green,
// and its alpha how ragged.

varying vec3 spot;

float random(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float noise(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = smoothstep(0.0, 1.0, fract(p));
	vec2 o = vec2(0.0, 1.0);
	return mix(mix(mix(random(cell), random(cell + o.yxx), f.x), mix(random(cell + o.xyx), random(cell + o.yyx), f.x), f.y),
		mix(mix(random(cell + o.xxy), random(cell + o.yxy), f.x), mix(random(cell + o.xyy), random(cell + o.yyy), f.x), f.y), f.z);
}

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float bump = noise(spot * 3.2) * 0.6 + noise(spot * 8.0) * 0.4;
	VERTEX += normalize(NORMAL) * (bump - 0.55) * COLOR.a;
}

void fragment() {
	float leaves = noise(spot * 13.0) * 0.55 + noise(spot * 34.0) * 0.45;
	vec3 green = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
	ALBEDO = green * mix(0.25, 1.5, leaves) * mix(0.8, 1.15, noise(spot * 1.7));
	vec3 lean = vec3(noise(spot * 17.0), noise(spot * 17.0 + 40.0), noise(spot * 17.0 + 80.0)) - 0.5;
	NORMAL = normalize(NORMAL + lean * 1.3);
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
