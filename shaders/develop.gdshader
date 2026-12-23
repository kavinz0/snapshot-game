shader_type canvas_item;
// Develops a photo. The same shader draws the big preview, the filmstrip, the preset cards and the
// review, so what a player sees small is what they get large. All sliders at zero returns the
// photo unchanged, bit for bit. Numbers come from PhotoEdit through PhotoView.

// geometry, in shares of the photo
uniform vec4 window = vec4(0.0, 0.0, 1.0, 1.0); // the part being drawn
uniform vec4 frame = vec4(0.0, 0.0, 1.0, 1.0); // the finished crop, for the vignette
uniform float turn = 0.0; // radians, clockwise
uniform float photo_aspect = 1.7777778;
// rounded corners, in pixels of this control
uniform vec2 box = vec2(100.0);
uniform vec4 visible_box = vec4(0.0, 0.0, 100.0, 100.0);
uniform float corner = 0.0;

uniform float exposure = 0.0;
uniform float contrast = 0.0;
uniform float highlights = 0.0;
uniform float shadows = 0.0;
uniform float saturation = 0.0;
uniform float temperature = 0.0;
uniform float tint = 0.0;
uniform float sharpness = 0.0;
uniform float vignette = 0.0;
uniform float grain = 0.0;
uniform float grain_seed = 0.0;

float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

float noise(uvec2 p) { // integer hash: the same grain on every graphics chip
	uint h = p.x * 374761393u + p.y * 668265263u + uint(grain_seed) * 2246822519u;
	h = (h ^ (h >> 13u)) * 1274126177u;
	return float((h ^ (h >> 16u)) & 65535u) / 65535.0;
}

vec3 expose(vec3 c) { // exposure and white balance, in linear light
	vec3 lin = pow(c, vec3(2.2));
	vec3 balance = vec3(1.0 + 0.42 * temperature + 0.10 * tint, 1.0 + 0.04 * temperature - 0.20 * tint, 1.0 - 0.42 * temperature + 0.10 * tint);
	lin *= balance / luma(balance);
	float gain = exp2(exposure);
	// Brightening rolls off towards white instead of cutting hard, like film.
	vec3 soft = gain * lin / (1.0 + max(gain - 1.0, 0.0) * lin);
	return pow(clamp(mix(gain * lin, soft, 0.6), 0.0, 1.0), vec3(1.0 / 2.2));
}

vec3 tone(vec3 c) { // shadows, highlights, contrast
	float l = luma(c);
	float low = 1.0 - smoothstep(0.0, 0.55, l);
	float high = smoothstep(0.40, 1.0, l);
	c *= exp2(shadows * 1.1 * low + highlights * 0.75 * high);
	c = clamp(c, 0.0, 1.0);
	vec3 curve = c * c * (3.0 - 2.0 * c);
	return contrast >= 0.0 ? mix(c, curve, contrast * 1.15) : mix(c, vec3(0.42), -contrast * 0.55);
}

void fragment() {
	vec2 at = window.xy + UV * window.zw;
	vec2 p = (at - 0.5) * vec2(photo_aspect, 1.0);
	float s = sin(turn), k = cos(turn);
	vec2 src = vec2(k * p.x + s * p.y, k * p.y - s * p.x) / vec2(photo_aspect, 1.0) + 0.5;
	vec3 c = textureLod(TEXTURE, src, 0.0).rgb;
	vec2 texel = TEXTURE_PIXEL_SIZE;
	float shrink = max(length(dFdx(src)) / texel.x, 1.0); // photo pixels per screen pixel
	if (shrink > 1.6) c = textureLod(TEXTURE, src, log2(shrink)).rgb;

	if (sharpness > 0.0) {
		float around = luma(textureLod(TEXTURE, src + vec2(texel.x, texel.y) * 1.1, 0.0).rgb) + luma(textureLod(TEXTURE, src - vec2(texel.x, texel.y) * 1.1, 0.0).rgb)
			+ luma(textureLod(TEXTURE, src + vec2(texel.x, -texel.y) * 1.1, 0.0).rgb) + luma(textureLod(TEXTURE, src - vec2(texel.x, -texel.y) * 1.1, 0.0).rgb);
		c = clamp(c + clamp(luma(c) - around * 0.25, -0.10, 0.10) * sharpness * 2.6 / shrink, 0.0, 1.0);
	}
	if (exposure != 0.0 || temperature != 0.0 || tint != 0.0) c = expose(c);
	if (shadows != 0.0 || highlights != 0.0 || contrast != 0.0) c = tone(c);
	if (saturation != 0.0) {
		float l = luma(c);
		float vivid = max(max(c.r, c.g), c.b) - min(min(c.r, c.g), c.b);
		// Colours that are already strong gain less, so skies do not turn into flat patches.
		c = clamp(mix(vec3(l), c, 1.0 + saturation * (saturation > 0.0 ? 1.15 - 0.6 * vivid : 1.0)), 0.0, 1.0);
	}
	if (vignette != 0.0) {
		vec2 q = ((at - frame.xy) / frame.zw - 0.5) * 2.0;
		float edge = smoothstep(0.35, 1.45, length(q * vec2(0.95, 0.90)));
		c = vignette > 0.0 ? c * (1.0 - vignette * 0.95 * edge) : mix(c, vec3(1.0), -vignette * 0.75 * edge);
	}
	if (grain > 0.0) {
		float l = luma(c);
		float n = noise(uvec2(max(src, 0.0) / texel / 1.4)) - 0.5;
		c = clamp(c + n * grain * 0.42 * (0.35 + 2.6 * l * (1.0 - l)) / (shrink * shrink), 0.0, 1.0);
	}

	vec2 inside = step(vec2(0.0), src) * step(src, vec2(1.0));
	vec2 half_box = visible_box.zw * 0.5;
	vec2 d = abs(UV * box - visible_box.xy - half_box) - half_box + corner;
	float edge = corner > 0.0 ? clamp(corner + 0.5 - length(max(d, 0.0)) - min(max(d.x, d.y), 0.0), 0.0, 1.0) : 1.0;
	COLOR = vec4(c, COLOR.a * inside.x * inside.y * edge);
}
