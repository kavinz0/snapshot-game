// Shared light, sky and haze. Everything in the park is drawn with these few functions, so
// the whole scene shares one mood and no real-time light or shadow pass is ever needed.
// All colours are linear. Set by scripts/environment/atmosphere.gd.

global uniform vec3 atm_sun_dir;        // unit vector towards the sun
global uniform vec3 atm_sun_color;
global uniform vec3 atm_ambient_sky;
global uniform vec3 atm_ambient_ground;
global uniform vec3 atm_zenith;
global uniform vec3 atm_mid;
global uniform vec3 atm_horizon;
global uniform vec3 atm_horizon_sun;
global uniform vec4 atm_fog;            // density, max amount, start distance, unused
global uniform vec4 atm_wind;           // direction xz, strength, speed (stored x, y, z, w)
global uniform vec4 atm_flash;          // camera flash: position xyz, power w
global uniform float atm_clock;         // seconds; the animals' clock, so a photo can be drawn again

const float PARK_SIZE = 256.0;
const float PARK_HEIGHT_RANGE = 40.0;
const float PARK_HEIGHT_MIN = -4.0;

vec2 park_uv(vec2 world_xz) { return world_xz / PARK_SIZE + 0.5; }
// The sky map is measured on open ground, so real shade is softened by light bouncing around it.
float sky_open(float baked) { return mix(0.42, 1.0, baked); }
float park_height(float encoded) { return encoded * PARK_HEIGHT_RANGE + PARK_HEIGHT_MIN; }

// Sky colour without the sun disc. Cheap enough to call per vertex for haze.
vec3 sky_gradient(vec3 dir) {
	float toward = max(dot(normalize(dir.xz + vec2(0.0001)), normalize(atm_sun_dir.xz)), 0.0);
	vec3 horizon = mix(atm_horizon, atm_horizon_sun, toward * toward * toward);
	vec3 mid = mix(atm_mid, atm_horizon, toward * 0.35);
	float h = max(dir.y, 0.0);
	vec3 c = mix(horizon, mid, smoothstep(0.0, 0.30, h));
	c = mix(c, atm_zenith, smoothstep(0.16, 0.75, h));
	float glow = max(dot(dir, atm_sun_dir), 0.0);
	return c + atm_sun_color * (pow(glow, 10.0) * 0.10 + pow(glow, 60.0) * 0.22);
}

// Haze: far things take the colour of the sky behind them, warmer towards the sun.
vec4 haze(vec3 to_vertex) {
	float dist = length(to_vertex);
	vec3 dir = to_vertex / max(dist, 0.001);
	float amount = (1.0 - exp(-max(dist - atm_fog.z, 0.0) * atm_fog.x)) * atm_fog.y;
	return vec4(sky_gradient(vec3(dir.x, max(dir.y, 0.0) * 0.5 + 0.03, dir.z)), amount);
}

// sun_vis and sky_vis come from the baked light map. leaf is 0 for solids, 1 for thin leaves
// which glow when the sun is behind them.
vec3 shade(vec3 albedo, vec3 n, vec3 to_vertex, float sun_vis, float sky_vis, float leaf) {
	float ndl = dot(n, atm_sun_dir);
	float direct = mix(clamp(ndl, 0.0, 1.0), clamp(ndl * 0.6 + 0.4, 0.0, 1.0), leaf);
	vec3 view = normalize(to_vertex);
	float through = pow(max(dot(view, atm_sun_dir), 0.0), 3.0) * leaf;
	vec3 ambient = mix(atm_ambient_ground, atm_ambient_sky, n.y * 0.5 + 0.5) * sky_vis;
	vec3 light = ambient + atm_sun_color * direct * sun_vis;
	light += atm_sun_color * vec3(0.95, 1.0, 0.45) * through * 0.55 * mix(sky_vis, 1.0, sun_vis * 0.5);
	return albedo * light;
}

vec3 flash_light(vec3 albedo, vec3 n, vec3 world_pos) {
	vec3 d = atm_flash.xyz - world_pos;
	float r2 = dot(d, d);
	float facing = clamp(dot(n, d / sqrt(r2 + 0.001)) * 0.7 + 0.3, 0.0, 1.0);
	return albedo * vec3(1.0, 0.98, 0.94) * atm_flash.w * facing / (r2 + 2.0);
}

vec3 wind_offset(vec3 world_pos, float weight, float phase) {
	float t = atm_clock * atm_wind.w;
	float gust = sin(t * 0.9 + world_pos.x * 0.09 + world_pos.z * 0.07) * 0.6 + 0.6;
	float sway = sin(t * 1.7 + world_pos.x * 0.35 + world_pos.z * 0.28 + phase * 6.28);
	float flutter = sin(t * 5.3 + phase * 23.0 + world_pos.x) * 0.25;
	vec3 o = vec3(atm_wind.x, 0.0, atm_wind.y) * (sway * 0.5 + 0.35 + flutter) * gust;
	o.y = flutter * 0.4 - abs(sway) * 0.12;
	return o * weight * atm_wind.z;
}
