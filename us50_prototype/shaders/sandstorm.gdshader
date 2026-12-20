shader_type canvas_item;
// 저해상도 화면 위에 그리는 모래바람 막. 픽셀 단위로 계산해 도트 질감을 유지한다.

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float brightness = 1.0;
uniform vec4 sand_color : source_color = vec4(0.80, 0.62, 0.42, 1.0);
uniform vec2 wind = vec2(1.0, 0.15);
uniform vec2 cam_offset = vec2(0.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 px = floor(FRAGCOORD.xy) + floor(cam_offset);
	float t = TIME;
	float n = noise(px / 56.0 - wind * t * 1.6) * 0.6 + noise(px / 13.0 - wind * t * 5.0) * 0.4;
	float streak = step(0.992, hash(floor(vec2((px.x - t * 220.0) / 7.0, px.y))));
	float a = intensity * (0.35 + 0.5 * n) + streak * intensity * 0.6;
	a = floor(a * 8.0) / 8.0;  // 투명도도 계단식으로
	COLOR = vec4(sand_color.rgb * brightness, clamp(a, 0.0, 0.92));
}
