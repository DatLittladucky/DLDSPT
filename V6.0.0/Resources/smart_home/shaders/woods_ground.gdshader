shader_type spatial;
// The floor of the woods: fallen leaves, with mud, moss and the bed of the creek where they show through.
// Each picture has in its see-through part how high it is, so that single leaves lie on the mud instead of fading into it.

#include "infrared.gdshaderinc"

uniform sampler2D cover : filter_linear_mipmap, repeat_disable;  // light, mud, moss, creek
uniform float reach = 100.0;
uniform sampler2D litter : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D litter_bumps : filter_linear_mipmap, repeat_enable;
uniform sampler2D mould : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D mould_bumps : filter_linear_mipmap, repeat_enable;
uniform sampler2D mud : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D mud_bumps : filter_linear_mipmap, repeat_enable;
uniform sampler2D moss : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D pebbles : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D pebbles_bumps : filter_linear_mipmap, repeat_enable;
global uniform float snow;
global uniform float wet;
global uniform vec3 sky_light;

const mat2 TURNED = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));

varying vec2 at;
varying vec3 up;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	up = NORMAL;
}

void fragment() {
	float damp = 0.35 + 0.65 * wet;  // it is never quite dry
	vec4 there = texture(cover, at / (2.0 * reach) + 0.5);
	float light = there.r * 1.25;
	// Fresh leaves and rotten ones in patches. They repeat at different sizes and angles, so it doesn't show.
	vec2 one = at * 0.52;
	vec2 other = TURNED * at * 0.37;
	vec4 fresh = texture(litter, one);
	vec4 rotten = texture(mould, other);
	float patches = smoothstep(0.3, 0.7, (light - 1.0) * 2.5 + 0.55 + (fresh.a - rotten.a) * 0.6);
	vec4 ground = mix(rotten, fresh, patches);
	vec2 slope = mix((texture(mould_bumps, other).xy - 0.5) * TURNED, texture(litter_bumps, one).xy - 0.5, patches) * 1.5;
	float rough = 0.95;
	float puddle = 0.0;

	if (there.b > 0.03) {
		vec4 green = texture(moss, TURNED * at * 0.6);
		float grows = smoothstep(0.35, 0.75, there.b + (green.a - ground.a) * 0.45);
		ground = mix(ground, green, grows);
		slope *= 1.0 - 0.5 * grows;
	}
	if (there.g > 0.03) {
		vec2 here = at * 0.44;
		vec4 dirt = texture(mud, here);
		float bare = smoothstep(0.3, 0.6, there.g * 1.45 - (ground.a - 0.5) * 0.5);
		ground = mix(ground, dirt, bare);
		slope = mix(slope, (texture(mud_bumps, here).xy - 0.5) * 2.4, bare);
		float low = textureLod(mud, at * 0.13, 4.5).a;
		puddle = bare * smoothstep(0.62, 0.85, there.g) * smoothstep(0.50 + damp * 0.13, 0.43 + damp * 0.11, low);
		rough = mix(rough, 0.7, bare);
		// Ragged edges, and leaves lying in the water.
		puddle *= smoothstep(0.25, 0.6, 1.0 - rotten.a + (dirt.a - 0.5) * 0.8) * (1.0 - smoothstep(0.6, 0.75, fresh.a) * 0.85);
	}
	if (there.a > 0.03) {
		vec2 here = TURNED * at * 0.7;
		vec4 stones = texture(pebbles, here);
		float bed = smoothstep(0.35, 0.65, there.a + (stones.a - 0.5) * 0.4);
		ground = mix(ground, stones * vec4(0.75, 0.72, 0.62, 1.0), bed);
		slope = mix(slope, ((texture(pebbles_bumps, here).xy - 0.5) * 2.0) * TURNED, bed);
		rough = mix(rough, 0.5, bed);
	}
	vec3 color = ground.rgb * (1.0 - 0.3 * damp);
	rough = mix(rough, rough * 0.6, damp);
	color = as_lit(color, 0.36 - 0.16 * there.g - 0.12 * there.a, CAMERA_VISIBLE_LAYERS);
	color = mix(color, color * 0.6, puddle);
	rough = mix(rough, 0.04, puddle);
	slope *= 1.0 - puddle;
	float white = snow * smoothstep(1.15, 0.6, 1.6 - snow - ground.a * 0.4) * (1.0 - 0.6 * there.a);
	color = mix(color, vec3(0.80, 0.84, 0.90), white);
	slope *= 1.0 - 0.7 * white;
	vec3 bumped = normalize(normalize(up) + vec3(slope.x, 0.0, -slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(bumped, 0.0)).xyz);
	ALBEDO = color * light;
	ROUGHNESS = rough;
	SPECULAR = 0.3;
	// Water in the hollows of the trail has the sky in it.
	float glance = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	EMISSION = sky_light * puddle * (0.13 + 0.6 * glance) * (1.0 - white);
	if ((CAMERA_VISIBLE_LAYERS & SEES_INFRARED) != 0u) {
		// Still water gives the camera's own light back unevenly, in streaks.
		float ripple = smoothstep(0.45, 0.62, texture(mud_bumps, at * vec2(0.6, 2.3)).x);
		EMISSION += vec3(0.012 + 0.05 * ripple + 0.12 * glance) * puddle * (1.0 - white);
	}
}
