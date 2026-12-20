extends CharacterBody3D
## 임시 주인공: 박스 두 개(몸, 머리) + 시선 표시.
## WASD로 이동, 시선(=손전등 방향)은 main이 마우스 위치로 정해 준다.

const DEPTH := 1.41421356  # 45° 카메라 보정: 깊이 방향 1칸 = √2 유닛

@export var speed := 3.5  # 화면 기준 초당 칸 수
@export var sprint_multiplier := 1.75
const ACCEL := 22.0        # 출발·가속 (칸/초²)
const STOP_WALK := 20.0    # 걷다 멈추기: 거의 바로
const STOP_RUN := 10.0     # 전력질주에서 멈추기: 약 0.6초 미끄러짐
const TURN_RUN := 13.0     # 전력질주 중 급히 꺾기
var skidding := false
@export var stamina_drain := 15.0      # 달릴 때 초당 소모
@export var stamina_regen := 14.0      # 쉴 때 초당 회복
@export var regen_delay := 1.0         # 달리기를 멈춘 뒤 회복 시작까지(초)

var running := false
var _rest_t := 0.0

var facing := Vector3(0, 0, 1)
var aim_point := Vector3.ZERO
var frozen := false
var riding := false          # v79: 오토바이를 타고 있으면 ride_bike.gd가 켠다 (주인공 그림은 숨기고 오토바이·탄 모습이 대신)
const RIDE_SPEED_MULT := 2.7   # 오토바이 속도 = 걷기 × 이것
const RIDE_ACCEL := 7.0        # 오토바이 가속 (칸/초²)
const RIDE_BRAKE := 9.0

@onready var visual: Node3D = $Visual
@onready var flashlight: SpotLight3D = $Visual/Flashlight
@onready var night_aura: OmniLight3D = $NightAura

## 2D 스프라이트 주인공 (PixelLab 생성, 5등신 뚱뚱한 미국 아재). 96×96 칸, 8줄 × 45칸
## 줄 순서: 남, 남동, 동, 북동, 북, 북서, 서, 남서 (화면 기준 남 = 아래)
## 칸: 0 정지 그림 · 1~8 걷기 · 9~16 서 있기(숨쉬기) · 17~24 달리기(전력질주) · 25~40 담배 피우기 · 41~44 미끄러지며 멈춤
const HERO_SHEET := preload("res://sprites/hero/hero_sheet.png")
## 산탄총을 든 몸 (같은 캐릭터, PixelLab). 8줄 × 25칸: 0 정지 · 1~8 걷기 · 9~16 서 있기 · 17~24 달리기
## 총을 들면 몸 전체를 이 시트로 바꾸고, 몸은 마우스 조준 방향을 본다 (걸으면서 뒤로 물러나며 쏠 수 있음).
const ARMED_SHEET := preload("res://sprites/hero/hero_armed_sheet.png")
const ARMED_COLS := 49   # v50: 41~48 맞았을 때 움찔 (PixelLab)
const ARMED_HURT_COL := 41
## 입체 음영용 노멀맵 (tools: gen/normals/make_normals.py)
const HERO_NORMALS := preload("res://sprites/hero/hero_sheet_n.png")
const ARMED_NORMALS := preload("res://sprites/hero/hero_armed_sheet_n.png")
var armed := false
## 스프라이트 1픽셀 = 화면 몇 픽셀 (960×540 기준 1)
const SPRITE_PX := 1.0
const SHEET_COLS := 77   # v50: 69~76 맞았을 때 움찔 (PixelLab)
const HURT_COL := 69
const HURT_TIME := 0.45  # 움찔 8장을 이 시간에 재생 (서 있을 때. 움직이면 걷기에 붉은 번쩍임만)
const SHEET_ROWS := 8
const WALK_COL := 1         # v47: 걷기·달리기 칸은 16칸씩 (방향마다 실제 길이는 아래 표)
const IDLE_COL := 17
const RUN_COL := 25
const SMOKE_COL := 41
const SKID_COL := 57
const SEARCH_COL := 61     # 쪼그려 앉아 뒤지기 8장: 0~3 앉기, 4~7 뒤적임 (PixelLab)
const SEARCH_FPS := 9.0
var searching := false     # main이 조사 창이 열려 있는 동안 켠다
var _search_t := 0.0
var _stand_t := 0.0
const SKID_FRAMES := 4
const SKID_FPS := 10.0
const ANIM_FRAMES := 8
## 방향별(남, 남동, 동, 북동, 북, 북서, 서, 남서) 걷기·달리기 한 바퀴 장수.
## PixelLab 16장에서 매끄럽게 이어지는 구간만 골라 넣었다 (/tmp/a16/build.py). 맨손 달리기는 예전 8장.
const WALK_LEN := [9, 11, 13, 9, 8, 12, 10, 9]
const RUN_LEN := [8, 8, 8, 8, 8, 8, 8, 8]
const ARMED_WALK_LEN := [9, 11, 10, 10, 10, 10, 9, 10]
const ARMED_RUN_LEN := [9, 10, 11, 9, 12, 10, 10, 10]
const SMOKE_FRAMES := 16
const WALK_FPS := 10.0
const RUN_FPS := 16.0   # 전력질주 동작(앞으로 숙이고 크게 뜀)
const IDLE_FPS := 6.0
const SMOKE_FPS := 7.0
## 이만큼(초) 가만히 서 있으면 담배를 꺼내 피운다. 한 모금 뒤 잠깐 숨 쉬다 다시 피운다.
const SMOKE_AFTER := 10.0
const SMOKE_PAUSE := 3.0
const FEET_OFFSET := 32.0     # 96칸 중심에서 발바닥까지(px)
## v52 QA P2-15: 시트마다·방향마다 발바닥 높이가 달라서 멈추거나 방향을 틀면 3~8px 튀거나 땅에 박혔다.
## 각 동작(방향별)에서 발이 가장 낮게 닿는 줄을 시트에서 재서, 동·서 서 있기(81px)에 맞춘 차이(px, +면 위로 올림).
const FOOT_FIX := {
	"Uwalk": [1, 3, 0, 1, 0, 2, 0, 2], "Uidle": [-3, 0, 0, -1, -3, -1, 0, 0],
	"Urun": [-4, 3, -1, 2, -2, -1, -1, 0], "Uskid": [-2, 0, 0, -2, 1, -2, 0, 0],
	"Awalk": [4, 6, 8, 4, 4, 2, 8, 6], "Aidle": [-3, 0, 0, -1, -3, -1, 0, 0],
	"Arun": [4, 5, 9, 5, 1, 4, 8, 7],
}
## v53 QA: 걷기는 사이클 안에서 몸이 오르내려 대각선에서 두 발이 다 뜨는 프레임이 있었다 →
## 걷기·수색은 프레임마다 가장 낮은 픽셀을 바닥선(79~81px) 안으로 맞추는 표를 쓴다. 달리기는 원래 공중 구간이 있어 방향별 그대로.
const FOOT_FIX_FRAME := {
	"Uwalk": [[1, 0, 0, 0, 1, 0, 0, 0, 0], [-1, -2, 0, 0, 0, 2, 3, 2, 0, 0, -1], [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], [-1, -1, 0, 0, 1, 1, 1, 0, -2], [0, 0, -1, 0, 0, 0, -1, 0], [1, 0, -1, -2, -2, -2, 0, 0, 0, 0, 1, 2], [0, 0, 0, 0, 0, 0, 0, 0, 0, 0], [-3, -2, 0, 0, 2, 1, 0, 0, -2]],
	"Awalk": [[0, 2, 1, 3, 4, 3, 1, 2, 2], [1, 3, 4, 6, 5, 5, 4, 3, 2, 1, 0], [8, 7, 6, 5, 7, 7, 8, 8, 8, 6], [2, 1, 0, 0, 0, 0, 0, 2, 4, 4], [3, 4, 2, 1, 2, 4, 4, 3, 2, 2], [0, -2, -1, -2, 0, 0, 0, 1, 2, 1], [6, 7, 8, 8, 8, 8, 8, 6, 6], [4, 4, 6, 5, 4, 2, 1, 0, 0, 3]],
	"Usearch": [[-1, -1, -2, 0, 0, 0, 0, 0], [0, 0, -1, -3, 0, 3, 3, 3], [0, 0, 0, 0, 1, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0, 0], [-1, -1, -1, -1, -1, -1, -1, -1], [0, 0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 3, 1, 0]],
}
var _foot_fix := 0.0
var _NO_FOOT_FIX := "--nofootfix" in OS.get_cmdline_user_args()   # 전후 비교용
var _still_t := 0.0
## 모래바람 먼지 (0 깨끗 ~ 1 흠뻑). 바람 속에선 쌓이고, 나오면 천천히 털린다. 실내는 더 빨리.
var dirt := 0.0
var step_count := 0
## 총 든 채 움직이기: 조준 반대쪽으로 걸으면 뒷걸음질(걷기 동작 거꾸로, 느리게), 질주하면 총을 내리고 가는 쪽을 본다.
const BACKPEDAL_SPEED := 0.65
const BACKPEDAL_FPS := 0.75
const AIM_HOLD := 0.6
var backpedaling := false
const WALK_CYCLE := 2.6      # 걷기 한 바퀴 거리 → 걷는 속도 3.5에서 약 10.8fps
const RUN_CYCLE := 3.2       # 질주 한 바퀴 거리 → 6.1에서 약 15fps
const TURN_STEP := 0.075     # 방향 한 칸(45°) 도는 시간 (v50: 더 천천히, 부드럽게)
const TURN_STEP_RUN := 0.055 # 달릴 때는 조금 빠르게
const TURN_STEP_ARMED := 0.02 # 총 들 때: 몸 방향과 탄 방향이 어긋나 보이지 않게 빠르게
var _row := -1
var _turn_t := 0.0
## 맞으면 움찔: 붉게 번쩍 + 좌우로 1~2px 흔들림
const FLINCH_TIME := 0.28
var _flinch := 0.0
var _hurt_t := 0.0
var _tint := Color.WHITE
var _aim_hold := 0.0
var indoor := false          # main._update_lighting이 매 프레임 알려 줌
const DIRT_GAIN := 1.0 / 25.0      # 최대 모래바람에서 25초면 흠뻑
const DIRT_CLEAN := 1.0 / 45.0     # 바깥 맑은 날 45초면 깨끗
const DIRT_CLEAN_INDOOR := 1.0 / 18.0
const HERO_SHADER := preload("res://shaders/hero_sprite.gdshader")
var _sprite_mat: ShaderMaterial
## 손+산탄총 스프라이트: 몸과 따로 마우스 조준 방향으로 돈다 (22.5° 단위 16장, sprites/gun/shotgun_hands.png)
const GUN_SHEET := preload("res://sprites/gun/shotgun_hands.png")
const GUN_FRAMES := 16
var gun_sprite: Sprite3D
var _gun_mat: ShaderMaterial
var _gun_angle := 0.0          # 화면 기준 조준 각도 (라디안, 0 = 오른쪽, 아래가 +)
var _recoil := 0.0
var _ys := 1.22
var sprite: Sprite3D
## 스프라이트 모양 그림자 (해·달). 예전 박스 몸 그림자(네모)를 대신한다.
const SHADOW_SHADER := preload("res://shaders/hero_shadow.gdshader")
const HERO_SHADOW_LAYER := 1 << 3   # 주인공 손전등은 이 판을 그림자로 그리지 않는다
var shadow_sprite: Sprite3D
var _shadow_mat: ShaderMaterial
var _walk_t := 0.0
var _anim_mode := ""
## 달릴 때 발밑에서 튀는 모래: 작은 알갱이(중력으로 떨어짐) + 퍼지는 먼지
var _kick: CPUParticles3D
var _puff: CPUParticles3D
const SAND_COL := Color(0.58, 0.44, 0.30)       # 알갱이는 바닥 모래보다 어둡게 (그늘진 쪽이 보이게)
const PUFF_COL := Color(0.92, 0.84, 0.70)
const FLOOR_DUST_COL := Color(0.55, 0.52, 0.48)


## 장비 겉모습 (임시 박스). 2D 스프라이트로 바꿀 때는 몸 스프라이트 위에 모자/의상/무기 레이어를 겹치면 된다.
var _hat: MeshInstance3D
var _gun: MeshInstance3D
var _body_mat: StandardMaterial3D
var _equip_sig := ""
const OUTFIT_COLORS := {"": Color(0.25, 0.38, 0.55), "두꺼운 외투": Color(0.36, 0.3, 0.24), "낡은 재킷": Color(0.45, 0.33, 0.22), "여름 셔츠": Color(0.85, 0.5, 0.45)}
const HAT_COLORS := {"카우보이 모자": Color(0.55, 0.38, 0.22), "야구모자": Color(0.2, 0.3, 0.55)}


func _ready() -> void:
	add_to_group("player")
	_hat = _box(Vector3(0.75, 0.14, 0.7), Vector3(0, 1.36, 0))   # 지금은 그림자용. 스프라이트 장비 레이어는 다음 단계
	var crown := _box(Vector3(0.45, 0.22, 0.42), Vector3(0, 0.15, 0))
	crown.reparent(_hat, false)
	_gun = _box(Vector3(0.08, 0.1, 0.9), Vector3(0.36, 0.5, 0.2))
	(_gun.mesh as BoxMesh).material.albedo_color = Color(0.2, 0.17, 0.14)
	var body := $Visual/Body as MeshInstance3D
	_body_mat = (body.mesh.surface_get_material(0) as StandardMaterial3D).duplicate()
	body.material_override = _body_mat
	flashlight.basis = Basis.looking_at(Vector3(0, -0.14, 1).normalized(), Vector3.UP)
	_make_sprite()
	_make_run_dust()


## 빌보드 스프라이트. 기존 박스 몸은 그림자만 드리우도록 남겨 둔다 (스프라이트는 그림자가 어색해서).
func _make_sprite() -> void:
	sprite = Sprite3D.new()
	sprite.texture = HERO_SHEET
	sprite.hframes = SHEET_COLS
	sprite.vframes = SHEET_ROWS
	sprite.pixel_size = 0.0554 * SPRITE_PX / 2.0   # main._ready에서 texel × SPRITE_PX로 다시 맞춘다
	sprite.offset = Vector2(0, FEET_OFFSET)   # 발바닥이 바닥에 닿게
	sprite.position = Vector3(0, 0.02, 0)
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.shaded = false               # 밝기는 main.gd가 시간·실내에 맞춰 modulate로 준다
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sprite_mat = ShaderMaterial.new()
	_sprite_mat.shader = HERO_SHADER
	_sprite_mat.set_shader_parameter("sheet", HERO_SHEET)
	_sprite_mat.set_shader_parameter("sheet_px", Vector2(HERO_SHEET.get_width(), HERO_SHEET.get_height()))
	_sprite_mat.set_shader_parameter("rows", float(SHEET_ROWS))
	_sprite_mat.set_shader_parameter("normals", HERO_NORMALS)
	_sprite_mat.set_shader_parameter("has_normals", true)
	sprite.material_override = _sprite_mat   # 먼지 얼룩 셰이더 (밝기는 set_tint)
	add_child(sprite)
	gun_sprite = Sprite3D.new()
	gun_sprite.texture = GUN_SHEET
	gun_sprite.hframes = GUN_FRAMES
	gun_sprite.pixel_size = sprite.pixel_size
	gun_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gun_mat = ShaderMaterial.new()
	_gun_mat.shader = HERO_SHADER
	_gun_mat.set_shader_parameter("sheet", GUN_SHEET)
	_gun_mat.set_shader_parameter("sheet_px", Vector2(GUN_SHEET.get_width(), GUN_SHEET.get_height()))
	_gun_mat.set_shader_parameter("rows", 1.0)
	gun_sprite.material_override = _gun_mat
	gun_sprite.visible = false
	add_child(gun_sprite)
	# 박스 몸은 이제 그림자도 안 그린다: 그림자는 스프라이트 실루엣 판이 맡는다
	for n in find_children("*", "MeshInstance3D", true, false):
		if n.get_parent() == visual or n == _hat or n == _gun or n.get_parent() == _hat:
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.layers = 0   # 화면에도 안 그림
	shadow_sprite = Sprite3D.new()
	shadow_sprite.texture = HERO_SHEET
	shadow_sprite.hframes = SHEET_COLS
	shadow_sprite.vframes = SHEET_ROWS
	shadow_sprite.pixel_size = sprite.pixel_size
	shadow_sprite.offset = Vector2(0, FEET_OFFSET)
	shadow_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	shadow_sprite.double_sided = true
	shadow_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	shadow_sprite.layers = HERO_SHADOW_LAYER
	_shadow_mat = ShaderMaterial.new()
	_shadow_mat.shader = SHADOW_SHADER
	_shadow_mat.set_shader_parameter("sheet", HERO_SHEET)
	shadow_sprite.material_override = _shadow_mat
	add_child(shadow_sprite)
	add_child(ContactShadow.make(30.0, 22.0, 0.5, 0.74))   # 발밑 접지 그림자
	# 손전등은 오토바이의 그림자 전용 박스(레이어 2)와 주인공 그림자 판(레이어 4)을 그림자로 그리지 않는다
	flashlight.shadow_caster_mask = 0xFFFFFFFF & ~((1 << 1) | HERO_SHADOW_LAYER)


func _particle_mat(soft := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	if soft:   # 먼지 구름은 가장자리가 흐린 둥근 점
		var gt := GradientTexture2D.new()
		gt.width = 32
		gt.height = 32
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		var gg := Gradient.new()
		gg.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		gg.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
		gt.gradient = gg
		m.albedo_texture = gt
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	return m


func _make_run_dust() -> void:
	# 모래 알갱이: 뒤쪽 위로 튀었다가 떨어진다
	_kick = CPUParticles3D.new()
	_kick.amount = 64
	_kick.lifetime = 0.45
	_kick.local_coords = false
	_kick.emitting = false
	var q := QuadMesh.new()
	q.size = Vector2(0.09, 0.09)
	q.material = _particle_mat()
	_kick.mesh = q
	_kick.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_kick.emission_sphere_radius = 0.2
	_kick.spread = 45.0
	_kick.randomness = 0.6
	_kick.initial_velocity_min = 1.4
	_kick.initial_velocity_max = 2.6
	_kick.gravity = Vector3(0, -9.0, 0)
	_kick.scale_amount_min = 0.6
	_kick.scale_amount_max = 1.4
	var kg := Gradient.new()
	kg.set_color(0, Color(1, 1, 1, 1))
	kg.set_color(1, Color(1, 1, 1, 0))
	_kick.color_ramp = kg
	_kick.color_initial_ramp = _shade_ramp()
	_kick.position = Vector3(0, 0.08, 0)
	_kick.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_kick)
	# 먼지 구름: 크게 퍼지며 옅어진다
	_puff = CPUParticles3D.new()
	_puff.amount = 26
	_puff.lifetime = 0.8
	_puff.local_coords = false
	_puff.emitting = false
	var pq := SphereMesh.new()       # 낮은 해상도에선 둥근 먼지 덩어리로 보인다
	pq.radius = 0.2
	pq.height = 0.3
	pq.radial_segments = 8
	pq.rings = 4
	var pm := _particle_mat()
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	pq.material = pm
	_puff.mesh = pq
	_puff.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_puff.emission_sphere_radius = 0.15
	_puff.spread = 60.0
	_puff.initial_velocity_min = 0.9
	_puff.initial_velocity_max = 1.6
	_puff.gravity = Vector3(0, 0.4, 0)
	_puff.damping_min = 1.0
	_puff.damping_max = 2.0
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.5))
	sc.add_point(Vector2(1, 1.6))
	_puff.scale_amount_curve = sc
	var pg := Gradient.new()
	pg.set_color(0, Color(1, 1, 1, 0.7))
	pg.set_color(1, Color(1, 1, 1, 0))
	_puff.color_ramp = pg
	_puff.position = Vector3(0, 0.12, 0)
	_puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_puff)


## 알갱이마다 조금씩 다른 모래색
func _shade_ramp() -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(0.82, 0.82, 0.82))
	g.set_color(1, Color(1.0, 1.0, 1.0))
	return g


func _update_run_dust() -> void:
	var v := Vector3(velocity.x, 0, velocity.z)
	var on := (running or (riding and v.length() > 3.0)) and v.length() > 0.5 and not frozen   # v79: 오토바이로 빨리 달리면 뒷바퀴 흙먼지
	var indoor := GameState.current_level != "field"
	_kick.emitting = on and not indoor          # 실내 바닥엔 모래 알갱이가 없다
	_puff.emitting = on
	if not on:
		return
	# 달리는 반대쪽(뒤)으로, 살짝 위로 튄다
	var back := -v.normalized()
	_kick.position = back * 0.25 + Vector3(0, 0.08, 0)     # 발 뒤꿈치 쪽에서
	_puff.position = back * 0.45 + Vector3(0, 0.15, 0)
	if riding:
		_kick.position = back * 1.0 + Vector3(0, 0.08, 0)   # 뒷바퀴 쪽
		_puff.position = back * 1.3 + Vector3(0, 0.15, 0)
	_kick.direction = (back + Vector3(0, 1.3, 0)).normalized()
	_puff.direction = (back + Vector3(0, 0.6, 0)).normalized()
	var base := FLOOR_DUST_COL if indoor else SAND_COL
	# 밤이나 실내에선 주인공처럼 어둡게 (스프라이트 밝기를 따른다)
	var lit := sprite.modulate if sprite else Color.WHITE
	var c := Color(base.r * lit.r, base.g * lit.g, base.b * lit.b)
	_kick.color = c
	var pc := FLOOR_DUST_COL.lightened(0.2) if indoor else PUFF_COL
	_puff.color = Color(pc.r * lit.r, pc.g * lit.g, pc.b * lit.b)
	_puff.amount = 26 if not indoor else 10


func _update_sprite(delta: float) -> void:
	var ang := atan2(facing.x, facing.z)          # 0 = 남(화면 아래), +90° = 동(오른쪽)
	var want_row := posmod(int(round(ang / (PI / 4.0))), 8)   # 0 남, 1 남동, 2 동, 3 북동, 4 북, 5 북서, 6 서, 7 남서
	# v52 QA P1-5: 총 들고 옆으로 걸으면 정면 걷기 그대로 미끄러져 보였다 → 이동 쪽으로 몸을 45° 튼다
	var mv := Vector3(velocity.x, 0, velocity.z)
	if armed and not running and not backpedaling and mv.length() > 0.5 and _aim_hold <= 0.0:   # v53: 쏘는 순간엔 조준 방향으로 (총 그림·탄 방향 일치)
		var side := facing.cross(mv.normalized()).y
		if absf(facing.dot(mv.normalized())) < 0.6:
			want_row = posmod(want_row + (1 if side > 0.0 else -1), 8)
	# 방향 전환은 한 번에 튀지 않고 가까운 쪽으로 한 칸씩 돈다 (뒤돌 때 옆모습을 거쳐 간다)
	_turn_t -= delta
	if _row < 0 or skidding:
		_row = want_row
	elif want_row != _row and _turn_t <= 0.0:
		_row = turn_toward(_row, want_row)
		_turn_t = TURN_STEP_ARMED if armed else (TURN_STEP_RUN if running else TURN_STEP)   # 총을 들면 몸이 조준을 바로 따라간다
	var row := _row
	if riding:   # v79: 탄 모습은 ride_bike.gd가 그린다 (걸음 동작·발소리 없음)
		return
	var moving := Vector2(velocity.x, velocity.z).length() > 0.1
	_still_t = 0.0 if moving or _threatened() else _still_t + delta
	var mode := "idle"
	if searching:
		_search_t += delta * SEARCH_FPS
		_stand_t = 4.0 / SEARCH_FPS
	else:
		_stand_t = maxf(0.0, _stand_t - delta) if _search_t > 0.0 else 0.0
		if _stand_t <= 0.0:
			_search_t = 0.0
	if searching or _stand_t > 0.0:
		var idx: int
		if searching:
			idx = int(_search_t) if _search_t < 4.0 else [4, 5, 6, 7, 6, 5][int(_search_t - 4.0) % 6]
		else:
			idx = clampi(int(_stand_t * SEARCH_FPS), 0, 3)   # 일어서기: 앉기를 거꾸로
		_anim_mode = "search"
		if armed:   # 총 든 시트에서 맨손 시트로 바뀌는 첫 프레임 (_update_gun이 곧 바꾼다)
			return
		sprite.frame = row * SHEET_COLS + SEARCH_COL + idx
		_foot_fix = 0.0 if _NO_FOOT_FIX else float(FOOT_FIX_FRAME["Usearch"][row][clampi(idx, 0, 7)])
		shadow_sprite.pixel_size = sprite.pixel_size
		shadow_sprite.frame = sprite.frame
		return
	_hurt_t = maxf(0.0, _hurt_t - delta)
	if _hurt_t > 0.0 and not moving and not skidding:
		# 맞아서 몸이 뒤로 젖혀졌다가 돌아온다
		var hi := clampi(int((1.0 - _hurt_t / HURT_TIME) * 8.0), 0, 7)
		_anim_mode = "hurt"
		sprite.frame = row * (ARMED_COLS if armed else SHEET_COLS) + (ARMED_HURT_COL if armed else HURT_COL) + hi
		_foot_fix = float(FOOT_FIX[("A" if armed else "U") + "idle"][row])
		shadow_sprite.pixel_size = sprite.pixel_size
		shadow_sprite.frame = sprite.frame
		return
	if skidding:
		mode = "skid"
	elif moving:
		mode = "run" if running else "walk"
	elif _still_t >= SMOKE_AFTER and not armed and GameState.equipped.weapon == "":   # 총을 들고 있으면 안 피운다
		# 담배 한 모금(SMOKE_FRAMES) → SMOKE_PAUSE초 숨쉬기 → 반복
		var smoke_len := SMOKE_FRAMES / SMOKE_FPS
		var t := fmod(_still_t - SMOKE_AFTER, smoke_len + SMOKE_PAUSE)
		mode = "smoke" if t < smoke_len else "idle"
	if mode != _anim_mode:
		_anim_mode = mode
		_walk_t = 0.0
	var start := IDLE_COL
	var fps := IDLE_FPS
	var frames := ANIM_FRAMES
	match mode:
		"walk":
			start = WALK_COL
			frames = (ARMED_WALK_LEN if armed else WALK_LEN)[row]
			fps = _stride_fps(WALK_CYCLE, WALK_FPS, frames)
		"run":
			start = RUN_COL
			frames = (ARMED_RUN_LEN if armed else RUN_LEN)[row]
			fps = _stride_fps(RUN_CYCLE, RUN_FPS, frames)
		"smoke":
			start = SMOKE_COL
			fps = SMOKE_FPS
			frames = SMOKE_FRAMES
		"skid":
			start = SKID_COL
			fps = SKID_FPS
			frames = SKID_FRAMES
	var before := int(_walk_t)
	_walk_t += delta * fps
	if mode in ["walk", "run"] and int(_walk_t) != before:
		var ph := int(_walk_t) % frames
		if ph == 0 or ph == frames / 2:
			step_count += 1   # 발이 땅에 닿는 장면(한 바퀴에 두 번)마다: 발소리용 (footprints.gd)
	var looping := mode not in ["smoke", "skid"]
	if armed and mode == "skid":
		# v52 QA P1-12: 총 든 시트엔 미끄러짐 그림이 없어 달리기 한 장으로 굳어 있었다 →
		# 걷기 동작을 느려지며 이어 가서 발을 끌며 멈추는 것처럼 보이게
		start = WALK_COL
		frames = ARMED_WALK_LEN[row]
		_walk_t -= delta * fps
		_walk_t += delta * WALK_FPS * 0.8
		looping = true
	var col := start + int(_walk_t) % frames if looping else start + mini(int(_walk_t), frames - 1)
	if mode == "walk" and backpedaling:
		col = start + (frames - 1 - int(_walk_t) % frames)   # 뒷걸음질: 걷기 동작을 거꾸로
	sprite.frame = row * (ARMED_COLS if armed else SHEET_COLS) + col
	shadow_sprite.pixel_size = sprite.pixel_size
	shadow_sprite.frame = sprite.frame
	var fk := ("A" if armed else "U") + ("idle" if mode == "smoke" else ("walk" if armed and mode == "skid" else mode))
	_foot_fix = float(FOOT_FIX[fk][row]) if FOOT_FIX.has(fk) and not _NO_FOOT_FIX else 0.0
	if start == WALK_COL and mode in ["walk", "skid"] and not _NO_FOOT_FIX:
		var tbl: Array = FOOT_FIX_FRAME["Awalk" if armed else "Uwalk"][row]
		_foot_fix = float(tbl[clampi(col - start, 0, tbl.size() - 1)])
		if armed:
			# v54 QA: 총 든 걷기는 프레임마다 다 맞추면 머리가 5~7px 출렁였다 → 방향 평균에서 절반만 따라간다
			var avg := 0.0
			for v in tbl: avg += float(v)
			avg /= float(tbl.size())
			_foot_fix = roundf(avg + 0.5 * (_foot_fix - avg))


## 걷기·달리기 동작 빠르기를 실제 이동 속도에 맞춘다 (발이 땅에서 미끄러지지 않게).
## cycle = 동작 한 바퀴(두 걸음)에 가는 거리(화면 칸). 출발·멈춤·뒷걸음질 때 자연히 느려진다.
func _stride_fps(cycle: float, base: float, frames: int) -> float:
	var v := Vector2(velocity.x, velocity.z / DEPTH).length()
	var k := float(frames) / ANIM_FRAMES
	return clampf(v / cycle * frames, base * k * 0.4, base * k * 1.4)


func _update_dirt(delta: float) -> void:
	var storm := 0.0 if indoor else GameState.storm
	if storm > 0.15:
		dirt = minf(1.0, dirt + DIRT_GAIN * storm * delta)
	else:
		dirt = maxf(0.0, dirt - (DIRT_CLEAN_INDOOR if indoor else DIRT_CLEAN) * delta)
	_sprite_mat.set_shader_parameter("dirt", dirt)


## 카메라 기울기(도)에 맞춰 세운 스프라이트 키를 보정 (main._update_camera)
func set_camera_pitch(deg: float) -> void:
	var ys := 1.0 / cos(deg_to_rad(deg))
	_ys = ys
	_sprite_mat.set_shader_parameter("y_scale", ys)
	_gun_mat.set_shader_parameter("y_scale", ys)


## 낮은 둔덕 위에 서 있으면 스프라이트를 더 앞으로 당겨 발이 묻히지 않게 (main이 매 프레임 알려 줌)
func set_on_low_prop(on: bool) -> void:
	_sprite_mat.set_shader_parameter("depth_bias", 1.1 if on else 0.35)


## 화면 기준 조준 각도 (main이 마우스 위치로 계산). 총 스프라이트 방향·앞뒤 순서를 정한다.
func set_gun_angle(a: float) -> void:
	_gun_angle = a


## 쏠 때 반동: 총이 조준 반대쪽으로 튀었다 돌아온다
func kick() -> void:
	_recoil = 1.0
	_aim_hold = AIM_HOLD   # 쏘면 잠깐 조준 방향을 본다 (질주 중이어도 멈칫)


func _set_armed(on: bool) -> void:
	armed = on
	var tex: Texture2D = ARMED_SHEET if on else HERO_SHEET
	var cols := ARMED_COLS if on else SHEET_COLS
	for spr in [sprite, shadow_sprite]:
		spr.frame = 0
		spr.texture = tex
		spr.hframes = cols
	_sprite_mat.set_shader_parameter("sheet", tex)
	_sprite_mat.set_shader_parameter("normals", ARMED_NORMALS if on else HERO_NORMALS)
	_sprite_mat.set_shader_parameter("sheet_px", Vector2(tex.get_width(), tex.get_height()))
	_shadow_mat.set_shader_parameter("sheet", tex)
	_anim_mode = ""


func _update_gun(delta: float) -> void:
	var want: bool = GameState.equipped.weapon == "산탄총" and not searching and _stand_t <= 0.0 and not riding   # 뒤질 땐 총을 메고 맨손
	if want != armed:
		_set_armed(want)
	# 예전의 따로 도는 총 레이어는 안 쓴다: 총 든 몸 그림이 총까지 그린다
	gun_sprite.visible = false
	_recoil = move_toward(_recoil, 0.0, delta * 9.0)
	# 반동: 몸 전체가 조준 반대쪽으로 2px 밀렸다 돌아온다
	var ad := aim_dir()
	var shake := 0.0
	if _flinch > 0.0:
		_flinch = maxf(0.0, _flinch - delta)
		shake = (2.0 if int(_flinch * 40.0) % 2 == 0 else -2.0) * (_flinch / FLINCH_TIME)
		_apply_tint()
		if _flinch <= 0.0:
			_apply_tint()
	sprite.offset = Vector2(roundf(-ad.x * 2.0 * _recoil + shake), FEET_OFFSET + _foot_fix + roundf(-ad.z * _recoil))
	shadow_sprite.offset = Vector2(0, FEET_OFFSET + _foot_fix)


## 스프라이트 밝기 (main._update_lighting)
func set_tint(c: Color) -> void:
	_tint = c
	_apply_tint()


func _apply_tint() -> void:
	var c := _tint
	if _flinch > 0.0:
		var k := _flinch / FLINCH_TIME
		c = c.lerp(Color(1.6, 0.55, 0.5), 0.7 * k if int(_flinch * 30.0) % 2 == 0 else 0.25 * k)
	_sprite_mat.set_shader_parameter("tint", c)
	_gun_mat.set_shader_parameter("tint", c)


## 8방향 줄 하나를 목표 쪽으로 한 칸. 정반대(180°)로 돌 때는 늘 화면 쪽(남쪽, 얼굴이 보이는 쪽)을 거쳐 간다.
static func turn_toward(row: int, want: int) -> int:
	var diff := posmod(want - row, 8)
	if diff == 4:
		var a := posmod(row + 1, 8)
		var b := posmod(row - 1, 8)
		var da := mini(a, 8 - a)
		var db := mini(b, 8 - b)
		return a if da <= db else b
	return posmod(row + (1 if diff < 4 else -1), 8)


func flinch() -> void:
	_flinch = FLINCH_TIME
	_hurt_t = HURT_TIME
	_still_t = 0.0   # 물리는 중에 담배를 꺼내지 않게


## 근처에서 코요테가 쫓아오거나 물고 있으면 한가하게 담배를 피우지 않는다
func _threatened() -> bool:
	for c in get_tree().get_nodes_in_group("coyote"):
		if c.has_method("is_hunting") and c.is_hunting() and c.global_position.distance_to(global_position) < 14.0:
			return true
	return false


## 마우스 조준 방향 (바닥 평면). 총은 몸 방향이 아니라 이쪽으로 쏜다.
func aim_dir() -> Vector3:
	var d := aim_point - global_position
	d.y = 0.0
	return d.normalized() if d.length() > 0.15 else facing


## 담배 피우는 중인지 (스크린샷 투어용)
func is_smoking() -> bool:
	return _anim_mode == "smoke"


func _box(sz: Vector3, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	var m := StandardMaterial3D.new()
	m.roughness = 1.0
	bm.material = m
	mi.mesh = bm
	mi.position = pos
	visual.add_child(mi)
	return mi


func _process(_delta: float) -> void:
	var eq: Dictionary = GameState.equipped
	var sig := "%s|%s|%s" % [eq.weapon, eq.hat, eq.outfit]
	if sig == _equip_sig:
		return
	_equip_sig = sig
	_hat.visible = eq.hat != ""
	if _hat.visible:
		var c: Color = HAT_COLORS.get(eq.hat, Color(0.5, 0.4, 0.3))
		(_hat.mesh as BoxMesh).material.albedo_color = c
		var crown := _hat.get_child(0) as MeshInstance3D
		(crown.mesh as BoxMesh).material.albedo_color = c.darkened(0.15)
	_gun.visible = eq.weapon != ""
	_body_mat.albedo_color = OUTFIT_COLORS.get(eq.outfit, OUTFIT_COLORS[""])


func _physics_process(_delta: float) -> void:
	var input := Vector2.ZERO
	if not frozen:
		input = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var spd := speed * lerpf(1.0, 0.6, GameState.storm)  # 모래바람이면 느려짐
	if riding:
		spd *= RIDE_SPEED_MULT
	_aim_hold = maxf(0.0, _aim_hold - _delta)
	_update_stamina(_delta, input)
	backpedaling = false
	if armed and not running and input.length() > 0.1:
		backpedaling = Vector3(input.x, 0.0, input.y).normalized().dot(aim_dir()) < -0.25
	if backpedaling:
		spd *= BACKPEDAL_SPEED
	GameState.sprinting = running and input.length() > 0.1
	if running:
		spd *= sprint_multiplier
	# 가속·감속: 화면 기준 속도를 목표 쪽으로 서서히. 빨리 달리다 멈추거나 급히 꺾으면 미끄러진다.
	var target := input * spd
	var cur := Vector2(velocity.x, velocity.z / DEPTH)
	var fast := clampf((cur.length() - speed) / (speed * (sprint_multiplier - 1.0)), 0.0, 1.0)   # 0 걷기 ~ 1 전력질주
	var sharp := cur.length() > 0.5 and target.length() > 0.1 and target.normalized().dot(cur.normalized()) < 0.2
	var acc := ACCEL
	if target.length() < 0.1:
		acc = lerpf(STOP_WALK, STOP_RUN, fast)
	elif sharp:
		acc = lerpf(STOP_WALK, TURN_RUN, fast)
	cur = cur.move_toward(target, acc * _delta)
	# 미끄러짐: 빨리 달리다 멈추거나 꺾을 때 시작해서, 거의 설 때까지 이어진다
	var braking := target.length() < 0.1 or sharp
	if riding:
		acc = RIDE_ACCEL if target.length() > 0.1 else RIDE_BRAKE
		cur = Vector2(velocity.x, velocity.z / DEPTH).move_toward(target, acc * _delta)
		braking = false
	if fast > 0.25 and braking and not riding:
		skidding = true
	elif not (skidding and braking and cur.length() > 1.2):
		skidding = false
	velocity = Vector3(cur.x, 0.0, cur.y * DEPTH)
	move_and_slide()
	if Hills.active and not frozen:   # v71: 언덕을 밟으면 높이를 따라 오르내린다
		global_position.y = Hills.height_at(global_position.x, global_position.z)

	# 몸은 키보드 이동 방향을 본다 (멈추면 마지막 방향 유지). 마우스는 조준점일 뿐.
	# 미끄러지는 동안은 미끄러지는 쪽을 본다.
	if armed and (not running or _aim_hold > 0.0):
		facing = aim_dir()   # 총을 들면 몸은 조준 방향 (질주할 땐 아래에서 가는 쪽을 본다 = 문워크 방지)
	elif skidding:
		facing = Vector3(cur.x, 0.0, cur.y).normalized()
	elif input.length() > 0.1:
		facing = Vector3(input.x, 0.0, input.y).normalized()
	visual.rotation.y = atan2(facing.x, facing.z)
	flashlight.visible = GameState.flashlight_on
	_update_sprite(_delta)
	_update_dirt(_delta)
	_update_gun(_delta)
	_update_run_dust()



## Shift 달리기 + 스태미나. 바닥나면 30까지 회복될 때까지 달릴 수 없다.
## 더위(한낮 햇볕)에서는 더 빨리 지친다.
func _update_stamina(delta: float, input: Vector2) -> void:
	var gs := GameState
	running = not riding and Input.is_action_pressed("sprint") and input.length() > 0.1 and not gs.exhausted and not frozen and not gs.carrying_battery() and not (armed and _aim_hold > 0.0)
	if running:
		var ang := PI * (gs.hour - 6.0) / 12.0
		var heat := clampf(sin(ang), 0.0, 1.0) * (0.0 if gs.current_level != "field" else 1.0)
		gs.stamina = maxf(0.0, gs.stamina - stamina_drain * (1.0 + 0.4 * heat + 0.5 * gs.storm) * delta)
		_rest_t = regen_delay
		if gs.stamina <= 0.0:
			gs.exhausted = true
	else:
		_rest_t -= delta
		if _rest_t <= 0.0:
			# 목마르거나 많이 다쳤으면 숨이 늦게 돌아온다
			var slow := 0.5 if (gs.water < 25.0 or gs.health < 30.0) else 1.0
			gs.stamina = minf(100.0, gs.stamina + stamina_regen * slow * delta)
		if gs.exhausted and gs.stamina >= 30.0:
			gs.exhausted = false
