shader_type spatial;
// Everything that is painted, glazed, wooden, woven, furry, metal or skin. The colour is in the mesh, and its alpha says
// which of those it is (see shapes.gd). CUSTOM0 is the place on the part itself, with x along the grain.

#include "noise.gdshaderinc"

varying vec3 spot;
varying vec3 world;

void vertex() {
	spot = CUSTOM0.xyz;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 color = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
	float made_of = COLOR.a;
	float pixel = length(fwidth(spot));  // in metres
	float worn = noise3(spot * 3.1) * 0.6 + noise3(spot * 9.0) * 0.4;
	vec3 lean = vec3(0.0);
	ROUGHNESS = 0.7;
	SPECULAR = 0.4;
	if (made_of > 0.92) {  // paint
		color *= mix(0.92, 1.05, worn);
	} else if (made_of > 0.77) {  // glaze
		color *= mix(0.96, 1.02, worn);
		ROUGHNESS = 0.22;
	} else if (made_of > 0.62) {  // wood
		float wave = noise3(spot * vec3(1.2, 6.0, 6.0));
		float ring = abs(fract(spot.y * 31.0 + spot.z * 23.0 + wave * 5.0) - 0.5) * 2.0;
		float fibre = noise3(spot * vec3(6.0, 95.0, 95.0));
		color *= mix(1.0, mix(0.9, 1.04, smoothstep(0.0, 0.9, ring)), seen(pixel * 31.0));
		color *= mix(1.0, mix(0.88, 1.08, fibre), seen(pixel * 95.0));
		color *= mix(0.84, 1.1, noise3(spot * vec3(1.0, 5.0, 5.0) + 20.0) * 0.6 + noise3(spot * vec3(2.0, 19.0, 19.0)) * 0.4);
		ROUGHNESS = mix(0.42, 0.6, worn);
	} else if (made_of > 0.47) {  // cloth
		float weave = noise3(spot * 60.0);
		float crumple = noise3(spot * 7.0 + 3.0);
		color *= mix(0.8, 1.12, crumple) * mix(1.0, mix(0.85, 1.12, weave), seen(pixel * 60.0));
		lean = (vec3(noise3(spot * 11.0), noise3(spot * 11.0 + 40.0), noise3(spot * 11.0 + 80.0)) - 0.5) * 0.55;
		color += 0.09 * color * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
		ROUGHNESS = 1.0;
		SPECULAR = 0.1;
	} else if (made_of > 0.32) {  // metal, with a made-up room to reflect
		vec3 seen_there = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
		color *= mix(0.55, 1.25, smoothstep(-0.5, 0.9, seen_there.y + 0.25 * sin(seen_there.x * 5.0)));
		ROUGHNESS = 0.3;
		SPECULAR = 0.8;
	} else if (made_of > 0.17) {  // fur
		float tufts = noise3(spot * vec3(16.0, 34.0, 34.0));
		color *= mix(0.72, 1.18, tufts) * mix(0.85, 1.12, noise3(spot * 6.0));
		lean = (vec3(noise3(spot * 30.0), noise3(spot * 30.0 + 40.0), noise3(spot * 30.0 + 80.0)) - 0.5) * 0.8;
		ROUGHNESS = 1.0;
		SPECULAR = 0.1;
	} else {  // skin
		color *= mix(0.93, 1.05, worn);
		color = mix(color, color * vec3(1.12, 0.86, 0.8), 0.5 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0));
		ROUGHNESS = 0.55;
		SPECULAR = 0.35;
	}
	NORMAL = normalize(NORMAL + lean);
	ALBEDO = color;
	AO = skylight(world);
	AO_LIGHT_AFFECT = 0.0;
}
