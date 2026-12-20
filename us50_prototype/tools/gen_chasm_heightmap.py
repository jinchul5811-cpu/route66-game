"""v67: 균열(낭떠러지) 높이맵 생성 — 서부극 협곡처럼 들쭉날쭉한 가장자리.
검정 = 균열 바닥(-22.77m), 흰색 = 땅(0m), 그 사이 회색 3단 = 층층이 내려가는 바위 턱.
위쪽 단일수록 더 깎여 들어가 협곡이 위로 넓어지고(V자), 턱이 없는 곳은 수직 절벽.
가장자리 안쪽으로 파인 곁골짜기(gully), 바닥에서 솟은 뷰트·첨탑(hoodoo)도 몇 개.
국도(z≈10.6)와 철교(z≈-26.9)가 걸리는 곳은 가장자리를 원래 선(x 80 / 116)에 고정한다.
사용: python3 tools/gen_chasm_heightmap.py maps/chasm_height.png  (그림판으로 고쳐도 된다)
"""
import sys, numpy as np
from PIL import Image

X0, X1, Z0, Z1, PX = 66.0, 130.0, -150.0, 140.0, 0.125
W, H = int((X1 - X0) / PX), int((Z1 - Z0) / PX)
xs = X0 + (np.arange(W) + 0.5) * PX
zs = Z0 + (np.arange(H) + 0.5) * PX
rng = np.random.default_rng(66)

def noise1(z, scales_amps, seed):
    r = np.random.default_rng(seed)
    out = np.zeros_like(z)
    for s, a in scales_amps:
        # 값 노이즈 (선형 보간 + smoothstep)
        n = int((Z1 - Z0) / s) + 3
        v = r.uniform(-1, 1, n)
        t = (z - Z0) / s
        i = np.floor(t).astype(int); f = t - i; f = f * f * (3 - 2 * f)
        out += a * (v[i] * (1 - f) + v[i + 1] * f)
    return out

def pin(z):
    """0 = 원래 직선에 고정, 1 = 자유"""
    road = np.clip((np.abs(z - 10.6) - 7.0) / 5.0, 0, 1)
    bridge = np.clip((np.abs(z + 26.9) - 3.2) / 4.0, 0, 1)
    return np.minimum(road, bridge)

def gully(z, centers):
    g = np.zeros_like(z)
    for c, depth, half in centers:
        u = np.clip(np.abs(z - c) / half, 0, 1)
        g = np.maximum(g, depth * np.sqrt(1 - u ** 2) * (1 - 0.25 * u))   # 둥글게 파인 곁골짜기
    return g

def side(sign, base, seed, gullies):
    """sign=+1: 서쪽 가장자리(땅은 x<base), -1: 동쪽. 각 단 경계(위→아래) 반환 (균열 쪽으로 + 방향 거리)."""
    p = pin(zs)
    top = noise1(zs, [(22, 3.0), (9, 1.8), (3.5, 1.0), (1.3, 0.5), (0.6, 0.2)], seed) - gully(zs, gullies)
    top = np.clip(top, -5.0 - gully(zs, gullies), 4.0)
    b = [top * p]                         # 맨 윗단(땅 끝) — 기준선에서 균열 쪽으로 얼마나
    for k in range(3):                    # 아래 단: 위 단보다 턱만큼 더 튀어나옴 (없으면 수직)
        ledge = np.clip(noise1(zs, [(14, 2.6), (5, 1.3), (1.7, 0.4)], seed + 10 + k) + 0.6, 0, 4.0)
        bnext = b[-1] + ledge * np.maximum(p, 0.15)
        b.append(bnext)
    return [base + sign * bb for bb in b]   # 월드 x

def ramp(d, w=0.45):
    return np.clip(d / w + 0.5, 0, 1)

west = side(+1, 80.0, 1, [(-55.0, 7.5, 6.0), (33.0, 5.5, 4.5), (-8.0, 3.0, 3.0), (-108.0, 6.5, 5.5), (88.0, 7.0, 6.0)])
east = side(-1, 116.0, 2, [(-46.0, 8.0, 6.5), (46.0, 6.0, 5.0), (-68.0, 4.0, 4.0), (-125.0, 7.0, 6.0), (105.0, 5.0, 4.5)])

X = xs[None, :]
lev = np.zeros((H, W))
for k, (bw, be) in enumerate(zip(west, east)):
    # 위에서부터 k번째 경계: 그 바깥(땅 쪽)은 단 하나 더 높다
    lev += ramp(bw[:, None] - X) + ramp(X - be[:, None])
# 경계 순서상 겹치면 최대 4
lev = np.clip(lev, 0, 4)
# 벽면에 작은 2D 요철 (단 경계가 x·z 따라 조금씩 다르게)
ZZ, XX = np.meshgrid(zs, xs, indexing="ij")

# 균열 바닥의 뷰트·첨탑 (x, z, 반지름, 단 수, 윗면 평평도)
buttes = [(95.0, -52.0, 3.2, 3), (101.5, 38.0, 4.6, 2), (88.5, 48.0, 1.5, 3), (108.0, -66.0, 2.4, 4), (97.0, -6.0, 1.3, 2), (99.0, -98.0, 5.5, 4), (92.0, 75.0, 2.0, 4), (104.0, 120.0, 4.0, 3), (96.0, -135.0, 2.2, 3)]
for bx, bz, r, n in buttes:
    ang = np.arctan2(ZZ - bz, XX - bx)
    rr = r * (1 + 0.18 * np.sin(3 * ang + bx) + 0.1 * np.sin(5 * ang + bz))
    d = np.hypot(XX - bx, ZZ - bz)
    h = np.zeros_like(d)
    for k in range(n):   # 아래 단일수록 넓게 (부스러기 비탈)
        h += ramp(rr * (1.0 + 0.35 * (n - 1 - k)) - d)
    lev = np.maximum(lev, h)

img = np.round(lev / 4 * 255).astype(np.uint8)
out = sys.argv[1] if len(sys.argv) > 1 else "maps/chasm_height.png"
Image.fromarray(img, "L").save(out)
print(out, W, H, "x0", X0, "z0", Z0, "px", PX)
