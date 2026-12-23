shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
#include "res://shaders/atmosphere.gdshaderinc"

uniform sampler2D light_map : filter_linear, repeat_disable;
uniform sampler2D ground_map : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D detail_map : filter_linear_mipmap, repeat_enable;

varying vec3 v_world;
varying vec3 v_normal;
varying vec4 v_haze;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_normal = NORMAL;
	v_haze = haze(v_world - CAMERA_POSITION_WORLD);
}

void fragment() {
	vec2 uv = park_uv(v_world.xz);
	vec3 baked = texture(light_map, uv).rgb;
	vec3 albedo = texture(ground_map, uv).rgb;
	float d = texture(detail_map, v_world.xz * 0.16).r;
	float broad = texture(detail_map, v_world.zx * 0.031).g;
	albedo *= 0.62 + d * 0.5 + broad * 0.32;
	vec3 n = normalize(v_normal);
	// Low sun grazes flat ground, so wrap it a little: evening light should still reach a lawn.
	float ndl = clamp(dot(n, atm_sun_dir) * 1.25 + 0.16, 0.0, 1.0);
	vec3 light = mix(atm_ambient_ground, atm_ambient_sky, n.y * 0.5 + 0.5) * sky_open(baked.g) + atm_sun_color * ndl * baked.r;
	vec3 c = albedo * light;
	if (atm_flash.w > 0.0) { c += flash_light(albedo, n, v_world); }
	ALBEDO = mix(c, v_haze.rgb, v_haze.a);
}
