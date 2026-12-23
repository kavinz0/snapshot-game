shader_type spatial;
// Focus blur. The browser renderer has no built-in depth of field, so this quad does it, and only
// while the camera is raised or a photo is being taken. Matches Framing.blur().
render_mode unshaded, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled, cull_disabled;

uniform sampler2D screen : source_color, hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform float focus = 10.0;
uniform float zoom = 1.0;
uniform float frame_share = 1.0; // the photo is a crop of the live view, so blur scales with it
uniform int taps = 22;

void vertex() { POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0); }

float distance_at(vec2 uv, mat4 inv) {
	vec4 v = inv * vec4(vec3(uv, texture(depth_map, uv).r) * 2.0 - 1.0, 1.0);
	return -v.z / v.w;
}

float coc(float d) {
	return min(abs(1.0 / max(d, 0.3) - 1.0 / max(focus, 0.3)) * 0.030 * zoom, 0.022) * frame_share;
}

void fragment() {
	float d = distance_at(SCREEN_UV, INV_PROJECTION_MATRIX);
	float here = coc(d);
	vec3 sum = texture(screen, SCREEN_UV).rgb;
	float total = 1.0;
	float aspect = VIEWPORT_SIZE.y / VIEWPORT_SIZE.x;
	float reach = max(here, 0.004 * frame_share);
	float spin = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453) * TAU;
	for (int i = 0; i < taps; i++) {
		float r = sqrt((float(i) + 0.5) / float(taps));
		float a = float(i) * 2.39996 + spin * 0.15;
		vec2 o = vec2(cos(a) * aspect, sin(a)) * r * reach;
		vec2 uv = SCREEN_UV + o;
		float ds = distance_at(uv, INV_PROJECTION_MATRIX);
		// A sharp neighbour in front must not smear over a blurred background.
		float w = smoothstep(r * reach * 0.6, r * reach + 0.0004, ds > d ? max(coc(ds), here) : coc(ds));
		sum += texture(screen, uv).rgb * w;
		total += w;
	}
	ALBEDO = sum / total;
}
