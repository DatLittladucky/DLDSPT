shader_type spatial;
// Bark, rock, wood: anything solid in the woods. Vertex colour: red is how much light gets there.

#include "infrared.gdshaderinc"

uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 tint = vec3(1.0);
uniform float bumpy = 1.0;
/// Moss grows on top of things, and up the side that never gets any sun.
uniform float mossy = 0.0;
uniform float rough = 0.95;
/// Cloth that nobody has pulled tight: creases and sags.
uniform float crumple = 0.0;
global uniform float snow;

varying vec3 facing;
varying vec3 place;

void vertex() {
	facing = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX += NORMAL * crumple * 0.035 * sin(place.x * 7.0 + place.y * 5.0) * sin(place.z * 6.0 - place.y * 9.0);
}

void fragment() {
	vec3 color = texture(picture, UV).rgb * tint;
	if (mossy > 0.0) {
		float light = dot(color, vec3(0.3, 0.59, 0.11));
		float patchy = sin(place.x * 5.1 + place.y * 3.0) * sin(place.z * 4.3 - place.y * 2.1) * 0.25;
		float moss = smoothstep(0.35, 0.95, (facing.y * 0.7 + max(-facing.z, 0.0) * 0.35 + patchy + 0.35 + (0.12 - light)) * mossy);
		color = mix(color, vec3(0.046, 0.060, 0.014) * (0.55 + light * 5.0), moss);
	}
	color = as_lit(color, 0.30, CAMERA_VISIBLE_LAYERS);
	color = mix(color, vec3(0.82, 0.86, 0.92), snow * smoothstep(0.35, 0.75, facing.y));
	ALBEDO = color * mix(0.25, 1.0, COLOR.r);
	ROUGHNESS = rough;
	SPECULAR = 0.25;
	if (bumpy > 0.0) {
		NORMAL_MAP = texture(bumps, UV).rgb;
		NORMAL_MAP_DEPTH = bumpy;
	}
	if (crumple > 0.0) {
		float fold = sin(place.x * 13.0 + place.y * 21.0 + sin(place.z * 7.0) * 2.0);
		float other = sin(place.z * 17.0 - place.y * 12.0 + sin(place.x * 9.0) * 2.0);
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(fold, 0.0, other, 0.0)).xyz * 0.22 * crumple);
		ALBEDO *= 1.0 - 0.08 * crumple * smoothstep(0.3, 1.0, fold * other);
	}
}
