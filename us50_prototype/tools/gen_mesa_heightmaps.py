"""v75: 메사 9곳을 협곡과 같은 높이맵 지형으로 만들 초안 그림을 그린다.
결과: maps/mesa<i>_height.png (검정 = 바닥, 64·128·191·255 = 1~4단) + maps/mesas_height.json (그림 왼쪽 위 월드 좌표, 1px 크기)
그림판으로 직접 고쳐도 된다 (json의 x0·z0·px는 그대로 두고 그림만).

모양: 넓고 평평한 윗면, 아래로 갈수록 넓어지는 계단 단, 가장자리는 단마다 따로 깎여 들쭉날쭉하고
가끔 깊게 파인 골(곁골짜기). 크기는 원래 메사 상자(size)를 따른다.

사용: python3 tools/gen_mesa_heightmaps.py <프로젝트 폴더>
"""
import json, math, os, re, sys
import numpy as np
from PIL import Image

ROOT = sys.argv[1]
PX = 0.5          # 그림 1px = 0.5m (협곡과 같음)
MARGIN = 3.0      # 둘레 여백 (m)

tscn = open(os.path.join(ROOT, "scenes/levels/field.tscn"), encoding="utf-8").read()
mesas = []
for i in range(9):
    m = re.search(r'\[node name="Mesa%d_0"[^\]]*\]\nposition = Vector3\(([^)]*)\)(?:.|\n)*?size = Vector3\(([^)]*)\)' % i, tscn)
    pos = [float(v) for v in m.group(1).split(",")]
    size = [float(v) for v in m.group(2).split(",")]
    mesas.append((i, pos, size))


def noise1(rng, n=6):
    """각도에 따른 매끄러운 반지름 흔들림 (여러 주파수 합)"""
    ph = rng.random(n) * 2 * math.pi
    amp = np.array([0.0, 0.10, 0.07, 0.05, 0.035, 0.025])[:n]
    fr = np.arange(n)
    return lambda a: sum(amp[k] * np.sin(fr[k] * a + ph[k]) for k in range(1, n))


meta = {}
for i, pos, size in mesas:
    rng = np.random.default_rng(1000 + i)
    a_r = size[0] * 0.5            # 가로 반지름 (m)
    b_r = size[2] * 0.5 / 1.0      # 세로 반지름 (m). 상자 깊이는 이미 √2 보정된 월드 값
    W = int(math.ceil((2 * a_r + 2 * MARGIN) / PX))
    H = int(math.ceil((2 * b_r + 2 * MARGIN) / PX))
    x0 = pos[0] - W * PX / 2
    z0 = pos[2] - H * PX / 2
    xs = x0 + (np.arange(W) + 0.5) * PX - pos[0]
    zs = z0 + (np.arange(H) + 0.5) * PX - pos[2]
    X, Z = np.meshgrid(xs, zs)
    ang = np.arctan2(Z / b_r, X / a_r)
    rad = np.sqrt((X / a_r) ** 2 + (Z / b_r) ** 2)
    n_levels = 4 if max(size[0], size[2]) >= 12 else 3
    tiers = [1.0, 0.84, 0.70, 0.56][:n_levels]
    out = np.zeros((H, W), np.float32)
    # 깊게 파인 골 몇 개 (각도·폭·깊이)
    gul = [(rng.random() * 2 * math.pi, 0.10 + rng.random() * 0.12, 0.18 + rng.random() * 0.2) for _ in range(rng.integers(2, 5))]
    for k, t in enumerate(tiers):
        nf = noise1(rng)
        r = t * (1.0 + nf(ang))
        for g_a, g_w, g_d in gul:
            d = np.angle(np.exp(1j * (ang - g_a)))
            r = r - g_d * t * np.exp(-(d / g_w) ** 2) * (0.6 + 0.4 * k / max(1, n_levels - 1))
        # 1px 단위 잔 깎임
        r = r - 0.03 * rng.random(r.shape)
        inside = rad < r
        out[inside] = (k + 1) / 4.0
    img = (np.clip(out, 0, 1) * 255).round().astype(np.uint8)
    img = np.where(img > 250, 255, np.where(img > 180, 191, np.where(img > 120, 128, np.where(img > 50, 64, 0)))).astype(np.uint8)
    name = "mesa%d_height.png" % i
    Image.fromarray(img, "L").save(os.path.join(ROOT, "maps", name))
    meta["Props/Stones/Mesa%d_0" % i] = {"map": "res://maps/" + name, "x0": round(x0, 4), "z0": round(z0, 4), "px": PX}
    print(name, img.shape, "levels", n_levels)
json.dump(meta, open(os.path.join(ROOT, "maps/mesas_height.json"), "w"), indent=1)
