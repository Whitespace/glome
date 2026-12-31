// The message the Trisolarans put on every screen on Earth, in The Three-Body Problem.
//
// One letter to a panel. YOU and then ARE come up on the three panels in front, and BUGS goes right across the top.
// They read the same standing up and facing them, or lying down with your feet towards them. Every other time the whole
// message comes from the other side, so everyone gets it.

uniform float uRounds;  // counts up by 1 for every time it's said. Loops at 1024.
uniform float uSize;
uniform float uBrightness;
uniform vec4 uColor;

#include "../../sphere_glsl"
#include "../../random_glsl"

out vec4 fragColor;

const float ROUND = 15.0; // seconds, at normal speed

const vec3 FRONT[3] = vec3[](vec3(-0.573, 0.577, -0.582), vec3(0.004, 0.851, -0.526), vec3(0.582, 0.577, -0.573));
const vec3 ACROSS[4] = vec3[](
	vec3(-0.851, 0.526, -0.007), vec3(-0.357, 0.934, -0.003), vec3(0.357, 0.934, 0.003), vec3(0.851, 0.526, 0.007));

// Every letter is a few straight strokes, in a box from -1 to 1.
const int Y = 0, O = 1, U = 2, A = 3, R = 4, E = 5, B = 6, G = 7, S = 8;
const int FIRST[10] = int[](0, 3, 11, 16, 19, 26, 30, 40, 49, 60);
const vec4 STROKES[60] = vec4[](
	vec4(-1, 1, 0, 0), vec4(1, 1, 0, 0), vec4(0, 0, 0, -1),
	vec4(-0.5, 1, 0.5, 1), vec4(0.5, 1, 1, 0.6), vec4(1, 0.6, 1, -0.6), vec4(1, -0.6, 0.5, -1), vec4(0.5, -1, -0.5, -1),
	vec4(-0.5, -1, -1, -0.6), vec4(-1, -0.6, -1, 0.6), vec4(-1, 0.6, -0.5, 1),
	vec4(-1, 1, -1, -0.6), vec4(-1, -0.6, -0.5, -1), vec4(-0.5, -1, 0.5, -1), vec4(0.5, -1, 1, -0.6), vec4(1, -0.6, 1, 1),
	vec4(-1, -1, 0, 1), vec4(0, 1, 1, -1), vec4(-0.6, -0.35, 0.6, -0.35),
	vec4(-1, -1, -1, 1), vec4(-1, 1, 0.5, 1), vec4(0.5, 1, 1, 0.7), vec4(1, 0.7, 1, 0.25), vec4(1, 0.25, 0.5, -0.05),
	vec4(0.5, -0.05, -1, -0.05), vec4(0, -0.05, 1, -1),
	vec4(-1, -1, -1, 1), vec4(-1, 1, 1, 1), vec4(-1, 0, 0.7, 0), vec4(-1, -1, 1, -1),
	vec4(-1, -1, -1, 1), vec4(-1, 1, 0.45, 1), vec4(0.45, 1, 0.9, 0.7), vec4(0.9, 0.7, 0.9, 0.35), vec4(0.9, 0.35, 0.45, 0.03),
	vec4(0.45, 0.03, -1, 0.03), vec4(0.45, 0.03, 1, -0.3), vec4(1, -0.3, 1, -0.7), vec4(1, -0.7, 0.5, -1), vec4(0.5, -1, -1, -1),
	vec4(1, 0.65, 0.5, 1), vec4(0.5, 1, -0.5, 1), vec4(-0.5, 1, -1, 0.6), vec4(-1, 0.6, -1, -0.6), vec4(-1, -0.6, -0.5, -1),
	vec4(-0.5, -1, 0.5, -1), vec4(0.5, -1, 1, -0.6), vec4(1, -0.6, 1, -0.1), vec4(1, -0.1, 0.2, -0.1),
	vec4(1, 0.7, 0.5, 1), vec4(0.5, 1, -0.5, 1), vec4(-0.5, 1, -1, 0.7), vec4(-1, 0.7, -1, 0.35), vec4(-1, 0.35, -0.5, 0.05),
	vec4(-0.5, 0.05, 0.5, -0.05), vec4(0.5, -0.05, 1, -0.35), vec4(1, -0.35, 1, -0.7), vec4(1, -0.7, 0.5, -1),
	vec4(0.5, -1, -0.5, -1), vec4(-0.5, -1, -1, -0.7));

const int WORDS[3][4] = int[][](int[](Y, O, U, -1), int[](A, R, E, -1), int[](B, U, G, S));

float letter(vec2 p, int which) {
	vec2 box = vec2(8.5, 11.5);
	float away = 1e9;
	for (int i = FIRST[which]; i < FIRST[which + 1]; i++) {
		vec2 a = STROKES[i].xy * box, along = STROKES[i].zw * box - a;
		away = min(away, length(p - a - along * clamp(dot(p - a, along) / dot(along, along), 0.0, 1.0)));
	}
	return smoothstep(2.9, 1.9, away);
}

void main() {
	vec3 p = sphereDirection(vUV.st);
	int round_ = int(uRounds);
	float seconds = fract(uRounds) * ROUND;
	if ((round_ & 1) == 1)
		p.xz = -p.xz;

	// Which word is it, and for how long has it been there?
	const vec2 TIMES[3] = vec2[](vec2(1.0, 2.6), vec2(3.1, 4.7), vec2(5.2, 11.0));
	int word = -1;
	for (int i = 0; i < 3; i++)
		if (seconds >= TIMES[i].x && seconds < TIMES[i].y)
			word = i;
	float light = 0.0;
	if (word >= 0) {
		int panels = word == 2 ? 4 : 3;
		int near = 0;
		float best = -2.0;
		for (int i = 0; i < panels; i++) {
			float d = dot(p, word == 2 ? ACROSS[i] : FRONT[i]);
			if (d > best) {
				best = d;
				near = i;
			}
		}
		vec3 middle = normalize(word == 2 ? ACROSS[near] : FRONT[near]);
		vec3 up = normalize(vec3(0.0, 0.0, 1.0) - middle * middle.z);
		if (word < 2)
			up = normalize(up + normalize(vec3(0.0, 1.0, 0.0) - middle * middle.y));
		vec3 right = cross(middle, up);
		vec2 at = vec2(dot(p, right), dot(p, up));
		at *= degrees(geodesic(p, middle)) / max(length(at), 0.0001) / uSize;

		// Some of the panels are pentagons, which are smaller.
		if (word == 2 ? near % 3 == 0 : near == 1)
			at /= 0.9;

		// The signal tears as it breaks through, and once more while BUGS is up.
		float since = seconds - TIMES[word].x;
		bool torn = since < 0.22 || (word == 2 && since > 3.0 && since < 3.2);
		if (torn) {
			uint n = uint(floor(seconds * 16.0)) * 977u + uint(floor(at.y / 5.0) + 64.0) * 31u + uint(round_) * 7u;
			at.x += (random(n) - 0.5) * 16.0;
		}
		light = letter(at, WORDS[word][near]);
	}
	fragColor = TDOutputSwizzle(vec4(uColor.rgb * light * uBrightness, 1.0));
}
