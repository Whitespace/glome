/** A repeatable random number from 0 to 1 (PCG). */
float random(uint seed) {
	seed = seed * 747796405u + 2891336453u;
	seed = ((seed >> ((seed >> 28u) + 4u)) ^ seed) * 277803737u;
	return float((seed >> 22u) ^ seed) / 4294967295.0;
}
