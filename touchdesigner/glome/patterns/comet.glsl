// Comets cross the dome, each on its own great circle, with a trail fading out behind.

uniform float uPasses; // how many crossings have gone by
uniform float uCount;  // how many comets are up at once
uniform float uWidth;  // width of the head, in radians
uniform float uTrail;  // length of the trail, in radians

#include "../../sphere_glsl"

out vec4 fragColor;

/** A repeatable random number from 0 to 1 (PCG). */
float random(uint seed) {
	seed = seed * 747796405u + 2891336453u;
	seed = ((seed >> ((seed >> 28u) + 4u)) ^ seed) * 277803737u;
	return float((seed >> 22u) ^ seed) / 4294967295.0;
}

/** 1 in the middle, easing to 0 at a distance of 1. */
float soften(float x) {
	return smoothstep(1.0, 0.0, x);
}

vec3 comet(vec3 direction, uint seed, float travelled) {
	// Rise from anywhere on the horizon and pass somewhere high up. Every great circle is back at the horizon
	// after half a turn, so all crossings take the same time.
	float azimuth = random(seed) * 2.0 * SPHERE_PI;
	float turn = azimuth + mix(-1.0, 1.0, random(seed + 1u));
	float height = radians(mix(40.0, 85.0, random(seed + 2u)));
	vec3 start = vec3(cos(azimuth), 0.0, sin(azimuth));
	vec3 aim = vec3(cos(height) * cos(turn), sin(height), cos(height) * sin(turn));
	vec3 pole = normalize(cross(start, aim));

	// Where this point is relative to the path: how far along it, and how far to the side.
	float along = atan(dot(direction, cross(pole, start)), dot(direction, start));
	if (along < -SPHERE_PI / 2.0)
		along += 2.0 * SPHERE_PI;
	float behind = travelled - along;
	float aside = greatCircleDistance(direction, pole);

	float radius = uWidth / 2.0;
	float head = soften(geodesic(direction, travel(start, aim, travelled)) / radius);
	float left = behind < 0.0 ? 0.0 : max(0.0, 1.0 - behind / uTrail);
	float trail = left * left * soften(aside / (radius * mix(0.4, 1.0, left)));

	vec3 color = TDHSVToRGB(vec3(random(seed + 3u), 1.0, 1.0));
	return color * max(head, trail) + vec3(0.6 * head);
}

void main() {
	vec3 direction = sphereDirection(vUV.st);
	vec3 color = vec3(0.0);
	int count = int(uCount);
	for (int i = 0; i < count; i++) {
		float passes = uPasses + float(i) / float(count);
		// The crossing ends once the whole trail has set.
		float travelled = fract(passes) * (SPHERE_PI + uTrail);
		color += comet(direction, uint(passes) * 64u + uint(i) * 4u, travelled);
	}
	fragColor = TDOutputSwizzle(vec4(min(color, 1.0), 1.0));
}
