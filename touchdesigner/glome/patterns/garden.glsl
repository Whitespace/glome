// The Garden: what goes on under the ground, where no one else sees it. You are down there, among the roots.
//
// It starts with one seed in the dark. It wakes and sends out roots, and more seeds wake, each with its own color. Where
// two roots find each other there's a flash, and from then on they send each other light. Then one plant falls ill. Its
// light goes out, and the dark spreads along its roots. All the others send what they have, until it comes back and its
// gold runs through the whole garden. In the end all the light is gathered in that one plant, which becomes the seed of
// the next garden.
//
// Every panel has one plant, and roots run between panels that touch. Nothing is lit but the plants and the roots.

uniform float uStory; // seconds into the story. Each garden takes LENGTH, and it loops after ten of them.
uniform float uWidth; // width of a root where it leaves the plant, in radians
uniform float uBrightness;

#include "../../sphere_glsl"
#include "../../random_glsl"
#include "../../noise_glsl"

out vec4 fragColor;

// When things happen, in seconds
const float LENGTH = 166.0;
const float SEED = 3.0, WAKE = 20.0;
const float ILL = 86.0, HELP = 102.0, HELP_EVERY = 3.2, WELL = 119.0;
const float THANKS = 121.0, THANKS_EVERY = 3.2;
const float GATHER = 140.0, GATHERED = 153.0, SLEEP = 159.0;
const int HELPS = 5, THANKSES = 5;

const float SEED_SIZE = 0.075, PLANT_SIZE = 0.09; // radius, in radians
const float WAVE_SPEED = 0.75;                     // radians a second
const float FARTHEST = 2.3;                        // no plant is farther than this from another
const float MEET = 0.7; // how far along they meet, so that it happens inside a panel and not on the pipes

const int PLANTS = 10, ROOTS = 19;

// The middles of the panels
const vec3 PANELS[PLANTS] = vec3[](
	vec3(0.582, 0.577, -0.573), vec3(0.357, 0.934, 0.003), vec3(0.573, 0.577, 0.582), vec3(-0.582, 0.577, 0.573),
	vec3(-0.357, 0.934, -0.003), vec3(-0.573, 0.577, -0.582), vec3(-0.851, 0.526, -0.007), vec3(0.004, 0.851, -0.526),
	vec3(0.851, 0.526, 0.007), vec3(-0.004, 0.851, 0.526));

const vec3 GREEN = vec3(0.0, 1.0, 0.08), BLUE = vec3(0.0, 0.12, 1.0), PURPLE = vec3(0.6, 0.0, 1.0);
const vec3 RED = vec3(1.0, 0.02, 0.0), PINK = vec3(1.0, 0.0, 0.45), YELLOW = vec3(1.0, 0.75, 0.0);
const vec3 SKY = vec3(0.0, 0.75, 1.0), AMBER = vec3(1.0, 0.5, 0.0), GOLD = vec3(1.0, 0.68, 0.0);

// Plants that touch never share a color.
const vec3 COLORS[PLANTS] = vec3[](PURPLE, GREEN, SKY, GREEN, BLUE, RED, YELLOW, PINK, RED, PURPLE);

// The pairs of panels that touch
const ivec2 PAIRS[ROOTS] = ivec2[](
	ivec2(0, 1), ivec2(1, 2), ivec2(3, 4), ivec2(4, 5), ivec2(1, 4), ivec2(0, 7), ivec2(0, 8), ivec2(1, 7), ivec2(1, 8),
	ivec2(1, 9), ivec2(2, 8), ivec2(2, 9), ivec2(3, 6), ivec2(3, 9), ivec2(4, 6), ivec2(4, 7), ivec2(4, 9), ivec2(5, 6),
	ivec2(5, 7));

// Where each garden starts. The next one is always far away: that's the plant that falls ill.
const int FIRST[PLANTS] = int[](4, 0, 9, 5, 1, 6, 2, 7, 3, 8);

float ramp(float from, float to, float x) {
	return smoothstep(0.0, 1.0, (x - from) / (to - from));
}

/** Jumps to 1 and fades out. */
float flash(float since, float seconds) {
	return since < 0.0 ? 0.0 : smoothstep(0.0, 0.15, since) * exp(-since / seconds);
}

/** A heartbeat: two soft thumps and a rest. */
float heartbeat(float beats) {
	float x = fract(beats);
	return exp(-pow((x - 0.15) / 0.07, 2.0)) + 0.6 * exp(-pow((x - 0.38) / 0.08, 2.0));
}

/** How far along the way from a to b this is, and how far to the side, both in radians. */
vec2 along(vec3 p, vec3 a, vec3 b) {
	vec3 pole = normalize(cross(a, b));
	return vec2(atan(dot(p, cross(pole, a)), dot(p, a)), asin(clamp(dot(p, pole), -1.0, 1.0)));
}

/** A root that has grown to a length, thinner towards its tip. 1 in the middle and 0 outside. */
float root(vec2 at, float grown, float width, float swell) {
	if (grown <= 0.0)
		return 0.0;
	float on = clamp(at.x, 0.0, grown);
	float half_ = 0.5 * width * mix(1.0, 0.65, on / 0.7) * swell;
	return smoothstep(1.0, 0.45, length(vec2(at.x - on, at.y)) / max(half_, 0.0001));
}

/** A drop of light on its way along a root, with a tail behind it. */
float drop(float behind) {
	return behind < 0.0 ? exp(-pow(behind / 0.035, 2.0)) : exp(-behind / 0.09);
}

/** Lays moving light over a color. Mixing two vivid colors evenly looks grey, so it goes from one to the other quickly. */
vec3 over(vec3 color, vec3 paint, float light) {
	return mix(color, paint * max(light, 0.45), smoothstep(0.2, 0.35, light));
}

void main() {
	int garden = int(floor(uStory / LENGTH));
	float t = uStory - float(garden) * LENGTH;
	int first = FIRST[((garden % PLANTS) + PLANTS) % PLANTS], weak = FIRST[(((garden + 1) % PLANTS) + PLANTS) % PLANTS];
	uint luck = uint(garden) * 1009u;

	// Roots don't grow straight, so everything is drawn on a crooked sphere.
	vec3 p = sphereDirection(vUV.st), n = p * 3.2 + 50.0 + 7.0 * float(garden);
	p = normalize(p + 0.075 * vec3(noise(n), noise(n + 31.0), noise(n + 67.0)));

	float wake[PLANTS], got[PLANTS];
	vec3 gift[PLANTS];
	for (int i = 0; i < PLANTS; i++) {
		float away = geodesic(normalize(PANELS[i]), normalize(PANELS[first]));
		wake[i] = i == first ? WAKE : WAKE + 14.0 * away + 4.0 * random(luck + uint(i));
		got[i] = 0.0;
		gift[i] = vec3(0.0);
	}

	// The waves that run over the whole garden only depend on how far away the plant that falls ill is.
	vec3 heart = normalize(PANELS[weak]);
	float away = geodesic(p, heart);
	float sent = 0.0, thanks = 0.0, helped = 0.0, arrived = 0.0;
	for (int k = 0; k < HELPS; k++) {
		float since = t - HELP - HELP_EVERY * float(k), at = FARTHEST - WAVE_SPEED * since;
		if (since > 0.0)
			sent = max(sent, drop((away - at) * 0.7) * step(0.0, at + 0.3));
		float landed = since - FARTHEST / WAVE_SPEED;
		helped += ramp(0.0, 1.5, landed) / float(HELPS);
		arrived = max(arrived, flash(landed, 0.7));
	}
	for (int k = 0; k < THANKSES; k++) {
		float since = t - THANKS - THANKS_EVERY * float(k);
		if (since > 0.0)
			thanks = max(thanks, drop((WAVE_SPEED * since - away) * 0.3));
	}

	// The dark spreads from the one that's ill, and gives way again with every bit of help.
	float dark = mix(-0.2, 0.85, ramp(ILL, ILL + 13.0, t)) - 1.05 * helped;
	float health = smoothstep(dark - 0.12, dark + 0.08, away);
	// In the end all the light goes back to where the next garden starts.
	float left = mix(FARTHEST + 0.2, -0.15, clamp((t - GATHER) / (GATHERED - GATHER), 0.0, 1.0));
	float alive = health * smoothstep(left + 0.05, left - 0.05, away);
	float gathering = t > GATHER ? exp(-pow((away - left) / 0.07, 2.0)) * step(0.02, left) : 0.0;

	vec3 color = vec3(0.0);
	for (int i = 0; i < ROOTS; i++) {
		// The plant that woke first does most of the looking.
		int a = PAIRS[i].x, b = PAIRS[i].y;
		if (wake[a] > wake[b]) {
			int other = a;
			a = b;
			b = other;
		}
		vec3 from = normalize(PANELS[a]), to = normalize(PANELS[b]);
		float span = geodesic(from, to);
		float leaves = wake[a] + 1.0 + 4.0 * random(luck + uint(i) * 13u + 100u), answers = wake[b] + 1.0;
		float meets = max(leaves + 11.0, answers + 5.0);
		float reach = span * MEET * clamp((t - leaves) / (meets - leaves), 0.0, 1.0);
		float answer = span * (1.0 - MEET) * clamp((t - answers) / (meets - answers), 0.0, 1.0);

		vec2 at = along(p, from, to);
		float together = t - meets;

		// Once they've met they send each other light, one after the other, in the color of the one it comes from.
		float passing = 0.0;
		vec3 passes = vec3(0.0);
		if (together > 0.0) {
			const float EVERY = 4.5, TRIP = 2.2;
			for (int k = 0; k < 2; k++) {
				float turn = floor(together / EVERY) - float(k), since = together - turn * EVERY;
				// The last ones leave as the illness starts.
				if (turn < 0.0 || meets + turn * EVERY > ILL + 3.0)
					continue;
				uint seed = luck + uint(i) * 977u + uint(turn) * 7907u;
				bool forward = turn < 2.0 ? turn == 0.0 : random(seed) < 0.5;
				if (turn >= 2.0 && random(seed + 1u) < 0.35)
					continue;
				float gone = span * since / TRIP;
				float light = drop(gone - (forward ? at.x : span - at.x));
				vec3 paint = COLORS[forward ? a : b];
				if (light > passing) {
					passing = light;
					passes = paint;
				}
				int receiver = forward ? b : a;
				float lands = flash(since - TRIP, 0.6);
				if (lands > got[receiver]) {
					got[receiver] = lands;
					gift[receiver] = paint;
				}
			}
		}

		float swell = 1.0 + 0.5 * max(passing, max(sent, max(thanks, gathering)));
		float mine = root(at, reach, uWidth, swell);
		float theirs = root(vec2(span - at.x, at.y), answer, uWidth, swell);
		float shape = max(mine, theirs);
		vec3 paint = COLORS[mine >= theirs ? a : b];

		// Growing tips are bright, so you can see where a root is going.
		float tip = together > 0.0 ? 0.0 : mine >= theirs
			? drop(reach - at.x) * step(0.001, reach) : drop(answer - (span - at.x)) * step(0.001, answer);
		float rest = 0.42 + 0.08 * sin(t * 1.1 + float(i) * 2.4);
		vec3 lit = paint * mix(rest, 1.0, max(tip, sent)) * alive;
		lit = over(lit, passes, passing * alive);
		// Help has to get through the dark part too.
		lit = mix(lit, paint, sent * (1.0 - health));
		lit = over(lit, GOLD, max(thanks * alive, gathering));
		color = max(color, lit * shape);

		// They found each other.
		float found = flash(together, 0.9);
		if (found > 0.01) {
			float off = geodesic(p, travel(from, to, span * MEET));
			float size = 0.05 + 0.07 * smoothstep(0.0, 0.5, together);
			color = max(color, mix(COLORS[a], vec3(1.0), 0.75) * found * smoothstep(size, size * 0.6, off));
		}
	}

	for (int i = 0; i < PLANTS; i++) {
		vec3 middle = normalize(PANELS[i]);
		float off = geodesic(p, middle), since = t - wake[i];

		// Short roots that don't lead anywhere, on the side where there are no neighbours. The top two have none.
		if (off < 0.5 && since > 0.0 && i != 1 && i != 4) {
			vec3 out_ = vec3(0.0);
			for (int j = 0; j < ROOTS; j++)
				if (PAIRS[j].x == i || PAIRS[j].y == i)
					out_ -= normalize(PANELS[PAIRS[j].x == i ? PAIRS[j].y : PAIRS[j].x]) - middle;
			out_ = normalize(out_ - middle * dot(out_, middle));
			vec3 side = cross(middle, out_);
			for (int k = -1; k <= 1; k++) {
				float turn = 0.75 * float(k), starts = 2.0 + 3.0 * random(luck + uint(i * 3 + k + 200));
				float grown = mix(0.24, 0.34, random(luck + uint(i * 3 + k + 300))) * ramp(starts, starts + 14.0, since);
				vec2 at = along(p, middle, cos(turn) * out_ + sin(turn) * side);
				vec3 lit = COLORS[i] * mix(0.42, 1.0, sent) * alive;
				lit = over(lit, GOLD, max(thanks * alive, gathering));
				color = max(color, lit * root(at, grown, uWidth * 0.85, 1.0));
			}
		}

		float awake = ramp(0.0, 3.0, since), size = mix(SEED_SIZE, PLANT_SIZE, awake), light;
		vec3 paint = mix(AMBER, COLORS[i], awake);
		if (i == first) {
			// Alone in the dark, its heart beats faster and faster.
			float age = max(t - SEED, 0.0), beat = heartbeat(age * 0.22 + age * age * 0.014) * (1.0 - awake);
			light = ramp(0.0, 4.0, age) * mix(0.35 + 0.65 * beat, 0.6, awake);
			size *= 1.0 + 0.2 * beat;
		} else {
			light = mix(0.4 * ramp(-5.0, -1.0, since), 0.6, awake);
		}
		float burst = flash(since, 0.8);
		light = mix(light, 1.0, burst);
		size *= 1.0 + 0.5 * burst;

		paint = mix(paint, gift[i], smoothstep(0.2, 0.35, got[i]));
		light = mix(light, 1.0, max(got[i], sent));
		size *= 1.0 + 0.3 * got[i];

		if (i == weak && t > ILL) {
			float ill = ramp(ILL, ILL + 9.0, t) * (1.0 - helped);
			light = mix(light, 0.12 + 0.12 * heartbeat(t * 0.3), ill);
			size *= mix(1.0, 0.7, ill) * (1.0 + 0.35 * arrived);
			light = max(light, max(arrived, sent));
			float well = ramp(WELL, WELL + 2.0, t);
			paint = mix(paint, GOLD, well);
			light = max(light, well * 0.8);
			size *= 1.0 + 0.35 * well * (1.0 - ramp(GATHER - 3.0, GATHER, t));

			// It takes in all the light, and then it's a seed.
			float full = ramp(GATHER, GATHERED, t), seed = ramp(GATHERED, GATHERED + 2.5, t);
			size = mix(size * (1.0 + 0.6 * full), SEED_SIZE, seed);
			light = mix(mix(light, 1.0, full), 0.35 + 0.65 * heartbeat((t - GATHERED) * 0.35), seed);
			paint = mix(paint, AMBER, seed);
			light *= 1.0 - ramp(SLEEP, SLEEP + 3.5, t);
		} else {
			light *= alive;
			paint = mix(paint, GOLD, smoothstep(0.2, 0.35, max(thanks, gathering)));
			light = max(light, max(thanks * alive, gathering));
		}
		color = mix(color, paint * light, smoothstep(size, size * 0.65, off));
	}
	fragColor = TDOutputSwizzle(vec4(color * uBrightness, 1.0));
}
