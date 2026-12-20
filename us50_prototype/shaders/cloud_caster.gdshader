shader_type spatial;
// v54 구름 그림자 (진짜 그림자): 하늘 높이 떠 있는 '그림자 전용' 판. 구름 모양으로 구멍이 뚫려 있어
// 해(와 달)가 이 판을 지나며 땅에 진짜 그림자를 떨군다 → 건물·차양 그림자와 명도가 똑같고,
// 이미 그림자 속인 곳은 두 번 어두워지지 않는다. 화면에는 그리지 않는다(SHADOWS_ONLY).
// 도트 느낌: 구름 좌표를 작은 칸으로 끊고 경계는 4×4 Bayer 디더로 계단지게.
render_mode unshaded, cull_disabled, shadows_disabled;

uniform sampler2D cloud_tex : filter_linear, repeat_enable;
uniform float tile_m = 96.0;
uniform vec2 offset = vec2(0.0);
uniform float coverage = 0.5;
uniform float cell = 0.11;     // 디더 칸 크기(m). 땅에선 해 각도만큼 늘어난다
varying vec3 wp;

float bayer4(vec2 c) {
	int x = int(mod(c.x, 4.0));
	int y = int(mod(c.y, 4.0));
	const float m[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[x + y * 4] + 0.5) / 16.0;
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 cp = floor(wp.xz / cell);
	vec2 q = (cp + 0.5) * cell + offset;
	float n = texture(cloud_tex, q / tile_m).r;
	float th = mix(0.72, 0.30, coverage);
	float c = smoothstep(th - 0.035, th + 0.035, n);
	if (c < bayer4(cp)) {
		discard;
	}
	ALBEDO = vec3(0.0);
}
