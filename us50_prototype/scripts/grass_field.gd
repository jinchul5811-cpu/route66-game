extends Node3D
## 황무지 곳곳의 마른 풀. 밟으면 꺾여 눕고 부스러기가 튄다(다시 자라지 않음).
## 임시 그래픽: 얇은 박스 잎 몇 장. 나중에 Sprite3D 두 장(서 있음/꺾임)으로 바꾸면 된다.

@export var count := 320
@export var area := Rect2(-50, -17, 125, 36)      # x, z(칸 단위)
## 풀을 놓지 않을 영역(칸 단위): 도로, 주유소 바닥
@export var exclude: Array[Rect2] = [Rect2(-300, 3.8, 600, 7.4), Rect2(-12, -7, 25, 11), Rect2(20, -11, 22, 15), Rect2(44, -10, 32, 14), Rect2(-50, -5, 14, 12)]
@export var seed_value := 66

const T := 1.41421356
var _tufts: Array = []   # [node, broken]
var _player: Node3D


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var placed := 0
	var tries := 0
	while placed < count and tries < count * 20:
		tries += 1
		var p := Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y))
		var bad := false
		for r in exclude:
			if r.has_point(p):
				bad = true
				break
		if bad:
			continue
		_tufts.append([_make_tuft(Vector3(p.x, 0, p.y * T), rng), false])
		placed += 1


func _make_tuft(pos: Vector3, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rng.randf() * TAU
	add_child(root)
	var col := Color(0.62, 0.56, 0.3).lerp(Color(0.45, 0.5, 0.28), rng.randf())
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 1.0
	for i in rng.randi_range(4, 7):
		var blade := MeshInstance3D.new()
		var b := BoxMesh.new()
		var h := rng.randf_range(0.35, 0.7)
		b.size = Vector3(0.07, h, 0.07)
		b.material = mat
		blade.mesh = b
		# 잎은 밑동을 축으로 꺾이도록 피벗 노드 아래에 둔다
		var pivot := Node3D.new()
		pivot.position = Vector3(rng.randf_range(-0.12, 0.12), 0, rng.randf_range(-0.12, 0.12))
		pivot.rotation = Vector3(rng.randf_range(-0.35, 0.35), rng.randf() * TAU, rng.randf_range(-0.35, 0.35))
		blade.position.y = h * 0.5
		pivot.add_child(blade)
		root.add_child(pivot)
	return root


func _physics_process(_delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player")
		if _player == null:
			return
	var pp := _player.global_position
	for t in _tufts:
		if t[1]:
			continue
		var n: Node3D = t[0]
		var d := n.global_position - pp
		d.y = 0
		if d.length() < 0.45:
			t[1] = true
			_break(n, Vector3(-d.x, 0, -d.z).normalized() if d.length() > 0.01 else Vector3.FORWARD)


func _break(n: Node3D, push: Vector3) -> void:
	# 잎이 밟힌 방향으로 눕고, 색이 바래고, 부스러기가 튄다
	for pivot in n.get_children():
		var tw := create_tween()
		var target := Vector3(randf_range(1.2, 1.5), pivot.rotation.y, 0)
		tw.tween_property(pivot, "rotation", target, 0.12).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(pivot, "scale", Vector3(1, randf_range(0.4, 0.7), 1), 0.12)
		var blade := pivot.get_child(0) as MeshInstance3D
		var m := (blade.mesh.surface_get_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
		m.albedo_color = m.albedo_color.darkened(0.25)
		blade.material_override = m
	var bits := CPUParticles3D.new()
	bits.one_shot = true
	bits.amount = 10
	bits.lifetime = 0.5
	bits.explosiveness = 1.0
	bits.direction = Vector3(-push.x, 1.2, -push.z)
	bits.spread = 50
	bits.initial_velocity_min = 1.0
	bits.initial_velocity_max = 2.2
	bits.gravity = Vector3(0, -9, 0)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.05, 0.05, 0.05)
	var mm := StandardMaterial3D.new()
	mm.albedo_color = Color(0.6, 0.52, 0.3)
	bm.material = mm
	bits.mesh = bm
	bits.position.y = 0.15
	n.add_child(bits)
	bits.emitting = true
