// 박스 외곽선 (픽셀 아트처럼): 상자를 1텍셀만큼 부풀려 뒷면만 어둡게 그린다 → 실루엣 테두리.
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;
uniform float width = 0.0277;          // 화면 1픽셀 (월드 단위)
uniform vec4 line_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);   // 검정: 밤에 떠 보이지 않게
instance uniform vec3 half_size = vec3(0.5);   // box_edges와 같은 순서로 선언해야 인스턴스 값 번호가 맞는다 (여기선 안 씀)
instance uniform float fade = 1.0;
void vertex() {
	VERTEX += sign(VERTEX) * width;
}
void fragment() {
	if (fade < 0.99) discard;
	ALBEDO = line_color.rgb;
}
