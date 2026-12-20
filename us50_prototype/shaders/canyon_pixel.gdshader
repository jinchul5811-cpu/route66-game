// v64: 높이맵 협곡 지형을 픽셀아트로 그린다.
//  - 지층: 월드 높이(y)로 maps/canyon_strata.png 의 띠 색을 고른다 → 협곡 어디서나 같은 높이엔 같은 지층.
//    띠 경계는 x·z에 따라 조금 물결친다. 위를 보는 면(단 윗면)은 모래 덮인 밝은 색.
//  - 표면엔 다른 바위와 같은 갈라짐 무늬(rock_detail, 1텍셀 = 1px)
//  - 명암: 면 단위 평평한 법선 × 해 방향 → 4×4 디더 → 4단계, 그 다음 CIE Lab에서 가장 가까운 팔레트 색
//  - 전체 밝기·그림자·밤은 게임 조명(바닥과 같은 식)
//  v73: 컨셉 그림처럼 촘촘하게 (화면 1픽셀 격자에 맞춘 무늬, 팔레트로 끊기 전에 곱한다)
//  - 한 지층 띠 안의 가는 결: 3~6px 두께 줄마다 밝기 조금씩, 띠 경계엔 어두운 틈 줄
//  - 옆면 세로 침식 골: 어두운 홈·밝은 능선, 띠 아래쪽일수록 깊고 띠마다 배치가 바뀜, 가끔 흘러내린 자국
//  - 윗면 모래 점묘
//  끄기: detail_fine = 0 (실행 인자 --nofine)
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform sampler2D strata : source_color, filter_nearest;
uniform float band_h = 0.62;
uniform float y_base = 0.0;   // v67: 이 높이가 맨 아래 지층 띠 (균열은 바닥 -22.77)
uniform float wobble = 0.35;
uniform vec3 top_color : source_color = vec3(0.86, 0.70, 0.50);
uniform sampler2D detail_tex : source_color, filter_nearest, repeat_enable;
uniform float detail_scale = 0.0705;
uniform float detail_mean = 0.864;
uniform float detail_amount = 0.7;
uniform vec4 steps = vec4(0.5, 0.7, 0.88, 1.0);
uniform float fill = 0.30;
uniform float detail_fine = 1.0;
uniform float texel = 0.0277;          // 화면 1픽셀의 월드 크기
uniform float dither = 0.10;
uniform int pal_count = 0;
uniform vec3 pal_lab[64];
uniform vec3 pal_lin[64];
global uniform vec3 prop_to_sun;
// v77: 주인공이 지형(메사·협곡 단) 뒤에 가려지면, 주인공 앞을 가리는 부분만 4×4 디더 구멍으로 반투명
//  xyz = 주인공 몸 가운데(월드), w = 세기 0~1 (main._update_terrain_cut가 가려졌을 때만 서서히 올림)
global uniform vec4 hero_cut;
uniform float cut_alpha = 0.35;      // 가렸을 때 남는 비율
uniform vec2 cut_radius = vec2(1.3, 1.9);   // 화면에서 주인공 둘레 구멍 크기 (가로, 세로 m)
varying vec3 v_world;

float bayer4(vec2 c) {
	int x = int(mod(c.x, 4.0));
	int y = int(mod(c.y, 4.0));
	const float m[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[x + y * 4] + 0.5) / 16.0;
}
vec3 lin_to_lab(vec3 l) {
	vec3 xyz = mat3(vec3(0.4124564, 0.2126729, 0.0193339), vec3(0.3575761, 0.7151522, 0.1191920), vec3(0.1804375, 0.0721750, 0.9503041)) * l;
	xyz /= vec3(0.95047, 1.0, 1.08883);
	vec3 f = mix(7.787 * xyz + 16.0 / 116.0, pow(max(xyz, vec3(0.0)), vec3(1.0 / 3.0)), step(vec3(0.008856), xyz));
	return vec3(116.0 * f.y - 16.0, 500.0 * (f.x - f.y), 200.0 * (f.y - f.z));
}

float h11(float n) { return fract(sin(n * 127.1 + 11.7) * 43758.5453); }
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(float x) {
	float i = floor(x);
	float f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(h11(i), h11(i + 1.0), f);
}

// v73: 가는 결·침식 골·점묘 (밝기 곱하기)
float fine_detail(vec3 wn, float wy, int bi) {
	float px_v = texel * 1.41421356;                       // 세로 1px의 월드 높이 (45° 보정)
	float hx = floor((abs(wn.x) > abs(wn.z) ? v_world.z : v_world.x) / texel);
	float yp = floor(wy / px_v);                            // 지층과 같이 물결치는 높이 (px)
	float band_px = band_h / px_v;
	float in_band = yp - floor(float(bi) * band_px);        // 띠 안에서 아래부터 몇 px
	float t = clamp(in_band / band_px, 0.0, 1.0);
	float side = 1.0 - smoothstep(0.5, 0.8, abs(wn.y));
	float m = 1.0;
	// 가는 결
	float row = floor((yp + floor((vn(hx * 0.05 + float(bi)) - 0.5) * 3.0)) / 4.0);
	float r = h11(row * 1.7 + float(bi) * 31.0);
	m *= mix(1.0, 0.84 + 0.26 * r, side);
	if (in_band < 1.0 && h11(float(bi) + 4.2) > 0.25) m *= mix(1.0, 0.60, side);   // 띠 경계 틈
	if (in_band >= band_px - 2.0 && in_band < band_px - 1.0) m *= mix(1.0, 1.16, side);   // 띠 위 밝은 테
	// 세로 침식 골
	float g = vn(hx * 0.19 + h11(float(bi)) * 97.0) * 0.75 + vn(hx * 0.63 + float(bi) * 13.0) * 0.25;
	float deep = 0.5 + 0.5 * (1.0 - t);
	float gm = 1.0;
	if (g < 0.30) gm = mix(1.0, 0.52, deep);
	else if (g < 0.40) gm = mix(1.0, 0.76, deep);
	else if (g > 0.72) gm = 1.14;
	if (h21(vec2(hx, float(bi))) > 0.92 && t < 0.6) gm *= 0.72;          // 흘러내린 자국
	m *= mix(1.0, gm, side);
	// 윗면 점묘
	float top = smoothstep(0.6, 0.85, wn.y);
	float sp = h21(floor(v_world.xz / texel));
	m *= mix(1.0, sp < 0.08 ? 0.86 : (sp > 0.95 ? 1.08 : 1.0), top);
	return mix(1.0, m * 1.07, detail_fine);
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (hero_cut.w > 0.001) {
		vec3 hv = (VIEW_MATRIX * vec4(hero_cut.xyz, 1.0)).xyz;
		if (VERTEX.z > hv.z + 0.4) {   // 주인공보다 카메라 쪽에 있는 면만
			vec2 d = (VERTEX.xy - hv.xy) / cut_radius;
			float e = 1.0 - smoothstep(0.75, 1.0, length(d));
			float a = mix(1.0, cut_alpha, hero_cut.w * e);
			if (a < 0.999 && a < bayer4(FRAGCOORD.xy)) discard;
		}
	}
	vec3 wn = normalize(cross(dFdy(v_world), dFdx(v_world)));   // 면마다 평평한 법선 (월드)
	float wy = v_world.y - y_base + wobble * (sin(v_world.x * 0.9) * 0.6 + sin(v_world.z * 1.3 + v_world.x * 0.31) * 0.4);
	int n_bands = textureSize(strata, 0).y;
	int bi = clamp(int(floor(wy / band_h)), 0, n_bands - 1);
	vec3 col = texelFetch(strata, ivec2(0, n_bands - 1 - bi), 0).rgb;
	if (wn.y > 0.75 && v_world.y - y_base > 0.05) col = mix(col, top_color, 0.65);
	vec3 an = abs(wn);
	vec2 duv = an.x > an.y && an.x > an.z ? v_world.zy : (an.y > an.z ? v_world.xz : v_world.xy);
	col *= mix(1.0, texture(detail_tex, duv * detail_scale).r / detail_mean, detail_amount);
	col *= fine_detail(wn, wy, bi);
	float ndl = clamp(dot(wn, normalize(prop_to_sun)), 0.0, 1.0);
	float k = 0.50 * ndl + 0.25 * clamp(wn.y, 0.0, 1.0) + fill + (bayer4(FRAGCOORD.xy) - 0.47) * dither;
	int si = clamp(int(k * 4.0), 0, 3);
	col *= si == 0 ? steps.x : (si == 1 ? steps.y : (si == 2 ? steps.z : steps.w));
	if (pal_count > 0) {
		vec3 lab = lin_to_lab(col);
		float best = 1e9;
		vec3 q = col;
		for (int i = 0; i < pal_count; i++) {
			vec3 d = lab - pal_lab[i];
			float e = dot(d, d);
			if (e < best) { best = e; q = pal_lin[i]; }
		}
		col = q;
	}
	ALBEDO = col;
	ROUGHNESS = 1.0;
}

void light() {
	// 해·달: 바닥이 받는 만큼(면 방향 명암은 위에서 이미 넣음) × 그림자(있다/없다)
	if (LIGHT_IS_DIRECTIONAL) {
		float up = max(dot((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, LIGHT), 0.0);
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * up * mix(0.45, 1.0, step(0.5, ATTENUATION));
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * max(dot(NORMAL, LIGHT), 0.0);
	}
}
