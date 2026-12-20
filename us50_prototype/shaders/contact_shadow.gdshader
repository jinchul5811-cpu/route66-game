// 발밑 접지 그림자: 바닥에 곱하는 도트 타원 (안쪽 진하게, 바깥 한 단 옅게). 해 그림자와 별개로 늘 발이 땅에 붙어 보이게.
shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec2 px = vec2(24.0, 8.0);      // 타원 크기 (화면 도트)
uniform float inner = 0.6;
uniform float outer = 0.8;
global uniform float sprite_shade;
void fragment() {
	vec2 q = (floor(UV * px) + 0.5) / px * 2.0 - 1.0;   // 도트 단위로 계단지게
	float r = dot(q, q);
	if (r > 1.0) discard;
	float k = r < 0.45 ? inner : outer;
	// 한낮(해 그림자가 짧고 진함)엔 조금 약하게, 밤·실내엔 그대로
	ALBEDO = vec3(pow(mix(k, 1.0, 0.25 * clamp(sprite_shade - 0.6, 0.0, 1.0)), 2.2));   // 선형 색 공간 보정
}
