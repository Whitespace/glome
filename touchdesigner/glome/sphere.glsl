// The sphere that patterns draw on and the Glome samples from.
//
// A direction is a unit vector from the centre of the dome: +Y is up, -Z is the front, and +X is on your
// right when you stand inside facing the front. Distances are angles in radians along the surface.
//
// Sphere images are equirectangular, laid out the way TouchDesigner's Projection TOP does it: U starts at
// +X and turns right, V runs from straight down to straight up.

const float SPHERE_PI = 3.14159265359;

/** The direction a pixel of a sphere image points in. */
vec3 sphereDirection(vec2 uv) {
	float turn = uv.x * 2.0 * SPHERE_PI;
	float elevation = (uv.y - 0.5) * SPHERE_PI;
	return vec3(cos(elevation) * cos(turn), sin(elevation), cos(elevation) * sin(turn));
}

/** Where a direction lands in a sphere image. */
vec2 sphereUV(vec3 direction) {
	float turn = atan(direction.z, direction.x);
	return vec2(fract(turn / (2.0 * SPHERE_PI)), asin(clamp(direction.y, -1.0, 1.0)) / SPHERE_PI + 0.5);
}

/** Distance between two points along the surface. */
float geodesic(vec3 a, vec3 b) {
	return atan(length(cross(a, b)), dot(a, b));
}

/** The point reached by travelling from one point towards another along the surface. */
vec3 travel(vec3 from, vec3 towards, float distance) {
	vec3 heading = normalize(towards - from * dot(from, towards));
	return from * cos(distance) + heading * sin(distance);
}

/** Distance along the surface to the great circle that `pole` is the pole of. */
float greatCircleDistance(vec3 direction, vec3 pole) {
	return abs(asin(clamp(dot(direction, pole), -1.0, 1.0)));
}
