"""v57: 바위(자갈·돌·바위·암괴)와 주유기를 2D 도트 스프라이트로 그린다.
캐릭터처럼 진한 검정(0,0,0) 1px 외곽선. 게임 카메라(28° 내려다봄)와 같은 각도로
평면 다면체(깎인 바위) / 상자 조합(주유기)을 직교 투영해서 칸마다 면 밝기를 단계로 끊는다.

사용: python3 gen_prop_sprites.py <프로젝트 폴더>
결과: sprites/props/rocks_atlas.png, rocks_atlas.json, pump.png, pump_burnt.png
"""
import json, math, re, sys, colorsys
import numpy as np
from PIL import Image

ROOT = sys.argv[1]
TEXEL = 15.0 / 542.0
PITCH = math.radians(28.0)
CT, ST = math.cos(PITCH), math.sin(PITCH)
FWD = np.array([0.0, -ST, -CT])           # 카메라가 보는 방향
UP = np.array([0.0, CT, -ST])             # 화면 위
LIGHT = np.array([-0.55, 0.78, 0.30]); LIGHT /= np.linalg.norm(LIGHT)   # 왼쪽 위 + 살짝 앞
BLACK = (0, 0, 0, 255)


def weathered(c, w):
    if w <= 0:
        return c
    g = 0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2]
    out = [ci + (g - ci) * 0.4 * w for ci in c]
    out = [o + (d - o) * 0.22 * w for o, d in zip(out, (0.7, 0.6, 0.48))]
    return [o * (1 - 0.08 * w) for o in out]


def ramp(base, n=6):
    """어두움 → 밝음 색 단계. 그늘은 차갑게(보라 쪽), 밝은 쪽은 따뜻하게."""
    h, l, s = colorsys.rgb_to_hls(*base)
    out = []
    for i in range(n):
        t = i / (n - 1)               # 0 그늘 ~ 1 하이라이트
        hh = (h + (-0.035 + 0.05 * t)) % 1.0
        ll = l * (0.36 + 0.92 * t)
        ss = s * (0.75 + 0.25 * (1 - abs(t - 0.6)))
        r, g, b = colorsys.hls_to_rgb(hh, min(ll, 0.92), min(ss, 1.0))
        out.append(tuple(int(max(0, min(1, v)) * 255) for v in (r, g, b)) + (255,))
    return out


def outline(img):
    """투명한 칸 중 불투명 칸에 4방향으로 닿은 곳을 검정으로 (바깥 실루엣 1px)."""
    a = np.array(img)
    op = a[:, :, 3] > 0
    nb = np.zeros_like(op)
    nb[1:, :] |= op[:-1, :]; nb[:-1, :] |= op[1:, :]
    nb[:, 1:] |= op[:, :-1]; nb[:, :-1] |= op[:, 1:]
    edge = nb & ~op
    a[edge] = BLACK
    return Image.fromarray(a)


# ---------------- 바위: 볼록 다면체 ----------------

def make_planes(rng, a, b, c, kind):
    """반타원체(바닥 y=0)를 여러 평면으로 깎는다. 방향마다 지지 거리를 조금씩 줄여 면이 생긴다."""
    n = {"pebble": 11, "stone": 15, "boulder": 19, "crag": 26}[kind]
    planes = []
    for i in range(n):
        # 위쪽 반구 위주, 옆면도 섞음
        u = rng.uniform(-0.25, 1.0)
        phi = rng.uniform(0, 2 * math.pi)
        r = math.sqrt(max(0.0, 1 - u * u))
        nrm = np.array([r * math.cos(phi), u, r * math.sin(phi)])
        nrm /= np.linalg.norm(nrm)
        sup = math.sqrt((a * nrm[0]) ** 2 + (b * nrm[1]) ** 2 + (c * nrm[2]) ** 2)
        cut = rng.uniform(0.80, 0.97) if kind != "pebble" else rng.uniform(0.86, 0.98)
        planes.append((nrm, sup * cut))
    # 윗면은 사막 바위답게 평평하게 잘라 해를 받게 (크기가 클수록)
    if kind in ("boulder", "crag", "stone"):
        planes.append((np.array([rng.uniform(-0.15, 0.15), 1.0, rng.uniform(-0.1, 0.2)]) / 1.02, b * rng.uniform(0.82, 0.93)))
    # 기본 타원 모양을 유지하는 촘촘한 평면들 (너무 각지지 않게)
    for i in range(24):
        phi = 2 * math.pi * i / 24
        for u in (0.0, 0.45, 0.8):
            r = math.sqrt(1 - u * u)
            nrm = np.array([r * math.cos(phi), u, r * math.sin(phi)])
            sup = math.sqrt((a * nrm[0]) ** 2 + (b * nrm[1]) ** 2 + (c * nrm[2]) ** 2)
            planes.append((nrm, sup))
    return planes


def render_rock(seed, W, H, D, base, kind):
    """W 가로, H 높이, D 깊이 (모두 화면 px 단위의 월드 크기). 반환: RGBA 이미지 (바닥 줄 = 앞쪽 바닥 모서리 + 외곽선 1줄)"""
    rng = np.random.default_rng(seed)
    a, b, c = W / 2.0, H, D / 2.0
    planes = make_planes(rng, a, b, c, kind)
    planes.append((np.array([0.0, -1.0, 0.0]), 0.0))   # 바닥
    N = np.array([p[0] for p in planes]); Dd = np.array([p[1] for p in planes])
    # 화면 범위
    v_top = b * CT + c * ST + 2
    v_bot = -c * ST
    w = int(math.ceil(2 * a)) + 4
    h = int(math.ceil(v_top - v_bot)) + 3
    img = np.zeros((h, w, 4), np.uint8)
    fid = -np.ones((h, w), int)
    shade = np.zeros((h, w))
    hitp = np.zeros((h, w, 3))
    for j in range(h):
        v = v_top - j - 0.5 + 0.0
        for i in range(w):
            u = i - w / 2.0 + 0.5
            o = u * np.array([1.0, 0, 0]) + v * UP - FWD * 1000.0
            dn = N @ FWD
            on = N @ o
            t0, t1, best = -1e9, 1e9, -1
            ok = True
            for k in range(len(planes)):
                if abs(dn[k]) < 1e-9:
                    if on[k] > Dd[k]:
                        ok = False; break
                    continue
                t = (Dd[k] - on[k]) / dn[k]
                if dn[k] < 0:
                    if t > t0:
                        t0, best = t, k
                else:
                    t1 = min(t1, t)
            if not ok or t0 > t1 or best < 0:
                continue
            fid[j, i] = best
            shade[j, i] = float(N[best] @ LIGHT)
            hitp[j, i] = o + FWD * t0
    pal = ramp(base, 6)
    op = fid >= 0
    # 실제 그림이 있는 범위에 맞춰 자르기
    ys, xs = np.nonzero(op)
    if len(ys) == 0:
        return None
    noise = rng.random((h, w))
    for j in range(h):
        for i in range(w):
            if not op[j, i]:
                continue
            s = shade[j, i]
            lvl = 0 if s < -0.15 else 1 if s < 0.2 else 2 if s < 0.5 else 3 if s < 0.78 else 4
            # 지층 띠 (사암): 높이에 따라 가끔 한 단 어둡게
            y = hitp[j, i][1]
            if kind != "pebble" and H > 12 and N[fid[j, i]][1] < 0.6:
                xw = hitp[j, i][0]
                band = math.sin(y * 0.33 + 1.1 * math.sin(xw * 0.09 + seed % 11) + seed % 7)
                if band > 0.78:
                    lvl = max(0, lvl - 1)
            # 낱알 점묘
            if noise[j, i] < 0.07:
                lvl = max(0, lvl - 1)
            elif noise[j, i] > 0.965 and lvl < 4:
                lvl += 1
            # 가장 밝은 단계는 윗면 일부에만
            if lvl == 4 and noise[j, i] < 0.25:
                lvl = 3
            img[j, i] = pal[lvl + 1] if lvl < 5 else pal[5]
    # 면 경계선: 어두운 쪽 면의 칸을 한 단 더 어둡게 (안쪽 선)
    out = img.copy()
    for j in range(1, h - 1):
        for i in range(1, w - 1):
            if not op[j, i]:
                continue
            for dj, di in ((0, 1), (1, 0), (-1, 0), (0, -1)):
                f2 = fid[j + dj, i + di]
                if f2 >= 0 and f2 != fid[j, i] and shade[j, i] < shade[j + dj, i + di] - 0.25:
                    out[j, i] = pal[0]
                    break
    # 금(crack): 큰 바위에만 짧은 무작위 선
    if kind in ("boulder", "crag") and W > 30:
        for _ in range(int(W / 25) + 1):
            j, i = int(rng.integers(h // 4, h - 4)), int(rng.integers(4, w - 4))
            for step in range(int(rng.integers(3, 4 + int(H / 8)))):
                if 0 <= j < h and 0 <= i < w and op[j, i]:
                    out[j, i] = pal[0]
                j += int(rng.integers(0, 2)); i += int(rng.choice([-1, 0, 1]))
    im = Image.fromarray(out)
    im = outline(im)
    bb = im.getbbox()
    # 바닥 기준: 앞쪽 바닥 모서리 v = v_bot → 행 (v_top - v_bot) 근처
    ground_row = v_top - v_bot   # 이 행 위 경계가 바닥선
    im = im.crop((bb[0], bb[1], bb[2], bb[3]))
    return im, ground_row - bb[1]


def parse_rocks(path):
    t = open(path, encoding="utf-8").read()
    res = []
    for blk in t.split("[node ")[1:]:
        m = re.search(r'vox = "(pebble|stone|boulder|crag)_(\d+)"', blk)
        if not m:
            continue
        name = re.search(r'name="([^"]+)"', blk).group(1)
        parent = re.search(r'parent="([^"]*)"', blk).group(1)
        size = [float(x) for x in re.search(r"size = Vector3\(([^)]*)\)", blk).group(1).split(",")]
        col = re.search(r"color = Color\(([^)]*)\)", blk)
        col = [float(x) for x in col.group(1).split(",")[:3]] if col else [0.6, 0.6, 0.6]
        wm = re.search(r"weathering = ([\d.]+)", blk)
        rot = re.search(r"rotation_degrees = Vector3\(([^)]*)\)", blk)
        ry = float(rot.group(1).split(",")[1]) if rot else 0.0
        vs = re.search(r"vox_scale = Vector3\(([^)]*)\)", blk)
        vs = [float(x) for x in vs.group(1).split(",")] if vs else [1.0, 1.0, 1.0]
        res.append(dict(path=parent + "/" + name, kind=m.group(1), var=int(m.group(2)), size=size, color=col, vs=vs,
                        weathering=float(wm.group(1)) if wm else 0.0, ry=ry))
    return res


_AABB = {}


def model_aabb(kind, var):
    """models/terrain/<vox>.glb의 정점 범위 (v56까지 실제로 보이던 바위 크기)"""
    import struct
    key = "%s_%d" % (kind, var)
    if key not in _AABB:
        b = open(ROOT + "/models/terrain/%s.glb" % key, "rb").read()
        n = struct.unpack("<I", b[12:16])[0]
        j = json.loads(b[20:20 + n])
        lo, hi = [1e9] * 3, [-1e9] * 3
        for m in j["meshes"]:
            for p in m["primitives"]:
                a = j["accessors"][p["attributes"]["POSITION"]]
                lo = [min(x, y) for x, y in zip(lo, a["min"])]
                hi = [max(x, y) for x, y in zip(hi, a["max"])]
        _AABB[key] = (lo, hi)
    return _AABB[key]


def footprint(sx, sz, ry):
    r = math.radians(ry)
    hx = abs(math.cos(r)) * sx / 2 + abs(math.sin(r)) * sz / 2
    hz = abs(math.sin(r)) * sx / 2 + abs(math.cos(r)) * sz / 2
    return hx, hz


def build_rocks():
    rocks = parse_rocks(ROOT + "/scenes/levels/field.tscn")
    sprites = []
    for idx, r in enumerate(rocks):
        lo, hi = model_aabb(r["kind"], r["var"])
        vs = r["vs"]
        ex = [(hi[i] - lo[i]) * vs[i] for i in range(3)]
        cx, cz = (hi[0] + lo[0]) * 0.5 * vs[0], (hi[2] + lo[2]) * 0.5 * vs[2]
        rr = math.radians(r["ry"])
        offx = cx * math.cos(rr) + cz * math.sin(rr)
        offz = -cx * math.sin(rr) + cz * math.cos(rr)
        hx, hz = footprint(ex[0], ex[2], r["ry"])
        W = max(4.0, 2 * hx / TEXEL)
        D = max(3.0, 2 * hz / TEXEL)
        H = max(2.5, ex[1] / TEXEL)
        base = weathered(r["color"], r["weathering"])
        seed = (hash(r["path"]) & 0xFFFF) if False else (abs(zlib_crc(r["path"])) % 100000)
        got = render_rock(seed, W, H, D, base, r["kind"])
        if got is None:
            continue
        im, ground = got
        sprites.append((r, im, ground, (offx, offz + hz)))
        if idx % 50 == 0:
            print(idx, len(rocks), r["kind"], im.size, flush=True)
    # 아틀라스: 높이순 선반 배치
    sprites.sort(key=lambda s: -s[1].size[1])
    AW = 1024
    x = y = shelf = 0
    places = []
    for s in sprites:
        w, h = s[1].size
        if x + w + 1 > AW:
            x = 0; y += shelf + 1; shelf = 0
        places.append((x, y)); x += w + 1; shelf = max(shelf, h)
    AH = y + shelf + 1
    AH = 1 << (AH - 1).bit_length()
    atlas = Image.new("RGBA", (AW, AH), (0, 0, 0, 0))
    meta = {}
    for s, (px, py) in zip(sprites, places):
        r, im, ground, off = s
        atlas.paste(im, (px, py))
        meta[r["path"]] = dict(rect=[px, py, im.size[0], im.size[1]], ground=round(float(ground), 2),
                               off=[round(off[0], 4), round(off[1], 4)], kind=r["kind"])
    atlas.save(ROOT + "/sprites/props/rocks_atlas.png")
    json.dump(dict(atlas=[AW, AH], sprites=meta), open(ROOT + "/sprites/props/rocks_atlas.json", "w"), indent=0)
    print("atlas", AW, AH, len(meta))


def zlib_crc(s):
    import zlib
    return zlib.crc32(s.encode())


if __name__ == "__main__":
    import os
    os.makedirs(ROOT + "/sprites/props", exist_ok=True)
    what = sys.argv[2] if len(sys.argv) > 2 else "all"
    if what in ("all", "rocks"):
        build_rocks()


# ---------------- 주유기: 상자·공 조합 ----------------

def ray_box(o, d, lo, hi):
    t0, t1, n = -1e9, 1e9, None
    for ax in range(3):
        if abs(d[ax]) < 1e-9:
            if o[ax] < lo[ax] or o[ax] > hi[ax]:
                return None
            continue
        ta, tb = (lo[ax] - o[ax]) / d[ax], (hi[ax] - o[ax]) / d[ax]
        sgn = -1.0
        if ta > tb:
            ta, tb = tb, ta; sgn = 1.0
        if ta > t0:
            t0 = ta; n = np.zeros(3); n[ax] = sgn
        t1 = min(t1, tb)
    if t0 > t1 or n is None:
        return None
    return t0, n


def ray_sphere(o, d, c, r):
    oc = o - c
    b = oc @ d
    q = oc @ oc - r * r
    disc = b * b - q
    if disc < 0:
        return None
    t = -b - math.sqrt(disc)
    p = o + d * t
    return t, (p - c) / r


def C(r, g, b):
    return (r / 255.0, g / 255.0, b / 255.0)


def render_parts(parts, w, v_top, v_bot, seed):
    """parts: [(kind, a, b, mat)] kind 'box'(lo,hi) / 'sph'(center,r). mat(p, n, rng) -> (base rgb, 단계 보정)"""
    rng = np.random.default_rng(seed)
    h = int(math.ceil(v_top - v_bot)) + 3
    W = w + 4
    img = np.zeros((h, W, 4), np.uint8)
    pid = -np.ones((h, W), int)
    sh = np.zeros((h, W))
    for j in range(h):
        v = v_top - j - 0.5
        for i in range(W):
            u = i - W / 2.0 + 0.5
            o = np.array([u, 0, 0]) + v * UP - FWD * 1000.0
            best = None
            for k, (kind, a, b, mat) in enumerate(parts):
                r = ray_box(o, FWD, np.array(a), np.array(b)) if kind == "box" else ray_sphere(o, FWD, np.array(a), b)
                if r and (best is None or r[0] < best[0]):
                    best = (r[0], r[1], k)
            if best is None:
                continue
            t, n, k = best
            p = o + FWD * t
            base, bias = parts[k][3](p, n, rng)
            if base is None:
                continue
            s = float(n @ LIGHT)
            lvl = 0 if s < -0.2 else 1 if s < 0.25 else 2 if s < 0.6 else 3
            lvl = max(0, min(4, lvl + bias))
            pal = ramp(base, 6)
            img[j, i] = pal[lvl + 1]
            pid[j, i] = k
            sh[j, i] = s
    # 부품 경계: 어두운 쪽에 짙은 선
    out = img.copy()
    for j in range(1, h - 1):
        for i in range(1, W - 1):
            if pid[j, i] < 0:
                continue
            for dj, di in ((-1, 0), (0, -1), (0, 1), (1, 0)):
                k2 = pid[j + dj, i + di]
                if k2 >= 0 and k2 != pid[j, i] and (sh[j, i] < sh[j + dj, i + di] - 0.2 or (dj == -1 and parts[pid[j, i]][0] == "box" and parts[k2][0] == "box" and sh[j, i] <= sh[j + dj, i + di])):
                    c = img[j, i].astype(float) * 0.55
                    out[j, i] = (int(c[0]), int(c[1]), int(c[2]), 255)
                    break
    im = outline(Image.fromarray(out))
    bb = im.getbbox()
    ground = v_top - v_bot
    return im.crop(bb), ground - bb[1]


RED = C(176, 52, 40)
RED_D = C(140, 40, 34)
CREAM = C(226, 212, 168)
STEEL = C(150, 148, 140)
CONC = C(150, 144, 132)
RUBBER = C(46, 42, 40)
GLASS = C(40, 44, 40)


def pump_parts(burnt):
    def red(p, n, rng):
        # 녹·먼지 얼룩: 아래쪽일수록 많이
        r = rng.random()
        edge = 1 if (n[2] > 0.5 and p[0] < -10.6) else (-1 if (n[2] > 0.5 and p[0] > 10.6) else 0)
        if burnt:
            if r < 0.18:
                return C(120, 64, 38), 0        # 녹
            if r < 0.30:
                return C(70, 60, 52), 0         # 재
            return C(52, 46, 42), 0
        blot = math.sin(p[0] * 0.9 + p[1] * 0.5) * math.sin(p[1] * 0.7 - p[0] * 0.3)
        if (blot > 0.55 and p[1] < 20) or r < 0.025 + max(0.0, (10 - p[1]) / 40.0):
            return C(150, 92, 60), edge
        return RED, edge

    def front_panel(p, n, rng):
        if n[2] > 0.5:   # 앞면만: 크림색 판에 어두운 숫자 창
            if -8 <= p[0] <= 8 and 47 <= p[1] <= 53:
                if burnt:
                    return C(24, 22, 20), 0
                # 숫자: 3자리 두 줄, 밝은 칸
                cx, cy = int(p[0] + 8), int(p[1] - 47)
                digit = (cy in (1, 4)) and cx % 4 in (1, 2) and 2 <= cx <= 14
                return (C(230, 214, 150) if digit else GLASS), (1 if digit else 0)
            return (C(70, 62, 54) if burnt else CREAM), 0
        return red(p, n, rng)

    def cabinet(p, n, rng):
        if n[2] > 0.5:
            if -9 <= p[0] <= 9 and 24 <= p[1] <= 27:
                return (C(80, 70, 60) if burnt else C(232, 226, 210)), 0      # 흰 띠 (상표 없음)
            if -9 <= p[0] <= 9 and 8 <= p[1] <= 30:
                if int(p[1]) % 4 == 0 and p[1] < 20:
                    return (C(30, 28, 26) if burnt else C(110, 34, 28)), -1   # 통풍구 줄
                return (C(60, 50, 44) if burnt else RED_D), 0
        return red(p, n, rng)

    def plain(col):
        return lambda p, n, rng: (col, 0)

    def globe(p, n, rng):
        if 62.2 <= p[1] <= 64.0:
            return RED, 0
        return C(236, 230, 214), 1

    def hose(p, n, rng):
        return RUBBER, 0

    parts = [
        ("box", (-14, 0, -12), (14, 3, 12), plain(C(110, 104, 96) if burnt else CONC)),
    ]
    if not burnt:
        parts += [
            ("box", (-12, 3, -10), (12, 44, 10), cabinet),
            ("box", (-13, 44, -11), (13, 58, 11), front_panel),
            ("box", (-13.5, 56, 10.9), (13.5, 58, 11.6), plain(STEEL)),
            ("box", (-2, 58, -2), (2, 60, 2), plain(STEEL)),
            ("sph", (0, 63.5, 0), 5.0, globe),
            ("box", (12, 29, -3), (15, 41, 4), plain(C(92, 90, 86))),     # 노즐 걸이
            ("box", (12.5, 33, 3), (16, 39, 6.5), plain(C(64, 62, 60))),   # 노즐 손잡이
        ]
        # 늘어진 호스: 머리 옆에서 바닥 쪽으로 처졌다가 걸이로
        pts = []
        for i in range(26):
            t = i / 25.0
            x = 13.5 + 4.5 * math.sin(math.pi * t)
            y = 46 - 30 * math.sin(math.pi * t * 0.5) * (1 - 0.0 * t)
            y = 46 * (1 - t) + 36 * t - 22 * math.sin(math.pi * t)
            pts.append((x, y, 4.5))
        for q in pts:
            parts.append(("sph", q, 1.4, hose))
    else:
        # 터진 주유기: 위가 찢겨 낮아지고 기울어진 그을린 몸통, 떨어진 머리 조각
        parts += [
            ("box", (-12, 3, -10), (12, 18, 10), cabinet),
            ("box", (-11, 18, -9), (3, 24, 9), red),
            ("box", (-10, 24, -8), (-3, 27, 7), red),
            ("box", (4, 18, -9), (10, 21, 8), red),
            ("box", (-16, 0, 6), (-11, 2, 11), plain(C(40, 36, 34))),   # 떨어진 파편
            ("box", (13, 0, 4), (19, 3, 10), front_panel),
            ("box", (8, 0, 9), (11, 1.5, 12), plain(C(60, 56, 50))),
        ]
    return parts


def build_pumps():
    for burnt, name in ((False, "pump"), (True, "pump_burnt")):
        parts = pump_parts(burnt)
        top = (69 if not burnt else 28) * CT + 12 * ST + 2
        im, ground = render_parts(parts, 40, top, -12.5 * ST, 57 if not burnt else 58)
        im.save(ROOT + "/sprites/props/%s.png" % name)
        json.dump(dict(ground=round(float(ground), 2), size=list(im.size)), open(ROOT + "/sprites/props/%s.json" % name, "w"))
        print(name, im.size, ground)


if __name__ == "__main__" and (len(sys.argv) > 2 and sys.argv[2] in ("pumps", "all") or len(sys.argv) == 2):
    build_pumps()
