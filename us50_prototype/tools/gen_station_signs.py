"""v72: 가상의 주유소 브랜드 'LONE COYOTE' 간판들을 도트로 만든다.
로고 엠블럼: sprites/props/pixellab/emblem.png (PixelLab, 해 앞에서 우는 코요테). 글자는 tools/font5x7.py 도트 글꼴.
결과: sprites/props/sign_*.png  (1px = 화면 1px, 캐릭터처럼 검정 외곽선)
사용: python3 tools/gen_station_signs.py <프로젝트 폴더>
"""
import sys, os, random
import numpy as np
from PIL import Image
ROOT = sys.argv[1]
sys.path.insert(0, os.path.join(ROOT, "tools"))
import font5x7 as F
from build_pixellab_props import half, trim
from gen_prop_sprites import outline

OUT = ROOT + "/sprites/props"
BLK = (0, 0, 0, 255)
CREAM = (232, 220, 186, 255)
CREAM_D = (206, 190, 152, 255)
RED = (184, 50, 38, 255)
RED_D = (132, 34, 30, 255)
RED_L = (214, 84, 60, 255)
WHITE = (240, 236, 224, 255)
STEEL = (104, 104, 110, 255)
STEEL_D = (70, 70, 76, 255)
STEEL_L = (150, 150, 156, 255)
INK = (36, 28, 26, 255)
RUST = (150, 86, 50, 255)
RUST_D = (110, 60, 38, 255)
rng = random.Random(72)


def rect(img, x0, y0, x1, y1, col):
    px = img.load()
    for y in range(max(0, y0), min(img.size[1], y1)):
        for x in range(max(0, x0), min(img.size[0], x1)):
            px[x, y] = col


def weather(img, amount=0.04, rust_bottom=True, keep=()):
    """녹·먼지 얼룩: 2×2 덩어리. 아래쪽일수록 많이. 검정 외곽선은 건드리지 않음."""
    px = img.load()
    w, h = img.size
    for _ in range(int(w * h * amount / 4)):
        x, y = rng.randrange(w - 1), rng.randrange(h - 1)
        if rust_bottom and rng.random() > 0.35 + 0.65 * y / h:
            continue
        col = rng.choice([RUST, RUST_D, (196, 176, 140, 255)])
        for dy in range(2):
            for dx in range(2):
                p = px[x + dx, y + dy]
                if p[3] and p[:3] != (0, 0, 0) and p not in keep and rng.random() < 0.75:
                    px[x + dx, y + dy] = col


def shade_box(img, x0, y0, x1, y1, base, light, dark):
    """판 테두리 명암: 왼쪽·위 밝게, 오른쪽·아래 어둡게"""
    rect(img, x0, y0, x1, y1, base)
    rect(img, x0, y0, x1, y0 + 1, light)
    rect(img, x0, y0, x0 + 1, y1, light)
    rect(img, x0, y1 - 1, x1, y1, dark)
    rect(img, x1 - 1, y0, x1, y1, dark)


def text_center(img, cx, y, s, col, **kw):
    w, _ = F.text_size(s, **{k: v for k, v in kw.items() if k in ("font", "scale", "gap", "bold")})
    F.draw(img, cx - w // 2, y, s, col, **kw)
    return w


def emblem(small=False, faded=False):
    im = trim(Image.open(OUT + "/pixellab/%s.png" % ("emblem_faded" if faded else "emblem")).convert("RGBA"))
    # 위아래 걸쇠 꼭지 지우기 (원 바깥 1~3줄)
    a = np.array(im)
    h, w = a.shape[:2]
    for y in list(range(0, 3)) + list(range(h - 3, h)):
        row = np.nonzero(a[y, :, 3])[0]
        if len(row) and len(row) < w * 0.35:
            a[y, :] = 0
    im = trim(Image.fromarray(a))
    if small:
        im = trim(half(im))
    return im


# ---------- 1) 높은 기둥 간판 (불 들어오는 상자 간판) ----------
def pole_sign():
    W, H = 140, 70
    img = Image.new("RGBA", (W, H + 6), (0, 0, 0, 0))
    # 윗면 (판 두께가 위에서 보임)
    rect(img, 2, 0, W - 2, 6, STEEL_D)
    rect(img, 3, 1, W - 3, 2, STEEL)
    # 몸체: 쇠 테두리 + 빨간 띠 + 크림색 판
    shade_box(img, 0, 5, W, H + 6, STEEL, STEEL_L, STEEL_D)
    shade_box(img, 3, 8, W - 3, H + 3, RED, RED_L, RED_D)
    shade_box(img, 6, 11, W - 6, H - 12, CREAM, WHITE, CREAM_D)
    e = emblem()
    img.alpha_composite(e, (8, 11 + (H - 23 - e.size[1]) // 2 + 0))
    # 글자
    tx = 8 + e.size[0] + 4
    cx = tx + (W - 8 - tx) // 2
    text_center(img, cx, 14, "LONE", RED_D, scale=2)
    text_center(img, cx, 32, "COYOTE", INK, scale=2)
    # 아래 빨간 띠: GASOLINE
    text_center(img, W // 2, H - 8, "GASOLINE", WHITE, bold=True, gap=2)
    weather(img, 0.025, keep=())   # 출발지 주유소는 최근에 버려짐: 얼룩 적게
    img = outline(img)
    img.save(OUT + "/sign_pole.png")
    return img


# ---------- 2) 차양 앞 띠 ----------
def canopy_band(width_px):
    W, H = width_px, 21
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    rect(img, 0, 0, W, H, RED)
    rect(img, 0, 0, W, 1, RED_L)
    rect(img, 0, 3, W, 4, WHITE)          # 흰 줄 두 개
    rect(img, 0, H - 4, W, H - 3, WHITE)
    rect(img, 0, H - 1, W, H, RED_D)
    e = emblem(small=True)
    ex = W // 2 - e.size[0] // 2
    # 가운데 엠블럼 뒤 크림색 바탕 원판
    img.alpha_composite(e, (ex, (H - e.size[1]) // 2))
    text_center(img, W // 2 - e.size[0] // 2 - 6 - 40, 7, "LONE COYOTE", WHITE, bold=True)
    text_center(img, W // 2 + e.size[0] // 2 + 6 + 32, 7, "GASOLINE", WHITE, bold=True)
    for xx in (14, W - 15):        # 양 끝 작은 별 대신 둥근 리벳
        rect(img, xx, 9, xx + 2, 11, CREAM_D)
    weather(img, 0.035)
    img = outline(img)
    img.save(OUT + "/sign_canopy.png")
    return img


# ---------- 3) 수동식 가격표 (글자 판을 끼우는 간판) ----------
def price_tile(img, x, y, ch, tilt=0):
    rect(img, x, y, x + 7, y + 9, WHITE)
    rect(img, x, y + 8, x + 7, y + 9, CREAM_D)
    F.draw(img, x + 1, y + 1 + tilt, ch, INK)


def price_sign():
    W, H = 86, 90
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    # 기둥 두 개
    for px0 in (10, W - 14):
        shade_box(img, px0, 58, px0 + 4, H, STEEL, STEEL_L, STEEL_D)
    # 판
    shade_box(img, 0, 0, W, 62, STEEL_D, STEEL, (52, 52, 58, 255))
    shade_box(img, 2, 2, W - 2, 60, WHITE, WHITE, CREAM_D)
    # 머리: 빨간 띠 + 로고 글자
    rect(img, 2, 2, W - 2, 12, RED)
    rect(img, 2, 12, W - 2, 13, RED_D)
    text_center(img, W // 2, 5, "LONE COYOTE", WHITE, font=F.S)
    rows = [("REGULAR", "4.39"), ("PLUS", "4.59"), ("DIESEL", "4.8 ")]   # 디젤 마지막 숫자판은 떨어져 나감
    y = 16
    for name, price in rows:
        F.draw(img, 5, y + 2, name, INK, font=F.S)
        x = 38
        for i, ch in enumerate(price):
            if ch == ".":
                rect(img, x + 1, y + 7, x + 3, y + 9, INK); x += 4; continue
            if ch == " ":
                # 빠진 칸: 홈만 남음
                rect(img, x, y, x + 7, y + 9, (196, 186, 160, 255)); rect(img, x, y + 4, x + 7, y + 5, CREAM_D); x += 8; continue
            price_tile(img, x, y, ch, tilt=1 if (name == "PLUS" and i == 2) else 0)
            x += 8
        # 9/10 (작은 숫자)
        F.draw(img, x + 1, y, "9", INK, font=F.S)
        rect(img, x + 1, y + 6, x + 4, y + 7, INK)
        F.draw(img, x + 1, y + 8 - 3 + 3, "", INK, font=F.S)
        rect(img, 4, y + 11, W - 4, y + 12, CREAM_D)   # 줄 사이 홈
        y += 12
    F.draw(img, 5, y + 1, "CASH ONLY", RED_D, font=F.S)
    weather(img, 0.06)
    img = outline(img)
    img.save(OUT + "/sign_price.png")
    return img


# ---------- 4) 사무실 벽 간판들 ----------
def wall_band():
    W, H = 118, 15
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    shade_box(img, 0, 0, W, H, CREAM, WHITE, CREAM_D)
    rect(img, 0, H - 3, W, H - 2, RED)
    text_center(img, W // 2, 3, "COLD DRINKS - ICE - SNACKS", INK, font=F.S, gap=1)
    weather(img, 0.07)
    img = outline(img)
    img.save(OUT + "/sign_wall.png")


def ice_sign():
    W, H = 14, 34
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    shade_box(img, 0, 0, W, H, (70, 120, 170, 255), (110, 160, 200, 255), (44, 80, 120, 255))
    for i, ch in enumerate("ICE"):
        F.draw(img, 4, 3 + i * 10, ch, WHITE, bold=False)
    weather(img, 0.06)
    img = outline(img)
    img.save(OUT + "/sign_ice.png")


def door_sign():
    W, H = 26, 9
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    shade_box(img, 0, 0, W, H, (214, 190, 80, 255), (236, 214, 110, 255), (170, 146, 60, 255))
    text_center(img, W // 2, 2, "CLOSED", INK, font=F.S)
    img = outline(img)
    img.save(OUT + "/sign_door.png")


if __name__ == "__main__":
    pole_sign()
    canopy_band(int(sys.argv[2]) if len(sys.argv) > 2 else 364)
    price_sign()
    wall_band()
    ice_sign()
    door_sign()
    print("ok")
