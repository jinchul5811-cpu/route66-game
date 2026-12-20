extends CharacterBody3D
## 코요테: 황무지의 첫 위협. 혼자 또는 둘이 제 영역(home)을 어슬렁거린다.
## v79: 실제 코요테처럼 행동한다.
##  1) 간 보기(STALK): 바로 달려들지 않고 거리를 두고 따라오며 빙빙 돈다. 그동안 대담함(bold)이 쌓인다.
##  2) 대담함이 차면 등 뒤에서 달려들어(RUSH) 다리를 재빨리 물고(BITE) 바로 뒤로 빠진다(BACKOFF). 매달리지 않는다.
##  3) 주인공이 질주해 도망치면 쫓아온다(CHASE). 걷는 주인공은 따라잡히고, 질주하면 따돌릴 수 있다.
##  4) 쪼그려 뒤지고 있거나 체력이 낮으면 훨씬 빨리 대담해진다. 등을 보이면 조금 더.
##  5) 주인공이 마주 보면 머뭇거리고, 마주 보며 다가오거나 총을 쏘면(빗나가도) 물러난다. 세 번 쫓기면 포기.
##  6) 새벽·해 질 녘에 가장 활발하고(멀리서 알아채고 빨리 대담해짐), 한낮엔 굼뜨다.
## 산탄 한 알이면 죽고, 한 마리가 죽으면 짝은 겁먹고 흩어졌다가 한참 뒤 영역으로 돌아온다.

const DEPTH := 1.41421356
const SHEET := preload("res://sprites/coyote/coyote_sheet.png")
const HERO_SHADER := preload("res://shaders/hero_sprite.gdshader")
const SHADOW_SHADER := preload("res://shaders/hero_shadow.gdshader")
## 시트: 64×64 칸, 8줄(남, 남동, 동, 북동, 북, 북서, 서, 남서) × 33칸
## 0 정지 · 1~8 달리기 · 9~16 서 있기 · 17~24 물기 · 25~32 쓰러짐 · 33~40 걷기(v49)
## v49: 줄마다 발바닥을 같은 높이(칸 위에서 45px)에 맞춰 둠 → FEET_OFFSET 하나로 충분
const COLS := 41
const WALK_COL := 33
const TURN_STEP := 0.06      # 한 방향(45°)씩 도는 간격
const BITE_STOP := 0.75      # 이보다 가까우면 더 파고들지 않는다(주인공 몸에 겹치지 않게)
const RUN_COL := 1
const IDLE_COL := 9
const BITE_COL := 17
const DIE_COL := 25
const FEET_OFFSET := 13.0   # v49: 실제 비율 코요테(높이 약 28px), 발끝이 칸 중심 아래 13px

const TROT_SPEED := 1.6
const CHASE_SPEED := 5.0     # 걷기(3.5)보다 빠르고 질주(6.1)보다 느리다
const FLEE_SPEED := 6.0
const NOTICE_MIN := 5.0      # 한낮(굼뜰 때) 알아채는 거리 = NOTICE_MIN + NOTICE_ADD × 활동도
const NOTICE_ADD := 6.0
const STALK_FAR := 7.0       # 간 볼 때 거리: 대담함 0이면 이만큼, 1이면 STALK_NEAR까지 다가온다
const STALK_NEAR := 3.6
const STALK_MAX := 45.0      # 이만큼 간을 봐도 대담해지지 못하면 흥미를 잃는다
const ORBIT_SPEED := 0.32    # 빙빙 도는 각속도 (rad/초)
const RUSH_SPEED := 5.6      # 물려고 달려드는 속도
const BITE_BOLD := 1.0       # 대담함이 이만큼 차면 달려든다
const GIVE_UP_CONFRONTS := 3 # 이만큼 쫓겨나면 포기하고 영역으로
const HEAR_SHOT := 20.0      # 총소리를 듣고 달아나는 거리
const GIVE_UP := 16.0        # 이만큼 멀어지면 쫓기를 포기
const LEASH := 26.0          # 영역에서 이만큼 벗어나면 돌아감
const BITE_RANGE := 1.15
const BITE_DAMAGE := 4.0     # v79: 낮게 무는 가벼운 물림
const BITE_COOLDOWN := 3.0
const CHASE_TIME := 9.0     # 이만큼 쫓다 못 잡으면 흥미를 잃고
const CALM_TIME := 6.0      # 이 시간 동안은 다시 알아채지 않는다
const CORPSE_STAY := 4.0     # 시체가 남는 게임 속 시간(시간). 지난 뒤 주인공이 멀리 있으면 치운다
const CORPSE_CLEAR_DIST := 18.0
const BLOOD_TEX := preload("res://sprites/fx/blood_pool.png")
const BLOOD_SHADER := preload("res://shaders/blood_pool.gdshader")
const DUST_TEX := preload("res://sprites/fx/impact_sand_sheet.png")
const MAX_HP := 1         # v50: 산탄 한 알이라도 맞으면 쓰러진다 (현실적으로)

enum State { WANDER, CHASE, BITE, BACKOFF, FLEE, DEAD, STALK, RUSH }   # v79: 뒤 둘 추가 (번호 유지)

var home := Vector3.ZERO
var key := ""                 # GameState.coyotes_dead 키
var pack: Array = []          # 같은 무리
var state := State.WANDER
var hp := MAX_HP
var facing := Vector3(0, 0, 1)
var _t := 0.0                 # 상태 안에서 흐른 시간
var _anim_t := 0.0
var _wander_to := Vector3.ZERO
var _bite_cd := 0.0
var _calm := 0.0
var _bit := false
var _flash := 0.0
var _pool: MeshInstance3D
var _pool_full := false
var _dust_done := false
var _died_at := 0.0
var _ground_y := 0.0
var _row := 0
var _turn_t := 0.0
var _stuck_t := 0.0
var _detour := Vector3.ZERO
var _detour_t := 0.0
var bold := 0.0               # v79: 대담함 0~1. 차면 달려든다
var _orbit := 0.0             # 주인공 둘레 각도 (간 보기)
var _orbit_dir := 1.0
var _orbit_flip := 5.0
var _stalk_t := 0.0
var _confronts := 0
var _calm_run := 0.0          # 질주 멈춤을 지켜본 시간 (CHASE → STALK)
var last_reason := ""         # 마지막 상태 전환 이유 (테스트·디버그용)
var sprite: Sprite3D
var shadow: Sprite3D
var _mat: ShaderMaterial
var _shape: CollisionShape3D
var player: CharacterBody3D

signal bit_player(amount: float)
signal yelped
signal died


func _ready() -> void:
	add_to_group("coyote")
	collision_layer = 1 << 4      # 총알(광선)엔 맞고
	collision_mask = 1            # 벽·바위엔 막힌다
	_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.8, 1.3, 0.8)   # 그림보다 키가 크다: 가슴 높이로 쏘는 산탄 알갱이가 맞도록
	_shape.shape = box
	_shape.position = Vector3(0, 0.65, 0)
	add_child(_shape)
	sprite = Sprite3D.new()
	sprite.texture = SHEET
	sprite.hframes = COLS
	sprite.vframes = 8
	sprite.offset = Vector2(0, FEET_OFFSET)
	sprite.position = Vector3(0, 0.02, 0)
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat = ShaderMaterial.new()
	_mat.shader = HERO_SHADER
	_mat.set_shader_parameter("sheet", SHEET)
	_mat.set_shader_parameter("sheet_px", Vector2(SHEET.get_width(), SHEET.get_height()))
	_mat.set_shader_parameter("rows", 8.0)
	_mat.set_shader_parameter("depth_bias", 0.3)
	_mat.set_shader_parameter("feet_v", 45.0 / 64.0)
	_mat.set_shader_parameter("normals", preload("res://sprites/coyote/coyote_sheet_n.png"))
	_mat.set_shader_parameter("has_normals", true)
	sprite.material_override = _mat
	add_child(sprite)
	shadow = Sprite3D.new()
	shadow.texture = SHEET
	shadow.hframes = COLS
	shadow.vframes = 8
	shadow.offset = sprite.offset
	shadow.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	shadow.double_sided = true
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	shadow.layers = 1 << 3
	var sm := ShaderMaterial.new()
	sm.shader = SHADOW_SHADER
	sm.set_shader_parameter("sheet", SHEET)
	shadow.material_override = sm
	add_child(shadow)
	add_child(ContactShadow.make(30.0, 16.0, 0.55, 0.78))
	_wander_to = home
	_ground_y = global_position.y
	if GameState.coyotes_dead.has(key):
		_set_dead(true)


## 화면 1픽셀 크기·카메라 기울기 (main이 넣어 줌)
func setup_view(px: float, y_scale: float) -> void:
	sprite.pixel_size = px
	shadow.pixel_size = px
	_mat.set_shader_parameter("y_scale", y_scale)


func set_tint(c: Color) -> void:
	_mat.set_shader_parameter("tint", c if _flash <= 0.0 else Color(2.2, 2.0, 1.9))


## 따라오거나 쫓거나 물고 있는 중 (주인공이 담배를 꺼내지 않게)
func is_hunting() -> bool:
	return state in [State.STALK, State.RUSH, State.CHASE, State.BITE, State.BACKOFF]


## v79: 총소리 (main.fire_shotgun, 빗나가도). 가까이서 들으면 놀라 달아나고 대담함이 사라진다
func hear_shot(from: Vector3) -> void:
	if state == State.DEAD or state == State.FLEE:
		return
	var d := Vector2(from.x - global_position.x, (from.z - global_position.z) / DEPTH).length()
	if d > HEAR_SHOT:
		return
	bold = 0.0
	_confronts += 1
	last_reason = "shot"
	scare(randf_range(3.0, 5.0))


func is_dead() -> bool:
	return state == State.DEAD


## 산탄총 알갱이에 맞음 (main.fire_shotgun). n = 맞은 알갱이 수
func hit(n: int, from_dir: Vector3) -> void:
	if state == State.DEAD:
		return
	hp -= n
	_flash = 0.12
	velocity = from_dir.normalized() * (7.5 if hp <= 0 else 6.0)   # 맞은 쪽으로 튕겨 나가며 쓰러진다
	Sfx.play_at("coyote_yelp", global_position, 2.0 if hp <= 0 else 0.0)
	if hp <= 0:
		_set_dead(false)
		_blood(global_position, 2, 0.45)   # 맞은 자리에 튄 피
		GameState.coyotes_dead[key] = {"pos": global_position, "t": now()}
		died.emit()
		for c in pack:
			if is_instance_valid(c) and c != self and not c.is_dead():
				c.scare(7.0)
		return
	yelped.emit()
	bold = 0.0
	scare(2.5)


## 겁먹고 달아남 (secs초 뒤 영역으로 돌아옴)
func scare(secs: float) -> void:
	if state == State.DEAD:
		return
	_go(State.FLEE)
	_t = -secs


## 시체 기록 시계 (게임 속 누적 시간. 배속을 따른다)
static func now() -> float:
	return GameState.game_hours


## 다시 불러온 필드에 시체를 남길지 (GameState.coyotes_dead 기록)
static func corpse_fresh(rec) -> bool:
	return rec is Dictionary and now() - float(rec.t) < CORPSE_STAY


func _blood(pos: Vector3, cell: int, spread: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(56, 34) * 0.0277
	q.orientation = PlaneMesh.FACE_Y
	var m := ShaderMaterial.new()
	m.shader = BLOOD_SHADER
	m.set_shader_parameter("atlas", BLOOD_TEX)
	q.material = m
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true            # 시체가 미끄러져도 핏자국은 그 자리에
	add_child(mi)
	mi.global_position = Vector3(pos.x, _ground_y + 0.012, pos.z + 0.18)   # 몸 앞쪽(화면 아래)으로 조금: 시체에 다 가리지 않게
	mi.set_instance_shader_parameter("cell", float(cell))
	mi.set_instance_shader_parameter("spread", spread)
	return mi


func _set_dead(instant: bool) -> void:
	state = State.DEAD
	if not instant:
		_died_at = now()   # 다시 불러온 시체는 main이 원래 죽은 시각을 넣어 준다
	_pool_full = instant
	_shape.disabled = true
	collision_layer = 0
	_anim_t = 99.0 if instant else 0.0


func _go(s: State) -> void:
	if state == State.DEAD:
		return
	state = s
	_t = 0.0
	_anim_t = 0.0
	_bit = false


## 쓰러진 뒤: 땅에 부딪힐 때 모래 먼지, 몸 밑으로 피가 천천히 번짐, 오래 지나면 (안 볼 때) 치움
func _after_death(delta: float) -> void:
	if not _dust_done and _anim_t >= 5.0 and not _pool_full:
		_dust_done = true
		var d := PixelFx.spawn(get_parent(), DUST_TEX, 3, 2, 6, 12.0, global_position + Vector3(0, 0.2, 0), 2.0)
		d.modulate = Color(0.85, 0.72, 0.55)
	if _pool == null and (_pool_full or (_anim_t >= 8.0 and velocity.length() < 0.2)):
		_pool = _blood(global_position, get_instance_id() % 2, 1.0 if _pool_full else 0.0)
		if GameState.coyotes_dead.get(key) is Dictionary:
			GameState.coyotes_dead[key].pos = global_position   # 미끄러져 멈춘 자리
	elif _pool and not _pool_full:
		var sp: float = _pool.get_instance_shader_parameter("spread")
		_pool.set_instance_shader_parameter("spread", minf(1.0, sp + delta / 6.0))   # 6초에 걸쳐 번진다
	if now() - _died_at > CORPSE_STAY and player and player.global_position.distance_to(global_position) > CORPSE_CLEAR_DIST:
		queue_free()


func _is_night() -> bool:
	return GameState.hour < 6.0 or GameState.hour > 19.5


## v79: 하루 중 활동도 0.4~1. 새벽(4.5~7.5시)·해 질 녘(17.5~21시)이 가장 활발, 밤은 그다음, 한낮은 굼뜨다
static func activity_at(h: float) -> float:
	if (h >= 4.5 and h < 7.5) or (h >= 17.5 and h < 21.0):
		return 1.0
	if h >= 21.0 or h < 4.5:
		return 0.8
	if h >= 10.5 and h < 16.0:
		return 0.4
	return 0.65


## 주인공이 나를 어떻게 대하나: 0 신경 안 씀, 1 마주 봄(머뭇거림), 2 마주 보며 다가옴(쫓아냄)
func _stance(dir_pc: Vector3, dist: float) -> int:
	if player.searching or player.frozen:
		return 0
	var look: Vector3 = player.aim_dir() if player.armed else player.facing
	var face := look.dot(dir_pc)
	var pv := Vector3(player.velocity.x, 0.0, player.velocity.z)
	if face > 0.7 and pv.dot(dir_pc) > 1.5 and dist < 8.0:
		return 2
	if face > 0.7 and dist < 10.0:
		return 1
	return 0


## 짝이 지금 달려들거나 물고 있으면 차례를 기다린다
func _mate_busy() -> bool:
	for c in pack:
		if is_instance_valid(c) and c != self and c.state in [State.RUSH, State.BITE]:
			return true
	return false


func _start_stalk(reason: String) -> void:
	_go(State.STALK)
	last_reason = reason
	_stalk_t = 0.0
	var off := global_position - player.global_position
	_orbit = atan2(off.z / DEPTH, off.x)
	# 짝이 이미 간을 보고 있으면 반대편으로 돈다
	for c in pack:
		if is_instance_valid(c) and c != self and c.state == State.STALK:
			_orbit_dir = -c._orbit_dir
			break


func _lose_interest(reason: String, calm: float) -> void:
	_go(State.WANDER)
	last_reason = reason
	_wander_to = home
	_calm = calm
	bold = 0.0


func _physics_process(delta: float) -> void:
	_t += delta
	_bite_cd = maxf(0.0, _bite_cd - delta)
	_calm = maxf(0.0, _calm - delta)
	_flash = maxf(0.0, _flash - delta)
	if player == null or state == State.DEAD:
		velocity = velocity.move_toward(Vector3.ZERO, 20.0 * delta)
		if state == State.DEAD:
			move_and_slide()
			global_position.y = _ground_y + Hills.height_at(global_position.x, global_position.z)
			_after_death(delta)
		_animate(delta)
		return
	var to_p := player.global_position - global_position
	to_p.y = 0.0
	var dir_cp := to_p.normalized() if to_p.length() > 0.01 else facing   # 나 → 주인공
	var dir_pc := -dir_cp                                                  # 주인공 → 나
	var dist := Vector2(to_p.x, to_p.z / DEPTH).length()    # 화면 칸 기준 거리
	var from_home := Vector2(global_position.x - home.x, (global_position.z - home.z) / DEPTH).length()
	var act := activity_at(GameState.hour)
	var notice := NOTICE_MIN + NOTICE_ADD * act
	# 조사 창을 열고 쪼그려 뒤지는 동안(frozen)에도 코요테는 움직인다. 지도·일기를 읽는 동안은 멈춤
	var active: bool = GameState.threats_enabled and GameState.current_level == "field" and (not player.frozen or player.searching)
	if player.get("riding") == true:   # 오토바이 탄 사람은 노리지 않는다 (엔진 소리에 물러남)
		active = false
	var stance := _stance(dir_pc, dist) if active else 0
	var fleeing_me: bool = GameState.sprinting and Vector3(player.velocity.x, 0, player.velocity.z).dot(dir_pc) < -1.0
	var want := Vector3.ZERO
	var face_player := false
	match state:
		State.WANDER:
			if Vector2(global_position.x - _wander_to.x, (global_position.z - _wander_to.z) / DEPTH).length() < 0.4 or _t > 6.0:
				_t = 0.0
				var a := randf() * TAU
				var r := randf_range(0.5, 4.0)
				_wander_to = home + Vector3(cos(a) * r, 0, sin(a) * r * DEPTH)
			# 한낮엔 쉬는 시간이 길다
			if fmod(_t, 6.0) < 1.0 + 2.5 * act:
				want = (_wander_to - global_position).normalized() * TROT_SPEED
			if active and dist < notice and _calm <= 0.0:
				# 바로 쫓지 않고 조용히 간을 보기 시작 (짝도 같이)
				_start_stalk("noticed")
				for c in pack:
					if is_instance_valid(c) and c != self and c.state == State.WANDER and c._calm <= 0.0:
						c.bold = 0.0
						c._start_stalk("mate")
		State.STALK:
			_stalk_t += delta
			if not active or dist > GIVE_UP or from_home > LEASH:
				_lose_interest("lost", CALM_TIME)
			elif _stalk_t > STALK_MAX and bold < 0.5:
				_lose_interest("bored", CALM_TIME * 2.0)
			elif fleeing_me and dist < notice + 2.0:
				# 도망치는 먹잇감은 쫓는다
				_go(State.CHASE)
				last_reason = "prey_ran"
				Sfx.play_at("coyote_growl", global_position)
				for c in pack:
					if is_instance_valid(c) and c != self and c.state == State.STALK:
						c._go(State.CHASE)
						c.last_reason = "mate_ran"
			elif stance == 2:
				_confronted()
			else:
				# 대담함: 시간이 지날수록, 활발한 시간일수록, 쪼그려 뒤지거나 약하거나 등을 보이면 빨리 찬다
				var gain := 0.03 + 0.05 * act
				if player.searching:
					gain += 0.22
				if GameState.health < 40.0:
					gain += 0.06
				if (player.aim_dir() if player.armed else player.facing).dot(dir_pc) < -0.3:
					gain += 0.04
				if stance == 1:
					gain = -0.10 if not player.armed else -0.18   # 눈을 마주치면 머뭇거린다
				bold = clampf(bold + gain * delta, 0.0, 1.2)
				if bold >= BITE_BOLD and _bite_cd <= 0.0 and not _mate_busy():
					_go(State.RUSH)
					last_reason = "bold"
					Sfx.play_at("coyote_growl", global_position)
				else:
					# 주인공 둘레를 천천히 돌며 거리를 유지한다 (대담할수록 가까이)
					_orbit_flip -= delta
					if _orbit_flip <= 0.0:
						_orbit_flip = randf_range(4.0, 8.0)
						if randf() < 0.5:
							_orbit_dir = -_orbit_dir
							for c in pack:   # 짝은 계속 반대편으로 돈다
								if is_instance_valid(c) and c != self and c.state == State.STALK:
									c._orbit_dir = -_orbit_dir
									c._orbit_flip = randf_range(4.0, 8.0)
					_orbit += _orbit_dir * ORBIT_SPEED * delta
					var r := lerpf(STALK_FAR, STALK_NEAR, clampf(bold, 0.0, 1.0))
					var tgt := player.global_position + Vector3(cos(_orbit), 0, sin(_orbit) * DEPTH) * r
					var err := tgt - global_position
					err.y = 0.0
					var e := Vector2(err.x, err.z / DEPTH).length()
					if e > 0.35:
						want = err.normalized() * clampf(e * 1.4, 0.8, 4.4)
					face_player = want.length() < 1.0   # 멈춰 서면 주인공을 지켜본다
					if _stuck_t > 0.6:   # 바위에 막히면 반대로 돈다
						_orbit_dir = -_orbit_dir
						_stuck_t = 0.0
		State.RUSH:
			# 등 뒤·옆에서 낮게 달려든다. 마주 보면 멈칫하고 물러난다
			if not active or _t > 3.5:
				_start_stalk("rush_timeout")
			elif stance >= 1 and dist > 2.0:
				bold = maxf(0.0, bold - 0.45)
				_start_stalk("rush_faced")
				_t = 0.0
			elif dist < BITE_RANGE:
				_go(State.BITE)
				last_reason = "rush"
			else:
				want = dir_cp * RUSH_SPEED
				want = _avoid(want, to_p, RUSH_SPEED)
		State.CHASE:
			if not active or dist > GIVE_UP or from_home > LEASH or _t > CHASE_TIME:
				_lose_interest("chase_lost", CALM_TIME)
			elif stance == 2:
				_confronted()
			elif dist < BITE_RANGE and _bite_cd <= 0.0:
				_go(State.BITE)
				last_reason = "chase"
			else:
				# 주인공이 질주를 멈추면 다시 간을 본다 (도망친 먹잇감이라 더 대담해짐)
				_calm_run = _calm_run + delta if not GameState.sprinting else 0.0
				if _calm_run > 0.8 and dist > 2.5:
					_calm_run = 0.0
					bold = minf(1.0, bold + 0.3)
					_start_stalk("prey_stopped")
				else:
					var side := Vector3(-to_p.z, 0, to_p.x).normalized() * (0.35 if get_instance_id() % 2 == 0 else -0.35)
					want = (dir_cp + side * clampf(dist / 6.0, 0.0, 1.0)).normalized() * CHASE_SPEED
					want = _avoid(want, to_p, CHASE_SPEED)
		State.BITE:
			# 다리를 재빨리 물고 바로 놓는다
			want = dir_cp * 2.0 if _t < 0.2 and dist > BITE_STOP else Vector3.ZERO
			if not _bit and _t > 0.25:
				_bit = true
				if dist < BITE_RANGE + 0.35 and active:
					Sfx.play_at("coyote_bite", global_position)
					GameState.damage(BITE_DAMAGE, "코요테에게 물림")
					bit_player.emit(BITE_DAMAGE)
			if _t > 0.5:
				_bite_cd = BITE_COOLDOWN
				_go(State.BACKOFF)
		State.BACKOFF:
			# 한 발 뒤로 뛰고, 돌아서 거리를 벌린 뒤 다시 간을 본다
			if _t < 0.3:
				want = dir_pc * 4.0
				face_player = true
			else:
				want = dir_pc * 5.0
			if (_t > 0.6 and dist > STALK_NEAR + 0.8) or _t > 1.8:
				bold = 0.35   # 한 번 물어 봤으니 다음엔 조금 더 빨리
				_start_stalk("bit")
		State.FLEE:
			var away := dir_pc if dist < 20.0 else (home - global_position).normalized()
			want = away * FLEE_SPEED
			if _t > 0.0:   # scare(secs)가 음수에서 시작시킨다
				if active and _confronts < GIVE_UP_CONFRONTS and dist < GIVE_UP and from_home < LEASH:
					_start_stalk("regroup")   # 멀찍이서 다시 간을 본다
				else:
					_lose_interest("gave_up", 25.0 if _confronts >= GIVE_UP_CONFRONTS else 3.0)
					_confronts = 0
	var acc := 14.0 if state != State.WANDER and state != State.STALK else 6.0
	velocity = velocity.move_toward(want, acc * delta)
	velocity.y = 0.0
	move_and_slide()
	global_position.y = _ground_y + Hills.height_at(global_position.x, global_position.z)   # 소품과 겹쳐 스폰돼도 땅속으로 밀려 내려가지 않게
	_detour_t = maxf(0.0, _detour_t - delta)
	var real := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	_stuck_t = _stuck_t + delta if state in [State.CHASE, State.RUSH, State.STALK] and want.length() > 2.0 and real < 0.6 else 0.0
	if state == State.BITE or state == State.RUSH or state == State.CHASE or face_player:
		if to_p.length() > 0.05:
			facing = dir_cp
	elif velocity.length() > 0.3:
		facing = velocity.normalized()
	_animate(delta)


## 마주 보며 다가오면 물러난다 (세 번째면 포기)
func _confronted() -> void:
	_confronts += 1
	bold = maxf(0.0, bold - 0.6)
	last_reason = "confronted"
	Sfx.play_at("coyote_yelp", global_position, -8.0)
	scare(randf_range(1.5, 2.5) if _confronts < GIVE_UP_CONFRONTS else 6.0)


## 장애물에 막혀 제자리면 잠깐 옆으로 돌아간다
func _avoid(want: Vector3, to_p: Vector3, spd: float) -> Vector3:
	if _detour_t > 0.0:
		return (want.normalized() * 0.3 + _detour).normalized() * spd
	if _stuck_t > 0.5:
		_detour = Vector3(-to_p.z, 0, to_p.x).normalized() * (1.0 if randf() < 0.5 else -1.0)
		_detour_t = 0.9
		_stuck_t = 0.0
	return want


func _animate(delta: float) -> void:
	var ang := atan2(facing.x, facing.z)
	var target := posmod(int(round(ang / (PI / 4.0))), 8)
	# 주인공처럼 45°씩 돌아간다 (죽을 때는 바로)
	_turn_t -= delta
	if state == State.DEAD:
		_row = target
	elif target != _row and _turn_t <= 0.0:
		_row = posmod(_row + (1 if posmod(target - _row, 8) < 4 else -1), 8) if posmod(target - _row, 8) != 4 else (posmod(_row + 1, 8) if mini(posmod(_row + 1, 8), 8 - posmod(_row + 1, 8)) <= mini(posmod(_row - 1, 8), 8 - posmod(_row - 1, 8)) else posmod(_row - 1, 8))
		_turn_t = TURN_STEP
	var row := _row
	var col := IDLE_COL
	var spd := Vector2(velocity.x, velocity.z / DEPTH).length()
	match state:
		State.DEAD:
			_anim_t += delta * 10.0
			col = DIE_COL + mini(int(_anim_t), 7)
		State.BITE:
			_anim_t += delta * 13.0
			col = BITE_COL + mini(int(_anim_t), 7)
		_:
			if spd > 0.3 and state == State.BACKOFF and _t < 0.3:
				# 주인공을 보면서 뒷걸음: 걷기 프레임을 거꾸로
				_anim_t += delta * 10.0
				col = WALK_COL + 7 - int(_anim_t) % 8
			elif spd > 0.3 and spd < 2.6 and state != State.CHASE and state != State.RUSH:
				_anim_t += delta * lerpf(5.0, 10.0, clampf(spd / 2.6, 0.0, 1.0))
				col = WALK_COL + int(_anim_t) % 8
			elif spd > 0.3:
				_anim_t += delta * lerpf(8.0, 14.0, clampf(spd / CHASE_SPEED, 0.0, 1.0))
				col = RUN_COL + int(_anim_t) % 8
			else:
				_anim_t += delta * 5.0
				col = IDLE_COL + int(_anim_t) % 8
	sprite.frame = row * COLS + col
	shadow.frame = sprite.frame
