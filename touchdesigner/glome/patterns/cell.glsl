// A zoom that never ends: living tissue, one cell and everything moving around inside it, one of its mitochondria, the
// little motors on the folds in there, and what those are made of, which turns out to be living tissue.
//
// The dome is a flat world wrapped around you. One point of it, the focus, is in the middle of a panel and never moves;
// everything grows out of it, slides past you and leaves behind you. Everything is measured from the focus, in cells
// (a cell is about 2 wide), and `scale` says how big one unit is on the dome. Things too small to see fade in as they
// grow.

uniform float uJourney; // counts up by 1 for every trip from tissue to tissue. Loops at 1024.
uniform float uView;    // 0 to keep zooming, or stay with 1 tissue, 2 cell, 3 mitochondrion, 4 motors
uniform float uTime;    // for everything that moves by itself, in seconds. Loops at 1024.
uniform float uBrightness;

#include "../../sphere_glsl"
#include "../../random_glsl"
#include "../../noise_glsl"

out vec4 fragColor;

const float START = 0.25;  // the scale where a trip begins
const float TRIP = 2600.0; // how many times bigger everything is at the end of it

const vec3 NUCLEUS = vec3(0.62, 0.0, 0.75);
const vec3 NUCLEOLUS = vec3(1.0, 0.25, 0.85);
const vec3 MITOCHONDRION = vec3(1.0, 0.22, 0.0);
const vec3 MATRIX = vec3(0.30, 0.02, 0.0);
const vec3 CRISTA = vec3(1.0, 0.50, 0.03);
const vec3 RETICULUM = vec3(0.0, 0.18, 1.0);
const vec3 GOLGI = vec3(1.0, 0.05, 0.25);
const vec3 LYSOSOME = vec3(0.25, 1.0, 0.0);
const vec3 VESICLE = vec3(0.75, 1.0, 1.0);
const vec3 TUBULE = vec3(0.0, 0.35, 0.35);
const vec3 ATP = vec3(1.0, 0.95, 0.6);

// The mitochondrion that the zoom goes into, as seen from the middle of its cell.
const vec2 TARGET = vec2(0.46, 0.16);
const float TARGET_TURN = 1.15;
const float FOLD = 0.05;       // from one fold in a mitochondrion to the next
const float FOLD_HALF = 0.0135; // half as thick as one
const float MOTOR = 0.0045;    // from one motor to the next

mat2 turned(float angle) {
	return mat2(cos(angle), -sin(angle), sin(angle), cos(angle));
}

float hash(uint seed, uint n) {
	return random(seed + n * 0x9E3779B9u);
}

vec2 hash2(uint seed, uint n) {
	return vec2(hash(seed, n), hash(seed, n + 1u));
}

/** A slow, endless wander around 0. */
vec2 wander(uint seed, uint n, float speed) {
	vec2 rate = floor(mix(vec2(3.0), vec2(9.0), hash2(seed, n)) * speed) * 2.0 * SPHERE_PI / 128.0;
	vec2 start = hash2(seed, n + 2u) * 2.0 * SPHERE_PI;
	return 0.7 * sin(uTime * rate + start) + 0.3 * sin(uTime * rate.yx * 2.0 + start.yx);
}

/** 1 inside a shape and 0 outside, with an edge as soft as an LED is wide. */
float fill(float away, float scale) {
	return smoothstep(0.03, -0.03, away * scale);
}

/** A line along the edge of a shape. It never gets too thin to see. */
float line(float away, float width, float scale) {
	return smoothstep(0.03, -0.03, (abs(away) - width) * scale - 0.03);
}

/** Fades something in once it is big enough to make out. */
float big(float size, float scale) {
	return smoothstep(0.03, 0.09, size * scale);
}

/** The motors that sit on a fold: ATP synthase. Each turns a third at a time, and lets go of an ATP every time. */
vec3 motors(vec2 p, float scale, vec3 color) {
	float s = scale * MOTOR;
	float seen = smoothstep(0.12, 0.28, s);
	if (seen == 0.0)
		return color;
	p /= MOTOR;
	const vec2 GRID = vec2(1.0, 1.7320508);
	color = mix(color, vec3(0.16, 0.03, 0.0), seen);

	vec3 balls = vec3(0.0);
	float ball = 0.0;
	for (int k = 0; k < 2; k++) {
		vec2 shift = GRID * 0.5 * float(k);
		vec2 nearest = floor((p - shift) / GRID + 0.5);
		for (int j = -1; j <= 1; j++)
			for (int i = -1; i <= 1; i++) {
				vec2 n = nearest + vec2(i, j);
				vec2 from = p - shift - n * GRID;
				if (dot(from, from) > 1.0)
					continue;
				uint seed = uint(int(n.x) + 512) * 1031u + uint(int(n.y) + 512) * 7u + uint(k) + 9001u;
				float beat = uTime * 0.75 + hash(seed, 1u);
				float step_ = floor(beat), part = fract(beat);
				float angle = (step_ + smoothstep(0.0, 0.45, part)) * 2.0 * SPHERE_PI / 3.0 + 6.0 * hash(seed, 2u);

				vec2 own = turned(angle) * from;
				float r = length(own), around = atan(own.y, own.x) / (2.0 * SPHERE_PI) * 6.0;
				float lobe = floor(around + 0.5), off = (around - lobe) * 2.0 * SPHERE_PI / 6.0;
				float disc = length(vec2(r * cos(off) - 0.27, r * sin(off))) - 0.135;
				vec3 paint = mod(lobe, 2.0) == 0.0 ? vec3(0.0, 0.75, 1.0) : vec3(1.0, 0.08, 0.45);
				color = mix(color, paint, fill(disc, s) * seen);
				color = mix(color, vec3(1.0, 0.85, 0.5), fill(r - 0.09, s) * seen);

				// The new ATP pops off and floats away.
				float way = 2.0 * SPHERE_PI * hash(seed, 7u + uint(mod(step_, 768.0)));
				vec2 at = vec2(cos(way), sin(way)) * (0.3 + 0.55 * part);
				ball = max(ball, fill(length(from - at) - 0.075 * smoothstep(0.0, 0.15, part) * (1.0 - smoothstep(0.7, 1.0, part)), s) * step(0.01, part));
			}
	}
	return mix(color, ATP, ball * seen);
}

/** A mitochondrion lying along x. `p` is measured from the middle of one of its folds. */
vec4 mitochondrion(vec2 p, float halfLength, float halfWidth, float bend, float scale) {
	p.y += bend * p.x * p.x;
	vec2 inside = vec2(max(abs(p.x) - halfLength + halfWidth, 0.0), p.y);
	float away = length(inside) - halfWidth;
	float shape = fill(away, scale);
	if (shape == 0.0)
		return vec4(0.0);

	// Folds come in from both sides by turns.
	float n = floor(p.x / FOLD + 0.5), off = p.x - n * FOLD;
	float side = mod(n, 2.0) == 0.0 ? 1.0 : -1.0;
	float wave = 0.004 * sin(p.y * 70.0 + n * 2.0 + uTime * 2.0 * SPHERE_PI / 8.0) * smoothstep(0.0, 0.03, abs(p.y));
	float fold = max(abs(off + wave) - FOLD_HALF, side * p.y - halfWidth * 0.45);

	float seen = big(FOLD * 0.5, scale);
	vec3 color = mix(MITOCHONDRION, MATRIX, seen);
	float on = fill(fold, scale) * seen;
	// Sparks of energy run along the folds.
	float pulse = 0.65 + 0.35 * sin(p.y * 60.0 * side - uTime * 2.0 * SPHERE_PI / 2.0 + n * 1.7);
	color = mix(color, motors(p, scale, CRISTA * pulse), on);
	float skin = line(away + 0.008, 0.008, scale);
	color = mix(color, MITOCHONDRION, skin);
	return vec4(color, shape);
}

/** Living tissue, with `w` measured from the focus. */
vec3 tissue(vec2 w, float scale, uint trip) {
	vec2 u = w + TARGET;

	// Which cell is this, and how far is it to the edge? Every cell breathes a little.
	vec2 grid = floor(u / 2.0 + 0.5), middle = vec2(0.0);
	uint seed = 0u;
	float best = 1e9;
	vec2 id = grid;
	vec2 middles[25];
	for (int i = 0; i < 25; i++) {
		vec2 n = grid + vec2(i % 5 - 2, i / 5 - 2);
		uint own = uint(int(n.x) + 4096) * 8209u + uint(int(n.y) + 4096) * 3u + trip * 65537u;
		vec2 at = n * 2.0;
		if (n != vec2(0.0))
			at += (hash2(own, 1u) - 0.5) * 0.9 + 0.12 * wander(own, 3u, 1.5);
		middles[i] = at;
		float d = dot(u - at, u - at);
		if (d < best) {
			best = d;
			middle = at;
			seed = own;
			id = n;
		}
	}
	float edge = 1e9;
	for (int i = 0; i < 25; i++) {
		vec2 between = middles[i] - middle;
		if (dot(between, between) > 0.0001)
			edge = min(edge, dot(0.5 * (middles[i] + middle) - u, normalize(between)));
	}
	bool target = id == vec2(0.0);
	vec2 p = u - middle;
	edge -= 0.05 + 0.02 * sin(atan(p.y, p.x) * 5.0 + uTime * 2.0 * SPHERE_PI / 16.0);
	float inside = fill(-edge, scale);

	// Each cell has a color of its own, that its membrane shows at full strength.
	float hue = target ? 0.45 : hash(seed, 11u);
	vec3 skin = mix(mix(vec3(0.0, 1.0, 0.45), vec3(0.0, 0.45, 1.0), smoothstep(0.0, 0.55, hue)), vec3(0.55, 0.1, 1.0), smoothstep(0.6, 1.0, hue));
	vec3 color = skin * mix(0.20, 0.035, smoothstep(0.3, 1.5, scale));

	// The rest of the cell is laid out around its nucleus, turned its own way.
	float turn = target ? 0.0 : hash(seed, 12u) * 2.0 * SPHERE_PI;
	p = turned(turn) * p;
	vec2 heart = vec2(-0.30, -0.12) + 0.02 * wander(seed, 20u, 1.0);
	vec2 h = p - heart;
	float r = length(h), around = atan(h.y, h.x);

	// Tracks run from beside the nucleus to the edge, and vesicles are carried along them.
	vec2 hub = vec2(0.02, 0.0);
	float tracks = big(0.05, scale);
	if (tracks > 0.0)
		for (uint i = 0u; i < 9u; i++) {
			float angle = (float(i) + 0.6 * hash(seed, 30u + i)) * 2.0 * SPHERE_PI / 9.0;
			vec2 way = vec2(cos(angle), sin(angle)), from = p - hub;
			float along = dot(from, way), off = dot(from, vec2(-way.y, way.x));
			off += 0.04 * sin(along * 6.0 + float(i) + uTime * 2.0 * SPHERE_PI / 32.0) * along;
			if (along > 0.0)
				color = mix(color, TUBULE, 0.6 * line(off, 0.003, scale) * tracks);
			// Some walk out and some walk in.
			float walk = fract(uTime * (3.0 + floor(5.0 * hash(seed, 50u + i))) / 64.0 + hash(seed, 60u + i));
			if (hash(seed, 70u + i) > 0.6)
				walk = 1.0 - walk;
			float there = length(vec2(along - walk * 0.95, off));
			color = mix(color, VESICLE, fill(there - 0.034 * smoothstep(0.0, 0.1, walk) * smoothstep(1.0, 0.85, walk), scale) * tracks);
		}

	// Folded sheets hug one side of the nucleus.
	float sheets = big(0.045, scale);
	float wavy = r - 0.29 + 0.012 * sin(around * 9.0 + uTime * 2.0 * SPHERE_PI / 16.0);
	float layer = clamp(floor(wavy / 0.06 + 0.5), 1.0, 3.0);
	float reach = smoothstep(2.0 - 0.25 * layer, 1.8 - 0.25 * layer, abs(mod(around + 2.2 + SPHERE_PI, 2.0 * SPHERE_PI) - SPHERE_PI));
	color = mix(color, RETICULUM, line(wavy - layer * 0.06, 0.013, scale) * reach * sheets);

	// The Golgi: a stack of bent plates that sends out what the cell makes.
	vec2 g = turned(0.9) * (p - vec2(0.02, 0.50) - 0.02 * wander(seed, 24u, 1.0));
	g.x += 0.22;
	float bow = length(g), plate = clamp(floor((bow - 0.22) / 0.055 + 0.5), -1.0, 1.0);
	float wide = smoothstep(0.75, 0.65, abs(atan(g.y, g.x)) + 0.12 * abs(plate));
	color = mix(color, GOLGI, line(bow - 0.22 - plate * 0.055, 0.014, scale) * wide * sheets);

	// The nucleus.
	float wobble = 0.012 * sin(around * 3.0 + uTime * 2.0 * SPHERE_PI / 16.0);
	float nucleus = r - 0.28 + wobble;
	vec3 dna = NUCLEUS * (0.35 + 0.35 * smoothstep(-0.2, 0.5, noise(vec3(p * 9.0 + 50.0, float(trip) + 1.5 * sin(uTime * 2.0 * SPHERE_PI / 64.0)))));
	dna = mix(NUCLEUS, dna, big(0.1, scale));
	dna = mix(dna, NUCLEUS * 1.3, line(nucleus + 0.015, 0.015, scale));
	dna = mix(dna, NUCLEOLUS, fill(length(h - 0.09 * wander(seed, 26u, 0.7)) - 0.085, scale));
	color = mix(color, dna, fill(nucleus, scale) * big(0.28, scale));

	// Lysosomes roam around and clean up.
	for (uint i = 0u; i < 3u; i++) {
		vec2 at = vec2(0.12, 0.0) + vec2(0.6, 0.62) * wander(seed, 80u + 5u * i, 1.0 + 0.5 * float(i));
		float d = length(p - at) - 0.055;
		if (length(at - heart) > 0.36)
			color = mix(color, LYSOSOME, fill(d, scale) * big(0.055, scale));
	}

	// Mitochondria wriggle about. The zoom goes into the first one of the cell in the middle, so that one stays put.
	float shown = big(0.08, scale);
	if (shown > 0.0)
		for (uint i = 0u; i < 5u; i++) {
			bool chosen = target && i == 0u;
			float spot = chosen ? 0.0 : (float(i) - 2.0) * 0.95 + (i > 2u ? 0.5 : 0.0) + 0.3 * (hash(seed, 100u + i) - 0.5);
			vec2 at = 0.64 * vec2(cos(spot), sin(spot));
			float lean = spot + 1.57 + 0.9 * (hash(seed, 110u + i) - 0.5);
			float bend = 1.4 * sin(uTime * 2.0 * SPHERE_PI / (i % 2u == 0u ? 8.0 : 16.0) + 6.0 * hash(seed, 120u + i));
			vec2 size = vec2(mix(0.15, 0.21, hash(seed, 130u + i)), 0.07);
			if (chosen) {
				at = TARGET;
				lean = TARGET_TURN;
				size = vec2(0.24, 0.09);
			} else {
				if (target && i == 2u)
					continue;
				at += 0.05 * wander(seed, 140u + 5u * i, 1.5);
				lean += 0.35 * wander(seed, 160u + 5u * i, 1.0).x;
			}
			vec2 own = turned(lean) * (p - at);
			if (dot(own, own) > 0.09)
				continue;
			// Measured straight from the focus, or it would run out of digits this deep.
			if (chosen)
				own = turned(lean) * w;
			vec4 m = mitochondrion(own, size.x, size.y, bend, scale);
			color = mix(color, m.rgb, m.a * shown);
		}

	color *= inside;
	return mix(color, skin * 0.9, line(edge - 0.02, 0.022, scale));
}

/** The middle of the panel that a trip zooms into. */
vec3 focusOf(int trip) {
	const vec3 SPOTS[4] = vec3[](
		vec3(0.357, 0.934, 0.003), vec3(0.004, 0.851, -0.526), vec3(-0.357, 0.934, -0.003), vec3(-0.004, 0.851, 0.526));
	return normalize(SPOTS[trip & 3]);
}

void main() {
	vec3 direction = sphereDirection(vUV.st);
	float trip = floor(uJourney), part = fract(uJourney);

	// Slower while there is a whole cell to look at. This never stops and has no seam.
	const float CELL = 0.28;
	float zoom = part - 0.6 / (2.0 * SPHERE_PI) * (sin(2.0 * SPHERE_PI * (part - CELL)) + sin(2.0 * SPHERE_PI * CELL));
	int view = int(uView + 0.5);
	if (view > 0) {
		const float STAY[4] = float[](0.07, 0.22, 0.46, 0.86);
		zoom = STAY[view - 1] + 0.012 * sin(uTime * 2.0 * SPHERE_PI / 32.0);
		part = 0.5;
	}

	// While there is only tissue to see, it slides over to the next panel.
	vec3 focus = normalize(mix(focusOf(int(trip) - 1), focusOf(int(trip)), smoothstep(0.0, 0.16, part)));
	vec3 up = normalize(vec3(0.0, 1.0, 0.0) - focus * focus.y), right = cross(focus, up);
	vec2 q = vec2(dot(direction, right), dot(direction, up)) * 2.0 / max(1.0 + dot(direction, focus), 0.0001);
	// One slow turn for every trip. When the whole cell is in view, its nucleus is at the top of the dome.
	q = turned(2.0 * SPHERE_PI * (zoom - CELL) - 1.93) * q;

	float scale = START * pow(TRIP, zoom);
	uint seed = uint(int(trip)) & 1023u;
	vec3 color = tissue(q / scale, scale, seed);

	// Deep down, the next tissue is already there.
	float next = smoothstep(0.88, 0.995, zoom);
	if (next > 0.0)
		color = mix(color, tissue(q * TRIP / scale, scale / TRIP, (seed + 1u) & 1023u), next);
	fragColor = TDOutputSwizzle(vec4(color * uBrightness, 1.0));
}
