// v63: 메사 도트 스프라이트 — prop_sprite에 '해 방향 명암'을 더한 것.
//  색 그림(조명 없음)과 법선 그림(블렌더에서 구움)을 읽어, 지금 해·달 방향으로 4단계 명암 + 4×4 디더를 넣고
//  CIE Lab에서 가장 가까운 팔레트 색(굽을 때 뽑은 14색)으로 바꾼다. 그래서 아침엔 동쪽 면, 저녁엔 서쪽 면이 밝다.
// (아래는 v57 설명) 바위·주유기 2D 도트 스프라이트. 주인공처럼 '세운 판'(Y축만 카메라를 향함)에 그린다.
// 판은 물체 앞쪽(카메라 쪽) 바닥 모서리에 서 있어서, 뒤로 지나가는 주인공은 가려지고 앞에선 앞에 그려진다.
// 빛: 맵 바닥과 같은 식 (환경광 + 해·달 × 바닥이 받는 만큼, 구름 그늘). 손전등·주인공 주변 빛은 실제 조명으로 받는다.
// 그림자는 숨긴 복셀/박스 모델(그림자 전용)이 그대로 드리운다. 검정 외곽선은 검정 그대로 남는다(0 × 빛 = 0).
// v73: 컨셉 그림처럼 옆면에 가는 지층 결·세로 침식 골, 윗면에 점묘를 얹는다 (팔레트로 끊기 전에 밝기 곱하기).
//  스프라이트 1px = 화면 2px. 끄기: detail_fine = 0 (실행 인자 --nofine)
shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, depth_draw_opaque, diffuse_lambert, specular_disabled;

uniform sampler2D atlas : source_color, filter_nearest;
uniform sampler2D normal_atlas : filter_nearest;
uniform int pal_count = 14;
uniform vec3 pal_lab[16];
uniform vec3 pal_lin[16];
uniform vec4 steps = vec4(0.5, 0.7, 0.88, 1.0);
uniform float dither = 0.10;
uniform float fill = 0.30;
uniform vec2 atlas_px = vec2(1024.0, 1024.0);
instance uniform vec4 region = vec4(0.0, 0.0, 32.0, 32.0);   // 아틀라스 안의 칸 (px)
instance uniform float ground_px = 30.0;   // 칸 위에서 바닥선까지 (px)
instance uniform float alpha = 1.0;        // 가림 처리 (디더로 구멍)
instance uniform float shade = -1.0;       // 0~1이면 이 값으로 그늘 (CPU 계산: 차양 밑 주유기). -1이면 구름만
instance uniform float flip = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0);   // v58: 소품 색 쪽으로 (바위마다 붉은·회색 차이)
uniform float desat = 0.26;
uniform float value = 0.88;
uniform float detail_fine = 1.0;  // 밝기 (모래보다 살짝 어둡게 해서 바위가 바닥에서 떠 보이지 않게)

global uniform float prop_px;          // 화면 1픽셀의 월드 크기
global uniform float prop_y_scale;     // 1 / cos(카메라 기울기)
global uniform vec4 prop_cloud;        // xy 구름 오프셋, z 덮인 비율(0 = 없음), w 노이즈 한 장 크기(m)
global uniform vec3 prop_to_sun;       // 해(밤엔 달) 쪽 방향
global uniform sampler2D prop_cloud_tex : filter_nearest, repeat_enable;

varying flat float v_sh;
varying vec3 v_up;

const float CLOUD_H = 24.0;

void vertex() {
	vec3 right = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 fwd = vec3(-right.z, 0.0, right.x);
	vec3 org = MODEL_MATRIX[3].xyz;
	float w = region.z * prop_px;
	float h = region.w * prop_px * prop_y_scale;
	float below = (region.w - ground_px) * prop_px * prop_y_scale;
	// QuadMesh: x -0.5~0.5, y -0.5~0.5 (UV y는 위가 0)
	vec3 wp = org + right * (VERTEX.x * w) + vec3(0.0, (VERTEX.y + 0.5) * h - below, 0.0);
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(fwd, 0.0)).xyz);
	v_up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec2 uv = UV;
	if (flip > 0.5) uv.x = 1.0 - uv.x;
	UV = (region.xy + uv * region.zw) / atlas_px;
	// 구름 그늘: 바닥 점에서 해 쪽으로 구름판까지 올라가 노이즈를 본다 (main.cloud_at과 같은 계산)
	float sh = 0.0;
	if (prop_cloud.z > 0.01) {
		vec3 p = org + vec3(0.0, 1.0, 0.0);
		float k = (CLOUD_H - p.y) / max(prop_to_sun.y, 0.08);
		vec2 xz = p.xz + prop_to_sun.xz * k;
		float n = textureLod(prop_cloud_tex, (xz + prop_cloud.xy) / prop_cloud.w, 0.0).r;
		float th = mix(0.72, 0.30, prop_cloud.z);
		sh = smoothstep(th - 0.035, th + 0.035, n);
	}
	if (shade >= 0.0) sh = max(sh, shade);
	v_sh = sh;
}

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

// v73: 스프라이트 안 좌표(px)와 법선으로 가는 결·침식 골·점묘
float fine_detail(vec2 sp, vec3 n) {
	float hx = floor(sp.x);
	float wob = floor((vn(hx * 0.06 + region.x) - 0.5) * 3.0);
	float yp = floor(sp.y) + wob;
	float side = 1.0 - smoothstep(0.5, 0.8, abs(n.y));
	float m = 1.0;
	float layer = floor(yp / 9.0);
	float t = 1.0 - fract(yp / 9.0);                         // 큰 층 안에서 아래 0 ~ 위 1
	float r = h11(floor(yp / 2.0) * 1.7 + region.y);
	m *= mix(1.0, 0.86 + 0.24 * r, side);                    // 가는 결 (2px = 화면 4px)
	if (mod(yp, 9.0) > 7.5 && h11(layer + 4.2) > 0.3) m *= mix(1.0, 0.66, side);   // 층 사이 틈
	float g = vn(hx * 0.38 + h11(layer + region.x) * 97.0) * 0.75 + vn(hx * 1.1 + layer * 13.0) * 0.25;
	float deep = 0.5 + 0.5 * (1.0 - t);
	float gm = 1.0;
	if (g < 0.30) gm = mix(1.0, 0.55, deep);
	else if (g < 0.40) gm = mix(1.0, 0.78, deep);
	else if (g > 0.72) gm = 1.12;
	m *= mix(1.0, gm, side);
	float top = smoothstep(0.6, 0.85, n.y);
	float s = h21(floor(sp));
	m *= mix(1.0, s < 0.08 ? 0.86 : (s > 0.95 ? 1.08 : 1.0), top);
	return mix(1.0, m * 1.06, detail_fine);
}

void fragment() {
	vec4 c = texture(atlas, UV);
	// v63: 해 방향 명암 (법선 그림은 Godot 월드 축: x 동, y 위, z 남)
	if (c.a >= 0.5 && dot(c.rgb, vec3(0.3, 0.59, 0.11)) > 0.01) {
		vec3 n = normalize(texture(normal_atlas, UV).rgb * 2.0 - 1.0);
		if (flip > 0.5) n.x = -n.x;
		c.rgb *= fine_detail(UV * atlas_px - region.xy, n);
		float ndl = clamp(dot(n, normalize(prop_to_sun)), 0.0, 1.0);
		float k = 0.50 * ndl + 0.25 * clamp(n.y, 0.0, 1.0) + fill;   // fill: 그늘 면(해 반대쪽)도 너무 묻히지 않게
		k += (bayer4(FRAGCOORD.xy) - 0.47) * dither;
		int si = clamp(int(k * 4.0), 0, 3);
		float lvl = si == 0 ? steps.x : (si == 1 ? steps.y : (si == 2 ? steps.z : steps.w));
		vec3 lit = c.rgb * lvl;
		vec3 lab = lin_to_lab(lit);
		float best = 1e9;
		vec3 q = lit;
		for (int i = 0; i < pal_count; i++) {
			vec3 d = lab - pal_lab[i];
			float e = dot(d, d);
			if (e < best) { best = e; q = pal_lin[i]; }
		}
		c.rgb = q;
	}
	if (c.a < 0.5) discard;
	if (alpha < 0.999 && alpha < bayer4(FRAGCOORD.xy)) discard;
	// 바닥선 아래 몇 줄(외곽선)은 땅에 묻히지 않게 카메라 쪽으로 살짝 당긴다
	float row = UV.y * atlas_px.y - region.y;
	float b = 0.3 * smoothstep(ground_px - 3.0, ground_px - 1.0, row);
	vec4 clip = PROJECTION_MATRIX * vec4(VERTEX.xy, VERTEX.z + b, 1.0);
	DEPTH = clip.z / clip.w;
	// 캐릭터와 같은 색 보정(채도·대비를 살짝 눌러 맵의 바랜 톤에). 검정 외곽선은 그대로.
	vec3 col = c.rgb * tint.rgb;
	float l = dot(col, vec3(0.3, 0.59, 0.11));
	if (l > 0.07) {
		vec3 g = mix(col, vec3(l), desat);
		g = mix(vec3(0.22), g, 0.92);
		g *= vec3(1.03, 0.99, 0.92) * value;
		col = g;
	}
	ALBEDO = col;
	ROUGHNESS = 1.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		// 해·달: 바닥(위를 보는 면)이 받는 만큼. 자기 그림자(숨긴 모델) 대신 구름 그늘만 계산값으로
		float ndl = max(dot(v_up, LIGHT), 0.0);
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * ndl * (1.0 - 0.85 * v_sh);
	} else {
		// 손전등·주변 빛: 판이 빛 쪽을 보든 말든 받되(양면), 그림자·감쇠는 그대로
		// 세운 판이 손전등을 정면으로 받으면 바닥보다 훨씬 밝아져 하얗게 떠 보였다: 바닥이 받는 만큼 + 판 정면 조금
		float ndl = max(dot(v_up, LIGHT), 0.0) + 0.3 * abs(dot(NORMAL, LIGHT));
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * ndl;
	}
}
