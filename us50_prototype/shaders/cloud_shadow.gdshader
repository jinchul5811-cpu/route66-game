shader_type spatial;
// v52 구름 그림자: 카메라에 붙은 화면 전체 사각형. 깊이 버퍼로 화면 각 픽셀의 월드 위치를 되살리고,
// 그 점에서 해 쪽으로 올라간 구름층(노이즈 텍스처)을 찾아 그늘이면 화면을 곱해 어둡게 한다.
// 바닥·건물 벽·지붕·스프라이트가 모두 같은 구름 그늘을 받는다(높은 곳은 해 방향으로 밀려서 그늘이 비스듬히 걸침).
// 도트 느낌: 투영 좌표를 텍셀 격자에 스냅하고, 경계는 4×4 Bayer 디더로 계단지게.
render_mode unshaded, blend_mul, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform sampler2D cloud_tex : filter_linear, repeat_enable;   // 이음매 없는 구름 노이즈 (main.gd에서 생성)
uniform float strength = 0.0;            // 0이면 아무 효과 없음 (구름량 × 낮 × 실외)
uniform float coverage = 0.5;            // 구름 덮인 비율 0~1
uniform float tile_m = 150.0;            // 노이즈 한 장이 덮는 월드 크기(m)
uniform vec2 offset = vec2(0.0);         // 바람에 흘러간 거리(m)
uniform vec3 to_sun = vec3(0.0, 1.0, 0.0);
uniform vec2 px_size = vec2(0.03, 0.06); // 바닥에서 화면 1픽셀이 차지하는 월드 크기 (x, z)
uniform vec3 shade_color : source_color = vec3(0.56, 0.61, 0.76);  // 그늘 색(살짝 푸른 회색)
uniform float far_fade_begin = 50.0;
uniform float far_fade_end = 75.0;
// v52 QA: 낭떠러지(땅보다 낮은 곳)가 원경 안개에 묻혀 평평한 모래처럼 보이던 것 → 깊을수록 어둡게
uniform float abyss = 0.0;               // 0이면 끔 (실내)
uniform vec3 abyss_color : source_color = vec3(0.22, 0.15, 0.13);
uniform float abyss_top = -0.8;          // 이 높이(m)부터 어두워지기 시작
uniform float abyss_bottom = -16.0;      // 이 깊이에서 가장 어두움

float bayer4(vec2 c) {
	int x = int(mod(c.x, 4.0));
	int y = int(mod(c.y, 4.0));
	int i = x + y * 4;
	// 0..15 / 16
	const float m[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[i] + 0.5) / 16.0;
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float d = texture(depth_tex, SCREEN_UV).x;
	vec3 mulc = vec3(1.0);
	if (d > 0.000001) {
		vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
		v.xyz /= v.w;
		vec3 w = (INV_VIEW_MATRIX * vec4(v.xyz, 1.0)).xyz;
		if (abyss > 0.0 && w.y < abyss_top) {
			// 깊이 띠를 4단으로 끊고 경계는 디더 → 매끈한 그라데이션 대신 도트 느낌의 층
			float t = smoothstep(abyss_top, abyss_bottom, w.y);
			vec2 cellA = floor(vec2(w.x, w.z + w.y) / px_size);
			float steps = 4.0;
			float tq = floor(t * steps + bayer4(cellA)) / steps;
			mulc *= mix(vec3(1.0), abyss_color, clamp(tq, 0.0, 1.0) * abyss);
		}
	}
	if (strength > 0.001 && d > 0.000001) {
		vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
		v.xyz /= v.w;
		vec3 w = (INV_VIEW_MATRIX * vec4(v.xyz, 1.0)).xyz;
		// 해 방향으로 구름층까지 올라간 점의 xz (높은 물체일수록 해 쪽으로 밀림)
		vec2 p = w.xz - to_sun.xz / max(to_sun.y, 0.15) * max(w.y, 0.0);
		vec2 cell = floor(p / px_size);
		vec2 q = (cell + 0.5) * px_size + offset;
		float n = texture(cloud_tex, q / tile_m).r;
		// coverage가 클수록 문턱이 낮아져 더 많이 덮인다
		float th = mix(0.72, 0.30, coverage);
		float c = smoothstep(th - 0.035, th + 0.035, n);
		c = step(bayer4(cell), c);                // 경계 띠는 디더로 계단지게
		// 아주 어두운 곳(밤, 불 꺼진 실내 틈)은 건드리지 않는다
		vec3 sc = texture(screen_tex, SCREEN_UV).rgb;
		float luma = dot(sc, vec3(0.3, 0.55, 0.15));
		float lit = smoothstep(0.015, 0.07, luma);
		float far = 1.0 - smoothstep(far_fade_begin, far_fade_end, -v.z) * 0.7;
		// v53 QA: 어두운 바닥(아스팔트, 이미 그림자 진 곳)은 그늘을 덜 진하게 → 두 번 어두워지지 않게
		float bright = mix(0.45, 1.0, smoothstep(0.12, 0.42, luma));
		float k = c * strength * lit * far * bright;
		mulc *= mix(vec3(1.0), shade_color, k);
	}
	ALBEDO = mulc;
}
