shader_type canvas_item;
// What an infrared sensor makes of the picture: one channel, gain, grain and a dim rim.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float grain_seed = 0.0;

void fragment() {
	vec3 c = textureLod(screen, SCREEN_UV, 0.0).rgb;
	float v = pow(clamp(dot(c, vec3(0.4, 0.4, 0.2)) * 1.25, 0.0, 1.0), 0.8);
	float grain = fract(sin(dot(floor(FRAGCOORD.xy / 2.0), vec2(12.9898, 78.233)) + grain_seed) * 43758.5453);
	v += (grain - 0.5) * 0.07;
	v *= smoothstep(1.0, 0.35, distance(UV, vec2(0.5)));
	COLOR = vec4(v * vec3(0.78, 1.0, 0.82), 1.0);
}
