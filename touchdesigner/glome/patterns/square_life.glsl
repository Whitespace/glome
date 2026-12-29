// Draws the square's life. square_life.py decides everything that happens and when; this only knows how things look.
//
// The dome is treated as a flat picture with its top in the middle, measured in degrees. The ground runs across the
// front, so the picture is upright for anyone lying down with their feet to the front.

uniform vec4 uStage[21]; // the rows of Stage in square_life.py
uniform float uSeconds;  // for rain and twinkling, which go on by themselves
uniform float uSize;
uniform float uTurn;     // turns the picture, in radians
uniform float uBrightness;

#include "../../sphere_glsl"
#include "../../random_glsl"

out vec4 fragColor;

const float GROUND = -12.0; // where the ground is, in degrees above the top of the dome
const float BACKDROP = 0.4; // keeps the world dimmer than the ones who live in it
const float SOFT = 1.1;     // how soft edges are. LEDs are about 1.6 degrees apart.

float inside(float edge) {
	return smoothstep(SOFT, -SOFT, edge);
}

float box(vec2 p, vec2 size) {
	vec2 d = abs(p) - size;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

uint cellSeed(vec2 cell, uint salt) {
	return uint(int(cell.x) + 4096) * 8192u + uint(int(cell.y) + 4096) * 16u + salt;
}

/** Puts one square over the picture. Its light also falls on the ground around it. */
void drawSquare(inout vec3 color, vec2 p, int i) {
	vec4 place = uStage[3 * i];
	vec4 face = uStage[3 * i + 1];
	vec4 paint = uStage[3 * i + 2];
	float bright = max(paint.r, max(paint.g, paint.b));
	if (place.z < 0.5 || bright < 0.002)
		return;

	vec2 q = p - vec2(place.x, place.y + place.w / 2.0);
	float glow = exp(-max(box(q, place.zw / 2.0), 0.0) / 3.5);
	color = color * (1.0 - 0.6 * glow * smoothstep(0.0, 0.25, bright)) + paint.rgb * glow * 0.02;

	q.x -= face.x * (q.y / place.w + 0.5);
	float body = inside(box(q, place.zw / 2.0 - 0.8) - 0.8);

	// Two eyes, and all the feeling is in them: where they look, how far they're open, and how the lids slant.
	float size = place.z / 12.0;
	vec2 looking = vec2(face.y * 1.5, face.z * 1.6) * size;
	float eyes = 0.0;
	for (float side = -1.0; side <= 1.0; side += 2.0) {
		vec2 e = q - looking - vec2(side * 2.75 * size, 1.1 * size);
		// Closed eyes are still a line.
		float tall = max(2.3 * size * face.w, 0.75);
		float lid = max(tall + min(paint.w * side * e.x * 0.9, 0.0) - abs(paint.w) * 0.7 * size, 0.75 - tall);
		float eye = smoothstep(0.8, -0.8, abs(e.x) - 1.25 * size) * smoothstep(0.8, -0.8, e.y - lid) * smoothstep(0.8, -0.8, -e.y - tall);
		eyes = max(eyes, eye);
	}
	eyes *= inside(box(q, place.zw / 2.0 - 1.3));
	// A lit square is opaque; one that is fading away lets the world through.
	color = mix(color, paint.rgb * (1.0 - 0.97 * eyes), body * smoothstep(0.0, 0.25, bright));
	color += paint.rgb * body * (1.0 - eyes) * (1.0 - smoothstep(0.0, 0.25, bright));
}

float heart(vec2 p, float size) {
	p /= size * 6.0;
	p.x = abs(p.x);
	p.y += 0.55;
	float edge = p.x + p.y > 1.0
		? length(p - vec2(0.25, 0.75)) - sqrt(2.0) / 4.0
		: sqrt(min(dot(p - vec2(0.0, 1.0), p - vec2(0.0, 1.0)), dot(p - 0.5 * max(p.x + p.y, 0.0), p - 0.5 * max(p.x + p.y, 0.0)))) * sign(p.x - p.y);
	return inside(edge * size * 6.0);
}

vec3 star(vec2 p, float light, vec3 color) {
	float away = length(p);
	float rays = exp(-abs(p.x) / 0.9) * exp(-abs(p.y) / 4.5) + exp(-abs(p.y) / 0.9) * exp(-abs(p.x) / 4.5);
	return light * (mix(color, vec3(1.0), 0.45) * smoothstep(2.6, 0.8, away) * 0.8 + color * rays * 0.35 + color * exp(-away / 5.0) * 0.08);
}

void main() {
	vec3 direction = sphereDirection(vUV.st);
	float across = max(length(direction.xz), 0.0001);
	vec2 p = degrees(atan(across, direction.y)) * vec2(direction.x, direction.z) / across;
	p = mat2(cos(uTurn), sin(uTurn), -sin(uTurn), cos(uTurn)) * p / uSize - vec2(0.0, GROUND);

	vec4 sky = uStage[12], horizon = uStage[13], ground = uStage[14], glow = uStage[15], at = uStage[16], above = uStage[17];
	float travelled = ground.w;

	// Sky, with big dim squares drifting past, further away and slower than the ground.
	vec3 color = mix(horizon.rgb, sky.rgb, smoothstep(0.0, 55.0, p.y));
	for (int layer = 0; layer < 2; layer++) {
		float wide = layer == 0 ? 21.0 : 34.0;
		vec2 q = p + vec2(travelled * (layer == 0 ? 0.45 : 0.22) + 1.2 * uSeconds, 0.0);
		vec2 cell = floor(q / wide);
		float chance = random(cellSeed(cell, uint(layer)));
		float edge = box(q - (cell + 0.5) * wide, vec2(wide * mix(0.18, 0.40, fract(chance * 7.0))));
		color *= 1.0 + (chance > 0.45 ? 0.55 : 0.0) * inside(edge);
	}

	color += glow.rgb * exp(-pow(length(p - at.xy) / max(glow.w, 1.0), 2.0) * 1.5);

	// The ground: a bright edge, and blocks below it that go by.
	if (p.y < SOFT) {
		vec2 q = vec2(p.x + travelled, -p.y);
		vec2 block = floor(q / 9.0);
		float seam = inside(box(q - (block + 0.5) * 9.0, vec2(3.6)));
		float deep = exp(-max(q.y, 0.0) / 32.0);
		vec3 earth = ground.rgb * (0.35 + 0.65 * seam * mix(0.5, 1.0, random(cellSeed(block, 9u)))) * deep;
		earth += (ground.rgb * 2.2 + 0.02) * smoothstep(1.6, 0.3, abs(p.y + 0.7));
		earth += glow.rgb * 0.35 * exp(-pow(length(p - at.xy) / max(glow.w, 1.0), 2.0) * 1.5);
		color = mix(color, earth, smoothstep(SOFT, -SOFT, p.y));
	}

	color *= BACKDROP;

	// Stars that don't mean anything.
	vec2 cell = floor(p / 6.5);
	uint seed = cellSeed(cell, 5u);
	vec2 spot = (cell + 0.25 + 0.5 * vec2(random(seed), random(seed + 1u))) * 6.5;
	float shine = smoothstep(1.7, 0.4, length(p - spot)) * step(random(seed + 2u), 0.55);
	color += step(0.0, p.y - 1.5) * sky.w * shine * vec3(0.16, 0.18, 0.26) * (0.65 + 0.35 * sin(uSeconds * mix(0.8, 2.5, random(seed + 3u)) + 6.0 * random(seed + 4u)));

	// Rain, on everything.
	for (int layer = 0; layer < 2; layer++) {
		float column = floor((p.x + 0.12 * p.y) / 3.2) + float(layer) * 500.0;
		float speed = mix(60.0, 95.0, random(cellSeed(vec2(column, 0.0), 20u)));
		float fallen = p.y + speed * uSeconds + 97.0 * random(cellSeed(vec2(column, 1.0), 21u));
		float drop = fract(fallen / 48.0) * 48.0;
		float lit = random(cellSeed(vec2(column, mod(floor(fallen / 48.0), 3000.0)), 22u)) < horizon.w * 0.8 ? 1.0 : 0.0;
		color += lit * min(horizon.w * 2.0, 1.0) * smoothstep(9.0, 0.0, drop) * smoothstep(0.0, 1.0, drop) * vec3(0.05, 0.09, 0.17);
	}

	for (int i = 0; i < 4; i++)
		drawSquare(color, p, i);

	if (at.z > 0.01) {
		vec2 q = p - above.xy;
		color = mix(color, vec3(1.0, 0.03, 0.12), heart(q, at.z));
	}

	// A ring of light and a handful of sparks, going out over the whole dome.
	if (at.w > 0.0 && at.w < 4.0) {
		vec2 q = p - above.xy + vec2(0.0, 12.0);
		float away = length(q);
		float left = 1.0 - at.w / 4.0;
		color += vec3(1.0, 0.35, 0.22) * left * left * smoothstep(9.0, 0.0, abs(away - 60.0 * at.w));
		for (uint i = 0u; i < 26u; i++) {
			float turn = 6.2832 * random(i * 3u + 700u);
			vec2 spark = vec2(cos(turn), sin(turn)) * mix(20.0, 95.0, random(i * 3u + 701u)) * (1.0 - exp(-1.4 * at.w));
			spark.y -= 5.0 * at.w * at.w;
			vec3 tint = mix(vec3(1.0, 0.42, 0.04), vec3(1.0, 0.04, 0.3), step(0.5, random(i * 3u + 702u)));
			color += tint * left * smoothstep(2.4, 0.6, length(q - spark));
		}
	}

	// Someone's light, leaving.
	vec4 way = uStage[18], leaving = uStage[19];
	if (leaving.w > 0.0 && leaving.w < 1.0)
		for (uint i = 0u; i < 22u; i++) {
			float start = 0.45 * random(i * 4u + 900u);
			float u = clamp((leaving.w - start) / 0.55, 0.0, 1.0);
			vec2 from = way.xy + 10.0 * (vec2(random(i * 4u + 901u), random(i * 4u + 902u)) - 0.5);
			vec2 mote = mix(from, way.zw, u * u * (3.0 - 2.0 * u));
			mote.x += 6.0 * sin(3.1416 * u) * sin(4.0 * u + 6.28 * random(i * 4u + 903u));
			color += mix(leaving.rgb, vec3(1.0), 0.2) * smoothstep(0.0, 0.1, u) * smoothstep(1.0, 0.93, u) * smoothstep(2.0, 0.5, length(p - mote)) * 0.9;
		}

	color += star(p - vec2(7.0, 42.0), above.z, vec3(1.0, 0.10, 0.36)) * 0.6;
	color += star(p - vec2(-7.0, 42.0), above.w, vec3(1.0, 0.42, 0.06)) * 0.6;

	fragColor = TDOutputSwizzle(vec4(color * uStage[20].x * uBrightness, 1.0));
}
