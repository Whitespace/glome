// Gives each LED the average color of the patch of sphere around it.
//
// The LEDs are far apart, so reading one pixel each would make fine detail flicker and edges jump from LED
// to LED. Instead each LED takes many samples from a disc, weighted towards the middle.

#include "../sphere_glsl"

const int SAMPLES = 48;
const float GOLDEN_ANGLE = 2.39996323;

void main() {
	const uint id = TDIndex();
	if (id >= TDNumElements())
		return;

	vec3 direction = TDIn_direction();
	float radius = max(uRadius, 0.001) * TDIn_spacing();

	vec3 side = normalize(cross(direction, abs(direction.y) < 0.9 ? vec3(0, 1, 0) : vec3(1, 0, 0)));
	vec3 other = cross(direction, side);

	vec3 total = vec3(0.0);
	float weights = 0.0;
	for (int i = 0; i < SAMPLES; i++) {
		// A sunflower spiral covers the disc evenly.
		float r = sqrt((float(i) + 0.5) / float(SAMPLES));
		float angle = float(i) * GOLDEN_ANGLE;
		vec3 heading = cos(angle) * side + sin(angle) * other;
		vec3 point = direction * cos(r * radius) + heading * sin(r * radius);
		float weight = 1.0 - r * r;
		total += weight * textureLod(sSphere, sphereUV(point), 0.0).rgb;
		weights += weight;
	}
	vec3 color = total / weights;

	// Patterns may ask for more than the limit. Dim those LEDs just enough, keeping their hue.
	color *= min(1.0, uLimit / max(max(color.r, max(color.g, color.b)), 1e-6));

	// LEDs are as bright as the number they get, but colors are picked on screens, which darken the low ones.
	// Without this, orange looks yellow and pink looks white. The brightest an LED may get stays the same.
	float limit = max(uLimit, 1e-6);
	color = limit * pow(max(color, vec3(0.0)) / limit, vec3(uGamma));

	// Mixed colors fall apart when they get so faint that some of their red, green or blue rounds to nothing:
	// warm white ends in green, then red. Go to black first. Channels too weak to be missed don't count.
	float brightest = max(color.r, max(color.g, color.b));
	if (any(bvec3(uvec3(greaterThan(color, vec3(0.2 * brightest))) * uvec3(lessThan(color, vec3(1.0 / 255.0))))))
		color = vec3(0.0);
	color *= TDIn_on();

	// Last of all, darken a broken LED if it would be sent any of a color that doesn't work.
	if (any(greaterThanEqual(color * TDIn_broken(), vec3(0.5 / 255.0))))
		color = vec3(0.0);

	// The DMX Out POP drops fractions, so round here. The quarter keeps whole numbers from landing just below.
	color = (floor(color * 255.0 + 0.5) + 0.25) / 255.0;
	Color[id] = vec4(color, 1.0);
}
