// Bands of color and shadow pour down from the top of the dome, and their tempo climbs forever. It works like a
// Shepard tone: several layers of bands come down at once, each at twice the tempo of the one before, and all of them speed up. The fastest layer fades
// out while a slow one fades in, so after one doubling everything is back where it began and it can go on climbing.

uniform float uCycle;   // how far into the current doubling, 0 to 1. The image at 1 is the same as at 0.
uniform float uSeconds; // how long a doubling takes
uniform float uLayers;  // how many layers there are, one doubling apart
uniform float uSpeed;
uniform float uStripes; // how close together the bands are
uniform float uShadow;  // how much of each layer is shadow, 0 to 1
uniform float uBrightness;
uniform vec3 uColor1;   // the bands always come in this order, with shadow in between
uniform vec3 uColor2;
uniform vec3 uColor3;

#include "../../sphere_glsl"

out vec4 fragColor;

const float TEMPO = 2.0;    // bands a second in the middle layer
const float BANDS = 0.8;    // bands per radian in the middle layer
const float STRETCH = 0.75; // how that changes with each doubling: faster bands are wider, so they move faster still

/** The bands of one layer: soft, brightest in the middle, with shadow in between. */
vec3 bands(float place) {
	float fromMiddle = abs(fract(place) - 0.5);
	float light = smoothstep(max((1.0 - uShadow) / 2.0, 0.001), 0.0, fromMiddle);
	int which = int(mod(floor(place), 3.0));
	return light * (which == 0 ? uColor1 : which == 1 ? uColor2 : uColor3);
}

void main() {
	float fromTop = geodesic(sphereDirection(vUV.st), vec3(0.0, 1.0, 0.0));

	vec3 dark = vec3(1.0);
	int count = int(uLayers);
	for (int i = 0; i < count; i++) {
		float height = (float(i) + uCycle) / float(count);
		float doublings = float(i) + uCycle - float(count) / 2.0;
		float strength = count == 1 ? 1.0 : pow(sin(SPHERE_PI * height), 2.0);

		// The tempo is how fast this grows: TEMPO * 2^doublings.
		float passed = uSpeed * TEMPO * uSeconds / log(2.0) * exp2(doublings);
		float density = uStripes * BANDS * pow(STRETCH, doublings);
		dark *= 1.0 - strength * bands(passed - density * fromTop);
	}
	fragColor = TDOutputSwizzle(vec4((1.0 - dark) * uBrightness, 1.0));
}
