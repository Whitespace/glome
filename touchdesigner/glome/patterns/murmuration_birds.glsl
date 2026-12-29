// Moves the birds. Each pixel is a bird: where it is in the lower half of the image, how it flies in the upper half.
//
// Every bird does three things: it stays out of its neighbours' way, flies the way they fly, and stays near them. All
// the shapes come out of that. They follow a point that wanders over the dome, and scatter when the falcon comes through.

uniform float uStep;     // seconds since the last frame
uniform float uTime;     // loops at 1024
uniform float uBirds;
uniform float uTogether; // how much they want to be close
uniform float uFalcon;   // how much it scares them
uniform float uSpeed;    // of flight, in radians a second

#include "../../sphere_glsl"
#include "../../random_glsl"
#include "../../noise_glsl"

out vec4 fragColor;

const int WIDE = 64, MOST = 2048;

vec3 place(int i) { return texelFetch(sTD2DInputs[0], ivec2(i % WIDE, i / WIDE), 0).xyz; }
vec3 flight(int i) { return texelFetch(sTD2DInputs[0], ivec2(i % WIDE, i / WIDE + MOST / WIDE), 0).xyz; }

/** Somewhere on the upper part of the dome, wandering. */
vec3 wander(float t, float from, float lowest) {
	vec2 p = 1.5 * vec2(noise(vec3(from, 0.5, t)), noise(vec3(from + 50.0, 0.5, t)));
	float away = min(length(p), 1.0) * lowest;
	p = normalize(p + 0.0001);
	return vec3(p.x * sin(away), cos(away), p.y * sin(away));
}

void main() {
	ivec2 at = ivec2(gl_FragCoord.xy);
	bool flying = at.y >= MOST / WIDE;
	int me = (at.y % (MOST / WIDE)) * WIDE + at.x;
	vec3 p = place(me), v = flight(me);
	float speed = max(uSpeed, 0.0001);

	if (!(dot(p, p) > 0.5)) {
		// Just hatched.
		uint seed = uint(me) * 4u + 1u;
		float turn = random(seed) * 2.0 * SPHERE_PI, away = 0.6 * sqrt(random(seed + 1u));
		p = vec3(sin(away) * cos(turn), cos(away), sin(away) * sin(turn));
		v = speed * normalize(cross(p, vec3(random(seed + 2u) - 0.5, 0.3, 0.7)));
	} else {
		vec3 apart = vec3(0.0), along = vec3(0.0), middle = vec3(0.0);
		float near = 0.0, seen = 0.0;
		int birds = int(uBirds);
		for (int i = 0; i < birds; i++) {
			if (i == me)
				continue;
			vec3 other = place(i), gap = p - other;
			float d2 = dot(gap, gap);
			if (d2 > 0.045)
				continue;
			float close = 1.0 - d2 / 0.045;
			middle += other * close;
			seen += close;
			if (d2 < 0.012) {
				float w = 1.0 - d2 / 0.012;
				along += flight(i) * w;
				near += w;
			}
			if (d2 < 0.0065)
				apart += gap / (sqrt(d2) + 0.004) * (1.0 - sqrt(d2 / 0.0065));
		}
		vec3 push = apart * 1.5;
		if (near > 0.0)
			push += (along / near - v) / speed * 3.2;
		if (seen > 0.0)
			push += (middle / seen - p) * 9.0 * uTogether;

		// Restless: neighbours get about the same nudge, and it runs through the flock.
		push += 0.9 * vec3(noise(vec3(p.xz * 3.0, uTime * 5.0)), 0.0, noise(vec3(p.zx * 3.0 + 90.0, uTime * 5.0)));

		vec3 goal = wander(uTime, 10.0, radians(62.0)) - p;
		push += goal * (0.5 + 1.2 * dot(goal, goal));

		vec3 falcon = p - wander(uTime * 3.0, 200.0, radians(75.0));
		push += uFalcon * 9.0 * normalize(falcon + 0.0001) * exp(-dot(falcon, falcon) / 0.045);

		// The dome ends here.
		push.y += 9.0 * smoothstep(0.5, 0.2, p.y);

		// How fast they can turn goes with how fast they fly.
		push -= p * dot(push, p);
		push *= min(1.0, 6.0 / max(length(push), 0.0001));
		v += push * speed * uStep * speed / 0.6;
		v -= p * dot(v, p);
		v *= clamp(length(v), 0.75 * speed, 1.3 * speed) / max(length(v), 0.0001);

		float gone = length(v) * uStep;
		vec3 heading = normalize(v + 0.0000001);
		vec3 next = normalize(p * cos(gone) + heading * sin(gone));
		v = length(v) * normalize(heading * cos(gone) - p * sin(gone));
		p = next;
	}
	fragColor = vec4(flying ? v : p, 1.0);
}
