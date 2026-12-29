shader_type spatial;
render_mode cull_disabled;
// Twigs, leaves and fronds: pictures with see-through parts. Vertex colour: red is how much light gets there, green
// is how much of the colour is the plant's own, blue how far the wind moves it.

#include "infrared.gdshaderinc"

uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 tint = vec3(1.0);
uniform float edge = 0.42;
uniform float rough = 0.9;
/// How many dots the picture is wide.
uniform float wide = 1024.0;
/// How far it disappears under the snow.
uniform float buried = 0.0;
/// Fallen leaves drift: thick in places and hardly there in others, and no two the same shade.
uniform float patchy = 0.0;
global uniform float snow;

varying vec3 facing;
varying vec3 place;

void vertex() {
	VERTEX.y -= buried * snow;
	facing = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 leaf = texture(picture, UV);
	// Far away thin things get so faint that they would vanish, so then less will do.
	vec2 dots = fwidth(UV) * wide;
	float away = log2(max(max(dots.x, dots.y), 1.0));
	ALBEDO = mix(as_lit(leaf.rgb * tint, 0.44, CAMERA_VISIBLE_LAYERS), vec3(0.82, 0.86, 0.92), snow * 0.85 * smoothstep(0.05, 0.65, abs(facing.y))) * mix(0.3, 1.0, COLOR.r);
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = max(edge * exp2(-away * 0.6), 0.06);
	ROUGHNESS = rough;
	SPECULAR = 0.2;
	if (patchy > 0.0) {
		float drift = sin(place.x * 1.3 + sin(place.z * 0.9) * 2.0) * sin(place.z * 1.7 - sin(place.x * 0.6) * 2.5);
		float own = fract(sin(dot(floor(place.xz * 6.0), vec2(12.9898, 78.233))) * 43758.5453);
		ALBEDO *= mix(1.0, mix(0.3, 1.25, own) * mix(0.55, 1.1, smoothstep(-0.5, 0.5, drift)), patchy);
		if (drift + own * 0.7 < -0.15 * patchy) {
			ALPHA = 0.0;
		}
	}
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;  // the plant is round, whichever side of a card is showing
	}
}
