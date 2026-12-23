shader_type spatial;
// Every solid and leafy thing in the park. Lit per vertex from the baked light map.
// Vertex colour = albedo (rgb) + local occlusion (a). UV = wind weight, wind phase.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/atmosphere.gdshaderinc"

uniform sampler2D light_map : filter_linear, repeat_disable;
uniform sampler2D ground_map : source_color, filter_linear, repeat_disable;
uniform float leaf : hint_range(0.0, 1.0) = 0.0;
uniform float ground_blend : hint_range(0.0, 1.0) = 0.0; // grass roots take the ground colour
uniform float shade_height = 5.0; // baked ground shadow fades out by this height

varying vec3 v_color;
varying vec4 v_haze;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 base = MODEL_MATRIX[3].xyz;
	vec3 n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	// Step off the surface so a rock is not lit by the shadow it casts underneath itself.
	vec2 uv = park_uv(mix(world.xz + n.xz * 0.7, base.xz, ground_blend));
	vec3 baked = textureLod(light_map, uv, 0.0).rgb;
	float above = world.y - park_height(baked.b);
	float lift = smoothstep(0.5, shade_height, above);

	vec3 albedo = pow(COLOR.rgb, vec3(2.2));
	if (ground_blend > 0.0) {
		vec3 g = textureLod(ground_map, uv, 0.0).rgb;
		albedo = mix(g, albedo, mix(1.0, clamp(UV.x * 1.4, 0.0, 1.0), ground_blend));
	}
	if (UV.x > 0.0) {
		vec3 o = wind_offset(world, UV.x, UV.y);
		world += o;
		VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	}
	vec3 to_vertex = world - CAMERA_POSITION_WORLD;
	float sun_vis = mix(baked.r, 1.0, lift);
	float sky_vis = mix(sky_open(baked.g), 1.0, lift) * mix(0.35, 1.0, COLOR.a);
	v_color = shade(albedo, n, to_vertex, sun_vis * mix(1.0, COLOR.a, 0.6), sky_vis, leaf);
	if (atm_flash.w > 0.0) { v_color += flash_light(albedo, n, world); }
	v_haze = haze(to_vertex);
}

void fragment() {
	ALBEDO = mix(v_color, v_haze.rgb, v_haze.a);
}
