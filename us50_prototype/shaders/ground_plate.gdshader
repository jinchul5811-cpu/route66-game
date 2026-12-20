// 얇은 바닥판(주유소 콘크리트, 주차장, 오아시스 풀밭 등): 텍스처 + 가장자리 전환.
// 판의 테두리를 텍셀 단위로 들쭉날쭉하게 지워 아래 모래가 보이게 하고, 가장자리엔 모래 먼지를 얹는다.
shader_type spatial;
#include "res://shaders/ground_noise.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;
uniform bool has_tex = true;
uniform vec4 tint : source_color = vec4(1.0);
uniform float tex_world = 7.08;         // 텍스처 한 장의 월드 크기
uniform int shape = 0;                  // 0 = 네모판 (half_xz), 1 = 원판 (radius)
uniform vec2 half_xz = vec2(1.0);
uniform float radius = 1.0;
uniform float edge_width = 0.5;
uniform vec4 sand_col : source_color = vec4(0.77, 0.61, 0.43, 1.0);
varying vec3 wp;
varying vec3 lp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lp = VERTEX;
}
void fragment() {
	vec3 c = has_tex ? texture(albedo_tex, wp.xz / tex_world).rgb : vec3(1.0);
	c *= tint.rgb;
	float d = shape == 0 ? min(half_xz.x - abs(lp.x), half_xz.y - abs(lp.z)) : radius - length(lp.xz);
	float e = ragged_edge(wp, d, edge_width);
	if (e <= 0.0) discard;
	c = mix(sand_col.rgb, c, e);
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
