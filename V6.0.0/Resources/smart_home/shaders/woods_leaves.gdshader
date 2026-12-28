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
global uniform float snow;

varying vec3 facing;

void vertex() {
	VERTEX.y -= buried * snow;
	facing = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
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
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;  // the plant is round, whichever side of a card is showing
	}
}
