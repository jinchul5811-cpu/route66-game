// 차선·가장자리 선: 모래폭풍 뒤 도로에 모래가 쌓인 칸에선 선이 모래에 덮여 사라진다.
// 모래 판정은 terrain_atlas.gdshader의 is_road 부분과 똑같다 (같은 정수 해시).
shader_type spatial;
render_mode depth_prepass_alpha;
uniform vec4 color : source_color = vec4(0.85, 0.7, 0.25, 1.0);
uniform float road_center_z = 10.607;
uniform float road_half_w = 4.95;
uniform vec4 sand_col : source_color = vec4(0.77, 0.61, 0.43, 1.0);
global uniform float road_sand;
varying vec3 wp;

#include "res://shaders/ground_noise.gdshaderinc"
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 c = color.rgb;
	if (road_sand > 0.001) {
		vec2 tp = floor(wp.xz / 0.0277) * 0.0277;
		float n = inoise(tp / 2.5) * 0.65 + inoise(tp / 0.9) * 0.35;
		float edge = smoothstep(0.35, 1.0, abs(tp.y - road_center_z) / road_half_w);
		float cover = n + edge * 0.45;
		float th = 1.25 - 0.62 * road_sand;
		ivec2 bp = ivec2(floor(wp.xz / 0.0277)) & ivec2(3);
		float bay = float((bp.x * 3 + bp.y * 2) % 4) / 4.0 - 0.375;
		if (cover + bay * 0.06 > th) discard;           // 모래에 완전히 덮임: 아래 도로(모래)가 보인다
		if (cover > th - 0.05) c = mix(c, sand_col.rgb, 0.55);   // 가장자리: 선이 모래에 반쯤 묻힘
	}
	float e = ragged_edge(wp, road_half_w - abs(wp.z - road_center_z), 0.3);   // 도로 가장자리가 모래에 먹힌 곳은 선도 없다
	if (e <= 0.0) discard;
	c = mix(sand_col.rgb, c, e);
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
