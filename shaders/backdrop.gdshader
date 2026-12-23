shader_type canvas_item;
// One picture of a map that seems alive: water ripples, leaves sway, near things drift a little more
// than far ones. Two texture reads for the whole screen instead of drawing the park.

uniform sampler2D parts : filter_linear, repeat_disable; // red water, green nearness, blue leaves
uniform float moving = 1.0;
uniform float left = 0.86; // how dark the side with the text is
uniform float low = 0.55;  // and the bottom
uniform float dim = 0.0;

void fragment() {
	float t = TIME * moving;
	vec2 uv = (UV - 0.5) * 0.975 + 0.5;
	vec3 p = texture(parts, uv).rgb;
	uv += vec2(sin(t * 0.15), 0.35 * cos(t * 0.12)) * (0.0012 + 0.0065 * p.g);
	uv.x += p.b * (0.0004 + 0.0030 * p.g) * sin(t * 1.25 + UV.x * 34.0 + UV.y * 11.0);
	float close = smoothstep(0.46, 0.74, UV.y);
	uv += p.r * (0.0006 + 0.0034 * close) * vec2(sin(UV.y * mix(420.0, 120.0, close) + t * 1.7), 0.5 * sin(UV.x * 48.0 + t * 1.2));
	vec3 c = texture(TEXTURE, uv).rgb;
	float side = left * (1.0 - smoothstep(0.02, 0.60, SCREEN_UV.x));
	float bottom = low * smoothstep(0.55, 1.0, SCREEN_UV.y);
	float dark = 1.0 - (1.0 - side) * (1.0 - bottom) * (1.0 - dim);
	COLOR = vec4(mix(c, vec3(0.030, 0.034, 0.042), dark), COLOR.a);
}
