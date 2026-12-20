// v68: 균열 바닥의 가는 강. 띠 메시(UV.x = 가로 0~1, UV.y = 흐름 방향 거리 m).
// 가운데는 깊은 청록, 가장자리는 옅은 물빛, 물가에는 젖은 모래 띠(bank). 흐름을 따라 흘러가는 도트 반짝임.
// 균열 바닥은 깊고 어두워서 하늘빛을 조금 스스로 낸다(EMISSION) — 멀리서도 물이 반짝이는 게 보이게.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform bool bank = false;
uniform vec4 deep_color : source_color = vec4(0.22, 0.56, 0.60, 1.0);
uniform vec4 edge_color : source_color = vec4(0.52, 0.80, 0.78, 1.0);
uniform vec4 sky_color : source_color = vec4(0.62, 0.80, 0.86, 1.0);
uniform vec4 wet_color : source_color = vec4(0.30, 0.22, 0.16, 1.0);
uniform float flow = 0.9;          // m/s
uniform float glint = 0.12;       // 반짝이는 칸 비율
uniform float sky_glow = 0.75;
uniform float texel = 0.0277;
varying vec3 wp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float a = abs(UV.x - 0.5) * 2.0;   // 0 = 가운데, 1 = 가장자리
	vec2 tp = floor(wp.xz / (texel * 2.0));
	float jag = hash(floor(vec2(UV.y / (texel * 3.0), UV.x > 0.5 ? 1.0 : 0.0)));
	if (bank) {
		// 젖은 모래: 가장자리로 갈수록 드문드문 (도트 디더)
		if (a > 0.55 + 0.4 * jag || hash(tp) < (a - 0.5) * 1.4) discard;
		ALBEDO = wet_color.rgb;
		ROUGHNESS = 1.0;
	} else {
		if (a > 0.86 + 0.14 * jag) discard;
		float d = a < 0.45 ? 0.0 : (a < 0.75 ? 0.5 : 1.0);   // 3단 계단
		vec3 c = mix(deep_color.rgb, edge_color.rgb, d);
		// 흐름 따라 내려가는 반짝임: 흐름 방향 좌표를 시간만큼 밀어 칸을 고른다
		vec2 g = vec2(floor((UV.y - TIME * flow) / (texel * 2.0)), floor(UV.x * 6.0));
		float h = hash(g);
		float tw = 0.5 + 0.5 * sin(TIME * 5.0 + h * 40.0);
		float s = step(1.0 - glint * tw, h) * step(a, 0.8);
		c = mix(c, vec3(1.0, 0.98, 0.9), s);
		ALBEDO = c;
		EMISSION = c * sky_glow + sky_color.rgb * s * 2.2;
		ROUGHNESS = 1.0;
	}
}
