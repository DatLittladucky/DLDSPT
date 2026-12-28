shader_type sky;
// Never seen directly. It lights the scene for a camera's own eyes only, brightest from where the camera is,
// which is what its ring of infrared LEDs does.

uniform vec3 toward_camera = vec3(0.0, 0.5, 1.0);
uniform float leds = 1.0;

void sky() {
	float lit = 0.25 + 0.75 * max(dot(EYEDIR, normalize(toward_camera)), 0.0);
	COLOR = AT_CUBEMAP_PASS ? vec3(lit) : vec3(0.008 / leds);
}
