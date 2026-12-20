# 블렌더(bpy)로 메사를 게임 카메라(28° 내려다봄, 직교)에서 저해상도로 렌더링해 패스(색·법선·깊이·알파)를 .npy로 저장
import bpy, sys, math, json, numpy as np
from mathutils import Vector
glb, out, factor = sys.argv[1], sys.argv[2], int(sys.argv[3])
# 게임은 원근 카메라(fov 28°)라 세운 판(메사 앞 가장자리)보다 깊은 메사 몸통은 작게 보인다 → 그만큼 줄여서 굽는다
PERSP = float(sys.argv[4]) if len(sys.argv) > 4 else 1.0
TEXEL = 15.0 / 542.0
PX = TEXEL * factor
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)
objs = [o for o in bpy.context.scene.objects if o.type == 'MESH']
root = bpy.data.objects.new("root", None); bpy.context.scene.collection.objects.link(root)
for o in bpy.context.scene.objects:
    if o.parent is None and o is not root: o.parent = root
root.scale = (PERSP, 1.4142 * PERSP, 1.4142 * PERSP)   # 게임의 vox_scale (Godot y,z → 블렌더 z,y)
bpy.context.view_layer.update()
pts = np.array([list(o.matrix_world @ Vector(v.co)) for o in objs for v in o.data.vertices])
lo, hi = pts.min(0), pts.max(0)
# 카메라: 블렌더 +y(=Godot -z, 북쪽)를 보고 28° 아래로
pitch = math.radians(28.0)
cam_d = bpy.data.cameras.new("cam"); cam_d.type = 'ORTHO'
cam = bpy.data.objects.new("cam", cam_d); bpy.context.scene.collection.objects.link(cam)
cam.rotation_euler = (math.pi/2 - pitch, 0, 0)
fwd = Vector((0, math.cos(pitch), -math.sin(pitch))); up = Vector((0, math.sin(pitch), math.cos(pitch)))
c = Vector(((lo+hi)/2).tolist())
corners = np.array([[x,y,z] for x in (lo[0],hi[0]) for y in (lo[1],hi[1]) for z in (lo[2],hi[2])])
u = (corners - np.array(c)) @ np.array([1,0,0]); v = (corners - np.array(c)) @ np.array(up)
W = int(math.ceil((u.max()-u.min())/PX)) + 6; H = int(math.ceil((v.max()-v.min())/PX)) + 6
cc = c + Vector((1,0,0))*((u.max()+u.min())/2) + up*((v.max()+v.min())/2)
cam.location = cc - fwd*50
cam_d.ortho_scale = max(W, H) * PX
cam_d.clip_end = 200
sc = bpy.context.scene; sc.camera = cam
sc.render.resolution_x, sc.render.resolution_y = W, H
sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 1
sc.cycles.pixel_filter_type = 'BOX'; sc.cycles.filter_width = 0.01
sc.render.film_transparent = True
vl = sc.view_layers[0]; vl.use_pass_diffuse_color = True; vl.use_pass_normal = True; vl.use_pass_z = True
sc.use_nodes = True
tree = sc.node_tree if hasattr(sc, 'node_tree') and sc.node_tree else None
# 패스를 EXR 멀티레이어로 받는다
sc.render.image_settings.media_type = 'MULTI_LAYER_IMAGE'; sc.render.image_settings.file_format = 'OPEN_EXR_MULTILAYER'
sc.render.image_settings.color_depth = '32'
sc.render.filepath = out + ".exr"
bpy.ops.render.render(write_still=True)
# 앞쪽 바닥 중심점이 그림의 어느 줄에 오는지 (세운 판이 설 자리)
from bpy_extras.object_utils import world_to_camera_view
front = Vector((c.x, lo[1], 0.0))   # 블렌더 -y = Godot +z (남쪽, 카메라 쪽)
p = world_to_camera_view(sc, cam, front)
meta = dict(W=W, H=H, ground_row=(1-p.y)*H, ground_col=p.x*W, front_z_godot=-lo[1] / PERSP, center_x=c.x / PERSP, persp=PERSP, factor=factor)
json.dump(meta, open(out + ".json", "w"))
print("RENDERED", meta)
