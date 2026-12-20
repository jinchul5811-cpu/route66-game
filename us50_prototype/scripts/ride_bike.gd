class_name RideBike
extends Node3D
## v79: 모텔 주차장의 오토바이를 타고 8방향으로 달린다.
## 그림: tools/gen_bike_ride.py → sprites/bike/ride_bike.png (방향 8줄 × 층), ride_rider*.png (탄 모습), ride_bike.json.
## - 오토바이: 방향마다 픽셀 모형을 돌려 자른 층을 앞뒤로 쌓는다 (수직 스택). 방향은 주인공 줄(0 남 … 7 남서)과 같다.
## - 탄 모습: 몸통·먼 쪽 팔다리 판은 안장 깊이(가운데 층), 카메라 쪽 다리·팔 판은 발판 깊이에 놓아 오토바이와 앞뒤가 맞는다.
## - E: 가까이 가면 타기, 타고 있으면 내리기. 타고 내릴 때 주인공이 폴짝 올라타고 내려선다.

const SHEET := preload("res://sprites/bike/ride_bike.png")
const RIDER := preload("res://sprites/bike/ride_rider.png")
const RIDER_NEAR := preload("res://sprites/bike/ride_rider_near.png")
const RIDER_HANDS := preload("res://sprites/bike/ride_rider_hands.png")   # v83: 핸들 잡은 아래팔·손
## v85: 사용자가 직접 고친 탄 모습(오토바이 + 주인공 한 장, 8방향). tools/import_ride_art.py 로 만든다.
## 타는 동안은 이 한 장을 가운데 깊이에 놓고, 층 오토바이·조합 라이더는 숨긴다. 예전 조합 라이더는 --ridecompose
const RIDE_FULL := preload("res://sprites/bike/ride_full.png")
const MOUNT_TIME := 0.42
const DISMOUNT_TIME := 0.36
const REACH := 1.7            # 이만큼 가까우면 [E] 타기
const BOB_FPS := 9.0          # 달릴 때 몸 들썩임

var main: Node
var player: Node3D
var texel := 0.0277
var pitch := 28.0
var layers := 39
var frames := 3
var near_depth: Array = []
var hand_depth: Array = []
var row := 5                  # 세워 둔 방향: 앞바퀴가 모텔(북서)을 본다
var state := "parked"         # parked, mounting, riding, dismounting
var _t := 0.0
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _bob_t := 0.0
var _layers: Array[Sprite3D] = []
var _rider: Sprite3D
var _rider_near: Sprite3D
var _rider_hands: Sprite3D
var _full: Sprite3D
var _use_full := true
var _body: StaticBody3D
var _shadow: MeshInstance3D
var _dz := 0.0


func setup(m: Node, p: Node3D, tx: float, pitch_deg: float, shadow_layer: int) -> void:
	main = m
	player = p
	texel = tx
	pitch = pitch_deg
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://sprites/bike/ride_bike.json"))
	layers = int(meta["layers"])
	frames = int(meta["frames"])
	near_depth = meta["near_depth"]
	hand_depth = meta.get("hand_depth", [])
	_dz = texel / sin(deg_to_rad(pitch))
	for k in layers:
		var s := _sprite(SHEET, 26.0)
		s.hframes = layers
		s.vframes = 8
		_layers.append(s)
	_rider = _sprite(RIDER, 50.0)
	_rider.hframes = frames
	_rider.vframes = 8
	_rider_near = _sprite(RIDER_NEAR, 50.0)
	_rider_near.hframes = frames
	_rider_near.vframes = 8
	_rider_hands = _sprite(RIDER_HANDS, 50.0)
	_rider_hands.hframes = frames
	_rider_hands.vframes = 8
	var fmeta: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://sprites/bike/ride_full.json"))
	_use_full = fmeta is Dictionary and not "--ridecompose" in OS.get_cmdline_user_args()
	if _use_full:
		var fw := float(fmeta["fw"])
		var fh := float(fmeta["fh"])
		# 판 (px, py) = 가운데 층 좌표 + (pad_x, pad_y). 층 판(96x64, offset (-1, 26))과 같은 자리에 오게
		_full = _sprite(RIDE_FULL, 58.0 + float(fmeta["pad_y"]) - fh * 0.5)
		_full.offset.x = -49.0 - float(fmeta["pad_x"]) + fw * 0.5
		_full.hframes = int(fmeta["frames"])
		_full.vframes = 8
		_full.visible = false
	_body = StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 1.1, 0.6)
	cs.shape = box
	cs.position = Vector3(0, 0.55, 0)
	_body.add_child(cs)
	_shadow = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.9, 0.75, 0.35)
	_shadow.mesh = bm
	_shadow.position = Vector3(0, 0.55, 0)
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_shadow.layers = shadow_layer
	_body.add_child(_shadow)
	add_child(_body)
	_place()


func _sprite(tex: Texture2D, oy: float) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = tex
	s.pixel_size = texel
	s.offset = Vector2(-1, oy)
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.shaded = false
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(s)
	return s


func riding() -> bool:
	return state != "parked"


## 타고 내리는 동안은 주인공을 멈춘다 (main._update_interaction)
func busy() -> bool:
	return state == "mounting" or state == "dismounting"


## 방향 줄 → 실제 이동 방향 (깊이 √2배)
static func dir_vec(r: int) -> Vector3:
	var a := deg_to_rad(r * 45.0)
	return Vector3(sin(a), 0.0, cos(a) * 1.41421356).normalized()


func _place() -> void:
	var kc := (layers - 1) / 2
	for k in layers:
		var s := _layers[k]
		s.frame = row * layers + k
		s.position = Vector3(0, 0.02, _dz * (kc - k))
	var f := 0
	if state == "riding" and Vector2(player.velocity.x, player.velocity.z).length() > 0.5:
		f = 1 + int(_bob_t) % 2
	_rider.frame = row * frames + f
	_rider.position = Vector3(0, 0.02, _dz * 0.01)
	var qn: float = near_depth[row]
	_rider_near.frame = row * frames + f
	_rider_near.position = Vector3(0, 0.02, _dz * (kc - qn))
	if not hand_depth.is_empty():
		_rider_hands.frame = row * frames + f
		_rider_hands.position = Vector3(0, 0.02, _dz * (kc - float(hand_depth[row])))
	var on := state == "riding"
	if _use_full:
		_full.frame = row * _full.hframes + f
		_full.position = Vector3(0, 0.02, _dz * 0.01)
		_full.visible = on
		for s in _layers:
			s.visible = not on
		_rider.visible = false
		_rider_near.visible = false
		_rider_hands.visible = false
	else:
		_rider.visible = on
		_rider_near.visible = on
		_rider_hands.visible = on
	var d := dir_vec(row)
	_body.rotation.y = atan2(-d.z, d.x)


## 매 프레임 (main._process). 반환: 화면에 띄울 안내 글 ("" = 없음)
func update(delta: float) -> String:
	match state:
		"parked":
			_place()
			return "[E] 오토바이 타기" if _near() else ""
		"mounting":
			_t += delta / MOUNT_TIME
			_hop(minf(_t, 1.0))
			if _t >= 1.0:
				state = "riding"
				player.riding = true
				_show_player(false)
				_body.collision_layer = 0
				_body.collision_mask = 0
				player.sprite.position.y = 0.02
			_place()
			return ""
		"riding":
			if player.global_position.distance_to(global_position) > 3.0:
				# 쓰러져 다른 곳에서 깨어나는 등 순간이동: 오토바이는 그 자리에 두고 내린 것으로
				_end_ride()
				return ""
			global_position = player.global_position
			if player._row >= 0:
				row = player._row
			_bob_t += delta * BOB_FPS * clampf(Vector2(player.velocity.x, player.velocity.z).length() / 6.0, 0.4, 1.4)
			_place()
			return "[E] 내리기"
		"dismounting":
			_t += delta / DISMOUNT_TIME
			_hop(minf(_t, 1.0))
			if _t >= 1.0:
				_end_ride()
			_place()
			return ""
	return ""


func _near() -> bool:
	var p: Vector3 = player.global_position
	return Vector2(p.x - global_position.x, (p.z - global_position.z) / 1.41421356).length() < REACH


## E를 눌렀을 때 (main이 이 오토바이 안내가 떠 있을 때만 부른다)
func interact() -> void:
	if state == "parked" and _near():
		state = "mounting"
		_t = 0.0
		_from = player.global_position
		_to = global_position
		# 타는 쪽을 보게
		var v := _to - _from
		if v.length() > 0.05:
			player.facing = Vector3(v.x, 0, v.z / 1.41421356).normalized()
	elif state == "riding":
		state = "dismounting"
		_t = 0.0
		player.riding = false
		_show_player(true)
		_from = global_position
		# 카메라 쪽 옆으로 내린다
		var d := dir_vec(row)
		var side := Vector3(-d.z, 0, d.x)
		if side.z < 0.0 or (absf(side.z) < 0.01 and side.x < 0.0):
			side = -side
		_to = global_position + Vector3(side.x * 0.9, 0, side.z * 0.9 * 1.41421356)
		_rider.visible = false
		_rider_near.visible = false
		_rider_hands.visible = false
		if _use_full:
			_full.visible = false
			for s in _layers:
				s.visible = true


## 폴짝: 위치는 from→to, 스프라이트는 포물선으로 들렸다 내려온다
func _hop(t: float) -> void:
	var e := t * t * (3.0 - 2.0 * t)
	var p := _from.lerp(_to, e)
	player.global_position = Vector3(p.x, player.global_position.y, p.z)
	player.velocity = Vector3.ZERO
	player.sprite.position.y = 0.02 + sin(t * PI) * 0.45


func _end_ride() -> void:
	state = "parked"
	player.riding = false
	_show_player(true)
	player.sprite.position.y = 0.02
	_body.collision_layer = 1
	_body.collision_mask = 1


func _show_player(on: bool) -> void:
	player.sprite.visible = on
	player.shadow_sprite.visible = on


func set_tint(c: Color) -> void:
	for s in _layers:
		s.modulate = c
	_rider.modulate = c
	_rider_near.modulate = c
	_rider_hands.modulate = c
	if _full:
		_full.modulate = c
