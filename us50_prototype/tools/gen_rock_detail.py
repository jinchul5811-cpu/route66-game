"""v59: 협곡벽·메사·절벽 복셀 표면에 입힐 바위 질감(밝기 곱하기 맵)을 만든다.
원본: Poly Haven 'rock_face_01' (CC0, Dario Barresi) 1k glTF 스캔.
정면에서 직교 투영 → 스캔 색 밝기 × 면 음영 → 큰 굴곡 제거(high-pass) → 4단계로 끊음
→ 반 칸 밀린 사본과 섞어 이음매 없는 타일. 1텍셀 = 복셀 1칸 = 화면 1px.

사용: python3 gen_rock_detail.py <rock_face_01_1k.gltf> <out.png>
"""
import sys, math
import numpy as np
import trimesh
from PIL import Image
from scipy.ndimage import gaussian_filter

src, out = sys.argv[1], sys.argv[2]
N = 256  # 타일 반쪽 크기 (텍셀)

sc = trimesh.load(src)
g = list(sc.geometry.values())[0]
V = g.vertices.copy(); F = g.faces
img = np.asarray(g.visual.material.baseColorTexture.convert("RGB"), np.float32) / 255.0
th, tw = img.shape[:2]
uv = g.visual.uv[F].mean(axis=1)
c = img[np.clip(((1 - uv[:, 1] % 1) * (th - 1)).astype(int), 0, th - 1),
        np.clip(((uv[:, 0] % 1) * (tw - 1)).astype(int), 0, tw - 1)]
alb = c @ np.array([0.3, 0.59, 0.11])
T = V[F]
n = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]); n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
L = np.array([-0.5, 0.6, 0.62]); L /= np.linalg.norm(L)
val = 0.25 * alb + 0.75 * (0.3 + 0.7 * np.clip(n @ L, 0, 1))
cen = T.mean(axis=1)
# 정면(+z를 보는 면)의 가운데 정사각형 영역
x0, x1 = np.percentile(cen[:, 0], [12, 88]); y0, y1 = np.percentile(cen[:, 1], [12, 88])
side = min(x1 - x0, y1 - y0)
xm, ym = (x0 + x1) / 2, (y0 + y1) / 2
S = 3 * N
u = ((cen[:, 0] - (xm - side / 2)) / side * S).astype(int)
v = (((ym + side / 2) - cen[:, 1]) / side * S).astype(int)
ok = (u >= 0) & (u < S) & (v >= 0) & (v < S) & (n[:, 2] > -0.2)
zb = np.full((S, S), -np.inf); im = np.zeros((S, S))
order = np.argsort(cen[ok, 2])
uu, vv, zz, vl = u[ok][order], v[ok][order], cen[ok, 2][order], val[ok][order]
im[vv, uu] = vl; zb[vv, uu] = zz          # 가까운(z 큰) 면이 마지막에 남는다
m = np.isfinite(zb)
w = gaussian_filter(m.astype(float), 1.5)
im = gaussian_filter(np.where(m, im, 0), 1.5) / np.maximum(w, 1e-6)
im = im.reshape(N, 3, N, 3).mean(axis=(1, 3))
zz2 = np.where(m, zb, np.nan)
zf = np.nan_to_num(zz2, nan=np.nanmean(zz2))
zf = gaussian_filter(zf, 1.5).reshape(N, 3, N, 3).mean(axis=(1, 3))
cav = zf - gaussian_filter(zf, 6)          # 움푹 들어간 곳(금, 층 사이) < 0
im = gaussian_filter(im, 0.8)
hp = (im - gaussian_filter(im, 20)) / (im.std() + 1e-6) + 1.2 * cav / (cav.std() + 1e-6)
# 이음매 없애기: 반 칸 밀린 사본과 가장자리 쪽으로 갈수록 섞는다
sh = np.roll(np.roll(hp, N // 2, 0), N // 2, 1)
r = np.abs(np.arange(N) - (N - 1) / 2) / (N / 2)
w = np.clip(1.6 - 1.6 * np.maximum(r[:, None], r[None, :]), 0, 1)
hp = hp * w + sh * (1 - w)
hp /= hp.std() + 1e-6
q = np.select([hp < -1.5, hp < -0.6, hp < 1.1], [0.50, 0.74, 0.92], 1.0)
tile = np.block([[q, q], [q, q]])
Image.fromarray((tile * 255).astype(np.uint8), "L").save(out)
print(out, tile.shape, "mean", round(float(tile.mean()), 3))
