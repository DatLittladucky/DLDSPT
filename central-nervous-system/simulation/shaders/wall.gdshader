shader_type spatial;
// One wall piece: a paint colour per side, a baseboard indoors, siding outdoors, trim on the edges.

uniform vec3 front : source_color = vec3(0.85);
uniform vec3 back : source_color = vec3(0.85);
uniform bool front_outdoors = false;
uniform bool back_outdoors = false;
const vec3 TRIM = vec3(0.86, 0.85, 0.81);

varying vec3 side;
varying float height;

void vertex() {
	side = NORMAL;
	height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	vec3 color = TRIM;
	if (abs(side.z) > 0.5) {
		bool facing_front = side.z > 0.0;
		color = facing_front ? front : back;
		if (facing_front ? front_outdoors : back_outdoors) {
			float board = fract(height * 5.5);
			color *= 0.75 + 0.25 * smoothstep(0.0, 0.15 + fwidth(height * 5.5), board);
		} else if (height < 0.1) {
			color = TRIM;
		}
	}
	ALBEDO = color;
	ROUGHNESS = 0.9;
}
