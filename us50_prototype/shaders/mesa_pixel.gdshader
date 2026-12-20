// v61: Tripo 메사를 픽셀아트처럼 그린다.
//  - 텍스처: 256px·12색으로 줄인 그림을 최근접으로 (부드러운 그러데이션 없음)
//  - 면마다 평평한 법선 → 각진 면 명암
//  - 명암: 해를 받는 정도를 3단계로 끊는다 (밝은 면 / 반쯤 / 그늘). 그림자도 계단으로.
//  - 그늘 면이 새까맣게 묻히지 않게 해 빛의 일부를 바닥 채움광으로 깐다
//  - 표면엔 다른 바위와 같은 갈라짐 무늬(rock_detail)를 면 방향대로 곱한다
//  - 가림 처리(주인공이 뒤로 가면 반투명)는 4×4 디더 구멍으로
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform sampler2D albedo_tex : source_color, filter_nearest;
uniform vec3 tint = vec3(1.0);
uniform float steps = 3.0;
uniform float fill = 0.28;        // 그늘 면이 받는 최소 햇빛
uniform float alpha = 1.0;
// 다른 바위·협곡과 같은 갈라짐 무늬 (v59 rock_detail, 1텍셀 = 화면 1픽셀), 월드 기준 3면 투영
uniform sampler2D detail_tex : source_color, filter_nearest, repeat_enable;
uniform float detail_scale = 0.0705;   // 1 / (512 텍셀 × 0.0277)
uniform float detail_mean = 0.864;
uniform float detail_amount = 0.8;
varying vec3 v_world;
varying vec3 v_wn;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	const float m[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[x + y * 4] + 0.5) / 16.0;
}

void fragment() {
	if (alpha < 0.999 && alpha < bayer4(FRAGCOORD.xy)) discard;
	// 면마다 법선 하나 (각진 면 명암: 매끄러운 그러데이션 대신 면 단위로 끊긴다)
	NORMAL = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	vec3 an = abs(v_wn);
	vec2 duv = an.x > an.y && an.x > an.z ? v_world.zy : (an.y > an.z ? v_world.xz : v_world.xy);
	float d = texture(detail_tex, duv * detail_scale).r / detail_mean;
	ALBEDO = texture(albedo_tex, UV).rgb * tint * mix(1.0, d, detail_amount);
	ROUGHNESS = 1.0;
}

void light() {
	float ndl = max(dot(NORMAL, LIGHT), 0.0);
	if (LIGHT_IS_DIRECTIONAL) {
		float sh = step(0.5, ATTENUATION);                       // 그림자: 있다/없다
		float lit = floor(ndl * sh * steps + 0.5) / steps;        // 3단계
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * (fill + (1.0 - fill) * lit);
	} else {
		float a = floor(ATTENUATION * ndl * 4.0 + 0.5) / 4.0;   // 손전등도 4단계
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * a;
	}
}
