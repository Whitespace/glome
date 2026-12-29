// Draws the square's life. square_life.py decides everything that happens and when; this only knows how things look.
//
// The dome is treated as a flat picture with its top in the middle, measured in degrees. The ground runs across the
// front, so the picture is upright for anyone lying down with their feet to the front.

uniform vec4 uStage[16]; // the rows of Stage in square_life.py
uniform float uSeconds;  // for the rain, which goes on by itself
uniform float uSize;
uniform float uTurn;     // turns the picture, in radians
uniform float uBrightness;

#include "../../sphere_glsl"
#include "../../random_glsl"

out vec4 fragColor;

const float GROUND = -8.5; // where the ground is, in degrees above the top of the dome
const float LINE = 3.6;     // how thick the ground is drawn
const float SOFT = 1.0;     // how soft edges are. LEDs are about 1.6 degrees apart.

float inside(float edge) {
	return smoothstep(SOFT, -SOFT, edge);
}

float box(vec2 p, vec2 size) {
	vec2 d = abs(p) - size;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

void drawSquare(inout vec3 color, vec2 p, int i) {
	vec4 place = uStage[3 * i];
	vec4 face = uStage[3 * i + 1];
	vec4 paint = uStage[3 * i + 2];
	float bright = max(paint.r, max(paint.g, paint.b));
	if (place.z < 0.5 || bright < 0.002)
		return;

	vec2 q = p - vec2(place.x, place.y + place.w / 2.0);
	q.x -= face.x * (q.y / place.w + 0.5);
	float edge = box(q, place.zw / 2.0 - 1.0) - 1.0;

	// Two big eyes: where they look, how far they're open, and how the lids slant.
	float size = place.z / 16.0;
	vec2 looking = vec2(face.y * 1.8, face.z * 1.6) * size;
	float eyes = 0.0;
	for (float side = -1.0; side <= 1.0; side += 2.0) {
		vec2 e = q - looking - vec2(side * 3.9 * size, 1.0 * size);
		float tall = max(4.3 * size * face.w, 1.1); // closed eyes are still a line
		float lid = max(tall + min(paint.w * side * e.x * 1.1, 0.0) - abs(paint.w) * 1.2 * size, 1.1 - tall);
		eyes = max(eyes, smoothstep(0.8, -0.8, abs(e.x) - 2.3 * size) * smoothstep(0.8, -0.8, e.y - lid) * smoothstep(0.8, -0.8, -e.y - tall));
	}
	eyes *= inside(edge + 1.7);

	// Dark all around, so two squares side by side stay two squares.
	color *= 1.0 - smoothstep(2.2, 0.6, edge) * smoothstep(0.0, 0.3, bright);
	color += paint.rgb * inside(edge) * (1.0 - eyes);
}

/** A heart as wide as `size`, or half of one, with a jagged edge where it broke. */
float heart(vec2 p, float size, float side) {
	if (side != 0.0 && side * (p.x + size * 0.09 * (abs(fract(p.y / size * 2.2) * 4.0 - 2.0) - 1.0)) < 0.0)
		return 0.0;
	float scale = size / 1.2;
	p /= scale;
	p = vec2(abs(p.x), p.y + 0.55);
	float edge;
	if (p.x + p.y > 1.0)
		edge = length(p - vec2(0.25, 0.75)) - sqrt(2.0) / 4.0;
	else {
		vec2 a = p - vec2(0.0, 1.0), b = p - 0.5 * max(p.x + p.y, 0.0);
		edge = sqrt(min(dot(a, a), dot(b, b))) * sign(p.x - p.y);
	}
	return inside(edge * scale);
}

void main() {
	vec3 direction = sphereDirection(vUV.st);
	float across = max(length(direction.xz), 0.0001);
	vec2 p = degrees(atan(across, direction.y)) * direction.xz / across;
	p = mat2(cos(uTurn), sin(uTurn), -sin(uTurn), cos(uTurn)) * p / uSize - vec2(0.0, GROUND);

	vec4 lights = uStage[12], ground = uStage[13], effects = uStage[14], orb = uStage[15];
	vec3 color = vec3(0.0);

	// The sun is a disc and the moon is a crescent.
	if (orb.z > 0.0) {
		float disc = inside(length(p - orb.xy) - 8.0);
		float bite = inside(length(p - orb.xy - vec2(5.0, 2.5)) - 7.0);
		color += orb.z * (orb.w > 0.5 ? disc * vec3(1.0, 0.75, 0.12) : disc * (1.0 - bite) * vec3(0.45, 0.6, 1.0));
	}

	color += ground.rgb * inside(abs(p.y + LINE / 2.0) - LINE / 2.0);

	// Rain, down to the ground.
	float rain = lights.w;
	if (rain > 0.0 && p.y > 0.0)
		for (int layer = 0; layer < 2; layer++) {
			float column = floor(p.x / 4.0) + 200.0 + 500.0 * float(layer);
			uint seed = uint(column) * 64u;
			float fallen = p.y + mix(65.0, 95.0, random(seed)) * uSeconds + 97.0 * random(seed + 1u);
			float drop = fract(fallen / 52.0) * 52.0;
			float falls = step(random(uint(column) * 4096u + uint(mod(floor(fallen / 52.0), 4096.0)) + 7u), rain * 0.6);
			color += falls * min(rain * 2.0, 1.0) * smoothstep(12.0, 0.0, drop) * smoothstep(0.0, 1.0, drop) * vec3(0.05, 0.16, 0.45);
		}

	// A ring of light that goes out over the whole dome.
	if (ground.w > 0.0 && ground.w < 2.5) {
		float left = 1.0 - ground.w / 2.5;
		color += vec3(1.0, 0.12, 0.10) * left * left * smoothstep(8.0, 0.0, abs(length(p - effects.xy) - 65.0 * ground.w));
	}

	for (int i = 0; i < 3; i++)
		drawSquare(color, p, i);

	for (int i = 0; i < 3; i++) {
		vec4 h = uStage[9 + i];
		if (h.z > 0.5 && lights[i] > 0.0)
			color = mix(color, vec3(1.0, 0.0, 0.03) * lights[i], heart(p - h.xy, h.z, h.w));
	}

	fragColor = TDOutputSwizzle(vec4(color * effects.z * uBrightness, 1.0));
}
