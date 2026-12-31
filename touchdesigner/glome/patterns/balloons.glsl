// Hot air balloons at night, seen from far off. They lift off along the horizon, drift farther and farther away, and fade
// into the dark. None of them come overhead.
//
// They shrink as they leave, but they are always drawn upright and straight from the side, so a balloon keeps its shape
// for the whole flight. Distances are in balloons: the round part of one is 2 wide.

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
	vec3 q = abs(p - vec3(0.0, -1.75, 0.0)) - vec3(0.07, 0.06, 0.07);
	return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - 0.02;
}

// They take off below the middles of the six panels on the sides, so most of a flight stays inside one panel.
// These are the directions, in eighths of a turn, in an order that keeps neighbours in time far apart.
const float SITES[6] = float[](1.0, 4.0, 7.0, 3.0, 0.0, 5.0);

/** Where a balloon is, some seconds after it took off. */
vec3 flight(float age, uint id, uint seed) {
	float turn = (SITES[id % 6u] + 0.5 * (random(seed) - 0.5)) * SPHERE_PI / 4.0;
	turn += 0.003 * uWind * age;
	float away = mix(6.0, 7.5, random(seed + 1u)) + 0.28 * age;
	float up = -0.6 + 0.36 * mix(0.8, 1.2, random(seed + 2u)) * age * age / (age + 4.0);
	return vec3(away * cos(turn), up, away * sin(turn));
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
		middle /= uSize;

		float far = length(middle);
		middle /= far;
		if (dot(ray, middle) < 0.0)
			continue;
		vec3 up = normalize(vec3(0.0, 1.0, 0.0) - middle * middle.y), right = cross(middle, up);
		vec2 flat_ = vec2(dot(ray, right), dot(ray, up));
		flat_ *= geodesic(ray, middle) * far / max(length(flat_), 0.00001);
		if (length(flat_ + vec2(0.0, 0.4)) > 1.8)
			continue;

		// It turns slowly and swings a little.
		float spin = age * mix(-0.25, 0.25, random(seed + 5u)) + 6.0 * random(seed + 6u);
		float swing = 0.09 * sin(age * 0.8 + 6.0 * random(seed + 7u));
		mat3 pose = mat3(cos(spin), 0.0, sin(spin), 0.0, 1.0, 0.0, -sin(spin), 0.0, cos(spin))
			* mat3(cos(swing), sin(swing), 0.0, -sin(swing), cos(swing), 0.0, 0.0, 0.0, 1.0);

		float t = -1.6, closest = 1e9, at = t;
		for (int step_ = 0; step_ < 28; step_++) {
			vec3 q = pose * vec3(flat_, t);
			float d = min(envelope(q), basket(q));
			if (d < closest) {
				closest = d;
				at = t;
			}
			if (d < 0.004 || t > 1.6)
				break;
			t += d;
		}
		float cover = smoothstep(0.022, 0.004, closest / far);
		if (cover == 0.0)
			continue;
		vec3 q = pose * vec3(flat_, at);

		vec3 paint;
		if (basket(q) < envelope(q)) {
			paint = vec3(0.7, 0.28, 0.05);
		} else {
			int pair = int((id + id / 6u) % 6u) * 2, style = int(random(seed + 4u) * 1.99);
			float around = atan(q.z, q.x) / (2.0 * SPHERE_PI);
			bool other;
			if (style == 0)
				other = fract(around * 2.0) < 0.5;
			else
				other = fract(q.y * 0.55 + 0.35) < 0.5;
			paint = COLORS[pair + (other ? 1 : 0)];
		}
		color = mix(color, paint * smoothstep(FLIGHT, FLIGHT - 25.0, age), cover);
	}
	fragColor = TDOutputSwizzle(vec4(color * uBrightness, 1.0));
}
