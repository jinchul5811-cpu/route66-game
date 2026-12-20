import json, numpy as np
from PIL import Image
P = "/tmp/v60/us50_prototype"
import sys
SRC = sys.argv[1] if len(sys.argv) > 1 else "/tmp/work/bl/out"
ims, metas, nims = [], [], []
for i in range(9):
    im = Image.open(SRC + "/mesa_%d.png" % i); m = json.load(open("/tmp/work/bl/mesa_%d.json" % i))
    a = np.array(im)[:, :, 3]; top = int(np.argmax(a.any(1))) - 1; top = max(top, 0)
    im = im.crop((0, top, im.width, im.height))
    import os
    npth = SRC + "/mesa_%d_n.png" % i
    nims.append(Image.open(npth).crop((0, top, im.width, top + im.height)) if os.path.exists(npth) else None)
    ims.append(im); metas.append(dict(ground=m["ground_row"] * m["factor"] - top, off=[m["center_x"], m["front_z_godot"]]))
AW = sum(im.width for im in ims) + 9; AH = max(im.height for im in ims)
atlas = Image.new("RGBA", (AW, AH), (0, 0, 0, 0)); natlas = Image.new("RGBA", (AW, AH), (128, 255, 128, 0)); x = 0; out = {}
for i, (im, m) in enumerate(zip(ims, metas)):
    atlas.paste(im, (x, 0))
    if nims[i] is not None: natlas.paste(nims[i], (x, 0))
    out["Props/Stones/Mesa%d_0" % i] = dict(rect=[x, 0, im.width, im.height], ground=round(m["ground"], 2), off=[round(m["off"][0], 4), round(m["off"][1], 4)])
    x += im.width + 1
atlas.save(P + "/sprites/props/mesas_atlas.png")
if nims[0] is not None: natlas.save(P + "/sprites/props/mesas_atlas_n.png")
json.dump(dict(atlas=[AW, AH], source="Tripo mesh + Blender pixel render (tools/mesa_pixel/)", sprites=out), open(P + "/sprites/props/mesas_atlas.json", "w"), indent=0)
print(AW, AH)
