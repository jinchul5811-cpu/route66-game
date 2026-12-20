"""v79/v82/v84: 탈 수 있는 오토바이 — 8방향 수직 스택 그림 + 주인공이 탄 모습(2D) 생성.

모형은 tools/gen_bike_parked.py의 복셀 오토바이를 그대로 쓴다 (그 파일의 '비스듬히 세우기' 앞부분만 실행).
방향 8개(주인공 시트 줄 순서: 0 남, 1 남동, 2 동, 3 북동, 4 북, 5 북서, 6 서, 7 남서)로 모형을 돌려 층을 자른다.
게임의 이동은 깊이 방향이 √2배라(player.gd DEPTH), 대각선은 실제 이동 방향(약 35°)으로 돌린다.

출력
  sprites/bike/ride_bike.png     96x64 판, 가로 DMAX장(층) x 세로 8줄(방향). 0번 층이 카메라 쪽.
  sprites/bike/ride_rider.png    96x112 판, 가로 NF장(0 멈춤, 1·2 달릴 때 들썩임) x 세로 8줄. 몸통·먼 쪽 팔다리 (안장 깊이)
  sprites/bike/ride_rider_near.png  같은 배치. 카메라 쪽 다리·팔 (발판 깊이에 놓임)
  sprites/bike/ride_rider_hands.png  같은 배치. v83: 핸들 잡은 아래팔·손 (핸들 깊이에 놓임)
  sprites/bike/ride_bike.json    {"layers": DMAX, "frames": NF, "near_depth": [방향별 층 번호(소수)]}
판 k는 게임에서 (가운데 층 - k) * texel/sin(28°) 앞에 놓여 화면에서 k픽셀 위로 보인다.
라이더 판(96x112)은 해당 깊이 층 좌표 기준 y+48 (위로 48칸 여유).
사용법: python3 tools/gen_bike_ride.py <프로젝트 폴더> [미리보기.png]
"""
import json, math, os, random, sys
import numpy as np
from PIL import Image

root = sys.argv[1] if len(sys.argv) > 1 else "."
src = open(os.path.join(root, "tools", "gen_bike_parked.py"), encoding="utf-8").read()
cut = src.index("# ---- 비스듬히 세우기")
ns = {"__name__": "bike_model", "sys": sys}
_argv = sys.argv
sys.argv = [sys.argv[0], root]
exec(compile(src[:cut], "gen_bike_parked.py", "exec"), ns)
sys.argv = _argv
occ0, col0, part0 = ns["occ"], ns["col"], ns["part"]
D0, H, W, G = ns["D"], ns["H"], ns["W"], ns["G"]
C = ns["C"]

ZK = 1.0 / math.sin(math.radians(28.0))     # 층 간격 / 가로 칸 간격
CX0, CZ0 = W * 0.5, (D0 - 1) * 0.5
SAND = C(186, 156, 116)
SUB = [(-0.25, -0.25), (0.25, -0.25), (-0.25, 0.25), (0.25, 0.25), (0.0, 0.0)]


def dir_theta(row):
    a = math.radians(row * 45.0)
    sx, sy = math.sin(a), math.cos(a)               # 화면 방향 (남 = 아래)
    wx, wz = sx, sy * math.sqrt(2.0)                # 실제 이동 방향 (깊이 √2배)
    return math.atan2(-wz, wx)                      # 모형 앞(+x)이 이 방향을 보게 (Z = 먼 쪽)


def rotate(theta):
    ct, st = math.cos(theta), math.sin(theta)
    corners = [((x - CX0) * st + (z - CZ0) * ZK * ct) / ZK for x in (0, W) for z in (0, D0 - 1)]
    D2 = int(math.ceil(max(corners) - min(corners))) + 3
    cz2 = (D2 - 1) * 0.5
    occ = np.zeros((D2, H, W), bool)
    col = np.zeros((D2, H, W, 3), np.float32)
    part = np.zeros((D2, H, W), np.int16)
    for z2 in range(D2):
        for x2 in range(W):
            for ox, oz in SUB:
                X = x2 + ox - CX0
                Z = (z2 + oz - cz2) * ZK
                xs = X * ct + Z * st + CX0
                zs = (-X * st + Z * ct) / ZK + CZ0
                xi, zi = int(round(xs)), int(round(zs))
                if not (0 <= xi < W and 0 <= zi < D0):
                    continue
                m = occ0[zi, :, xi] & ~occ[z2, :, x2]
                if m.any():
                    occ[z2, m, x2] = True
                    col[z2, m, x2] = col0[zi, m, xi]
                    part[z2, m, x2] = part0[zi, m, xi]
    used = [z for z in range(D2) if occ[z].any()]
    z0, z1 = used[0], used[-1]

    def project(x, y, z):
        """모형 좌표 → (돌린 뒤 x, 층 번호(잘라낸 기준), y)"""
        X = (x - CX0) * ct - (z - CZ0) * ZK * st
        Z = (x - CX0) * st + (z - CZ0) * ZK * ct
        return X + CX0, Z / ZK + cz2 - z0, y
    return occ[z0:z1 + 1], col[z0:z1 + 1], part[z0:z1 + 1], project


def shade_outline(occ, col, part, rng):
    D = occ.shape[0]
    out = np.zeros((D, H, W, 4), np.uint8)
    for z in range(D):
        for y in range(H):
            for x in range(W):
                if not occ[z, y, x]:
                    continue
                c = col[z, y, x].copy()
                if not (z == 0 or not occ[z - 1, y, x]):
                    c *= 1.08
                c *= 1.0 - 0.25 * z / D
                if y > G - 9 and rng.random() < 0.22:
                    c = c * 0.7 + SAND * 0.3
                out[z, y, x, :3] = np.clip(c, 0, 255)
                out[z, y, x, 3] = 255
    # 화면 좌표 sy = y - z (음수까지), zbuf
    SY0 = -D
    HS = H + D
    zbuf = np.full((HS, W), -1, np.int32)
    for z in range(D - 1, -1, -1):
        ys, xs = np.nonzero(occ[z])
        zbuf[ys - z - SY0, xs] = z
    adds = []
    for s in range(HS):
        for x in range(W):
            z = zbuf[s, x]
            sy = s + SY0
            if z >= 0:
                pa = part[z, sy + z, x]
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ns_ = x + dx, s + dy
                    if 0 <= nx < W and 0 <= ns_ < HS and zbuf[ns_, nx] >= 0:
                        nz = zbuf[ns_, nx]
                        if nz < z and (z - nz >= 2 or part[nz, ns_ + SY0 + nz, nx] != pa):
                            adds.append((z, sy + z, x, (40, 30, 30)))
                            break
                continue
            nb = [zbuf[s + dy, x + dx] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
                  if 0 <= x + dx < W and 0 <= s + dy < HS and zbuf[s + dy, x + dx] >= 0]
            if nb:
                z = max(nb)
                if 0 <= sy + z < H:
                    adds.append((z, sy + z, x, (0, 0, 0)))
    for z, y, x, c in adds:
        out[z, y, x, :3] = c
        out[z, y, x, 3] = 255
    return out


# ---------------- 라이더 ----------------
hero = Image.open(os.path.join(root, "sprites/hero/hero_sheet.png")).convert("RGBA")
IDLE_COL = 17
BELT = 54           # 주인공 서 있는 그림에서 허리띠 아래까지 (여기서 자른다)
RH, RY0 = 112, 48   # 라이더 판 높이, 층 좌표 y=0이 판의 48번째 줄
NF = 3


CROUCH_COL = 63                                   # 조사 동작(61~68) 중 반쯤 쪼그린 장
CROUCH_BELT = [62, 57, 58, 57, 60, 57, 57, 57]    # 방향별 허리띠 줄 (여기서 위·아래 판을 나눈다)
SEAT_DX = [0, -1, 1, 0, 0, 0, -1, 1]              # v84: 옆모습은 앞으로 당겨 팔이 덜 뻗게              # 방향별 좌우 미세 조정


# v83: 두 손이 핸들을 잡게. 쪼그린 그림의 아래팔·손을 지우고(팔꿈치→손), 팔꿈치에서 핸들 끝까지 아래팔·손을 새로 그린다.
# (팔꿈치 x, y), (원래 손 x, y), 지울 반지름, 그릴 판: hands = 핸들 깊이 판(오토바이 앞), over = 몸통 판 위, 방향 4(뒤)는 그대로
ARMS = {
    0: [((31, 53), (32, 62), 4.5, "hands"), ((64, 53), (63, 62), 4.5, "hands")],
    1: [((37, 50), (37, 59), 4.5, "hands"), ((64, 46), (65, 51), 3.5, "over")],
    2: [((45, 43), (51, 61), 5.0, "hands", "full")],   # v84: 옆모습은 어깨부터 팔 전체를 바꾼다
    3: [],                                              # v84: 등 돌린 대각선은 원래 쪼그린 팔이 이미 앞으로 뻗어 있다
    4: [],
    5: [],
    6: [((44, 44), (39, 61), 5.0, "hands", "full")],
    7: [((33, 45), (32, 51), 3.0, "over"), ((59, 52), (60, 59), 4.5, "hands")],
}


def seg_dist(px, py, a, b):
    ax, ay = a
    bx, by = b
    vx, vy = bx - ax, by - ay
    t = max(0.0, min(1.0, ((px - ax) * vx + (py - ay) * vy) / max(vx * vx + vy * vy, 1e-6)))
    return math.hypot(px - ax - vx * t, py - ay - vy * t)


def erase_forearms(fr, arms):
    """팔꿈치→손 캡슐을 지우고, 몸 쪽(가로) 이웃 색으로 메운다. 바깥이면 투명. 끝나면 외곽선 다시."""
    out = fr.copy()
    er = np.zeros(fr.shape[:2], bool)
    for el, hd, rad, *_ in arms:
        ext = (hd[0] + (hd[0] - el[0]) * 0.25, hd[1] + (hd[1] - el[1]) * 0.25)
        for y in range(96):
            for x in range(96):
                k0 = 0.0 if len(arms[0]) > 4 else 0.35
                if fr[y, x, 3] > 0 and seg_dist(x, y, (el[0] + (hd[0] - el[0]) * k0, el[1] + (hd[1] - el[1]) * k0), ext) <= rad:
                    er[y, x] = True
    cxm = 48
    for y in range(96):
        for x in range(96):
            if not er[y, x]:
                continue
            step = 1 if x < cxm else -1        # 몸 가운데 쪽에서 색을 가져온다
            c = None
            for k in range(1, 12):
                xx = x + step * k
                if not (0 <= xx < 96) or er[y, xx]:
                    continue
                if fr[y, xx, 3] == 0:
                    break
                if fr[y, xx, :3].sum() < 60:      # 외곽선은 건너뛴다
                    continue
                c = fr[y, xx]
                break
            out[y, x] = c if c is not None else (0, 0, 0, 0)
    # 외곽선 다시
    a = out[..., 3] > 0
    ring = np.zeros_like(a)
    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        ring |= np.roll(np.roll(a, dy, 0), dx, 1)
    ring &= ~a
    out[ring] = (0, 0, 0, 255)
    return out


def sleeve_color(fr, el):
    x, y = el
    cs = [fr[yy, xx, :3] for yy in range(y - 3, y + 1) for xx in range(x - 2, x + 3)
          if fr[yy, xx, 3] > 0 and fr[yy, xx, :3].sum() > 150 and fr[yy, xx, 0] > fr[yy, xx, 2] + 20]
    return np.mean(cs, 0).astype(np.float32) if cs else SLEEVE


def draw_forearm(img, el, grip, col):
    """팔꿈치→핸들: 굵기 5 소매 + 1px 외곽선, 끝에 주먹(살색 4x3)"""
    tmp = np.zeros_like(img)
    disc_line(tmp, el, grip, 4.6, col, 0.78)
    gx, gy = int(round(grip[0])), int(round(grip[1]))
    for yy in range(gy - 1, gy + 2):
        for xx in range(gx - 2, gx + 2):
            if 0 <= xx < W and 0 <= yy < RH:
                tmp[yy, xx, :3] = np.clip(SKIN * (0.82 if yy == gy + 1 else 1.0), 0, 255)
                tmp[yy, xx, 3] = 255
    a = tmp[..., 3] > 0
    ring = np.zeros_like(a)
    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        ring |= np.roll(np.roll(a, dy, 0), dx, 1)
    ring &= ~a
    img[ring & (img[..., 3] == 0)] = (0, 0, 0, 255)
    img[ring & (img[..., 3] > 0)] = (0, 0, 0, 255)
    img[a] = tmp[a]


# v84: 아래팔·손은 주인공 그림(서 있는 정면, 왼팔)에서 그대로 떼어 와 팔꿈치→핸들 방향으로 휘어 붙인다.
# 막대처럼 단색으로 그리던 v83 대신 체크무늬 소매, 소매 끝, 손 그림이 그대로 남는다.
ARM_SRC = (17, 0, 22, 40, 31, 56)     # 시트 칸, 줄, x0, y0, x1(미포함), y1(미포함): 팔꿈치 아래 소매 + 손
ARM_HAND_ROWS = 11                   # 아래쪽 11줄(손 + 소매 끝)은 늘리지 않는다
ARM_SRC_FULL = (17, 0, 22, 36, 31, 56)   # 어깨부터 (옆모습용)
_arm_src = {}


def arm_strip(full=False):
    if full not in _arm_src:
        c, r, x0, y0, x1, y1 = ARM_SRC_FULL if full else ARM_SRC
        f = np.array(hero.crop((c * 96 + x0, r * 96 + y0, c * 96 + x1, r * 96 + y1)))
        # 오른쪽(몸 쪽) 끝 조끼 회색은 지우고 외곽선으로
        for y in range(f.shape[0]):
            for x in range(f.shape[1]):
                px = f[y, x]
                if px[3] > 0 and abs(int(px[0]) - int(px[2])) < 18 and px[:3].sum() > 200:
                    f[y, x] = (0, 0, 0, 0)
        _arm_src[full] = f
    return _arm_src[full]


def warp_forearm(img, el, grip, body_cx, full=False):
    """팔꿈치 el → 손(핸들) grip 으로 팔 그림을 휘어 붙인다. 안쪽(몸 쪽)이 body_cx를 보게."""
    A = arm_strip(full)
    ha, wa = A.shape[:2]
    ex, ey = el
    gx, gy = grip
    dx, dy = gx - ex, gy - ey
    L = max(math.hypot(dx, dy), 4.0)
    ux, uy = dx / L, dy / L
    nx, ny = -uy, ux                      # 수직
    # 원본 팔은 x가 커질수록 몸 쪽. 목표에서 몸 쪽이 n 방향인지
    mid = (ex + gx) * 0.5
    inner = 1.0 if (body_cx - mid) * nx >= 0 else -1.0
    if abs(nx) < 0.2:                     # 거의 가로로 뻗은 팔: 위쪽을 바깥(밝은 쪽)으로
        inner = 1.0 if ny > 0 else -1.0
    hand_len = float(ARM_HAND_ROWS)
    fore_len = ha - hand_len
    reach = L + 2.0                       # 손 가운데가 핸들에 오게 조금 더
    tmp = np.zeros_like(img)
    x_lo, x_hi = int(min(ex, gx)) - 8, int(max(ex, gx)) + 9
    y_lo, y_hi = int(min(ey, gy)) - 8, int(max(ey, gy)) + 9
    for y in range(max(0, y_lo), min(RH, y_hi)):
        for x in range(max(0, x_lo), min(W, x_hi)):
            px, py = x - ex, y - ey
            u = px * ux + py * uy
            v = (px * nx + py * ny) * inner
            if u < -1.0 or u > reach:
                continue
            # u → 원본 줄 t
            if u >= reach - hand_len:
                t = ha - (reach - u)
            else:
                t = (u + 1.0) / max(reach - hand_len + 1.0, 1.0) * fore_len
            sx = v + (wa - 1) * 0.5
            ti, si = int(math.floor(t)), int(round(sx))
            if 0 <= ti < ha and 0 <= si < wa and A[ti, si, 3] > 0:
                tmp[y, x] = A[ti, si]
    a = tmp[..., 3] > 0
    ring = np.zeros_like(a)
    for ddx, ddy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        ring |= np.roll(np.roll(a, ddy, 0), ddx, 1)
    ring &= ~a
    img[ring & (img[..., 3] == 0)] = (0, 0, 0, 255)
    img[a] = tmp[a]


def crouch_frame(row):
    return np.array(hero.crop((CROUCH_COL * 96, row * 96, CROUCH_COL * 96 + 96, row * 96 + 96)))


def hero_frame(row):
    return np.array(hero.crop((IDLE_COL * 96, row * 96, IDLE_COL * 96 + 96, row * 96 + 96)))


def sample(f, pts):
    cs = [f[y, x, :3] for x, y in pts if f[y, x, 3] > 0 and f[y, x, :3].sum() > 60]
    return np.mean(cs, 0) if cs else np.array([90, 90, 90])


f0 = hero_frame(0)
JEANS = np.array([66, 74, 92], np.float32)
BOOT = np.array([92, 58, 36], np.float32)
SLEEVE = np.array([158, 72, 62], np.float32)
SKIN = np.array([206, 150, 112], np.float32)


def disc_line(img, p0, p1, w, c, shade=0.82):
    """굵기 w인 선 (아래쪽 반은 살짝 어둡게)"""
    (x0, y0), (x1, y1) = p0, p1
    n = int(max(abs(x1 - x0), abs(y1 - y0)) * 2) + 1
    r = w / 2.0
    for i in range(n + 1):
        t = i / n
        x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
        for yy in range(int(math.floor(y - r)), int(math.ceil(y + r)) + 1):
            for xx in range(int(math.floor(x - r)), int(math.ceil(x + r)) + 1):
                if (xx - x) ** 2 + (yy - y) ** 2 <= r * r + 0.3 and 0 <= xx < W and 0 <= yy < RH:
                    cc = c * (shade if yy > y + 0.3 else 1.0)
                    img[yy, xx, :3] = np.clip(cc, 0, 255)
                    img[yy, xx, 3] = 255


def outline(img):
    a = img[..., 3] > 0
    ring = np.zeros_like(a)
    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        ring |= np.roll(np.roll(a, dy, 0), dx, 1)
    ring &= ~a
    img[ring] = (0, 0, 0, 255)


def draw_leg(img, hip, knee, foot):
    disc_line(img, hip, knee, 5.0, JEANS)
    disc_line(img, knee, foot, 4.0, JEANS * 0.92)
    fx, fy = foot
    for yy in range(int(fy) - 1, int(fy) + 2):
        for xx in range(int(fx) - 2, int(fx) + 3):
            if 0 <= xx < W and 0 <= yy < RH:
                img[yy, xx, :3] = BOOT * (0.8 if yy == int(fy) + 1 else 1.0)
                img[yy, xx, 3] = 255


def draw_arm(img, sh, hand):
    disc_line(img, sh, hand, 4.0, SLEEVE)
    hx, hy = hand
    for yy in range(int(hy) - 1, int(hy) + 2):
        for xx in range(int(hx) - 1, int(hx) + 2):
            if 0 <= xx < W and 0 <= yy < RH:
                img[yy, xx, :3] = SKIN * (0.85 if yy > hy else 1.0)
                img[yy, xx, 3] = 255


# 모형 기준 점 (gen_bike_parked.py 좌표: x 앞쪽+, y 아래+, z 0 카메라 쪽 ~ 10 반대쪽)
SEAT = (37.0, 25.0, 5.0)
HIP = {"n": (38.0, 27.0, 2.5), "f": (38.0, 27.0, 7.5)}
KNEE = {"n": (49.0, 31.0, 0.5), "f": (49.0, 31.0, 9.5)}
FOOT = {"n": (45.0, 47.0, 0.0), "f": (45.0, 47.0, 10.0)}
SHOULDER = {"n": (39.0, 9.0, 1.5), "f": (39.0, 9.0, 8.5)}
GRIP = {"n": (62.0, 15.0, 2.0), "f": (62.0, 15.0, 8.0)}


def main():
    rng = random.Random(79)
    stacks, projs = [], []
    for row in range(8):
        occ, col, part, project = rotate(dir_theta(row))
        stacks.append(shade_outline(occ, col, part, rng))
        projs.append(project)
        print("dir", row, "layers", occ.shape[0])
    DMAX = max(s.shape[0] for s in stacks)
    if DMAX % 2 == 0:
        DMAX += 1
    kc = (DMAX - 1) // 2
    sheet = Image.new("RGBA", (W * DMAX, H * 8))
    rider = np.zeros((RH * 8, W * NF, 4), np.uint8)
    rider_n = np.zeros((RH * 8, W * NF, 4), np.uint8)
    rider_h = np.zeros((RH * 8, W * NF, 4), np.uint8)
    hand_depth = []
    near_depth = []
    previews = []
    for row in range(8):
        st = stacks[row]
        D = st.shape[0]
        pad = kc - (D - 1) // 2          # 가운데 층을 kc에 맞춘다
        for z in range(D):
            sheet.paste(Image.fromarray(st[z], "RGBA"), ((z + pad) * W, row * H))
        pj = projs[row]

        def scr(p):
            x, z, y = pj(*p)
            return x, y - (z + pad), z + pad      # 화면 x, 화면 y, 층(패딩 기준)
        # 어느 쪽이 카메라에 가까운가
        near_key = "n" if scr(HIP["n"])[2] <= scr(HIP["f"])[2] else "f"
        far_key = "f" if near_key == "n" else "n"
        q_near = min(scr(FOOT[near_key])[2], scr(HIP[near_key])[2]) - 0.6
        near_depth.append(round(q_near, 2))
        facing_away = row in (3, 4, 5)
        # v82: 쪼그려 앉은 그림(조사 동작 3번째 장)을 통째로 안장에 앉힌다 — 무릎 굽히고 팔을 앞으로 뻗은 자세가
        # 오토바이 탄 자세와 같다. 허리띠 위는 안장 깊이(몸통 판), 아래(엉덩이·다리)는 발판 깊이(카메라 쪽 판).
        fr0 = crouch_frame(row)
        arms = ARMS[row]
        fr = erase_forearms(fr0, arms) if arms else fr0
        belt = CROUCH_BELT[row]
        seat_x, seat_y, _ = scr(SEAT)
        qn = int(round(q_near))
        near_depth[-1] = float(qn)
        gq = [scr(GRIP[k])[2] for k in ("n", "f")]
        qh = int(round(min(gq) - 1.0))       # 손 판: 가까운 핸들 끝보다 한 층 앞
        hand_depth.append(float(qh))
        a = fr[..., 3] > 128
        xs = np.where(a.any(0))[0]
        cx = (xs.min() + xs.max()) * 0.5
        ox = int(round(seat_x - cx + SEAT_DX[row]))
        for fi in range(NF):
            bob = -1 if fi == 2 else 0
            body = np.zeros((RH, W, 4), np.uint8)
            near = np.zeros((RH, W, 4), np.uint8)
            hands = np.zeros((RH, W, 4), np.uint8)
            # 화면 y = 그림 y + oy_s, 허리띠가 안장 윗면 + 1
            oy_s = int(round(seat_y + 1 - belt))
            for y in range(96):
                for x in range(96):
                    if not a[y, x]:
                        continue
                    xx = x + ox
                    if not (0 <= xx < W):
                        continue
                    if y < belt:
                        yy = y + oy_s + bob + kc + RY0
                        if 0 <= yy < RH:
                            body[yy, xx] = fr[y, x]
                    else:
                        yy = y + oy_s + qn + RY0
                        if 0 <= yy < RH:
                            near[yy, xx] = fr[y, x]
            # 새 아래팔: 팔꿈치(몸과 같이 들썩임) → 핸들 끝
            gn, gf = scr(GRIP["n"]), scr(GRIP["f"])
            for el, hd, rad, where, *opt in arms:
                full = bool(opt)
                ex, ey = el[0] + ox, el[1] + oy_s + bob
                if where == "hands":
                    g = gn if len(arms) == 1 or row in (2, 6) else (min((gn, gf), key=lambda g_: abs(g_[0] - ex)))
                else:
                    g = min((gn, gf), key=lambda g_: abs(g_[0] - ex))
                    if row in (3, 5):
                        g = gf if gf[2] > gn[2] else gn   # 등 돌린 쪽: 먼 핸들
                col = sleeve_color(fr0, el)
                bcx = seat_x
                if where == "hands":
                    warp_forearm(hands, (ex, ey + qh + RY0), (g[0], g[1] + qh + RY0), bcx, full)
                else:
                    warp_forearm(body, (ex, ey + kc + RY0), (g[0], g[1] + kc + RY0), bcx, full)
            rider[row * RH:(row + 1) * RH, fi * W:(fi + 1) * W] = body
            rider_n[row * RH:(row + 1) * RH, fi * W:(fi + 1) * W] = near
            rider_h[row * RH:(row + 1) * RH, fi * W:(fi + 1) * W] = hands
        # 미리보기 (멈춘 모습): 층과 라이더를 깊이 순서대로
        pv = Image.new("RGBA", (W, H + DMAX + 48), (196, 166, 120, 255))
        top = DMAX + 48
        items = [(z + pad, "bike", Image.fromarray(st[z], "RGBA")) for z in range(D)]
        items.append((kc - 0.01, "body", Image.fromarray(rider[row * RH:(row + 1) * RH, 0:W], "RGBA")))
        items.append((qn, "near", Image.fromarray(rider_n[row * RH:(row + 1) * RH, 0:W], "RGBA")))
        items.append((qh, "hands", Image.fromarray(rider_h[row * RH:(row + 1) * RH, 0:W], "RGBA")))
        for q, kind, im in sorted(items, key=lambda t: -t[0]):
            if kind == "bike":
                pv.alpha_composite(im, (0, int(top - q)))
            else:
                pv.alpha_composite(im, (0, int(round(top - q - RY0))))
        previews.append(pv)
    sheet.save(os.path.join(root, "sprites/bike/ride_bike.png"))
    Image.fromarray(rider, "RGBA").save(os.path.join(root, "sprites/bike/ride_rider.png"))
    Image.fromarray(rider_n, "RGBA").save(os.path.join(root, "sprites/bike/ride_rider_near.png"))
    Image.fromarray(rider_h, "RGBA").save(os.path.join(root, "sprites/bike/ride_rider_hands.png"))
    json.dump({"layers": DMAX, "frames": NF, "near_depth": near_depth, "hand_depth": hand_depth},
              open(os.path.join(root, "sprites/bike/ride_bike.json"), "w"))
    if len(sys.argv) > 2:
        w = sum(p.width for p in previews)
        allp = Image.new("RGBA", (w, previews[0].height))
        for i, p in enumerate(previews):
            allp.paste(p, (i * W, 0))
        allp.resize((allp.width * 3, allp.height * 3), Image.NEAREST).save(sys.argv[2])
    print("ok layers", DMAX, "near", near_depth)


main()
