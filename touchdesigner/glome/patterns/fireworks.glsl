// Fireworks climb from the horizon, go dark for a moment, then burst.
//
// Colors go past 1 on purpose: the Glome limits each LED after averaging, so a spark smaller than the gap
// between LEDs can still drive one all the way up. Stars settle to a fraction of that, which is what makes
// the burst and the sparkle stand out.

uniform float uPasses;  // how many PERIODs have gone by
uniform float uCount;   // how many fireworks are in the air at once
uniform float uSize;    // how far a burst spreads from its middle, in radians
uniform float uSparkle; // how much the fireworks that glitter do so, from 0 to 1

#include "../../sphere_glsl"
#include "../../random_glsl"

out vec4 fragColor;

const float PERIOD = 5.5; // seconds from one launch to the next in the same slot, matching the rate of const_rate
const int STARS = 90;
const float STAR = radians(1.8);
const float SPARK = radians(0.75);
const float DARK = 0.12; // seconds of darkness before the burst
const float GOLDEN_ANGLE = 2.39996323;
const vec3 GOLD = vec3(1.0, 0.5, 0.1);

/** 1 in the middle, easing to 0 at a distance of 1. */
float soften(float x) {
	return smoothstep(1.0, 0.3, x);
}

/** A streak that is brightest at its head. */
float streak(vec2 point, vec2 head, vec2 tail, float radius) {
	vec2 along = tail - head;
	float t = clamp(dot(point - head, along) / max(dot(along, along), 1e-8), 0.0, 1.0);
	float left = 1.0 - t;
	return left * left * soften(distance(point, head + along * t) / radius);
}

/** How far a star has moved: thrown outwards, slowed by the air, then falling. */
vec2 flight(vec2 heading, float gravity, float t) {
	return heading * (1.0 - exp(-3.5 * t)) - vec2(0.0, gravity * (t - (1.0 - exp(-2.0 * t)) / 2.0));
}

vec3 firework(vec3 direction, uint seed, float age) {
	age -= 1.4 * random(seed);
	if (age < 0.0)
		return vec3(0.0);

	float turn = random(seed + 1u) * 2.0 * SPHERE_PI;
	float elevation = radians(mix(45.0, 75.0, random(seed + 2u)));
	vec3 middle = vec3(cos(elevation) * cos(turn), sin(elevation), cos(elevation) * sin(turn));
	vec3 side = normalize(cross(middle, vec3(0, 1, 0)));
	vec3 above = cross(side, middle);

	// Work on a flat map around the burst. Distances and directions from its middle are exact.
	float away = geodesic(direction, middle);
	vec2 heading = vec2(dot(direction, side), dot(direction, above));
	vec2 point = heading / max(length(heading), 1e-6) * away;

	float rise = mix(0.9, 1.3, random(seed + 3u));
	if (age < rise) {
		float progress = age / (rise - DARK);
		if (progress > 1.0)
			return vec3(0.0);
		vec2 launch = vec2(mix(-0.25, 0.25, random(seed + 4u)), radians(5.0) - elevation);
		float left = (1.0 - progress) * (1.0 - progress);
		float flicker = mix(0.5, 1.0, random(seed + 5u + uint(age * 30.0)));
		return GOLD * 0.5 * flicker * streak(point, launch * left, launch * min(1.0, left + 0.25 * (1.0 - progress) + 0.03), STAR);
	}

	float t = age - rise;
	float size = uSize * mix(0.75, 1.15, random(seed + 6u));
	if (away > size * 1.1 + 0.6)
		return vec3(0.0);

	// One in four is a willow: gold, slow to fade and falling a long way.
	bool willow = random(seed + 7u) < 0.25;
	// One in ten glitters. The rest just fade, which is plenty against a dark sky.
	bool glitters = random(seed + 11u) < 0.1;
	float hue = random(seed + 8u);
	vec3 color = willow ? GOLD : TDHSVToRGB(vec3(hue, 0.95, 1.0));
	vec3 later = willow ? GOLD : TDHSVToRGB(vec3(fract(hue + mix(0.15, 0.5, random(seed + 9u))), 0.95, 1.0));

	// The pop: held at full for a couple of frames so that the dome is sure to show it.
	float flash = exp(-max(0.0, t - 0.06) / 0.07);
	vec3 total = vec3(3.0 * flash * exp(-pow(away / (size * 0.4), 2.0)));
	total += color * 0.5 * flash * exp(-pow(away / size, 2.0));

	// Gravity pulls a burst overhead away from you, not across the dome.
	float gravity = (willow ? 0.2 : 0.1) * cos(elevation);
	float trail = willow ? 0.5 : 0.15;
	float spin = random(seed + 10u) * 2.0 * SPHERE_PI;
	float hot = exp(-t / 0.2);

	for (int i = 0; i < STARS; i++) {
		uint star = seed + 64u + uint(i) * 8u;
		float life = (willow ? 2.0 : 1.5) + 0.9 * random(star);
		if (t > life)
			continue;

		// Stars leave evenly in every direction of a ball, seen from inside the dome as a disc.
		float z = 1.0 - 2.0 * (float(i) + 0.5) / float(STARS);
		float angle = float(i) * GOLDEN_ANGLE + spin;
		vec2 thrown = size * mix(0.85, 1.05, random(star + 1u)) * sqrt(1.0 - z * z) * vec2(cos(angle), sin(angle));
		vec2 head = flight(thrown, gravity, t);
		if (distance(point, head) > size * 0.6 + 0.1)
			continue;

		float left = 1.0 - t / life;
		vec3 glow = mix(mix(later, color, smoothstep(0.2, 0.7, left)), vec3(1.0), hot);
		total += glow * (1.1 * left * left + 2.0 * hot) * streak(point, head, flight(thrown, gravity, max(0.0, t - trail)), STAR);

		if (!glitters)
			continue;

		// Single stars flash white for a moment, more and more as the burst dies.
		uint tick = uint(t * 20.0);
		float chance = uSparkle * 0.5 * smoothstep(0.3, 1.3, t);
		if (random(star + 2u + tick * 7919u) < chance)
			total += vec3(6.0) * soften(distance(point, head) / SPARK);
	}
	return total;
}

void main() {
	vec3 direction = sphereDirection(vUV.st);
	vec3 color = vec3(0.0);
	int count = int(uCount);
	for (int i = 0; i < count; i++) {
		float passes = uPasses + float(i) / float(count);
		color += firework(direction, uint(passes) * 131072u + uint(i) * 8192u, fract(passes) * PERIOD);
	}
	fragColor = TDOutputSwizzle(vec4(color, 1.0));
}
