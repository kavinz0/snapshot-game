shader_type canvas_item;
// A camera that has lost its signal: fine static and slow bands inside the photo frame, hardly
// anything around it. The average brightness stays even, so nothing flickers.

uniform float strength = 0.0;
uniform float raised = 0.0;                      // 1: looking through the camera
uniform vec4 frame = vec4(0.0, 0.0, 1.0, 1.0);   // the photo on the screen, from corner to corner
uniform float moment = 0.0;
uniform bool soft = false;                       // an even veil without static

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 41.7);
}

void fragment() {
	vec2 inner = step(frame.xy, UV) * step(UV, frame.zw);
	float picture = inner.x * inner.y * raised;
	float band = 0.5 + 0.5 * sin(UV.y * 19.0 - moment * 2.2 + sin(UV.y * 7.0 + moment) * 1.4);
	float grain = 0.45;
	if (!soft) {
		vec2 cell = floor(UV / SCREEN_PIXEL_SIZE / vec2(5.0, 3.0));
		float row = hash(vec2(cell.y, 7.0));
		grain = hash(vec2(floor(cell.x * 0.5 + row * 31.0), cell.y) + floor(moment * 10.0) * 17.0);
	}
	float light = grain * 0.62 + band * 0.16;
	COLOR = vec4(mix(vec3(0.06, 0.08, 0.10), vec3(0.66, 0.78, 0.85), light), strength * mix(0.10 + 0.14 * band, 1.0, picture));
}
