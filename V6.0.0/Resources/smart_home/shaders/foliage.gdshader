shader_type spatial;
// Turns smooth balls into something that passes for leaves. The vertex colour says which green,
// and its alpha how ragged.

#include "noise.gdshaderinc"

varying vec3 spot;

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float bump = noise3(spot * 3.2) * 0.6 + noise3(spot * 8.0) * 0.4;
	VERTEX += normalize(NORMAL) * (bump - 0.55) * COLOR.a;
}

void fragment() {
	float leaves = noise3(spot * 13.0) * 0.55 + noise3(spot * 34.0) * 0.45;
	vec3 green = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
	ALBEDO = green * mix(0.25, 1.5, leaves) * mix(0.8, 1.15, noise3(spot * 1.7));
	vec3 lean = vec3(noise3(spot * 17.0), noise3(spot * 17.0 + 40.0), noise3(spot * 17.0 + 80.0)) - 0.5;
	NORMAL = normalize(NORMAL + lean * 1.3);
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
