shader_type spatial;
render_mode cull_disabled;
// Skin and clothes. Vertex colour: red is how much light gets there, green is the outer layer, blue is where a beard
// grows, alpha is how far back it is (0.5 is the middle). UV2 is where it is on somebody 1.8 metres tall.

#include "infrared.gdshaderinc"

uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D word : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 tiles = vec2(1.0);
uniform vec3 dye = vec3(1.0);
uniform vec3 under = vec3(1.0);
uniform float rough = 0.85;
uniform float shine = 0.3;
uniform float bumpy = 0.0;
/// Reflective bands: the height of two of them, half their width, and whether they also go over the shoulders.
uniform vec4 bands = vec4(-1.0, -1.0, 0.025, 0.0);
/// The straps of a backpack.
uniform vec4 straps : source_color = vec4(0.0);
uniform vec4 beard : source_color = vec4(0.0);
uniform vec4 gloves : source_color = vec4(0.0);
uniform bool chequered = false;
/// Cut off where the blue is more than a half.
uniform bool trimmed = false;
uniform bool says = false;
/// How light it is in infrared.
uniform float pale = 0.40;
/// 1 when something with claws has been at them.
uniform float torn = 0.0;

/// Four cuts side by side, each with its own ends. Gives how deep they are here, and how soaked it is around them.
vec2 claws(vec2 at, vec2 middle, float turn, float long, float apart) {
	vec2 p = at - middle;
	p = vec2(cos(turn) * p.x + sin(turn) * p.y, cos(turn) * p.y - sin(turn) * p.x);
	p.y += p.x * p.x * 0.45 + 0.0022 * sin(p.x * 27.0 + middle.y * 40.0);
	float lane = clamp(floor(p.y / apart + 2.0), 0.0, 3.0);
	float own = fract(sin(lane * 7.3 + middle.x * 91.0) * 437.5);
	float part = p.x / long * 2.0 + (own - 0.5) * 0.45;
	float wide = max(apart * (0.13 + 0.12 * own) * sqrt(max(0.0, 1.0 - part * part)), 0.0001);
	float off = abs(p.y - (lane - 1.5) * apart);
	float ragged = 0.35 * apart * fract(sin(dot(floor(at * 260.0), vec2(12.9898, 78.233))) * 43758.5453);
	return vec2((1.0 - smoothstep(wide * 0.45, wide, off)) * step(abs(part), 1.0), (1.0 - smoothstep(wide * 0.8, wide + apart * 1.1 + ragged, off)) * (1.0 - smoothstep(0.7, 1.35, abs(part))));
}

void fragment() {
	if (trimmed && COLOR.b > 0.5) {
		discard;
	}
	vec3 color = texture(picture, UV * tiles).rgb * mix(under, dye, COLOR.g);
	float glint = shine;
	float back = step(0.5, COLOR.a);
	if (chequered && UV.x > 1.5) {
		vec2 square = floor(vec2(fract(UV.x) * 44.0, UV.y * 3.0));
		color = vec3(mod(square.x + square.y, 2.0) * 0.65 + 0.02);
	}
	if (straps.a > 0.0) {
		float side = abs(UV2.x) - 0.3 * max(1.3 - UV2.y, 0.0) * (1.0 - back);
		float strap = smoothstep(0.078, 0.082, side) * smoothstep(0.128, 0.124, side) * smoothstep(1.08, 1.1, UV2.y) * (1.0 - back * step(UV2.y, 1.38));
		color = mix(color, straps.rgb * (0.8 + 0.4 * step(0.012, abs(side - 0.103))), strap);
	}
	float band = 0.0;
	if (bands.z > 0.0) {
		band = max(step(abs(UV2.y - bands.x), bands.z), step(abs(UV2.y - bands.y), bands.z));
		band = max(band, bands.w * step(abs(abs(UV2.x) - 0.105), 0.025) * step(bands.y, UV2.y));
		color = mix(color, vec3(0.62, 0.64, 0.66), band);
		glint = mix(glint, 0.9, band);
	}
	if (says) {
		vec2 at = mix(vec2((0.05 - UV2.x) / 0.09, (1.36 - UV2.y) / 0.0225), vec2((UV2.x + 0.13) / 0.26, (1.375 - UV2.y) / 0.065), back);
		if (all(greaterThan(at, vec2(0.0))) && all(lessThan(at, vec2(1.0)))) {
			color = texture(word, at).rgb;
		}
	}
	if (beard.a > 0.0 && COLOR.b > 0.0) {
		vec2 hair = floor(UV * vec2(900.0, 600.0));
		float strand = fract(sin(dot(hair, vec2(12.9898, 78.233))) * 43758.5453);
		color = mix(color, beard.rgb * (0.7 + 0.6 * strand), smoothstep(0.1, 0.75, COLOR.b + strand * 0.25 - 0.12) * beard.a);
	}
	if (gloves.a > 0.0) {
		color = mix(color, gloves.rgb * (0.8 + 0.4 * fract(UV.x * 90.0)), step(UV2.y, 0.99) * step(0.13, abs(UV2.x)));
	}
	if ((CAMERA_VISIBLE_LAYERS & SEES_INFRARED) != 0u) {
		// Whoever lies hurt is picked out a little more from the ground they are lying on.
		color = mix(min(as_lit(color, pale, CAMERA_VISIBLE_LAYERS) * mix(1.0, 1.35, torn), vec3(0.9)), vec3(1.0), band);  // straight back at the camera
		EMISSION = vec3(0.6) * band;
	}
	float wetness = 0.0;
	if (torn > 0.0) {
		vec2 cut = back < 0.5 ? max(claws(UV2, vec2(0.03, 1.22), -0.72, 0.44, 0.036), max(claws(UV2, vec2(-0.02, 1.60), 1.0, 0.2, 0.021), claws(UV2, vec2(0.13, 0.74), 1.25, 0.32, 0.031)))
			: max(claws(UV2, vec2(-0.02, 1.24), 0.68, 0.5, 0.038), claws(UV2, vec2(-0.12, 0.70), 1.75, 0.3, 0.03));
		cut = max(cut, claws(UV2, vec2(0.27, 1.02), 1.35, 0.2, 0.02));
		color = mix(color, color * vec3(0.30, 0.07, 0.06) + vec3(0.022, 0.001, 0.001), cut.y * 0.88 * torn);
		color = mix(color, vec3(0.085, 0.004, 0.003), cut.x * torn);
		wetness = max(cut.x, cut.y * 0.6) * torn;
	}
	ALBEDO = color * mix(0.35, 1.0, COLOR.r);
	ROUGHNESS = mix(rough, 0.3, wetness);
	SPECULAR = glint;
	if (bumpy > 0.0) {
		NORMAL_MAP = texture(bumps, UV).rgb;
		NORMAL_MAP_DEPTH = bumpy;
	}
}
