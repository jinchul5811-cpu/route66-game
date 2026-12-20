// 주인공 빌보드 스프라이트: 시트 텍스처 + 먼지 얼룩(dirt).
// dirt 0 = 깨끗, 1 = 모래바람에 흠뻑. 먼지는 발밑부터 위로, 텍스처 픽셀 단위 얼룩으로 번진다.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

uniform sampler2D sheet : source_color, filter_nearest;
uniform vec2 sheet_px = vec2(3936.0, 768.0);   // 시트 전체 픽셀 크기
uniform float rows = 8.0;
uniform float dirt : hint_range(0.0, 1.0) = 0.0;
uniform vec4 dust_color : source_color = vec4(0.72, 0.58, 0.42, 1.0);
uniform vec4 tint : source_color = vec4(1.0);  // 밝기(main._update_lighting가 넣음)
// v51: 캐릭터를 맵 톤에 맞추는 색 보정 (붕 떠 보이지 않게). 0 = 원본, 1 = 보정
uniform float grade : hint_range(0.0, 1.0) = 1.0;
uniform float desat = 0.24;          // 채도 빼는 양
uniform vec4 bounce_color : source_color = vec4(0.86, 0.7, 0.5, 1.0);   // 발밑 모래에서 튀는 빛

// 입체 음영: 시트와 같은 배치의 노멀맵(make_normals.py) + 빛 방향(main.gd가 전역값으로 줌).
// 밝기는 부드럽게 섞지 않고 3단(밝음·중간·그늘)으로 끊어 도트 느낌을 지킨다.
uniform sampler2D normals : filter_nearest;
uniform bool has_normals = false;
global uniform vec3 sprite_light_dir;     // 빛 쪽 방향 (월드)
global uniform float sprite_shade;        // 음영 세기 0~1
varying vec3 v_right;
varying vec3 v_fwd;
uniform float y_scale = 1.22;
uniform float depth_bias = 0.35;
uniform float feet_v = 0.84;      // 칸 안에서 발바닥 높이 (0 위 ~ 1 아래). 이보다 0.14 위부터 당김이 생긴다  // 카메라 쪽으로 살짝 당김: 발밑의 낮은 판(문턱·섬)에 발이 묻히지 않게   // 1 / cos(카메라 기울기): 세운 판이 화면에서 원래 키로 보이게

void vertex() {
	// 빌보드 대신 '세운 판': 카메라 쪽으로 눕지 않고 수직으로 선다 (Y축만 카메라를 향함).
	// 눕는 빌보드는 머리 쪽이 뒤로 기울어 바로 뒤 벽 속으로 파묻혔다. 세운 판은 실제 위치에 서 있어서
	// 앞에 있는 물체엔 가려지고 뒤의 벽엔 파묻히지 않는다. 키는 y_scale로 보정.
	vec3 right = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 fwd = vec3(-right.z, 0.0, right.x);
	v_right = right;
	v_fwd = fwd;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right, 0.0), vec4(0.0, y_scale, 0.0, 0.0), vec4(fwd, 0.0), MODEL_MATRIX[3]);
	// v51: 판 전체를 당기면 물체 바로 뒤에 붙었을 때 몸통이 물체를 뚫고 앞에 그려졌다.
	// 이제 당김은 발 근처 픽셀에만 (fragment에서 깊이를 고쳐 씀). 몸통은 실제 위치 그대로 가려진다.
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec4 c = texture(sheet, UV);
	if (c.a < 0.5) discard;
	{
		float cyb = fract(UV.y * rows);
		float b = depth_bias * smoothstep(feet_v - 0.14, feet_v - 0.03, cyb);
		vec4 clip = PROJECTION_MATRIX * vec4(VERTEX.xy, VERTEX.z + b, 1.0);
		DEPTH = clip.z / clip.w;
	}
	vec3 col = c.rgb;
	float lum0 = dot(c.rgb, vec3(0.3, 0.59, 0.11));
	if (dirt > 0.001 && lum0 > 0.07) {   // 검은 외곽선은 그대로 둬서 실루엣 유지
		vec2 px = floor(UV * sheet_px);
		float cell_y = fract(UV.y * rows);          // 0 = 칸 위, 1 = 칸 아래(발)
		// 2×2 픽셀 덩어리 얼룩 + 낱알
		float blob = hash(floor(px / 2.0));
		float grain = hash(px + 17.0);
		float reach = dirt * (0.55 + 0.9 * cell_y);  // 발 쪽이 먼저, 많이 더러워짐
		float spot = step(blob, reach * 0.9) * 0.7 + step(grain, reach * 0.35) * 0.4;
		float lum = dot(col, vec3(0.3, 0.59, 0.11));
		vec3 dusty = mix(col, vec3(lum), 0.45 * dirt);          // 색이 바램
		dusty = mix(dusty, dust_color.rgb * (0.65 + 0.5 * lum), 0.42 * dirt);  // 전체 먼지 막
		col = mix(dusty, dust_color.rgb * (0.75 + 0.35 * lum), clamp(spot, 0.0, 1.0) * 0.75);
	}
	if (has_normals && sprite_shade > 0.001) {
		vec3 nn = texture(normals, UV).rgb * 2.0 - 1.0;
		vec3 L = normalize(sprite_light_dir);
		// 해는 대개 화면 뒤쪽이라 그대로 쓰면 몸 앞면이 통째로 그늘이 된다.
		// 옆·위 성분만 살리고 앞쪽에서 살짝 비추는 빛으로 바꿔, 어느 쪽 옆구리가 밝은지가 드러나게 한다.
		float lx = dot(L, v_right);
		float sx = lx >= 0.0 ? 1.0 : -1.0;
		vec3 Ls = normalize(vec3(sx, 0.45, 0.35));     // 화면 공간 (x 오른쪽, y 위, z 화면 밖): 늘 옆·위에서 비추는 빛
		float ndl = dot(normalize(nn), Ls);
		float band = ndl > 0.7 ? 1.25 : (ndl > 0.22 ? 1.0 : (ndl > -0.2 ? 0.74 : 0.5));   // 하이라이트 · 바탕 · 중간 · 그늘
		vec3 k = vec3(band);
		if (band < 0.6) k *= vec3(0.88, 0.9, 1.08);   // 깊은 그늘은 살짝 차갑게
		k = pow(mix(vec3(1.0), k, sprite_shade), vec3(2.2));   // 색은 선형 공간이라 눈에 보이는 단계로 바꿔 곱한다
		if (lum0 > 0.07 || band < 1.0) col *= k;
	}
	if (grade > 0.0) {
		float cy = fract(UV.y * rows);
		float l = dot(col, vec3(0.3, 0.59, 0.11));
		vec3 g = mix(col, vec3(l), desat);                         // v54: 0.14 → 0.24. 채도를 더 빼서 바랜 사막 색에 맞춤
		g = mix(vec3(0.22), g, 0.9);                              // v54: 명암 대비를 10% 눌러 맵의 뿌연 톤에 맞춤 (외곽선은 아래에서 따로)
		g *= vec3(1.04, 0.99, 0.9);                               // 따뜻한 햇빛 쪽으로
		g = mix(g, g + bounce_color.rgb * 0.16, smoothstep(0.55, 0.95, cy));   // 발 쪽은 모래 반사광
		if (lum0 <= 0.07) g = col;       // v55: 검정 외곽선은 보정하지 않음 (v51~54는 짙은 갈색으로 바꿨음)
		g = mix(g, vec3(0.62, 0.52, 0.42) * l * 1.6, 0.06);       // 대기의 뿌연 기운 살짝
		col = mix(col, g, grade);
	}
	ALBEDO = col * tint.rgb;
	// v55 (사용자 요청): 검정 픽셀 외곽선은 조명·톤·그늘과 상관없이 원래의 진한 검정 그대로.
	// 그늘·해 질 녘에 몸이 어두워져도 실루엣 경계는 또렷하게 남는다. (맞았을 때 번쩍임만 예외)
	if (lum0 <= 0.07 && tint.r <= 1.2) ALBEDO = c.rgb;
}
