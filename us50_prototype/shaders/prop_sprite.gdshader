// v57: 바위·주유기 2D 도트 스프라이트. 주인공처럼 '세운 판'(Y축만 카메라를 향함)에 그린다.
// 판은 물체 앞쪽(카메라 쪽) 바닥 모서리에 서 있어서, 뒤로 지나가는 주인공은 가려지고 앞에선 앞에 그려진다.
// 빛: 맵 바닥과 같은 식 (환경광 + 해·달 × 바닥이 받는 만큼, 구름 그늘). 손전등·주인공 주변 빛은 실제 조명으로 받는다.
// 그림자는 숨긴 복셀/박스 모델(그림자 전용)이 그대로 드리운다. 검정 외곽선은 검정 그대로 남는다(0 × 빛 = 0).
shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, depth_draw_opaque, diffuse_lambert, specular_disabled;

uniform sampler2D atlas : source_color, filter_nearest;
uniform vec2 atlas_px = vec2(1024.0, 1024.0);
instance uniform vec4 region = vec4(0.0, 0.0, 32.0, 32.0);   // 아틀라스 안의 칸 (px)
instance uniform float ground_px = 30.0;   // 칸 위에서 바닥선까지 (px)
instance uniform float alpha = 1.0;        // 가림 처리 (디더로 구멍)
instance uniform float shade = -1.0;       // 0~1이면 이 값으로 그늘 (CPU 계산: 차양 밑 주유기). -1이면 구름만
instance uniform float flip = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0);   // v58: 소품 색 쪽으로 (바위마다 붉은·회색 차이)
uniform float desat = 0.26;
// v72: 수직 스택(주유기 두께) — 0 맨 앞 판(그림 그대로), 1 가운데 판(외곽선 대신 바로 아래 몸통 색 → 윗면처럼 보임), 2 맨 뒤 판(외곽선 그대로)
instance uniform float layer = 0.0;
// v72: 벽·간판처럼 앞(+z)을 보는 판이면 1: 해를 바닥 대신 앞면 기준으로 받는다 (해가 화면 뒤쪽이면 그늘)
instance uniform float vertical_face = 0.0;
// v72: 불 들어오는 간판 (0~1, 깜빡임은 BoxProp이 넣음)
instance uniform float glow = 0.0;
varying vec3 v_front;
uniform float value = 0.88;  // 밝기 (모래보다 살짝 어둡게 해서 바위가 바닥에서 떠 보이지 않게)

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
	v_front = normalize((VIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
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

void fragment() {
	vec4 c = texture(atlas, UV);
	if (c.a < 0.5) discard;
	if (layer > 0.5 && layer < 1.5) {
		// 가운데 판: 보이는 건 위 가장자리(= 윗면)와 옆 가장자리(= 옆면)뿐이다.
		// 위가 2픽셀 안에 비어 있으면 윗면(밝게), 아니면 옆면(어둡게). 외곽선 칸은 안쪽 몸통 색으로 바꿔 판들이 검게 겹치지 않게.
		bool top = texture(atlas, UV - vec2(0.0, 1.0 / atlas_px.y)).a < 0.5 || texture(atlas, UV - vec2(0.0, 2.0 / atlas_px.y)).a < 0.5;
		if (dot(c.rgb, vec3(0.3, 0.59, 0.11)) <= 0.07) {
			for (int k = 1; k <= 3; k++) {
				vec4 c2 = texture(atlas, UV + vec2(0.0, float(k) / atlas_px.y));
				if (c2.a > 0.5 && dot(c2.rgb, vec3(0.3, 0.59, 0.11)) > 0.07) { c = c2; break; }
			}
		}
		c.rgb *= top ? 1.08 : 0.7;
	}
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
	if (glow > 0.001 && l > 0.07) EMISSION = col * glow * 0.9;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		// 해·달: 바닥(위를 보는 면)이 받는 만큼. 자기 그림자(숨긴 모델) 대신 구름 그늘만 계산값으로
		float ndl = max(dot(vertical_face > 0.5 ? v_front : v_up, LIGHT), 0.0);
		if (vertical_face > 0.5) ndl = 0.25 + 0.75 * ndl;   // 벽은 하늘 반사광을 조금 받는다
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * ndl * (1.0 - 0.85 * v_sh);
	} else {
		// 손전등·주변 빛: 판이 빛 쪽을 보든 말든 받되(양면), 그림자·감쇠는 그대로
		// 세운 판이 손전등을 정면으로 받으면 바닥보다 훨씬 밝아져 하얗게 떠 보였다: 바닥이 받는 만큼 + 판 정면 조금
		float ndl = max(dot(v_up, LIGHT), 0.0) + 0.3 * abs(dot(NORMAL, LIGHT));
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * ndl;
	}
}
