// v70: 철길 픽셀 아트 — 수평 스택(sprite stacking). 얇은 가로 판을 높이별로 여러 장 쌓아 입체를 만들고,
// 판마다 화면 1픽셀(texel) 격자로 도트 그림을 그린다. UV2.x = 판 높이 비율(0 = 맨 아래, 1 = 맨 위),
// UV.x = 길이 방향 0~1, UV.y = 가로 -1~1 (맨 아래 판 기준).
//  kind 0 자갈 도상: 위로 갈수록 좁아지는 사다리꼴 + 들쭉날쭉한 가장자리, 2텍셀 자갈 알갱이, 아래 판일수록 어둡게.
//  kind 1 침목: 나뭇결(길이 방향 줄), 갈라짐, 끝이 깨진 모서리, 윗면 테두리 어둡게. 색은 MultiMesh 인스턴스 색.
//  kind 2 레일: 맨 위 판 = 밝은 쇠 광택(바퀴 닿는 면) + 녹 점, 아래 판 = 어두운 녹. 녹 정도는 rust.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;
uniform int kind = 0;
uniform float texel = 0.02767;
uniform vec2 size_m = vec2(0.25, 2.8284);   // 침목 크기 (길이 방향 x, 가로 z)
instance uniform float rust = 0.3;
varying vec3 wp;
varying vec3 icol;

float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	icol = COLOR.rgb;
}

void fragment() {
	float f = UV2.x;
	float sl = floor(f * 15.0 + 0.5);   // 판 번호 (난수 씨앗)
	vec3 c;
	if (kind == 0) {
		vec2 tp = floor(wp.xz / texel);
		float side = UV.y > 0.0 ? 1.0 : 0.0;
		float across = abs(UV.y);
		float w = 1.0 - 0.36 * f;
		float rag = (h(vec2(floor(tp.x / 2.0), sl * 7.0 + side * 91.0)) - 0.5) * 0.07;
		if (across > w + rag) discard;
		vec2 cp = floor((tp + vec2(mod(tp.y, 2.0), 0.0)) / 2.0);   // 2텍셀 알갱이, 줄마다 엇갈림
		float s = h(cp + sl * 3.1);
		vec3 pal0 = vec3(0.30, 0.28, 0.26);
		vec3 pal1 = vec3(0.42, 0.39, 0.35);
		vec3 pal2 = vec3(0.53, 0.49, 0.43);
		vec3 pal3 = vec3(0.45, 0.33, 0.26);   // 붉은 돌
		c = s < 0.3 ? pal0 : (s < 0.62 ? pal1 : (s < 0.9 ? pal2 : pal3));
		if (h(tp + 0.37) > 0.82) c *= 0.72;   // 알갱이 사이 그늘
		// 가장자리는 모래가 섞인다
		float edge = smoothstep(w - 0.22, w, across);
		if (h(tp * 1.3 + 5.0) < edge * 0.85) c = vec3(0.72, 0.58, 0.41);
		c *= mix(0.5, 1.0, f);   // 아래 판일수록 어둡게 (옆면처럼 보임)
		if (across > w + rag - 0.035) c *= 0.8;   // 판 테두리
	} else if (kind == 1) {
		vec2 n = max(floor(size_m / texel), vec2(2.0));
		vec2 uv = vec2(UV.x, UV.y * 0.5 + 0.5);
		vec2 q = floor(uv * n);
		// 끝이 깨진 모서리
		float endd = min(q.y, n.y - 1.0 - q.y);
		if (endd < 2.0 && h(vec2(q.x, floor(q.y / 2.0)) + icol.r * 50.0) < 0.35 - endd * 0.15) discard;
		float run = floor(q.y / (3.0 + floor(h(vec2(q.x, icol.g * 31.0)) * 7.0)));
		float g = 0.82 + 0.3 * h(vec2(q.x, run) + icol.b * 17.0);
		c = icol * g;
		if (h(q + icol.r * 13.0) > 0.975) c *= 0.55;   // 갈라짐·옹이
		if (mod(q.x, 3.0) == 1.0 && h(vec2(q.x, floor(q.y / 9.0))) > 0.6) c *= 0.85;   // 결 줄
		bool rim = q.x < 1.0 || q.x > n.x - 2.0 || endd < 1.0;
		if (rim) c *= 0.62;
		c *= mix(0.55, 1.0, f) * 0.9;
	} else {
		vec2 tp = floor(wp.xz / texel);
		float sp = h(vec2(tp.x, sl));
		if (f > 0.99) {
			c = vec3(0.70, 0.68, 0.64);   // 바퀴 닿는 면
			if (sp < rust * 0.55) c = vec3(0.50, 0.32, 0.22);
			else if (sp > 0.93) c = vec3(0.88, 0.86, 0.80);
		} else {
			c = mix(vec3(0.30, 0.27, 0.25), vec3(0.42, 0.25, 0.16), rust);
			if (sp < 0.2) c *= 0.8;
			c *= mix(0.55, 0.9, f);
		}
	}
	ALBEDO = pow(c, vec3(2.2));   // 위 색은 sRGB로 적었다 → 선형으로
	ROUGHNESS = 1.0;
}
