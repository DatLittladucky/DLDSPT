// What a camera's own infrared LEDs make of a colour. Cloth, skin and leaves throw most of that light back, whatever
// colour they are to us, so next to them only what is really black stays black. `pale` is how much they throw back.

const uint SEES_INFRARED = 1048576u;  // Layers.SEE_INFRARED: only a camera with its night vision on has it

vec3 as_lit(vec3 color, float pale, uint layers) {
	if (pale <= 0.0 || (layers & SEES_INFRARED) == 0u) {
		return color;
	}
	return vec3(pale * (0.16 + 1.8 * sqrt(dot(color, vec3(0.3, 0.59, 0.11)))));
}
