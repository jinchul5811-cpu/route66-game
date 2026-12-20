"""v76: 예전 오토바이 그림(sprites/bike/bike.png)을 앞면으로 쓰고, 부품별로 같은 그림을 뒤로 쌓는다 (수직 스택).

v74는 오토바이를 새 복셀 모형으로 그렸는데, 사용자 피드백("색감 디테일은 예전 버전이 좋다, 바퀴는 얇게")에 따라
색·디테일은 예전 그림 그대로, 두께만 판을 쌓아서 준다.

출력: sprites/bike/bike_stack.png  (96x64 판 D장을 가로로 이어 붙임, 0번 = 카메라 쪽 맨 앞 = 예전 그림 그대로)
판 k는 게임에서 k * texel/sin(pitch) 만큼 뒤에 놓여 화면에서 정확히 k픽셀 위로 보인다.
사용법: python3 tools/gen_bike_stack.py <프로젝트 폴더> [미리보기.png]
"""
import sys
import numpy as np
from PIL import Image

root = sys.argv[1] if len(sys.argv) > 1 else "."
src = np.array(Image.open(root + "/sprites/bike/bike.png").convert("RGBA")).astype(np.float32)
H, W = src.shape[:2]
D = 8

def lum(c):
    return (0.3 * c[..., 0] + 0.59 * c[..., 1] + 0.11 * c[..., 2]) / 255.0

solid = src[..., 3] > 128
ink = lum(src) < 0.06          # 예전 그림의 외곽선 (뒤 판으로는 복사하지 않음)

layers = np.zeros((D, H, W, 4), np.float32)
layers[0] = src

def rect_mask(x0, y0, x1, y1):
    m = np.zeros((H, W), bool)
    m[y0:y1 + 1, x0:x1 + 1] = True
    return m & solid & ~ink

def ring_mask(cx, cy, r0, r1):
    yy, xx = np.mgrid[0:H, 0:W]
    r = np.hypot(xx - cx, yy - cy)
    return (r >= r0) & (r <= r1) & solid & ~ink

def copy(mask, zs, k=1.0, shrink=None):
    for z in zs:
        m = mask
        if shrink and z in shrink:
            # 가장자리 판은 위·좌우를 깎아 둥글게
            for _ in range(shrink[z]):
                m = m & np.roll(m, 1, 0) & np.roll(m, 1, 1) & np.roll(m, -1, 1)
        f = k * (1.06 - 0.035 * z)          # 위에서 보이는 면은 살짝 밝게, 뒤로 갈수록 그늘
        sel = m & (layers[z, ..., 3] == 0)
        layers[z][sel] = np.concatenate([np.clip(src[sel][:, :3] * f, 0, 255),
                                         np.full((sel.sum(), 1), 255.0)], 1)

# 좌표는 예전 그림(96x64) 기준
copy(rect_mask(27, 19, 41, 27), range(1, 7), shrink={5: 1, 6: 1})            # 안장
copy(rect_mask(41, 15, 59, 26), range(1, 7), shrink={5: 1, 6: 1})            # 연료통
copy(rect_mask(38, 26, 57, 41), range(1, 7), shrink={5: 1, 6: 1})            # 엔진
copy(rect_mask(10, 22, 26, 36), [1, 2, 3])                                     # 카메라 쪽 가방 두께
copy(rect_mask(12, 21, 26, 25), [4, 5], k=0.9)                           # 두 가방 사이 뒤 펜더
copy(rect_mask(62, 12, 70, 21), range(1, 5), shrink={4: 1})                  # 전조등
copy(ring_mask(17, 45, 11.5, 13.5), [1])                                     # 바퀴는 얇게: 1장만 더
copy(ring_mask(74.5, 42, 12.0, 15.5), [1])

# 화면에서 겹친 모습 기준 검정 외곽선 (빈칸이 채워진 칸과 닿으면 그 판에 검정 1칸)
occ = layers[..., 3] > 0
zbuf = np.full((H, W), -1, np.int32)
for sy in range(H):
    for x in range(W):
        for z in range(D):
            y = sy + z
            if y < H and occ[z, y, x]:
                zbuf[sy, x] = z
                break
adds = []
for sy in range(H):
    for x in range(W):
        if zbuf[sy, x] >= 0:
            continue
        nb = [zbuf[sy + dy, x + dx] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
              if 0 <= x + dx < W and 0 <= sy + dy < H and zbuf[sy + dy, x + dx] >= 0]
        if nb:
            z = max(nb)
            if z > 0 and sy + z < H:      # 0번(예전 그림)은 원래 외곽선이 있으니 건드리지 않음 (바퀴살 사이 빈칸 유지)
                adds.append((z, sy + z, x))
for z, y, x in adds:
    layers[z, y, x] = (0, 0, 0, 255)

out = layers.astype(np.uint8)
strip = Image.new("RGBA", (W * D, H))
for z in range(D):
    strip.paste(Image.fromarray(out[z], "RGBA"), (W * z, 0))
strip.save(root + "/sprites/bike/bike_stack.png")
prev = Image.new("RGBA", (W, H))
for z in range(D - 1, -1, -1):
    prev.alpha_composite(Image.fromarray(out[z], "RGBA"), (0, -z))
prev.save(sys.argv[2] if len(sys.argv) > 2 else "/tmp/bike_stack_preview.png")
print("ok", D, "layers")
