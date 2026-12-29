// Dark clouds roll over. Now and then one glows from the inside, and sometimes lightning forks across the dome.

uniform float uTime;      // for the clouds. Loops at 1024.
uniform float uGlows;     // counts up by 1 for every glow
uniform float uGlowEvery; // seconds from one to the next
uniform float uBolts;     // the same for lightning
uniform float uBoltEvery;
uniform vec2 uStrike;     // seconds since someone pressed Strike, and a random number for that one
uniform float uForks;
uniform float uClouds;    // brightness
uniform float uLightning; // brightness

#include "../../sphere_glsl"
#include "../../random_glsl"
#include "../../noise_glsl"

out vec4 fragColor;

const vec3 CLOUD = vec3(0.16, 0.24, 0.55);
const vec3 GLOW = vec3(0.45, 0.42, 1.0);
const vec3 BOLT = vec3(0.85, 0.9, 1.0);

/** Lightning flickers: a few strokes down the same path, each fading fast. */
float flicker(float age, uint seed) {
	float light = 0.0;
	float at = 0.0;
	for (uint i = 0u; i < 4u; i++) {
		float x = age - at;
		if (x > 0.0)
			light = max(light, (i == 0u ? 1.0 : 0.4 + 0.6 * random(seed + 40u + i)) * exp(-11.0 * x));
		at += 0.05 + 0.16 * random(seed + 50u + i);
	}
	return light;
}

/** A jagged line that wanders to both sides of 0. */
float jagged(float s, uint seed) {
	float sum = 0.0, size = 0.15, scale = 2.6;
	for (uint i = 0u; i < 4u; i++) {
		float x = s * scale + 100.0;
		uint n = uint(floor(x)) + seed * 7919u + i * 104729u;
		sum += size * (mix(random(n), random(n + 1u), fract(x)) - 0.5) * 2.0;
		size *= 0.5;
		scale *= 2.2;
	}
	return sum;
}

/** A point on a stroke of lightning, some way along. */
vec3 onStroke(vec3 from, vec3 heading, float s, uint seed) {
	float off = jagged(s, seed) * min(s * 6.0, 1.0);
	return normalize((from * cos(s) + heading * sin(s)) * cos(off) + cross(from, heading) * sin(off));
}

/** How much light one stroke gives here: a bright line, and a little around it. */
float stroke(vec3 p, vec3 from, vec3 heading, float reach, float width, uint seed) {
	vec3 side = cross(from, heading);
	float s = atan(dot(p, heading), dot(p, from));
	if (s < -0.1 || s > reach + 0.1)
		return 0.0;
	float along = clamp(s, 0.0, reach);
	float ends = max(abs(s - along), 0.0);
	float off = jagged(along, seed) * min(along * 6.0, 1.0);
	float slope = (jagged(along + 0.01, seed) - jagged(max(along - 0.01, 0.0), seed)) / 0.02;
	float away = length(vec2((asin(clamp(dot(p, side), -1.0, 1.0)) - off) / sqrt(1.0 + slope * slope), ends));
	width *= 1.0 - 0.5 * along / max(reach, 0.01);
	return smoothstep(width * 1.6, width * 0.6, away) + 0.05 * exp(-away * away / 0.012);
}

vec3 somewhere(uint seed, float lowest) {
	float turn = random(seed) * 2.0 * SPHERE_PI, away = lowest * sqrt(random(seed + 1u));
	return vec3(sin(away) * cos(turn), cos(away), sin(away) * sin(turn));
}

/** Adds one flash of lightning. `x` is the bolt, `y` the light it throws on the clouds. */
vec2 lightning(vec3 p, float age, uint seed) {
	if (age < 0.0 || age > 1.4)
		return vec2(0.0);
	float light = flicker(age, seed);
	vec3 middle = somewhere(seed, radians(35.0)), any = somewhere(seed + 7u, radians(90.0));
	vec3 heading = normalize(any - middle * dot(any, middle) + vec3(0.001, 0.0, 0.002));
	float whole = radians(mix(80.0, 130.0, random(seed + 3u)));
	vec3 from = middle * cos(whole / 2.0) - heading * sin(whole / 2.0);
	heading = middle * sin(whole / 2.0) + heading * cos(whole / 2.0);
	float grown = min(age / 0.09, 1.0) * whole;

	float bolt = stroke(p, from, heading, grown, radians(1.7), seed);
	int forks = int(round(uForks));
	for (int i = 0; i < forks; i++) {
		uint own = seed + 101u * uint(i + 1);
		float at = whole * mix(0.12, 0.8, (float(i) + random(own)) / float(forks));
		if (at > grown)
			continue;
		vec3 start = onStroke(from, heading, at, seed);
		vec3 onwards = normalize(heading * cos(at) - from * sin(at));
		onwards = normalize(onwards - start * dot(onwards, start));
		float bend = mix(0.35, 0.8, random(own + 1u)) * (i % 2 == 0 ? 1.0 : -1.0);
		vec3 way = onwards * cos(bend) + cross(start, onwards) * sin(bend);
		float reach = min(grown - at, whole * mix(0.18, 0.42, random(own + 2u)));
		bolt = max(bolt, 0.8 * stroke(p, start, way, reach, radians(1.3), own));
	}
	float away = geodesic(p, middle);
	return vec2(bolt * light, light * exp(-away * away / 0.5));
}

void main() {
	vec3 p = sphereDirection(vUV.st);
	float across = max(length(p.xz), 0.0001);
	vec2 sky = p.xz / across * atan(across, p.y);

	// Two layers of noise push each other around, so the clouds roll instead of slide.
	vec3 q = vec3(sky * 1.5, uTime);
	q.x += uTime * 2.0;
	vec2 roll = vec2(noise(q + vec3(40.0, 0.0, 0.0)), noise(q + vec3(0.0, 80.0, 0.0)));
	float cloud = clamp(0.5 + 0.95 * layeredNoise(q + vec3(1.1 * roll, 0.0), 4), 0.0, 1.0);
	vec3 color = CLOUD * uClouds * cloud * cloud * cloud * 1.6;

	// Glows start deep inside a cloud. Its thick parts hide them, and its edges light up.
	float inside = 0.0;
	for (int i = 0; i < 4; i++) {
		float n = floor(uGlows) - float(i);
		uint seed = uint(int(n) + 8192) * 31u + 5u;
		float age = (uGlows - n - 0.8 * random(seed)) * uGlowEvery;
		if (age < 0.0 || age > 1.5)
			continue;
		float away = geodesic(p, somewhere(seed + 1u, radians(75.0)));
		float wide = radians(mix(14.0, 30.0, random(seed + 4u)));
		inside += mix(0.25, 0.8, random(seed + 5u)) * flicker(age * 0.55, seed) * exp(-away * away / (wide * wide));
	}

	vec2 bolts = vec2(0.0);
	for (int i = 0; i < 3; i++) {
		float n = floor(uBolts) - float(i);
		uint seed = uint(int(n) + 8192) * 977u + 11u;
		bolts += lightning(p, (uBolts - n - 0.8 * random(seed + 9u)) * uBoltEvery, seed);
	}
	bolts += lightning(p, uStrike.x, uint(uStrike.y) + 77u);

	float shape = 0.05 + 1.2 * smoothstep(0.25, 0.75, cloud) * (1.15 - 0.6 * cloud);
	color += GLOW * uLightning * shape * (0.6 * inside + 0.09 * bolts.y);
	color = mix(color, BOLT * uLightning, clamp(bolts.x, 0.0, 1.0));
	fragColor = TDOutputSwizzle(vec4(color, 1.0));
}
