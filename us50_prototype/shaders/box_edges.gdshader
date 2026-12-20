// 박스 모서리 선: 같은 상자를 한 번 더 그리면서 면이 만나는 모서리 1텍셀만 어둡게, 나머지는 버린다.
// (윗면 앞모서리처럼 실루엣이 아닌 꺾인 선도 그려져서 도트 그림 느낌이 난다)
shader_type spatial;
render_mode depth_draw_never, shadows_disabled;   // 빛을 받는다: 밤엔 같이 어두워짐
uniform float width = 0.0277;
uniform vec4 line_color : source_color = vec4(0.05, 0.035, 0.03, 1.0);
instance uniform vec3 half_size = vec3(0.5);
instance uniform float fade = 1.0;
varying vec3 lp;
void vertex() {
	lp = VERTEX;
}
void fragment() {
	if (fade < 0.99) discard;
	vec3 d = half_size - abs(lp);              // 각 축에서 면까지 거리
	int near = int(d.x < width) + int(d.y < width) + int(d.z < width);
	if (near < 2) discard;
	ALBEDO = line_color.rgb;
	ROUGHNESS = 1.0;
	ALPHA = 0.85;
}
