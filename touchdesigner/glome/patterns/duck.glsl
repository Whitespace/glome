// A giant mallard drake, spinning overhead as if it stood on a turntable.
//
// It is a solid 3D shape, seen from straight below without perspective, so it keeps its proportions as it turns. Distances
// from the top of the dome are true, so it is stretched a little sideways near the bottom and nowhere else.
//
// The dome has no right way up. So the turntable itself slowly rolls around, and everyone gets to see the duck upright.
//
// Duck space: +X is where it looks, +Y is up, and it is about 3 long. The proportions are a real mallard's, but what would
// be too thin for the LEDs is thicker: the legs, the white ring and the eyes. A drake's rump and
// the curl in its tail are black, which on LEDs is a hole, so the rump is silver here and the curl is left out.

uniform float uSpin; // turns of the duck
uniform float uRoll; // turns of the turntable
uniform float uSize; // from bill to tail, in radians
uniform float uBrightness;

#include "../../sphere_glsl"

out vec4 fragColor;

const float LONG = 3.0;
const float TILT = radians(16.0); // how much you look down on its back

const vec3 GREEN = vec3(0.0, 0.85, 0.12), BILL = vec3(1.0, 0.72, 0.0), WHITE = vec3(1.0, 0.95, 0.9);
const vec3 CHESTNUT = vec3(0.75, 0.2, 0.0), SILVER = vec3(0.62, 0.64, 0.7), WING = vec3(0.62, 0.36, 0.14);
const vec3 BLUE = vec3(0.0, 0.12, 1.0), ORANGE = vec3(1.0, 0.35, 0.0), BLACK = vec3(0.0);

mat2 turn(float angle) {
	float c = cos(angle), s = sin(angle);
	return mat2(c, s, -s, c);
}

float ellipsoid(vec3 p, vec3 r) {
	float a = length(p / r), b = length(p / (r * r));
	return a < 0.0001 ? -min(r.x, min(r.y, r.z)) : a * (a - 1.0) / b;
}

/** A rod from a to b that goes from one thickness to another. */
float rod(vec3 p, vec3 a, vec3 b, float from, float to) {
	float h = clamp(dot(p - a, b - a) / dot(b - a, b - a), 0.0, 1.0);
	return length(p - mix(a, b, h)) - mix(from, to, h);
}

/** Two shapes that flow into each other. */
float blend(float a, float b, float k) {
	float h = max(k - abs(a - b), 0.0) / k;
	return min(a, b) - h * h * k * 0.25;
}

const int BODY = 0, WINGS = 1, BEAK = 2, LEGS = 3, TAIL = 4;

/** Distance to the duck, and which part of it is nearest. */
float duck(vec3 p, out int part) {
	vec3 q = vec3(p.xy, abs(p.z)); // left and right are the same

	float body = ellipsoid(p - vec3(-0.05, -0.02, 0.0), vec3(0.92, 0.47, 0.5));
	body = blend(body, ellipsoid(p - vec3(0.5, 0.0, 0.0), vec3(0.44, 0.45, 0.42)), 0.2);
	body = blend(body, rod(p, vec3(-0.6, 0.08, 0.0), vec3(-1.08, 0.2, 0.0), 0.3, 0.12), 0.25);
	body = blend(body, rod(p, vec3(0.62, 0.2, 0.0), vec3(0.8, 0.72, 0.0), 0.29, 0.19), 0.2);
	// A round crown and full cheeks, with the forehead sloping down to the bill.
	float head = ellipsoid(p - vec3(0.85, 0.95, 0.0), vec3(0.28, 0.27, 0.23));
	head = blend(head, ellipsoid(p - vec3(1.0, 0.89, 0.0), vec3(0.23, 0.17, 0.17)), 0.12);
	float d = blend(body, head, 0.12);
	part = BODY;

	// Folded wings lie along the sides and end in a point over the tail.
	vec3 w = q - vec3(-0.25, 0.14, 0.4);
	w.xy = turn(-0.1) * w.xy;
	w.xz = turn(-0.2) * w.xz;
	float wings = ellipsoid(w, vec3(0.74, 0.3 * (1.0 + 0.35 * clamp(w.x, -0.8, 0.8)), 0.15)) * 0.8;
	if (wings < d) {
		d = wings;
		part = WINGS;
	}

	// The bill is flat, and broader at the tip.
	vec3 b = p - vec3(1.32, 0.84, 0.0);
	b.xy = turn(0.14) * b.xy;
	float beak = ellipsoid(b, vec3(0.3, 0.085, 0.13));
	beak = blend(beak, ellipsoid(b - vec3(0.14, -0.01, 0.0), vec3(0.17, 0.06, 0.16)), 0.06);
	if (beak < d) {
		d = beak;
		part = BEAK;
	}

	float tail = ellipsoid(p - vec3(-1.17, 0.24, 0.0), vec3(0.38, 0.1, 0.26));
	if (tail < d) {
		d = tail;
		part = TAIL;
	}

	// Short legs and webbed feet: three toes with skin between them.
	vec3 f = q - vec3(-0.02, -0.84, 0.23);
	float legs = rod(q, vec3(-0.08, -0.4, 0.22), vec3(-0.04, -0.84, 0.23), 0.1, 0.06);
	float wide = clamp((f.x + 0.08) * 0.62, 0.0, 0.25);
	float web = max(max(abs(f.y) - 0.04, abs(f.z) - wide), max(f.x - 0.34 - 0.05 * cos(f.z * 30.0), -f.x - 0.08)) * 0.7;
	legs = blend(legs, web, 0.05);
	if (legs < d) {
		d = legs;
		part = LEGS;
	}
	return d;
}

vec3 paint(vec3 p, int part) {
	float side = abs(p.z);
	if (part == BEAK)
		return BILL;
	if (part == LEGS)
		return ORANGE;
	if (part == TAIL)
		return WHITE;
	if (part == WINGS) {
		// The blue patch near the back of the wing, between two white bars.
		float along = p.x + 0.55 + 0.35 * (p.y - 0.14), high = p.y - 0.12;
		if (abs(along) < 0.24 && high < 0.13)
			return abs(along) < 0.14 ? BLUE : WHITE;
		return WING;
	}

	// The eye, high on the side of the head
	float eye = length(vec2(p.x - 0.95, p.y - 1.0));
	if (side > 0.1 && eye < 0.07)
		return BLACK;

	// The neck leans forward, and the ring goes around it squarely.
	float up = dot(p.xy - vec2(0.72, 0.5), normalize(vec2(0.18, 0.52)));
	if (p.x > 0.3 && up > 0.06)
		return GREEN;
	if (p.x > 0.3 && up > -0.05)
		return WHITE;
	if (p.x + 0.25 * p.y > 0.42)
		return CHESTNUT;
	if (p.x < -0.8 && p.y > 0.13)
		return WHITE;
	return p.y > 0.3 ? WING : SILVER;
}

void main() {
	vec3 direction = sphereDirection(vUV.st);
	float scale = LONG / max(uSize, 0.001), away = acos(clamp(direction.y, -1.0, 1.0)) * scale;
	vec3 color = vec3(0.0);
	if (away < 1.75) {
		// Looking up with the front of the dome at the top of your view, +X is on your left.
		vec2 flat_ = -direction.xz / max(length(direction.xz), 0.00001) * away;
		flat_ = turn(uRoll * 2.0 * SPHERE_PI) * flat_;

		// The view looks along -Z, and then the duck is turned under it.
		mat2 tilt = turn(TILT), spin = turn(uSpin * 2.0 * SPHERE_PI);
		vec3 from = vec3(flat_, 2.2), ray = vec3(0.0, 0.0, -1.0);
		from.yz = tilt * from.yz;
		ray.yz = tilt * ray.yz;
		from.y += 0.13; // the middle of the duck
		vec3 light = normalize(vec3(-0.45, 0.65, 0.75));
		vec3 eye = -ray;
		from.xz = spin * from.xz;
		ray.xz = spin * ray.xz;
		light.xz = spin * light.xz;
		eye.xz = spin * eye.xz;

		float t = 0.0;
		int part = BODY;
		bool hit = false;
		for (int i = 0; i < 70 && t < 4.6; i++) {
			float d = duck(from + ray * t, part);
			if (d < 0.004) {
				hit = true;
				break;
			}
			t += d * 0.9;
		}
		if (hit) {
			vec3 p = from + ray * t;
			color = paint(p, part);
			int unused;
			vec2 e = vec2(0.01, -0.01);
			vec3 normal = normalize(e.xyy * duck(p + e.xyy, unused) + e.yyx * duck(p + e.yyx, unused)
				+ e.yxy * duck(p + e.yxy, unused) + e.xxx * duck(p + e.xxx, unused));
			// Light from one side makes it round, and darker edges set the parts in front apart from those behind.
			float lit = 0.38 + 0.62 * clamp(dot(normal, light), 0.0, 1.0);
			color *= lit * mix(0.45, 1.0, smoothstep(0.05, 0.55, dot(normal, eye)));
		}
	}
	fragColor = TDOutputSwizzle(vec4(color * uBrightness, 1.0));
}
