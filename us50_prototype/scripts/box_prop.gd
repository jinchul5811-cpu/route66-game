@tool
class_name BoxProp
extends StaticBody3D
## 임시 그래픽용 박스 오브젝트.
## 노드 위치 = 바닥 중심. size, color만 바꾸면 에디터에서 바로 갱신된다.
## 나중에 도트 텍스처가 생기면 texture에 넣거나, 이 노드 아래 MeshInstance3D/Sprite3D로 교체하면 된다.

enum Kind { NONE, SEARCH, DOOR, SWITCH }
enum ShadowMode { NORMAL, SHADOWS_ONLY, NO_SHADOW }

@export var size := Vector3.ONE:
	set(v):
		size = v
		_rebuild()
@export var color := Color(0.6, 0.6, 0.6):
	set(v):
		color = v
		_rebuild()
## 단색에 섞는 픽셀 노이즈 세기 (도트 질감 흉내)
@export_range(0.0, 0.3) var grain := 0.05:
	set(v):
		grain = v
		_rebuild()
## 풍화 정도(0~1): 빛바랜 색, 먼지, 녹 얼룩. 오래 버려진 물건일수록 높게.
@export_range(0.0, 1.0) var weathering := 0.0:
	set(v):
		weathering = v
		_rebuild()
@export var texture: Texture2D:
	set(v):
		texture = v
		_rebuild()
## 픽셀 아트 텍스처 (텍스처 1픽셀 = 화면 1픽셀, 월드 기준으로 이어 붙임). 넣으면 color는 무시.
@export var pixel_texture: Texture2D:
	set(v):
		pixel_texture = v
		_rebuild()
## pixel_texture가 가로로 이어 붙인 변형 N장(아틀라스)이면 N. 바닥 칸마다 무작위로 한 장 (반복 티 줄이기)
@export var atlas_variants := 1
## 도로: 출발점에서 이 거리(유닛)만큼 멀어질수록 더 부서진 아스팔트 변형이 나온다 (0 = 고르게)
@export var road_decay := 0.0
## 도로: 모래폭풍 뒤 모래가 쌓인다 (전역 셰이더 값 road_sand)
@export var road_sand := false
## pixel_texture를 물체 색(color)과 곱한다 (바위처럼 중립 밝기 텍스처 하나로 여러 색을 낼 때)
@export var tint_texture := false
## 차선·가장자리 선: 도로에 쌓인 모래에 덮이면 안 보인다 (road_marking.gdshader)
@export var road_marking := false
## 바닥판 가장자리 전환 폭(m): 0보다 크면 테두리가 들쭉날쭉 지워지고 모래 먼지가 얹힌다 (ground_plate.gdshader)
@export var ragged_edge := 0.0
## 도트 그림처럼 어두운 외곽선 + 모서리 선
@export var outline := false:
	set(v):
		outline = v
		_rebuild()
@export var emission := Color.BLACK:
	set(v):
		emission = v
		_rebuild()
@export var emission_energy := 0.0:
	set(v):
		emission_energy = v
		_rebuild()
@export var flicker := false
## 0보다 크면 닿을 때마다 이만큼 데미지 (선인장 가시 등)
@export var hazard_damage := 0.0
## 총에 맞으면 폭발한다 (주유기)
@export var explosive := false
var exploded := false
## 비어 있지 않으면 이 전기 회로(GameState.power)가 켜져 있을 때만 빛난다. 예: 발전기로 켜지는 전등.
@export var powered_by := ""
@export var shadow_mode: ShadowMode = ShadowMode.NORMAL:
	set(v):
		shadow_mode = v
		_rebuild()
@export var collide := true:
	set(v):
		collide = v
		_rebuild()
## 플레이어가 이 물체 뒤(카메라 반대편)에 가려지면 반투명하게 페이드한다(그림자는 그대로).
@export var cutaway := false
@export_range(0.0, 1.0) var faded_alpha := 0.3

@export_group("Interaction")
@export var kind: Kind = Kind.NONE
@export var display_name := ""
@export var loot: PackedStringArray = []
@export_file("*.tscn") var target_level := ""
@export var target_spawn := ""
@export var interact_radius := 1.3
## 수색 후 열린 모습. 열린 상태 스프라이트(텍스처)를 넣으면 그걸로 바뀌고,
## 비어 있으면 임시로 앞쪽에 '빼낸 서랍' 박스를 붙인다.
@export var texture_open: Texture2D
@export var show_open_state := true
## 0이 아니면, 플레이어가 이 위에서 이 방향으로 걸을 때 E 없이 문을 통과한다.
@export var auto_walk_dir := Vector3.ZERO
## kind = SWITCH 일 때 E로 켜고 끄는 회로 이름 (예: 발전기 "station")
@export var power_id := ""
## 조사 대신 특수 동작 (main.gd): fuel_pump 주유기 급유, siphon 호스로 기름 빼기, water_source 물 뜨기, escape_truck 트럭 시동
@export var special := ""
## 이 플래그(GameState.flags)가 켜지기 전엔 잠겨 있다 (예: 일기장을 읽어야 번호를 안다)
@export var requires_flag := ""
@export var locked_text := "잠겨 있다."

var mesh_instance: MeshInstance3D
var _shape: CollisionShape3D
var _mat: StandardMaterial3D
var _hidden := false
var _alpha := 1.0
var _shadow_copy: MeshInstance3D
var opened := false
var _open_mesh: MeshInstance3D
## v50: 박스 대신 보이는 픽셀 스택 3D 모델 (충돌·조사는 박스 그대로). 터지면 burnt로 바뀐다.
## v51: 지형지물(바위 등)은 박스 대신 불규칙한 복셀 모델 (models/terrain/<vox>.gltf). 생성기가 크기 비율을 넣어 준다.
@export var vox := ""
## 그림 없이 충돌만 하는 박스 (모델이 따로 그림을 맡을 때)
@export var hidden_box := false
@export var vox_scale := Vector3.ONE
const VOX_BASE := Color(0.6, 0.44, 0.34)   # 바위 모델의 기본 색 (prop color로 물들인다)
static var _vox_tints := {}
var vox_model: Node3D
## v57: 그림을 맡는 2D 도트 스프라이트(세운 판). 있으면 모델·박스는 그림자만.
var prop_sprite: GeometryInstance3D
var prop_sprite_burnt: GeometryInstance3D
var extra_sprites: Array = []   # v72: 같은 소품에 붙은 간판 여러 장 (사무실 벽 등)
var vox_burnt: Node3D
var _vox_mats: Array[Material] = []
var _flicker_t := 0.0
var _was_powered := false
var _startup_t := 0.0

static var _grain_cache := {}
const TEXEL := 15.0 / 542.0    # 화면 1픽셀의 월드 크기 (main.texel과 같음)
static var _outline_mat: ShaderMaterial
static var _edge_mat: ShaderMaterial


func _ready() -> void:
	_rebuild()
	# 밟고 지나가는 낮은 물체(모래 둔덕 등): 위에 서면 주인공 발이 묻히지 않게 main이 확인한다
	if not collide and size.y > 0.08 and size.y < 0.7 and kind == Kind.NONE:
		add_to_group("walkthrough")
	if Engine.is_editor_hint():
		return
	if vox != "":
		_load_vox()
	if kind != Kind.NONE:
		add_to_group("interactable")
	if cutaway:
		add_to_group("cutaway")
	if hazard_damage > 0.0:
		add_to_group("hazard")
	if explosive:
		add_to_group("explosive")
	set_process(flicker or cutaway or powered_by != "" or kind == Kind.SWITCH)


func _rebuild() -> void:
	if not is_node_ready():
		return
	if mesh_instance:
		mesh_instance.queue_free()
	if _shape:
		_shape.queue_free()
	var box := BoxMesh.new()
	box.size = size
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = _weathered(color)
	_mat.roughness = 1.0
	_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	if ragged_edge > 0.0 and not (pixel_texture and atlas_variants > 1):
		var gp := ShaderMaterial.new()
		gp.shader = preload("res://shaders/ground_plate.gdshader")
		gp.set_shader_parameter("has_tex", pixel_texture != null)
		if pixel_texture:
			gp.set_shader_parameter("albedo_tex", pixel_texture)
			gp.set_shader_parameter("tex_world", pixel_texture.get_width() * TEXEL)
			gp.set_shader_parameter("tint", Color(_weathered(color) * 1.35, 1.0) if tint_texture else Color.WHITE.lerp(_weathered(Color.WHITE), 0.6))
		else:
			gp.set_shader_parameter("tint", _weathered(color))
		gp.set_shader_parameter("half_xz", Vector2(size.x, size.z) * 0.5)
		gp.set_shader_parameter("edge_width", ragged_edge)
		box.material = gp
	elif road_marking:
		var rm := ShaderMaterial.new()
		rm.shader = preload("res://shaders/road_marking.gdshader")
		rm.set_shader_parameter("color", _weathered(color))
		box.material = rm
	elif pixel_texture and atlas_variants > 1:
		var sm := ShaderMaterial.new()
		sm.shader = preload("res://shaders/terrain_atlas.gdshader")
		sm.set_shader_parameter("atlas", pixel_texture)
		sm.set_shader_parameter("variants", float(atlas_variants))
		sm.set_shader_parameter("tile_world", pixel_texture.get_height() * TEXEL)
		sm.set_shader_parameter("tint", Color.WHITE.lerp(_weathered(Color.WHITE), 0.6))
		sm.set_shader_parameter("seed", float(pixel_texture.get_width() % 97))
		sm.set_shader_parameter("decay_span", road_decay)
		sm.set_shader_parameter("is_road", road_sand)
		box.material = sm
	elif pixel_texture:
		_mat.albedo_color = Color.WHITE.lerp(_weathered(Color.WHITE), 0.6)
		if tint_texture:
			_mat.albedo_color = Color(_weathered(color) * 1.35, 1.0)
		_mat.albedo_texture = pixel_texture
		_mat.uv1_triplanar = true
		_mat.uv1_world_triplanar = true
		_mat.uv1_scale = Vector3.ONE / (pixel_texture.get_width() * TEXEL)
	elif texture:
		_mat.albedo_texture = texture
	elif grain > 0.0 or weathering > 0.0:
		_mat.albedo_texture = _grain_texture(grain + weathering * 0.06, weathering)
		_mat.uv1_triplanar = true
		_mat.uv1_world_triplanar = true
	if emission_energy > 0.0:
		_mat.emission_enabled = true
		_mat.emission = emission
		_mat.emission_energy_multiplier = emission_energy
		if powered_by != "" and not Engine.is_editor_hint() and not GameState.power.get(powered_by, false):
			_mat.emission_energy_multiplier = 0.0
	if box.material == null:
		box.material = _mat
	if outline:
		_mat.next_pass = _edge_material()
	mesh_instance = MeshInstance3D.new()
	mesh_instance.mesh = box
	if outline:
		mesh_instance.set_instance_shader_parameter("half_size", size * 0.5)
	mesh_instance.position.y = size.y * 0.5
	mesh_instance.cast_shadow = _shadow_setting()
	mesh_instance.visible = vox_model == null and not hidden_box
	add_child(mesh_instance)
	if collide:
		_shape = CollisionShape3D.new()
		var s := BoxShape3D.new()
		s.size = size
		_shape.shape = s
		_shape.position.y = size.y * 0.5
		add_child(_shape)
	else:
		_shape = null


func _shadow_setting() -> GeometryInstance3D.ShadowCastingSetting:
	match shadow_mode:
		ShadowMode.SHADOWS_ONLY:
			return GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		ShadowMode.NO_SHADOW:
			return GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## 색 바램: 채도를 빼고, 먼지색 쪽으로 섞고, 살짝 어둡게
func _weathered(c: Color) -> Color:
	if weathering <= 0.0:
		return c
	var g := c.get_luminance()
	var out := c.lerp(Color(g, g, g), 0.4 * weathering)
	out = out.lerp(Color(0.7, 0.6, 0.48), 0.22 * weathering)
	return out.darkened(0.08 * weathering)


static func _edge_material() -> ShaderMaterial:
	if _edge_mat == null:
		_outline_mat = ShaderMaterial.new()
		_outline_mat.shader = preload("res://shaders/box_outline.gdshader")
		_edge_mat = ShaderMaterial.new()
		_edge_mat.shader = preload("res://shaders/box_edges.gdshader")
		_edge_mat.next_pass = _outline_mat
	return _edge_mat


static func _grain_texture(amount: float, wear := 0.0) -> ImageTexture:
	var key := Vector2(snappedf(amount, 0.01), snappedf(wear, 0.05))
	if _grain_cache.has(key):
		return _grain_cache[key]
	var img := Image.create(16, 16, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 66
	for y in 16:
		for x in 16:
			var v := 1.0 - rng.randf() * key.x * 2.0
			img.set_pixel(x, y, Color(v, v, v))
	# 녹 얼룩(주황 갈색)과 먼지(밝은 모래색)를 2×2 덩어리로 찍는다
	for i in int(maxf(0.0, key.y - 0.15) * 18.0):   # 최근에 버려진 곳엔 얼룩이 거의 없다
		var px := rng.randi_range(0, 14)
		var py := rng.randi_range(0, 14)
		var rust := rng.randf() < 0.55
		var col := Color(0.78, 0.5, 0.32) if rust else Color(1.0, 0.94, 0.82)
		for dy in 2:
			for dx in 2:
				if rng.randf() < 0.8:
					img.set_pixel(px + dx, py + dy, col * (0.85 + rng.randf() * 0.15))
	var tex := ImageTexture.create_from_image(img)
	_grain_cache[key] = tex
	return tex


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if cutaway:
		_update_fade(delta)
	if kind == Kind.SWITCH:
		# 돌아가는 발전기는 가늘게 떤다
		if mesh_instance:
			var on: bool = GameState.power.get(power_id, false)
			mesh_instance.position.x = (randf_range(-0.012, 0.012) if on else 0.0)
	if powered_by != "":
		var on: bool = GameState.power.get(powered_by, false)
		if on and not _was_powered:
			_startup_t = 0.9
		_was_powered = on
		if not on:
			_mat.emission_energy_multiplier = 0.0
			return
		if _startup_t > 0.0:
			_startup_t -= delta
			_mat.emission_energy_multiplier = emission_energy * (1.0 if randf() < 0.45 else 0.05)
			return
		if not flicker:
			_mat.emission_energy_multiplier = emission_energy
			return
	if not flicker:
		return
	_flicker_t -= delta
	if _flicker_t <= 0.0:
		_flicker_t = randf_range(0.04, 0.5)
		_mat.emission_energy_multiplier = emission_energy * (0.05 if randf() < 0.15 else 1.0)
		if is_instance_valid(prop_sprite):   # v72: 간판 그림도 같이 깜빡
			prop_sprite.set_instance_shader_parameter("glow", _mat.emission_energy_multiplier / maxf(0.01, emission_energy) * 0.35)


## 폭발: 본체를 그을린 잔해로 바꾸고 상호작용을 끈다
func _load_vox() -> void:
	var sc := load("res://models/terrain/%s.glb" % vox) as PackedScene
	if sc == null:
		return
	var key := color.to_html(false)
	# v59: 협곡벽·메사·절벽은 표면에 실사 스캔(Poly Haven rock_face_01, CC0)에서 뽑은 갈라짐·지층 무늬를 곱한다
	var rocky := vox.begins_with("canyon") or vox.begins_with("mesa") or vox.begins_with("chasm")
	if rocky:
		key += "_rock"
	if not _vox_tints.has(key):
		var mt := StandardMaterial3D.new()
		mt.vertex_color_use_as_albedo = true
		mt.roughness = 1.0
		var c := _weathered(color)
		mt.albedo_color = Color(clampf(c.r / VOX_BASE.r, 0.4, 1.6), clampf(c.g / VOX_BASE.g, 0.4, 1.6), clampf(c.b / VOX_BASE.b, 0.4, 1.6))
		if rocky:
			_apply_rock_detail(mt)
		_vox_tints[key] = mt
	var m: Node3D = sc.instantiate()
	if _use_own_texture(m):
		m.scale = vox_scale
		use_model(m)
		return
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = _vox_tints[key]
	m.scale = vox_scale
	use_model(m)


## v60: Tripo에서 만든 텍스처 메시는 원래 텍스처를 그대로 쓰고, 픽셀이 뭉개지지 않게 최근접 필터 + 검은 외곽선만 붙인다
static var _mesh_outline: ShaderMaterial

func _use_own_texture(m: Node3D) -> bool:
	var found := false
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var mesh := (mi as MeshInstance3D).mesh
		for i in mesh.get_surface_count():
			var mt := mesh.surface_get_material(i) as BaseMaterial3D
			if mt == null or mt.albedo_texture == null:
				continue
			found = true
			# v61: 픽셀아트 셰이더 (색 줄인 텍스처 + 계단 명암) + 1px 외곽선
			var sm := ShaderMaterial.new()
			sm.shader = preload("res://shaders/mesa_pixel.gdshader")
			sm.set_shader_parameter("albedo_tex", load("res://sprites/terrain/tripo_mesa_px.png"))
			sm.set_shader_parameter("detail_tex", load("res://sprites/terrain/rock_detail.png"))
			sm.set_shader_parameter("detail_scale", 1.0 / (ROCK_DETAIL_TEXELS * TEXEL))
			sm.set_shader_parameter("detail_mean", ROCK_DETAIL_MEAN)
			if not rock_detail_on or "--nodetail" in OS.get_cmdline_user_args():
				sm.set_shader_parameter("detail_amount", 0.0)
			var c := _weathered(color)
			sm.set_shader_parameter("tint", Vector3(clampf(c.r / 0.66, 0.7, 1.3), clampf(c.g / 0.40, 0.7, 1.3), clampf(c.b / 0.27, 0.7, 1.3)))
			if _mesh_outline == null:
				_mesh_outline = ShaderMaterial.new()
				_mesh_outline.shader = preload("res://shaders/mesh_outline.gdshader")
			sm.next_pass = _mesh_outline
			(mi as MeshInstance3D).material_override = sm
	return found


## v59: 바위 질감 맵(밝기 곱하기, 1텍셀 = 복셀 1칸 = 화면 1px)을 월드 기준 3면 투영으로 입힌다
const ROCK_DETAIL_MEAN := 0.864   # 맵 평균 밝기. 전체가 어두워지지 않게 색을 그만큼 올린다
const ROCK_DETAIL_TEXELS := 512.0
static var rock_detail_on := true

static func _apply_rock_detail(mt: StandardMaterial3D) -> void:
	if not rock_detail_on or "--nodetail" in OS.get_cmdline_user_args():
		return
	var tex := load("res://sprites/terrain/rock_detail.png") as Texture2D
	if tex == null:
		return
	mt.albedo_texture = tex
	mt.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mt.uv1_triplanar = true
	mt.uv1_world_triplanar = true
	mt.uv1_triplanar_sharpness = 40.0
	var s := 1.0 / (ROCK_DETAIL_TEXELS * TEXEL)
	mt.uv1_scale = Vector3(s, s, s)
	var a := mt.albedo_color
	mt.albedo_color = Color(a.r / ROCK_DETAIL_MEAN, a.g / ROCK_DETAIL_MEAN, a.b / ROCK_DETAIL_MEAN, 1.0)


## 박스 그림을 감추고 모델을 보인다 (main._setup_vox_models)
func use_model(m: Node3D, burnt: Node3D = null) -> void:
	vox_model = m
	vox_burnt = burnt
	if cutaway:   # 가림 처리로 반투명해질 수 있으니 이 모델만의 재질을 쓴다
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			var mt := (mi as MeshInstance3D).material_override.duplicate() as Material
			(mi as MeshInstance3D).material_override = mt
			_vox_mats.append(mt)
	add_child(m)
	if burnt:
		burnt.visible = false
		add_child(burnt)
	if mesh_instance:
		mesh_instance.visible = false


func blow_up() -> void:
	exploded = true
	if is_instance_valid(prop_sprite):
		prop_sprite.visible = false
		if is_instance_valid(prop_sprite_burnt):
			prop_sprite_burnt.visible = true
	if vox_model:
		vox_model.visible = false
		if vox_burnt:
			vox_burnt.visible = true
	remove_from_group("interactable")
	remove_from_group("explosive")
	kind = Kind.NONE
	color = Color(0.08, 0.07, 0.06)
	weathering = 0.0
	size = Vector3(size.x * 1.1, size.y * 0.35, size.z * 1.1)
	rotation_degrees.z = randf_range(-12, 12)
	var face := get_parent().get_node_or_null(NodePath(String(name).replace("Pump", "PumpFace")))
	if face and face != self:
		face.visible = false


# ---- 상호작용 / 가림 처리 ----

func closest_point(p: Vector3) -> Vector3:
	var l := to_local(p)
	l.x = clampf(l.x, -size.x * 0.5, size.x * 0.5)
	l.z = clampf(l.z, -size.z * 0.5, size.z * 0.5)
	l.y = 0.0
	return to_global(l)


func edge_distance(p: Vector3) -> float:
	var d := p - closest_point(p)
	d.y = 0.0
	return d.length()


## 플레이어 머리에서 카메라 쪽으로 쏜 선분이 이 박스를 지나면 가린 것으로 본다.
func update_cutaway(head: Vector3, to_camera: Vector3) -> void:
	var a := to_local(head)
	var b := to_local(head + to_camera * 40.0)
	var aabb := AABB(Vector3(-size.x * 0.5, 0.0, -size.z * 0.5), size)
	var hide := aabb.intersects_segment(a, b) != null
	_hidden = hide


func is_hiding() -> bool:
	return _hidden


func set_hiding(v: bool) -> void:
	_hidden = v


## 알파 반투명으로 서서히 페이드한다.
## 그림자는 불투명한 '그림자 전용' 복사본이 계속 드리운다.
func _update_fade(delta: float) -> void:
	var target := faded_alpha if _hidden else 1.0
	if is_equal_approx(_alpha, target):
		return
	_alpha = move_toward(_alpha, target, delta * 4.0)
	var fading := _alpha < 0.999
	if fading and _shadow_copy == null:
		_shadow_copy = MeshInstance3D.new()
		_shadow_copy.mesh = mesh_instance.mesh
		var m := StandardMaterial3D.new()
		_shadow_copy.material_override = m
		_shadow_copy.position = mesh_instance.position
		_shadow_copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		add_child(_shadow_copy)
	if _shadow_copy:
		_shadow_copy.visible = fading and shadow_mode != ShadowMode.NO_SHADOW
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if fading else _shadow_setting()
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if fading else BaseMaterial3D.TRANSPARENCY_DISABLED
	if outline:   # 반투명일 땐 외곽선 패스를 뺀다 (안쪽 검은 면이 비쳐 보이지 않게)
		_mat.next_pass = null if fading else _edge_material()
	_mat.albedo_color.a = _alpha
	# v52 QA: 표지판 글자(Label3D)·붙은 스프라이트도 같이 페이드 (예전엔 'ROAD OUT' 글자만 주인공 위에 찍혀 보였다)
	for c in find_children("*", "GeometryInstance3D", true, false):
		if c is Label3D or c is Sprite3D:
			if not c.has_meta("base_a"):
				c.set_meta("base_a", c.modulate.a)
			c.modulate.a = float(c.get_meta("base_a")) * _alpha
			if c is Label3D:
				c.outline_modulate.a = _alpha
	for sp in [prop_sprite, prop_sprite_burnt] + extra_sprites:   # v57: 스프라이트는 디더 구멍으로 반투명
		if is_instance_valid(sp):
			sp.set_instance_shader_parameter("alpha", _alpha)
			for ch in sp.get_children():   # v72: 수직 스택 판들
				if ch is GeometryInstance3D:
					ch.set_instance_shader_parameter("alpha", _alpha)
	for mt in _vox_mats:
		if mt is ShaderMaterial:   # v61 픽셀 메사: 디더 구멍, 반투명일 땐 외곽선 뺌
			(mt as ShaderMaterial).set_shader_parameter("alpha", _alpha)
			mt.next_pass = null if fading else _mesh_outline
			continue
		var st := mt as StandardMaterial3D
		st.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if fading else BaseMaterial3D.TRANSPARENCY_DISABLED
		st.albedo_color.a = _alpha


## 수색하면 닫힘 -> 열림. animate=false는 씬을 다시 불러올 때(이미 뒤진 곳).
func set_opened(on: bool, animate: bool) -> void:
	if opened == on or not show_open_state or kind != Kind.SEARCH:
		return
	opened = on
	if texture_open:
		_mat.albedo_texture = texture_open
		_mat.uv1_triplanar = false
		return
	# 임시 표현: 앞면 위쪽에서 서랍/뚜껑이 빠져나온 박스 + 본체를 약간 어둡게
	_mat.albedo_color = color.darkened(0.15)
	_open_mesh = MeshInstance3D.new()
	var b := BoxMesh.new()
	var d := minf(0.45, size.z * 0.6)
	b.size = Vector3(size.x * 0.8, minf(0.3, size.y * 0.3), d)
	var m := StandardMaterial3D.new()
	m.albedo_color = color.lightened(0.1)
	m.roughness = 1.0
	b.material = m
	_open_mesh.mesh = b
	var y := size.y - b.size.y * 0.5 - size.y * 0.12
	var z_open := size.z * 0.5 + d * 0.5 - 0.05
	_open_mesh.position = Vector3(0, y, z_open - d if animate else z_open)
	add_child(_open_mesh)
	if animate:
		var tw := create_tween()
		tw.tween_property(_open_mesh, "position:z", z_open, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
