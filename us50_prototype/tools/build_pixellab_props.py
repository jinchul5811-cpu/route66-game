"""v58: PixelLab으로 그린 바위·주유기 그림으로 sprites/props/ 아틀라스를 만든다.
라이브러리: sprites/props/pixellab/ (crag_*, boulder_*, stone_*, pebble_* = PixelLab 1-direction object, pump_src = PixelLab map object)
바위 칸마다 v56 복셀 모델 크기에 가장 가까운 그림(원본 또는 1/2 축소)을 고르고, 해시로 변형·좌우 뒤집기를 섞는다.
색은 그림 그대로 두고 소품 색(color, weathering) 쪽으로 셰이더 tint를 준다.

사용: python3 tools/build_pixellab_props.py <프로젝트 폴더>
"""
import json, math, sys, glob, os, zlib
import numpy as np
from PIL import Image

ROOT = sys.argv[1]
sys.path.insert(0, os.path.join(ROOT, "tools"))
import gen_prop_sprites as G   # parse_rocks, model_aabb, footprint, weathered, TEXEL

LIB = ROOT + "/sprites/props/pixellab"
OUT = ROOT + "/sprites/props"
REF = np.array([0.60, 0.40, 0.29])   # PixelLab 바위 그림의 대표 색 (이 색인 소품은 tint 1)


def is_black(p):
    return p[3] > 0 and p[0] < 40 and p[1] < 40 and p[2] < 40


def half(im):
    """도트 그림 1/2 축소: 2×2 칸에서 불투명 2칸 이상이면 남기고, 검정이 아닌 색의 평균을 원래 팔레트의 가까운 색으로.
    새 실루엣 가장자리에서 원래 검정이 있던 칸은 검정으로 (외곽선 유지)."""
    a = np.array(im.convert("RGBA")).astype(int)
    h, w = a.shape[0] // 2, a.shape[1] // 2
    pal = np.unique(a[a[:, :, 3] > 0][:, :3], axis=0)
    out = np.zeros((h, w, 4), np.uint8)
    hadblk = np.zeros((h, w), bool)
    for y in range(h):
        for x in range(w):
            blk = a[y * 2:y * 2 + 2, x * 2:x * 2 + 2].reshape(-1, 4)
            op = blk[blk[:, 3] > 0]
            if len(op) < 2:
                continue
            nb = [p for p in op if not is_black(p)]
            hadblk[y, x] = len(nb) < len(op)
            if not nb:
                out[y, x] = (0, 0, 0, 255); continue
            m = np.mean([p[:3] for p in nb], axis=0)
            c = pal[np.argmin(((pal - m) ** 2).sum(1))]
            out[y, x] = (c[0], c[1], c[2], 255)
    op = out[:, :, 3] > 0
    for y in range(h):
        for x in range(w):
            if not op[y, x]:
                continue
            edge = any(not (0 <= y + dy < h and 0 <= x + dx < w) or not op[y + dy, x + dx] for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            if edge and hadblk[y, x]:
                out[y, x] = (0, 0, 0, 255)
    return Image.fromarray(out)


def trim(im):
    bb = im.getbbox()
    return im.crop(bb)


def ground_row(im):
    """바닥선: 그림 아래쪽 외곽선 바로 위. (돌 그림 밑의 짙은 그림자 띠는 땅에 붙게 한 줄 더 내림)"""
    return im.size[1] - 1.5


def build_library():
    lib = []
    for f in sorted(glob.glob(LIB + "/*.png")):
        name = os.path.basename(f)[:-4]
        if name.startswith("pump"):
            continue
        kind = name.split("_")[0]
        im = trim(Image.open(f).convert("RGBA"))
        lib.append(dict(id=name, kind=kind, scale=1, im=im))
        hi = trim(half(im))
        if hi.size[0] >= 5:
            lib.append(dict(id=name + "@h", kind=kind, scale=2, im=hi))
    return lib


def build_rocks():
    rocks = G.parse_rocks(ROOT + "/scenes/levels/field.tscn")
    lib = build_library()
    used = {}
    picks = {}
    for r in rocks:
        lo, hi = G.model_aabb(r["kind"], r["var"])
        vs = r["vs"]
        ex = [(hi[i] - lo[i]) * vs[i] for i in range(3)]
        cx, cz = (hi[0] + lo[0]) * 0.5 * vs[0], (hi[2] + lo[2]) * 0.5 * vs[2]
        rr = math.radians(r["ry"])
        offx = cx * math.cos(rr) + cz * math.sin(rr)
        offz = -cx * math.sin(rr) + cz * math.cos(rr)
        hx, hz = G.footprint(ex[0], ex[2], r["ry"])
        W = 2 * hx / G.TEXEL
        Hs = (ex[1] * G.CT + 2 * hz * G.ST) / G.TEXEL
        scored = []
        for L in lib:
            w, h = L["im"].size
            cost = abs(math.log(w / W)) + 0.5 * abs(math.log(h / Hs))
            if L["kind"] == "crag" and r["kind"] not in ("crag",):
                cost += 0.25     # 큰 암괴 그림은 큰 바위에만
            if L["kind"] == "pebble" and r["kind"] not in ("pebble",):
                cost += 0.2
            scored.append((cost, L["id"]))
        scored.sort()
        best = scored[0][0]
        pool = [s[1] for s in scored if s[0] <= best + 0.18]
        hsh = zlib.crc32(r["path"].encode())
        pid = pool[hsh % len(pool)]
        used[pid] = next(L for L in lib if L["id"] == pid)
        base = np.array(G.weathered(r["color"], r["weathering"]))
        tint = np.clip(base / REF, 0.55, 1.45)
        tint = tint / max(1e-3, tint.mean()) * min(1.15, max(0.75, tint.mean()))   # 색조는 따르되 밝기 변화는 좁게
        picks[r["path"]] = dict(pid=pid, off=[round(offx, 4), round(offz + hz, 4)], flip=(hsh >> 8) & 1,
                                tint=[round(float(t), 3) for t in tint], kind=r["kind"])
    # 아틀라스
    items = sorted(used.values(), key=lambda L: -L["im"].size[1])
    AW, x, y, shelf, place = 512, 0, 0, 0, {}
    for L in items:
        w, h = L["im"].size
        if x + w + 1 > AW:
            x = 0; y += shelf + 1; shelf = 0
        place[L["id"]] = (x, y); x += w + 1; shelf = max(shelf, h)
    AH = 1 << (y + shelf).bit_length()
    atlas = Image.new("RGBA", (AW, AH), (0, 0, 0, 0))
    rects = {}
    for L in items:
        px, py = place[L["id"]]
        atlas.paste(L["im"], (px, py))
        rects[L["id"]] = [px, py, L["im"].size[0], L["im"].size[1], round(ground_row(L["im"]), 2)]
    atlas.save(OUT + "/rocks_atlas.png")
    meta = {}
    for path, p in picks.items():
        rc = rects[p["pid"]]
        meta[path] = dict(rect=rc[:4], ground=rc[4], off=p["off"], flip=p["flip"], tint=p["tint"], kind=p["kind"], art=p["pid"])
    json.dump(dict(atlas=[AW, AH], source="PixelLab", sprites=meta), open(OUT + "/rocks_atlas.json", "w"), indent=0)
    print("rocks", len(meta), "variants used", len(used), "atlas", AW, AH)


def build_pumps():
    src = trim(Image.open(LIB + "/pump_src.png").convert("RGBA"))
    a = np.array(src).astype(int)
    # 바닥선: 빨간 몸통이 끝나는 줄 바로 아래 (흙 받침은 땅에 깔림)
    red = (a[:, :, 0] > 120) & (a[:, :, 1] < 90) & (a[:, :, 3] > 0)
    rows = np.nonzero(red.any(1))[0]
    ground = float(rows.max() + 2)
    src.save(OUT + "/pump.png")
    json.dump(dict(ground=ground, size=list(src.size), source="PixelLab"), open(OUT + "/pump.json", "w"))
    # 터진 잔해: 같은 그림의 아래쪽을 남기고 위를 들쭉날쭉 찢은 뒤 그을음·녹 색으로
    rng = np.random.default_rng(58)
    h, w = a.shape[:2]
    cut0 = int(h * 0.50)
    out = a.copy()
    for x in range(w):
        cut = cut0 + int(3 * math.sin(x * 0.45) + rng.integers(-1, 2))
        out[:cut, x] = 0
    lum = (0.3 * out[:, :, 0] + 0.59 * out[:, :, 1] + 0.11 * out[:, :, 2]) / 255.0
    char = np.stack([22 + 120 * lum, 20 + 100 * lum, 19 + 86 * lum], -1)
    rust = np.kron(rng.random(((h + 1) // 2, (w + 1) // 2)) < 0.12, np.ones((2, 2), bool))[:h, :w]
    char[rust] = np.stack([96 + 60 * lum, 52 + 30 * lum, 30 + 16 * lum], -1)[rust]
    blk = (out[:, :, 0] < 40) & (out[:, :, 1] < 40) & (out[:, :, 2] < 40)
    keep = out[:, :, 3] > 0
    out[:, :, :3] = np.where(keep[..., None] & ~blk[..., None], char, out[:, :, :3])
    im = Image.fromarray(out.astype(np.uint8))
    im = G.outline(im)          # 찢긴 윗부분에 검정 외곽선
    # 흩어진 파편 몇 개
    d = np.array(im)
    for _ in range(7):
        y = int(ground) - int(rng.integers(0, 3)); x = int(rng.integers(0, w - 3))
        if d[y, x, 3] == 0:
            d[y, x] = (0, 0, 0, 255); d[y, x + 1] = (58, 52, 48, 255); d[y, x + 2] = (0, 0, 0, 255)
    im = trim(Image.fromarray(d))
    bb = Image.fromarray(d).getbbox()
    json.dump(dict(ground=ground - bb[1], size=list(im.size), source="PixelLab (pump.png에서 만든 잔해)"), open(OUT + "/pump_burnt.json", "w"))
    im.save(OUT + "/pump_burnt.png")
    print("pump", src.size, ground, "burnt", im.size)


def build_pump_cores():
    """v72 수직 스택용 '몸통만' 그림: 흙 받침·호스·노즐을 빼고 빨간 몸통 기둥(+머리·등)만 남긴다. 크기·바닥선은 원본과 같다."""
    src = np.array(Image.open(OUT + "/pump.png").convert("RGBA")).astype(int)
    ground = int(json.load(open(OUT + "/pump.json"))["ground"])
    red = (src[:, :, 0] > 120) & (src[:, :, 1] < 90) & (src[:, :, 3] > 0)
    cols = np.nonzero(red[:ground].sum(0) >= 4)[0]
    x0, x1 = int(cols.min()) - 1, int(cols.max()) + 1
    for name in ("pump", "pump_burnt"):
        a = np.array(Image.open(OUT + "/%s.png" % name).convert("RGBA"))
        g = int(json.load(open(OUT + "/%s.json" % name))["ground"])
        off = 0
        if name == "pump_burnt":   # 잔해는 아래를 맞춰 잘라 둔 그림이라 기둥 범위를 같은 비율로
            off = 0
        core = np.zeros_like(a)
        core[:g - 1, x0:x1 + 1] = a[:g - 1, x0:x1 + 1]
        Image.fromarray(core).save(OUT + "/%s_core.png" % name)
    print("pump cores", x0, x1)


if __name__ == "__main__":
    if len(sys.argv) > 2 and sys.argv[2] == "cores":
        build_pump_cores(); sys.exit()
    build_pumps()
    build_pump_cores()
    build_rocks()
