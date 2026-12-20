// 바닥(모래·도로) 타일: 아틀라스(가로로 이어 붙인 변형 N장)에서 월드 칸마다 무작위로 한 장을 고른다.
// 모든 변형은 가장자리 띠를 공유해 이음매가 맞는다. 큰 얼룩 명암으로 반복 티를 한 번 더 지운다.
shader_type spatial;
uniform sampler2D atlas : source_color, filter_nearest, repeat_enable;
uniform float variants = 4.0;
uniform float tile_world = 7.08;           // 타일 한 장의 월드 크기 (타일 px × 텍셀)
uniform vec4 tint : source_color = vec4(1.0);
uniform float macro = 0.07;                // 큰 얼룩 명암 세기
uniform float seed = 0.0;
// 도로 전용: 출발점(decay_origin_x)에서 멀수록 더 망가진 변형(아틀라스 뒤쪽)이 많이 나온다. 0이면 고르게.
uniform float decay_span = 0.0;
uniform float decay_origin_x = 6.0;
// 도로 전용: 모래폭풍 뒤 도로 위에 쌓인 모래 (main.gd가 전역 road_sand로 0~1을 준다)
uniform bool is_road = false;
uniform float road_center_z = 10.607;
uniform float road_half_w = 4.95;
uniform float edge_width = 0.3;   // 가장자리 전환 폭(m)
uniform vec4 sand_col : source_color = vec4(0.77, 0.61, 0.43, 1.0);
global uniform float road_sand;
// v67: 균열 가장자리. rim_rect 안에서는 rim_mask(1 = 땅)가 0인 곳을 잘라내고, 밖에서는 rim_gap x 범위를 잘라낸다
uniform bool rim_on = false;
uniform sampler2D rim_mask : filter_nearest;
uniform vec4 rim_rect = vec4(0.0);
uniform vec2 rim_gap = vec2(80.0, 116.0);
varying vec3 wp;

// 정수 해시: footprints.gd의 road_sand_at()과 똑같이 계산해서 발자국이 모래 위에만 찍히게
#include "res://shaders/ground_noise.gdshaderinc"

float hash(vec2 p) { return fract(sin(dot(p + seed, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	if (rim_on) {
		vec2 mu = (wp.xz - rim_rect.xy) / (rim_rect.zw - rim_rect.xy);
		if (all(greaterThanEqual(mu, vec2(0.0))) && all(lessThan(mu, vec2(1.0)))) {
			if (texture(rim_mask, mu).r < 0.5) discard;
		} else if (wp.x > rim_gap.x && wp.x < rim_gap.y) {
			discard;
		}
	}
	vec2 q = wp.xz / tile_world;
	vec2 cell = floor(q);
	float r = hash(cell);
	if (decay_span > 0.0) {
		float wear = clamp(abs(cell.x * tile_world + tile_world * 0.5 - decay_origin_x) / decay_span, 0.0, 1.0);
		r = pow(r, mix(2.6, 0.5, wear));   // 가까우면 앞쪽(멀쩡한) 변형, 멀면 뒤쪽(부서진) 변형
	}
	float v = min(floor(r * variants), variants - 1.0);
	vec2 uv = vec2((fract(q.x) + v) / variants, fract(q.y));
	vec3 c = texture(atlas, uv).rgb;
	// 큰 얼룩: 10~30m 크기의 부드러운 밝기 차 (텍셀 단위로 계단지게 해서 도트 느낌 유지)
	vec2 px = floor(wp.xz / 0.0277) * 0.0277;
	float m = vnoise(px / 9.0) * 0.6 + vnoise(px / 23.0) * 0.4;
	c *= 1.0 + (m - 0.5) * 2.0 * macro;
	if (is_road && road_sand > 0.001) {
		vec2 tp = floor(wp.xz / 0.0277) * 0.0277;   // 텍셀 단위로 계단지게
		float n = inoise(tp / 2.5) * 0.65 + inoise(tp / 0.9) * 0.35;
		float edge = smoothstep(0.35, 1.0, abs(tp.y - road_center_z) / road_half_w);
		float cover = n + edge * 0.45;
		float th = 1.25 - 0.62 * road_sand;
		ivec2 bp = ivec2(floor(wp.xz / 0.0277)) & ivec2(3);
		float bay = float((bp.x * 3 + bp.y * 2) % 4) / 4.0 - 0.375;
		if (cover + bay * 0.06 > th) {
			float rip = step(0.6, fract(tp.x * 1.3 + n * 4.0));
			c = sand_col.rgb * (0.9 + 0.12 * rip) * (1.0 + (n - 0.5) * 0.2);
		} else if (cover > th - 0.05) {
			c = mix(c, sand_col.rgb, 0.45);   // 모래 가장자리: 아스팔트가 비침
		}
	}
	if (is_road) {   // 도로 가장자리: 모래와 맞닿는 선을 도트 단위로 들쭉날쭉하게 (모래가 번져 올라온 것처럼)
		float e = ragged_edge(wp, road_half_w - abs(wp.z - road_center_z), edge_width);
		if (e <= 0.0) discard;
		c = mix(sand_col.rgb, c, e);
	}
	ALBEDO = c * tint.rgb;
	ROUGHNESS = 1.0;
}
