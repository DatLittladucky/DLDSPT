shader_type spatial;
render_mode cull_disabled;
// Blades of grass in the same colours as the lawn under them, which is lit from above and not from the side.

#include "noise.gdshaderinc"
#include "lawn.gdshaderinc"
#include "infrared.gdshaderinc"

global uniform float snow;

varying vec3 green;

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	green = lawn(root.xz) * mix(0.55, 1.5, UV.y) * mix(0.8, 1.2, random(root.xz));
	green = mix(green, vec3(0.8, 0.84, 0.9), smoothstep(0.5, 0.9, snow));
	VERTEX.y *= 1.0 - 0.7 * smoothstep(0.4, 1.0, snow);
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	ALBEDO = as_lit(green, 0.46, CAMERA_VISIBLE_LAYERS);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
