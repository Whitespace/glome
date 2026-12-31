// A ring around the top of the dome that the music pulls out of shape. Low notes push it out at the front and back and high
// notes at the sides, so both halves match and the ring always closes.

uniform float uBeat;
uniform float uSize; // degrees from the top of the dome when it's quiet
uniform float uReach; // degrees the loudest notes push it out
uniform float uWidth; // degrees
uniform float uBrightness;

#include "../../sphere_glsl"

out vec4 fragColor;

#define SPECTRUM sTD2DInputs[0] // loudness of each note, low to high

/** Which note is at this angle around the dome: 0 is the lowest, 1 the highest. */
float noteAt(float angle) {
	float t = fract(angle / (2.0 * SPHERE_PI) * 2.0);
	return 1.0 - abs(2.0 * t - 1.0);
}

/** Loudness of a note, blended with its neighbours so the ring stays round between them. */
float loudness(float note) {
	float n = float(textureSize(SPECTRUM, 0).x), at = note * (n - 1.0), sum = 0.0, weight = 0.0;
	int middle = int(round(at));
	for (int i = middle - 6; i <= middle + 6; i++) {
		float d = (float(i) - at) / 2.2, w = exp(-0.5 * d * d);
		// Past the lowest or highest note, the notes come back the other way.
		int j = i < 0 ? -i : i > int(n) - 1 ? 2 * (int(n) - 1) - i : i;
		sum += w * texelFetch(SPECTRUM, ivec2(j, 0), 0).r;
		weight += w;
	}
	return sum / weight;
}

/** The point of the ring at this angle. */
vec3 ring(float angle) {
	float down = radians(uSize + uReach * loudness(noteAt(angle)));
	return vec3(sin(down) * sin(angle), cos(down), sin(down) * cos(angle));
}

float distanceToSegment(vec3 p, vec3 a, vec3 b) {
	vec3 along = b - a;
	return distance(p, a + along * clamp(dot(p - a, along) / max(dot(along, along), 1e-9), 0.0, 1.0));
}

void main() {
	vec3 ray = sphereDirection(vUV.st);
	float angle = atan(ray.x, ray.z);

	// Follow the ring a little way to both sides, and find where it comes closest.
	const float STEP = 0.035;
	float away = 10.0;
	vec3 last = ring(angle - 20.0 * STEP);
	for (int i = -19; i <= 20; i++) {
		vec3 next = ring(angle + float(i) * STEP);
		away = min(away, distanceToSegment(ray, last, next));
		last = next;
	}

	float thick = radians(uWidth) * (0.5 + 0.7 * uBeat);
	float line = 1.0 - smoothstep(thick - 0.02, thick + 0.02, away);

	// Red for low notes, through green and blue, to pink for high ones. Beats flash white.
	vec3 color = clamp(abs(mod(0.88 * noteAt(angle) * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
	color = mix(color * color, vec3(1.0), 0.8 * uBeat);
	fragColor = TDOutputSwizzle(vec4(color * line * uBrightness * (1.0 + 0.5 * uBeat), 1.0));
}
