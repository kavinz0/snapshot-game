shader_type spatial;
// Animals and the handheld camera. Limbs move in the vertex shader, so one animal is one draw call.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/atmosphere.gdshaderinc"

uniform sampler2D light_map : filter_linear, repeat_disable;
uniform float stride = 0.0;       // walk cycle in turns
uniform float walk = 0.0;         // 0 still, 1 walking
uniform float hip = 1.0;
uniform float flap = 0.0;         // wing angle in radians
uniform float nod = 0.0;          // head pitch in radians
uniform vec2 neck = vec2(0.2, -0.24); // y, z of the neck base
uniform float indoor = 0.0;       // 1 for the handheld camera: ignore ground shade and haze

varying vec3 v_color;
varying vec4 v_haze;

vec2 turn(vec2 p, float a) { return vec2(p.x * cos(a) - p.y * sin(a), p.x * sin(a) + p.y * cos(a)); }

void vertex() {
	int part = int(UV.x + 0.5);
	vec3 n = NORMAL;
	if (part == 1) {
		float swing = sin((stride + UV.y) * TAU) * 0.55 * walk;
		float reach = max(hip - VERTEX.y, 0.0);
		VERTEX.z += swing * reach * 0.75;
		VERTEX.y += max(cos((stride + UV.y) * TAU), 0.0) * walk * 0.10 * smoothstep(0.4, 1.0, reach / hip);
	} else if (part == 2) {
		float side = sign(VERTEX.x);
		float r = abs(VERTEX.x);
		VERTEX.x = side * r * cos(flap);
		VERTEX.y += r * sin(flap);
		n = normalize(vec3(-side * sin(flap), cos(flap), 0.0));
	} else if (part == 3) {
		float w = smoothstep(0.0, 0.18, length(VERTEX.yz - neck));
		VERTEX.yz = neck + turn(VERTEX.yz - neck, nod * w);
		n.yz = turn(n.yz, nod * w);
	}
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	n = normalize(mat3(MODEL_MATRIX) * n);
	vec3 baked = textureLod(light_map, park_uv(world.xz), 0.0).rgb;
	vec3 to_vertex = world - CAMERA_POSITION_WORLD;
	vec3 albedo = pow(COLOR.rgb, vec3(2.2));
	float sun_vis = mix(baked.r * 0.85 + 0.15, 0.8, indoor);
	v_color = shade(albedo, n, to_vertex, sun_vis, mix(sky_open(baked.g), 1.0, indoor), part == 2 ? 0.9 : 0.12);
	float rim = pow(1.0 - abs(dot(normalize(to_vertex), n)), 3.0) * max(dot(normalize(to_vertex), atm_sun_dir) + 0.4, 0.0);
	v_color += atm_sun_color * rim * 0.22 * sun_vis * (1.0 - indoor * 0.6);
	if (atm_flash.w > 0.0 && indoor < 0.5) { v_color += flash_light(albedo, n, world); }
	v_haze = haze(to_vertex) * vec4(1.0, 1.0, 1.0, 1.0 - indoor);
}

void fragment() {
	ALBEDO = mix(v_color, v_haze.rgb, v_haze.a);
}
