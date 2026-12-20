"""v64: 협곡 높이맵 초안 (사람이 그림판으로 고쳐 그리는 출발점).
흰색일수록 높다. 회색 단계 = 지층 계단: 0(바닥) / 64 / 128 / 191 / 255 (4단).
1px = 0.5m. 가로 x -62~62m, 세로 z -52(위쪽 줄)~-32m(아래쪽 줄, 카메라 쪽).
사용: python3 tools/gen_canyon_heightmap.py maps/canyon_height.png
"""
import sys, math, numpy as np
from PIL import Image
PX = 0.5
X0, X1, Z0, Z1 = -62.0, 62.0, -52.0, -32.0
W, H = int((X1 - X0) / PX), int((Z1 - Z0) / PX)
rng = np.random.default_rng(50)

def noise1(n, scale, amp, seed):
    r = np.random.default_rng(seed)
    k = np.arange(n) / scale
    out = np.zeros(n)
    for o in range(3):
        ph = r.uniform(0, 6.28, 2); f = 2 ** o
        out += np.sin(k * f * 1.7 + ph[0]) * np.cos(k * f * 0.9 + ph[1]) / f
    return out * amp

xs = X0 + (np.arange(W) + 0.5) * PX
zs = Z0 + (np.arange(H) + 0.5) * PX
img = np.zeros((H, W), np.uint8)
LEVELS = 4
for k in range(1, LEVELS + 1):
    # 단마다 앞(남쪽) 가장자리가 뒤로 물러난다 + 들쭉날쭉
    front = -34.0 - (k - 1) * 2.6 + noise1(W, 6.0, 1.1, k)
    # 길 쪽 안쪽 가장자리 (|x| > inner): 위로 갈수록 조금 물러남
    inner = 5.5 + (k - 1) * 0.9
    # 옆 골짜기(협곡 벽을 파고드는 마른 골) 몇 개
    for gx, gw, depth in ((-40, 3.0, 5.0), (-22, 2.2, 3.5), (27, 2.6, 4.5), (47, 3.5, 6.0)):
        front = front - depth * np.exp(-((xs - gx) / gw) ** 2) * (k >= 1)
    for i, x in enumerate(xs):
        e = inner + 0.6 * math.sin(x * 0.7 + k) * 0.5
        if abs(x) < e:
            continue
        rows = zs <= front[i]
        img[rows, i] = max(0, min(255, round(255 * k / LEVELS)))
Image.fromarray(img).save(sys.argv[1])
print(sys.argv[1], W, H)
