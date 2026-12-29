// Fireworks climb from the horizon, hang at the top of their arc and burst. Most of them, anyway: some go off
// early, some late, and some not at all.
//
// Colors go past 1 on purpose: the Glome limits each LED after averaging, so a spark smaller than the gap
// between LEDs can still drive one all the way up. Stars settle to a fraction of that, which is what makes
// the burst and the sparkle stand out.

uniform float uPasses;  // how many PERIODs have gone by
uniform float uCount;   // how many fireworks are in the air at once
uniform float uSize;    // how far a burst spreads from its middle, in radians
uniform float uType;    // 0 for a mix, otherwise only one of the types below
uniform float uSparkle; // how much the fireworks that glitter do so, from 0 to 1

#include "../../sphere_glsl"
#include "../../random_glsl"

out vec4 fragColor;

const float PERIOD = 9.5; // seconds from one launch to the next in the same slot, matching the rate of const_rate
const float STAR = radians(1.8);
const float SPARK = radians(0.75);
const float GOLDEN_ANGLE = 2.39996323;
const vec3 GOLD = vec3(1.0, 0.5, 0.1);

const int CLASSIC = 1;
const int WATERFALL = 2; // gold, falling a long way and carried off by the wind
const int WHIZZING = 3;  // stars that tear about in loops under their own power
const int POPPING = 4;   // every star bursts again
const int SHAPE = 5;     // a heart, a smile or a planet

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

/** How far a star has moved: flung out of the middle, all but stopped by the air, then falling and drifting. */
vec2 flight(vec2 heading, vec2 momentum, vec2 pull, float t) {
	float reach = 0.75 * (1.0 - exp(-5.5 * t)) + 0.25 * (1.0 - exp(-1.5 * t));
	float slowed = (1.0 - exp(-2.0 * t)) / 2.0;
	return heading * reach + momentum * slowed + pull * (t - slowed);
}

/** Where a whizzing star is: a short burst outwards, then drunken loops that wander off along `heading`. */
vec2 whizz(vec2 heading, float loop, float spin, float phase, float t) {
	float angle = phase + spin * t + 1.6 * sin(2.7 * t + phase * 3.0);
	float grown = smoothstep(0.05, 0.6, t);
	return heading * (0.4 * (1.0 - exp(-6.0 * t)) + 0.35 * t) + loop * grown * vec2(cos(angle), sin(angle));
}

/** Point `i` of `count` on a shape about 1 across from its middle. `part` is which piece of it, or -1 to leave it out. */
vec2 shapePoint(int shape, int i, int count, out int part) {
	part = 0;
	float turn = 2.0 * SPHERE_PI * float(i) / float(count);
	if (shape == 0) { // heart
		float x = sin(turn);
		return vec2(16.0 * x * x * x, 13.0 * cos(turn) - 5.0 * cos(2.0 * turn) - 2.0 * cos(3.0 * turn) - cos(4.0 * turn) + 2.0) / 16.0;
	}
	if (shape == 1) { // smile
		int face = count / 2, eyes = 8;
		if (i < face) {
			turn = 2.0 * SPHERE_PI * float(i) / float(face);
			return vec2(cos(turn), sin(turn));
		}
		i -= face;
		if (i < eyes) {
			turn = 2.0 * SPHERE_PI * float(i) / 4.0;
			return vec2(i < 4 ? -0.36 : 0.36, 0.32) + vec2(0.05, 0.11) * vec2(cos(turn), sin(turn));
		}
		turn = SPHERE_PI * mix(1.1, 1.9, float(i - eyes) / float(count - face - eyes - 1));
		return 0.6 * vec2(cos(turn), sin(turn));
	}
	// planet
	int ball = count * 2 / 5;
	if (i < ball) {
		turn = 2.0 * SPHERE_PI * float(i) / float(ball);
		return 0.5 * vec2(cos(turn), sin(turn));
	}
	part = 1;
	turn = 2.0 * SPHERE_PI * float(i - ball) / float(count - ball);
	vec2 ring = vec2(1.15 * cos(turn), 0.3 * sin(turn));
	if (ring.y > 0.0 && length(ring) < 0.56)
		part = -1; // behind the ball
	return mat2(0.94, 0.34, -0.34, 0.94) * ring;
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
	int scale = pick < 0.4 ? 0 : pick < 0.8 ? 1 : 2;

	float choice = random(seed + 16u);
	int type = uType > 0.5 ? int(uType) : choice < 0.4 ? CLASSIC : choice < 0.62 ? WATERFALL : choice < 0.76 ? WHIZZING : choice < 0.9 ? POPPING : SHAPE;
	if (type == SHAPE)
		scale = max(scale, 1); // too few LEDs to make out a small one

	float size = uSize * float[](0.45, 1.0, 1.7)[scale] * mix(0.85, 1.15, random(seed + 14u));
	float star = STAR * float[](0.8, 1.0, 1.3)[scale];
	float tempo = float[](1.25, 1.0, 0.8)[scale];
	int stars = int[](50, 90, 140)[scale];

	// The fuse is meant to last until the top of the arc.
	float fate = random(seed + 12u);
	float luck = random(seed + 13u);
	bool dud = fate < 0.04;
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
	if (away > size * 1.4 + 0.8)
		return vec3(0.0);

	// One in ten glitters. The rest just fade, which is plenty against a dark sky.
	bool glitters = type != SHAPE && random(seed + 11u) < 0.1;
	float hue = random(seed + 8u);
	vec3 color = type == WATERFALL ? GOLD : TDHSVToRGB(vec3(hue, 0.95, 1.0));
	vec3 later = type == WATERFALL ? GOLD : TDHSVToRGB(vec3(fract(hue + mix(0.15, 0.5, random(seed + 9u))), 0.95, 1.0));

	int shape = int(random(seed + 17u) * 3.0);
	if (type == SHAPE) {
		color = shape == 0 ? vec3(1.0, 0.03, 0.15) : shape == 1 ? vec3(1.0, 0.65, 0.0) : vec3(1.0, 0.35, 0.05);
		later = shape == 2 ? vec3(0.1, 0.5, 1.0) : color; // the planet's ring
		stars = 72;
	} else if (type == WHIZZING) {
		stars = int[](9, 14, 20)[scale];
	} else if (type == POPPING) {
		stars = int[](10, 16, 24)[scale];
	}

	// The pop is small and over in an instant, so that the stars can be seen leaving it.
	float flash = exp(-t / 0.025);
	vec3 total = vec3(8.0 * flash * exp(-pow(away / (size * 0.06 + 0.03), 2.0)));
	total += color * 0.3 * flash * exp(-pow(away / size, 2.0));

	// Stars keep some of the speed the shot had. Gravity pulls a burst overhead away from you, not across the dome.
	vec2 momentum = 0.5 * vec2(drift, 2.0 * height * (1.0 - fuse)) / climb;
	vec2 fall = vec2(0.0, -(type == WATERFALL ? 0.25 : type == SHAPE ? 0.03 : 0.1) * cos(elevation));

	// One wind blows across the whole sky, slowly turning, stronger and weaker.
	float bearing = 2.0 * SPHERE_PI * uPasses / 40.0;
	vec3 blowing = vec3(cos(bearing), 0.0, sin(bearing)) * (0.1 + 0.05 * sin(2.0 * SPHERE_PI * uPasses / 8.0));
	vec2 wind = vec2(dot(blowing, side), dot(blowing, above)) * (type == WATERFALL ? 1.7 : type == SHAPE ? 0.2 : 0.4);

	// Thin, short streaks at first: they stay apart, so the burst opens up as a ring instead of a solid disc.
	float open = smoothstep(0.0, 0.5, t);
	float trail = mix(0.04, 0.12, open) + (type == WATERFALL ? 0.6 * smoothstep(0.3, 1.3, t) : 0.0);
	float width = star * mix(0.6, 1.0, open);
	float spin = random(seed + 10u) * 2.0 * SPHERE_PI;
	float hot = exp(-t / 0.18);

	for (int i = 0; i < stars; i++) {
		uint one = seed + 64u + uint(i) * 8u;
		float chance = random(one);
		float life = type == WATERFALL ? mix(2.3, 3.4, chance) : type == SHAPE ? mix(2.2, 2.5, chance) : mix(1.5, 2.4, chance);
		if (t > life)
			continue;
		float left = 1.0 - t / life;

		// Stars leave evenly in every direction of a ball, seen from inside the dome as a disc. Few are
		// left near the middle, so that the eye follows the ones that travel.
		float z = 1.0 - 2.0 * (float(i) + 0.5) / float(stars);
		float angle = float(i) * GOLDEN_ANGLE + spin;
		vec2 outward = vec2(cos(angle), sin(angle));
		vec2 thrown = size * mix(0.85, 1.05, random(one + 1u)) * pow(1.0 - z * z, 0.35) * outward;

		if (type == WHIZZING) {
			float loop = max(size * 0.13, radians(4.0)) * mix(0.7, 1.3, random(one + 1u));
			float speed = mix(7.0, 12.0, random(one + 3u)) * (random(one + 4u) < 0.5 ? -1.0 : 1.0);
			float phase = random(one + 5u) * 2.0 * SPHERE_PI;
			vec2 heading = size * outward;
			vec2 head = whizz(heading, loop, speed, phase, t) + wind * t;
			if (distance(point, head) > loop * 3.5 + size * 0.3)
				continue;
			// The trail curls behind it, so it takes a few straight pieces.
			float ember = 0.0;
			for (int j = 1; j <= 5; j++) {
				float then = max(0.0, t - 0.06 * float(j));
				vec2 tail = whizz(heading, loop, speed, phase, then) + wind * then;
				vec2 along = tail - head;
				float part = clamp(dot(point - head, along) / max(dot(along, along), 1e-8), 0.0, 1.0);
				float fresh = 1.0 - (float(j - 1) + part) / 5.0;
				ember = max(ember, fresh * fresh * soften(distance(point, head + along * part) / (star * 0.7)));
				head = tail;
			}
			total += mix(color, vec3(1.0), 0.35 * ember) * ember * 1.6 * smoothstep(0.0, 0.25, left);
			continue;
		}

		if (type == POPPING) {
			float bang = mix(0.6, 1.2, chance);
			vec2 at = flight(thrown, momentum, fall + wind, min(t, bang));
			if (distance(point, at) > size * 0.6 + 0.1)
				continue;
			if (t < bang) {
				total += mix(color, vec3(1.0), hot) * (0.8 + 2.0 * hot) * streak(point, at, flight(thrown, momentum, fall + wind, max(0.0, t - trail)), width);
				continue;
			}
			float since = t - bang;
			float dying = max(0.0, 1.0 - since / 0.9);
			total += vec3(5.0 * exp(-since / 0.03) * exp(-pow(distance(point, at) / radians(2.5), 2.0)));
			for (int j = 0; j < 7; j++) {
				float way = 2.0 * SPHERE_PI * float(j) / 7.0 + angle;
				vec2 bit = max(size * 0.22, radians(6.0)) * vec2(cos(way), sin(way));
				vec2 head = at + flight(bit, vec2(0.0), fall + wind, since);
				vec2 tail = at + flight(bit, vec2(0.0), fall + wind, max(0.0, since - 0.08));
				total += mix(later, vec3(1.0), exp(-since / 0.1)) * 1.3 * dying * dying * streak(point, head, tail, star * 0.7);
			}
			continue;
		}

		float level = 1.1 * left * left;
		vec3 glow = mix(later, color, smoothstep(0.2, 0.7, left));
		if (type == SHAPE) {
			int part;
			vec2 place = shapePoint(shape, i, stars, part);
			if (part < 0)
				continue;
			float tilt = mix(-0.3, 0.3, random(seed + 18u));
			thrown = 0.75 * size * (mat2(cos(tilt), sin(tilt), -sin(tilt), cos(tilt)) * place);
			// Hold together brightly, then go out all at once.
			level = smoothstep(0.0, 0.5, left);
			glow = part == 1 ? later : color;
		}

		// Lighter stars are carried further.
		vec2 pull = fall + wind * mix(0.6, 1.4, random(one + 6u));
		vec2 head = flight(thrown, momentum, pull, t);
		if (distance(point, head) > size * 0.6 + 0.1)
			continue;
		total += mix(glow, vec3(1.0), hot) * (level + 2.0 * hot) * streak(point, head, flight(thrown, momentum, pull, max(0.0, t - trail)), width);

		if (!glitters)
			continue;

		// Single stars flash white for a moment, more and more as the burst dies.
		uint tick = uint(t * 20.0);
		if (random(one + 2u + tick * 7919u) < uSparkle * 0.5 * smoothstep(0.3, 1.3, t))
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
