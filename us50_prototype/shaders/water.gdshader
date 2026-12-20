shader_type spatial;
// 오아시스 물: 가장자리는 얕은 청록, 가운데로 갈수록 깊고 어두운 색(물속 깊이 안개),
// 잔물결 노멀 + 낮은 거칠기로 화면 공간 반사(SSR)와 햇빛 반짝임을 받는다.
render_mode specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.36, 0.62, 0.55, 1.0);
uniform vec4 deep_color : source_color = vec4(0.03, 0.16, 0.22, 1.0);
uniform vec4 foam_color : source_color = vec4(0.85, 0.82, 0.7, 1.0);
uniform vec2 radius = vec2(4.0, 5.6);   // 연못 반지름 (x, z)
uniform float wave_strength = 0.35;
uniform float pixel_steps = 6.0;        // 깊이 색을 계단식으로 (도트 느낌)

varying vec3 lp;
varying vec3 wp;

void vertex() {
	lp = VERTEX;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float wave(vec2 p, float t) {
	return sin(p.x * 2.1 + t * 1.3) * 0.5 + sin(p.y * 2.7 - t * 1.1) * 0.35 + sin((p.x + p.y) * 4.3 + t * 2.0) * 0.15;
}

void fragment() {
	float r = length(lp.xz / radius);
	float depth = clamp(1.0 - r, 0.0, 1.0);
	depth = floor(pow(depth, 0.6) * pixel_steps) / pixel_steps;
	vec3 col = mix(shallow_color.rgb, deep_color.rgb, depth);
	float foam = step(0.9, r) * (0.6 + 0.4 * sin(TIME * 2.0 + atan(lp.z, lp.x) * 9.0));
	col = mix(col, foam_color.rgb, clamp(foam, 0.0, 1.0) * 0.7);
	// 잔물결 노멀 (월드 좌표 기준, 저해상도라 자연히 도트처럼 보인다)
	vec2 p = floor(wp.xz * 8.0) / 8.0;
	float t = TIME;
	float e = 0.12;
	float h = wave(p, t);
	float hx = wave(p + vec2(e, 0.0), t);
	float hz = wave(p + vec2(0.0, e), t);
	vec3 n = normalize(vec3((h - hx) * wave_strength, 1.0, (h - hz) * wave_strength));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = mix(0.12, 0.02, depth);
	METALLIC = 0.0;
	SPECULAR = 0.9;
}
