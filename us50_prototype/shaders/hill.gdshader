// v71: 모래 언덕. 땅(terrain_atlas)과 같은 모래 그림을 월드 xz로 깔고,
// 빛은 땅과 똑같이 받되(법선 = 위) 언덕 경사만큼 해 쪽/반대쪽 명암을 4단계로 계단지게(4×4 디더) 얹는다.
// 높이 0.6m마다 1픽셀 등고선을 옅게 그어 '단(레벨)'이 읽히게 한다.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform sampler2D atlas : source_color, filter_nearest, repeat_enable;
uniform float variants = 4.0;
uniform float tile_world = 7.08;
uniform vec4 tint : source_color = vec4(1.0);
uniform float macro = 0.07;
uniform float seed = 0.0;
uniform float slope_light = 2.6;
uniform float contour = 0.6;
global uniform vec3 prop_to_sun;
varying vec3 wp;
varying vec3 wn;

float hash(vec2 p) { return fract(sin(dot(p + seed, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float bayer4(vec2 c) {
	int x = int(mod(c.x, 4.0));
	int y = int(mod(c.y, 4.0));
	const float m[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[x + y * 4] + 0.5) / 16.0;
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	if (wp.y < 0.004) discard;
	vec2 q = wp.xz / tile_world;
	vec2 cell = floor(q);
	float v = min(floor(hash(cell) * variants), variants - 1.0);
	vec3 c = texture(atlas, vec2((fract(q.x) + v) / variants, fract(q.y))).rgb;
	vec2 px = floor(wp.xz / 0.0277) * 0.0277;
	float m = vnoise(px / 9.0) * 0.6 + vnoise(px / 23.0) * 0.4;
	c *= 1.0 + (m - 0.5) * 2.0 * macro;
	// 경사 명암: 평평한 땅과 비교해 해 쪽 면은 밝게, 반대쪽은 어둡게 (계단 + 디더)
	vec3 sun = normalize(prop_to_sun);
	float k = (dot(normalize(wn), sun) - sun.y) * slope_light;
	float t = clamp(k * 2.0 + 2.0 + (bayer4(FRAGCOORD.xy) - 0.5) * 0.9, 0.0, 3.999);
	int si = int(t);
	float sh = si == 0 ? 0.72 : (si == 1 ? 0.86 : (si == 2 ? 1.0 : 1.1));
	c *= sh;
	// 등고선
	float fw = max(fwidth(wp.y), 1e-4);
	if (wp.y > contour * 0.5 && mod(wp.y, contour) < fw * 0.9) c *= 0.8;
	ALBEDO = c * tint.rgb;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 1.0;
}
