// 모래에 스민 피 (sprites/fx/blood_pool.png): 바닥 색에 곱해서(blend_mul) 낮·밤·모래 무늬를 그대로 따른다.
// R = 번지는 순서, G = 진하기, A = 마스크. spread가 커지며 가운데부터 도트 단위로 번져 나간다.
shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D atlas : filter_nearest;
uniform float cells = 4.0;
instance uniform float cell = 0.0;
instance uniform float spread = 1.0;     // 0~1: 얼마나 번졌나
instance uniform float strength = 1.0;   // 1 = 진함, 0 = 사라짐

void fragment() {
	vec2 uv = vec2((cell + clamp(UV.x, 0.001, 0.999)) / cells, clamp(UV.y, 0.001, 0.999));
	vec4 t = texture(atlas, uv);
	if (t.a < 0.5 || t.r > spread || strength < 0.02) discard;
	// 진하기 단계: 웅덩이 / 스민 곳 / 가장자리 / 튄 방울
	vec3 c = t.g > 0.9 ? vec3(0.34, 0.08, 0.07)
		: t.g > 0.6 ? vec3(0.52, 0.17, 0.11)
		: t.g > 0.4 ? vec3(0.74, 0.47, 0.37)
		: vec3(0.45, 0.12, 0.09);
	ALBEDO = pow(mix(vec3(1.0), c, strength), vec3(2.2));
}
