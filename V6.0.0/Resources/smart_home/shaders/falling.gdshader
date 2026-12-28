shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
// Rain and snow. They have no place of their own: every drop falls through a box around whoever is looking, and what
// leaves it on one side comes back on the other. INSTANCE_CUSTOM is where in the box a drop starts, and its own dice.

#include "infrared.gdshaderinc"

uniform vec3 box = vec3(15.0, 9.0, 15.0);
uniform float speed = 9.0;
/// How wide a drop is, and how long the streak it leaves.
uniform vec2 size = vec2(0.005, 0.3);
uniform vec2 wind = vec2(0.9, 0.4);
/// How far it drifts about on its way down.
uniform float wander = 0.0;
uniform float strength = 0.5;
/// Where there's a roof: from x and z to x and z.
uniform vec4 dry = vec4(0.0);
global uniform vec3 sky_light;

varying float faint;
varying float away;

void vertex() {
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	float own = INSTANCE_CUSTOM.w;
	vec3 way = vec3(wind.x, -speed * mix(0.85, 1.15, own), wind.y);
	vec3 at = INSTANCE_CUSTOM.xyz * box + way * TIME;
	at.xz += wander * vec2(sin(TIME * (0.6 + own) + own * 40.0), cos(TIME * (0.9 - 0.4 * own) + own * 70.0));
	at = mod(at - eye, box) - box * 0.5 + eye;
	away = distance(at, eye);
	// Never thinner than a dot, but fainter instead.
	float dot_size = 2.0 * away / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float wide = max(size.x, dot_size);
	faint = size.x / wide * smoothstep(0.0, 1.0, 0.5 * box.x - away) * smoothstep(0.25, 0.7, away);
	vec3 along = wander > 0.0 ? INV_VIEW_MATRIX[1].xyz : normalize(way);
	vec3 side = normalize(cross(along, eye - at));
	vec3 corner = at + side * VERTEX.x * wide + along * VERTEX.y * max(size.y, wide);
	if (at.x > dry.x && at.z > dry.y && at.x < dry.z && at.z < dry.w) {
		corner = eye;  // nowhere
	}
	VERTEX = (inverse(MODEL_MATRIX) * vec4(corner, 1.0)).xyz;
}

void fragment() {
	vec2 off = abs(UV - 0.5) * 2.0;
	float shape = wander > 0.0 ? 1.0 - smoothstep(0.5, 1.0, length(off)) : (1.0 - off.y * off.y);
	bool lit_by_camera = (CAMERA_VISIBLE_LAYERS & SEES_INFRARED) != 0u;
	// Close to a camera with its night vision on, they shine.
	ALBEDO = lit_by_camera ? vec3(1.0) : sky_light * 1.1 + 0.02;
	ALPHA = clamp(shape * faint * strength * (lit_by_camera ? 6.0 / (1.0 + away * away * 0.25) : 1.0), 0.0, 1.0);
}
