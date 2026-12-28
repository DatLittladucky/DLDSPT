shader_type spatial;
// Glass between a room and the outdoors. By day it's many times brighter outside than in, so from inside, whatever is
// out there looks washed out. From outside it's hardly there.

/// 1 if the front of the wall is outdoors, -1 if the back is.
uniform float outside = 1.0;
/// How bright it is out there, from 0 to 1, and in what colour.
uniform float daylight = 0.0;
uniform vec3 sky : source_color = vec3(1.0);

varying float from_inside;

void vertex() {
	from_inside = step(0.5, -NORMAL.z * outside);
}

void fragment() {
	float veil = from_inside * daylight;
	ALBEDO = vec3(0.7, 0.85, 1.0) * (1.0 - veil);
	EMISSION = sky * veil * 1.8;
	ALPHA = mix(0.1, 0.76, veil);
	ROUGHNESS = 0.1;
	SPECULAR = 0.4;
}
