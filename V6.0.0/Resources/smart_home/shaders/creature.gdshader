shader_type spatial;
// Skin stretched over bones, so black that mostly its outline shows. Vertex colour: red is how much light gets there,
// alpha how far back it is. UV2 is where it is on somebody 1.8 metres tall.

#include "infrared.gdshaderinc"

uniform sampler2D bumps : filter_linear_mipmap, repeat_enable;
uniform bool eyes = false;
uniform bool teeth = false;

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	// A camera's own infrared light comes back off skin, whatever colour it is by daylight.
	bool lit = (CAMERA_VISIBLE_LAYERS & SEES_INFRARED) != 0u;
	if (eyes) {
		// Like a cat's, they throw light straight back.
		float back = pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
		ALBEDO = vec3(0.01);
		EMISSION = vec3(0.92, 1.0, 0.86) * back * (lit ? 3.5 : 1.6);
		ROUGHNESS = 0.1;
	} else if (teeth) {
		ALBEDO = vec3(0.20, 0.17, 0.12) * COLOR.r;
		ROUGHNESS = 0.4;
	} else {
		// Ribs, and the knobs of its spine.
		float trunk = smoothstep(1.0, 1.06, UV2.y) * smoothstep(1.44, 1.36, UV2.y) * smoothstep(0.17, 0.12, abs(UV2.x));
		float ribs = sin((UV2.y + abs(UV2.x) * 0.55) * 150.0);
		float spine = step(0.5, COLOR.a) * smoothstep(0.02, 0.008, abs(UV2.x)) * (0.5 + 0.5 * sin(UV2.y * 190.0)) * smoothstep(0.9, 1.0, UV2.y);
		vec3 leather = texture(bumps, UV * 5.0).rgb - 0.5;
		float hollow = clamp(0.5 + 0.5 * ribs, 0.0, 1.0) * trunk;
		ALBEDO = (vec3(0.011, 0.010, 0.010) + vec3(0.024) * (leather.x + leather.y + 0.2) + vec3(0.016) * spine) * (1.0 - 0.7 * hollow) * COLOR.r + vec3(0.05, 0.052, 0.055) * edge * COLOR.r;
		NORMAL = normalize(NORMAL + vec3(0.0, cos((UV2.y + abs(UV2.x) * 0.55) * 150.0) * 0.4 * trunk, 0.0) + vec3(leather.xy * 0.5, 0.0));
		ROUGHNESS = 0.55;
		SPECULAR = 0.35;
		if (lit) {
			float blotch = texture(bumps, UV * 1.7).x;
			ALBEDO = vec3(0.045 + 0.11 * blotch + 0.05 * spine) * (1.0 - 0.55 * hollow) * COLOR.r + vec3(0.13) * edge * COLOR.r;
			ROUGHNESS = 0.45;
		}
	}
}
