// Bands of color and shadow pour down from near the top of the dome at a tempo that climbs forever: a Risset rhythm,
// like the one in "Troy" from The Odyssey.
//
// Every beat is one band in one color, and they never land together: that would read as one strong beat at a slower
// tempo. Two colors take turns. While the tempo doubles, one of them fades out, so the beats that are left come at the
// tempo it all began with. Meanwhile every other one of those turns into the third color, so two colors are taking
// turns again by the time the next doubling starts. The colors rotate, and are back in the same roles after three.
//
// The point the bands come from drifts around the top of the dome in a level circle.

uniform float uCycle;   // how many doublings have gone by, looping from 3 back to 0
uniform float uSeconds; // how long a doubling takes
uniform float uTempo;   // beats a second at the start of a doubling
uniform float uSpeed;   // how fast the bands come down, in radians a second
uniform float uWidth;   // width of a band, in radians
uniform float uLap;     // how far around the circle, 0 to 1
uniform float uBrightness;
uniform vec3 uColor1;
uniform vec3 uColor2;
uniform vec3 uColor3;

#include "../../sphere_glsl"

out vec4 fragColor;

// At this height the circle crosses the seams between the top four panels squarely. A little lower it would run along
// them, through the corners where three panels meet.
const float FROM_TOP = radians(28.0);

// Where it crosses a seam, in degrees around from the front. Nothing lights up there, so it hurries across.
const float SEAMS[4] = float[](38.5, 141.5, 218.5, 321.5);
const float HURRY = 12.0;    // degrees to hurry through at each seam
const float HURRIED = 0.004; // about how long that takes, in laps

/** How far around the circle the center is, in radians. */
float drifted(float lap) {
	float steady = 360.0 - 4.0 * HURRY;
	float turn = steady * lap;
	for (int i = 0; i < 4; i++) {
		float crossing = (SEAMS[i] - HURRY * (float(i) + 0.5)) / steady;
		turn += HURRY * (0.5 + 0.5 * tanh((lap - crossing) / HURRIED));
	}
	return radians(turn);
}

vec3 paint(int i) {
	i = ((i % 3) + 3) % 3;
	return i == 0 ? uColor1 : i == 1 ? uColor2 : uColor3;
}

/** The light of a beat. `doubling` is the one it belongs to, and `doubled` how far into that it comes. */
vec3 beatColor(int beat, int doubling, float doubled) {
	// Eyes see half the light as much more than half as bright. This makes the fade look even.
	if (beat % 2 != 0)
		return paint(1 - doubling) * pow(1.0 - doubled, 2.2);
	vec3 stays = paint(-doubling);
	return beat % 4 == 0 ? mix(stays, paint(-doubling - 1), doubled) : stays;
}

void main() {
	float turn = drifted(uLap);
	vec3 center = vec3(sin(FROM_TOP) * sin(turn), cos(FROM_TOP), -sin(FROM_TOP) * cos(turn));
	float away = geodesic(sphereDirection(vUV.st), center);

	// Every band leaves the center on its beat and keeps its color on the way down. So what you see here is the beat
	// as it was when this spot's light left the center.
	float speed = max(uSpeed, 0.001);
	float left = uCycle - away / (speed * uSeconds);
	int doubling = int(floor(left));
	float now = fract(left);

	// Beats are counted so that the count doubles along with the tempo. Beat 2n of one doubling is beat n of the next.
	float first = max(uTempo, 0.001) * uSeconds / log(2.0);
	int nearest = int(round(first * exp2(now)));
	int reach = min(int(ceil(uWidth / 2.0 / speed * uTempo * 2.0)) + 1, 100);

	vec3 color = vec3(0.0);
	for (int beat = max(nearest - reach, 1); beat <= nearest + reach; beat++) {
		float doubled = log2(float(beat) / first);
		float offset = (doubled - now) * uSeconds * speed;
		float light = max(0.0, 1.0 - abs(offset) / max(uWidth / 2.0, 0.001));
		if (light == 0.0)
			continue;

		// Beats from just before or after this doubling count under the number they have there.
		vec3 lit = vec3(0.0);
		if (doubled < 0.0)
			lit = beatColor(beat * 2, doubling - 1, doubled + 1.0);
		else if (doubled < 1.0)
			lit = beatColor(beat, doubling, doubled);
		else if (beat % 2 == 0)
			lit = beatColor(beat / 2, doubling + 1, doubled - 1.0);
		color = max(color, light * lit);
	}
	fragColor = TDOutputSwizzle(vec4(color * uBrightness, 1.0));
}
