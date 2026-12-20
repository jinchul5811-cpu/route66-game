// 모래 위 부츠 발자국: 높이맵(bootprints.png)으로 파인 곳·밀려난 테두리를 해 방향에 맞춰 밝히고 어둡게 한다.
// 바닥 색에 곱해서(blend_mul) 어떤 모래 무늬 위에서도 자연스럽다. 도트 단위로 끊어지는 3단 명암.
shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D atlas : filter_nearest;
uniform float cells = 8.0;
uniform vec2 cell_px = vec2(10.0, 14.0);
instance uniform float cell = 0.0;
instance uniform float strength = 1.0;   // 1 = 또렷, 0 = 바람에 메워짐
global uniform vec3 sprite_light_dir;
varying vec3 wx;
varying vec3 wz;

void vertex() {
	wx = normalize(MODEL_MATRIX[0].xyz);
	wz = normalize(MODEL_MATRIX[2].xyz);
}
float hgt(vec2 uv) {
	vec4 t = texture(atlas, uv);
	return t.a > 0.5 ? t.r : 0.5;
}
void fragment() {
	vec2 uv = vec2((cell + clamp(UV.x, 0.001, 0.999)) / cells, clamp(UV.y, 0.001, 0.999));
	vec4 t = texture(atlas, uv);
	if (t.a < 0.5 || strength < 0.02) discard;
	vec2 d = vec2(1.0 / (cells * cell_px.x), 1.0 / cell_px.y);
	float gx = hgt(uv + vec2(d.x, 0.0)) - hgt(uv - vec2(d.x, 0.0));
	float gy = hgt(uv + vec2(0.0, d.y)) - hgt(uv - vec2(0.0, d.y));
	vec3 n = normalize(vec3(0.0, 1.0, 0.0) - (gx * wx + gy * wz) * 3.0);
	vec3 L = normalize(sprite_light_dir);
	float diff = dot(n, L) - L.y;                 // 평지보다 빛을 더 받으면 +, 덜 받으면 -
	float k = t.g > 0.5 ? 0.8 : 1.0;              // 파인 바닥은 조금 어둡다
	k *= diff > 0.06 ? 1.12 : (diff < -0.06 ? 0.66 : 1.0);
	ALBEDO = vec3(pow(mix(1.0, k, strength), 2.2));   // 선형 색 공간이라 눈에 보이는 단계로
}
