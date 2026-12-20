class_name DriveTruck
extends CharacterBody3D
## v86: 서부 픽업트럭 (1950년대 스텝사이드). 복셀 모델 tools/gen_pickup_truck.py → models/truck/*.glb
## - 운전: 가까이에서 [E] 타기 → W 가속 / S 브레이크·후진 / A·D 핸들. [E] 내리기.
## - 바퀴 4개가 속도만큼 굴러가고, 앞바퀴는 핸들만큼 꺾인다. 밤엔 전조등.
## - 모델은 실제 크기(높이·깊이 보정 전)로 만들었다. 화면 보정(높이·깊이 √2배)은 방향을 돌린 *뒤에* 걸어야
##   차가 어느 쪽을 봐도 길이가 그대로다: _scaler(1, √2, √2) > _yaw(회전) > 모델.
## - 충돌은 같은 순서로 변환한 상자 8꼭짓점의 볼록 모양 (방향이 바뀔 때마다 다시 만든다).
## - 움직임 계산은 보정 전 '실제' 평면(x, z/√2)에서 한다 (주인공 player.gd 와 같은 DEPTH).

const DEPTH := 1.41421356
const REACH := 2.0              # 차 둘레에서 이만큼 가까우면 [E] 타기
const MAX_SPEED := 11.0         # 앞으로 (칸/초). 오토바이(걷기 3.5 × 2.7 ≈ 9.5)보다 조금 빠르게
const MAX_REVERSE := 3.5
const ACCEL := 5.0
const BRAKE := 12.0
const COAST := 2.2              # 페달을 떼면 서서히
const MAX_STEER := deg_to_rad(32.0)
const STEER_RATE := deg_to_rad(110.0)    # 핸들 꺾는 속도 (초당)
const STEER_BACK := deg_to_rad(150.0)    # 손을 떼면 돌아오는 속도

var main: Node
var player: Node3D
var drivable := true            # false = 그림만 (정비 기지 탈출 트럭)
var state := "parked"           # parked, driving
var heading := 0.0              # 실제 평면에서 앞(+x)이 보는 각도 (rotation.y 와 같은 뜻)
var speed := 0.0                # 앞(+)·뒤(-) 속도, 실제 평면 칸/초
var steer := 0.0
var spin := 0.0
var length := 4.93
var width := 1.99
var wheel_r := 0.40
var wheelbase := 2.83

var _scaler: Node3D
var _yaw: Node3D
var _model: Node3D
var _wheels_front: Array[Node3D] = []
var _wheels_all: Array[Node3D] = []
var _driver: Node3D
var _shape: CollisionShape3D
var _shape_heading := INF
var _lights: Array[SpotLight3D] = []
var _tail_lights: Array[OmniLight3D] = []
var _dust: CPUParticles3D
var _cutscene_speed := -1.0


func setup(m: Node, p: Node3D, model: PackedScene, mat: Material, can_drive := true) -> void:
	main = m
	player = p
	drivable = can_drive
	var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://models/truck/pickup.json"))
	if meta is Dictionary:
		length = float(meta["length"])
		width = float(meta["width"])
		wheel_r = float(meta["wheel_radius"])
		wheelbase = float(meta["wheelbase"])
	_scaler = Node3D.new()
	_scaler.scale = Vector3(1.0, DEPTH, DEPTH)
	add_child(_scaler)
	_yaw = Node3D.new()
	_scaler.add_child(_yaw)
	_model = model.instantiate()
	_yaw.add_child(_model)
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = mat
	for nm in ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]:
		var w := _model.find_child(nm, true, false) as Node3D
		if w:
			_wheels_all.append(w)
			if nm.begins_with("Wheel_F"):
				_wheels_front.append(w)
	_driver = _model.find_child("Driver", true, false) as Node3D
	if _driver:
		_driver.visible = false
	# 접지 그림자 (차 방향을 따라 돈다)
	var cs := ContactShadow.make(length / 0.0277 * 0.98, width / 0.0277 * 0.95, 0.55, 0.85)
	_yaw.add_child(cs)
	# 충돌
	_shape = CollisionShape3D.new()
	_update_shape()
	add_child(_shape)
	if not drivable:
		collision_layer = 0
		collision_mask = 0
	# 전조등 2개 + 미등 (밤에 운전할 때)
	for s in [-1.0, 1.0]:
		var l := SpotLight3D.new()
		l.light_color = Color(1.0, 0.9, 0.7)
		l.spot_range = 14.0
		l.spot_angle = 24.0
		l.spot_attenuation = 0.8
		l.light_energy = 0.0
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		_lights.append(l)
		var t := OmniLight3D.new()
		t.light_color = Color(1.0, 0.15, 0.1)
		t.omni_range = 0.9
		t.light_energy = 0.0
		t.visible = false
		add_child(t)
		_tail_lights.append(t)
	# 뒷바퀴 흙먼지
	_dust = CPUParticles3D.new()
	_dust.amount = 36
	_dust.lifetime = 0.8
	_dust.emitting = false
	_dust.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2(0.09, 0.09)
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.82, 0.7, 0.54, 0.45)
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dm.vertex_color_use_as_albedo = true
	q.material = dm
	_dust.mesh = q
	_dust.direction = Vector3(0, 1, 0)
	_dust.spread = 50.0
	_dust.initial_velocity_min = 0.3
	_dust.initial_velocity_max = 0.9
	_dust.gravity = Vector3(0, 0.15, 0)
	_dust.scale_amount_min = 1.0
	_dust.scale_amount_max = 2.6
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.7))
	g.set_color(1, Color(1, 1, 1, 0.0))
	_dust.color_ramp = g
	add_child(_dust)
	_apply_pose()


## 실제 평면(보정 전)의 앞 방향
func forward_true() -> Vector2:
	return Vector2(cos(heading), -sin(heading))


## 차 기준 점(실제 크기, x 앞·y 위·z 오른쪽=조수석) → 월드 좌표 (차 위치 기준 오프셋)
func local_to_world(p: Vector3) -> Vector3:
	var f := forward_true()
	var side := Vector2(sin(heading), cos(heading))     # 모델 +z 쪽 (heading 0 이면 월드 +z = 카메라 쪽)
	var xz := f * p.x + side * p.z
	return Vector3(xz.x, p.y * DEPTH, xz.y * DEPTH)


func driving() -> bool:
	return state == "driving"


func busy() -> bool:
	return false


func _apply_pose() -> void:
	_yaw.rotation.y = heading
	for w in _wheels_all:
		var front := _wheels_front.has(w)
		w.rotation = Vector3(0.0, steer if front else 0.0, -spin)
	_update_shape()
	# 전조등·미등 자리
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var lp := local_to_world(Vector3(length * 0.5 - 0.15, 0.9, s * 0.78))
		var l := _lights[i]
		l.position = lp
		var aim := lp + local_to_world(Vector3(6.0, -1.0, s * 0.3))
		if (aim - lp).length() > 0.01:
			l.look_at(global_position + aim, Vector3.UP)
		_tail_lights[i].position = local_to_world(Vector3(-length * 0.5 - 0.35, 0.8, s * 0.6))
	_dust.position = local_to_world(Vector3(-length * 0.5 + 0.7, 0.1, 0.0))


func _update_shape() -> void:
	if absf(_shape_heading - heading) <= 0.004:
		return
	_shape_heading = heading
	var pts := PackedVector3Array()
	var hl := length * 0.5 - 0.06
	var hw := width * 0.5 - 0.04
	for x in [-hl, hl]:
		for z in [-hw, hw]:
			for y in [0.12, 1.25]:
				pts.append(local_to_world(Vector3(x, y, z)))
	var cp := ConvexPolygonShape3D.new()   # 점을 넣은 뒤 붙인다 (빈 모양은 오류)
	cp.points = pts
	_shape.shape = cp


## 매 프레임 (main._update_interaction). 반환: 안내 글 ("" = 없음)
func update(delta: float) -> String:
	if _cutscene_speed >= 0.0:
		_cutscene(delta)
		return ""
	if not drivable:
		return ""
	match state:
		"parked":
			_physics(delta, 0.0, 0.0)
			return "[E] 픽업트럭 타기" if _near() else ""
		"driving":
			if player.global_position.distance_to(global_position) > 4.0:
				# 쓰러져 다른 곳에서 깨어나는 등 순간이동: 차는 그 자리에 두고 내린 것으로
				_end_drive(false)
				return ""
			var thr := 0.0
			var st := 0.0
			if not (main.hud.window_open or main.hud.map_open or main.hud.reader_open):
				thr = Input.get_action_strength("move_up") - Input.get_action_strength("move_down")
				st = Input.get_action_strength("move_left") - Input.get_action_strength("move_right")
			_physics(delta, thr, st)
			player.global_position = Vector3(global_position.x, player.global_position.y, global_position.z)
			player.velocity = Vector3.ZERO
			_save()
			return "[E] 내리기"
	return ""



func _physics(delta: float, thr: float, st: float) -> void:
	# 핸들
	if absf(st) > 0.05:
		steer = move_toward(steer, st * MAX_STEER, STEER_RATE * delta)
	else:
		steer = move_toward(steer, 0.0, STEER_BACK * delta)
	# 페달: 가는 방향과 반대로 밟으면 브레이크
	if thr > 0.05:
		speed = move_toward(speed, MAX_SPEED * thr, (BRAKE if speed < 0.0 else ACCEL) * delta)
	elif thr < -0.05:
		speed = move_toward(speed, -MAX_REVERSE, (BRAKE if speed > 0.0 else ACCEL * 0.8) * delta)
	else:
		speed = move_toward(speed, 0.0, COAST * delta)
	speed *= lerpf(1.0, 0.985, GameState.storm)   # 모래바람이면 무겁다
	# 자전거 모형: 회전 속도 = v / 축간거리 × tan(조향)
	heading = wrapf(heading + speed / wheelbase * tan(steer) * delta, -PI, PI)
	var f := forward_true() * speed
	velocity = Vector3(f.x, 0.0, f.y * DEPTH)
	if absf(speed) > 0.01:
		var before := global_position
		move_and_slide()
		# 낭떠러지로는 못 간다 (앞·뒤 범퍼 자리가 균열 위면 되돌림)
		if main.has_method("_over_chasm"):
			for px in [length * 0.5 + 0.3, -length * 0.5 - 0.3]:
				var q := global_position + local_to_world(Vector3(px, 0, 0))
				if main._over_chasm(q.x, q.z):
					global_position = before
					speed = 0.0
					break
		# 벽에 박으면 속도가 줄어든다
		var moved := (global_position - before)
		var real := Vector2(moved.x, moved.z / DEPTH).length()
		if delta > 0.0 and real < absf(speed) * delta * 0.5:
			speed *= 0.5
		if Hills.active:
			global_position.y = Hills.height_at(global_position.x, global_position.z)
	spin += speed * delta / wheel_r
	_apply_pose()
	_dust.emitting = absf(speed) > 4.0 and GameState.current_level == "field"


func _near() -> bool:
	var d := player.global_position - global_position
	var t := Vector2(d.x, d.z / DEPTH)
	# 차 방향 기준으로 상자 둘레 거리
	var f := forward_true()
	var s := Vector2(sin(heading), cos(heading))
	var along := absf(t.dot(f)) - length * 0.5
	var across := absf(t.dot(s)) - width * 0.5
	return maxf(along, across) < REACH * 0.5 + 0.2


## E를 눌렀을 때 (안내가 떠 있을 때만)
func interact() -> void:
	if state == "parked" and _near():
		state = "driving"
		player.riding = true
		_show_player(false)
		add_collision_exception_with(player)
		player.add_collision_exception_with(self)
		if _driver:
			_driver.visible = true
		Sfx.play("door")
	elif state == "driving":
		if absf(speed) > 2.0:
			main.hud.toast("먼저 차를 세우자.", 1.5)
			return
		_end_drive(true)


func _end_drive(place_player: bool) -> void:
	state = "parked"
	speed = 0.0
	player.riding = false
	_show_player(true)
	if _driver:
		_driver.visible = false
	_dust.emitting = false
	for l in _lights:
		l.visible = false
	for t in _tail_lights:
		t.visible = false
	if place_player:
		# 운전석 쪽(왼쪽)으로 내린다. 막혀 있으면 조수석 쪽
		var spots := [Vector3(0.3, 0, -(width * 0.5 + 0.55)), Vector3(0.3, 0, width * 0.5 + 0.55),
				Vector3(-(length * 0.5 + 0.6), 0, 0), Vector3(length * 0.5 + 0.6, 0, 0)]
		var space := get_world_3d().direct_space_state
		for sp in spots:
			var w: Vector3 = global_position + local_to_world(sp)
			var q := PhysicsShapeQueryParameters3D.new()
			var sph := SphereShape3D.new()
			sph.radius = 0.3
			q.shape = sph
			q.transform = Transform3D(Basis(), w + Vector3(0, 0.5, 0))
			q.exclude = [get_rid(), player.get_rid()]
			if space.intersect_shape(q, 1).is_empty() and not (main.has_method("_over_chasm") and main._over_chasm(w.x, w.z)):
				player.global_position = Vector3(w.x, player.global_position.y, w.z)
				break
		Sfx.play("door")
	player.reset_physics_interpolation()
	# 내린 뒤에는 다시 부딪힌다
	remove_collision_exception_with(player)
	player.remove_collision_exception_with(self)
	_save()


func _show_player(on: bool) -> void:
	player.sprite.visible = on
	player.shadow_sprite.visible = on


## 밤 전조등: main._update_lighting 에서 어두운 정도(0 낮 ~ 1 밤)를 넘겨준다
func set_night(dark: float) -> void:
	var on := (driving() or _cutscene_speed >= 0.0) and dark > 0.25
	for l in _lights:
		l.visible = on
		l.light_energy = 2.2 * dark
	for t in _tail_lights:
		t.visible = on
		t.light_energy = 0.3 * dark


## 데모 엔딩: 운전자를 태우고 앞으로 달려 나간다 (충돌 없음)
func drive_away() -> void:
	_cutscene_speed = 0.0
	if _driver:
		_driver.visible = true


func _cutscene(delta: float) -> void:
	_cutscene_speed = minf(_cutscene_speed + 4.5 * delta, 14.0)
	steer = move_toward(steer, 0.0, STEER_BACK * delta)
	var f := forward_true() * _cutscene_speed
	global_position += Vector3(f.x, 0.0, f.y * DEPTH) * delta
	spin += _cutscene_speed * delta / wheel_r
	_apply_pose()
	_dust.emitting = _cutscene_speed > 3.0


## 세워 둔 자리를 기억한다 (장소를 오가도 그대로. 처음부터 다시 하면 지워짐)
func _save() -> void:
	if drivable:
		GameState.flags["truck_pos"] = global_position
		GameState.flags["truck_heading"] = heading


func restore() -> void:
	if drivable and GameState.flags.has("truck_pos"):
		global_position = GameState.flags["truck_pos"]
		heading = float(GameState.flags.get("truck_heading", heading))
		_apply_pose()
