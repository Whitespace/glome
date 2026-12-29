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
uniform float uSparkle; // how white and bright the sparkling ones get, from 0 to 1
uniform float uWormhole; // seconds since the wormhole's shot was launched, or below 0 when there isn't one
uniform float uDensity; // how many of the wormhole's cells fit between you and the dome

#include "../../sphere_glsl"
#include "../../random_glsl"

out vec4 fragColor;

const float PERIOD = 9.5; // seconds from one launch to the next in the same slot, matching the rate of const_rate
const float STAR = radians(1.8);
const float SPARK = radians(0.75);
const float GOLDEN_ANGLE = 2.39996323;
const vec3 GOLD = vec3(1.0, 0.5, 0.1);

const int CLASSIC = 1;   // one color, sparkling, or changing color
const int WATERFALL = 2; // gold, falling a long way and carried off by the wind
const int WHIZZING = 3;  // stars that catch light and tear about under their own power
const int POPPING = 4;   // every star bursts again
const int SHAPE = 5;     // a heart, a smile or a planet
// 6 is a mix with a wormhole every few seconds.

const float WORMHOLE_CLIMB = 1.6; // seconds from launch to burst. speed_wormhole and const_rate know these two as well.
const float WORMHOLE_TRIP = 10.0; // seconds from the burst until it is all over

// Shapes only burst where they can be read: nothing cut off, and corners on LEDs instead of in the gaps between
// panels. These were found by trying the whole dome against the LED positions. Each is the elevation, the turn, the
// size and the tilt, in degrees. A smile always fits inside one panel.
const vec4 HEARTS[12] = vec4[](
	vec4(33, 45, 16, 0), vec4(33, 134, 16, 0), vec4(33, 224, 16, 0), vec4(33, 316, 16, 0), vec4(69, 0, 16, 0), vec4(69, 181, 16, 0),
	vec4(83, 184, 31, 0), vec4(51, 143, 31, 0), vec4(53, 220, 31, 0), vec4(63, 44, 31, 0), vec4(49, 316, 31, -11.5), vec4(43, 0, 25, 0)
);
const vec4 SMILES[10] = vec4[](
	vec4(33, 45, 14.5, 0), vec4(33, 134, 14.5, 0), vec4(33, 227, 14.5, 0), vec4(33, 316, 14.5, 0), vec4(67, 0, 14.5, 0), vec4(67, 179, 14.5, 0),
	vec4(31, 0, 12.5, 0), vec4(31, 181, 12.5, 0), vec4(59, 92, 12.5, 0), vec4(59, 272, 12.5, 0)
);
const vec4 PLANETS[8] = vec4[](
	vec4(69, 188, 29, 0), vec4(69, 0, 29, 8.6), vec4(33, 325, 20, 0), vec4(37, 216, 20, 0),
	vec4(33, 146, 20, -8.6), vec4(37, 38, 20, -8.6), vec4(61, 273, 23, 17.2), vec4(57, 87, 23, -17.2)
);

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

/**
 * Where a whizzing star is. It coasts out of the burst, catches light at `lit`, and has to get itself moving.
 * `straight` is how much of its speed goes along `aim`; the rest goes into loops.
 */
vec2 whizz(vec2 coast, vec2 aim, float straight, float loop, float phase, float wander, float top, float lit, float t) {
	float burning = max(0.0, t - lit);
	float flown = top * (burning - (1.0 - exp(-1.8 * burning)) / 1.8);
	float angle = phase + flown * sqrt(1.0 - straight * straight) / abs(loop) + wander * (sin(5.0 * flown + phase * 2.0) - sin(phase * 2.0));
	return coast * (1.0 - exp(-4.5 * t)) + aim * straight * flown + loop * vec2(sin(angle) - sin(phase), cos(phase) - cos(angle));
}

float toSegment(vec2 point, vec2 a, vec2 b) {
	vec2 along = b - a;
	return distance(point, a + along * clamp(dot(point - a, along) / max(dot(along, along), 1e-8), 0.0, 1.0));
}

/** Distance to the lines of a shape that reaches about 1 from its middle. The second one is for the planet's ring. */
vec2 toShape(int shape, vec2 point) {
	float near = 1e3;
	if (shape == 0) { // heart
		vec2 last = vec2(0.0, 7.0 / 16.0);
		for (int i = 1; i <= 48; i++) {
			float turn = 2.0 * SPHERE_PI * float(i) / 48.0;
			float x = sin(turn);
			vec2 next = vec2(16.0 * x * x * x, 13.0 * cos(turn) - 5.0 * cos(2.0 * turn) - 2.0 * cos(3.0 * turn) - cos(4.0 * turn) + 2.0) / 16.0;
			near = min(near, toSegment(point, last, next));
			last = next;
		}
		return vec2(near, 1e3);
	}
	if (shape == 1) { // smile
		vec2 mirrored = vec2(abs(point.x), point.y);
		float face = abs(length(point) - 1.0);
		float eye = (length((mirrored - vec2(0.36, 0.32)) / vec2(0.06, 0.14)) - 1.0) * 0.06;
		vec2 corner = 0.6 * vec2(cos(0.1 * SPHERE_PI), -sin(0.1 * SPHERE_PI));
		float mouth = atan(-mirrored.y, mirrored.x) > 0.1 * SPHERE_PI ? abs(length(point) - 0.6) : distance(mirrored, corner);
		return vec2(min(face, min(max(eye, 0.0), mouth)), 1e3);
	}
	// planet
	point = vec2(0.94 * point.x + 0.34 * point.y, 0.94 * point.y - 0.34 * point.x);
	vec2 last = vec2(1.15, 0.0);
	for (int i = 1; i <= 48; i++) {
		float turn = 2.0 * SPHERE_PI * float(i) / 48.0;
		vec2 next = vec2(1.15 * cos(turn), 0.3 * sin(turn));
		// Leave out the part of the ring that is behind the ball.
		if (next.y < 0.01 || length(next) > 0.56)
			near = min(near, toSegment(point, last, next));
		last = next;
	}
	return vec2(abs(length(point) - 0.5), near);
}

/** How far a star has changed color, `gone` through its life. `place` is 0 in the middle of the burst and 1 at the edge. */
float ramp(int kind, float gone, float place) {
	if (kind == 0) // all the way through
		return gone;
	if (kind == 1) // a late snap
		return smoothstep(0.5, 0.56, gone);
	if (kind == 2) // an early flip
		return smoothstep(0.12, 0.25, gone);
	if (kind == 3) // there and back
		return smoothstep(0.15, 0.35, gone) * (1.0 - smoothstep(0.5, 0.7, gone));
	// a wave from the edge to the middle
	return smoothstep(0.0, 0.1, gone - mix(0.65, 0.15, place));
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
	int type = uType > 0.5 && uType < 5.5 ? int(uType) : choice < 0.4 ? CLASSIC : choice < 0.62 ? WATERFALL : choice < 0.76 ? WHIZZING : choice < 0.9 ? POPPING : SHAPE;
	int shape = int(random(seed + 17u) * 3.0);
	vec4 spot = vec4(0.0);
	if (type == SHAPE) {
		scale = 1;
		float any = random(seed + 18u);
		spot = radians(shape == 0 ? HEARTS[int(any * 12.0)] : shape == 1 ? SMILES[int(any * 10.0)] : PLANETS[int(any * 8.0)]);
	}

	float size = uSize * float[](0.45, 1.0, 1.7)[scale] * mix(0.85, 1.15, random(seed + 14u));
	if (type == SHAPE)
		size = spot.z;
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
	float turn = random(seed + 1u) * 2.0 * SPHERE_PI;
	if (type == SHAPE) {
		// Aim for the spot, and don't stray far from the top of the arc.
		fuse = clamp(fuse, 0.9, 1.1);
		height = (spot.x - radians(5.0)) / (fuse * (2.0 - fuse));
		turn = spot.y;
	}
	vec2 end = arc(drift, height, fuse);

	// Work on a flat map around the burst. Distances and directions from its middle are exact.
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
	if (away > size * 1.6 + 0.8)
		return vec3(0.0);

	// Most classics keep their color: a simple fade is plenty against a dark sky.
	float look = random(seed + 19u);
	bool sparkles = type == CLASSIC && look >= 0.6 && look < 0.8;
	bool changes = type == CLASSIC && look >= 0.8;
	int ramping = int(random(seed + 20u) * 5.0);
	bool glitters = type == WATERFALL && random(seed + 11u) < 0.1;
	float hue = random(seed + 8u);
	vec3 color = type == WATERFALL ? GOLD : TDHSVToRGB(vec3(hue, 0.95, 1.0));
	vec3 later = type == WATERFALL ? GOLD : TDHSVToRGB(vec3(fract(hue + mix(0.15, 0.5, random(seed + 9u))), 0.95, 1.0));

	if (type == WHIZZING)
		stars = int[](9, 14, 20)[scale];
	else if (type == POPPING)
		stars = int[](10, 16, 24)[scale];

	// The pop is small and over in an instant, so that the stars can be seen leaving it.
	float flash = exp(-t / 0.025);
	vec3 total = vec3(8.0 * flash * exp(-pow(away / (size * 0.06 + 0.03), 2.0)));
	total += color * 0.3 * flash * exp(-pow(away / size, 2.0));

	// Stars keep some of the speed the shot had. Gravity pulls a burst overhead away from you, not across the dome.
	vec2 momentum = 0.5 * vec2(drift, 2.0 * height * (1.0 - fuse)) / climb;
	vec2 fall = vec2(0.0, -(type == WATERFALL ? 0.25 : 0.1) * cos(elevation));

	// One wind blows across the whole sky, slowly turning, stronger and weaker.
	float bearing = 2.0 * SPHERE_PI * uPasses / 40.0;
	vec3 blowing = vec3(cos(bearing), 0.0, sin(bearing)) * (0.1 + 0.05 * sin(2.0 * SPHERE_PI * uPasses / 8.0));
	vec2 wind = vec2(dot(blowing, side), dot(blowing, above)) * (type == WATERFALL ? 1.7 : 0.4);

	// Thin, short streaks at first: they stay apart, so the burst opens up as a ring instead of a solid disc.
	float open = smoothstep(0.0, 0.5, t);
	float trail = mix(0.04, 0.12, open) + (type == WATERFALL ? 0.6 * smoothstep(0.3, 1.3, t) : 0.0);
	float width = star * mix(0.6, 1.0, open);
	float spin = random(seed + 10u) * 2.0 * SPHERE_PI;
	float hot = exp(-t / 0.18);

	if (type == SHAPE) {
		color = shape == 0 ? vec3(1.0, 0.03, 0.15) : shape == 1 ? vec3(1.0, 0.65, 0.0) : vec3(1.0, 0.35, 0.05);
		later = vec3(0.1, 0.5, 1.0); // the planet's ring
		vec2 upright = vec2(cos(spot.w) * point.x + sin(spot.w) * point.y, cos(spot.w) * point.y - sin(spot.w) * point.x);
		// It opens in the shape it will keep, streaking outwards, then goes out all at once.
		float level = smoothstep(2.6, 1.5, t);
		int echoes = t < 0.8 ? 4 : 1;
		vec2 light = vec2(0.0);
		for (int i = 0; i < echoes; i++) {
			float grown = size * (1.0 - exp(-5.0 * max(0.001, t - 0.035 * float(i))));
			float faded = 1.0 - float(i) / 4.0;
			vec2 off = toShape(shape, upright / grown) * grown / radians(shape == 1 ? 1.5 : 1.7);
			light = max(light, faded * faded * vec2(soften(off.x), soften(off.y)));
		}
		return total + (mix(color, vec3(1.0), hot) * light.x + mix(later, vec3(1.0), hot) * light.y) * level * (1.0 + 2.0 * hot);
	}

	for (int i = 0; i < stars; i++) {
		uint one = seed + 64u + uint(i) * 16u;
		float chance = random(one);
		float lit = mix(0.35, 0.95, random(one + 6u)); // when a whizzing star catches
		float life = type == WATERFALL ? mix(2.3, 3.4, chance) : type == WHIZZING ? lit + mix(1.5, 2.3, chance) : mix(1.5, 2.4, chance);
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
			// No two fly alike: some go nearly straight, some corkscrew, and most can't make up their minds.
			float way = angle + mix(-1.3, 1.3, random(one + 2u));
			vec2 aim = vec2(cos(way), sin(way));
			vec2 coast = 0.4 * size * mix(0.7, 1.2, random(one + 7u)) * outward;
			float straight = mix(0.2, 0.98, random(one + 1u));
			float loop = radians(mix(3.0, 8.0, random(one + 3u))) * (random(one + 4u) < 0.5 ? -1.0 : 1.0);
			float phase = random(one + 5u) * 2.0 * SPHERE_PI;
			float wander = 1.6 * random(one + 8u);
			float top = size * mix(0.7, 1.3, chance);
			vec2 carried = fall * 0.6 + wind;
			vec2 head = whizz(coast, aim, straight, loop, phase, wander, top, lit, t) + carried * (t - (1.0 - exp(-2.0 * t)) / 2.0);
			if (distance(point, head) > size * 0.45 + 0.1)
				continue;
			// The trail curls behind it, so it takes a few straight pieces.
			float ember = 0.0;
			for (int j = 1; j <= 5; j++) {
				float then = max(0.0, t - 0.06 * float(j));
				vec2 tail = whizz(coast, aim, straight, loop, phase, wander, top, lit, then) + carried * (then - (1.0 - exp(-2.0 * then)) / 2.0);
				vec2 along = tail - head;
				float part = clamp(dot(point - head, along) / max(dot(along, along), 1e-8), 0.0, 1.0);
				float fresh = 1.0 - (float(j - 1) + part) / 5.0;
				ember = max(ember, fresh * fresh * soften(distance(point, head + along * part) / (star * 0.7)));
				head = tail;
			}
			// Only glowing until it catches, then a flare and a sputtering burn.
			float since = t - lit;
			float burn = since < 0.0 ? 0.25 + 2.0 * hot : mix(0.25, 1.6, smoothstep(0.0, 0.3, since)) + 2.5 * exp(-since / 0.05);
			burn *= mix(0.7, 1.0, random(one + 2u + uint(t * 30.0) * 7919u));
			total += mix(color, vec3(1.0), max(hot, 0.35 * ember)) * ember * burn * smoothstep(0.0, 0.2, left);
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
		vec3 glow = color;
		if (changes)
			glow = mix(color, later, ramp(ramping, 1.0 - left, sqrt(1.0 - z * z)));
		if (sparkles) {
			// Each star flips between white and its color, in its own time.
			float beat = sin(2.0 * SPHERE_PI * (mix(3.5, 6.5, random(one + 9u)) * t + random(one + 10u)));
			float white = smoothstep(-0.2, 0.2, beat) * smoothstep(0.1, 0.4, t);
			glow = mix(color, vec3(1.0), white * min(1.0, 2.0 * uSparkle));
			level *= 1.0 + 3.0 * uSparkle * white;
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

/** Everything in the sky except the wormhole. */
vec3 fireworks(vec3 direction) {
	vec3 color = vec3(0.0);
	int count = int(uCount);
	for (int i = 0; i < count; i++) {
		float passes = uPasses + float(i) / float(count);
		color += firework(direction, uint(passes) * 131072u + uint(i) * 8192u, fract(passes) * PERIOD);
	}
	return color;
}

/** Three repeatable random numbers from 0 to 1 for a cell of a grid (PCG 3D). */
vec3 random3(ivec3 cell) {
	uvec3 v = uvec3(cell + 4096) * 1664525u + 1013904223u;
	v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
	v ^= v >> 16u;
	v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
	return vec3(v) / 4294967295.0;
}

/** Which cell of a 3D Voronoi grid a point is in, and how far it is from the nearest face. */
ivec3 voronoiCell(vec3 point, out float face) {
	ivec3 base = ivec3(floor(point));
	vec3 within = fract(point);
	float best = 1e3;
	ivec3 owner = ivec3(0);
	vec3 center = vec3(0.0);
	for (int n = 0; n < 27; n++) {
		ivec3 step = ivec3(n % 3, n / 3 % 3, n / 9) - 1;
		vec3 to = vec3(step) + 0.1 + 0.8 * random3(base + step) - within;
		float d = dot(to, to);
		if (d < best) {
			best = d;
			owner = step;
			center = to;
		}
	}
	face = 1e3;
	for (int n = 0; n < 125; n++) {
		ivec3 step = owner + ivec3(n % 5, n / 5 % 5, n / 25) - 2;
		if (step == owner)
			continue;
		vec3 to = vec3(step) + 0.1 + 0.8 * random3(base + step) - within;
		face = min(face, dot(0.5 * (center + to), normalize(to - center)));
	}
	return base + owner;
}

// The trip goes through three tubes of radius 1, one after another and each faster than the last. Things in a tube get
// longer the further in they are, so that what you meet keeps coming at a rate you can only just take in.
const float QUICKEN = 0.3;  // how fast speed grows
const float SHORTEN = 0.12; // how fast the rate of everything passing grows

struct Tube {
	float from;   // when you enter it
	float speed;  // radii a second at first
	float pulses; // hoops a second at first. Whole hoops darken most of the dome, so they stay under 3.
	float place;  // how far in you are
	float hue;
};

/** How many hoops there are up to a place in a tube. */
float hoops(Tube tube, float place) {
	return tube.pulses / SHORTEN * pow(max(place, 0.01) * QUICKEN / tube.speed, SHORTEN / QUICKEN);
}

/** Where the middle of the tube is, across from a straight line. The bends are as hard as the hoops are close. */
vec2 tubeMiddle(Tube tube, float place) {
	float turn = 1.1 * hoops(tube, place) + 40.0 * tube.hue;
	float size = 0.5 * place * QUICKEN / (tube.pulses * pow(max(place, 0.01) * QUICKEN / tube.speed, SHORTEN / QUICKEN));
	return size * vec2(sin(turn), 0.8 * sin(0.73 * turn + 1.0));
}

/** How much of a stripe from `from` to `to` is seen at a phase, with edges as soft as `blur`. */
float stripe(float phase, float from, float to, float blur) {
	float middle = 0.5 * (from + to);
	float off = abs(fract(phase - middle + 0.5) - 0.5);
	return smoothstep(blur, -blur, off - 0.5 * (to - from));
}

/**
 * Inside the wormhole: a tube that bends hard, its wall covered in panels of light that hurtle past, with hoops of
 * shadow around it.
 *
 * The panels are staggered, so any one spot changes far faster than the dome as a whole does. That is what makes it
 * overwhelming without being a strobe light. Between them you see that space is packed with solid cells, dark where
 * their faces meet. The dome is a curved slice through those, and flying it through them shows how they are built.
 */
vec3 hyperspace(vec3 direction, vec3 middle, vec3 side, vec3 above, float t) {
	Tube tube = t < 4.0 ? Tube(0.0, 4.5, 1.5, 0.0, 0.62) : t < 7.0 ? Tube(4.0, 11.0, 1.9, 0.0, 0.93) : Tube(7.0, 17.0, 2.1, 0.0, 0.45);
	float inside = t - tube.from;
	float speed = tube.speed * exp(QUICKEN * inside);
	tube.place = speed / QUICKEN;
	float rush = smoothstep(1.0, 9.5, t);

	// It shakes, and it banks into the bends.
	float rattle = mix(0.008, 0.035, rush) + 0.08 * exp(-6.0 * inside) * step(1.0, t);
	vec2 shake = rattle * vec2(sin(61.0 * t) + sin(37.0 * t + 1.0), sin(53.0 * t + 2.0) + sin(29.0 * t));
	float bank = 0.7 * sin(1.1 * hoops(tube, tube.place) + 40.0 * tube.hue);
	vec3 ray = vec3(dot(direction, side), dot(direction, above), dot(direction, middle));
	ray.xy = mat2(cos(bank), sin(bank), -sin(bank), cos(bank)) * ray.xy + shake * ray.z;
	ray = normalize(vec3(ray.xy, ray.z - dot(shake, ray.xy)));

	// Follow the ray until it leaves the tube, so that a bend hides whatever is behind it.
	vec2 here = tubeMiddle(tube, tube.place);
	vec2 slope = (tubeMiddle(tube, tube.place + 0.1) - tubeMiddle(tube, tube.place - 0.1)) / 0.2;
	float far = 0.7;
	float near = 0.0;
	float gap = 0.0;
	float before = -1.0;
	for (int i = 0; i < 40; i++) {
		vec3 at = ray * far;
		gap = length(at.xy - (tubeMiddle(tube, tube.place + at.z) - here - slope * at.z)) - 1.0;
		if (gap > 0.0)
			break;
		near = far;
		before = gap;
		far *= 1.13;
	}
	vec3 at = ray * (gap > 0.0 ? mix(near, far, before / (before - gap)) : far);
	float depth = at.z;
	vec2 across = at.xy - (tubeMiddle(tube, tube.place + depth) - here - slope * depth);

	// Everything smears by how far it moves in a frame, and blends together where it is finer than the LEDs.
	float hoop = hoops(tube, tube.place + depth);
	float per = abs(hoops(tube, tube.place + depth + 0.05) - hoop) / 0.05;
	float smear = per * (0.02 * (1.0 + depth * depth) + speed / 120.0);

	// Panels, in rows along the tube. Every row runs at its own pace.
	const float ROWS = 14.0;
	float around = atan(across.y, across.x) / (2.0 * SPHERE_PI) * ROWS;
	float row = floor(around);
	uint lane = uint(int(mod(row, ROWS))) * 1031u + uint(tube.hue * 100.0) * 65537u;
	float pace = mix(2.0, 3.6, random(lane));
	float run = hoop * pace + 50.0 * random(lane + 1u);
	uint panel = lane + uint(int(floor(run)) + 512) * 17u;
	float blur = clamp(smear * pace, 0.04, 0.5);
	float shape = stripe(run, 0.06, 0.94, blur) * smoothstep(0.0, 0.12, 0.5 - abs(around - row - 0.5));
	float level = random(panel + 2u);
	level = level < 0.5 ? 0.0 : mix(0.04, 0.5, pow(2.0 * level - 1.0, 1.5)) * (1.0 + rush);
	level = mix(level * shape, 0.14, smoothstep(0.35, 0.5, blur));
	float hue = tube.hue + mix(0.12, 0.3, rush) * (2.0 * random(panel + 3u) - 1.0);
	vec3 wall = TDHSVToRGB(vec3(fract(hue), random(panel + 4u) < 0.15 ? 0.25 : 0.95, 1.0));

	// The cells.
	float travelled = 0.9 * exp(0.16 * t) / 0.16;
	vec3 point = uDensity * vec3(ray.xy, ray.z * exp(-0.13 * t));
	float face;
	ivec3 cell = voronoiCell(point + vec3(3.5, 7.5, travelled), face);
	vec3 chance = random3(cell + 991);
	float edge = smoothstep(0.03, 0.1, face / sqrt(max(uDensity, 0.1)));
	vec3 color = TDHSVToRGB(vec3(fract(tube.hue + 0.5 * chance.z), 1.0, 1.0)) * (chance.x < 0.3 ? 0.0 : mix(0.02, 0.15, chance.y * chance.y)) * edge;

	// Panels go over the cells, and hoops of light and shadow over both.
	color = mix(color, wall * level * mix(0.35, 1.0, edge), clamp(level * 12.0, 0.0, 1.0));
	float ring = clamp(smear, 0.03, 0.3);
	float sharp = smoothstep(0.5, 0.2, smear);
	color *= 1.0 - 0.9 * mix(0.3, stripe(hoop, 0.45, 0.75, ring), sharp);
	color += mix(TDHSVToRGB(vec3(tube.hue, 0.5, 1.0)), vec3(1.0), 0.5) * 0.5 * mix(0.1, stripe(hoop, 0.0, 0.1, ring), sharp);

	// The light at the end of the tube. You burst through it into the next one, or out into nothing for a moment.
	float leave = t < 4.0 ? (t - 3.65) / 0.35 : t < 7.0 ? 0.0 : (t - 8.9) / 1.05;
	float front = mix(14.0, -6.5, pow(clamp(leave, 0.0, 1.0), 1.5));
	color += mix(vec3(0.3, 0.55, 1.0), vec3(1.0), rush) * smoothstep(front, front + 5.0, depth) * mix(0.4, 1.4, rush);
	if (t > 6.65 && t < 7.0)
		color = vec3(1.0) * exp(-pow(geodesic(direction, middle) / 0.07, 2.0)); // one star ahead, and silence
	return color;
}

/**
 * Tendrils that grow out of the burst, reach past you and close around you. The result is how far a point is from the
 * nearest one, below 0 inside; `along` is how far it is towards that one's tip, from 0 to 1.
 *
 * Each grows along its own path and stays where it has grown, except for a sway that travels out to the tip.
 */
float tendrils(float away, float turning, uint seed, float t, out float along) {
	const int ARMS = 5;
	float nearest = 1e3;
	along = 0.0;
	for (int i = 0; i < ARMS; i++) {
		uint one = seed + 32u + uint(i) * 8u;
		float late = 0.35 * random(one);
		float grown = max(0.0, t - late) / (1.75 - late);
		// Feeling its way at first, then a lunge.
		float tip = 0.1 + 0.55 * smoothstep(0.0, 0.45, grown) + 3.6 * grown * grown * grown;
		float part = away / tip;
		float root = 2.0 * SPHERE_PI * (float(i) + 0.6 * random(one + 1u)) / float(ARMS);
		float bend = mix(0.5, 1.3, random(one + 2u)) * (random(one + 3u) < 0.5 ? -1.0 : 1.0);
		float sway = 0.28 * smoothstep(0.0, 0.8, away) * sin(4.0 * away - 7.0 * t + 6.3 * random(one + 4u));
		// The tip curls before the rest straightens out behind it.
		float path = root + bend * away * exp(-0.6 * away) + sway + 0.35 * sign(bend) * pow(min(part, 1.0), 6.0);
		float aside = abs(mod(turning - path + SPHERE_PI, 2.0 * SPHERE_PI) - SPHERE_PI);

		// Thick where it is close to you, and swelling until they all meet.
		float thick = (0.03 + 0.11 * sin(min(away, 0.5 * SPHERE_PI))) * mix(0.8, 1.2, random(one + 5u));
		thick *= sqrt(max(0.0, 1.0 - part * part));
		thick += 1.3 * smoothstep(1.1, 1.85, t) * smoothstep(1.0, 0.8, part);
		float gap = part < 1.0 ? min(aside, 0.5 * SPHERE_PI) * max(sin(away), 0.05) - thick : length(vec2(away - tip, aside * sin(away)));
		if (gap < nearest) {
			nearest = gap;
			along = min(part, 1.0);
		}
	}
	return nearest;
}

/** A shot that tears the sky open. Everything is pulled in, you included, and then it never happened. */
vec3 wormhole(vec3 direction) {
	// The show stands still during the trip, so this names the launch all the way through.
	uint seed = uint(uPasses - min(uWormhole, WORMHOLE_CLIMB) / PERIOD) * 7919u + 77u;
	float turn = random(seed) * 2.0 * SPHERE_PI;
	float drift = mix(-0.15, 0.15, random(seed + 1u));
	float elevation = radians(58.0);
	vec3 middle = vec3(cos(elevation) * cos(turn), sin(elevation), cos(elevation) * sin(turn));
	vec3 side = normalize(cross(middle, vec3(0, 1, 0)));
	vec3 above = cross(side, middle);
	float away = geodesic(direction, middle);
	vec2 heading = vec2(dot(direction, side), dot(direction, above));
	heading /= max(length(heading), 1e-6);

	if (uWormhole < WORMHOLE_CLIMB) {
		// It climbs like any other, but the color is wrong.
		float progress = uWormhole / WORMHOLE_CLIMB;
		float height = elevation - radians(5.0);
		vec2 end = arc(drift, height, 1.0);
		float flicker = random(seed + 15u + uint(uWormhole * 30.0));
		float light = streak(heading * away, arc(drift, height, progress) - end, arc(drift, height, max(0.0, progress - 0.2)) - end, STAR * mix(1.9, 1.0, progress));
		return fireworks(direction) + vec3(0.45, 0.15, 1.0) * mix(1.6, 0.7, progress) * mix(0.6, 1.0, flicker) * light;
	}

	float t = uWormhole - WORMHOLE_CLIMB;
	float turning = atan(heading.y, heading.x);

	float along;
	float beyond = tendrils(away, turning, seed, t, along);
	// They all come out of one hole.
	beyond = min(beyond, away - radians(6.0) * (1.0 - exp(-6.0 * t)));

	vec3 color = vec3(0.0);
	if (direction.y < -0.1)
		return color; // no LEDs down there, and what follows is slow
	if (beyond < 0.0 || t > 2.0) {
		color = hyperspace(direction, middle, side, above, t);
	} else {
		// The rest of the sky is dragged in.
		float pull = smoothstep(0.1, 1.5, t);
		float from = away * (1.0 + 2.5 * pull * pull) + 0.5 * pull;
		float wound = turning + 0.8 * pull / (0.3 + away);
		if (from < SPHERE_PI)
			color = fireworks(middle * cos(from) + (side * cos(wound) + above * sin(wound)) * sin(from));
	}
	if (t < 2.0) {
		// They are solid light, with pulses running out to the tips, until it clears to show what is inside.
		float edge = beyond > 0.0 ? beyond / radians(2.0) : beyond / mix(0.7, 0.12, smoothstep(1.0, 1.7, t));
		float pulse = pow(0.5 + 0.5 * sin(9.0 * sqrt(away) - 13.0 * t), 2.0);
		float glow = mix(0.05, 0.6, max(pulse * 0.7, pow(along, 5.0)));
		color += mix(vec3(0.2, 0.1, 1.0), vec3(0.5, 0.6, 1.0), glow) * glow * exp(-edge * edge) * smoothstep(0.0, 0.1, t) * smoothstep(2.0, 1.5, t);
	}
	return color + vec3(8.0) * exp(-t / 0.04) * exp(-pow(away / 0.12, 2.0));
}

void main() {
	vec3 direction = sphereDirection(vUV.st);
	bool open = uWormhole >= 0.0 && uWormhole < WORMHOLE_CLIMB + WORMHOLE_TRIP;
	fragColor = TDOutputSwizzle(vec4(open ? wormhole(direction) : fireworks(direction), 1.0));
}
