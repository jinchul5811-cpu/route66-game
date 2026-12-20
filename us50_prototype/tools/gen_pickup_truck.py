"""v86: 서부 픽업트럭 (1950년대 스텝사이드) 복셀 모델 생성기.

복셀 1칸 = 0.0277 m (폐차 wrecked_car.glb 와 같은 크기. 게임에서 높이·깊이는 main.gd가 √2배).
바퀴 4개는 따로 된 노드(Wheel_FL/FR/RL/RR)로 만들어 굴리고(z축), 앞바퀴는 핸들을 꺾을 수 있다(y축).
축: x = 길이(+x 앞), y = 위, z = 폭(+z 카메라 쪽 = 조수석). 원점 = 차 바닥 가운데.

출력: models/truck/<이름>.glb  (노드: Body, Driver, Wheel_FL, Wheel_FR, Wheel_RL, Wheel_RR)
사용법: python3 tools/gen_pickup_truck.py <프로젝트 폴더> [--paint=red|crew] [--name=pickup] [--preview=미리보기.png]
"""
import json
import struct
import sys

import numpy as np

VOX = 0.0277
L, W, H = 178, 72, 60           # 길이·폭·높이 (칸)

args = {a.split("=")[0]: (a.split("=", 1)[1] if "=" in a else True) for a in sys.argv[2:]}
root = sys.argv[1] if len(sys.argv) > 1 else "."
paint = args.get("--paint", "red")
name = args.get("--name", "pickup" if paint == "red" else "pickup_crew")
rng = np.random.default_rng(66 if paint == "red" else 50)

PAINTS = {
    # 몸 색, 그늘 쪽 색, 녹
    "red": ((150, 58, 42), (108, 42, 32)),
    "crew": ((112, 138, 146), (82, 100, 108)),
}
P_BODY, P_DARK = [np.array(c, float) for c in PAINTS[paint]]
RUST = np.array((122, 66, 36), float)
RUST2 = np.array((150, 88, 44), float)
CHROME = np.array((206, 204, 192), float)
CHROME_D = np.array((130, 128, 122), float)
BLACK = np.array((30, 26, 24), float)
GLASS = np.array((44, 58, 70), float)
GLASS_HI = np.array((120, 146, 158), float)
WOOD = np.array((132, 100, 66), float)
WOOD_D = np.array((96, 70, 46), float)
TIRE = np.array((40, 36, 34), float)
TIRE_S = np.array((58, 52, 48), float)
LAMP = np.array((236, 226, 180), float)
TAIL = np.array((150, 30, 26), float)
DUST = np.array((196, 168, 128), float)

col = np.zeros((L, H, W, 3), float)
fill = np.zeros((L, H, W), bool)
xs, ys, zs = np.meshgrid(np.arange(L), np.arange(H), np.arange(W), indexing="ij")
zc = (W - 1) / 2.0
dz = np.abs(zs - zc)


def put(mask, c, jitter=6.0):
    mask = mask & ~fill if False else mask
    n = int(mask.sum())
    if n == 0:
        return
    # 덩어리진 얼룩 (칸마다 따로 흔들면 면이 안 합쳐진다)
    j = (np.digitize(JIT[mask], [0.3, 0.7]) - 1.0)[:, None] * jitter if jitter else 0
    col[mask] = np.clip(np.asarray(c, float) + j, 0, 255)
    fill[mask] = True


def _blob0(scale, seed):
    r = np.random.default_rng(seed)
    g = r.random((L // scale + 2, H // scale + 2, W // scale + 2))
    return g[xs // scale, ys // scale, zs // scale]


JIT = _blob0(4, 9)


def box(x0, x1, y0, y1, z0, z1):
    return (xs >= x0) & (xs < x1) & (ys >= y0) & (ys < y1) & (zs >= z0) & (zs < z1)


def sym_box(x0, x1, y0, y1, half0, half1):
    """가운데에서 양옆으로 대칭 (half = 가운데로부터의 거리)"""
    return (xs >= x0) & (xs < x1) & (ys >= y0) & (ys < y1) & (dz >= half0) & (dz < half1)


# ---- 바퀴 자리 ----
R = 14                      # 바퀴 반지름
FX, RX = 140, 38            # 앞·뒤 바퀴 중심 x
WY = R                      # 바퀴 중심 높이
TW = 9                      # 타이어 폭
WZ_OUT = 1                  # 타이어 바깥면이 차 옆면에서 들어간 칸

# ---- 차대 ----
put(sym_box(18, 168, 10, 15, 0, 26), BLACK, 4)

# ---- 앞 펜더 (둥근 폰툰) : 옆에서 보면 바퀴 위로 둥근 아치, 앞쪽으로 내려감 ----
def fender_profile(cx, x0, x1, peak, r_in, back_h, front_h):
    """옆모습 마스크: 바퀴 위가 가장 높고 앞뒤로 둥글게 흘러내리는 펜더. 바퀴 자리(반지름 r_in)를 파냄"""
    xx = xs.astype(float)
    back = np.clip((cx - xx) / max(1, cx - x0), 0, 1)        # 0 바퀴 위 → 1 뒤 끝
    fwd = np.clip((xx - cx) / max(1, x1 - cx), 0, 1)
    top = np.where(xx < cx, peak - (peak - back_h) * back ** 2.2, peak - (peak - front_h) * fwd ** 2.6)
    m = (xs >= x0) & (xs < x1) & (ys >= 12) & (ys < top)
    hole = (xs - cx) ** 2 + (ys - WY) ** 2 < r_in ** 2
    return m & ~hole

ffront = fender_profile(FX, 104, 172, 38, R + 3, 16, 27) & (dz >= 19) & (dz <= 35.5)
# 펜더 바깥 모서리를 둥글게
ffront &= ~((dz > 34) & (ys > 33))
put(ffront, P_BODY)

# ---- 보닛 ----
hood_top = 42 - np.clip((xs - 150) / 24.0, 0, 1) * 5          # 앞으로 살짝 내려감
hood = (xs >= 118) & (xs < 170) & (ys >= 18) & (ys < hood_top) & (dz < 20)
hood &= ~((dz > 18) & (ys > hood_top - 3))                    # 윗모서리 둥글게
put(hood, P_BODY)
# 보닛 가운데 크롬 줄
put((xs >= 124) & (xs < 170) & (ys >= hood_top - 1) & (ys < hood_top) & (dz < 1) & hood, CHROME, 3)
# 펜더와 보닛 사이 그늘 홈
put((xs >= 118) & (xs < 170) & (ys >= 30) & (ys < 38) & (dz >= 20.5) & (dz < 21.5), P_DARK)

# ---- 그릴 (앞) ----
grille = (xs >= 170) & (xs < 174) & (ys >= 18) & (ys < 34) & (dz < 18)
put(grille, CHROME_D, 4)
put(grille & (xs == 173) & ((zs % 4 == 0) | (ys % 5 == 0)), CHROME, 3)
put((xs >= 172) & (xs < 174) & (ys >= 18) & (ys < 34) & (dz < 16) & (zs % 4 != 0) & (ys % 5 != 0), BLACK, 3)
# 범퍼 (앞뒤)
put(sym_box(170, 177, 11, 17, 0, 34), CHROME, 5)
put(sym_box(174, 177, 11, 12, 0, 34), CHROME_D, 3)
put(sym_box(1, 7, 11, 16, 0, 33), CHROME_D, 5)
# 전조등 (앞 펜더 앞쪽 둥근 등)
for s in (-1, 1):
    hz = zc + s * 28
    lamp = (xs >= 166) & (xs < 171) & ((ys - 33) ** 2 + (zs - hz) ** 2 <= 16)
    put(lamp, CHROME, 3)
    put(lamp & (xs == 170) & ((ys - 33) ** 2 + (zs - hz) ** 2 <= 6), LAMP, 4)

# ---- 운전석 (캡) ----
CAB0, CAB1 = 84, 120
cab_low = (xs >= CAB0) & (xs < CAB1) & (ys >= 14) & (ys < 42) & (dz < 34)
cab_low &= ~((xs >= CAB1 - 3) & (dz > 32) & (ys > 38))
put(cab_low, P_BODY)
# 유리 칸 (위쪽 집) : 뒤 유리는 곧게, 앞 유리는 뒤로 눕는다
gh_y0, gh_y1 = 42, 55
slope = (ys - gh_y0) / 2.0                                     # 앞 유리 기울기
gh = (xs >= CAB0 + 1) & (xs < CAB1 - 2 - slope) & (ys >= gh_y0) & (ys < gh_y1) & (dz < 31)
gh &= ~((dz > 28) & (ys > gh_y1 - 3))
put(gh, P_BODY)
# 지붕 (해에 바랜 밝은 색)
roof = gh & (ys >= gh_y1 - 2)
put(roof, P_BODY * 1.08 + 10)
# 창문: 옆 유리 2장(문 창 + 작은 뒤쪽 기둥 사이), 앞 유리, 뒤 유리
side_win = (ys >= gh_y0 + 1) & (ys < gh_y1 - 3) & (xs >= CAB0 + 5) & (xs < CAB1 - 6 - slope) & (dz >= 29) & (dz < 31)
side_win &= gh
put(side_win, GLASS, 4)
put(side_win & ((xs + ys) % 11 < 2), GLASS_HI, 3)              # 유리에 비친 줄
windshield = gh & (xs >= CAB1 - 5 - slope) & (ys >= gh_y0 + 1) & (ys < gh_y1 - 3) & (dz < 27)
put(windshield, GLASS, 4)
put(windshield & ((xs - ys + zs) % 13 < 2), GLASS_HI, 3)
rear_win = gh & (xs < CAB0 + 3) & (ys >= gh_y0 + 2) & (ys < gh_y1 - 4) & (dz < 16)
put(rear_win, GLASS, 4)
# 안을 비워서 창 너머가 어둡게 보이게 (속은 검정)
inside = (xs >= CAB0 + 3) & (xs < CAB1 - 7 - slope) & (ys >= 30) & (ys < gh_y1 - 3) & (dz < 28)
fill[inside] = False
put((xs >= CAB0 + 3) & (xs < CAB1 - 7) & (ys >= 28) & (ys < 30) & (dz < 28), BLACK, 3)   # 바닥
put((xs >= CAB0 + 3) & (xs < CAB0 + 9) & (ys >= 30) & (ys < 38) & (dz < 27), (70, 50, 40), 5)  # 의자 등받이
put((xs >= CAB1 - 12) & (xs < CAB1 - 9) & (ys >= 36) & (ys < 40) & (dz >= 6) & (dz < 13) & (zs < zc), BLACK, 2)   # 핸들 (운전석 = 왼쪽, z 작은 쪽)
# 문 선과 손잡이
for side in (0, W - 1):
    door = (xs >= CAB0 + 3) & (xs < CAB1 - 4) & (ys >= 16) & (ys < 42) & (zs == side)
    put(door & ((xs == CAB0 + 3) | (xs == CAB1 - 5)), P_DARK, 3)
    put((xs >= CAB0 + 7) & (xs < CAB0 + 11) & (ys == 36) & (zs == side), CHROME, 2)
# 사이드 미러
for s in (-1, 1):
    put((xs >= CAB1 - 4) & (xs < CAB1 - 2) & (ys >= 44) & (ys < 48) & (np.abs(zs - (zc + s * 36)) < 1.5), CHROME, 3)
    put((xs >= CAB1 - 4) & (xs < CAB1 - 3) & (ys >= 40) & (ys < 44) & (np.abs(zs - (zc + s * 35)) < 1), BLACK, 2)
# 발판
put(sym_box(66, 114, 13, 15, 26, 35), BLACK, 4)
put(sym_box(66, 112, 15, 16, 27, 35), (60, 54, 50), 4)

# ---- 짐칸 (좁은 짐칸 + 바깥 뒤 펜더 = 스텝사이드) ----
BED0, BED1 = 4, 82
bed_half = 24
walls = (xs >= BED0) & (xs < BED1) & (ys >= 16) & (ys < 38) & (dz < bed_half)
bed_in = (xs >= BED0 + 3) & (xs < BED1 - 2) & (ys >= 20) & (dz < bed_half - 2)
put(walls & ~bed_in, P_BODY)
put(walls & ~bed_in & (ys == 37), P_BODY * 1.1 + 8)            # 위 테두리
# 짐칸 바닥 나무
floor_ = (xs >= BED0 + 3) & (xs < BED1 - 2) & (ys >= 18) & (ys < 20) & (dz < bed_half - 2)
put(floor_, WOOD, 6)
put(floor_ & (zs % 7 == 0), WOOD_D, 3)
# 짐칸 기둥 구멍 (말뚝 주머니)
for x in (BED0 + 6, (BED0 + BED1) // 2, BED1 - 6):
    fill[(xs >= x) & (xs < x + 2) & (ys == 37) & (dz >= bed_half - 2) & (dz < bed_half - 1)] = False
# 뒤 문짝 체인
put((xs >= BED0) & (xs < BED0 + 1) & (ys >= 24) & (ys < 34) & (dz < 20) & (ys % 3 == 0), P_DARK, 3)
# 뒤 펜더 (짐칸 바깥, 바퀴 위 둥근 아치)
rear_f = fender_profile(RX, 14, 66, 33, R + 3, 18, 15) & (dz >= bed_half) & (dz <= 34)
rear_f &= ~((dz > 32) & (ys > 29))
put(rear_f, P_BODY)
# 발판 이어짐 (뒤 펜더 ~ 캡)
put(sym_box(60, 66, 13, 16, 24, 34), BLACK, 4)
# 미등
for s in (-1, 1):
    put((xs >= 2) & (xs < 5) & (ys >= 28) & (ys < 33) & (np.abs(zs - (zc + s * 22)) < 2), TAIL, 6)

# ---- 칠 벗겨짐·녹·먼지 ----
paint_mask = fill & (np.abs(col - P_BODY).sum(-1) < 60) | fill & (np.abs(col - (P_BODY * 1.08 + 10)).sum(-1) < 60) | fill & (np.abs(col - (P_BODY * 1.1 + 8)).sum(-1) < 60)
# 덩어리진 노이즈 (낮은 해상도 노이즈를 키워서)
def blob(scale, seed):
    r = np.random.default_rng(seed)
    g = r.random((L // scale + 2, H // scale + 2, W // scale + 2))
    gi = g[xs // scale, ys // scale, zs // scale]
    return gi
rust_n = blob(7, 1) * 0.7 + blob(3, 2) * 0.3
low = np.clip((22 - ys) / 12.0, 0, 1)                    # 아래쪽(문턱·펜더 끝)일수록 녹이 많다
edge = ffront | rear_f
rusty = paint_mask & (rust_n + low * 0.35 + edge * 0.08 > (0.86 if paint == "red" else 0.9))
col[rusty] = np.clip(np.where((blob(1, 3)[rusty] > 0.5)[:, None], RUST, RUST2) + 0, 0, 255)
# 햇볕에 바랜 윗면, 아래쪽 모래 먼지
top_face = fill & ~np.roll(fill, -1, axis=1)
fade = paint_mask & top_face & ~rusty
col[fade] = col[fade] * 0.82 + np.array((230, 205, 170)) * 0.18
dusty = fill & (ys < 20) & (blob(4, 4) > 0.55)
col[dusty] = col[dusty] * 0.55 + DUST * 0.45
# 바깥 옆면 아래쪽 칠의 그늘 (조명이 따로 있어 아주 약하게)
shade = paint_mask & ~rusty & (ys < 20)
col[shade] = col[shade] * 0.92

# ---- 운전자 (탔을 때만 보임): 창 너머 어두운 실루엣 + 빨간 트러커 캡 ----
drv_col = np.zeros((L, H, W, 3), float)
drv = np.zeros((L, H, W), bool)
dzc = zc - 10
torso = (xs >= CAB0 + 7) & (xs < CAB0 + 17) & (ys >= 30) & (ys < 43) & (np.abs(zs - dzc) < 7)
head = ((xs - (CAB0 + 13)) ** 2 + (ys - 47) ** 2 * 1.0 + (zs - dzc) ** 2 < 17)
cap = head & (ys >= 48)
brim = (xs >= CAB0 + 15) & (xs < CAB0 + 20) & (ys == 48) & (np.abs(zs - dzc) < 4)
drv_col[torso] = (88, 64, 58); drv[torso] = True
drv_col[head] = (150, 110, 88); drv[head] = True
drv_col[cap | brim] = (120, 52, 44); drv[cap | brim] = True
beard = head & (ys < 46) & (xs > CAB0 + 13)
drv_col[beard] = (82, 56, 40)


# ---- 바퀴 (따로): 축 = z ----
def make_wheel():
    n = 2 * R + 1
    wx, wy, wz = np.meshgrid(np.arange(n), np.arange(n), np.arange(TW), indexing="ij")
    r = np.hypot(wx - R, wy - R)
    m = r <= R + 0.3
    c = np.zeros((n, n, TW, 3), float)
    c[m] = TIRE
    c[m & (r > R - 1.5)] = TIRE_S                               # 트레드 바깥
    tread = m & (r > R - 1.5) & (((np.arctan2(wy - R, wx - R) * 8 / np.pi) % 2) < 1)
    c[tread] = TIRE * 0.8
    outer = (wz == 0) | (wz == TW - 1)
    wall = m & outer & (r > R - 5)
    c[wall] = TIRE_S * 1.1
    rim = m & outer & (r <= R - 5)
    c[rim] = (190, 60, 48) if paint == "red" else (200, 196, 182)   # 빨간 휠 + 크롬 휠캡
    cap_ = m & outer & (r <= 4.5)
    c[cap_] = CHROME
    # 굴러가는 게 보이게 휠에 구멍·너트 표시
    ang = np.arctan2(wy - R, wx - R)
    holes = m & outer & (r > 6) & (r < 8.5) & (((ang * 5 / np.pi) % 2) < 0.45)
    c[holes] = BLACK
    c[m & outer & (r <= 1.2)] = CHROME_D
    # 안쪽 면을 조금 비워 가볍게: 가운데 칸은 바깥 고무만
    mid = (~outer) & (r < R - 2)
    m = m & ~mid
    return m, np.clip(c, 0, 255)


# ================= 메시 (같은 색 면 합치기) =================
DIRS = [(0, 1), (0, -1), (1, 1), (1, -1), (2, 1), (2, -1)]


def mesh_grid(occ, colr, origin):
    """occ: (X,Y,Z) bool, colr: (X,Y,Z,3). origin: 칸 (0,0,0)의 모델 좌표 (m). 면별 탐욕 사각형 합치기."""
    q = np.round(colr).astype(np.int32)
    key = (q[..., 0] << 16) | (q[..., 1] << 8) | q[..., 2]
    pos, nrm, cols, idx = [], [], [], []
    shape = occ.shape
    for axis, sgn in DIRS:
        nb = np.zeros_like(occ)
        sl_src = [slice(None)] * 3
        sl_dst = [slice(None)] * 3
        if sgn > 0:
            sl_src[axis] = slice(1, None); sl_dst[axis] = slice(0, -1)
        else:
            sl_src[axis] = slice(0, -1); sl_dst[axis] = slice(1, None)
        nb[tuple(sl_dst)] = occ[tuple(sl_src)]
        vis = occ & ~nb
        u, v = [a for a in range(3) if a != axis]
        for d in range(shape[axis]):
            sl = [slice(None)] * 3
            sl[axis] = d
            vm = vis[tuple(sl)].copy()
            if not vm.any():
                continue
            km = key[tuple(sl)]
            nu, nv = vm.shape
            for i in range(nu):
                j = 0
                while j < nv:
                    if not vm[i, j]:
                        j += 1
                        continue
                    k = km[i, j]
                    j1 = j
                    while j1 + 1 < nv and vm[i, j1 + 1] and km[i, j1 + 1] == k:
                        j1 += 1
                    i1 = i
                    while i1 + 1 < nu and np.all(vm[i1 + 1, j:j1 + 1]) and np.all(km[i1 + 1, j:j1 + 1] == k):
                        i1 += 1
                    vm[i:i1 + 1, j:j1 + 1] = False
                    # 사각형 4점
                    plane = d + (1 if sgn > 0 else 0)
                    corners = []
                    for (a, b) in ((i, j), (i1 + 1, j), (i1 + 1, j1 + 1), (i, j1 + 1)):
                        p = [0, 0, 0]
                        p[axis] = plane; p[u] = a; p[v] = b
                        corners.append(p)
                    base = len(pos)
                    for p in corners:
                        pos.append([origin[0] + p[0] * VOX, origin[1] + p[1] * VOX, origin[2] + p[2] * VOX])
                        n_ = [0, 0, 0]; n_[axis] = sgn
                        nrm.append(n_)
                        cols.append([(k >> 16) & 255, (k >> 8) & 255, k & 255, 255])
                    # 감기 방향: 법선 쪽에서 반시계
                    cu = [0, 0, 0]; cu[u] = 1
                    cv = [0, 0, 0]; cv[v] = 1
                    cr = np.cross(cu, cv)[axis] * sgn
                    if cr > 0:
                        idx += [base, base + 1, base + 2, base, base + 2, base + 3]
                    else:
                        idx += [base, base + 2, base + 1, base, base + 3, base + 2]
                    j = j1 + 1
    return (np.array(pos, np.float32), np.array(nrm, np.float32),
            np.array(cols, np.uint8), np.array(idx, np.uint32))


def write_glb(path, parts):
    """parts: [(노드 이름, (pos,nrm,col,idx), translation)]"""
    blob_ = bytearray()
    views, accs, meshes, nodes = [], [], [], []

    def add(arr, target, comp, typ, extra=None):
        nonlocal blob_
        while len(blob_) % 4:
            blob_ += b"\0"
        off = len(blob_)
        b = arr.tobytes()
        blob_ += b
        views.append({"buffer": 0, "byteOffset": off, "byteLength": len(b), **({"target": target} if target else {})})
        a = {"bufferView": len(views) - 1, "componentType": comp, "count": int(arr.shape[0]), "type": typ}
        if extra:
            a.update(extra)
        accs.append(a)
        return len(accs) - 1

    for nm, (p, n, c, i), t in parts:
        ap = add(p, 34962, 5126, "VEC3", {"min": p.min(0).tolist(), "max": p.max(0).tolist()})
        an = add(n, 34962, 5126, "VEC3")
        ac = add(c, 34962, 5121, "VEC4", {"normalized": True})
        ii = i.astype(np.uint32)
        ai = add(ii, 34963, 5125, "SCALAR")
        meshes.append({"name": nm, "primitives": [{"attributes": {"POSITION": ap, "NORMAL": an, "COLOR_0": ac},
                                                   "indices": ai, "material": 0}]})
        nodes.append({"name": nm, "mesh": len(meshes) - 1, "translation": [float(x) for x in t]})
    gl = {"asset": {"version": "2.0", "generator": "gen_pickup_truck.py"}, "scene": 0,
          "scenes": [{"nodes": list(range(len(nodes)))}], "nodes": nodes, "meshes": meshes,
          "materials": [{"name": "vox", "pbrMetallicRoughness": {"baseColorFactor": [1, 1, 1, 1], "metallicFactor": 0, "roughnessFactor": 1}}],
          "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": len(blob_)}]}
    js = json.dumps(gl, separators=(",", ":")).encode()
    while len(js) % 4:
        js += b" "
    while len(blob_) % 4:
        blob_ += b"\0"
    out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(blob_))
    out += struct.pack("<II", len(js), 0x4E4F534A) + js
    out += struct.pack("<II", len(blob_), 0x004E4942) + bytes(blob_)
    open(path, "wb").write(out)


# 색을 6단계로 끊어 같은 색 면이 합쳐지게 (정점 수 줄이기)
col = np.round(col / 6.0) * 6.0
origin = (-L / 2 * VOX, 0.0, -W / 2 * VOX)
parts = [("Body", mesh_grid(fill, col, origin), (0, 0, 0))]
dmask = drv & ~fill
parts.append(("Driver", mesh_grid(dmask, drv_col, origin), (0, 0, 0)))
wm, wc = make_wheel()
wo = (-(R + 0.5) * VOX, -(R + 0.5) * VOX, -TW / 2 * VOX)
wmesh = mesh_grid(wm, wc, wo)
for nm, cx, zside in (("Wheel_FL", FX, -1), ("Wheel_FR", FX, 1), ("Wheel_RL", RX, -1), ("Wheel_RR", RX, 1)):
    tz = zside * (W / 2 - WZ_OUT - TW / 2) * VOX
    parts.append((nm, wmesh, ((cx + 0.5 - L / 2) * VOX, (WY + 0.5) * VOX - 0.012, tz)))

import os
os.makedirs(root + "/models/truck", exist_ok=True)
out = root + "/models/truck/%s.glb" % name
write_glb(out, parts)
meta = {"vox": VOX, "length": L * VOX, "width": W * VOX, "height": H * VOX, "wheel_radius": (R + 0.5) * VOX,
        "wheelbase": (FX - RX) * VOX}
json.dump(meta, open(root + "/models/truck/pickup.json", "w"), indent=1)
print(out, "verts:", sum(len(p[1][0]) for p in parts), meta)

# ---- 미리보기 (옆·위·앞 정사영) ----
pv = args.get("--preview")
if pv:
    from PIL import Image
    occ = fill | drv
    cc = np.where(drv[..., None] & ~fill[..., None], drv_col, col)
    # 옆 (z 작은 쪽에서): 각 (x,y)에서 가장 앞 칸
    def proj(axis_view, flip=False):
        o = np.moveaxis(occ, axis_view, -1)
        c = np.moveaxis(cc, axis_view, -2)
        if flip:
            o = o[..., ::-1]; c = c[..., ::-1, :]
        first = np.argmax(o, axis=-1)
        has = o.any(-1)
        img = np.take_along_axis(c, first[..., None, None], axis=-2)[..., 0, :]
        img[~has] = (235, 225, 205)
        return img.astype(np.uint8)
    side = proj(2)                      # (x, y)
    side = np.transpose(side, (1, 0, 2))[::-1]
    # 바퀴 그려 넣기 (옆)
    for cx in (FX, RX):
        for yy in range(2 * R + 1):
            for xx in range(2 * R + 1):
                if wm[xx, yy, 0]:
                    X = cx - R + xx; Y = WY - R + yy
                    if 0 <= X < L and 0 <= Y < H:
                        side[H - 1 - Y, X] = wc[xx, yy, 0]
    top = proj(1, flip=True)            # (x, z)
    top = np.transpose(top, (1, 0, 2))
    front = proj(0, flip=True)          # (y, z)
    front = front[::-1]
    canvas = np.full((H + W + H + 20, L + W + 10, 3), 235, np.uint8)
    canvas[:H, :L] = side
    canvas[H + 10:H + 10 + W, :L] = top
    canvas[:H, L + 10:L + 10 + W] = front
    Image.fromarray(canvas).resize((canvas.shape[1] * 4, canvas.shape[0] * 4), Image.NEAREST).save(pv)
    print("preview", pv)
