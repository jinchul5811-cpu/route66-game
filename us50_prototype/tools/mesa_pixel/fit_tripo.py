import sys, math, numpy as np, pygltflib
src, ref, out, rot = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4])
r = pygltflib.GLTF2().load(ref); rmin, rmax = np.array(r.accessors[0].min), np.array(r.accessors[0].max)
g = pygltflib.GLTF2().load(src)
a = g.accessors[g.meshes[0].primitives[0].attributes.POSITION]
lo, hi = np.array(a.min), np.array(a.max); ext = hi - lo
if rot % 2: ext = ext[[2, 1, 0]]
ts = rmax - rmin
s = min(max(ts[0]/ext[0], ts[2]/ext[2]), ts[1]*1.3/ext[1])   # 비율 그대로, 기존 메사 바닥을 덮을 만큼 (높이는 기존의 1.3배까지)
sc = [s, s, s]
if rot % 2: sc = [sc[2], sc[1], sc[0]]   # 노드 스케일은 회전 전 축 기준
ang = rot * math.pi / 2
n = g.nodes[0]; n.name = out.split('/')[-1][:-4]
n.scale = sc; n.rotation = [0, math.sin(ang/2), 0, math.cos(ang/2)]
g.save_binary(out); print(out, sc)
