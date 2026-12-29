// Curtains of light that hang in the sky all around, seen from right below.
//
// A curtain is a line that winds across the ground, and light that stands straight up from it. Straight up, seen from
// below, is towards the top of the dome. So each pixel looks at the ground under every height it can see, and adds up
// the light it passes through.

uniform float uTime;     // loops at 1024
uniform float uCurtains; // how close together they are
uniform float uHeight;
uniform float uShimmer;  // how much the light breaks up into rays, 0 to 1
uniform float uBrightness;
uniform vec4 uLow;
uniform vec4 uHigh;

#include "../../sphere_glsl"
#include "../../random_glsl"
#include "../../noise_glsl"

out vec4 fragColor;

const int STEPS = 28;

void main() {
	vec3 direction = sphereDirection(vUV.st);
	float across = max(length(direction.xz), 0.0001);
	vec2 ground = direction.xz / across * atan(across, direction.y);

	vec3 color = vec3(0.0);
	for (int i = 0; i < STEPS; i++) {
		float up = (float(i) + 0.5) / float(STEPS);
		vec2 p = ground * (1.0 + up * uHeight) * uCurtains;

		// Folds inside folds, all moving slowly.
		vec2 fold = vec2(noise(vec3(p * 0.9 + 30.0, uTime)), noise(vec3(p * 0.9 + 70.0, uTime)));
		float line = noise(vec3(p * 0.8 + 0.75 * fold + 200.0, uTime));
		float curtain = smoothstep(0.12, 0.0, abs(line));
		if (curtain == 0.0)
			continue;

		float rays = noise(vec3(p * 5.0 + 3.0 * fold + 300.0, uTime * 4.0));
		curtain *= mix(1.0, smoothstep(-0.45, 0.55, rays) * 1.5, uShimmer);

		// A sharp lower edge, and then it fades on the way up.
		float light = smoothstep(0.0, 0.08, up) * exp(-2.6 * up);
		color += curtain * light * mix(uLow.rgb, uHigh.rgb, smoothstep(0.12, 0.6, up)) * (1.0 + 1.6 * up);
	}
	// Some parts of the sky are brighter than others, and it moves around.
	float where_ = 0.6 + 0.9 * noise(vec3(ground * 0.8 + 500.0, uTime * 2.0));
	color *= max(where_, 0.05) * 6.5 / float(STEPS);
	fragColor = TDOutputSwizzle(vec4(color * uBrightness, 1.0));
}
