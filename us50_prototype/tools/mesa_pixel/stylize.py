# 렌더 패스 → 픽셀아트: 3단계 툰 명암(+디더), CIE Lab 팔레트 양자화, 검은 실루엣 + 주름선
import sys, json, math, numpy as np, OpenEXR
from PIL import Image
def lab(rgb):
    l = np.where(rgb <= 0.04045, rgb/12.92, ((rgb+0.055)/1.055)**2.4)
    M = np.array([[0.4124564,0.3575761,0.1804375],[0.2126729,0.7151522,0.0721750],[0.0193339,0.1191920,0.9503041]])
    xyz = l @ M.T / np.array([0.95047,1.0,1.08883])
    f = np.where(xyz > 0.008856, np.cbrt(np.maximum(xyz,0)), 7.787*xyz + 16/116)
    return np.stack([116*f[...,1]-16, 500*(f[...,0]-f[...,1]), 200*(f[...,1]-f[...,2])], -1)
def lin2srgb(x): x = np.clip(x, 0, 1); return np.where(x <= 0.0031308, 12.92*x, 1.055*x**(1/2.4)-0.055)
BAYER = np.array([[0,8,2,10],[12,4,14,6],[3,11,1,9],[15,7,13,5]])/16.0 - 0.47
LIGHT = np.array([-0.55, -0.30, 0.78]); LIGHT /= np.linalg.norm(LIGHT)   # gen_prop_sprites와 같은 해 (블렌더 축)

def load(base):
    f = OpenEXR.File(base + ".exr"); ch = {}
    for p in f.parts: ch.update({k.split('ViewLayer.')[-1]: v.pixels for k, v in p.channels.items()})
    a = ch['Combined'][..., 3]
    alb = ch['Diffuse Color']
    n = np.stack([ch['Normal.X'], ch['Normal.Y'], ch['Normal.Z']], -1)
    z = ch['Depth.Z']
    return a > 0.5, alb, n, z

def shade(mask, alb, n, steps=(0.42, 0.68, 0.88, 1.0), dither=0.10):
    H, W = mask.shape
    ndl = np.clip((n @ LIGHT), 0, 1)
    up = np.clip(n[..., 2], 0, 1)
    k = 0.55*ndl + 0.30*up + 0.15          # 해 + 하늘(위를 보는 면 밝게)
    by = BAYER[np.arange(H)[:, None] % 4, np.arange(W)[None] % 4]
    k = k + by * dither
    idx = np.clip((k * len(steps)).astype(int), 0, len(steps)-1)
    lvl = np.array(steps)[idx]
    rgb = lin2srgb(alb * lvl[..., None] * 1.25)
    return rgb

def lines(mask, n, z, zthr=0.6, nthr=0.55):
    """depth가 크게 튀는 곳(앞에 겹친 바위 가장자리) = 검은 선, 법선이 꺾이는 곳 = 그 색을 어둡게"""
    H, W = mask.shape
    occl = np.zeros_like(mask); crease = np.zeros_like(mask)
    zz = np.where(mask, z, 1e9)
    for dy, dx in ((0, 1), (1, 0), (0, -1), (-1, 0)):
        zs = np.roll(zz, (dy, dx), (0, 1)); ns = np.roll(n, (dy, dx), (0, 1)); ms = np.roll(mask, (dy, dx), (0, 1))
        # 내가 앞(가까움)이고 이웃이 한참 뒤 → 내 쪽 가장자리에 선
        occl |= mask & ms & (zs - zz > zthr)
        crease |= mask & ms & ((n * ns).sum(-1) < nthr) & (np.abs(zs - zz) <= zthr)
    return occl, crease

def silhouette(mask):
    nb = np.zeros_like(mask)
    nb[1:] |= mask[:-1]; nb[:-1] |= mask[1:]; nb[:, 1:] |= mask[:, :-1]; nb[:, :-1] |= mask[:, 1:]
    return nb & ~mask

def kmeans_lab(samples, N, seed=3):
    rng = np.random.default_rng(seed); L = lab(samples)
    C = [L[rng.integers(len(L))]]
    for _ in range(N-1):
        d = np.min(((L[:, None]-np.array(C)[None])**2).sum(-1), 1); C.append(L[rng.choice(len(L), p=d/d.sum())])
    C = np.array(C)
    for _ in range(30):
        a = ((L[:, None]-C[None])**2).sum(-1).argmin(1)
        C = np.array([L[a == k].mean(0) if (a == k).any() else C[k] for k in range(N)])
    return np.array([samples[a == k].mean(0) for k in range(N)])

if __name__ == "__main__":
    out_dir = sys.argv[1]; ncol = int(sys.argv[2]); bases = sys.argv[3:]
    data = []
    for b in bases:
        m, alb, n, z = load(b); rgb = shade(m, alb, n); data.append((b, m, n, z, rgb))
    pal = kmeans_lab(np.concatenate([d[4][d[1]] for d in data]), ncol)
    PL = lab(pal)
    np.save(out_dir + "/mesa_palette.npy", pal)
    for b, m, n, z, rgb in data:
        q = pal[((lab(rgb)[..., None, :] - PL)**2).sum(-1).argmin(-1)]
        occl, crease = lines(m, n, z)
        q[crease] = q[crease] * 0.62
        q[occl] = np.array([0.05, 0.03, 0.03])
        img = np.zeros(m.shape + (4,), np.uint8)
        img[m, :3] = (np.clip(q[m], 0, 1)*255).astype(np.uint8); img[m, 3] = 255
        sil = silhouette(m); img[sil] = (0, 0, 0, 255)
        meta = json.load(open(b + ".json"))
        f = meta['factor']
        im = Image.fromarray(img).resize((img.shape[1]*f, img.shape[0]*f), Image.NEAREST)
        name = b.split('/')[-1]
        im.save(out_dir + "/" + name + ".png")
        print(name, im.size)
