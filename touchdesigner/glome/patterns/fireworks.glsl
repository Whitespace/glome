// Fireworks climb from the horizon, hang at the top of their arc and burst. Most of them, anyway: some go off
// early, some late, and some not at all.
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

const float PERIOD = 8.5; // seconds from one launch to the next in the same slot, matching the rate of const_rate
const float STAR = radians(1.8);
const float SPARK = radians(0.75);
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

/** How far a star has moved: flung out of the middle, all but stopped by the air, then drifting and falling. */
vec2 flight(vec2 heading, vec2 momentum, float gravity, float t) {
	float reach = 0.75 * (1.0 - exp(-5.5 * t)) + 0.25 * (1.0 - exp(-1.5 * t));
	float slowed = (1.0 - exp(-2.0 * t)) / 2.0;
	return heading * reach + momentum * slowed - vec2(0.0, gravity * (t - slowed));
}

/** Where the shot is on its arc: 0 at launch, 1 at the top, 2 back at the horizon. */
vec2 arc(float drift, float height, float progress) {
	return vec2(drift * progress, height * progress * (2.0 - progress));
}

vec3 firework(vec3 direction, uint seed, float age) {
	age -= 2.0 * random(seed);
	if (age < 0.0)
		return vec3(0.0);

	// Small, medium or large. The bigger it is the slower it seems to move.
	float pick = random(seed + 6u);
	int kind = pick < 0.4 ? 0 : pick < 0.8 ? 1 : 2;
	float size = uSize * float[](0.45, 1.0, 1.7)[kind] * mix(0.85, 1.15, random(seed + 14u));
	float star = STAR * float[](0.8, 1.0, 1.3)[kind];
	float tempo = float[](1.25, 1.0, 0.8)[kind];
	int stars = int[](50, 90, 140)[kind];

	// The fuse is meant to last until the top of the arc.
	float fate = random(seed + 12u);
	float luck = random(seed + 13u);
	bool dud = fate < 0.08;
	float fuse = dud ? 1.0 : fate < 0.23 ? mix(0.6, 0.85, luck) : fate < 0.45 ? mix(1.2, 1.5, luck) : mix(0.95, 1.08, luck);

	float climb = mix(1.3, 1.9, random(seed + 3u)); // seconds to the top
	float height = radians(mix(45.0, 73.0, random(seed + 2u)));
	float drift = mix(-0.2, 0.2, random(seed + 4u));
	vec2 end = arc(drift, height, fuse);

	// Work on a flat map around the burst. Distances and directions from its middle are exact.
	float turn = random(seed + 1u) * 2.0 * SPHERE_PI;
	float elevation = radians(5.0) + end.y;
	vec3 middle = vec3(cos(elevation) * cos(turn), sin(elevation), cos(elevation) * sin(turn));
	vec3 side = normalize(cross(middle, vec3(0, 1, 0)));
	vec3 above = cross(side, middle);
	float away = geodesic(direction, middle);
	vec2 heading = vec2(dot(direction, side), dot(direction, above));
	vec2 point = heading / max(length(heading), 1e-6) * away;

	float progress = age / climb;
	if (progress < fuse || dud) {
		if (progress > 1.9)
			return vec3(0.0);
		// Close by and burning hard at first, then small and faint with distance.
		float far = min(1.0, progress * (2.0 - progress));
		float width = star * mix(1.9, 0.6, progress < 1.0 ? far : 1.0);
		float burn = progress < 1.0 ? mix(1.6, 0.25, far) : 0.25 * max(0.0, 1.0 - (progress - 1.0) / 0.2);
		float flicker = random(seed + 15u + uint(age * 30.0));
		burn *= mix(0.6, 1.0, flicker);
		// A dud sputters on the way down.
		if (dud && progress > 1.05 && flicker > 0.6)
			burn += 0.8 * (1.9 - progress);
		return GOLD * burn * streak(point, arc(drift, height, progress) - end, arc(drift, height, max(0.0, progress - 0.12)) - end, width);
	}

	float t = (age - fuse * climb) * tempo;
	if (away > size * 1.1 + 0.6)
		return vec3(0.0);

	// One in four is a willow: gold, slow to fade and falling a long way.
	bool willow = random(seed + 7u) < 0.25;
	// One in ten glitters. The rest just fade, which is plenty against a dark sky.
	bool glitters = random(seed + 11u) < 0.1;
	float hue = random(seed + 8u);
	vec3 color = willow ? GOLD : TDHSVToRGB(vec3(hue, 0.95, 1.0));
	vec3 later = willow ? GOLD : TDHSVToRGB(vec3(fract(hue + mix(0.15, 0.5, random(seed + 9u))), 0.95, 1.0));

	// The pop is small and over in an instant, so that the stars can be seen leaving it.
	float flash = exp(-t / 0.025);
	vec3 total = vec3(8.0 * flash * exp(-pow(away / (size * 0.06 + 0.03), 2.0)));
	total += color * 0.3 * flash * exp(-pow(away / size, 2.0));

	// Stars keep some of the speed the shot had. Gravity pulls a burst overhead away from you, not across the dome.
	vec2 momentum = 0.5 * vec2(drift, 2.0 * height * (1.0 - fuse)) / climb;
	float gravity = (willow ? 0.2 : 0.1) * cos(elevation);
	// Thin, short streaks at first: they stay apart, so the burst opens up as a ring instead of a solid disc.
	float open = smoothstep(0.0, 0.5, t);
	float trail = mix(0.04, 0.12, open) + (willow ? 0.4 * smoothstep(0.3, 1.3, t) : 0.0);
	float width = star * mix(0.6, 1.0, open);
	float spin = random(seed + 10u) * 2.0 * SPHERE_PI;
	float hot = exp(-t / 0.18);

	for (int i = 0; i < stars; i++) {
		uint one = seed + 64u + uint(i) * 8u;
		float life = (willow ? 2.0 : 1.5) + 0.9 * random(one);
		if (t > life)
			continue;

		// Stars leave evenly in every direction of a ball, seen from inside the dome as a disc. Few are
		// left near the middle, so that the eye follows the ones that travel.
		float z = 1.0 - 2.0 * (float(i) + 0.5) / float(stars);
		float angle = float(i) * GOLDEN_ANGLE + spin;
		vec2 thrown = size * mix(0.85, 1.05, random(one + 1u)) * pow(1.0 - z * z, 0.35) * vec2(cos(angle), sin(angle));
		vec2 head = flight(thrown, momentum, gravity, t);
		if (distance(point, head) > size * 0.6 + 0.1)
			continue;

		float left = 1.0 - t / life;
		vec3 glow = mix(mix(later, color, smoothstep(0.2, 0.7, left)), vec3(1.0), hot);
		total += glow * (1.1 * left * left + 2.0 * hot) * streak(point, head, flight(thrown, momentum, gravity, max(0.0, t - trail)), width);

		if (!glitters)
			continue;

		// Single stars flash white for a moment, more and more as the burst dies.
		uint tick = uint(t * 20.0);
		float chance = uSparkle * 0.5 * smoothstep(0.3, 1.3, t);
		if (random(one + 2u + tick * 7919u) < chance)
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
