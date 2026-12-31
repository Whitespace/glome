// A wormhole tears open, its tendrils close around you, and it pulls the whole dome through hyperspace. At the end there
// is a light, you go right past it, and then it was never there. Until the next one, somewhere else.

uniform float uTrips;    // how many trips there have been, for where the next one opens
uniform float uSeconds;  // since this one opened. A trip takes 10.
uniform float uDensity;  // how many cells fit between you and the dome
uniform float uSpeed;    // how fast you fly, as a multiple
uniform float uStripes;  // how close together the hoops and panels are, as a multiple
uniform float uBlur;     // 0 draws every frame sharp, 1 smears things by how far they move in a frame
uniform float uShake;    // how hard it rattles, as a multiple

#include "../../sphere_glsl"
#include "../../random_glsl"

out vec4 fragColor;

const float TRIP = 10.0; // const_rate starts one every 11 seconds, so there is a moment of dark in between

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

// The wormhole is one tube of radius 1, and you never stop speeding up. Things get longer the further in they are, but
// they still come faster and faster. There is no limit on how fast anything passes: how it looks at 60 frames a second
// is something to find out with the sliders, not to rule out here.
const float SPEED = 4.5;     // radii a second at first
const float QUICKEN = 0.25;  // how fast that grows
const float HOOPS = 1.5;     // hoops a second at first
const float HOOPS_QUICKEN = 0.16;

/** How many hoops there are up to a place in the tube. */
float hoops(float place) {
	return uSpeed * HOOPS / HOOPS_QUICKEN * pow(max(place, 0.01) * QUICKEN / (uSpeed * SPEED), HOOPS_QUICKEN / QUICKEN);
}

/** Which way the tube is bending at a place. */
float bending(float place) {
	return 0.45 * hoops(place);
}

/** Where the middle of the tube is, across from a straight line. The bends stay as hard as they get longer. */
vec2 tubeMiddle(float place) {
	float turn = bending(place);
	float size = 1.1 * place * QUICKEN / (HOOPS_QUICKEN * max(hoops(place), 0.01));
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
 * The panels are staggered, so any one spot changes far faster than the dome as a whole does. Between them you see that space is packed with solid cells, dark where
 * their faces meet. The dome is a curved slice through those, and flying it through them shows how they are built.
 */
vec3 hyperspace(vec3 direction, vec3 middle, vec3 side, vec3 above, float t) {
	float speed = uSpeed * SPEED * exp(QUICKEN * t);
	float place = speed / QUICKEN;
	float rush = smoothstep(1.0, 9.5, t);

	// It shakes, and it banks into the bends.
	vec2 shake = uShake * mix(0.008, 0.04, rush) * vec2(sin(61.0 * t) + sin(37.0 * t + 1.0), sin(53.0 * t + 2.0) + sin(29.0 * t));
	float bank = 0.7 * sin(bending(place));
	vec3 ray = vec3(dot(direction, side), dot(direction, above), dot(direction, middle));
	ray.xy = mat2(cos(bank), sin(bank), -sin(bank), cos(bank)) * ray.xy + shake * ray.z;
	ray = normalize(vec3(ray.xy, ray.z - dot(shake, ray.xy)));

	// Follow the ray until it leaves the tube, so that a bend hides whatever is behind it.
	vec2 here = tubeMiddle(place);
	vec2 slope = (tubeMiddle(place + 0.1) - tubeMiddle(place - 0.1)) / 0.2;
	float far = 0.7;
	float near = 0.0;
	float gap = 0.0;
	float before = -1.0;
	for (int i = 0; i < 40; i++) {
		vec3 at = ray * far;
		gap = length(at.xy - (tubeMiddle(place + at.z) - here - slope * at.z)) - 1.0;
		if (gap > 0.0)
			break;
		near = far;
		before = gap;
		far *= 1.13;
	}
	vec3 at = ray * (gap > 0.0 ? mix(near, far, before / (before - gap)) : far);
	float depth = at.z;
	vec2 across = at.xy - (tubeMiddle(place + depth) - here - slope * depth);

	// With blur, everything smears by how far it moves in a frame, and blends together where it is finer than the LEDs.
	float hoop = uStripes * hoops(place + depth);
	float per = abs(uStripes * hoops(place + depth + 0.05) - hoop) / 0.05;
	float smear = uBlur * per * (0.02 * (1.0 + depth * depth) + speed / 120.0);

	// Panels, in rows along the tube. Every row runs at its own pace.
	const float ROWS = 14.0;
	float around = atan(across.y, across.x) / (2.0 * SPHERE_PI) * ROWS;
	float row = floor(around);
	uint lane = uint(int(mod(row, ROWS))) * 1031u;
	float pace = mix(2.0, 3.6, random(lane));
	float run = hoop * pace + 50.0 * random(lane + 1u);
	uint panel = lane + uint(int(floor(run)) + 512) * 17u;
	float blur = clamp(smear * pace, 0.02, 0.5);
	float shape = stripe(run, 0.06, 0.94, blur) * smoothstep(0.0, 0.12, 0.5 - abs(around - row - 0.5));
	float level = random(panel + 2u);
	level = level < 0.5 ? 0.0 : mix(0.04, 0.5, pow(2.0 * level - 1.0, 1.5)) * (1.0 + rush);
	level = mix(level * shape, 0.14, smoothstep(0.35, 0.5, blur));
	// One color, from deep blue to white. Light and shadow carry the speed, and more colors would only distract.
	vec3 deep = vec3(0.02, 0.16, 1.0);
	vec3 pale = vec3(0.6, 0.8, 1.0);
	vec3 wall = mix(deep, pale, clamp(random(panel + 3u) + 0.4 * rush - 0.3, 0.0, 1.0));

	// The cells.
	float travelled = uSpeed * 0.9 * exp(0.16 * t) / 0.16;
	vec3 point = uDensity * vec3(ray.xy, ray.z * exp(-0.13 * t));
	float face;
	ivec3 cell = voronoiCell(point + vec3(3.5, 7.5, travelled), face);
	vec3 chance = random3(cell + 991);
	float edge = smoothstep(0.03, 0.1, face / sqrt(max(uDensity, 0.1)));
	vec3 color = deep * (chance.x < 0.3 ? 0.0 : mix(0.02, 0.15, chance.y * chance.y)) * edge;

	// Panels go over the cells, and hoops of light and shadow over both.
	color = mix(color, wall * level * mix(0.35, 1.0, edge), clamp(level * 12.0, 0.0, 1.0));
	float ring = clamp(smear, 0.01, 0.3);
	float sharp = smoothstep(0.5, 0.2, smear);
	color *= 1.0 - 0.9 * mix(0.3, stripe(hoop, 0.45, 0.75, ring), sharp);
	color += pale * 0.5 * mix(0.1, stripe(hoop, 0.0, 0.1, ring), sharp);

	// The light at the end of the tube comes to meet you, and goes right past.
	float leave = (t - 8.9) / 1.05;
	float front = mix(14.0, -6.5, pow(clamp(leave, 0.0, 1.0), 1.5));
	color += mix(vec3(0.3, 0.55, 1.0), vec3(1.0), rush) * smoothstep(front, front + 5.0, depth) * mix(0.4, 1.4, rush);
	return color;
}

/**
 * Tendrils that grow out of the hole, reach past you and close around you. The result is how far a point is from the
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

vec3 wormhole(vec3 direction, float t) {
	uint seed = uint(uTrips) * 7919u + 77u;
	float turn = random(seed) * 2.0 * SPHERE_PI;
	float elevation = radians(58.0);
	vec3 middle = vec3(cos(elevation) * cos(turn), sin(elevation), cos(elevation) * sin(turn));
	vec3 side = normalize(cross(middle, vec3(0, 1, 0)));
	vec3 above = cross(side, middle);
	float away = geodesic(direction, middle);
	vec2 heading = vec2(dot(direction, side), dot(direction, above));
	heading /= max(length(heading), 1e-6);

	float turning = atan(heading.y, heading.x);

	float along;
	float beyond = tendrils(away, turning, seed, t, along);
	// They all come out of one hole.
	beyond = min(beyond, away - radians(6.0) * (1.0 - exp(-6.0 * t)));

	vec3 color = vec3(0.0);
	if (direction.y < -0.1)
		return color; // no LEDs down there, and what follows is slow
	if (beyond < 0.0 || t > 2.0)
		color = hyperspace(direction, middle, side, above, t);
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
	vec3 color = uSeconds < TRIP ? wormhole(sphereDirection(vUV.st), max(uSeconds, 0.0)) : vec3(0.0);
	fragColor = TDOutputSwizzle(vec4(color, 1.0));
}
