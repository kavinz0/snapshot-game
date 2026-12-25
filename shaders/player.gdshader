shader_type spatial;
// Another photographer. Walking, crouching and raising the camera all happen here, so one player is
// one draw call and costs the processor nothing.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/atmosphere.gdshaderinc"

uniform sampler2D light_map : filter_linear, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
// What these mean and how they change is up to RemotePlayer.animate().
uniform float stride = 0.0; // the left leg's cycle in turns, two steps each
uniform vec2 way = vec2(0.0, 1.0);
uniform float swing = 0.0;
uniform float walk = 0.0;
uniform float hop = 0.0;
uniform vec2 lean = vec2(0.0);
uniform float raise = 0.0;  // 1: looking through the camera
uniform float low = 0.0;    // 1: crouching
uniform float slide = 0.0;
uniform float air = 0.0;
uniform float breath = 0.0; // -1 to 1
uniform float twist = 0.0;  // how far the head is turned away from the body, to the left
uniform float pitch = 0.0;  // where the head looks, up is positive

varying vec3 v_color;
varying vec4 v_haze;

const float HIP = 0.88; // Gait.LEG

// Turns (y, z) so that a leg or an arm hanging down swings forward, which is -z.
vec2 turn(vec2 p, float a) { return vec2(p.x * cos(a) - p.y * sin(a), p.x * sin(a) + p.y * cos(a)); }

// Where a leg is, from 1 in front to -1 behind. On the ground it moves back as evenly as the ground
// does, so the foot stays where it was set down; then it swings forward again.
float leg_at(float t) { return t < 0.5 ? 1.0 - 4.0 * t : -cos((t - 0.5) * TAU); }

void vertex() {
	int part = int(UV.x + 0.5);
	vec3 n = NORMAL;
	float on_ground = 1.0 - air;
	float both = 1.0 - 2.0 * fract(stride * 2.0); // the leg that stands
	float height = -HIP * (1.0 - cos(swing * both)) * on_ground + hop * both * both;
	float crouch = max(low, slide);
	height -= crouch * 0.46 + slide * 0.12;
	vec2 shift = lean + vec2(breath * 0.010, slide * -0.55); // the weight goes from one leg to the other
	if (part == 1) {
		float t = fract(stride + UV.y);
		float down = clamp((HIP - VERTEX.y) / HIP, 0.0, 1.0);
		float up = t < 0.5 ? 0.0 : sin((t - 0.5) * TAU); // the foot in the air
		float a = mix(leg_at(t) * swing, (UV.y - 0.25) * -2.2, air);
		float ahead = a * way.y + slide * (1.15 - UV.y * 0.5);
		float aside = a * way.x;
		VERTEX.yz = vec2(HIP, 0.0) + turn(VERTEX.yz - vec2(HIP, 0.0), ahead);
		VERTEX.yx = vec2(HIP, VERTEX.x) + turn(vec2(VERTEX.y - HIP, 0.0), -aside);
		VERTEX.yz += vec2(0.20, 0.16) * (up * walk + air * 0.8) * down * down; // the knee bends
		VERTEX.z -= low * (1.0 - slide) * 0.30 * sin(down * PI);
		VERTEX.y += height * (1.0 - down) + hop * both * both * down;
		VERTEX.xz += vec2(shift.x, -shift.y) * (1.0 - down) * 0.4;
	} else {
		if (part == 2) {
			vec2 hinge = vec2(1.38, 0.0);
			float reach = max(hinge.x - VERTEX.y, 0.0);
			VERTEX.y += raise * reach * 0.30; // a bent elbow, seen from outside
			VERTEX.x -= raise * reach * 0.36 * sign(VERTEX.x);
			VERTEX.x += (air * 0.45 + slide * 0.3) * (1.0 - raise) * reach * sign(VERTEX.x);
			float arm = -cos((stride + UV.y) * TAU) * swing * 0.75 * way.y;
			float a = mix(arm + walk * 0.25 + air * 0.4 + breath * 0.02, 1.95, raise);
			VERTEX.yz = hinge + turn(VERTEX.yz - hinge, a);
			n.yz = turn(n.yz, a);
		} else if (part == 3 || part == 4) {
			float with_head = part == 3 ? 1.0 : raise;
			VERTEX.yz += part == 4 ? raise * vec2(0.50, 0.02) : vec2(0.0);
			VERTEX.yz = vec2(1.52, 0.0) + turn(VERTEX.yz - vec2(1.52, 0.0), pitch * 0.7 * with_head);
			VERTEX.zx = turn(VERTEX.zx, twist * with_head);
			n.zx = turn(n.zx, twist * with_head);
		}
		float over = max(VERTEX.y - 0.80, 0.0);
		VERTEX.y += height + breath * 0.007 * smoothstep(0.9, 1.35, VERTEX.y);
		VERTEX.xz += vec2(shift.x, -shift.y) * (over + 0.4);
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
