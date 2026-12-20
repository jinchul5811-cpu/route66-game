// 주인공 그림자 전용 판: 스프라이트 실루엣 그대로 그림자를 드리운다 (화면엔 안 그림, SHADOWS_ONLY).
// 그림자 패스에선 VIEW_MATRIX가 빛의 시점이라, Y축만 빛 쪽으로 돌려 세우면
// 해가 어느 방향에 있든 몸 폭 그대로의 그림자가 땅에 눕는다.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

uniform sampler2D sheet : source_color, filter_nearest;
uniform float y_scale = 0.8;   // 실제 키(박스 몸 높이)에 맞춘 그림자 길이

void vertex() {
	vec3 right = vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z);
	if (length(right) < 0.01) right = vec3(1.0, 0.0, 0.0);
	right = normalize(right);
	vec3 fwd = vec3(-right.z, 0.0, right.x);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right, 0.0), vec4(0.0, y_scale, 0.0, 0.0), vec4(fwd, 0.0), MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	if (texture(sheet, UV).a < 0.5) discard;
	ALBEDO = vec3(0.0);
}
