// 저해상도 게임 화면을 정수배가 아닌 비율로 키울 때 쓰는 '날카로운 쌍선형' 확대.
// 텍셀 안쪽은 한 색 그대로, 텍셀 경계 1px만 부드럽게 섞어서 픽셀 폭이 들쭉날쭉(1px·2px)해 보이지 않게 한다.
shader_type canvas_item;
uniform vec2 src_size = vec2(1122.0, 632.0);
uniform float scale = 1.714;

void fragment() {
	vec2 texel = UV * src_size;
	float region = 0.5 - 0.5 / max(scale, 1.0);
	vec2 cd = fract(texel) - 0.5;
	vec2 f = (cd - clamp(cd, -region, region)) * scale + 0.5;
	COLOR = texture(TEXTURE, (floor(texel) + f) / src_size);
}
