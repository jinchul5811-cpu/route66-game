"""v65: 실제 지형 고도(USGS 3DEP 등, AWS 공개 'terrarium' 타일)를 협곡 높이맵으로 바꾼다.
사용: python3 tools/dem_to_heightmap.py <위도> <경도> <방위각°> <배율> <기복m> <출력.png> [바닥 기준 m]
  위도·경도  : 게임 협곡 길 한가운데(0, -42)에 올 실제 지점
  방위각     : 게임에서 '북쪽(화면 위)'이 될 실제 방향 (0 = 북, 90 = 동)
  배율       : 게임 1m = 실제 몇 m
  기복m      : 이 높이 차이를 4단(흰색)으로. 넘으면 흰색으로 잘림. 'auto' = 바닥~97% 높이
출력 그림은 maps/canyon_height.png와 같은 크기(248×40, 1px = 0.5m)이고, 길(|x| < 5.5m)은 바닥으로 비운다.
"""
import sys, math, io, ssl, urllib.request, numpy as np
from PIL import Image
lat, lon, bearing, S, relief, out = float(sys.argv[1]), float(sys.argv[2]), float(sys.argv[3]), float(sys.argv[4]), sys.argv[5], sys.argv[6]
Z = 14; PX = 0.5; X0, Z0, W, H = -62.0, -52.0, 248, 40; CENTER_Z = -42.0; ROAD = 5.5
def tile_xy(lat, lon, z):
    n = 2 ** z
    return (lon + 180) / 360 * n * 256, (1 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2 * n * 256
mpp = 40075016.686 * math.cos(math.radians(lat)) / (256 * 2 ** Z)
cx, cy = tile_xy(lat, lon, Z)
reach = (math.hypot(62, 20) * S) / mpp + 2
tx0, tx1 = int((cx - reach) // 256), int((cx + reach) // 256)
ty0, ty1 = int((cy - reach) // 256), int((cy + reach) // 256)
ctx = ssl.create_default_context(cafile='/root/.ccr/ca-bundle.crt') if __import__('os').path.exists('/root/.ccr/ca-bundle.crt') else None
rows = []
for ty in range(ty0, ty1 + 1):
    row = []
    for tx in range(tx0, tx1 + 1):
        url = "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/%d/%d/%d.png" % (Z, tx, ty)
        a = np.asarray(Image.open(io.BytesIO(urllib.request.urlopen(url, context=ctx).read())).convert('RGB')).astype(np.float64)
        row.append(a[..., 0] * 256 + a[..., 1] + a[..., 2] / 256 - 32768)
    rows.append(np.concatenate(row, 1))
E = np.concatenate(rows, 0); ox, oy = cx - tx0 * 256, cy - ty0 * 256
b = math.radians(bearing)
north = np.array([math.sin(b), -math.cos(b)])          # 그림 좌표(x 오른쪽, y 아래)에서 게임 북쪽
east = np.array([-north[1], north[0]])                 # 시계 방향 90°
gx = X0 + (np.arange(W) + 0.5) * PX
gz = Z0 + (np.arange(H) + 0.5) * PX
GX, GZ = np.meshgrid(gx, gz)
px = ox + (GX * S / mpp) * east[0] + ((CENTER_Z - GZ) * S / mpp) * north[0]
py = oy + (GX * S / mpp) * east[1] + ((CENTER_Z - GZ) * S / mpp) * north[1]
x0 = np.clip(np.floor(px).astype(int), 0, E.shape[1] - 2); y0 = np.clip(np.floor(py).astype(int), 0, E.shape[0] - 2)
fx, fy = px - x0, py - y0
h = (E[y0, x0] * (1 - fx) + E[y0, x0 + 1] * fx) * (1 - fy) + (E[y0 + 1, x0] * (1 - fx) + E[y0 + 1, x0 + 1] * fx) * fy
road = np.abs(GX) < ROAD
floor = float(sys.argv[7]) if len(sys.argv) > 7 else np.percentile(h[road], 50)
relief = float(np.percentile(h, 97) - floor) if relief == 'auto' else float(relief)
v = np.clip((h - floor) / max(relief, 1.0), 0, 1)
v[road] = 0
# 그림 가장자리(카메라 쪽 아래 3m, 좌우 끝 4m)는 낮춰서 지형이 칼로 자른 듯 끊기지 않게
v *= np.clip((-32.0 - GZ) / 3.0, 0, 1) * np.clip((62.0 - np.abs(GX)) / 4.0, 0, 1)
Image.fromarray((v * 255).round().astype(np.uint8)).save(out)
print(out, 'm/px %.2f' % mpp, 'relief %.0f m' % relief, 'floor %.0f m' % floor, 'range %.0f~%.0f m' % (h.min(), h.max()))
