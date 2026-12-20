## v64: 높이맵 그림 → 계단식 절벽 지형 (맵 메이킹용).
## maps/<이름>_height.png 를 그림판으로 칠하면 된다: 검정 = 바닥, 흰색 = 가장 높은 단, 그 사이 회색 = 중간 단.
## 회색 단계는 levels 개 (기본 4: 0·64·128·191·255). 1px = px 미터. 그림 왼쪽 위가 (x0, z0).
## 지층 색은 maps/<이름>_strata.png (세로 띠, 아래 칸 = 땅 아래쪽). 그림(셰이더): shaders/canyon_pixel.gdshader
## 충돌은 같은 높이맵으로 HeightMapShape3D. 게임을 다시 켜면 바뀐 그림대로 다시 만든다.
class_name HeightTerrain
extends StaticBody3D

@export var heightmap: Texture2D
@export var strata: Texture2D
@export var x0 := -62.0
@export var z0 := -52.0
@export var px := 0.5
@export var levels := 4
@export var level_h := 1.5
@export var sub := 2          # 그림 1px을 메시 몇 칸으로 (클수록 절벽이 곧게 선다)
## v67 균열용: 충돌을 만들지 않음 / 지층 기준 높이(이 높이가 맨 아래 띠) / 띠 두께
@export var collision := true
@export var band_h := 0.62
## v67: x가 이 범위 밖(= 땅 판이 깔린 곳)에서는 맨 윗단(땅 높이) 칸을 그리지 않고 땅 판에 맡긴다.
## 그 칸 모양은 top_mask(1 = 땅 판이 그림)로 내보내 땅 셰이더가 나머지를 잘라낸다.
@export var ground_band := Vector2.ZERO
var top_mask: ImageTexture
var _hs := PackedFloat32Array()
var _gw := 0
var _gh := 0
var _step := 0.0
var _gx0 := 0.0
var _gz0 := 0.0

var mesh_instance: MeshInstance3D


func build() -> void:
	var img := heightmap.get_image()
	img.decompress()
	var W := img.get_width()
	var H := img.get_height()
	var vals := PackedFloat32Array()
	vals.resize(W * H)
	for z in H:
		for x in W:
			vals[z * W + x] = img.get_pixel(x, z).r
	var sample := func(fx: float, fz: float) -> float:
		# 그림 좌표(px 중심 기준) 쌍선형
		fx = clampf(fx - 0.5, 0.0, W - 1.0)
		fz = clampf(fz - 0.5, 0.0, H - 1.0)
		var ix := mini(int(fx), W - 2)
		var iz := mini(int(fz), H - 2)
		var tx := fx - ix
		var tz := fz - iz
		var a: float = lerpf(vals[iz * W + ix], vals[iz * W + ix + 1], tx)
		var b: float = lerpf(vals[(iz + 1) * W + ix], vals[(iz + 1) * W + ix + 1], tx)
		return lerpf(a, b, tz)
	var terrace := func(v: float) -> float:
		var t := v * levels
		var f := floorf(t)
		return (f + smoothstep(0.35, 0.65, t - f)) * level_h
	var GW := W * sub + 1
	var GH := H * sub + 1
	var step := px / sub
	var gx0 := x0
	var gz0 := z0
	var hs := PackedFloat32Array()
	if sub == 1:
		# 빠른 길: 꼭짓점 = 그림 px 중심 (큰 그림용)
		GW = W
		GH = H
		gx0 = x0 + px * 0.5
		gz0 = z0 + px * 0.5
		hs.resize(GW * GH)
		for i in GW * GH:
			var t := vals[i] * levels
			var f := floorf(t)
			var fr := t - f
			var sm := clampf((fr - 0.35) / 0.3, 0.0, 1.0)
			hs[i] = (f + sm * sm * (3.0 - 2.0 * sm)) * level_h
	else:
		hs.resize(GW * GH)
		for gz in GH:
			for gx in GW:
				hs[gz * GW + gx] = terrace.call(sample.call(float(gx) / sub, float(gz) / sub))
	var verts := PackedVector3Array()
	verts.resize(GW * GH)
	for gz in GH:
		for gx in GW:
			verts[gz * GW + gx] = Vector3(gx0 + gx * step, hs[gz * GW + gx], gz0 + gz * step)
	_hs = hs
	_gw = GW
	_gh = GH
	_step = step
	_gx0 = gx0
	_gz0 = gz0
	var top := levels * level_h - 0.001
	var use_band := ground_band != Vector2.ZERO
	var mimg: Image
	if use_band:
		mimg = Image.create(GW - 1, GH - 1, false, Image.FORMAT_L8)
	var idx := PackedInt32Array()
	for gz in GH - 1:
		for gx in GW - 1:
			var i00 := gz * GW + gx
			var i10 := i00 + 1
			var i01 := i00 + GW
			var i11 := i01 + 1
			if hs[i00] <= 0.001 and hs[i10] <= 0.001 and hs[i01] <= 0.001 and hs[i11] <= 0.001:
				continue   # 바닥(0)은 원래 땅이 보이게 비워 둔다
			if use_band and hs[i00] >= top and hs[i10] >= top and hs[i01] >= top and hs[i11] >= top:
				var cx := gx0 + (gx + 0.5) * step
				if cx < ground_band.x or cx > ground_band.y:
					mimg.set_pixel(gx, gz, Color.WHITE)
					continue   # 땅 판이 그린다
			idx.append_array([i00, i10, i11, i00, i11, i01])
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh_instance = MeshInstance3D.new()
	mesh_instance.mesh = am
	mesh_instance.material_override = _material()
	add_child(mesh_instance)
	if use_band:
		top_mask = ImageTexture.create_from_image(mimg)
	if not collision:
		return
	# 충돌: 그림 1px = 1칸 (단 높이 그대로). 균일 배율만 되므로 높이는 px로 나눠 넣는다
	var shape := HeightMapShape3D.new()
	shape.map_width = W
	shape.map_depth = H
	var data := PackedFloat32Array()
	data.resize(W * H)
	for z in H:
		for x in W:
			data[z * W + x] = roundf(vals[z * W + x] * levels) * level_h / px
	shape.map_data = data
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.scale = Vector3(px, px, px)
	cs.position = Vector3(x0 + (W - 1) * px * 0.5 + px * 0.5, 0.0, z0 + (H - 1) * px * 0.5 + px * 0.5)
	add_child(cs)


func _material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/canyon_pixel.gdshader")
	m.set_shader_parameter("strata", strata)
	m.set_shader_parameter("y_base", position.y)
	m.set_shader_parameter("band_h", band_h)
	if "--nofine" in OS.get_cmdline_user_args():   # v73 비교 촬영용: 가는 결·침식 골 끄기
		m.set_shader_parameter("detail_fine", 0.0)
	m.set_shader_parameter("detail_tex", load("res://sprites/terrain/rock_detail.png"))
	m.set_shader_parameter("detail_scale", 1.0 / (512.0 * (15.0 / 542.0)))
	# 팔레트 = 지층 색 × 명암 4단계 + 윗면 모래색 × 4단계 (그 밖의 색은 Lab에서 가장 가까운 것으로)
	var simg := strata.get_image()
	simg.decompress()
	var steps := [0.5, 0.7, 0.88, 1.0]
	var labs := PackedVector3Array()
	var lins := PackedVector3Array()
	var cols: Array[Color] = []
	for y in simg.get_height():
		cols.append(simg.get_pixel(0, y))
	cols.append(Color(0.86, 0.70, 0.50))
	for c in cols:
		var l := c.srgb_to_linear()
		for s in steps:
			var q := Color(l.r * s, l.g * s, l.b * s)
			lins.append(Vector3(q.r, q.g, q.b))
			labs.append(_lin_to_lab(q))
	m.set_shader_parameter("pal_count", mini(lins.size(), 64))
	m.set_shader_parameter("pal_lab", labs)
	m.set_shader_parameter("pal_lin", lins)
	return m


static func _lin_to_lab(c: Color) -> Vector3:
	var x := (0.4124564 * c.r + 0.3575761 * c.g + 0.1804375 * c.b) / 0.95047
	var y := 0.2126729 * c.r + 0.7151522 * c.g + 0.0721750 * c.b
	var z := (0.0193339 * c.r + 0.1191920 * c.g + 0.9503041 * c.b) / 1.08883
	var f := func(t: float) -> float: return pow(t, 1.0 / 3.0) if t > 0.008856 else 7.787 * t + 16.0 / 116.0
	var fx: float = f.call(x)
	var fy: float = f.call(y)
	var fz: float = f.call(z)
	return Vector3(116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz))


## v67: 이 지형의 (월드 기준 아님, 노드 기준) 높이. 그림 밖이면 -1
func height_at(x: float, z: float) -> float:
	if _gw == 0:
		return -1.0
	var fx := (x - position.x - _gx0) / _step
	var fz := (z - position.z - _gz0) / _step
	if fx < 0.0 or fz < 0.0 or fx > _gw - 1.001 or fz > _gh - 1.001:
		return -1.0
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var i := iz * _gw + ix
	return lerpf(lerpf(_hs[i], _hs[i + 1], tx), lerpf(_hs[i + _gw], _hs[i + _gw + 1], tx), tz)


## 땅 판 셰이더가 top_mask를 읽을 월드 범위 (x0, z0, x1, z1)
func mask_rect() -> Vector4:
	var a := Vector2(position.x + _gx0, position.z + _gz0)
	return Vector4(a.x, a.y, a.x + (_gw - 1) * _step, a.y + (_gh - 1) * _step)
