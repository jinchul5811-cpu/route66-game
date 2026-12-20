// 바닥 공용: 정수 해시 노이즈 (footprints.gd의 road_sand_at()과 같은 계산) + 경계 전환.
float ihash(ivec2 c) {
	uint h = uint(c.x) * 1597334677u ^ uint(c.y) * 3812015801u;
	h = (h ^ (h >> 16u)) * 2246822519u;
	h = h ^ (h >> 13u);
	return float(h & 65535u) / 65535.0;
}
float inoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	ivec2 c = ivec2(i);
	return mix(mix(ihash(c), ihash(c + ivec2(1, 0)), f.x), mix(ihash(c + ivec2(0, 1)), ihash(c + ivec2(1, 1)), f.x), f.y);
}
// 경계 전환: d = 가장자리까지 거리(m), width = 전환 폭.
// 반환 0 = 이 판이 지워져 아래 모래가 보임, 1 = 판 그대로, 그 사이 = 모래 먼지가 얹힘(0.5~0.99)
// 텍셀(0.0277) 단위로 계단지게 해서 도트처럼 들쭉날쭉한 경계가 된다.
float ragged_edge(vec3 gpos, float d, float width) {
	vec2 tp = floor(gpos.xz / 0.0277) * 0.0277;
	float n = inoise(tp / 0.9) * 0.6 + inoise(tp / 0.3) * 0.3 + ihash(ivec2(floor(gpos.xz / 0.0277))) * 0.1;
	float cut = width * (0.15 + 0.85 * n);
	if (d < cut) return 0.0;
	if (d < cut + 0.08) return 0.5;                   // 지워진 곳 바로 옆: 모래가 얇게 덮인 한 줄
	// 안쪽으로 갈수록 먼지가 옅어진다: 부드럽게 섞지 않고 2단 + 바이어 점묘로 도트답게
	float t = (d - cut) / (width * 1.2);
	ivec2 bp = ivec2(floor(gpos.xz / 0.0277)) & ivec2(3);
	float bay = float((bp.x * 3 + bp.y * 2) % 4) / 4.0 - 0.375;
	float dust = (1.0 - t + bay * 0.35) * step(0.4, n);
	return dust > 0.6 ? 0.62 : (dust > 0.25 ? 0.82 : 1.0);
}
