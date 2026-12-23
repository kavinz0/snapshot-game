shader_type spatial;
// Lake. Reflections come from one panorama baked at the lake centre plus the live sky function,
// so there is no planar pass and no depth-buffer read.
// Opaque on purpose: the lens blur copies the screen before transparent surfaces are drawn, so the
// see-through shallows are painted from the ground map instead of blended.
render_mode unshaded, shadows_disabled, fog_disabled;
#include "res://shaders/atmosphere.gdshaderinc"

uniform sampler2D light_map : filter_linear, repeat_disable;
uniform sampler2D ground_map : source_color, filter_linear, repeat_disable;
uniform sampler2D detail_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D reflection_map : source_color, filter_linear, repeat_enable;
uniform vec3 probe_center = vec3(4.0, 1.2, -4.0);
uniform float probe_radius = 46.0;
uniform vec3 deep : source_color = vec3(0.20, 0.33, 0.44);
uniform vec3 shallow : source_color = vec3(0.36, 0.52, 0.50);

varying vec3 v_world;
varying vec4 v_haze;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_haze = haze(v_world - CAMERA_POSITION_WORLD);
}

void fragment() {
	vec3 to_frag = v_world - CAMERA_POSITION_WORLD;
	float dist = length(to_frag);
	vec3 view = to_frag / dist;
	vec4 baked = texture(light_map, park_uv(v_world.xz));
	float depth = 1.5 - baked.a * 3.0;

	vec2 p = v_world.xz;
	float t = atm_clock;
	vec2 a = texture(detail_map, p * 0.045 + vec2(t * 0.012, t * 0.007)).ba;
	vec2 b = texture(detail_map, p * 0.13 - vec2(t * 0.017, -t * 0.011)).ab;
	vec2 ripple = (a + b - 1.0);
	float calm = 1.0 / (1.0 + dist * 0.022);
	vec3 n = normalize(vec3(ripple.x * 0.16 * calm, 1.0, ripple.y * 0.26 * calm));

	vec3 r = reflect(view, n);
	r.y = abs(r.y) + 0.004;
	r = normalize(r);
	// Push the ray out to the shoreline so reflections sit under the things they belong to.
	vec2 o = v_world.xz - probe_center.xz;
	float along = dot(o, r.xz);
	float len2 = max(dot(r.xz, r.xz), 0.0001);
	float hit = (-along + sqrt(max(along * along - len2 * (dot(o, o) - probe_radius * probe_radius), 0.0))) / len2;
	vec3 probe = normalize(vec3(o.x, v_world.y - probe_center.y, o.y) + r * hit);
	vec2 puv = vec2(atan(probe.x, -probe.z) / TAU + 0.5, 1.0 - clamp(asin(clamp(probe.y, 0.0, 1.0)) / (PI * 0.33333), 0.0, 1.0));
	vec4 scenery = textureLod(reflection_map, puv, 0.0);
	vec3 sky = sky_gradient(r);
	vec3 reflected = mix(sky, scenery.rgb, scenery.a);

	float glint = pow(max(dot(r, atm_sun_dir), 0.0), 180.0) * (1.0 - scenery.a * 0.6);
	float fresnel = 0.30 + 0.70 * pow(1.0 - max(dot(-view, n), 0.0), 3.0);
	vec3 light = atm_ambient_sky * sky_open(baked.g) + atm_sun_color * baked.r * 0.35;
	vec3 body = mix(shallow, deep, smoothstep(0.05, 0.85, depth)) * light;
	vec3 c = mix(body, reflected, fresnel) + atm_sun_color * glint * 1.6;

	// Soft foam line that breathes against the bank.
	float wave = sin(t * 0.8 + (p.x + p.y) * 0.35) * 0.035;
	float foam = smoothstep(0.17 + wave, 0.05 + wave, depth - ripple.x * 0.12) * step(0.0, depth);
	c = mix(c, light * 1.05, foam * 0.55);
	vec3 bed = texture(ground_map, park_uv(v_world.xz + ripple * 0.35)).rgb * light * 0.8;
	c = mix(bed, c, clamp(smoothstep(-0.02, 0.45, depth) * 0.55 + fresnel * 0.5, 0.0, 1.0));
	ALBEDO = mix(c, v_haze.rgb, v_haze.a * 0.8);
}
