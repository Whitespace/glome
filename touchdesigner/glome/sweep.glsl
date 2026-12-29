// A band of light crosses the dome along X (red), then Y (green), then Z (blue).
// uCycle runs from 0 to 3, one step per axis.

void main() {
	const uint id = TDIndex();
	if (id >= TDNumElements())
		return;

	int axis = min(int(uCycle), 2);
	float progress = uCycle - float(axis);

	// X and Y run from edge to edge; Z runs from the ground to the top.
	float at = axis == 2 ? 15.0 + progress * 105.0 : -120.0 + progress * 240.0;

	float level = max(0.0, 1.0 - abs(TDIn_P()[axis] - at) / 10.0);
	vec3 color = vec3(0.0);
	color[axis] = level * TDIn_on();
	Color[id] = vec4(color, 1.0);
}
