// Draws the creatures. creatures.py decides everything that happens and when; this only knows how they look.
//
// Every body and drop is a distance along the surface of the dome, and they're all added up into one liquid, so
// whatever comes close flows together, colors included. Sizes and distances are in degrees.

const int BEINGS = 4, RINGS = 8, DROPS = 24;
const int FIRST_RING = 7 * BEINGS, FIRST_DROP = FIRST_RING + 2 * RINGS, LAST = FIRST_DROP + 2 * DROPS;

uniform vec4 uStage[93]; // the rows of Stage in creatures.py
uniform float uSeconds;  // only for how edges wobble
uniform float uBrightness;

#include "../../sphere_glsl"

out vec4 fragColor;

const float SOFT = 1.0; // how soft edges are. LEDs are about 1.6 degrees apart.

/** Distance to the edge of a body, below 0 inside. `depth` is 0 in the middle and 1 at the edge. */
float body(vec3 p, int i, out float depth) {
	vec4 head = uStage[i], tail = uStage[i + 1], look = uStage[i + 4];
	float hole = uStage[i + 2].w, pinch = uStage[i + 6].x;

	// The nearest point on the line from head to tail.
	float along = 0.0, len = geodesic(head.xyz, tail.xyz);
	vec3 nearest = head.xyz;
	if (len > 0.001) {
		vec3 heading = normalize(tail.xyz - head.xyz * dot(head.xyz, tail.xyz));
		along = clamp(atan(dot(p, heading), dot(p, head.xyz)), 0.0, len);
		if (dot(p, head.xyz) < 0.0 && dot(p, tail.xyz) < dot(p, head.xyz))
			along = 0.0;
		nearest = head.xyz * cos(along) + heading * sin(along);
		along /= len;
	}
	float away = degrees(geodesic(p, nearest));
	float radius = mix(head.w, tail.w, along) * (1.0 - pinch * 4.0 * along * (1.0 - along));

	// Liquid never holds still.
	vec3 q = p * 9.0;
	float phase = float(i);
	radius *= 1.0 + look.w * (sin(q.x + 1.3 * uSeconds + phase) + sin(q.y * 1.3 - 1.7 * uSeconds) + sin(q.z - 1.1 * uSeconds + 2.0 * phase));

	if (look.z > 0.0) {
		vec3 side = normalize(cross(head.xyz, vec3(0.0, 0.0, 1.0)));
		float angle = atan(dot(p, cross(head.xyz, side)), dot(p, side)) / (2.0 * SPHERE_PI);
		radius += look.z * (abs(fract(angle * 8.0 + 0.9 * uSeconds) * 2.0 - 1.0) * 1.6 - 0.6);
	}

	depth = clamp((away - hole) / max(radius - hole, 0.1), 0.0, 1.0);
	return max(away - radius, hole - away);
}

void main() {
	vec3 p = sphereDirection(vUV.st);
	float cling = max(uStage[LAST].x, 0.2);
	vec3 color = vec3(0.0);

	// Calls cross the dome underneath everyone.
	for (int i = FIRST_RING; i < FIRST_DROP; i += 2) {
		vec4 ring = uStage[i], paint = uStage[i + 1];
		if (ring.w > 0.0)
			color += paint.rgb * smoothstep(paint.w, 0.0, abs(degrees(geodesic(p, ring.xyz)) - ring.w));
	}

	float liquid = 0.0;
	vec3 paint = vec3(0.0);
	for (int n = 0; n < BEINGS; n++) {
		int i = 7 * n;
		if (uStage[i].w < 0.2)
			continue;
		float depth;
		float weight = exp(min(-body(p, i, depth) / cling, 30.0));
		vec4 feeling = uStage[i + 3], look = uStage[i + 4];
		float wave = 0.5 + 0.5 * cos(2.0 * SPHERE_PI * (depth * look.y - look.x));
		float rim = 1.0 - min(3.4 / max(uStage[i].w - uStage[i + 2].w, 0.1), 0.6); // as wide on a small one as on a big one
		liquid += weight;
		paint += weight * mix(uStage[i + 2].rgb, feeling.rgb, feeling.w * smoothstep(0.15, 0.85, wave) * (1.0 - uStage[i + 6].z * smoothstep(rim - 0.1, rim + 0.1, depth)));
	}
	for (int i = FIRST_DROP; i < LAST; i += 2) {
		if (uStage[i].w <= 0.0)
			continue;
		float weight = exp(min((uStage[i].w - degrees(geodesic(p, uStage[i].xyz))) / cling, 30.0));
		liquid += weight;
		paint += weight * uStage[i + 1].rgb;
	}
	if (liquid > 0.0) {
		float edge = -cling * log(liquid);
		color *= smoothstep(0.0, 3.0, edge);
		color += paint / liquid * smoothstep(SOFT, -SOFT, edge);
	}

	// Eyes float over everything, with dark around them so they stay apart from the body.
	for (int n = 0; n < BEINGS; n++) {
		vec4 eye = uStage[7 * n + 5];
		if (eye.w < 0.3 || uStage[7 * n].w < 0.2)
			continue;
		float edge = degrees(geodesic(p, eye.xyz)) - eye.w;
		color *= smoothstep(0.4, 2.6, edge);
		color += (vec3(0.75, 0.7, 0.62) + 0.3 * uStage[7 * n + 2].rgb) * uStage[7 * n + 6].y * smoothstep(SOFT, -SOFT, edge);
	}

	fragColor = TDOutputSwizzle(vec4(color * uStage[LAST].y * uBrightness, 1.0));
}
