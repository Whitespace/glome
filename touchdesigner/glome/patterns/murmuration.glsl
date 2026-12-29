// Draws the birds. Where there are many, it's bright. The color is the way they fly, so a turn runs through the flock
// as a wave of color.

uniform float uBirds;
uniform float uSize; // radius of a bird, in radians
uniform float uTime; // loops at 1024
uniform float uBrightness;
uniform vec4 uColor1;
uniform vec4 uColor2;

#include "../../sphere_glsl"

out vec4 fragColor;

const int WIDE = 64, MOST = 2048;

void main() {
	vec3 p = sphereDirection(vUV.st);
	float size = max(uSize, 0.001), light = 0.0;
	vec2 way = vec2(0.0);
	if (p.y > -0.1) {
		float reach = cos(min(size * 2.2, 3.0));
		for (int i = 0; i < int(uBirds); i++) {
			float near = dot(p, texelFetch(sTD2DInputs[0], ivec2(i % WIDE, i / WIDE), 0).xyz);
			if (near < reach)
				continue;
			float glow = exp(-2.0 * (1.0 - near) / (size * size) * 1.4);
			light += glow;
			way += glow * normalize(texelFetch(sTD2DInputs[0], ivec2(i % WIDE, i / WIDE + MOST / WIDE), 0).xz + 0.00001);
		}
	}
	float heading = atan(way.y, way.x);
	float side = smoothstep(-0.55, 0.55, cos(heading));
	vec3 color = mix(uColor1.rgb, uColor2.rgb, side) * (1.0 - exp(-0.55 * light));
	fragColor = TDOutputSwizzle(vec4(color * uBrightness, 1.0));
}
