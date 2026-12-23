shader_type spatial;
// The ring around a subject that is out of reach: a thin bright line and slightly greyed ground.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never;

uniform vec3 tint : source_color = vec3(1.0);
uniform float grown = 1.0;  // the ring's edge, as a share of the square it is drawn on
uniform float ground = 1.0; // how grey the inside is
uniform float line = 1.0;   // how strong the edge is

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float soft = fwidth(d) * 1.2 + 0.002;
	float inside = 1.0 - smoothstep(grown - soft, grown, d);
	float edge = inside * smoothstep(grown - 0.022 - soft * 2.0, grown - 0.022, d);
	float glow = inside * smoothstep(grown - 0.20, grown, d) * 0.22;
	float grey = inside * 0.42 * ground;
	float bright = clamp(edge * 0.85 + glow, 0.0, 1.0) * line;
	ALPHA = clamp(grey + bright, 0.0, 1.0);
	ALBEDO = mix(vec3(0.16, 0.18, 0.20), tint, bright / max(grey + bright, 0.001));
}
