"""v85: 사용자가 직접 고친 '오토바이 탄 모습 8방향' 그림을 게임용 픽셀 시트로 바꾼다.

입력: tools/art/ride_user_paint_v85.png (gen_bike_ride.py 미리보기를 약 2.84배로 키워 팔다리를 고친 그림, 베이지 배경)
출력: sprites/bike/ride_full.png  (FW x FH 판, 가로 NF장(0 멈춤, 1·2 들썩임) x 세로 8줄(방향))
      sprites/bike/ride_full.json {"fw","fh","pad_x","pad_y","frames"}
- 배율·격자 위치를 방향마다 찾아(칸 안 색이 가장 고르게) 원래 픽셀로 되돌리고, 배경색과 먼 칸만 불투명.
- 오토바이 바퀴(아래쪽)를 gen_bike_ride.py 미리보기와 맞춰 놓는다: 판 좌표 = 가운데 층(kc) 좌표 + (pad_x, pad_y).
사용법: python3 tools/import_ride_art.py <프로젝트 폴더>   (먼저 gen_bike_ride.py 를 돌려 ride_bike.json 이 있어야 함)
"""
import json, os, sys
import numpy as np
from PIL import Image

root = sys.argv[1] if len(sys.argv) > 1 else "."
SRC = os.path.join(root, "tools/art/ride_user_paint_v85.png")
FW, FH, PADX, PADY, NF = 128, 160, 16, 64, 3
SCALE = 2.84

u = np.array(Image.open(SRC).convert("RGB")).astype(np.float32)
bg = np.median(u[:20].reshape(-1, 3), 0)
diff = np.abs(u - bg).sum(2) > 60
cols = np.where(diff.any(0))[0]
groups, start, prev = [], cols[0], cols[0]
for c in cols[1:]:
    if c - prev > 10:
        groups.append((start, prev))
        start = c
    prev = c
groups.append((start, prev))
assert len(groups) == 8, groups

meta = json.load(open(os.path.join(root, "sprites/bike/ride_bike.json")))
DMAX = meta["layers"]
kc = (DMAX - 1) // 2
# 미리보기(gen_bike_ride.py)와 같은 방식으로 오토바이만 겹친 그림: 바퀴 위치 맞춤용
bike = np.array(Image.open(os.path.join(root, "sprites/bike/ride_bike.png")).convert("RGBA"))
BW, BH = 96, 64


def bike_mask(row):
    """가운데 층(kc) 좌표의 오토바이 실루엣 (y: -DMAX..63)"""
    m = np.zeros((BH + DMAX, BW), bool)
    for k in range(DMAX):
        a = bike[row * BH:(row + 1) * BH, k * BW:(k + 1) * BW, 3] > 0
        # 층 k 는 화면에서 k 만큼 위, 층 kc 좌표로는 (kc - k) 만큼 아래로 보면 y_l = y - (k - kc)
        sh = k - kc
        for y in range(BH):
            yl = y - sh + DMAX
            if 0 <= yl < BH + DMAX:
                m[yl] |= a[y]
    return m          # 행 index = y_l + DMAX


def downsample(tile):
    """배율 SCALE 격자의 위상을 찾아 칸 가운데 색으로 줄인다"""
    h, w = tile.shape[:2]
    best = None
    for px in np.arange(0, SCALE, 0.25):
        for py in np.arange(0, SCALE, 0.25):
            nw, nh = int((w - px) / SCALE), int((h - py) / SCALE)
            var = 0.0
            for j in range(0, nh, 3):
                for i in range(0, nw, 3):
                    x0, y0 = int(px + i * SCALE + 0.5), int(py + j * SCALE + 0.5)
                    cell = tile[y0:y0 + 2, x0:x0 + 2]
                    var += cell.var(axis=(0, 1)).sum()
            if best is None or var < best[0]:
                best = (var, px, py)
    _, px, py = best
    nw, nh = int((w - px) / SCALE), int((h - py) / SCALE)
    out = np.zeros((nh, nw, 3), np.float32)
    for j in range(nh):
        for i in range(nw):
            cx, cy = px + (i + 0.5) * SCALE, py + (j + 0.5) * SCALE
            x0, y0 = int(cx - 0.6), int(cy - 0.6)
            out[j, i] = np.median(tile[y0:y0 + 2, x0:x0 + 2].reshape(-1, 3), 0)
    return out


sheet = np.zeros((FH * 8, FW * NF, 4), np.uint8)
for row, (a, b) in enumerate(groups):
    x0, x1 = max(0, a - 12), min(u.shape[1], b + 13)
    ys = np.where(diff[:, a:b + 1].any(1))[0]
    y0, y1 = max(0, ys.min() - 12), min(u.shape[0], ys.max() + 13)
    nat = downsample(u[y0:y1, x0:x1])
    alpha = np.abs(nat - bg).sum(2) > 75
    # 외곽선 주변 배경 섞인 칸: 어두우면 외곽선으로
    nat_rgba = np.zeros(nat.shape[:2] + (4,), np.uint8)
    nat_rgba[..., :3] = np.clip(nat, 0, 255)
    nat_rgba[..., 3] = np.where(alpha, 255, 0)
    # 바퀴 정렬: 아래쪽 12줄의 가로 가운데·맨 아래 줄을 오토바이 실루엣과 맞춘다
    ya = np.where(alpha.any(1))[0]
    bot_u = ya.max()
    xs_u = np.where(alpha[bot_u - 11:bot_u + 1].any(0))[0]
    cx_u = (xs_u.min() + xs_u.max()) * 0.5
    bm = bike_mask(row)
    yb = np.where(bm.any(1))[0]
    bot_b = yb.max()
    xs_b = np.where(bm[bot_b - 11:bot_b + 1].any(0))[0]
    cx_b = (xs_b.min() + xs_b.max()) * 0.5
    dx = int(round(cx_b - cx_u))
    dy = int(bot_b - DMAX - bot_u)                   # 사용자 그림 y + dy = 층 kc 좌표 y_l
    frame = np.zeros((FH, FW, 4), np.uint8)
    hh, ww = alpha.shape
    for y in range(hh):
        for x in range(ww):
            if alpha[y, x]:
                fx, fy = x + dx + PADX, y + dy + PADY
                if 0 <= fx < FW and 0 <= fy < FH:
                    frame[fy, fx] = nat_rgba[y, x]
    # 들썩임: 안장 위(상체)를 1px 올린 장
    seat_l = int(round(bot_b - DMAX - 32))          # 대략 안장 높이 (바퀴 바닥에서 32칸 위)
    cut = seat_l + PADY
    bob = frame.copy()
    bob[:cut - 1] = frame[1:cut]
    for fi, fr in enumerate([frame, frame, bob]):
        sheet[row * FH:(row + 1) * FH, fi * FW:(fi + 1) * FW] = fr
    print("dir", row, "native", nat.shape[:2], "dx", dx, "dy", dy)

Image.fromarray(sheet, "RGBA").save(os.path.join(root, "sprites/bike/ride_full.png"))
json.dump({"fw": FW, "fh": FH, "pad_x": PADX, "pad_y": PADY, "frames": NF},
          open(os.path.join(root, "sprites/bike/ride_full.json"), "w"))
print("ok")
