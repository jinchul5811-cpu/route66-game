"""v76/v78: 모텔 주차장에 세워 둔 오토바이 (v74에서 새로 그렸던 복셀 오토바이, 바퀴를 2장 폭으로 얇게, v78부터 30° 비스듬히).
두께 있는 픽셀 모형(복셀)으로 그려 앞뒤 층으로 자른다 (수직 스택).

출력: sprites/bike/bike_parked.png  (96x64 판 D장을 가로로 이어 붙임, 0번 = 카메라 쪽 맨 앞)
      (두 번째 인자) 게임처럼 겹쳐 본 미리보기 png, 확인용
판 k는 게임에서 k * texel/sin(pitch) 만큼 뒤에 놓여 화면에서 정확히 k픽셀 위로 보인다.
좌표: x 0..95 (오른쪽이 앞바퀴), y 0..63 (아래로), z 0..D-1 (0이 카메라 쪽 옆면).
사용법: python3 tools/gen_bike_parked.py <프로젝트 폴더>
"""
import math, random, sys
import numpy as np
from PIL import Image

W, H, D = 96, 64, 11
G = 58                      # 바퀴가 땅에 닿는 줄
rng = random.Random(73)

col = np.zeros((D, H, W, 3), np.float32)
occ = np.zeros((D, H, W), bool)
part = np.zeros((D, H, W), np.int16)
PARTS = {}

def pid(name):
    if name not in PARTS:
        PARTS[name] = len(PARTS) + 1
    return PARTS[name]

def put(x, y, z, c, name):
    x, y, z = int(round(x)), int(round(y)), int(z)
    if 0 <= x < W and 0 <= y < H and 0 <= z < D:
        occ[z, y, x] = True
        col[z, y, x] = c
        part[z, y, x] = pid(name)

def line(x0, y0, x1, y1, zs, c, name, w=1, cfun=None):
    n = int(max(abs(x1 - x0), abs(y1 - y0)) * 2) + 1
    for i in range(n + 1):
        t = i / n
        x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
        for dx in range(w):
            for z in zs:
                put(x + (dx if abs(y1 - y0) > abs(x1 - x0) else 0),
                    y + (dx if abs(y1 - y0) <= abs(x1 - x0) else 0), z,
                    cfun(t, dx) if cfun else c, name)

C = lambda *v: np.array(v, np.float32)
INK = C(22, 16, 18)
TIRE, TIRE_HI = C(40, 35, 34), C(70, 62, 58)
CHR, CHR_D, CHR_HI = C(168, 166, 158), C(104, 100, 96), C(232, 228, 214)
FRAME, FRAME_HI = C(44, 41, 46), C(80, 76, 82)
TANK, TANK_HI, TANK_D = C(152, 54, 40), C(200, 92, 64), C(104, 36, 30)
RUST = C(126, 78, 44)
CREAM = C(222, 204, 160)
SEAT, SEAT_HI = C(46, 36, 32), C(84, 66, 54)
BAG, BAG_HI, BAG_D = C(112, 72, 42), C(152, 104, 62), C(78, 50, 30)
BUCKLE = C(206, 194, 150)
ENG, ENG_D, ENG_HI = C(146, 142, 134), C(86, 82, 78), C(196, 192, 180)
LENS, TAIL = C(236, 226, 172), C(196, 44, 32)

# ---- 바퀴 (타이어 폭 3장, 림·스포크는 가운데 장) ----
def wheel(cx, cy, name):
    for y in range(H):
        for x in range(W):
            r = math.hypot(x - cx, y - cy)
            a = math.atan2(y - cy, x - cx)
            if 11.5 <= r <= 13.6:
                hi = r > 12.6 and math.sin(a) < -0.2
                c = TIRE_HI if hi else TIRE
                if r < 12.2:
                    c = c * 0.8
                for z in (4, 5):
                    put(x, y, z, c, name + "_tire")
            elif 10.4 <= r < 11.5:
                put(x, y, 5, CHR_HI if math.sin(a) < -0.3 else CHR, name + "_rim")
            elif r <= 2.6:
                for z in (4, 5):
                    put(x, y, z, CHR_D if r > 1.6 else CHR, name + "_hub")
            elif r < 10.4:
                # 스포크: 각도 12개, 엇갈리게
                k = (a + (r * 0.09)) * 12 / (2 * math.pi)
                if abs(k - round(k)) < 0.09 + 0.12 / max(r, 1):
                    put(x, y, 5, CHR_D if (int(round(k)) % 2) else CHR, name + "_spoke")

RX, FX, WY = 22, 76, G - 13
wheel(RX, WY, "rw")
wheel(FX, WY, "fw")

# ---- 펜더 ----
def fender(cx, cy, a0, a1, r0, r1, zs, c, name):
    for y in range(H):
        for x in range(W):
            r = math.hypot(x - cx, y - cy)
            a = math.degrees(math.atan2(y - cy, x - cx)) % 360
            if r0 <= r <= r1 and a0 <= a <= a1:
                for z in zs:
                    put(x, y, z, c * (1.15 if r > r1 - 0.8 else 1.0), name)
fender(RX, WY, 185, 300, 14.2, 16.0, range(3, 8), FRAME, "rfender")
fender(FX, WY, 215, 320, 14.2, 15.4, range(3, 8), FRAME, "ffender")

# ---- 프레임 (가운데 3장) ----
for (a, b, w) in [((66, 23), (42, 26), 2), ((42, 26), (34, 48), 2), ((64, 26), (56, 50), 2),
                  ((34, 48), (58, 50), 2), ((42, 27), (12, 30), 1)]:
    line(*a, *b, range(4, 7), FRAME, "frame", w)
# 스윙암 (양쪽)
for z in (3, 7):
    line(36, 45, RX, WY, [z], FRAME_HI, "swingarm", 2)
    line(34, 30, RX + 2, WY - 2, [z], CHR_D, "shock", 1)   # 뒤 쇼크

# ---- 엔진 (V트윈) ----
for y in range(38, 51):
    for x in range(39, 59):
        if (x - 39) + (50 - y) < 2 or (58 - x) + (50 - y) < 2:
            continue
        for z in range(2, 9):
            put(x, y, z, ENG_D if y > 47 else ENG, "engine")
def cyl(x0, lean):
    for y in range(29, 39):
        t = (38 - y)
        xa = x0 + lean * t * 0.35
        for x in range(int(xa), int(xa) + 6):
            fin = (y % 2 == 0)
            for z in range(3, 8):
                c = (ENG_D if fin else ENG_HI if x == int(xa) + 1 else ENG)
                put(x, y, z, c, "cyl")
cyl(43, -1)
cyl(51, 1)
# 옆 덮개 (카메라 쪽, 크롬) + 공기 필터
for y in range(H):
    for x in range(W):
        r = math.hypot(x - 45, y - 45.5)
        if r <= 4.6:
            put(x, y, 1, CHR_HI if r < 1.6 or (x < 45 and y < 44) else CHR, "primary")
        r2 = math.hypot(x - 50.5, y - 36.5)
        if r2 <= 3.2:
            put(x, y, 1, CHR_D if r2 > 2.4 else CHR, "aircleaner")

def front_rust(x, y, z):
    # 녹: 앞면(z==2)과 윗면 근처에만, 고정 패턴
    return z == 2 and ((x * 7 + y * 13) % 23 == 0)

# ---- 연료통 (가운데가 두껍고 가장자리 장은 줄임) ----
def tank_shape(x, y, shrink):
    # 눈물방울: 앞쪽(오른쪽)이 높고 뒤로 갈수록 낮아짐
    if not (45 + shrink <= x <= 67 - shrink):
        return False
    t = (x - 45) / 22.0
    top = 21.5 - 2.5 * math.sin(t * math.pi) + 1.5 * (1 - t) + shrink
    bot = 30 - shrink * 0.5
    return top <= y <= bot
for z in range(2, 9):
    s = {2: 2, 3: 1, 7: 1, 8: 2}.get(z, 0)
    for y in range(16, 32):
        for x in range(42, 70):
            if tank_shape(x, y, s):
                c = TANK
                if z == 2 and y < 23.5 - 2.5 * math.sin((x - 45) / 22 * math.pi) + s:
                    c = TANK_HI
                if z == 5 and 50 <= x <= 62:
                    c = TANK_HI             # 윗면 광택 줄
                if y > 28:
                    c = TANK_D
                if z == 2 and 25 <= y <= 26 and 49 <= x <= 63:
                    c = CREAM                         # 옆 줄무늬
                if front_rust(x, y, z):
                    c = RUST
                put(x, y, z, c, "tank")

# ---- 안장 ----
for z in range(2, 9):
    s = {2: 1, 8: 1}.get(z, 0)
    for x in range(24, 47):
        t = (x - 24) / 22.0
        top = 25.5 - 1.8 * math.sin(t * math.pi * 0.9) + s + (2.5 if x > 42 else 0)
        for y in range(int(top), 30):
            c = SEAT_HI if y == int(top) and z == 2 else SEAT
            put(x, y, z, c, "seat")

# ---- 안장 가방 (양쪽) ----
def saddlebag(zs, near):
    for z in zs:
        for y in range(27, 39):
            for x in range(11, 29):
                if (x in (11, 28)) and y in (27, 38):
                    continue
                c = BAG
                if y <= 30:
                    c = BAG_D if y == 30 else BAG_HI      # 덮개
                if near and z == zs[0]:
                    if x in (15, 16, 23, 24) and y >= 28:
                        c = BAG_D                        # 끈
                    if x in (15, 16, 23, 24) and 31 <= y <= 32:
                        c = BUCKLE
                    if rng.random() < 0.05:
                        c = BAG_HI * 0.9
                    if y == 38 or x == 28:
                        c = BAG_D
                put(x, y, z, c, "bag_near" if near else "bag_far")
saddlebag([0, 1], True)
saddlebag([9, 10], False)

# ---- 머플러 (카메라 쪽) ----
def pipe(pts, z, name):
    for i in range(len(pts) - 1):
        line(*pts[i], *pts[i + 1], [z], CHR, name, 2,
             cfun=lambda t, dx: CHR_HI if dx == 0 else CHR_D)
pipe([(55, 39), (58, 44), (56, 48), (40, 49), (8, 49)], 1, "exhaust")
pipe([(49, 40), (50, 47), (46, 52), (10, 52)], 2, "exhaust2")
for y in (49, 50, 52, 53):
    put(7, y, 1 if y < 51 else 2, RUST, "exhaust")

# ---- 앞 포크 (양쪽 다리) ----
for z in (3, 7):
    line(68, 21, 72, 33, [z], CHR, "fork", 2, cfun=lambda t, dx: CHR_HI if dx == 0 else CHR)
    line(72, 33, FX, WY, [z], FRAME_HI, "fork", 2)
# ---- 핸들 (좌우 끝까지, 모든 장) ----
line(67, 22, 65, 16, range(4, 7), CHR, "riser", 1)
for z in range(2, D - 2):
    for x in range(61, 67):
        grip = z <= 2 or z >= D - 3
        put(x, 16 if x > 62 else 15, z, FRAME if grip else (CHR_HI if x == 64 else CHR), "bar")
# 거울

# ---- 전조등 (공 모양: 가장자리 장은 작게) ----
for z in range(2, 9):
    rr = 3.8 - abs(z - 5) * 0.55
    for y in range(H):
        for x in range(W):
            r = math.hypot(x - 73, y - 22)
            if r <= rr:
                c = CHR_HI if (x < 72 and y < 21) else CHR
                if x >= 75 and z in (4, 5, 6):
                    c = LENS
                put(x, y, z, c, "headlight")
# ---- 꼬리등·번호판 ----
for z in (4, 5, 6):
    for x in (8, 9, 10):
        put(x, 29, z, TAIL, "tail")
        put(x, 30, z, TAIL * 0.7, "tail")
for y in range(31, 36):
    put(9, y, 5, C(196, 186, 120) if y < 35 else INK, "plate")
# ---- 받침대·발판 (카메라 쪽) ----
line(40, 50, 35, G, [2], FRAME_HI, "stand", 1)
for x in range(42, 47):
    put(x, 49, 0, FRAME_HI, "peg")
    put(x, 48, 0, FRAME, "peg")

# ---- 비스듬히 세우기: 모형을 세로축으로 ANGLE도 돌린 뒤 층을 다시 자른다 ----
# 가로 1칸 = texel, 층 1장 = texel/sin(28°) (카메라 피치 28°) 이라 실제 길이로 바꿔서 돌린다.
# 앞바퀴가 뒤쪽(먼 층)으로 가게 돈다. 각도는 두 번째 인자 뒤 --angle=도 로 바꿀 수 있음.
ANGLE = 30.0
for a_ in sys.argv[2:]:
    if a_.startswith("--angle="):
        ANGLE = float(a_.split("=")[1])
if ANGLE != 0.0:
    ZK = 1.0 / math.sin(math.radians(28.0))      # 층 간격 / 가로 칸 간격
    th = math.radians(ANGLE)
    ct, st = math.cos(th), math.sin(th)
    cx0, cz0 = W * 0.5, (D - 1) * 0.5
    # 돌린 뒤 층 범위
    corners = [((x - cx0) * ct - (z - cz0) * ZK * st, (x - cx0) * st + (z - cz0) * ZK * ct)
               for x in (0, W) for z in (0, D - 1)]
    zs_ = [c[1] / ZK for c in corners]
    D2 = int(math.ceil(max(zs_) - min(zs_))) + 1
    cz2 = (D2 - 1) * 0.5
    occ2 = np.zeros((D2, H, W), bool)
    col2 = np.zeros((D2, H, W, 3), np.float32)
    part2 = np.zeros((D2, H, W), np.int16)
    SUB = [(-0.25, -0.25), (0.25, -0.25), (-0.25, 0.25), (0.25, 0.25), (0.0, 0.0)]
    for z2 in range(D2):
        for x2 in range(W):
            for ox, oz in SUB:
                # 새 칸 → 실제 좌표 → 거꾸로 돌려 원래 칸
                X = x2 + ox - cx0
                Z = (z2 + oz - cz2) * ZK
                xs = X * ct + Z * st + cx0
                zs = (-X * st + Z * ct) / ZK + cz0
                xi, zi = int(round(xs)), int(round(zs))
                if not (0 <= xi < W and 0 <= zi < D):
                    continue
                m = occ[zi, :, xi] & ~occ2[z2, :, x2]
                if m.any():
                    occ2[z2, m, x2] = True
                    col2[z2, m, x2] = col[zi, m, xi]
                    part2[z2, m, x2] = part[zi, m, xi]
    # 빈 층 잘라내기
    used = [z for z in range(D2) if occ2[z].any()]
    z0, z1 = used[0], used[-1]
    occ, col, part = occ2[z0:z1 + 1], col2[z0:z1 + 1], part2[z0:z1 + 1]
    D = occ.shape[0]
print("layers", D)

# ---- 음영: 앞면/윗면, 먼 장일수록 어둡게, 아래쪽 먼지 ----
SAND = C(186, 156, 116)
out_col = np.zeros((D, H, W, 4), np.uint8)
for z in range(D):
    for y in range(H):
        for x in range(W):
            if not occ[z, y, x]:
                continue
            c = col[z, y, x].copy()
            front = z == 0 or not occ[z - 1, y, x]
            top = y == 0 or not occ[z, y - 1, x]
            if not front:
                c *= 1.08                           # 위에서 보이는 면은 살짝 밝게
            c *= 1.0 - 0.25 * z / D                 # 뒤쪽 장은 살짝 그늘
            if y > G - 9 and rng.random() < 0.22:
                c = c * 0.7 + SAND * 0.3           # 바닥 쪽 모래 먼지
            out_col[z, y, x, :3] = np.clip(c, 0, 255)
            out_col[z, y, x, 3] = 255

# ---- 화면에서 겹쳐 본 결과로 외곽선 (검정 실루엣 + 깊이가 끊기는 곳 진한 선) ----
zbuf = np.full((H, W), -1, np.int32)
for sy in range(H):
    for x in range(W):
        for z in range(D):
            y = sy + z
            if y < H and occ[z, y, x]:
                zbuf[sy, x] = z
                break
ink_layers = []
for sy in range(H):
    for x in range(W):
        if zbuf[sy, x] >= 0:
            z = zbuf[sy, x]
            pa = part[z, sy + z, x]
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, sy + dy
                if 0 <= nx < W and 0 <= ny < H and zbuf[ny, nx] >= 0:
                    nz = zbuf[ny, nx]
                    if nz < z and (z - nz >= 2 or part[nz, ny + nz, nx] != pa):
                        ink_layers.append((z, sy + z, x, C(40, 30, 30)))
                        break
            continue
        nb = [zbuf[sy + dy, x + dx] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
              if 0 <= x + dx < W and 0 <= sy + dy < H and zbuf[sy + dy, x + dx] >= 0]
        if nb:
            z = max(nb)
            if sy + z < H:
                ink_layers.append((z, sy + z, x, C(0, 0, 0)))
for (z, y, x, c) in ink_layers:
    out_col[z, y, x, :3] = c
    out_col[z, y, x, 3] = 255

root = sys.argv[1] if len(sys.argv) > 1 else "."
strip = Image.new("RGBA", (W * D, H))
for z in range(D):
    strip.paste(Image.fromarray(out_col[z], "RGBA"), (W * z, 0))
strip.save(root + "/sprites/bike/bike_parked.png")
prev = Image.new("RGBA", (W, H + D))     # 먼 층은 위로 올라가므로 위쪽 여백
for z in range(D - 1, -1, -1):
    layer = Image.fromarray(out_col[z], "RGBA")
    prev.alpha_composite(layer, (0, D - z))
prev.save(sys.argv[2] if len(sys.argv) > 2 and not sys.argv[2].startswith("--") else "/tmp/bike_stack_preview.png")
print("ok", D, "layers")
