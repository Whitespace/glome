// The Briggs-Rauscher reaction in a still dish, from the first circle on.
//
// The real liquid goes from clear to amber, snaps to deep blue, fades to clear and does it all over again. Here it rests
// at black instead, so that only the rings light up: blue in front, amber behind it, and then dark.
//
// The color starts at a point and sets off the liquid next to it, so it spreads in circles. Every time around, each
// point sends out another ring. Where two rings meet they both end, because the liquid behind them is used up. Nothing
// flows: only the color moves.
//
// A run starts in the dark with a single circle. More points join in, and the whole reaction goes faster and faster,
// until it is spent and the dome stays dark for a while.

uniform float uRun;     // which run this is
uniform float uClock;   // times around since the run started. Counts faster and faster.
uniform float uSent;    // the same, but it stops when the last ring has left
uniform float uLeft;    // seconds until the next run
uniform float uCircles; // how many points the rings start from
uniform float uSpread;  // how far a ring gets in one time around, in radians
uniform float uBrightness;
uniform vec4 uAmber;
uniform vec4 uBlue;

#include "../../sphere_glsl"
#include "../../random_glsl"

out vec4 fragColor;

const int STAYS = 5; // rings that a point sends out before it moves somewhere else
const int MOST = 24; // rings to look back at

// The middles of the panels, so the circles start where they can be seen.
const vec3 PANELS[10] = vec3[](
	vec3(0.582, 0.577, -0.573), vec3(0.357, 0.934, 0.003), vec3(0.573, 0.577, 0.582), vec3(-0.582, 0.577, 0.573),
	vec3(-0.357, 0.934, -0.003), vec3(-0.573, 0.577, -0.582), vec3(-0.851, 0.526, -0.007), vec3(0.004, 0.851, -0.526),
	vec3(0.851, 0.526, 0.007), vec3(-0.004, 0.851, 0.526));

void main() {
	vec3 p = sphereDirection(vUV.st);
	int circles = clamp(int(uCircles + 0.5), 1, 10);
	int now = int(floor(uClock));
	int back = min(min(MOST, 2 + int(ceil(SPHERE_PI / uSpread))), now + 1);
	uint run = uint(uRun) * 6151u;

	// How long ago did the last ring pass here?
	float age = 1e9;
	for (int k = 0; k < back; k++) {
		int ring = now - k;
		float first = 1e9;
		// One more point joins in with every ring.
		for (int i = 0; i < min(circles, ring + 1); i++) {
			// They don't all move at the same time.
			uint stay = uint((ring + i * 2) / STAYS) + run;
			float late = i == 0 ? 0.0 : 0.6 * random(stay * 7919u + uint(i) * 104729u + 3u);
			if (float(ring) + late >= uSent)
				continue;
			int panel = int(random(stay * 31u + 17u) * 9.99) + i * 3;
			first = min(first, late + acos(clamp(dot(p, normalize(PANELS[panel % 10])), -1.0, 1.0)) / uSpread);
		}
		float since = uClock - float(ring) - first;
		if (since >= 0.0)
			age = min(age, since);
	}

	// Thin rings with soft edges and a lot of black, so eyes can rest.
	vec3 color = mix(uBlue.rgb, uAmber.rgb, smoothstep(0.09, 0.15, age));
	color *= smoothstep(0.0, 0.05, age) * (1.0 - smoothstep(0.17, 0.26, age));
	color *= smoothstep(4.0, 6.0, uLeft);
	fragColor = TDOutputSwizzle(vec4(color * uBrightness, 1.0));
}
