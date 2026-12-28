shader_type spatial;
render_mode cull_disabled;
// Leaves, cut out of little cards. Which card it is is the whole part of UV, and the place on it the rest. The normals
// belong to the crown as a whole, because light falls on a tree and not on its cards.

#include "noise.gdshaderinc"
#include "infrared.gdshaderinc"

global uniform float snow;

varying vec3 out_way;
varying vec3 spot;

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	out_way = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	// No leaf is smaller than a few pixels, so trees far away don't turn into dust.
	float pixel = max(length(dFdx(UV)), length(dFdy(UV)));
	float rows = floor(clamp(0.4 / pixel, 1.0, 6.0));
	vec2 card = floor(UV);
	float leaf = -1.0;
	vec2 dice = vec2(0.0);
	for (int layer = 0; layer < 2 && leaf < 0.0; layer++) {
		vec2 at = fract(UV) * rows + float(layer) * 0.5;
		vec2 cell = floor(at) + float(layer) * 31.0;
		dice = vec2(random(cell + card * vec2(7.3, 3.7)), random(cell + card * vec2(3.1, 5.9) + 17.0));
		vec2 q = fract(at) - 0.5 + (dice.yx - 0.5) * 0.2;
		float turn = dice.x * 6.283;
		q = vec2(q.x * cos(turn) - q.y * sin(turn), q.x * sin(turn) + q.y * cos(turn));
		leaf = 0.3 * (1.0 - 4.0 * q.x * q.x) - abs(q.y);
	}
	if (leaf < 0.0 || distance(fract(UV), vec2(0.5)) > 0.42 + 0.14 * dice.y) {
		discard;
	}
	vec3 green = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
	green *= mix(0.62, 1.3, dice.y) * mix(0.8, 1.18, noise3(spot * 1.3)) * mix(0.85, 1.1, smoothstep(0.0, 0.12, leaf));
	green = mix(green, green * vec3(1.5, 1.15, 0.5), 0.25 * step(0.9, dice.x));  // a few are yellow
	vec3 way = normalize(normalize(out_way) + (vec3(dice, random(dice)) - 0.5) * 0.9);
	float cover = smoothstep(0.35, 0.9, snow) * smoothstep(0.0, 0.5, way.y + 0.4 * (dice.y - 0.5));
	ALBEDO = mix(as_lit(green, 0.5, CAMERA_VISIBLE_LAYERS), vec3(0.8, 0.84, 0.9), cover);
	NORMAL = normalize((VIEW_MATRIX * vec4(way, 0.0)).xyz);
	BACKLIGHT = green * 0.45 * (1.0 - cover);
	ROUGHNESS = 0.85;
	SPECULAR = 0.15;
}
