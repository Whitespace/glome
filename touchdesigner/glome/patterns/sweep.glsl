// A band of light crosses the dome from side to side (red), front to back (green), then bottom to top (blue).

uniform float uPhase;    // 0 to 1 over all three sweeps
uniform float uWidth;    // width of the band, in radians
uniform float uStraight; // 1 measures through the air instead of along the surface
uniform float uBrightness;

#include "../../sphere_glsl"

out vec4 fragColor;

const float LOWEST = radians(15.0); // the lowest LEDs are this far above the horizon

void main() {
	vec3 direction = sphereDirection(vUV.st);

	// Each sweep starts and ends with the band just out of sight. The upward one is half as long, so it takes
	// half the time: the band always moves at the same speed.
	float across = SPHERE_PI - 2.0 * LOWEST + uWidth;
	float up = SPHERE_PI / 2.0 - LOWEST + uWidth;
	float travelled = uPhase * (2.0 * across + up);

	int sweep = travelled < across ? 0 : travelled < 2.0 * across ? 1 : 2;
	float at = travelled - float(sweep) * across - uWidth / 2.0;

	// The band is a ring around `start`, and grows from it.
	vec3 start = sweep == 0 ? vec3(1, 0, 0) : sweep == 1 ? vec3(0, 0, -1) : vec3(0, -1, 0);
	at += sweep == 2 ? SPHERE_PI / 2.0 + LOWEST : LOWEST;

	float offset = geodesic(direction, start) - at;
	if (uStraight > 0.5) {
		// Flat slices: the band spreads out and speeds up wherever the surface turns away from it.
		float from = sweep == 2 ? sin(LOWEST) : -cos(LOWEST);
		float progress = (travelled - float(sweep) * across) / (sweep == 2 ? up : across);
		offset = -dot(direction, start) - mix(from - uWidth / 2.0, (sweep == 2 ? 1.0 : cos(LOWEST)) + uWidth / 2.0, progress);
	}

	vec3 color = vec3(0.0);
	color[sweep] = max(0.0, 1.0 - abs(offset) / (uWidth / 2.0));
	fragColor = TDOutputSwizzle(vec4(color * uBrightness, 1.0));
}
