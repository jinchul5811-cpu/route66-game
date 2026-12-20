extends Control
## 게임 진행: 저해상도 렌더 + 정수 배율, 텍셀 스냅 카메라, 시간/날씨 조명, 상호작용, 씬 전환.

## v51: 카메라를 약 17% 멀리. 텍셀 크기(0.0277 m)는 그대로 두고 화면에 담는 텍셀 수를 늘렸다.
## 1080p에서 1.71배라 정수배가 아니다 → sharp_upscale.gdshader로 텍셀 경계만 1px 부드럽게 (픽셀 폭이 들쭉날쭉하지 않게)
const LOW_RES := Vector2i(1120, 630)
const BASE_ROWS := 540.0   # 예전 화면 줄 수 (camera.size 15 기준)
const MARGIN := 1                 # 서브픽셀 스크롤용 여백(저해상도 px)
const ORTHO_DIST := 40.0
const FIELD_SCENE := "res://scenes/levels/field.tscn"
const HOLD_NEEDED := 0.6          # 수색 홀드 시간(초)
const SAND := Color(0.78, 0.58, 0.38)
## 밤 환경광: 거의 검정. 밤에는 주인공 주변 빛(NightAura)과 손전등, 불빛만 보인다.
const NIGHT_AMB := Color(0.012, 0.015, 0.03)

@onready var game: SubViewport = $Game
@onready var view_clip: Control = $ViewClip
@onready var view: TextureRect = $ViewClip/View
@onready var camera: Camera3D = $Game/Camera
@onready var sun: DirectionalLight3D = $Game/Sun
@onready var moon: DirectionalLight3D = $Game/Moon
@onready var world_env: WorldEnvironment = $Game/WorldEnvironment
@onready var level_holder: Node3D = $Game/Level
@onready var player: CharacterBody3D = $Game/Player
@onready var dust: CPUParticles3D = $Game/Dust
@onready var storm_overlay: ColorRect = $Game/StormLayer/StormOverlay
@onready var hud = $UI
@onready var motes: CPUParticles3D = $Game/Motes

var level: Level
var pixel_scale := 3.0
var texel := 15.0 / 542.0   # 카메라 size 15 / 542줄
var target: BoxProp
var hold_time := 0.0
var hold_armed := false
var busy := false
## 카메라 각도(아래로 몇 도). 작을수록 눕혀져서 멀리 보인다. 모델은 45° 기준(√2 보정)으로 만들어져 있다.
@export var camera_pitch := 28.0
## 원근 카메라: 세로선이 위로 갈수록 살짝 모여 공간감이 생긴다. 끄면 직교 카메라.
@export var perspective := true
## 원근 카메라 화각. 좁을수록 직교에 가깝고, 넓을수록 원근이 강하다.
@export_range(10.0, 60.0) var fov := 28.0
var cam_dist := ORTHO_DIST
## 주인공을 화면 중앙보다 얼마나 아래에 둘지(유닛, 화면 높이 약 17). 앞쪽(위)이 더 넓게 보인다.
@export var frame_offset := 2.0   # v51: 2.5 → 1.0. v54: 1.0 → 2.0 (사용자 요청: 주인공을 화면 중앙보다 살짝 아래로, 약 60px@1080p)
## 원근 깊이 안개: 카메라에서 주인공까지 거리 + fog_start 부터 짙어지기 시작해 + fog_end 에서 최대.
## 화면 아래(가까움)는 맑고 위(멂)로 갈수록 흐려진다.
@export var depth_fog_enabled := true
@export var fog_start := 2.0
@export var fog_end := 22.0
@export_range(0.0, 1.0) var fog_strength := 0.55
@export var fog_curve := 1.6
## 배경 흐림(피사계 심도): 주인공보다 먼 곳(화면 위쪽)만 흐려진다. 가까운 쪽은 선명.
@export var blur_enabled := false
@export_range(0.0, 1.0) var blur_amount := 0.04
## 주인공 뒤로 이만큼(유닛)까지는 선명하게 둔다.
@export var blur_focus_range := 4.0
## 실내 창문 빛줄기(볼류메트릭 포그). 무거우면 끈다.
@export var volumetric_rays := true
var sprite_shading := true       # 스프라이트 입체 음영 (비교용으로 끌 수 있음)
var aim_override = null           # 스크린샷 투어용
var _ambient_grad := Gradient.new()
var _sky_grad := Gradient.new()
var _search_key := ""
var footprints: Node3D       # 모래 위 발자국 (scripts/footprints.gd)
## v52 구름 그림자 (shaders/cloud_shadow.gdshader). 카메라 앞 화면 전체 사각형이 깊이로 월드 위치를 되살려 그늘을 곱한다.
const CLOUD_TILE_M := 96.0        # 구름 노이즈 한 장이 덮는 땅 크기(m)
## (v54부터 안 씀: 구름 그늘은 진짜 그림자라 진하기가 물체 그림자와 같다)
var cloud_darkness := 0.85
var cloud_quad: MeshInstance3D
var cloud_caster: MeshInstance3D
const CLOUD_H := 24.0             # 구름 그림자판 높이(m)
const CLOUD_PLANE_SIZE := 150.0
## 낭떠러지 깊이 음영 (땅보다 낮은 곳일수록 어둡게, cloud_shadow.gdshader)
@export_range(0.0, 1.0) var abyss_strength := 0.9
var _cloud_img: Image
var bike_sprite: Sprite3D    # 퍼진 오토바이 스프라이트 (박스 오토바이는 그림자만 남김)
const BIKE_TEX := preload("res://sprites/bike/bike.png")
const BIKE_SHADOW_TEX := preload("res://sprites/bike/bike_shadow.png")   # 구멍을 메운 옆모습 실루엣
## 스프라이트 1픽셀이 화면 몇 픽셀인지. 예전(482×272용) 그림은 2, 새 고해상도 그림은 1.
const BIKE_PX := 1.0
const BIKE_STACK_TEX := preload("res://sprites/bike/bike_stack.png")   # v76: 예전 그림 + 뒤로 쌓은 판, 모두 8장
const BIKE_LAYERS := 8
var bike_layers: Array[Sprite3D] = []
const PARKED_BIKE_POS := Vector3(31.5, 0.0, -2.0)   # 모텔 주차장, 3번째 칸
var drive_truck: DriveTruck   # v86: 모텔 주차장 픽업트럭은 운전할 수 있다 (scripts/drive_truck.gd)
var depot_truck: DriveTruck   # v86: 정비 기지 탈출 트럭 (그림만, 엔딩에서 달려 나감)
var ride_bike: RideBike   # v79: 모텔 오토바이는 탈 수 있다 (scripts/ride_bike.gd). 예전 세워 두기만 하던 그림은 --noride
const PARKED_BIKE_TEX := preload("res://sprites/bike/bike_parked.png")   # v76: 모텔 앞에 세워 둔 오토바이, v78: 30° 비스듬히 (25장)
const PARKED_BIKE_LAYERS := 25
const PARKED_BIKE_YAW := -30.0   # 그림자·충돌 상자 방향 (그림의 30°와 맞춤)
var parked_bike_layers: Array[Sprite3D] = []
const BIKE_SHADOW_LAYER := 1 << 1        # 박스 그림자: 햇빛만
const BIKE_FLASH_SHADOW_LAYER := 1 << 2  # 옆모습 판 그림자: 손전등만


func _ready() -> void:
	view.texture = game.get_texture()
	game.size = LOW_RES + Vector2i(MARGIN * 2, MARGIN * 2)
	camera.size = 15.0 * float(LOW_RES.y + MARGIN * 2) / (BASE_ROWS + MARGIN * 2)   # 텍셀 크기 유지
	var up := ShaderMaterial.new()
	up.shader = preload("res://shaders/sharp_upscale.gdshader")
	up.set_shader_parameter("src_size", Vector2(game.size))
	view.material = up
	view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	texel = camera.size / float(LOW_RES.y + MARGIN * 2)
	player.sprite.pixel_size = texel * player.SPRITE_PX
	camera.attributes = CameraAttributesPractical.new()
	_build_gradients()
	hud.take_requested.connect(_on_take)
	hud.take_all_requested.connect(_on_take_all)
	hud.restart_requested.connect(_restart)
	GameState.collapsed.connect(_on_collapsed)
	GameState.damaged.connect(func(a, _r): hud.flash_damage(a); player.flinch())
	footprints = Node3D.new()
	footprints.set_script(load("res://scripts/footprints.gd"))
	footprints.name = "Footprints"
	footprints.player = player
	game.add_child(footprints)
	_setup_clouds()
	load_level(FIELD_SCENE, "start")
	if "--tour" in OS.get_cmdline_user_args():
		var tour := Node.new()
		tour.set_script(load("res://tools/screenshot_tour.gd"))
		add_child(tour)


func _setup_clouds() -> void:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = 5052
	noise.frequency = 0.022
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	noise.fractal_gain = 0.55
	_cloud_img = noise.get_seamless_image(256, 256, false, false, 0.1, true)
	_cloud_img.convert(Image.FORMAT_L8)
	RenderingServer.global_shader_parameter_set("prop_cloud_tex", ImageTexture.create_from_image(_cloud_img))   # v57 바위·주유기 스프라이트용
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/cloud_shadow.gdshader")
	mat.set_shader_parameter("cloud_tex", ImageTexture.create_from_image(_cloud_img))
	mat.set_shader_parameter("tile_m", CLOUD_TILE_M)
	mat.render_priority = 120
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	q.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
	cloud_quad = MeshInstance3D.new()
	cloud_quad.name = "CloudShadow"
	cloud_quad.mesh = q
	cloud_quad.material_override = mat
	cloud_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloud_quad.extra_cull_margin = 16384.0
	cloud_quad.position = Vector3(0, 0, -1.0)
	camera.add_child(cloud_quad)
	# v54: 구름 그림자는 하늘의 그림자 전용 판이 떨구는 '진짜 그림자'로 (물체 그림자와 명도가 같게)
	var cm := ShaderMaterial.new()
	cm.shader = preload("res://shaders/cloud_caster.gdshader")
	cm.set_shader_parameter("cloud_tex", ImageTexture.create_from_image(_cloud_img))
	cm.set_shader_parameter("tile_m", CLOUD_TILE_M)
	var pm := PlaneMesh.new()
	pm.size = Vector2(CLOUD_PLANE_SIZE, CLOUD_PLANE_SIZE)
	cloud_caster = MeshInstance3D.new()
	cloud_caster.name = "CloudCaster"
	cloud_caster.mesh = pm
	cloud_caster.material_override = cm
	cloud_caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	cloud_caster.extra_cull_margin = 200.0
	game.add_child(cloud_caster)


## 땅의 점 p에서 해 쪽으로 올라가 구름판(높이 CLOUD_H)에 닿는 xz
func _cloud_plane_xz(p: Vector3, to_sun: Vector3) -> Vector2:
	var k := (CLOUD_H - p.y) / maxf(to_sun.y, 0.08)
	return Vector2(p.x + to_sun.x * k, p.z + to_sun.z * k)


## CPU 쪽 구름 판정: 셰이더와 같은 노이즈·문턱. 바닥(xz) 위치가 구름 그늘 속이면 1.
func cloud_at(xz: Vector2) -> float:
	if _cloud_img == null:
		return 0.0
	var q := (xz + GameState.cloud_offset) / CLOUD_TILE_M
	var sz := _cloud_img.get_size()
	var px := Vector2i(int(floor(fposmod(q.x, 1.0) * sz.x)) % sz.x, int(floor(fposmod(q.y, 1.0) * sz.y)) % sz.y)
	var n := _cloud_img.get_pixelv(px).r
	var th := lerpf(0.72, 0.30, GameState.clouds)
	return smoothstep(th - 0.035, th + 0.035, n)


func _build_gradients() -> void:
	# 시간(0~1) -> 환경광 색. 한낮은 바랜 노랑, 해 질 녘은 주황·보라, 밤은 남색.
	var amb := [
		[0.0, NIGHT_AMB], [0.21, NIGHT_AMB],
		[0.26, Color(0.45, 0.34, 0.38)], [0.33, Color(0.46, 0.44, 0.43)],
		[0.5, Color(0.5, 0.49, 0.46)], [0.68, Color(0.5, 0.44, 0.4)],
		[0.75, Color(0.42, 0.3, 0.4)], [0.8, Color(0.1, 0.08, 0.16)],
		[0.85, NIGHT_AMB], [1.0, NIGHT_AMB],
	]
	_ambient_grad.offsets = PackedFloat32Array(amb.map(func(a): return a[0]))
	_ambient_grad.colors = PackedColorArray(amb.map(func(a): return a[1]))
	_sky_grad.offsets = _ambient_grad.offsets
	_sky_grad.colors = _ambient_grad.colors


# ---------------- 레벨 ----------------

func load_level(path: String, spawn: String) -> void:
	for c in level_holder.get_children():
		level_holder.remove_child(c)
		c.queue_free()
	level = load(path).instantiate()
	level_holder.add_child(level)
	_setup_bike_sprite()
	_setup_parked_bike()
	_pump_sprites.clear()
	_setup_car_model()
	_setup_trucks()
	_setup_chasm()
	_setup_hills()
	_setup_railroad()
	_setup_rock_sprites()
	_setup_station_signs()
	_setup_mesa_sprites()
	_setup_height_canyon()
	_spawn_coyotes()
	GameState.current_level = level.level_id
	_link_labels()
	_collect_shadow_props()
	var m := level.get_node_or_null("Spawns/" + spawn) as Node3D
	if m:
		player.global_position = m.global_position
	player.reset_physics_interpolation()
	target = null
	await get_tree().process_frame
	for n in get_tree().get_nodes_in_group("interactable"):
		if n is BoxProp and GameState.looted.has(_loot_key(n)):
			n.set_opened(true, false)
	for n in get_tree().get_nodes_in_group("explosive"):
		if n is BoxProp and GameState.exploded.has(_loot_key(n)):
			n.blow_up()


## 박스로 만든 오토바이를 주인공과 같은 그림체의 스프라이트로 바꾼다.
## 박스들은 그림자만 그리고(땅 그림자 유지), 안장 가방(Frame)의 충돌·조사는 그대로 쓴다.
## 코요테 (필드만). 위치는 칸 좌표, 진행 경로 옆 영역에 둔다.
## v79: 실제 코요테처럼 혼자 또는 둘(짝)로만 다닌다.
const COYOTE_PACKS := [
	["west", Vector2(-60, 16), 2],     # 캠핑카 서쪽, 국도 남쪽 마른 개울
	["wreck", Vector2(50, -7), 1],     # 탈선 열차 끝 (혼자)
	["canyon", Vector2(0, -31), 2],    # 협곡 바닥
	["depot", Vector2(142, -4), 2],    # 균열 건너편 정비 기지 앞
]


const COYOTE_SCRIPT := preload("res://scripts/coyote.gd")

## v79: 물리면 화면이 흔들리고, 쪼그려 뒤지던 중이면 조사 창이 닫힌다(벌떡 일어남)
func _on_coyote_bite(_a: float) -> void:
	_shake = maxf(_shake, 0.25)
	if hud.window_open:
		hud.close_search()
		hold_armed = false

func _spawn_coyotes() -> void:
	if level == null or level.level_id != "field":
		return
	var script := COYOTE_SCRIPT
	for pk in COYOTE_PACKS:
		var members: Array = []
		for i in int(pk[2]):
			var rec = GameState.coyotes_dead.get("%s/%d" % [pk[0], i])
			if rec != null and not COYOTE_SCRIPT.corpse_fresh(rec):
				continue   # 오래된 시체는 치워졌다 (다시 생기지도 않는다)
			var c := CharacterBody3D.new()
			c.set_script(script)
			var hv: Vector2 = pk[1]
			c.home = Vector3(hv.x, 0, hv.y * 1.41421356)
			c.key = "%s/%d" % [pk[0], i]
			c.player = player
			c.name = "Coyote_%s_%d" % [pk[0], i]
			level.add_child(c)
			c.global_position = c.home + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2))
			if rec != null:
				c.global_position = rec.pos
				c._died_at = float(rec.t)
			c.bit_player.connect(_on_coyote_bite)
			members.append(c)
		for c in members:
			c.pack = members


## v50: 박스로 만든 차·주유기를 픽셀 스택 3D 모델로 (복셀 1칸 = 화면 1텍셀, tools: gen/car/voxcar.py, voxpump.py).
## 박스는 충돌·조사(E)용으로만 남기고 그림은 감춘다.
const CAR_MODEL := preload("res://models/car/wrecked_car.glb")
const BIKE_MODEL := preload("res://models/bike/bike.glb")
const PUMP_MODEL := preload("res://models/pump/gas_pump.glb")
const PUMP_BURNT := preload("res://models/pump/gas_pump_burnt.glb")
const TRAIN_LOCO := preload("res://models/train/locomotive.glb")
const TRAIN_COACH := preload("res://models/train/coach.glb")
const TRAIN_COACH_B := preload("res://models/train/coach_b.glb")
const TRAIN_BOXCAR := preload("res://models/train/boxcar.glb")
## v86: 서부 픽업트럭 (tools/gen_pickup_truck.py). 운전용은 녹슨 빨강, 정비반 트럭은 회청색
const TRUCK_MODEL := preload("res://models/truck/pickup.glb")
const TRUCK_CREW := preload("res://models/truck/pickup_crew.glb")
const DRIVE_TRUCK_POS := Vector3(36.8, 0.0, 2.3)   # 모텔 주차장 남쪽, 국도 쪽을 보고
const DRIVE_TRUCK_HEADING := -0.12
var _vox_mat: StandardMaterial3D

## 복셀 모델은 화면 픽셀 단위로 만들었다: 카메라 보정 때문에 높이·깊이(y, z)는 √2배로 늘려야 화면에서 1복셀 = 1픽셀
func _vox(scene: PackedScene, offset := Vector3.ZERO, k := 1.0) -> Node3D:
	if _vox_mat == null:
		_vox_mat = StandardMaterial3D.new()
		_vox_mat.vertex_color_use_as_albedo = true
		_vox_mat.roughness = 1.0
	var m: Node3D = scene.instantiate()
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = _vox_mat
	m.position = offset
	m.scale = Vector3(k, k * 1.41421356, k * 1.41421356)
	return m


## v86: 픽업트럭 두 대. 모텔 주차장 = 운전용, 정비 기지 = 탈출 트럭(상자는 충돌·조사만 하고 그림은 모델로)
func _setup_trucks() -> void:
	drive_truck = null
	depot_truck = null
	if level == null or level.level_id != "field" or "--notruck" in OS.get_cmdline_user_args():
		return
	if _vox_mat == null:
		_vox(CAR_MODEL).free()
	if level.get_node_or_null("Props/Motel"):
		drive_truck = DriveTruck.new()
		drive_truck.name = "DriveTruck"
		level.add_child(drive_truck)
		drive_truck.global_position = DRIVE_TRUCK_POS
		drive_truck.heading = DRIVE_TRUCK_HEADING
		drive_truck.setup(self, player, TRUCK_MODEL, _vox_mat)
		drive_truck.restore()
	var old := level.get_node_or_null("Props/OldTruck") as Node3D
	if old:
		for n in old.get_children():
			if n is BoxProp:
				for gi in n.find_children("*", "GeometryInstance3D", true, false):
					(gi as GeometryInstance3D).visible = false
		depot_truck = DriveTruck.new()
		depot_truck.name = "DepotTruck"
		level.add_child(depot_truck)
		depot_truck.global_position = old.global_position
		depot_truck.heading = deg_to_rad(old.rotation_degrees.y)
		depot_truck.setup(self, player, TRUCK_CREW, _vox_mat, false)


func _setup_car_model() -> void:
	var car := level.get_node_or_null("Props/WreckedCar") as Node3D
	if car:
		for n in car.get_children():
			if n is BoxProp:
				for mi in n.find_children("*", "GeometryInstance3D", true, false):
					(mi as GeometryInstance3D).visible = false
		car.add_child(_vox(CAR_MODEL))
		car.add_child(ContactShadow.make(170.0, 112.0, 0.5, 0.8))
	# 탈선 열차와 화물칸: 본체(Hull/Car) 박스에 모델을 붙이고 나머지 장식 박스는 감춘다
	# 열차는 주인공 키에 비해 장난감처럼 작았다: 높이·폭을 1.3배 (길이는 배치 때문에 그대로)
	const TS := 1.3
	const HY := 0.35 * 1.41421356
	for spec in [["Props/Railroad/Wreck/Locomotive", "Hull", TRAIN_LOCO, Vector3(0.6, -HY, 0)],
			["Props/Railroad/Wreck/Coach1", "Hull", TRAIN_COACH, Vector3(0, -HY, 0)],
			["Props/Railroad/Wreck/Coach2", "Hull", TRAIN_COACH_B, Vector3(0, -HY, 0)],
			["Props/Railroad/Wreck/Coach3", "Hull", TRAIN_COACH_B, Vector3(0, -HY, 0)],
			["Props/Railroad/Boxcar", "Car", TRAIN_BOXCAR, Vector3(0, -HY, 0)]]:
		var node := level.get_node_or_null(spec[0]) as Node3D
		if node == null:
			continue
		for n in node.get_children():
			if n is BoxProp and n.name != spec[1]:
				for gi in n.find_children("*", "GeometryInstance3D", true, false):
					(gi as GeometryInstance3D).visible = false
		var hull := node.get_node_or_null(spec[1]) as BoxProp
		node.scale = Vector3(1.0, TS, TS)
		if hull:
			hull.use_model(_vox(spec[2], spec[3]))
	# 주유기 두 대: 계기판 판자(PumpFace)는 모델에 들어 있다
	for i in 2:
		var pump := level.get_node_or_null("Props/Canopy/Pump%d" % i) as BoxProp
		if pump == null:
			continue
		var face := level.get_node_or_null("Props/Canopy/PumpFace%d" % i) as Node3D
		if face:
			face.visible = false
		# v57: 그림은 2D 도트 스프라이트. 복셀 모델은 그림자만 드리운다(해·달·손전등 그림자 모양 유지).
		var m0 := _vox(PUMP_MODEL, Vector3(0.13, 0, 0), 1.2)
		var m1 := _vox(PUMP_BURNT, Vector3(0.13, 0, 0), 1.2)
		_shadow_only(m0)
		_shadow_only(m1)
		pump.use_model(m0, m1)
		pump.add_child(ContactShadow.make(36.0, 30.0, 0.5, 0.8))
		var front := Vector3(0, 0, pump.size.z * 0.5)
		pump.prop_sprite = _prop_sprite(pump, _prop_mat("pump"), PUMP_SPR["pump"], pump.global_position + front)
		pump.prop_sprite_burnt = _prop_sprite(pump, _prop_mat("pump_burnt"), PUMP_SPR["pump_burnt"], pump.global_position + front)
		pump.prop_sprite_burnt.visible = false
		# v72 (사용자 요청): 앞뒤로 얇은 판을 겹쳐(수직 스택) 주유기에 두께를 준다
		_stack_layers(pump.prop_sprite, PUMP_STACK, _prop_mat("pump_core"))
		_stack_layers(pump.prop_sprite_burnt, PUMP_STACK, _prop_mat("pump_burnt_core"))
		_pump_sprites.append(pump)
		if pump.exploded:
			pump.blow_up()


# ---------------- v57: 바위·주유기 2D 도트 스프라이트 ----------------
# 그림: sprites/props/ (생성기 tools/gen_prop_sprites.py, 캐릭터처럼 검정 외곽선).
# 바위는 칸마다 아틀라스(rocks_atlas.png)의 자기 그림을 쓴다. 키는 레벨 안의 노드 경로.
const PROP_SHADER := preload("res://shaders/prop_sprite.gdshader")
var PUMP_SPR := {}
var _prop_mats := {}
var _prop_quad: QuadMesh
var _rock_meta := {}
var _pump_sprites: Array = []


func _shadow_only(m: Node3D) -> void:
	for mi in m.find_children("*", "GeometryInstance3D", true, false):
		(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


func _prop_mat(id: String) -> ShaderMaterial:
	if _prop_mats.has(id):
		return _prop_mats[id]
	var tex: Texture2D = load("res://sprites/props/%s.png" % id)
	var m := ShaderMaterial.new()
	m.shader = PROP_SHADER
	m.set_shader_parameter("atlas", tex)
	m.set_shader_parameter("atlas_px", Vector2(tex.get_width(), tex.get_height()))
	_prop_mats[id] = m
	if id == "pump" or id == "pump_burnt":
		var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://sprites/props/%s.json" % id))
		PUMP_SPR[id] = {"rect": [0, 0, tex.get_width(), tex.get_height()], "ground": meta.ground}
	return m


## 세운 판 하나 (prop의 자식). at = 물체 앞쪽 바닥 모서리 (판이 서는 자리)
func _prop_sprite(prop: Node3D, mat: ShaderMaterial, spec: Dictionary, at: Vector3) -> MeshInstance3D:
	if _prop_quad == null:
		_prop_quad = QuadMesh.new()
	var r: Array = spec.rect
	var mi := MeshInstance3D.new()
	mi.mesh = _prop_quad
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var w := float(r[2]) * texel
	var hh := float(r[3]) * texel * 1.2
	mi.custom_aabb = AABB(Vector3(-w, -1.0, -w), Vector3(w * 2.0, hh + 2.0, w * 2.0))
	mi.set_meta("prop_sprite", true)
	prop.add_child(mi)
	mi.global_position = at
	mi.set_instance_shader_parameter("region", Vector4(r[0], r[1], r[2], r[3]))
	mi.set_instance_shader_parameter("ground_px", float(spec.ground))
	return mi


## v72: 수직 스택. 같은 그림의 판을 뒤로 1화면픽셀씩 물러나게 n장 더 세운다 (카메라 기울기만큼 위로 1px씩 올라가 윗면이 생김).
## 가운데 판은 외곽선 대신 몸통 색(셰이더 layer 1), 맨 뒤 판은 외곽선 그대로(layer 2). 판은 앞 판의 자식이라 보이기·감추기를 같이 따른다.
const PUMP_STACK := 3
func _stack_layers(front: MeshInstance3D, n: int, core_mat: ShaderMaterial) -> void:
	var dz := texel / sin(deg_to_rad(camera_pitch))
	for k in range(1, n + 1):
		var mi := front.duplicate() as MeshInstance3D
		mi.position = Vector3(0, 0, -dz * k)
		mi.material_override = core_mat   # 흙 받침·호스 없이 몸통만 (옆으로 삐져나와 판자처럼 보이지 않게)
		front.add_child(mi)
		mi.set_instance_shader_parameter("region", front.get_instance_shader_parameter("region"))
		mi.set_instance_shader_parameter("ground_px", front.get_instance_shader_parameter("ground_px"))
		mi.set_instance_shader_parameter("layer", 2.0 if k == n else 1.0)


# ---------------- v72: 가상 주유소 브랜드 'LONE COYOTE' 간판 ----------------
# 그림: sprites/props/sign_*.png (tools/gen_station_signs.py, 로고는 PixelLab 엠블럼)
# [붙일 소품, 그림, 위치(월드, 판 앞면 바닥 가운데), 원래 박스를 그림자 전용으로?, 앞을 보는 벽 간판?]
const STATION_SIGNS := [
	["Props/SignBoard", "sign_pole", Vector3(13.0, 7.3539, -5.6569 + 0.19), true, true],
	["Props/Canopy/Trim", "sign_canopy", Vector3(4.0, 4.2426, 2.1213 + 0.08), true, true],
	["Props/PriceSign", "sign_price", Vector3(15.6, 0.0, 4.8 + 0.14), true, false],
	["Props/Office/Walls", "sign_wall", Vector3(-5.3, 3.12, -4.2427 + 0.03), false, true],
	["Props/Office/Walls", "sign_ice", Vector3(-6.4, 1.25, -4.2427 + 0.03), false, true],
	["Props/Office/Door", "sign_door", Vector3(-5.0, 1.95, -4.1719 + 0.1), false, true],
]

func _setup_station_signs() -> void:
	if level == null or level.level_id != "field":
		return
	for sg in STATION_SIGNS:
		var prop := level.get_node_or_null(NodePath(sg[0])) as BoxProp
		if prop == null:
			continue
		var tex: Texture2D = load("res://sprites/props/%s.png" % sg[1])
		var spec := {"rect": [0, 0, tex.get_width(), tex.get_height()], "ground": float(tex.get_height())}
		if sg[3]:
			prop.shadow_mode = BoxProp.ShadowMode.SHADOWS_ONLY
		var spr := _prop_sprite(prop, _prop_mat(sg[1]), spec, sg[2])
		spr.set_instance_shader_parameter("vertical_face", 1.0 if sg[4] else 0.0)
		if prop.prop_sprite == null:
			prop.prop_sprite = spr
		else:
			prop.extra_sprites.append(spr)


func _setup_rock_sprites() -> void:
	if level == null or level.level_id != "field":
		return
	if _rock_meta.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string("res://sprites/props/rocks_atlas.json"))
		if d == null:
			return
		_rock_meta = d.sprites
	var mat := _prop_mat("rocks_atlas")
	var keep_big := "--bigrocks" in OS.get_cmdline_user_args()   # 비교 촬영용: v65까지의 큰 바위
	# v66: 바위·큰바위·암벽 조각도 전부 자갈 크기 그림으로 바꾼다 (자갈 그림 중에서 경로별로 고정 선택)
	var pebbles: Array = []
	for path in _rock_meta:
		if _rock_meta[path].kind == "pebble":
			pebbles.append(_rock_meta[path])
	for path in _rock_meta:
		var prop := level.get_node_or_null(NodePath(path)) as BoxProp
		if prop == null:
			continue
		var spec: Dictionary = _rock_meta[path]
		var h := hash(path)
		if not keep_big and String(path).contains("Chasm/Rim") and not _place_rim_rock(prop, path, h):
			continue
		if not keep_big and spec.kind != "pebble" and not pebbles.is_empty():
			var ps: Dictionary = pebbles[absi(h) % pebbles.size()].duplicate()
			var k := float(ps.rect[2]) / float(spec.rect[2])
			ps.off = [float(spec.off[0]) * k, float(spec.off[1]) * k]
			ps.flip = spec.get("flip", 0)
			spec = ps
			if prop.vox_model:
				prop.vox_model.scale *= k
			if prop._shape:
				prop._shape.disabled = true   # 자갈은 밟고 지나간다
		if prop.vox_model:
			_shadow_only(prop.vox_model)
		prop.prop_sprite = _prop_sprite(prop, mat, spec, prop.global_position + Vector3(float(spec.off[0]), 0, float(spec.off[1])))
		# v58: PixelLab 그림은 변형 수가 적어서 좌우 뒤집기와 소품 색(tint)으로 섞는다
		prop.prop_sprite.set_instance_shader_parameter("flip", float(spec.get("flip", 0)))
		var tn: Array = spec.get("tint", [1, 1, 1])
		prop.prop_sprite.set_instance_shader_parameter("tint", Color(tn[0], tn[1], tn[2]))


## v66: 균열 가장자리 바위는 벽 선을 따라 줄지어 있던 것을 3개 중 1개만 남기고,
## 남긴 것도 가장자리에서 1.5~12m 안쪽 땅으로 흩는다. false면 그 바위는 지운다.
const CHASM_W := 79.4
const CHASM_E := 116.6

func _place_rim_rock(prop: BoxProp, path: String, h: int) -> bool:
	var u := absi(h)
	if u % 3 != 0:
		prop.queue_free()
		return false
	var r1 := float((u >> 4) % 1000) / 1000.0
	var r2 := float((u >> 14) % 1000) / 1000.0
	var back := 1.5 + r1 * r1 * 10.5   # 가장자리 가까이는 드물게, 멀수록 흩어짐
	var p := prop.global_position
	var west := path.contains("RimW")
	p.z += (r2 - 0.5) * 8.0
	var edge := CHASM_W if west else CHASM_E
	if _chasm:   # v67: 들쭉날쭉한 새 가장자리에서 재기
		edge = _chasm_rim_x(p.z, west)
	p.x = edge - back if west else edge + back
	prop.global_position = p
	return true


## v67: 균열 가장자리를 서부극 협곡처럼 — maps/chasm_height.png(tools/gen_chasm_heightmap.py)로 만든
## 층층이 무너진 절벽 지형. 땅 판은 지형이 내보낸 모양(top_mask)대로 잘린다. --oldchasm 이면 예전 직선 벽.
var _chasm: HeightTerrain
const CHASM_DEPTH := 22.6274
const CHASM_RECT_Z := Vector2(-150.0, 140.0)

func _setup_chasm() -> void:
	_chasm = null
	if level == null or level.level_id != "field" or "--oldchasm" in OS.get_cmdline_user_args():
		return
	var root := level.get_node_or_null("Props/Chasm") as Node3D
	if root == null:
		return
	for n in root.get_children():
		if String(n.name).begins_with("Cliff_chasm"):
			(n as Node3D).visible = false
	var t := HeightTerrain.new()
	t.name = "ChasmTerrain"
	t.heightmap = load("res://maps/chasm_height.png")
	t.strata = load("res://maps/canyon_strata.png")
	t.x0 = 66.0
	t.z0 = CHASM_RECT_Z.x
	t.px = 0.125
	t.sub = 1
	t.levels = 4
	t.level_h = CHASM_DEPTH / 4.0
	t.collision = false
	t.band_h = CHASM_DEPTH / 14.0
	t.ground_band = Vector2(86.0, 110.0)
	t.position = Vector3(0, -CHASM_DEPTH, 0)
	root.add_child(t)
	t.build()
	_chasm = t
	var rect := t.mask_rect()
	for gname in ["Props/Ground", "Props/GroundEast"]:
		var g := level.get_node_or_null(gname)
		if g == null:
			continue
		for mi in g.find_children("*", "MeshInstance3D", true, false):
			var mesh := (mi as MeshInstance3D).mesh
			var sm: ShaderMaterial = null
			if mesh is PrimitiveMesh and (mesh as PrimitiveMesh).material is ShaderMaterial:
				sm = (mesh as PrimitiveMesh).material
			elif (mi as MeshInstance3D).material_override is ShaderMaterial:
				sm = (mi as MeshInstance3D).material_override
			if sm:
				sm.set_shader_parameter("rim_on", true)
				sm.set_shader_parameter("rim_mask", t.top_mask)
				sm.set_shader_parameter("rim_rect", rect)
				sm.set_shader_parameter("rim_gap", CHASM_X)
	# 바닥의 굴러떨어진 바위(Talus)가 턱·뷰트에 묻히면 균열 가운데 쪽으로 밀어낸다
	for n in root.get_children():
		if not String(n.name).begins_with("Talus"):
			continue
		var p := (n as Node3D).global_position
		var dir := 1.0 if p.x < 98.0 else -1.0
		for i in 120:
			if t.height_at(p.x, p.z) <= 0.05:
				break
			p.x += dir * 0.25
		(n as Node3D).global_position = p
	if not "--noriver" in OS.get_cmdline_user_args():
		_build_river(root, t)
	# 새로 파인 곁골짜기 위에 떠 버린 돌·덤불은 땅 쪽으로 옮긴다
	for gname in ["Props/Stones", "Props/Decay"]:
		var g := level.get_node_or_null(gname)
		if g == null:
			continue
		for n in g.get_children():
			if not n is Node3D or (n as Node3D).global_position.y < -3.0:
				continue
			var p := (n as Node3D).global_position
			if not _over_chasm(p.x, p.z):
				continue
			var dir := -0.25 if p.x < 98.0 else 0.25
			for i in 200:
				p.x += dir
				if not _over_chasm(p.x, p.z):
					break
			p.x += dir * 4.0
			(n as Node3D).global_position = p


## v69: 철길을 덜 반복적으로. 침목은 빠지고·기울고·묻히고·쪼개지고·색이 제각각,
## 레일은 한 덩어리 대신 6~12m 토막(이음매 틈, 녹 색 차이, 살짝 틀어짐, 가끔 한쪽 토막이 빠짐),
## 군데군데 모래가 쌓여 레일·침목을 덮는다. 경로 이름으로 고정된 난수라 매번 같은 모양. --oldrail 이면 예전 그대로.
const RAIL_KEEP := [Vector2(-13.0, -3.0), Vector2(8.0, 46.0), Vector2(78.0, 118.0)]   # 화물칸·탈선 열차·철교: 빠짐·모래 없음

func _rail_keep(x: float) -> bool:
	for r in RAIL_KEEP:
		if x > r.x and x < r.y:
			return true
	return false


func _setup_railroad() -> void:
	if level == null or level.level_id != "field" or "--oldrail" in OS.get_cmdline_user_args():
		return
	var rr := level.get_node_or_null("Props/Railroad") as Node3D
	if rr == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 6969
	# 침목: 원래 침목(일부 구간에만 있고 자갈에 묻혀 안 보이던 것)을 숨기고 철길 전체에 새로 깐다
	for n in rr.get_children():
		var nm := String(n.name)
		if (nm.begins_with("Tie") or nm.begins_with("ETie")) and n is Node3D:
			(n as Node3D).visible = false
	var ties := MultiMesh.new()
	ties.transform_format = MultiMesh.TRANSFORM_3D
	ties.use_colors = true
	var px_art := not "--norailpx" in OS.get_cmdline_user_args()
	var tie_mesh: Mesh
	if px_art:   # v70: 수평 스택 3장
		tie_mesh = _stack_mesh(0.25, [1.4142, 1.4142, 1.4142], [-0.0425, 0.0, 0.0425], 1.4142)
		tie_mesh.surface_set_material(0, _rail_mat(1))
	else:
		var bm := BoxMesh.new()
		bm.size = Vector3(0.25, 0.085, 2.8284)
		var tmat := StandardMaterial3D.new()
		tmat.albedo_texture = load("res://sprites/tex/n_planks.png")
		tmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		tmat.uv1_triplanar = true
		tmat.uv1_world_triplanar = true
		tmat.uv1_scale = Vector3.ONE / (64.0 * texel)
		tmat.vertex_color_use_as_albedo = true
		tmat.roughness = 1.0
		bm.material = tmat
		tie_mesh = bm
	ties.mesh = tie_mesh
	var xforms: Array[Transform3D] = []
	var cols: Array[Color] = []
	var tx := -199.5
	var rz := -26.8701
	while tx < 199.5:
		var here := tx
		tx += rng.randf_range(0.9, 1.12)
		if here > 78.5 and here < 117.5:
			continue   # 철교는 자기 침목이 있다
		var torn := here > 10.0 and here < 44.0   # 탈선 구간: 많이 뜯겨 나감
		var r := rng.randf()
		if r < (0.55 if torn else 0.09):
			continue
		var yaw := deg_to_rad(rng.randf_range(-1.5, 1.5) * (3.0 if rng.randf() < 0.08 or torn else 1.0))
		var sc := Vector3(rng.randf_range(0.85, 1.15), 1.0, rng.randf_range(0.86, 1.05))
		var off := Vector3(here + rng.randf_range(-0.08, 0.08), 0.25 + 0.0425, rz + rng.randf_range(-0.16, 0.16))
		if r > 0.93:   # 쪼개진 침목: 반쪽만
			sc.z *= 0.5
			off.z += (0.7 if rng.randf() < 0.5 else -0.7)
		if rng.randf() < 0.3:
			off.y -= rng.randf_range(0.03, 0.07)   # 자갈에 반쯤 묻힘
		xforms.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(sc), off))
		var shade := rng.randf_range(0.5, 0.98)
		var warm := rng.randf_range(-0.03, 0.05)
		var grey := rng.randf()   # 오래 볕에 바랜 침목은 회색빛
		var c := Color(0.36 * shade + warm, 0.27 * shade, 0.20 * shade - warm * 0.5).lerp(Color(0.46, 0.43, 0.40) * shade, grey * grey * 0.7)
		cols.append(c)
	ties.instance_count = xforms.size()
	for i in xforms.size():
		ties.set_instance_transform(i, xforms[i])
		ties.set_instance_color(i, cols[i])
	var tmi := MultiMeshInstance3D.new()
	tmi.name = "TiesV69"
	tmi.multimesh = ties
	rr.add_child(tmi)
	# 레일: 토막으로 다시 만든다
	for rail_name in ["RailN", "RailS"]:
		var src := rr.get_node_or_null(rail_name) as BoxProp
		if src == null:
			continue
		src.visible = false
		var x := src.global_position.x - src.size.x * 0.5
		var x_end := src.global_position.x + src.size.x * 0.5
		while x < x_end - 0.1:
			var seg_len := minf(rng.randf_range(6.0, 12.0), x_end - x)
			var cx := x + seg_len * 0.5
			var keep := _rail_keep(cx)
			x += seg_len
			if not keep and rng.randf() < 0.06:
				continue   # 뜯겨 나간 토막
			var gap := rng.randf_range(0.03, 0.12) if not keep else 0.02
			var rust := rng.randf()
			var b: Node3D
			if px_art:   # v70: 레일 단면을 4장으로 (밑판·몸통·머리·윗면)
				var hw := src.size.z * 0.5
				var mi := MeshInstance3D.new()
				mi.mesh = _stack_mesh(seg_len - gap, [hw * 1.5, hw * 0.45, hw, hw], [0.0, 0.038, 0.075, 0.1131], hw * 1.5, true)
				mi.material_override = _rail_mat(2)
				mi.set_instance_shader_parameter("rust", rust)
				b = mi
			else:
				var bp := BoxProp.new()
				bp.collide = false
				bp.grain = 0.0
				bp.weathering = src.weathering
				bp.size = Vector3(seg_len - gap, src.size.y, src.size.z)
				bp.color = src.color.lerp(Color(0.52, 0.34, 0.24), rust * 0.55) * rng.randf_range(0.9, 1.08)
				b = bp
			b.name = "%s_seg%d" % [rail_name, int(cx)]
			b.position = Vector3(cx, src.position.y, src.position.z)
			if not keep:
				b.rotation_degrees.y = rng.randf_range(-0.35, 0.35) * (4.0 if rng.randf() < 0.1 else 1.0)
				b.position.z += rng.randf_range(-0.03, 0.03)
				if rng.randf() < 0.15:
					b.position.y -= rng.randf_range(0.02, 0.05)   # 한쪽이 가라앉음
			rr.add_child(b)
	# v70: 자갈 도상도 수평 스택 8장 (위로 갈수록 좁아지는 둑)
	if px_art:
		for bn in ["Ballast", "BallastEast"]:
			var bb := rr.get_node_or_null(bn) as BoxProp
			if bb == null:
				continue
			bb.visible = false
			var n_sl := 8
			var hws: Array = []
			var ys: Array = []
			for k in n_sl:
				hws.append(bb.size.z * 0.5)
				ys.append(bb.size.y * float(k) / float(n_sl - 1))
			var mi := MeshInstance3D.new()
			mi.name = bn + "Px"
			mi.mesh = _stack_mesh(bb.size.x, hws, ys, bb.size.z * 0.5)
			mi.material_override = _rail_mat(0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			rr.add_child(mi)
			mi.global_position = bb.global_position
	# 모래 더미: 철길을 가로질러 레일·침목을 덮는다
	var sand: Texture2D = load("res://sprites/tex/sand_atlas.png")
	var placed := 0
	var tries := 0
	while placed < 16 and tries < 200:
		tries += 1
		var dx := rng.randf_range(-190.0, 190.0)
		if _rail_keep(dx) or (dx > 70.0 and dx < 130.0):
			continue
		var len := rng.randf_range(2.5, 7.0)
		var wid := rng.randf_range(2.2, 4.4)
		var zc := -26.8701 + rng.randf_range(-0.9, 0.9)
		for layer in 4:   # 겹친 모래 덩이 몇 개로 둥글고 들쭉날쭉하게
			var d := BoxProp.new()
			d.name = "RailDrift%d_%d" % [placed, layer]
			d.collide = false
			d.grain = 0.1
			d.weathering = 0.0
			d.shadow_mode = 2
			d.pixel_texture = sand
			d.tint_texture = true
			d.ragged_edge = 1.1
			d.color = Color(0.72, 0.72, 0.72) * rng.randf_range(0.97, 1.01)   # 땅 모래 그림 그대로 (tint ≈ 1)
			var k := 1.0 if layer == 0 else rng.randf_range(0.4, 0.7)
			d.size = Vector3(len * k, 0.02, wid * k)
			d.position = Vector3(dx + rng.randf_range(-0.45, 0.45) * len * float(layer > 0), 0.456 + 0.004 * layer, zc + rng.randf_range(-0.6, 0.6) * float(layer > 0))
			d.rotation_degrees.y = rng.randf_range(-25.0, 25.0)
			rr.add_child(d)
		placed += 1


## v71: 밟고 오르는 모래 언덕 (scripts/hills.gd). 언덕 위 돌·덤불·풀은 높이만큼 올린다. --nohills 면 없음.
func _setup_hills() -> void:
	Hills.active = level != null and level.level_id == "field" and not "--nohills" in OS.get_cmdline_user_args()
	if not Hills.active:
		return
	var gm: ShaderMaterial = null
	var g := level.get_node_or_null("Props/Ground")
	if g:
		for mi in g.find_children("*", "MeshInstance3D", true, false):
			var mesh := (mi as MeshInstance3D).mesh
			if mesh is PrimitiveMesh and (mesh as PrimitiveMesh).material is ShaderMaterial:
				gm = (mesh as PrimitiveMesh).material
	var root := Node3D.new()
	root.name = "Hills"
	level.add_child(root)
	Hills.build(root, gm)
	var lift: Array[Node] = []
	for gname in ["Props/Stones", "Props/Decay"]:
		var gn := level.get_node_or_null(gname)
		if gn:
			lift.append_array(gn.get_children())
	for n in level.find_children("*", "Node3D", true, false):
		if n.get_script() == preload("res://scripts/grass_field.gd"):
			lift.append_array(n.get_children())
	for n in lift:
		if n is Node3D:
			var p := (n as Node3D).global_position
			var h: float = Hills.height_at(p.x, p.z)
			if h > 0.0:
				(n as Node3D).global_position.y += h


## v70: 수평 스택 메시. 길이 sx(x 방향), 판 k는 높이 ys[k], 가로 반폭 hws[k]. 판 하나 = 가로 사각형 하나.
## UV.x = 길이 0~1, UV.y = z / uv_half, UV2.x = 판 높이 비율. top_only_last: 맨 위 판만 f = 1 (레일 윗면)
func _stack_mesh(sx: float, hws: Array, ys: Array, uv_half: float, top_only_last := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := hws.size()
	for k in n:
		var f := float(k) / float(maxi(n - 1, 1))
		if top_only_last:
			f = 1.0 if k == n - 1 else float(k) / float(n)
		var hw: float = hws[k]
		var y: float = ys[k]
		var corners := [Vector2(-0.5, -1.0), Vector2(0.5, -1.0), Vector2(0.5, 1.0), Vector2(-0.5, 1.0)]
		var base := k * 4
		for cxy in corners:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(cxy.x + 0.5, cxy.y * hw / uv_half))
			st.set_uv2(Vector2(f, 0.0))
			st.add_vertex(Vector3(cxy.x * sx, y, cxy.y * hw))
		st.add_index(base); st.add_index(base + 1); st.add_index(base + 2)
		st.add_index(base); st.add_index(base + 2); st.add_index(base + 3)
	return st.commit()


var _rail_mats := {}

func _rail_mat(kind: int) -> ShaderMaterial:
	if _rail_mats.has(kind):
		return _rail_mats[kind]
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/rail_stack.gdshader")
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("texel", texel)
	_rail_mats[kind] = m
	return m


## v68: 균열 바닥의 가는 강. 바닥 가운데를 구불구불 흐르고 뷰트·턱은 비켜 간다.
## 폭 1.2~2m (균열 폭 36m에 비해 작게: 절벽이 더 높아 보이게). 예전 마른 개울(Wash)은 숨긴다.
const RIVER_Y := -22.598

func _build_river(root: Node3D, t: HeightTerrain) -> void:
	var wash := root.get_node_or_null("Wash") as Node3D
	if wash:
		wash.visible = false
	var z0 := CHASM_RECT_Z.x + 1.0
	var z1 := CHASM_RECT_Z.y - 1.0
	var step := 0.5
	var n := int((z1 - z0) / step) + 1
	var cx := PackedFloat32Array()
	cx.resize(n)
	var hw := PackedFloat32Array()
	hw.resize(n)
	var free := func(x: float, z: float, w: float) -> bool:
		for o in [-w - 0.8, 0.0, w + 0.8]:
			if t.height_at(x + o, z) > 0.05:
				return false
		return true
	for i in n:
		var z := z0 + i * step
		var w := 0.75 + 0.2 * sin(z * 0.21) + 0.1 * sin(z * 0.57)
		hw[i] = w
		var x := 98.0 + 4.5 * sin(z * 0.045 + 1.0) + 2.2 * sin(z * 0.13 + 0.4) + 0.6 * sin(z * 0.41)
		if not free.call(x, z, w):   # 막히면 가까운 빈 곳으로
			for k in range(1, 60):
				var dx := k * 0.25
				if free.call(x - dx, z, w):
					x -= dx
					break
				if free.call(x + dx, z, w):
					x += dx
					break
		cx[i] = x
	for pass_i in 6:   # 꺾인 곳을 부드럽게
		var sm := cx.duplicate()
		for i in range(1, n - 1):
			sm[i] = (cx[i - 1] + cx[i] * 2.0 + cx[i + 1]) * 0.25
		cx = sm
	for spec in [[true, 2.2, RIVER_Y - 0.006], [false, 1.0, RIVER_Y]]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var dist := 0.0
		for i in n:
			var z := z0 + i * step
			var tx := cx[mini(i + 1, n - 1)] - cx[maxi(i - 1, 0)]
			var tan := Vector2(tx, step * 2.0).normalized()
			var nrm := Vector2(tan.y, -tan.x)
			var w: float = hw[i] * float(spec[1]) + (0.5 if spec[0] else 0.0)
			if i > 0:
				dist += Vector2(cx[i] - cx[i - 1], step).length()
			for side in [0.0, 1.0]:
				var o: Vector2 = nrm * w * (float(side) * 2.0 - 1.0)
				st.set_uv(Vector2(float(side), dist))
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(cx[i] + o.x, float(spec[2]), z + o.y))
		for i in n - 1:
			var a := i * 2
			st.add_index(a); st.add_index(a + 1); st.add_index(a + 3)
			st.add_index(a); st.add_index(a + 3); st.add_index(a + 2)
		var mi := MeshInstance3D.new()
		mi.name = "RiverBank" if spec[0] else "River"
		mi.mesh = st.commit()
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/river.gdshader")
		m.set_shader_parameter("bank", spec[0])
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)


## 균열 쪽으로 걸어가다 처음 땅이 끝나는 x (west = 서쪽 가장자리)
func _chasm_rim_x(z: float, west: bool) -> float:
	var top := CHASM_DEPTH - 0.3
	var x := 66.5 if west else 129.5
	var dir := 0.125 if west else -0.125
	for i in 400:
		var h := _chasm.height_at(x, z)
		if h >= 0.0 and h < top:
			return x - dir
		x += dir
	return CHASM_W if west else CHASM_E


## 균열 위(땅이 아닌 곳)인지
func _over_chasm(x: float, z: float) -> bool:
	if _chasm:
		var h := _chasm.height_at(x, z)
		if h >= 0.0:
			return h < CHASM_DEPTH - 0.3
	return x > CHASM_X.x + 0.15 and x < CHASM_X.y - 0.15


## v62: 메사는 Tripo 3D 모델을 블렌더로 게임 카메라 각도에서 저해상도 렌더링해 구운 도트 스프라이트로 그린다
## (2배 굵은 픽셀·툰 명암·Lab 팔레트·검은 선. 생성: tools/mesa_pixel/). 3D 모델은 그림자만 드리운다.
var _mesa_meta := {}

func _setup_mesa_sprites() -> void:
	if level == null or level.level_id != "field" or "--mesa3d" in OS.get_cmdline_user_args():
		return
	if not "--oldmesa" in OS.get_cmdline_user_args():   # v75: 협곡과 같은 높이맵 지형 메사
		_setup_height_mesas()
		return
	if "--nomesa" in OS.get_cmdline_user_args():   # 비교 촬영용: 메사를 통째로 숨김
		for i in 9:
			var mp := level.get_node_or_null("Props/Stones/Mesa%d_0" % i) as Node3D
			if mp:
				mp.visible = false
		return
	if _mesa_meta.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string("res://sprites/props/mesas_atlas.json"))
		if d == null:
			return
		_mesa_meta = d.sprites
	var mat := _mesa_mat()
	for path in _mesa_meta:
		var prop := level.get_node_or_null(NodePath(path)) as BoxProp
		if prop == null:
			continue
		var spec: Dictionary = _mesa_meta[path]
		if prop.vox_model:
			_shadow_only(prop.vox_model)
		prop.prop_sprite = _prop_sprite(prop, mat, spec, prop.global_position + Vector3(float(spec.off[0]), 0, float(spec.off[1])))


## v75: 메사 9곳을 협곡과 같은 높이맵 지형(HeightTerrain + canyon_pixel 지층 셰이더)으로.
## 그림: maps/mesa<i>_height.png (초안 생성기 tools/gen_mesa_heightmaps.py, 그림판으로 고쳐도 됨), 자리: maps/mesas_height.json
## 원래 메사(스프라이트·3D 모델·상자 충돌)는 숨기고, 지형 안에 묻히는 둘레 돌은 숨긴다. --oldmesa 이면 v74까지의 스프라이트 메사.
func _setup_height_mesas() -> void:
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://maps/mesas_height.json"))
	if d == null:
		return
	var parent := level.get_node_or_null("Props/Stones") as Node3D
	var terrains: Array[HeightTerrain] = []
	for path in d:
		var prop := level.get_node_or_null(NodePath(path)) as BoxProp
		if prop == null:
			continue
		var spec: Dictionary = d[path]
		prop.visible = false
		for cs in prop.find_children("*", "CollisionShape3D", true, false):
			(cs as CollisionShape3D).disabled = true
		prop.remove_from_group("interactable")
		var t := HeightTerrain.new()
		t.name = "HeightMesa_" + String(prop.name)
		t.heightmap = load(spec.map)
		t.strata = load("res://maps/canyon_strata.png")
		t.x0 = float(spec.x0)
		t.z0 = float(spec.z0)
		t.px = float(spec.px)
		parent.add_child(t)
		t.build()
		terrains.append(t)
	# 메사 둘레 돌 중 지형 안(단 위·벽 속)에 묻히는 것은 숨긴다
	for n in parent.get_children():
		if not String(n.name).begins_with("MesaRock"):
			continue
		var p := (n as Node3D).global_position
		for t in terrains:
			if t.height_at(p.x, p.z) > 0.05:
				(n as Node3D).visible = false
				for cs in n.find_children("*", "CollisionShape3D", true, false):
					(cs as CollisionShape3D).disabled = true
				break


## v64: 협곡을 높이맵 지형으로 (maps/canyon_height.png 를 그림판으로 고치면 된다). --oldcanyon 이면 예전 복셀 협곡.
func _setup_height_canyon() -> void:
	if level == null or level.level_id != "field" or "--oldcanyon" in OS.get_cmdline_user_args():
		return
	var canyon := level.get_node_or_null("Props/Canyon") as Node3D
	if canyon == null:
		return
	for n in canyon.get_children():
		var nm := String(n.name)
		if nm.begins_with("Cliff_canyon"):
			(n as Node3D).visible = false
		elif nm.begins_with("West_L") or nm.begins_with("East_L"):
			for cs in n.find_children("*", "CollisionShape3D", true, false):
				(cs as CollisionShape3D).disabled = true
	var t := HeightTerrain.new()
	t.name = "HeightTerrain"
	t.heightmap = load("res://maps/canyon_height.png")
	t.strata = load("res://maps/canyon_strata.png")
	canyon.add_child(t)
	t.build()


## v63: 메사 재질. 색·법선 그림 + 팔레트 (해 방향 명암은 셰이더에서)
func _mesa_mat() -> ShaderMaterial:
	if _prop_mats.has("mesas_atlas"):
		return _prop_mats["mesas_atlas"]
	var tex: Texture2D = load("res://sprites/props/mesas_atlas.png")
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/mesa_sprite.gdshader")
	m.set_shader_parameter("atlas", tex)
	m.set_shader_parameter("normal_atlas", load("res://sprites/props/mesas_atlas_n.png"))
	m.set_shader_parameter("atlas_px", Vector2(tex.get_width(), tex.get_height()))
	m.set_shader_parameter("desat", 0.08)   # 색은 굽는 단계에서 이미 맵 톤으로 골랐다
	m.set_shader_parameter("value", 0.96)
	if "--nofine" in OS.get_cmdline_user_args():   # v73 비교 촬영용
		m.set_shader_parameter("detail_fine", 0.0)
	var pal: Image = (load("res://sprites/props/mesas_palette.png") as Texture2D).get_image()
	var labs := PackedVector3Array()
	var lins := PackedVector3Array()
	for x in pal.get_width():
		var c := pal.get_pixel(x, 0).srgb_to_linear()
		lins.append(Vector3(c.r, c.g, c.b))
		labs.append(_lin_to_lab(c))
	m.set_shader_parameter("pal_count", pal.get_width())
	m.set_shader_parameter("pal_lab", labs)
	m.set_shader_parameter("pal_lin", lins)
	_prop_mats["mesas_atlas"] = m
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


## 차양 밑 주유기: 해가 차양·건물에 막히면 그늘 (주인공과 같은 판정)
func _update_prop_shade(to_sun: Vector3, day: float, indoor: bool) -> void:
	RenderingServer.global_shader_parameter_set("prop_px", texel)
	RenderingServer.global_shader_parameter_set("prop_y_scale", 1.0 / cos(deg_to_rad(28.0)))
	var ts := to_sun if to_sun.y > 0.08 else Vector3(0.5, 1.2, -0.7).normalized()
	RenderingServer.global_shader_parameter_set("prop_to_sun", ts)
	var cov := GameState.clouds if (not indoor and day > 0.05 and cloud_caster and cloud_caster.visible) else 0.0
	RenderingServer.global_shader_parameter_set("prop_cloud", Vector4(GameState.cloud_offset.x, GameState.cloud_offset.y, cov, CLOUD_TILE_M))
	for pump in _pump_sprites:
		if not is_instance_valid(pump):
			continue
		var target := 0.0
		if day > 0.05 and to_sun.y > 0.02:
			target = _sun_blocked(pump.global_position, to_sun)
		var sh: float = _sprite_shade.get(pump, target)
		sh = move_toward(sh, target, get_process_delta_time() * 6.0)
		_sprite_shade[pump] = sh
		for spr in [pump.prop_sprite, pump.prop_sprite_burnt]:
			if is_instance_valid(spr):
				spr.set_instance_shader_parameter("shade", sh)


func _setup_bike_sprite() -> void:
	# v54: 사용자 요청으로 v51의 3D 오토바이(BIKE_MODEL)를 빼고 예전 스프라이트로 되돌림
	bike_sprite = null
	var bike := level.get_node_or_null("Props/PlayerBike") as Node3D
	if bike == null:
		return
	for n in bike.get_children():
		if n is BoxProp:
			n.shadow_mode = BoxProp.ShadowMode.SHADOWS_ONLY
			# 그림자 전용 박스는 렌더 레이어 2로만 옮긴다: 손전등은 이 레이어의 그림자를 안 받게 해서
			# 밤에 손전등을 비추면 스프라이트와 모양이 다른 긴 박스 그림자가 생기던 문제를 막는다.
			for mi in n.find_children("*", "MeshInstance3D", true, false):
				mi.layers = BIKE_SHADOW_LAYER   # 레이어 1을 빼야 손전등 마스크에서 빠진다
	# v76: 예전 오토바이 그림을 맨 앞 판으로, 같은 그림의 몸통(안장·연료통·엔진·가방·전조등)을 뒤로 BIKE_LAYERS장까지 쌓는다 (수직 스택). 바퀴는 2장으로 얇게.
	# k번째 장은 texel/sin(pitch)만큼씩 뒤에 놓여 화면에서 정확히 k픽셀 위로 보인다 → 윗면·반대쪽 가방·핸들이 보임.
	# 그림: tools/gen_bike_stack.py → sprites/bike/bike_stack.png. 예전 한 장짜리는 --oldbike.
	var old := "--oldbike" in OS.get_cmdline_user_args()
	var n_layers := 1 if old else BIKE_LAYERS
	var dz := texel / sin(deg_to_rad(camera_pitch))
	bike_layers.clear()
	for k in n_layers:
		var spr := Sprite3D.new()
		if old:
			spr.texture = BIKE_TEX
		else:
			spr.texture = BIKE_STACK_TEX
			spr.hframes = BIKE_LAYERS
			spr.frame = k
		spr.pixel_size = texel * BIKE_PX
		spr.offset = Vector2(-1, 26)         # 바퀴 아랫줄(64칸 중 58번째)이 바닥에 닿게
		spr.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		spr.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		spr.shaded = false
		spr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		level.add_child(spr)
		# 0번(카메라 쪽 옆면)이 예전 스프라이트 자리. 스택 전체 가운데가 오토바이 중심에 오게 앞으로 당긴다.
		var zc := 0.0 if old else dz * (BIKE_LAYERS - 1) * 0.5
		spr.global_position = Vector3(bike.global_position.x, 0.02, bike.global_position.z + zc - dz * k)
		bike_layers.append(spr)
	bike_sprite = bike_layers[0]
	# 손전등용 그림자: 오토바이 옆모습 그대로 세운 판(그림자 전용). 손전등 빛이 오토바이를
	# 그냥 통과해 뒤쪽 땅이 환하게 빛나던 문제를 막고, 그림자 모양도 스프라이트와 맞춘다.
	var caster := Sprite3D.new()
	caster.texture = BIKE_SHADOW_TEX
	caster.pixel_size = texel * BIKE_PX
	caster.offset = Vector2(-1, 26)
	caster.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	caster.double_sided = true
	caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	caster.scale = Vector3(1.0, 0.78, 1.0)   # 박스 오토바이 높이(약 1.1)에 맞춤
	level.add_child(caster)
	caster.global_position = Vector3(bike.global_position.x, 0.0, bike.global_position.z - 0.5)   # 스프라이트 바닥선과 그림자 시작점을 맞춤
	caster.layers = BIKE_FLASH_SHADOW_LAYER
	sun.shadow_caster_mask = 0xFFFFFFFF & ~BIKE_FLASH_SHADOW_LAYER
	moon.shadow_caster_mask = 0xFFFFFFFF & ~BIKE_FLASH_SHADOW_LAYER


## v76: v74에서 새로 그린 복셀 오토바이를 모텔 주차장에 세워 둔다 (주인공 오토바이와 같은 수직 스택).
## 그림: tools/gen_bike_parked.py → sprites/bike/bike_parked.png. 햇빛 그림자·충돌은 보이지 않는 상자 하나로.
func _setup_parked_bike() -> void:
	parked_bike_layers.clear()
	ride_bike = null
	if level.get_node_or_null("Props/Motel") == null:
		return
	if not "--noride" in OS.get_cmdline_user_args():
		ride_bike = RideBike.new()
		level.add_child(ride_bike)
		ride_bike.global_position = PARKED_BIKE_POS
		ride_bike.setup(self, player, texel * BIKE_PX, camera_pitch, BIKE_SHADOW_LAYER)
		return
	var dz := texel / sin(deg_to_rad(camera_pitch))
	var zc := dz * (PARKED_BIKE_LAYERS - 1) * 0.5
	for k in PARKED_BIKE_LAYERS:
		var spr := Sprite3D.new()
		spr.texture = PARKED_BIKE_TEX
		spr.hframes = PARKED_BIKE_LAYERS
		spr.frame = k
		spr.pixel_size = texel * BIKE_PX
		spr.offset = Vector2(-1, 26)
		spr.flip_h = true                   # 주인공 오토바이와 반대 방향으로 세움
		spr.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		spr.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		spr.shaded = false
		spr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		level.add_child(spr)
		spr.global_position = PARKED_BIKE_POS + Vector3(0, 0.02, zc - dz * k)
		parked_bike_layers.append(spr)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 1.1, 0.6)
	cs.shape = box
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.9, 0.75, 0.35)
	mi.mesh = bm
	mi.position = Vector3(0, 0.55, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	mi.layers = BIKE_SHADOW_LAYER
	body.add_child(mi)
	cs.position = Vector3(0, 0.55, 0)
	level.add_child(body)
	body.global_position = PARKED_BIKE_POS
	body.rotation_degrees.y = PARKED_BIKE_YAW


func _process(delta: float) -> void:
	_layout()
	_update_camera()
	_update_aim()
	_update_lighting()
	_update_cutaways()
	_update_interaction(delta)
	_update_hazards(delta)
	_update_cliff()
	_update_shooting(delta)
	_update_discovery()
	_hotkeys()


func _update_discovery() -> void:
	if level == null:
		return
	if level.is_interior:
		var names := {"motel_room": "폐모텔", "station_interior": "폐주유소", "camper_interior": "캠핑카", "store_interior": "길가 상가", "train_car": "탈선한 열차", "loco_cab": "탈선한 열차"}
		if names.has(level.level_id):
			GameState.discovered[names[level.level_id]] = true
		return
	var p := Vector2(player.global_position.x, player.global_position.z / 1.41421356)
	for lm in GameState.LANDMARKS:
		if p.distance_to(lm.pos) < lm.radius:
			GameState.discovered[lm.name] = true
	if not level.is_interior:
		hud.update_map_player(p, Vector2(player.facing.x, player.facing.z))


func _hotkeys() -> void:
	if Input.is_action_just_pressed("open_map") and not hud.window_open:
		if GameState.MAP_ITEM in GameState.inventory:
			hud.toggle_map()
		else:
			hud.toast("지도가 없다.")
	if Input.is_action_just_pressed("toggle_bag"):
		hud.toggle_bag()
	if Input.is_action_just_pressed("toggle_equip"):
		hud.toggle_equip()
	if Input.is_action_just_pressed("toggle_flashlight"):
		GameState.flashlight_on = not GameState.flashlight_on
	if Input.is_action_just_pressed("toggle_storm"):
		GameState.storm_target = 0.0 if GameState.storm_target > 0.5 else 1.0
	if Input.is_action_just_pressed("toggle_clouds"):
		GameState.set_clouds(GameState.clouds_target < 0.01)
		hud.toast("구름 낀 날씨" if GameState.clouds_target > 0.01 else "맑은 날씨")
	if Input.is_action_just_pressed("toggle_time"):
		GameState.time_running = not GameState.time_running


# ---------------- 화면 / 카메라 ----------------

func _layout() -> void:
	var win := get_viewport_rect().size
	pixel_scale = maxf(1.0, minf(win.x / LOW_RES.x, win.y / LOW_RES.y))
	if view.material:
		(view.material as ShaderMaterial).set_shader_parameter("scale", pixel_scale)
	var clip_size := Vector2(LOW_RES) * pixel_scale
	view_clip.position = ((win - clip_size) * 0.5).floor()
	clip_size = clip_size.floor()
	view_clip.size = clip_size
	view.size = Vector2(LOW_RES + Vector2i(MARGIN * 2, MARGIN * 2)) * pixel_scale


## 카메라를 저해상도 텍셀 격자에 스냅하고, 남는 소수점만큼 최종 화면을 밀어 부드럽게 스크롤한다.
const CAM_FOLLOW := 13.0     # 클수록 바짝 따라옴
const CAM_MAX_LAG := 0.45
var _cam_focus := Vector3.INF

func _update_camera() -> void:
	if perspective:
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		camera.fov = fov
		# 주인공 깊이에서 화면 높이가 직교 때와 같도록 거리 계산
		cam_dist = camera.size * 0.5 / tan(deg_to_rad(fov) * 0.5)
	else:
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam_dist = ORTHO_DIST
	camera.rotation_degrees = Vector3(-camera_pitch, 0, 0)
	player.set_camera_pitch(camera_pitch)
	var target := player.get_global_transform_interpolated().origin + Vector3(0, 0.7, 0)
	# v51: 마우스(조준) 쪽을 살짝 앞서 보여 준다 (최대 1.2칸)
	if level and not level.is_interior:
		var la: Vector3 = player.aim_point - player.global_position
		la.y = 0.0
		target += la.limit_length(8.0) * 0.15
	# v51: 빨리 움직이면 카메라가 아주 살짝 늦게 따라온다 (질주 때 최대 약 0.4칸 뒤처졌다 따라잡음)
	var dt := get_process_delta_time()
	if _cam_focus == Vector3.INF or _cam_focus.distance_to(target) > 3.0:
		_cam_focus = target   # 순간이동·레벨 이동은 바로
	else:
		_cam_focus = _cam_focus.lerp(target, 1.0 - exp(-CAM_FOLLOW * dt))
		var lag := _cam_focus - target
		if lag.length() > CAM_MAX_LAG:
			_cam_focus = target + lag.normalized() * CAM_MAX_LAG
	var focus := _cam_focus
	var b := camera.global_basis
	focus += b.y * (frame_offset if level == null or not level.is_interior else 0.5)  # 실내는 방이 화면 가운데 오도록
	var u := focus.dot(b.x)
	var v := focus.dot(b.y)
	var w := focus.dot(b.z)
	var us := roundf(u / texel) * texel
	var vs := roundf(v / texel) * texel
	camera.global_position = b.x * us + b.y * vs + b.z * (w + cam_dist)
	if _shake > 0.0:   # 폭발 흔들림
		camera.global_position += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * 0.25
		_shake = maxf(0.0, _shake - get_process_delta_time() * 1.5)
	var frac := Vector2((u - us) / texel, (v - vs) / texel)
	view.position = (Vector2(-MARGIN, -MARGIN) + Vector2(-frac.x, frac.y)) * pixel_scale
	view.position = view.position.round()
	storm_overlay.material.set_shader_parameter("cam_offset", Vector2(us / texel, -vs / texel))
	dust.global_position = focus
	var ca := camera.attributes as CameraAttributesPractical
	ca.dof_blur_far_enabled = blur_enabled
	ca.dof_blur_near_enabled = false
	ca.dof_blur_amount = blur_amount
	ca.dof_blur_far_distance = cam_dist + blur_focus_range
	ca.dof_blur_far_transition = 10.0
	ca.dof_blur_near_distance = maxf(1.0, cam_dist - blur_focus_range)
	ca.dof_blur_near_transition = 5.0


func _update_aim() -> void:
	if aim_override != null:
		player.aim_point = aim_override
		return
	var lp := (view_clip.get_local_mouse_position() - view.position) / pixel_scale
	var o := camera.project_ray_origin(lp)
	var n := camera.project_ray_normal(lp)
	var h := player.global_position.y + 0.9
	if absf(n.y) > 0.001:
		player.aim_point = o + n * ((h - o.y) / n.y)


## v77: 높이맵 지형(메사·협곡·균열)이 주인공을 가리면 셰이더가 주인공 둘레만 디더로 반투명하게 (hero_cut)
var _terrain_cut := 0.0

func _update_terrain_cut() -> void:
	var blocked := false
	if player and level and level.level_id == "field" and not "--nocut" in OS.get_cmdline_user_args():
		var space := player.get_world_3d().direct_space_state
		for hgt in [0.3, 1.1, 2.1]:
			var p := player.global_position + Vector3(0, hgt, 0)
			var to_cam := camera.global_basis.z if not perspective else (camera.global_position - p).normalized()
			var q := PhysicsRayQueryParameters3D.create(p, p + to_cam * 40.0)
			q.exclude = [player.get_rid()]
			var hit := space.intersect_ray(q)
			if hit and hit.collider is HeightTerrain:
				blocked = true
				break
	_terrain_cut = move_toward(_terrain_cut, 1.0 if blocked else 0.0, get_process_delta_time() * 4.0)
	var c := player.global_position + Vector3(0, 1.0, 0) if player else Vector3(0, -100, 0)
	RenderingServer.global_shader_parameter_set("hero_cut", Vector4(c.x, c.y, c.z, _terrain_cut))


func _update_cutaways() -> void:
	var on_low := false
	for n in get_tree().get_nodes_in_group("walkthrough"):
		var bp := n as BoxProp
		if absf(bp.global_position.x - player.global_position.x) > 4.0 or absf(bp.global_position.z - player.global_position.z) > 4.0:
			continue
		if bp.edge_distance(player.global_position) < 0.25:
			on_low = true
			break
	player.set_on_low_prop(on_low)
	# 예전엔 머리(0.9m) 한 점만 봐서, 스프라이트 윗부분(약 2m)이 차양 지붕에 가려도 반투명이 안 됐다.
	var base := player.global_position
	for n in get_tree().get_nodes_in_group("cutaway"):
		var hide := false
		for hgt in [0.3, 1.1, 2.1]:   # 발·몸·머리끝 중 하나라도 가리면 반투명
			var p := base + Vector3(0, hgt, 0)
			var to_cam := camera.global_basis.z if not perspective else (camera.global_position - p).normalized()
			n.update_cutaway(p, to_cam)
			if n.is_hiding():
				hide = true
				break
		n.set_hiding(hide)
	_update_terrain_cut()
	_update_label_fades()


## v52 QA: 표지판 글자(Label3D)가 판자(BoxProp)의 형제 노드라서 판자가 반투명해져도 글자는 그대로 찍혔다.
## 레벨을 불러올 때 글자마다 그 글자를 품은 가림(cutaway) 소품을 찾아 두고, 소품의 투명도를 그대로 따라가게 한다.
var _label_links: Array = []   # [Label3D, BoxProp, 원래 알파]

func _link_labels() -> void:
	_label_links.clear()
	var props: Array = []
	for n in level.find_children("*", "StaticBody3D", true, false):
		if n is BoxProp and n.cutaway:
			props.append(n)
	for lb in level.find_children("*", "Label3D", true, false):
		if lb.get_parent() is BoxProp:
			continue   # 소품 자식은 box_prop.gd가 직접 페이드
		for bp in props:
			var a: Vector3 = bp.to_local(lb.global_position)
			var box := AABB(Vector3(-bp.size.x * 0.5, 0.0, -bp.size.z * 0.5), bp.size).grow(0.3)
			if box.has_point(a):
				_label_links.append([lb, bp, lb.modulate.a])
				break


func _update_label_fades() -> void:
	for l in _label_links:
		if not is_instance_valid(l[0]) or not is_instance_valid(l[1]):
			continue
		var a: float = l[1]._alpha
		l[0].modulate.a = l[2] * a
		l[0].outline_modulate.a = a


# ---------------- 조명 / 날씨 ----------------

func _update_lighting() -> void:
	var h := GameState.hour
	var storm := GameState.storm
	var indoor := level != null and level.is_interior
	var ang := PI * (h - 6.0) / 12.0       # 6시 해 뜸, 18시 해 짐
	var s := sin(ang)
	var day := smoothstep(-0.05, 0.12, s)
	var elev := clampf(s, 0.0, 1.0)

	# '보기 좋은 궤적': 해는 항상 화면 뒤쪽(-Z)에서 비춰서 그림자가 아래·옆으로 뻗는다.
	var to_sun := Vector3(cos(ang), elev * 1.7 + 0.14, -0.6).normalized()
	sun.global_basis = Basis.looking_at(-to_sun, Vector3.UP)
	sun.light_color = Color(1.0, 0.6, 0.36).lerp(Color(1.0, 0.95, 0.84), smoothstep(0.0, 0.6, elev))
	sun.light_energy = day * (0.85 + 0.35 * elev) * (1.0 - 0.6 * storm) * (1.0 - 0.08 * GameState.clouds)
	sun.visible = sun.light_energy > 0.01

	moon.global_basis = Basis.looking_at(-Vector3(0.5, 1.2, -0.7).normalized(), Vector3.UP)
	moon.light_energy = (1.0 - day) * 0.04 * (1.0 - 0.5 * storm)
	moon.visible = moon.light_energy > 0.01

	var env := world_env.environment
	var t := h / 24.0
	var amb := _ambient_grad.sample(t).lerp(SAND * (0.2 + 0.55 * day), storm * 0.6)
	env.ambient_light_color = amb
	env.ambient_light_energy = level.ambient_scale if level else 1.0
	env.background_color = Color.BLACK if indoor else _sky_grad.sample(t)

	# 낮엔 하늘색이 섞인 밝은 모래빛 공기, 밤엔 어둠 속으로 사라짐
	var fog_col := Color(0.0, 0.0, 0.0).lerp(_sky_grad.sample(t).lerp(Color(0.92, 0.82, 0.68), 0.6), day)
	player.night_aura.light_energy = (1.0 - day) * 1.6
	# 스프라이트 밝기: 낮엔 햇빛 색, 밤엔 어둡게(주변 빛 정도), 실내는 조금 어둡게
	if player.sprite:
		# v54: 캐릭터 톤을 맵 조명에 맞춘다. 예전엔 밝기 한 숫자 × 햇빛 색이라 해 질 녘 보랏빛·밤 불빛 색을 못 받았고
		# 차양·건물 그늘에 들어가도 그대로 밝았다. 이제 땅과 같은 식으로: 환경광 색 + 햇빛(그늘이면 거의 빠짐) + 밤 주변 빛.
		var tint := _sprite_light(player.global_position, amb, day, storm, indoor, "player")
		player.sprite.modulate = Color(tint.r, tint.g, tint.b, 1.0)
		var ldir := to_sun
		var shade := lerpf(0.95, 0.75, elev) * day * (1.0 - 0.6 * storm)
		if indoor:
			ldir = Vector3(0.35, 1.0, 0.5).normalized()
			shade = 0.5
		elif day < 0.5:
			ldir = Vector3(0.5, 1.2, -0.7).normalized()
			shade = lerpf(0.45, shade, day * 2.0)
		RenderingServer.global_shader_parameter_set("sprite_light_dir", ldir)
		RenderingServer.global_shader_parameter_set("sprite_shade", shade if sprite_shading else 0.0)
		player.set_tint(player.sprite.modulate)
		for c in get_tree().get_nodes_in_group("coyote"):
			c.set_tint(_sprite_light(c.global_position, amb, day, storm, indoor, c))
			c.setup_view(texel, 1.0 / cos(deg_to_rad(camera_pitch)))
		player.indoor = indoor
		if is_instance_valid(bike_sprite):
			var bm := _sprite_light(bike_sprite.global_position, amb, day, storm, indoor, "bike")
			for l in bike_layers:
				l.modulate = bm
		for tr in [drive_truck, depot_truck]:
			if is_instance_valid(tr):
				tr.set_night(1.0 - day)
		if is_instance_valid(ride_bike):
			ride_bike.set_tint(_sprite_light(ride_bike.global_position, amb, day, storm, indoor, "ride_bike"))
		if not parked_bike_layers.is_empty():
			var pm := _sprite_light(PARKED_BIKE_POS, amb, day, storm, indoor, "parked_bike")
			for l in parked_bike_layers:
				l.modulate = pm
	_update_prop_shade(sun.global_basis.z, day, indoor)
	player.night_aura.visible = day < 0.99
	# 실내: 볼류메트릭 포그로 창문 빛줄기(갓 레이)를 만든다
	# 볼류메트릭 포그: 전역 밀도는 0, FogVolume(실내 방, 오아시스 물안개)에만 안개가 생긴다
	env.volumetric_fog_enabled = volumetric_rays
	env.volumetric_fog_density = 0.0
	env.volumetric_fog_albedo = Color(1, 0.95, 0.85)
	env.volumetric_fog_length = 80.0
	# 물 반사(SSR)는 필드에서만
	env.ssr_enabled = not indoor
	if indoor:
		env.volumetric_fog_density = 0.0  # 실내 씬의 FogVolume(방 크기)에만 안개를 둔다
		env.volumetric_fog_albedo = Color(1, 0.95, 0.85)
		env.volumetric_fog_ambient_inject = 0.0
		env.volumetric_fog_length = 80.0
		env.volumetric_fog_detail_spread = 1.0
		env.fog_enabled = false
	else:
		env.fog_enabled = depth_fog_enabled or storm > 0.01
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_light_color = fog_col.lerp(SAND * (0.2 + 0.8 * day), storm)
		env.fog_depth_curve = fog_curve
		var strength := fog_strength if depth_fog_enabled else 0.0
		env.fog_depth_begin = cam_dist + lerpf(fog_start, -14.0, storm)
		env.fog_depth_end = cam_dist + lerpf(fog_end, 12.0, storm)
		env.fog_density = lerpf(strength, 0.85, storm)

	_update_clouds(to_sun, day, storm, indoor)

	var mat := storm_overlay.material as ShaderMaterial
	mat.set_shader_parameter("intensity", storm * (0.04 if indoor else 0.38))
	mat.set_shader_parameter("brightness", 0.2 + 0.8 * day)
	dust.emitting = storm > 0.15 and not indoor
	motes.emitting = indoor
	(dust.mesh.surface_get_material(0) as StandardMaterial3D).albedo_color = SAND * (0.3 + 0.7 * day)


## 스프라이트가 받는 빛 색: 환경광 + 햇빛 × (그늘 아님) + 밤 주변 빛/손전등. 한낮 양지에서 약 (1.0, 0.97, 0.88).
const SPRITE_AMB_K := 0.75
const SPRITE_SUN_K := 0.55
var _sprite_shade := {}      # 대상 -> 그늘 정도(부드럽게)
var _shadow_props: Array = []  # [BoxProp, 위치] 그림자를 드리우는 소품 (레벨 불러올 때 모음)

func _collect_shadow_props() -> void:
	_shadow_props.clear()
	_sprite_shade.clear()
	for n in level.find_children("*", "StaticBody3D", true, false):
		if n is BoxProp and n.shadow_mode != BoxProp.ShadowMode.NO_SHADOW:
			_shadow_props.append(n)


var _near_props: Array = []
var _near_frame := -1

## 주인공 근처(40m) 소품만 프레임마다 한 번 추린다
func _near_shadow_props() -> Array:
	var f := Engine.get_process_frames()
	if f != _near_frame:
		_near_frame = f
		_near_props.clear()
		var pp := player.global_position
		for bp in _shadow_props:
			if is_instance_valid(bp):
				var d: Vector3 = bp.global_position - pp
				if absf(d.x) < 40.0 + bp.size.x and absf(d.z) < 40.0 + bp.size.z:
					_near_props.append(bp)
	return _near_props


## 위치 p(발)에서 해 쪽으로 쏜 선이 소품에 막히면 그늘. 몸 가운데(0.9m)와 머리(1.7m) 두 점의 평균.
func _sun_blocked(p: Vector3, to_sun: Vector3) -> float:
	var hit := 0.0
	for hgt in [0.9, 1.7]:
		var a := p + Vector3(0, hgt, 0)
		var b := a + to_sun * 30.0
		for bp in _near_shadow_props():
			var d: Vector3 = bp.global_position - a
			if absf(d.x) > 26.0 + bp.size.x or absf(d.z) > 26.0 + bp.size.z:
				continue
			var la: Vector3 = bp.to_local(a)
			var lb: Vector3 = bp.to_local(b)
			var box := AABB(Vector3(-bp.size.x * 0.5, 0.0, -bp.size.z * 0.5), bp.size)
			if box.has_point(la):
				continue   # 자기가 안에 서 있는 판(바닥 등)은 제외
			if box.intersects_segment(la, lb) != null:
				hit += 0.5
				break
	return hit


func _sprite_light(p: Vector3, amb: Color, day: float, storm: float, indoor: bool, key) -> Color:
	if indoor:
		var li := Color(1.0, 0.95, 0.88) * 0.82
		return li
	var to_sun := sun.global_basis.z   # 해는 -to_sun 쪽을 본다 (Basis.looking_at)
	var near_player := p.distance_to(player.global_position) < 24.0
	var target := _sun_blocked(p, to_sun) if day > 0.05 and to_sun.y > 0.02 and near_player else 0.0
	if day > 0.05 and to_sun.y > 0.02:
		target = maxf(target, cloud_at_point(p + Vector3(0, 1.0, 0), to_sun))   # 구름 그늘도 같은 그늘
	var sh: float = _sprite_shade.get(key, target)
	sh = move_toward(sh, target, get_process_delta_time() * 6.0)
	_sprite_shade[key] = sh
	var sun_c := sun.light_color * (sun.light_energy if sun.visible else 0.0)
	var c := amb * SPRITE_AMB_K + sun_c * SPRITE_SUN_K * (1.0 - 0.85 * sh)
	# 밤: 주인공 주변 빛(따뜻한 색)과 손전등이 비추는 만큼
	var night := 1.0 - day
	var aura: Color = player.night_aura.light_color
	c += aura * (0.42 * night)
	if GameState.flashlight_on:
		c += aura * (0.18 * night)
	c *= (1.0 - 0.2 * storm)
	return Color(c.r, c.g, c.b, 1.0)


func _update_clouds(to_sun: Vector3, day: float, storm: float, indoor: bool) -> void:
	var cl := GameState.clouds
	# 화면 패스(cloud_shadow.gdshader)는 이제 낭떠러지 깊이 음영만. 구름 그늘은 cloud_caster가 진짜 그림자로.
	cloud_quad.visible = not indoor
	GameState.under_cloud = 0.0
	cloud_caster.visible = not indoor and cl > 0.01
	if not cloud_quad.visible:
		return
	var m := cloud_quad.material_override as ShaderMaterial
	m.set_shader_parameter("abyss", abyss_strength)
	m.set_shader_parameter("strength", 0.0)
	m.set_shader_parameter("px_size", Vector2(texel, texel / sin(deg_to_rad(camera_pitch))))
	if not cloud_caster.visible:
		return
	# 판은 주인공 위, 해 쪽으로 밀어 둔다 (그림자가 화면 쪽 땅에 떨어지게)
	var ts := to_sun if to_sun.y > 0.08 else Vector3(0.5, 1.2, -0.7).normalized()   # 밤엔 달 방향
	var c := _cloud_plane_xz(player.global_position, ts)
	cloud_caster.global_position = Vector3(c.x, CLOUD_H, c.y)
	var cm := cloud_caster.material_override as ShaderMaterial
	cm.set_shader_parameter("coverage", cl)
	cm.set_shader_parameter("offset", GameState.cloud_offset)
	if day > 0.05:
		GameState.under_cloud = cloud_at_point(player.global_position, ts)


## 땅의 점 p가 구름 그늘 속이면 1 (셰이더와 같은 노이즈·문턱)
func cloud_at_point(p: Vector3, to_sun: Vector3) -> float:
	if GameState.clouds <= 0.01:
		return 0.0
	return cloud_at(_cloud_plane_xz(p, to_sun))


# ---------------- 상호작용 ----------------

func _update_interaction(delta: float) -> void:
	player.frozen = busy or hud.window_open or hud.map_open or hud.reader_open or (is_instance_valid(ride_bike) and ride_bike.busy()) or (is_instance_valid(drive_truck) and drive_truck.driving())
	var truck_label := drive_truck.update(delta) if is_instance_valid(drive_truck) else ""
	if is_instance_valid(depot_truck):
		depot_truck.update(delta)
	var ride_label := ride_bike.update(delta) if is_instance_valid(ride_bike) else ""
	player.searching = hud.window_open   # 조사 창이 열려 있는 동안 쪼그려 앉아 뒤진다
	if hud.reader_open:
		if Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("ui_cancel"):
			hud.close_reader()
		return
	if hud.window_open:
		if Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("ui_cancel"):
			hud.close_search()
			hold_armed = false
		return
	if busy:
		return
	# v86: 픽업트럭 타기/내리기. 운전하는 동안은 다른 조사·문을 막는다
	if is_instance_valid(drive_truck) and (truck_label != "" or drive_truck.driving()) and not (is_instance_valid(ride_bike) and ride_bike.riding()):
		target = null
		hud.set_prompt(truck_label, 0.0)
		hold_time = 0.0
		if truck_label != "" and Input.is_action_just_pressed("interact"):
			drive_truck.interact()
		return
	# v79: 오토바이 타기/내리기. 타고 있는 동안은 다른 조사·문을 막는다 (내려서)
	if is_instance_valid(ride_bike) and (ride_label != "" or ride_bike.riding()):
		target = null
		hud.set_prompt(ride_label, 0.0)
		hold_time = 0.0
		if ride_label != "" and Input.is_action_just_pressed("interact"):
			ride_bike.interact()
		return

	target = _find_target()
	if target == null:
		hud.set_prompt("", 0.0)
		hold_time = 0.0
		return

	# 나갈 때도 들어올 때처럼 문 앞에서 E로 문을 열어야 한다 (예전엔 매트 위로 걸으면 자동으로 나갔다)
	if Input.is_action_just_pressed("interact"):
		# E 한 번 누르면 바로 조사/이동 (길게 누를 필요 없음)
		if target.kind == BoxProp.Kind.DOOR:
			_use_door(target)
		elif target.kind == BoxProp.Kind.SWITCH:
			_toggle_power(target)
		elif target.special != "":
			_do_special(target)
		elif target.requires_flag != "" and not GameState.flags.get(target.requires_flag, false):
			hud.toast(target.locked_text)
		else:
			_open_search(target)
		return
	if hold_armed and target.special == "" and target.requires_flag == "" and Input.is_action_pressed("interact"):
		hold_time += delta
		if hold_time >= HOLD_NEEDED:
			hold_time = 0.0
			hold_armed = false
			_open_search(target)
			return
	else:
		hold_time = 0.0
		hold_armed = false
	var label := target.display_name if target.kind == BoxProp.Kind.DOOR else "조사: " + target.display_name
	if target.kind == BoxProp.Kind.SWITCH:
		label = target.display_name + (" 끄기" if GameState.power.get(target.power_id, false) else " 켜기")
	elif target.special != "":
		label = target.display_name
	elif target.requires_flag != "" and not GameState.flags.get(target.requires_flag, false):
		label += " (잠김)"
	hud.set_prompt("[E] " + label, hold_time / HOLD_NEEDED)


func _find_target() -> BoxProp:
	var best: BoxProp = null
	var best_score := INF
	var p := player.global_position
	for n in get_tree().get_nodes_in_group("interactable"):
		var prop := n as BoxProp
		if prop == null or not level.is_ancestor_of(prop):
			continue
		var d := prop.edge_distance(p)
		if d > prop.interact_radius:
			continue
		var dir := prop.closest_point(p) - p
		dir.y = 0.0
		var facing_dot: float = 1.0 if dir.length() < 0.05 else player.facing.dot(dir.normalized())
		var score: float = d - facing_dot * 0.8  # 가까울수록, 시선 방향에 있을수록 우선
		if score < best_score:
			best_score = score
			best = prop
	return best


func _open_search(prop: BoxProp) -> void:
	_search_key = _loot_key(prop)
	prop.set_opened(true, true)
	Sfx.play("search_open")
	var items := GameState.get_loot(_search_key, prop.loot)
	hud.open_search(prop.display_name, items)
	hud.set_prompt("", 0.0)


func _loot_key(prop: Node) -> String:
	return "%s/%s" % [GameState.current_level, level.get_path_to(prop)]


func _on_take(index: int) -> void:
	var item: String = GameState.looted[_search_key][index]
	GameState.take_item(_search_key, index)
	Sfx.play("pickup")
	hud.refresh_search(GameState.looted[_search_key])
	_after_take(item)


## 처음 줍는 읽을거리는 바로 펼쳐 본다. 배터리는 무겁다는 안내.
func _after_take(item: String) -> void:
	if GameState.is_readable(item):
		var f: String = GameState.READABLE[item][2]
		if f != "" and not GameState.flags.get(f, false):
			hud.read(item)
	if item == GameState.BATTERY:
		hud.toast("묵직하다. 이걸 들고는 달릴 수 없다.")


func _on_take_all() -> void:
	if not GameState.looted.has(_search_key):
		return
	var got: PackedStringArray = GameState.looted[_search_key].duplicate()
	if got.size() > 0:
		Sfx.play("pickup")
	while GameState.looted[_search_key].size() > 0:
		GameState.take_item(_search_key, 0)
	hud.refresh_search(GameState.looted[_search_key])
	for item in got:
		_after_take(item)


var _hazard_cd := 0.0
## 낭떠러지(필드 x 80~116 균열)와 그 위 철교(z = -19칸). gen_levels.py의 CX0/CX1/RZ와 같아야 한다.
const CHASM_X := Vector2(80.0, 116.0)
const BRIDGE_Z := -19.0
const BRIDGE_HALF := 1.2
var _edge_warned := false
var _fell := false


## 균열 위에 발을 디디면(철교 위가 아니면) 떨어져 죽는다
func _update_cliff() -> void:
	if busy or level == null or level.is_interior:
		return
	var p := player.global_position
	var tz := p.z / 1.41421356
	var on_bridge := absf(tz - BRIDGE_Z) < BRIDGE_HALF
	var inside := _over_chasm(p.x, p.z)
	if inside and not on_bridge:
		_fall()
		return
	var near := false
	if not on_bridge:
		for o in [Vector2(1.2, 0), Vector2(-1.2, 0), Vector2(0, 1.2), Vector2(0, -1.2)]:
			if _over_chasm(p.x + o.x, p.z + o.y):
				near = true
				break
	if near and not _edge_warned:
		hud.toast("발밑이 까마득하다...")
	_edge_warned = near


func _fall() -> void:
	busy = true
	player.frozen = true
	hud.close_search()
	var start := player.global_position
	var tw := create_tween()
	tw.tween_method(func(t: float):
		player.global_position = start + Vector3(0, -t * t * 22.0, 0), 0.0, 1.0, 0.9)
	_shake = 0.4
	await get_tree().create_timer(0.45).timeout
	await hud.fade_to(1.0, 0.45)
	busy = false
	_fell = true
	GameState.damage(1000.0, "낙사")   # collapsed 신호 → 오토바이 옆에서 깨어남


var _fire_cd := 0.0
var _shake := 0.0
const GUN_RANGE := 10.0
const EXPLOSION := preload("res://scripts/explosion.gd")


## 산탄총: 마우스 좌클릭으로 마우스 방향에 쏜다. R로 장전 (가방의 산탄 사용).
func _update_shooting(delta: float) -> void:
	_fire_cd = maxf(0.0, _fire_cd - delta)
	# 총 스프라이트 각도: 화면에서 가슴 → 마우스 조준점
	var a := camera.unproject_position(player.global_position + Vector3(0, 1.0, 0))
	var b := camera.unproject_position(player.aim_point)
	if a.distance_to(b) > 2.0:
		player.set_gun_angle((b - a).angle())
	if busy or hud.window_open or hud.map_open or GameState.equipped.weapon != "산탄총":
		return
	if Input.is_action_just_pressed("reload"):
		reload_shotgun()
		return
	if not Input.is_action_just_pressed("fire") or _fire_cd > 0.0 or player.riding:
		return
	# 버튼·슬라이더 같은 UI를 누른 클릭은 사격으로 치지 않는다
	var hov := get_viewport().gui_get_hovered_control()
	if hov is BaseButton or hov is Range or (hov and hov.get_parent() is BaseButton):
		return
	if GameState.ammo <= 0:
		Sfx.play("gun_empty")
		hud.toast("찰칵. 비었다. R로 장전." if GameState.spare_shells() > 0 else "찰칵. 탄이 없다.")
		_fire_cd = 0.4
		return
	fire_shotgun()


func reload_shotgun() -> void:
	var need: int = GameState.MAG - GameState.ammo
	if need <= 0:
		hud.toast("이미 가득 장전돼 있다.")
		return
	if GameState.spare_shells() <= 0:
		hud.toast("남은 산탄이 없다.")
		return
	while need > 0 and GameState.spare_shells() > 0:
		if GameState.loose_shells <= 0:
			GameState.inventory.remove_at(GameState.inventory.find("산탄 (4발)"))
			GameState.loose_shells += 4
		var n: int = mini(need, GameState.loose_shells)
		GameState.loose_shells -= n
		GameState.ammo += n
		need -= n
	_fire_cd = 1.0   # 장전 동작 시간
	Sfx.play("shotgun_pump")
	hud.toast("철컥. %d발 장전." % GameState.ammo)


func fire_shotgun() -> void:
	GameState.ammo -= 1
	Sfx.play("shotgun", 0.0, 0.04)
	_fire_cd = 0.9
	_shake = maxf(_shake, 0.3)
	var aim: Vector3 = player.aim_dir()
	var origin: Vector3 = player.global_position + Vector3(0, 0.95, 0) + aim * 0.8   # 총 든 몸 그림의 총구 끝
	var space := player.get_world_3d().direct_space_state
	var hit_prop: BoxProp = null
	var pellets: Array = []
	var hits := {}   # 코요테 -> 맞은 알갱이 수
	for k in 6:
		var dir: Vector3 = aim.rotated(Vector3.UP, deg_to_rad(randf_range(-9.0, 9.0)))
		# 판정은 가슴에서 시작 (총구보다 가까이 붙은 코요테도 맞게), 그림은 총구에서
		var chest: Vector3 = player.global_position + Vector3(0, 0.95, 0)
		var q := PhysicsRayQueryParameters3D.create(chest, chest + dir * (GUN_RANGE + 0.8))
		q.exclude = [player.get_rid()]
		var r := space.intersect_ray(q)
		var end: Vector3 = r.position if r else origin + dir * GUN_RANGE
		var kind := "none"
		if r:
			kind = "coyote" if r.collider.is_in_group("coyote") else "prop"
		pellets.append([origin, end, kind])
		if r and r.collider is BoxProp and (r.collider as BoxProp).explosive and hit_prop == null:
			hit_prop = r.collider
		if r and r.collider.is_in_group("coyote"):
			hits[r.collider] = hits.get(r.collider, 0) + 1
	player.kick()
	_muzzle_fx(origin, pellets)
	_eject_shell(aim)
	for c in hits:
		c.hit(hits[c], aim)
	for c in get_tree().get_nodes_in_group("coyote"):   # v79: 빗나가도 총소리에 놀라 달아난다
		c.hear_shot(player.global_position)
	if hit_prop:
		explode(hit_prop)


## 빈 탄피: 총 옆으로 튀어 올랐다가 바닥에 떨어져 잠시 남는다
func _eject_shell(aim: Vector3) -> void:
	var mi := Sprite3D.new()   # 도트 탄피: 날아가며 4장으로 돌고, 바닥에선 눕는다
	mi.texture = SHELL_TEX
	mi.hframes = 4
	mi.pixel_size = texel
	mi.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	mi.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	mi.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	level.add_child(mi)
	var side := aim.cross(Vector3.UP).normalized() * (1.0 if randf() < 0.5 else -1.0)
	var start := player.global_position + Vector3(0, 0.9, 0) + aim * 0.2
	var land := start + side * randf_range(0.5, 0.8) - aim * 0.3
	land.y = 0.06
	mi.global_position = start
	var rest := 0 if randf() < 0.5 else 2
	var tw := create_tween()
	tw.tween_method(func(t: float):
		var p := start.lerp(land, t)
		p.y = lerpf(start.y, land.y, t) + sin(t * PI) * 0.45
		mi.global_position = p
		mi.frame = rest if t >= 1.0 else int(t * 14.0) % 4, 0.0, 1.0, 0.45)
	tw.tween_interval(3.0)
	tw.tween_callback(mi.queue_free)


const MUZZLE_TEX := preload("res://sprites/fx/muzzle_sheet.png")       # 64×32 칸 3×2, 5장 20fps, 칸 왼쪽(3, 16)이 총구
const IMPACT_TEX := preload("res://sprites/fx/impact_sand_sheet.png")  # 16×16 칸 3×2, 6장 12fps, 발밑(8, 12)
const HIT_TEX := preload("res://sprites/fx/hit_flesh_sheet.png")       # 24×24 칸 3×2, 5장 16fps
const SHELL_TEX := preload("res://sprites/fx/shell_sheet.png")         # 8×8 칸 4장: 돌아가는 탄피
const TRACER_COL := Color(1.0, 0.82, 0.3)
const IMPACT_TINT := Color(0.62, 0.46, 0.3)   # 모래 위 탄착: 밝은 모래 위에서도 보이게 짙은 흙색으로

## 사격 연출: 도트 총구 화염(조준 방향으로 돌림) + 섬광 빛 + 알갱이 궤적(1도트 굵기 빛줄기) + 탄착 모래·피격 불꽃
func _muzzle_fx(origin: Vector3, pellets: Array) -> void:
	var fx := Node3D.new()
	level.add_child(fx)
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.8, 0.5)
	flash.light_energy = 4.0
	flash.omni_range = 4.0
	fx.add_child(flash)
	flash.global_position = origin
	# 총구 화염: 카메라를 향한 판을 화면 속 조준 각도로 돌린다
	var aim: Vector3 = player.aim_dir()
	var a2 := camera.unproject_position(origin)
	var b2 := camera.unproject_position(origin + aim)
	var ang := (b2 - a2).angle()
	var mz := PixelFx.spawn(level, MUZZLE_TEX, 3, 2, 5, 20.0, origin, 1.0, false)
	var bas := camera.global_transform.basis * Basis(Vector3(0, 0, 1), -ang)
	mz.global_transform.basis = bas
	mz.global_position = origin + bas.x.normalized() * 29.0 * mz.pixel_size + camera.global_transform.basis.z * 0.3
	# 알갱이 궤적: 짧은 빛줄기가 총구에서 날아가 탄착점에서 사라진다
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = TRACER_COL
	var streaks: Array = []
	for pe in pellets:
		var a: Vector3 = pe[0]
		var b: Vector3 = pe[1]
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(texel * 1.5, texel * 1.5, minf(1.6, a.distance_to(b)))
		bm.material = m
		mi.mesh = bm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fx.add_child(mi)
		streaks.append([mi, a, b])
	var travel := 0.07
	var t := 0.0
	while t < travel:
		if not is_instance_valid(fx):
			return
		for st in streaks:
			var mi: MeshInstance3D = st[0]
			var a: Vector3 = st[1]
			var b: Vector3 = st[2]
			var head := a.lerp(b, minf(1.0, t / travel))
			var tail := a.lerp(b, maxf(0.0, t / travel - 1.6 / maxf(a.distance_to(b), 0.01)))
			mi.global_position = (head + tail) * 0.5
			if head.distance_to(tail) > 0.01:
				mi.look_at(head, Vector3.UP)
		await get_tree().process_frame
		t += get_process_delta_time()
	fx.queue_free()
	if not is_instance_valid(level):
		return
	for pe in pellets:
		var end: Vector3 = pe[1]
		match pe[2]:
			"coyote":
				PixelFx.spawn(level, HIT_TEX, 3, 2, 5, 16.0, end)
			"prop":
				PixelFx.spawn(level, IMPACT_TEX, 3, 2, 6, 12.0, end, 2.0).modulate = IMPACT_TINT
			_:   # 허공 → 모래에 박힘
				PixelFx.spawn(level, IMPACT_TEX, 3, 2, 6, 12.0, Vector3(end.x, 0.22, end.z), 2.0).modulate = IMPACT_TINT


## 주유기 폭발: 주변 폭발물은 잠시 뒤 연쇄 폭발, 가까우면 플레이어도 다친다
func explode(prop: BoxProp) -> void:
	if prop.exploded:
		return
	var pos := prop.global_position
	GameState.exploded[_loot_key(prop)] = true
	prop.blow_up()
	var ex := Node3D.new()
	ex.set_script(EXPLOSION)
	level.add_child(ex)
	ex.global_position = pos
	_shake = 1.0
	Sfx.play_at("explosion", pos, 4.0)
	var d := player.global_position.distance_to(pos)
	if d < 4.0:
		GameState.damage(lerpf(35.0, 5.0, d / 4.0), "폭발")
		var away := player.global_position - pos
		away.y = 0.0
		if away.length() > 0.01:
			player.move_and_collide(away.normalized() * 0.6)
	for n in get_tree().get_nodes_in_group("explosive"):
		var other := n as BoxProp
		if other and other != prop and other.global_position.distance_to(pos) < 4.5:
			get_tree().create_timer(0.35).timeout.connect(func(): if is_instance_valid(other): explode(other))

## 선인장 같은 위험물에 닿으면 데미지 + 살짝 튕겨남 (1초에 한 번)
func _update_hazards(delta: float) -> void:
	_hazard_cd = maxf(0.0, _hazard_cd - delta)
	if _hazard_cd > 0.0 or busy or level == null:
		return
	var p := player.global_position
	for n in get_tree().get_nodes_in_group("hazard"):
		var prop := n as BoxProp
		if prop == null or not level.is_ancestor_of(prop):
			continue
		if prop.edge_distance(p) < 0.36:   # 캡슐 반지름 0.3 + 여유
			GameState.damage(prop.hazard_damage, "선인장 가시")
			var away := p - prop.global_position
			away.y = 0.0
			player.move_and_collide(away.normalized() * 0.35 if away.length() > 0.01 else Vector3(0, 0, 0.35))   # 벽을 뚫지 않게
			hud.toast("아야! 선인장 가시에 찔렸다.")
			_hazard_cd = 1.0
			return


func _toggle_power(prop: BoxProp) -> void:
	var on: bool = not GameState.power.get(prop.power_id, false)
	GameState.power[prop.power_id] = on
	hud.toast("털털털... 발전기가 돌아간다. 불이 들어왔다." if on else "발전기를 껐다.")


## 체력이 바닥나면: 암전 후 오토바이 옆에서 깨어난다 (프로토타입용 처리)
func _on_collapsed() -> void:
	if busy:
		return
	busy = true
	hud.close_search()
	await hud.fade_to(1.0, 0.8)
	GameState.health = 40.0
	GameState.water = maxf(GameState.water, 35.0)
	GameState.food = maxf(GameState.food, 35.0)
	GameState.stamina = 100.0
	# 들고 있던 배터리는 캠핑카 바닥 수납칸으로 돌아간다 (다시 옮겨야 하는 벌)
	var lost_battery := GameState.carrying_battery()
	while GameState.carrying_battery():
		GameState.inventory.remove_at(GameState.inventory.find(GameState.BATTERY))
	if lost_battery:
		var home: PackedStringArray = GameState.looted.get(GameState.BATTERY_HOME, PackedStringArray())
		home.append(GameState.BATTERY)
		GameState.looted[GameState.BATTERY_HOME] = home
	load_level(FIELD_SCENE, "start")
	await get_tree().create_timer(0.4).timeout
	hud.toast("아래로 떨어졌다... 정신을 차려 보니 오토바이 옆이다." if _fell else "쓰러졌다... 오토바이 옆에서 정신을 차렸다.")
	_fell = false
	if lost_battery:
		await get_tree().create_timer(2.2).timeout
		hud.toast("배터리가 없다... 캠핑카 바닥 밑에 다시 가 봐야 한다.", 3.0)
	await hud.fade_to(0.0, 0.8)
	busy = false


func _use_door(prop: BoxProp) -> void:
	busy = true
	Sfx.play("door")
	hud.set_prompt("", 0.0)
	await hud.fade_to(1.0, 0.25)
	load_level(prop.target_level, prop.target_spawn)
	await get_tree().process_frame
	await hud.fade_to(0.0, 0.25)
	busy = false


# ---------------- 탈출 루트: 특수 조사 지점 ----------------

func _swap(from: String, to: String) -> void:
	GameState.inventory[GameState.inventory.find(from)] = to


func _do_special(prop: BoxProp) -> void:
	var inv := GameState.inventory
	match prop.special:
		"fuel_pump":
			if not GameState.power.get("station", false):
				hud.toast("주유기 화면이 꺼져 있다. 전기가 들어와야 움직일 것 같다.")
			elif GameState.has_fuel():
				hud.toast("기름통은 이미 차 있다.")
			elif "빈 기름통" in inv:
				_swap("빈 기름통", "휘발유 든 기름통")
				hud.toast("위이잉... 주유기가 돌아간다. 기름통을 가득 채웠다!", 3.0)
			else:
				hud.toast("주유기가 살아 있다. 기름을 담을 통이 필요하다.")
		"siphon":
			if GameState.flags.get("siphoned", false):
				hud.toast("연료 탱크는 이제 바싹 말랐다.")
			elif GameState.has_fuel():
				hud.toast("기름통은 이미 차 있다.")
			elif not "고무 호스" in inv:
				hud.toast("탱크 안에서 기름이 조금 출렁인다. 빨아낼 호스가 있으면...")
			elif not "빈 기름통" in inv:
				hud.toast("호스는 있는데 기름을 담을 통이 없다.")
			else:
				_swap("빈 기름통", "휘발유 반 통")
				GameState.flags["siphoned"] = true
				hud.toast("호스로 빨아냈다. 퉤! 기름통이 반쯤 찼다.", 3.0)
		"water_source":
			if "빈 물병" in inv:
				var n := 0
				while "빈 물병" in GameState.inventory:
					_swap("빈 물병", "흙탕물 한 병")
					n += 1
				hud.toast("빈 병 %d개에 흙탕물을 채웠다. 그냥 마시면 배탈이 날지도." % n, 3.0)
			else:
				GameState.water = minf(100.0, GameState.water + 20.0)
				GameState.damage(2.0, "흙탕물")
				hud.toast("손으로 떠 마셨다. 미지근하고 흙 맛이 난다.")
		"escape_truck":
			var missing: PackedStringArray = []
			if not GameState.has_fuel(): missing.append("기름")
			if not GameState.carrying_battery(): missing.append("배터리")
			if not GameState.TRUCK_KEY in inv: missing.append("열쇠")
			if missing.is_empty():
				_start_ending(prop)
			elif missing.size() == 3:
				hud.toast("'정비반' 글씨가 남은 픽업트럭. 열쇠도, 배터리도, 기름도 없다.", 3.0)
			else:
				hud.toast("아직 시동을 걸 수 없다. 없는 것: " + ", ".join(missing), 3.0)


## 데모 클리어: 기름을 붓고 배터리를 물리고 시동 → 트럭이 서쪽으로 떠난다
func _start_ending(truck: BoxProp) -> void:
	busy = true
	hud.set_prompt("", 0.0)
	hud.toast("기름을 붓고, 배터리를 물리고, 열쇠를 돌렸다...", 3.0)
	await get_tree().create_timer(1.6).timeout
	hud.toast("부르릉! 시동이 걸렸다!", 2.5)
	_shake = 0.5
	GameState.flags["cleared"] = true
	player.visible = false
	var t3 := truck.get_parent() as Node3D
	if is_instance_valid(depot_truck):
		depot_truck.drive_away()   # v86: 트럭 모델이 바퀴를 굴리며 달려 나간다
	var tw := create_tween()
	tw.tween_property(t3, "position:x", t3.position.x + 40.0, 4.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await get_tree().create_timer(2.8).timeout
	await hud.fade_to(1.0, 1.2)
	hud.show_ending(true)
	ending_shown = true


var ending_shown := false


func _restart() -> void:
	GameState.reset()
	hud.show_ending(false)
	hud.close_search()
	hud.close_reader()
	ending_shown = false
	player.visible = true
	await hud.fade_to(1.0, 0.01)
	load_level(FIELD_SCENE, "start")
	await get_tree().create_timer(0.3).timeout
	await hud.fade_to(0.0, 0.8)
	busy = false

