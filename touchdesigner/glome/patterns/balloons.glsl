// Hot air balloons at night. They take off all around you, rise from behind the horizon and float up and away.
//
// They are solid shapes in a real sky with you in the middle, so one that takes off nearby is big, you see it from below
// as it climbs, and it shrinks as it leaves. Distances are in balloons: the round part of one is 2 wide. Now and then
// the burner fires, and that lights the whole balloon up from the inside.

uniform float uLaunches; // counts up by 1 for every balloon. Loops at 1024.
uniform float uEvery;    // seconds from one to the next
uniform float uSize;
uniform float uWind;
uniform float uBrightness;

#include "../../sphere_glsl"
#include "../../random_glsl"

out vec4 fragColor;

const float FLIGHT = 60.0; // seconds
const int MOST = 60;

const vec3 COLORS[12] = vec3[](
	vec3(1.0, 0.02, 0.0), vec3(1.0, 0.65, 0.0), // red and yellow
	vec3(0.0, 0.10, 1.0), vec3(0.8, 0.9, 1.0),  // blue and white
	vec3(1.0, 0.22, 0.0), vec3(0.45, 0.0, 1.0), // orange and purple
	vec3(0.0, 0.85, 0.12), vec3(1.0, 0.75, 0.0), // green and yellow
	vec3(1.0, 0.0, 0.40), vec3(0.0, 0.70, 1.0), // pink and sky blue
	vec3(1.0, 0.0, 0.03), vec3(1.0, 0.85, 0.7)); // red and cream

/** Distance to the envelope: a big ball that narrows to the mouth below it. */
float envelope(vec3 p) {
	const float BIG = 1.0, MOUTH = 0.24, LONG = 1.25;
	vec2 q = vec2(length(p.xz), -p.y);
	float b = (BIG - MOUTH) / LONG, a = sqrt(1.0 - b * b), k = dot(q, vec2(-b, a));
	if (k < 0.0)
		return length(q) - BIG;
	if (k > a * LONG)
		return length(q - vec2(0.0, LONG)) - MOUTH;
	return dot(q, vec2(a, b)) - BIG;
}

float basket(vec3 p) {
	vec3 q = abs(p - vec3(0.0, -1.95, 0.0)) - vec3(0.24, 0.2, 0.24);
	return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - 0.04;
}

// They take off below the middles of the six panels on the sides, so they come up inside a panel and not along a pipe.
// These are the directions, in eighths of a turn, in an order that keeps neighbours in time far apart.
const float SITES[6] = float[](1.0, 4.0, 7.0, 3.0, 0.0, 5.0);

/** Where a balloon is, some seconds after it took off. */
vec3 flight(float age, uint id, uint seed) {
	float turn = (SITES[id % 6u] + 0.4 * (random(seed) - 0.5)) * SPHERE_PI / 4.0;
	float away = mix(2.9, 3.5, random(seed + 1u)) + 0.09 * age;
	float up = -2.7 + 0.34 * mix(0.85, 1.15, random(seed + 2u)) * age * age / (age + 5.0);
	float wind = 0.7 * sin(float(id) * 2.0 * SPHERE_PI / 128.0);
	vec2 drift = 0.1 * uWind * age * age / (age + 10.0) * vec2(cos(wind), sin(wind));
	return vec3(away * cos(turn) + drift.x, up, away * sin(turn) + drift.y);
}

void main() {
	vec3 ray = sphereDirection(vUV.st);
	vec3 color = vec3(0.0);
	int count = min(MOST, int(ceil(FLIGHT / uEvery)) + 1);

	// The ones that left first are the farthest away, so the others go in front of them.
	for (int i = count - 1; i >= 0; i--) {
		float n = floor(uLaunches) - float(i);
		uint id = uint(int(n) & 1023), seed = id * 1024u + id;
		float age = (uLaunches - n) * uEvery;
		if (age > FLIGHT)
			continue;
		vec3 middle = flight(age, id, seed);
		float small = uSize * smoothstep(FLIGHT, FLIGHT - 10.0, age);
		if (small < 0.01)
			continue;
		middle /= small;

		vec3 center = middle - vec3(0.0, 0.6, 0.0);
		float far = length(center), along = dot(ray, center);
		if (along < 0.0 || dot(center, center) - along * along > 3.4)
			continue;

		// It turns slowly and swings a little.
		float spin = age * mix(-0.25, 0.25, random(seed + 5u)) + 6.0 * random(seed + 6u);
		float swing = 0.09 * sin(age * 0.8 + 6.0 * random(seed + 7u));
		mat3 pose = mat3(cos(spin), 0.0, sin(spin), 0.0, 1.0, 0.0, -sin(spin), 0.0, cos(spin))
			* mat3(cos(swing), sin(swing), 0.0, -sin(swing), cos(swing), 0.0, 0.0, 0.0, 1.0);

		float t = max(far - 2.4, 0.0), closest = 1e9, at = t;
		for (int step_ = 0; step_ < 28; step_++) {
			vec3 q = pose * (ray * t - middle);
			float d = min(envelope(q), basket(q));
			if (d / max(t, 0.1) < closest) {
				closest = d / max(t, 0.1);
				at = t;
			}
			if (d < 0.004 || t > far + 2.4)
				break;
			t += d;
		}
		float cover = smoothstep(0.022, 0.004, closest);
		if (cover == 0.0)
			continue;
		vec3 q = pose * (ray * at - middle);

		// The burner roars for a couple of seconds at a time.
		float beat = age / mix(5.0, 8.0, random(seed + 8u)) + random(seed + 9u), part = fract(beat);
		float burn = smoothstep(0.0, 0.05, part) * smoothstep(0.42, 0.25, part);
		burn *= 0.85 + 0.15 * sin(age * 31.0) * sin(age * 17.0);

		vec3 paint;
		if (basket(q) < envelope(q)) {
			paint = vec3(0.55, 0.20, 0.03) * (0.7 + 0.8 * burn);
		} else {
			int pair = int((id + id / 6u) % 6u) * 2, style = int(random(seed + 4u) * 2.99);
			float around = atan(q.z, q.x) / (2.0 * SPHERE_PI);
			bool other;
			if (style == 0)
				other = fract(around * 3.0) < 0.5;
			else if (style == 1)
				other = fract(q.y * 0.75 + 0.25) < 0.5;
			else
				other = fract(around * 2.0 + 0.4 * q.y) < 0.5;
			paint = COLORS[pair + (other ? 1 : 0)];
			// Brightest near the flame.
			float low = smoothstep(1.0, -1.5, q.y);
			paint *= 0.62 + burn * mix(0.7, 1.9, low);
			paint = mix(paint, vec3(1.6, 1.0, 0.35), burn * smoothstep(-1.15, -1.45, q.y));
		}
		color = mix(color, paint, cover);
	}
	fragColor = TDOutputSwizzle(vec4(color * uBrightness, 1.0));
}
