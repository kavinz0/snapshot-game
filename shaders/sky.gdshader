shader_type spatial;
// Sky dome, in the opaque pass on purpose: the lens blur reads a copy of the opaque picture. Two noise taps make the painted clouds; there is no radiance map to update.
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;
#include "res://shaders/atmosphere.gdshaderinc"

uniform sampler2D cloud_map : filter_linear_mipmap, repeat_enable;
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.46;

varying vec3 v_dir;

void vertex() {
	v_dir = VERTEX;
	VERTEX += CAMERA_POSITION_WORLD; // the dome stands around whichever camera is drawing
}

void fragment() {
	vec3 dir = normalize(v_dir);
	vec3 c = sky_gradient(dir);
	float disc = dot(dir, atm_sun_dir);
	float veil = 0.0;
	if (dir.y > 0.02) {
		vec2 uv = dir.xz / (dir.y + 0.22) * 0.16;
		vec2 drift = vec2(atm_clock * 0.0011, atm_clock * 0.0004);
		float big = texture(cloud_map, uv + drift).b;
		float small = texture(cloud_map, uv * 2.7 - drift * 1.6).b;
		float shape = big * 0.72 + small * 0.28;
		float edge = 1.0 - cloud_cover;
		float body = smoothstep(edge, edge + 0.13, shape) * smoothstep(0.02, 0.16, dir.y);
		float core = smoothstep(edge + 0.06, edge + 0.30, shape);
		float toward = max(disc, 0.0);
		vec3 lit = mix(atm_horizon, atm_horizon_sun, toward * 0.7) * 1.18 + atm_sun_color * pow(toward, 6.0) * 0.22;
		vec3 under = mix(atm_mid, atm_zenith, 0.42) * 0.92;
		c = mix(c, mix(lit, under, core * 0.72), body * 0.86);
		veil = body * 0.55;
	}
	c += atm_sun_color * smoothstep(0.99905, 0.99945, disc) * 3.0 * (1.0 - veil);
	ALBEDO = c;
}
