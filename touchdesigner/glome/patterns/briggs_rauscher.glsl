// The Briggs-Rauscher reaction: a clear liquid slowly turns amber, snaps to deep blue, fades to clear, and does it all
// over again.
//
// Iodine builds up and colors it amber. Once there is enough iodide next to the iodine, the two of them lock into
// starch, all at once, and that is the blue. Then the iodine is used up, the blue lets go, and it starts over.
//
// Every part of the liquid runs the same clock. Some parts are ahead of others, so the blue breaks out in a few places
// and spreads, and the stirring drags it all into swirls.

uniform float uCycles;  // counts up by 1 for every time around. Loops at 1024.
uniform float uTime;    // for the stirring. Loops at 1024.
uniform float uPatches; // how far apart the clocks are, in times around. At 0 the whole dome turns at once.
uniform float uSize;    // how many patches there are
uniform float uSwirl;   // how far the stirring drags them
uniform float uBrightness;
uniform vec4 uClear;
uniform vec4 uAmber;
uniform vec4 uBlue;

#include "../../sphere_glsl"
#include "../../random_glsl"
#include "../../noise_glsl"

out vec4 fragColor;

vec3 noise3(vec3 p) {
	return vec3(noise(p), noise(p + vec3(31.0, 57.0, 11.0)), noise(p + vec3(73.0, 19.0, 47.0)));
}

/** Moves a point around on the sphere, the way a slow whirl in the liquid would. */
vec3 stir(vec3 p, float scale, float amount, float offset) {
	vec3 push = noise3(p * scale + vec3(offset, uTime, offset));
	return normalize(p + amount * cross(p, push));
}

void main() {
	vec3 p = sphereDirection(vUV.st);

	// Big whirls, with smaller ones inside them.
	vec3 q = stir(p, 1.1, 1.3 * uSwirl, 100.0);
	q = stir(q, 2.3, 0.6 * uSwirl, 200.0);

	float ahead = noise(q * 1.1 * uSize + vec3(300.0, 300.0 + uTime, 300.0));
	ahead += 0.22 * noise(q * 3.2 * uSize + vec3(400.0, 400.0 + uTime, 400.0));
	float clock = fract(uCycles + uPatches * ahead);

	// Amber creeps in, blue takes over in an instant, holds, and drains away.
	float amber = smoothstep(0.08, 0.56, clock);
	float blue = smoothstep(0.58, 0.60, clock) * (1.0 - smoothstep(0.80, 1.0, clock));

	vec3 color = mix(uClear.rgb, uAmber.rgb, clock < 0.60 ? amber * amber : 0.0);
	color = mix(color, uBlue.rgb, blue);

	// The front itself burns a little brighter as it passes.
	float front = smoothstep(0.575, 0.60, clock) * (1.0 - smoothstep(0.60, 0.66, clock));
	color += uBlue.rgb * 1.2 * front;

	fragColor = TDOutputSwizzle(vec4(color * uBrightness, 1.0));
}
