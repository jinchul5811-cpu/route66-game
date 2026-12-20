extends Node3D
## 모래 위 발자국: 주인공이 모래를 밟으면 좌우 번갈아 자국이 찍히고,
## 잠시 뒤 바람에 메워지듯 서서히 옅어져 사라진다. (모래바람이 불면 더 빨리 사라짐)
## 도로·주유소 앞마당·철길·다리·오아시스 풀밭엔 남지 않는다.
## 사막을 걷다 실내로 들어오면 신발에 묻은 모래가 문 주변 바닥에 몇 걸음 찍힌다 (점점 옅어짐).

const T := 1.41421356
const MAX_PRINTS := 90
const STAY := 6.0            # 또렷하게 남아 있는 시간(초)
const FADE := 3.0            # 그 뒤 사라지는 데 걸리는 시간(초)
const WALK_STRIDE := 0.42
const RUN_STRIDE := 0.62
const ALPHA := 0.85

## 모래가 아닌 곳 (필드 칸 좌표 x, z, 폭, 깊이). gen_levels.py 배치 기준
const HARD_GROUND := [
	Rect2(-400, 3.6, 800, 7.8),      # 50번 국도
	Rect2(-12.5, -7.2, 26, 11.4),    # 주유소 앞마당 + 사무실
	Rect2(-400, -20.6, 800, 3.2),    # 철길 (침목·자갈)
	Rect2(78.6, -400, 39, 800),      # 균열·철교
]
const MEADOWS := [Vector3(-27, -3, 6.6)]   # 오아시스 풀밭 (중심 x, z, 반지름)

@export var player: CharacterBody3D
var _prints: Array = []      # [MeshInstance3D, 나이]
var _dist := 0.0
var _last := Vector3.INF
var _left := false
var _mat_cache: StandardMaterial3D
var _level := ""
## 신발에 묻은 모래 (걸음 수). 모래를 밟으면 가득 차고, 딱딱한 바닥을 걸으면 조금씩, 실내에선 한 걸음에 하나씩 털린다.
const SAND_BOOT_STEPS := 7.0
const INDOOR_STAY := 40.0     # 실내엔 바람이 없어 오래 남는다
const INDOOR_FADE := 10.0
var sand_boots := 0.0
var _sandy_mat: StandardMaterial3D
var _print_mesh: QuadMesh
const PRINT_PX := Vector2(10, 14)   # bootprints.png 한 칸 = 화면 도트 10×14


func _ready() -> void:
	_mat_cache = StandardMaterial3D.new()
	_mat_cache.albedo_color = Color(0.34, 0.24, 0.15, ALPHA)
	_mat_cache.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_cache.roughness = 1.0
	var pm := ShaderMaterial.new()
	pm.shader = preload("res://shaders/footprint.gdshader")
	pm.set_shader_parameter("atlas", preload("res://sprites/fx/bootprints.png"))
	_print_mesh = QuadMesh.new()
	_print_mesh.size = PRINT_PX * 0.0277
	_print_mesh.orientation = PlaneMesh.FACE_Y
	_print_mesh.material = pm
	_sandy_mat = StandardMaterial3D.new()
	_sandy_mat.albedo_color = Color(0.78, 0.63, 0.44, 1.0)
	_sandy_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sandy_mat.roughness = 1.0


## 발소리 종류: 모래·풀밭은 사각, 도로·콘크리트는 또각, 실내는 마루
var _steps := 0


func step_sound(p: Vector3, sand: bool) -> String:
	if GameState.current_level != "field":
		return "step_indoor"
	if sand:
		return "step_sand"
	var tile := Vector2(p.x, p.z / T)
	for r in HARD_GROUND:
		if r.has_point(tile):
			return "step_asphalt"
	return "step_sand"   # 풀밭


func on_sand(p: Vector3) -> bool:
	if GameState.current_level != "field":
		return false
	var tile := Vector2(p.x, p.z / T)
	if tile.y > 4.0 and tile.y < 11.0 and (tile.x < 78.6 or tile.x > 117.4) and road_sand_at(p):
		return true   # 모래폭풍 뒤 도로에 쌓인 모래 위
	for r in HARD_GROUND:
		if r.has_point(tile):
			return false
	for m in MEADOWS:
		if tile.distance_to(Vector2(m.x, m.y)) < m.z:
			return false
	return true


## 도로 위 모래 더미: terrain_atlas.gdshader의 is_road 부분과 같은 계산 (정수 해시라 GPU와 똑같다)
const ROAD_CENTER_Z := 10.607
const ROAD_HALF_W := 4.95
static func _ihash(x: int, y: int) -> float:
	var h := ((x & 0xFFFFFFFF) * 1597334677) & 0xFFFFFFFF
	h = h ^ (((y & 0xFFFFFFFF) * 3812015801) & 0xFFFFFFFF)
	h = ((h ^ (h >> 16)) * 2246822519) & 0xFFFFFFFF
	h = h ^ (h >> 13)
	return float(h & 65535) / 65535.0


static func _inoise(p: Vector2) -> float:
	var i := p.floor()
	var f := p - i
	f = f * f * (Vector2(3, 3) - 2.0 * f)
	var cx := int(i.x)
	var cy := int(i.y)
	return lerpf(lerpf(_ihash(cx, cy), _ihash(cx + 1, cy), f.x), lerpf(_ihash(cx, cy + 1), _ihash(cx + 1, cy + 1), f.x), f.y)


func road_sand_at(p: Vector3) -> bool:
	var s := GameState.road_sand
	if s <= 0.001:
		return false
	var tp := Vector2(floorf(p.x / 0.0277) * 0.0277, floorf(p.z / 0.0277) * 0.0277)
	var n := _inoise(tp / 2.5) * 0.65 + _inoise(tp / 0.9) * 0.35
	var e := smoothstep(0.35, 1.0, absf(tp.y - ROAD_CENTER_Z) / ROAD_HALF_W)
	return n + e * 0.45 > 1.25 - 0.62 * s


func _process(delta: float) -> void:
	if player == null:
		return
	# 장소가 바뀌면 지난 발자국은 지운다
	if GameState.current_level != _level:
		_level = GameState.current_level
		clear()
	var speed_fade := 1.0 + 2.5 * GameState.outdoor_storm()   # 모래바람이면 금방 덮인다
	for i in range(_prints.size() - 1, -1, -1):
		var e: Array = _prints[i]
		e[1] += delta * speed_fade
		var mi: Node3D = e[0]
		var stay: float = INDOOR_STAY if e.size() > 2 else STAY
		var fade: float = INDOOR_FADE if e.size() > 2 else FADE
		var base: float = e[2] if e.size() > 2 else 0.0   # 실내 모래 자국은 걸음마다 원래 옅기가 다르다
		if e[1] > stay + fade:
			mi.queue_free()
			_prints.remove_at(i)
		elif e[1] > stay:
			var k: float = 1.0 - (e[1] - stay) / fade
			var tr := 1.0 - k * (1.0 - base)
			if e.size() <= 2:
				(mi as GeometryInstance3D).set_instance_shader_parameter("strength", k)
			elif mi is GeometryInstance3D:
				(mi as GeometryInstance3D).transparency = tr
			else:
				for c in mi.get_children():
					(c as GeometryInstance3D).transparency = tr
	if player.step_count != _steps:   # 발소리는 걸음 동작에 맞춰 (발자국 간격과는 따로)
		_steps = player.step_count
		var p: Vector3 = player.global_position
		Sfx.play(step_sound(p, on_sand(p)), 2.0 if player.running else 0.0)
	_track()


func _track() -> void:
	var p := player.global_position
	if player.riding:   # v79: 오토바이를 타면 발자국 없음
		_last = p
		_dist = 0.0
		return
	if _last == Vector3.INF or p.distance_to(_last) > 3.0:   # 순간이동(문, 부활) 뒤엔 새로 시작
		_last = p
		_dist = 0.0
		return
	var step := Vector3(p.x - _last.x, 0, p.z - _last.z)
	_last = p
	if step.length() < 0.0001:
		return
	_dist += step.length()
	var stride := RUN_STRIDE if player.running else WALK_STRIDE
	if _dist < stride:
		return
	_dist = 0.0
	var sand := on_sand(p)
	if sand:
		sand_boots = SAND_BOOT_STEPS
		_stamp(p, step.normalized())
	elif GameState.current_level == "field":
		sand_boots = maxf(0.0, sand_boots - 0.25)   # 아스팔트·콘크리트를 걸으면 천천히 털림
	elif sand_boots > 0.0:
		_stamp_sandy(p, step.normalized(), sand_boots / SAND_BOOT_STEPS)
		sand_boots = maxf(0.0, sand_boots - 1.0)


func _stamp(p: Vector3, dir: Vector3) -> void:
	_left = not _left
	var side := Vector3(-dir.z, 0, dir.x) * (0.1 if _left else -0.1)
	var mi := MeshInstance3D.new()
	mi.mesh = _print_mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.set_instance_shader_parameter("cell", float(randi() % 4 * 2 + (0 if _left else 1)))
	mi.set_instance_shader_parameter("strength", 1.0)
	var on_road := p.z / T > 4.0 and p.z / T < 11.0
	mi.global_position = Vector3(p.x, (0.045 if on_road else 0.012) + Hills.height_at(p.x, p.z), p.z) + side - dir * 0.05   # 도로판(두께 0.03) 위
	mi.rotation.y = atan2(dir.x, dir.z) + randf_range(-0.1, 0.1) + (0.08 if _left else -0.08)   # 발끝이 살짝 바깥으로
	_prints.append([mi, 0.0])
	while _prints.size() > MAX_PRINTS:
		var old: Array = _prints.pop_front()
		(old[0] as Node).queue_free()


## 실내 바닥에 찍히는 모래 발자국: 모래색, 걸음마다 옅어지고 가장자리에 모래 알갱이가 흩어진다.
func _stamp_sandy(p: Vector3, dir: Vector3, strength: float) -> void:
	_left = not _left
	var side := Vector3(-dir.z, 0, dir.x) * (0.11 if _left else -0.11)
	var holder := Node3D.new()
	add_child(holder)
	holder.global_position = Vector3(p.x, p.y + 0.085, p.z)   # 실내 바닥판(두께 0.07) 위 + side - dir * 0.05
	holder.rotation.y = atan2(dir.x, dir.z) + randf_range(-0.12, 0.12)
	var parts := [[Vector2(0.15, 0.26), Vector3.ZERO]]
	for k in 4:   # 흩어진 모래 알갱이
		parts.append([Vector2(0.05, 0.05), Vector3(randf_range(-0.13, 0.13), 0.001, randf_range(-0.18, 0.18))])
	var mi0: MeshInstance3D = null
	for part in parts:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = part[0]
		q.orientation = PlaneMesh.FACE_Y
		q.material = _sandy_mat
		mi.mesh = q
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = part[1]
		holder.add_child(mi)
		if mi0 == null:
			mi0 = mi
	var base := 1.0 - clampf(0.25 + 0.65 * strength, 0.0, 0.9)   # 첫 걸음이 가장 진함
	for c in holder.get_children():
		(c as GeometryInstance3D).transparency = base
	_prints.append([holder, 0.0, base])


func clear() -> void:
	for e in _prints:
		(e[0] as Node).queue_free()
	_prints.clear()
	_last = Vector3.INF


func count() -> int:
	return _prints.size()
