# 총 든 서쪽 걷기(6줄 1~9칸)에 잘못 들어간 '권총 든 팔'을 지운다:
# 같은 방향 정지 그림(0칸)의 허리 위 몸통(산탄총 든 두 팔)을 걷기 프레임 머리 위치에 맞춰 붙이고, 다리는 걷기 그대로.
import sys
import numpy as np
from PIL import Image
C = 96; ROW = 6; IDLE = 0; CUT = 59
sheet_p, normal_p = sys.argv[1], sys.argv[2]
cols = [int(x) for x in sys.argv[3].split(",")]
S = np.array(Image.open(sheet_p).convert("RGBA"))
N = np.array(Image.open(normal_p).convert("RGBA"))
def cell(A, c): return A[ROW*C:(ROW+1)*C, c*C:(c+1)*C]
def head(c):
    m = cell(S, c)[..., 3] > 0
    ys, xs = np.nonzero(m); t = ys.min()
    return t, xs[ys < t + 6].min()
it, ix = head(IDLE)
idle_s = cell(S, IDLE).copy(); idle_n = cell(N, IDLE).copy()
for c in cols:
    t, x = head(c); dy, dx = t - it, x - ix
    for A, src in ((S, idle_s), (N, idle_n)):
        dst = cell(A, c)
        out = dst.copy()
        out[:CUT + dy] = 0 if A is S else dst[:CUT + dy] * 0 + np.array([128, 128, 255, 255], np.uint8)
        top = np.zeros_like(dst)
        top[...] = out
        for y in range(CUT):
            yy = y + dy
            if not (0 <= yy < C): continue
            for xx in range(C):
                sx = xx - dx
                if 0 <= sx < C and idle_s[y, sx, 3] > 0:
                    top[yy, xx] = src[y, sx]
        dst[...] = top
Image.fromarray(S).save(sheet_p)
Image.fromarray(N[..., :3]).save(normal_p)
print("patched", cols)
