shader_type spatial;
// Another photographer. Walking, crouching and raising the camera all happen here, so one player is
// one draw call and costs the processor nothing.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/atmosphere.gdshaderinc"

uniform sampler2D light_map : filter_linear, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float stride = 0.0; // walk cycle in turns
uniform float walk = 0.0;   // 0 standing, 1 running
uniform float raise = 0.0;  // 1: looking through the camera
uniform float low = 0.0;    // 1: crouching
uniform float pitch = 0.0;  // where the head looks, up is positive

varying vec3 v_color;
varying vec4 v_haze;

vec2 turn(vec2 p, float a) { return vec2(p.x * cos(a) - p.y * sin(a), p.x * sin(a) + p.y * cos(a)); }

void vertex() {
	int part = int(UV.x + 0.5);
	vec3 n = NORMAL;
	float swing = sin((stride + UV.y) * TAU) * walk;
	if (part == 1) {
		float down = clamp((0.88 - VERTEX.y) / 0.88, 0.0, 1.0);
		float a = swing * 0.75;
		VERTEX.yz = vec2(0.88, 0.0) + turn(VERTEX.yz - vec2(0.88, 0.0), -a);
		VERTEX.yz += vec2(0.16, 0.20) * max(cos((stride + UV.y) * TAU), 0.0) * walk * down * down; // the knee bends
		VERTEX.z -= low * 0.30 * sin(down * PI);
		VERTEX.y -= low * 0.46 * (1.0 - down);
	} else {
		if (part == 2) {
			vec2 hinge = vec2(1.38, 0.0);
			float reach = max(hinge.x - VERTEX.y, 0.0);
			VERTEX.y += raise * reach * 0.30; // a bent elbow, seen from outside
			VERTEX.x -= raise * reach * 0.36 * sign(VERTEX.x);
			float a = mix(swing * 0.65 + walk * 0.15, 1.95, raise);
			VERTEX.yz = hinge + turn(VERTEX.yz - hinge, a * -1.0);
			n.yz = turn(n.yz, -a);
		} else if (part == 3) {
			VERTEX.yz = vec2(1.52, 0.0) + turn(VERTEX.yz - vec2(1.52, 0.0), pitch * 0.7);
		} else if (part == 4) {
			VERTEX.yz += raise * vec2(0.50, 0.02);
			VERTEX.yz = vec2(1.52, 0.0) + turn(VERTEX.yz - vec2(1.52, 0.0), pitch * 0.7 * raise);
		}
		VERTEX.z -= (VERTEX.y - 0.85) * 0.16 * walk; // leaning into the run
		VERTEX.y += abs(sin(stride * TAU)) * 0.05 * walk - low * 0.46;
	}
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	n = normalize(mat3(MODEL_MATRIX) * n);
	vec3 baked = textureLod(light_map, park_uv(world.xz), 0.0).rgb;
	vec3 to_vertex = world - CAMERA_POSITION_WORLD;
	vec3 albedo = pow(COLOR.rgb, vec3(2.2)) * (COLOR.a < 0.5 ? tint : vec3(1.0));
	float sun_vis = baked.r * 0.85 + 0.15;
	v_color = shade(albedo, n, to_vertex, sun_vis, sky_open(baked.g), 0.10);
	float rim = pow(1.0 - abs(dot(normalize(to_vertex), n)), 3.0) * max(dot(normalize(to_vertex), atm_sun_dir) + 0.4, 0.0);
	v_color += atm_sun_color * rim * 0.22 * sun_vis;
	if (atm_flash.w > 0.0) { v_color += flash_light(albedo, n, world); }
	v_haze = haze(to_vertex);
}

void fragment() {
	ALBEDO = mix(v_color, v_haze.rgb, v_haze.a);
}
