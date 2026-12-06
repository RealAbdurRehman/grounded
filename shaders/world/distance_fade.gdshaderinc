#ifndef DISTANCE_FADE_INCLUDED
#define DISTANCE_FADE_INCLUDED

float fade_band(vec2 band, float distance_m) {
	float t = clamp((distance_m - band.x) / (band.y - band.x), 0.0, 1.0);
	return t * t * (3.0 - 2.0 * t);
}

float fade_dither(vec2 pixel) {
	return fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
}

#endif
