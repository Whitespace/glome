// Bands of color and shadow pour down from near the top of the dome at a tempo that climbs forever: a Risset rhythm, like
// the one in "Troy" from The Odyssey.
//
// There is one steady beat, in groups of six. One voice hits every beat, one every 2nd and one every 3rd, so they play
// three against two. While the tempo doubles, every voice fades out every other hit. What is left at double the tempo
// is exactly the pattern it began with, so it can start doubling again without anyone noticing.
//
// The point they come from drifts around the top of the dome in a level circle.

uniform float uCycle;   // how far into the current doubling, 0 to 1
uniform float uSeconds; // how long a doubling takes
uniform float uTempo;   // beats a second at the start of a doubling
uniform float uSpeed;   // how fast the bands come down, in radians a second
uniform float uWidth;   // width of a band, in radians
uniform float uLap;     // how far around the circle, 0 to 1
uniform float uRadius;  // how far the circle is from the top, in radians
uniform float uBrightness;
uniform vec3 uColor1;   // the voice that hits every beat
uniform vec3 uColor2;   // every 2nd
uniform vec3 uColor3;   // every 3rd

#include "../../sphere_glsl"

out vec4 fragColor;

/** How bright a voice that hits every `every` beats is on a beat. `doubled` is how far into the doubling the beat is. */
float hit(int beat, int every, float doubled) {
	if (beat % every != 0)
		return 0.0;
	return (beat / every) % 2 == 0 ? 1.0 : 1.0 - doubled;
}

/** 1 in the middle of a band, falling to 0 at its edges. */
float band(float offset, float width) {
	return max(0.0, 1.0 - abs(offset) / max(width / 2.0, 0.001));
}

void main() {
	float turn = uLap * 2.0 * SPHERE_PI;
	vec3 center = vec3(sin(uRadius) * sin(turn), cos(uRadius), -sin(uRadius) * cos(turn));
	float away = geodesic(sphereDirection(vUV.st), center);

	// Every band leaves the center on its beat and keeps its brightness on the way down. So what you see here is the beat
	// as it was when this spot's light left the center.
	float speed = max(uSpeed, 0.001);
	float now = fract(uCycle - away / (speed * uSeconds));

	// Beats are counted so that the count doubles along with the tempo. Beat 2n of one doubling is beat n of the next.
	float first = max(uTempo, 0.001) * uSeconds / log(2.0);
	float count = first * exp2(now);

	float widest = 1.6 * uWidth;
	int reach = min(int(ceil(widest / 2.0 / speed * uTempo * 2.0)) + 1, 100);
	int nearest = int(round(count));

	vec3 dark = vec3(1.0);
	for (int i = -reach; i <= reach; i++) {
		int beat = nearest + i;
		if (beat < 1)
			continue;
		float doubled = log2(float(beat) / first);
		float offset = (doubled - now) * uSeconds * speed;

		// Beats from just before or after this doubling, under the number they have there.
		if (doubled < 0.0) {
			beat *= 2;
			doubled += 1.0;
		} else if (doubled >= 1.0) {
			if (beat % 2 != 0)
				continue;
			beat /= 2;
			doubled -= 1.0;
		}
		dark *= 1.0 - uColor1 * hit(beat, 1, doubled) * band(offset, 0.6 * uWidth);
		dark *= 1.0 - uColor2 * hit(beat, 2, doubled) * band(offset, widest);
		dark *= 1.0 - uColor3 * hit(beat, 3, doubled) * band(offset, uWidth);
	}
	fragColor = TDOutputSwizzle(vec4((1.0 - dark) * uBrightness, 1.0));
}
