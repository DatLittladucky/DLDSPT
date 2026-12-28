shader_type canvas_item;
// What a small security camera makes of the view: a wide lens, soft detail sharpened again by its chip,
// noise in the shadows, and at night a single infrared channel.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform bool infrared = false;
uniform float noise_seed = 0.0;

const float BULGE = 0.32;

float grain(vec2 cell) {
	return fract(sin(dot(cell, vec2(12.9898, 78.233)) + noise_seed) * 43758.5453) - 0.5;
}

vec3 around(vec2 uv, vec2 pixel, float reach) {
	vec2 d = pixel * reach;
	return (textureLod(screen, uv + d, 0.0).rgb + textureLod(screen, uv - d, 0.0).rgb
		+ textureLod(screen, uv + vec2(d.x, -d.y), 0.0).rgb + textureLod(screen, uv - vec2(d.x, -d.y), 0.0).rgb) * 0.25;
}

void fragment() {
	vec2 off = UV - 0.5;
	vec2 uv = 0.5 + off * (1.0 + BULGE * dot(off, off)) / (1.0 + BULGE * 0.5);
	vec3 sharp = mix(textureLod(screen, uv, 0.0).rgb, around(uv, SCREEN_PIXEL_SIZE, 0.9), 0.6);
	vec3 c = clamp(sharp + (sharp - around(uv, SCREEN_PIXEL_SIZE, 2.6)) * 0.4, 0.0, 1.0);
	float rim = smoothstep(1.0, 0.35, length(off));
	if (infrared) {
		float v = pow(clamp(dot(c, vec3(0.4, 0.4, 0.2)) * 1.25, 0.0, 1.0), 0.8);
		v += grain(floor(FRAGCOORD.xy / 2.0)) * 0.07;
		c = v * rim * vec3(0.78, 1.0, 0.82);
	} else {
		float light = dot(c, vec3(0.3, 0.59, 0.11));
		c = mix(vec3(light), c, 0.8);
		c = c * 0.95 + 0.025;
		c += (grain(floor(FRAGCOORD.xy / 1.5)) * vec3(1.0) + vec3(grain(floor(FRAGCOORD.xy / 3.0) + 7.0), 0.0,
			grain(floor(FRAGCOORD.xy / 3.0) + 31.0)) * 0.6) * mix(0.075, 0.03, light);
		c *= mix(1.0, rim, 0.6);
	}
	COLOR = vec4(c, 1.0);
}
