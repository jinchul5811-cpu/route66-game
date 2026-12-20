# v63: 색 그림(조명 없음) + 법선 그림을 따로 굽는다. 명암은 게임에서 해 방향으로 계산.
import sys, json, numpy as np
from PIL import Image
sys.path.insert(0, '/tmp/work/bl')
from stylize import load, lines, silhouette, lab, lin2srgb, shade, kmeans_lab
out_dir = sys.argv[1]; ncol = int(sys.argv[2]); bases = sys.argv[3:]
data = [(b,) + load(b) for b in bases]
# 팔레트: 여러 해 방향으로 명암을 넣어 본 색들에서 Lab k-means (아침·낮·저녁 모두 어울리게)
import stylize
samples = []
for L in ([-0.55, -0.30, 0.78], [0.7, -0.2, 0.5], [-0.7, 0.1, 0.4], [0.0, -0.5, 0.85]):
    stylize.LIGHT = np.array(L) / np.linalg.norm(L)
    for b, m, alb, n, z in data:
        samples.append(stylize.shade(m, alb, n)[m][::3])
pal = kmeans_lab(np.concatenate(samples), ncol)
np.save(out_dir + "/mesa_palette.npy", pal)
for b, m, alb, n, z in data:
    col = lin2srgb(alb * 1.25)                     # 해를 정면으로 받을 때의 색 (sRGB)
    occl, crease = lines(m, n, z)
    col[crease] = col[crease] * 0.62
    col[occl] = np.array([0.05, 0.03, 0.03])
    img = np.zeros(m.shape + (4,), np.uint8)
    img[m, :3] = (np.clip(col[m], 0, 1) * 255).astype(np.uint8); img[m, 3] = 255
    img[silhouette(m)] = (0, 0, 0, 255)
    # 법선: 블렌더(x, y, z위) → Godot(x, y위, z남) = (x, z, -y)
    ng = np.stack([n[..., 0], n[..., 2], -n[..., 1]], -1)
    ng /= np.maximum(np.linalg.norm(ng, axis=-1, keepdims=True), 1e-6)
    nimg = np.zeros(m.shape + (4,), np.uint8)
    nimg[m, :3] = ((ng[m] * 0.5 + 0.5) * 255).round().astype(np.uint8); nimg[m, 3] = 255
    nimg[silhouette(m)] = (128, 255, 128, 255)
    f = json.load(open(b + ".json"))['factor']; name = b.split('/')[-1]
    for im, suf in ((img, ""), (nimg, "_n")):
        Image.fromarray(im).resize((im.shape[1] * f, im.shape[0] * f), Image.NEAREST).save(out_dir + "/" + name + suf + ".png")
print("palette", (pal * 255).round().astype(int).tolist())
