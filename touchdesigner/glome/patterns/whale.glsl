// A whale made of light, seen from below, that glows when it sings.

uniform float uAngle; // where it is on its way from left to right, in degrees from the top
uniform float uLoud;  // how loud it sings
uniform float uSwim;  // turns. Every one is a beat of the tail.
uniform float uSize;  // how wide it is, in degrees
uniform float uBrightness;

#include "../../sphere_glsl"

out vec4 fragColor;

/** 1 inside a shape and 0 outside, with an edge of 2 degrees. */
float inside(float distance) {
	return 1.0 - smoothstep(-1.0, 1.0, distance);
}

void main() {
	vec3 direction = sphereDirection(vUV.st);
	// Where this is as seen by the whale: how far behind its nose, and how far to the side. In widths of the whale.
	float along = degrees(atan(-direction.x, direction.y));
	float aside = degrees(asin(direction.z)) / uSize;
	float behind = (uAngle - along) / uSize + 1.1;

	// The tail swings, the head hardly does.
	float loose = clamp(behind / 2.4, 0.0, 1.0);
	aside += 0.28 * loose * loose * sin(2.0 * SPHERE_PI * (uSwim - 0.35 * loose));

	// A round head that gets thinner toward the tail, and then the fin.
	float radius = 0.5 * sqrt(clamp(behind / 0.55, 0.0, 1.0)) * mix(1.0, 0.26, smoothstep(0.6, 2.0, behind));
	float body = inside((abs(aside) - radius) * uSize) * step(0.0, behind) * step(behind, 2.1);
	float side = abs(aside);
	float fin = inside((abs(behind - 2.05 - 0.35 * side) - 0.2 * (1.0 - side / 0.75)) * uSize) * step(side, 0.75);
	float flipper = inside((abs(behind - 0.75 - 0.9 * (side - 0.4)) - 0.17) * uSize) * step(side, 0.95);

	// The song runs through it from the head to the tail.
	float glow = uLoud * mix(1.0, 0.45, clamp(behind / 2.2, 0.0, 1.0));
	vec3 color = mix(vec3(0.0, 0.05, 0.55), vec3(0.0, 0.9, 1.0), glow) + vec3(0.7, 0.1, 0.0) * smoothstep(0.7, 1.0, glow);
	fragColor = TDOutputSwizzle(vec4(color * max(body, max(fin, flipper)) * uBrightness, 1.0));
}
