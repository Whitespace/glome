// Shows how loud each speaker is, where that speaker would be: a circle inside a panel that grows with the sound.
//
// Panel 10 is the front, panel 9 the left and panel 7 the right. The four overhead speakers share the two panels at the very
// top, and the subwoofer, which has no direction, gets the panel that's left over.

uniform float uSize; // degrees from the middle of a circle to its edge at full loudness
uniform float uBrightness;

#include "../../sphere_glsl"

out vec4 fragColor;

#define LOUDNESS sTD2DInputs[0] // of each speaker

const int SPEAKERS = 12;

const vec3 PLACES[SPEAKERS] = vec3[](
	vec3(0.573, 0.577, 0.582), vec3(-0.582, 0.577, 0.573),  // left and right: panels 3 and 4
	vec3(-0.004, 0.851, 0.526), vec3(0.004, 0.851, -0.526), // center and subwoofer: panels 10 and 8
	vec3(0.851, 0.526, 0.007), vec3(-0.851, 0.526, -0.007), // sides: panels 9 and 7
	vec3(0.582, 0.577, -0.573), vec3(-0.573, 0.577, -0.582), // back: panels 1 and 6
	vec3(0.357, 0.920, 0.170), vec3(-0.357, 0.920, 0.170),  // overhead, front: panels 2 and 5
	vec3(0.357, 0.920, -0.170), vec3(-0.357, 0.920, -0.170)); // overhead, back: panels 2 and 5

const vec3 COLORS[SPEAKERS] = vec3[](
	vec3(1.0, 0.0, 0.0), vec3(0.0, 0.1, 1.0),
	vec3(1.0, 1.0, 1.0), vec3(0.4, 0.0, 1.0),
	vec3(1.0, 0.25, 0.0), vec3(0.0, 0.7, 1.0),
	vec3(1.0, 0.7, 0.0), vec3(0.0, 1.0, 0.1),
	vec3(1.0, 0.0, 0.35), vec3(0.0, 1.0, 0.5),
	vec3(1.0, 0.45, 0.0), vec3(0.6, 0.0, 1.0));

void main() {
	vec3 ray = sphereDirection(vUV.st), color = vec3(0.0);
	for (int i = 0; i < SPEAKERS; i++) {
		// Two speakers have to fit in one panel at the top.
		float size = uSize * texelFetch(LOUDNESS, ivec2(i, 0), 0).r * (i < 8 ? 1.0 : 0.55);
		float away = degrees(acos(clamp(dot(ray, normalize(PLACES[i])), -1.0, 1.0)));
		color = max(color, COLORS[i] * (1.0 - smoothstep(size - 1.0, size, away)) * step(0.5, size));
	}
	fragColor = TDOutputSwizzle(vec4(color * uBrightness, 1.0));
}
