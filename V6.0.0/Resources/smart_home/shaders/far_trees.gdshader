shader_type spatial;
render_mode cull_disabled;
// Trees far away: pictures that turn towards whoever looks, but stay upright. What sets one apart from the next is in
// its own data: which picture it is (across and down), whether it's mirrored and how light it is.

uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 many = vec2(5.0, 3.0);
uniform vec2 size = vec2(1280.0, 1152.0);

varying float lit;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec2 away = INV_VIEW_MATRIX[3].xz - root.xz;
	away /= max(length(away), 0.001);
	vec3 side = vec3(away.y, 0.0, -away.x);
	float wide = length(MODEL_MATRIX[0].xyz);
	float tall = length(MODEL_MATRIX[1].xyz);
	vec3 there = root + side * VERTEX.x * wide + vec3(0.0, VERTEX.y * tall, 0.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(there, 1.0)).xyz;
	NORMAL = normalize(inverse(mat3(MODEL_MATRIX)) * normalize(vec3(away.x, 0.9, away.y)));
	UV = (INSTANCE_CUSTOM.xy + vec2(0.5 + (UV.x - 0.5) * INSTANCE_CUSTOM.z, UV.y)) / many;
	lit = INSTANCE_CUSTOM.w;
}

void fragment() {
	vec4 tree = texture(picture, UV);
	vec2 dots = fwidth(UV) * size;
	float away = log2(max(max(dots.x, dots.y), 1.0));
	ALBEDO = tree.rgb * lit;
	ALPHA = tree.a;
	ALPHA_SCISSOR_THRESHOLD = max(0.4 * exp2(-away * 0.6), 0.08);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
