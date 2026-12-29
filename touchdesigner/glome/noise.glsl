// Smooth noise. Include random_glsl first.
//
// Repeats every 1024 in each direction, so a time or a scroll that loops at 1024 has no seam, as long as it's only
// multiplied by whole numbers.

float noiseCorner(ivec3 cell, vec3 from) {
	cell &= 1023;
	uint seed = uint(cell.x) + uint(cell.y) * 1024u + uint(cell.z) * 1048576u;
	float turn = random(seed) * 6.28318530718, up = random(seed + 0x9E3779B9u) * 2.0 - 1.0;
	return dot(vec3(sqrt(1.0 - up * up) * vec2(cos(turn), sin(turn)), up), from);
}

/** Drifts smoothly between about -1 and 1. Neighbouring bumps are about 1 apart. */
float noise(vec3 p) {
	ivec3 cell = ivec3(floor(p));
	vec3 f = fract(p), u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float sum = 0.0;
	for (int i = 0; i < 8; i++) {
		ivec3 corner = ivec3(i & 1, (i >> 1) & 1, i >> 2);
		vec3 w = mix(1.0 - u, u, vec3(corner));
		sum += w.x * w.y * w.z * noiseCorner(cell + corner, f - vec3(corner));
	}
	return sum * 1.6;
}

/** Noise with finer and finer noise on top. */
float layeredNoise(vec3 p, int layers) {
	float sum = 0.0, strength = 0.55;
	for (int i = 0; i < layers; i++) {
		sum += strength * noise(p);
		p = p * 2.0 + vec3(17.0, 41.0, 0.0);
		strength *= 0.5;
	}
	return sum;
}
