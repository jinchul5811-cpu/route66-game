// v60: 텍스처 메시(Tripo 메사)용 외곽선. 법선 방향으로 화면 1픽셀만큼 부풀린 뒷면을 검게 그린다.
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, world_vertex_coords;
uniform float width = 0.0277;
uniform float push = 0.25;
uniform vec4 line_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
void vertex() {
	VERTEX += normalize(NORMAL) * width;
	// 부푼 껍데기를 카메라에서 조금 밀어내, 면 안쪽에 점선처럼 비치지 않고 테두리에서만 보이게
	vec4 v = VIEW_MATRIX * vec4(VERTEX, 1.0);
	v.z -= push;
	POSITION = PROJECTION_MATRIX * v;
}
void fragment() {
	ALBEDO = line_color.rgb;
}
