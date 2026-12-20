## v71: 필드의 완만한 모래 언덕. 밟으면 주인공·코요테·발자국이 높이를 따라 자연스럽게 오르내린다.
## 언덕 = 타원 봉우리 (가장자리는 기울기 0으로 땅과 이어짐, 테두리는 조금 울퉁불퉁). 여러 개가 겹치면 더한다.
## 그림: shaders/hill.gdshader — 땅과 같은 모래 그림 + 해 방향 명암 4단계(디더) + 높이 등고선(1픽셀 선).
class_name Hills
extends RefCounted

# [x, z, 반지름 x, 반지름 z, 높이] (월드 좌표, z는 이미 1.414배)
const DATA := [
	[-38.0, 43.0, 13.0, 10.0, 2.2],
	[-15.0, 36.0, 9.0, 8.0, 1.3],
	[8.0, 47.0, 12.0, 11.0, 2.6],
	[29.0, 38.0, 8.0, 7.0, 1.1],
	[44.0, 51.0, 11.0, 9.0, 1.9],
	[170.0, 41.0, 13.0, 10.0, 2.4],
	[194.0, 24.0, 9.0, 8.0, 1.4],
]
const CELL := 0.25

static var active := false


static func _bump(i: int, x: float, z: float) -> float:
	var d: Array = DATA[i]
	var dx: float = (x - d[0]) / d[2]
	var dz: float = (z - d[1]) / d[3]
	var r2 := dx * dx + dz * dz
	if r2 >= 1.6:
		return 0.0
	var ang := atan2(dz, dx)
	var wob := 1.0 + 0.12 * sin(3.0 * ang + i * 1.7) + 0.07 * sin(5.0 * ang + i * 2.3)
	var r := sqrt(r2) / wob
	if r >= 1.0:
		return 0.0
	var k := 0.5 + 0.5 * cos(PI * r)
	return float(d[4]) * k * k * (3.0 - 2.0 * k)   # 꼭대기는 둥글고 기슭은 길게


static func height_at(x: float, z: float) -> float:
	if not active:
		return 0.0
	var h := 0.0
	for i in DATA.size():
		h += _bump(i, x, z)
	return h


## 언덕 메시를 만든다. ground_mat: 땅(terrain_atlas) 재질 — 같은 모래 그림을 쓰려고 값을 복사
static func build(parent: Node3D, ground_mat: ShaderMaterial) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/hill.gdshader")
	if ground_mat:
		for p in ["atlas", "variants", "tile_world", "tint", "seed", "macro"]:
			var v = ground_mat.get_shader_parameter(p)
			if v != null:
				mat.set_shader_parameter(p, v)
	for i in DATA.size():
		var d: Array = DATA[i]
		var x0: float = d[0] - d[2] * 1.3
		var z0: float = d[1] - d[3] * 1.3
		var nx := int(d[2] * 2.6 / CELL) + 1
		var nz := int(d[3] * 2.6 / CELL) + 1
		var hs := PackedFloat32Array()
		hs.resize(nx * nz)
		for gz in nz:
			for gx in nx:
				hs[gz * nx + gx] = height_at(x0 + gx * CELL, z0 + gz * CELL)
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		verts.resize(nx * nz)
		norms.resize(nx * nz)
		for gz in nz:
			for gx in nx:
				var h := hs[gz * nx + gx]
				verts[gz * nx + gx] = Vector3(x0 + gx * CELL, h, z0 + gz * CELL)
				var hl := hs[gz * nx + maxi(gx - 1, 0)]
				var hr := hs[gz * nx + mini(gx + 1, nx - 1)]
				var hd := hs[maxi(gz - 1, 0) * nx + gx]
				var hu := hs[mini(gz + 1, nz - 1) * nx + gx]
				norms[gz * nx + gx] = Vector3(hl - hr, 2.0 * CELL, hd - hu).normalized()
		var idx := PackedInt32Array()
		for gz in nz - 1:
			for gx in nx - 1:
				var a := gz * nx + gx
				if hs[a] < 0.01 and hs[a + 1] < 0.01 and hs[a + nx] < 0.01 and hs[a + nx + 1] < 0.01:
					continue
				idx.append_array([a, a + 1, a + nx + 1, a, a + nx + 1, a + nx])
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = norms
		arr[Mesh.ARRAY_INDEX] = idx
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.name = "Hill%d" % i
		mi.mesh = am
		mi.material_override = mat
		parent.add_child(mi)
