extends Node3D
## 폭발 연출: 도트 폭발 스프라이트(불덩이 → 연기, PixelLab) + 섬광 빛 + 파편 + 남아서 타는 불길 스프라이트.

const BURST_TEX := preload("res://sprites/fx/explosion_sheet.png")   # 110×170 칸, 4×4, 14장, 12fps, 칸 가운데가 불덩이 중심
const FIRE_TEX := preload("res://sprites/fx/fire_loop_sheet.png")    # 48×56 칸, 4×3, 10장 루프, 12fps, 발밑 (24, 46)
const BURST_FRAMES := 14
const FIRE_FRAMES := 10
const FPS := 12.0
const BURST_PX := 2.0   # 화면 도트 2칸 = 그림 1픽셀: 주유기 폭발은 커야 해서 크게 (정수배라 도트가 고르게 커진다)
const FIRE_PX := 1.0
const BURN_TIME := 18.0
const FIRE_SPOTS := [Vector3(-0.35, 0, 0.1), Vector3(0.3, 0, -0.15), Vector3(0.05, 0, 0.3)]

var _t := 0.0
var _flash: OmniLight3D
var _fire_light: OmniLight3D
var _burst: Sprite3D
var _fires: Array[Sprite3D] = []
var _fire_phase: Array[float] = []
var _fire_snd: AudioStreamPlayer


func _texel() -> float:
	var m := get_tree().current_scene
	var tx = m.get("texel") if m else null
	return tx if tx != null else 15.0 / 542.0


func _sprite(tex: Texture2D, hf: int, vf: int, px: float) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = tex
	s.hframes = hf
	s.vframes = vf
	s.pixel_size = _texel() * px
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.shaded = false
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(s)
	return s


func _ready() -> void:
	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.65, 0.3)
	_flash.light_energy = 9.0
	_flash.omni_range = 10.0
	_flash.shadow_enabled = true
	_flash.position.y = 1.2
	add_child(_flash)
	_burst = _sprite(BURST_TEX, 4, 4, BURST_PX)
	_burst.position.y = 1.6           # 불덩이 중심 높이
	_burst.render_priority = 2
	_burst.no_depth_test = true   # 주유소 지붕 같은 위 구조물에 가려지지 않게 (큰 불덩이는 지붕 밖으로 솟는다)
	add_child(_debris())
	for p in FIRE_SPOTS:
		var f := _sprite(FIRE_TEX, 4, 3, FIRE_PX)
		f.centered = false
		f.offset = Vector2(-24, -(56 - 46))   # 그림의 발밑(24, 46)을 노드 위치에
		f.position = p
		f.visible = false
		_fires.append(f)
		_fire_phase.append(randf() * FIRE_FRAMES)
	_fire_light = OmniLight3D.new()
	_fire_light.light_color = Color(1.0, 0.55, 0.2)
	_fire_light.omni_range = 5.0
	_fire_light.position.y = 0.8
	add_child(_fire_light)
	_fire_snd = Sfx.loop_player("fire_loop")   # 폭발음은 main.explode가 (위치가 정해진 뒤) 울린다
	add_child(_fire_snd)


## 사방으로 튀는 검은 파편 (그림 속 파편보다 멀리 날아가 바닥에 떨어진다)
func _debris() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.1, 0.09, 0.08)
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.1
	mesh.material = m
	p.mesh = mesh
	p.amount = 22
	p.lifetime = 1.6
	p.one_shot = true
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 2.8
	p.initial_velocity_max = 7.0
	p.gravity = Vector3(0, -9.0, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	p.position.y = 0.7
	p.emitting = true
	return p


func _process(delta: float) -> void:
	_t += delta
	_flash.light_energy = maxf(0.0, 9.0 * (1.0 - _t / 0.6))
	_flash.visible = _flash.light_energy > 0.01
	# 불덩이: 한 번 재생하고 사라진다
	var bf := int(_t * FPS)
	_burst.visible = bf < BURST_FRAMES
	if _burst.visible:
		_burst.frame = bf
	# 남는 불: 불덩이가 꺼질 무렵(0.6초)부터 붙어서 타다가 끝에 잦아든다
	var burn := clampf(1.0 - (_t - BURN_TIME * 0.7) / (BURN_TIME * 0.3), 0.0, 1.0)
	var lit := _t > 0.6 and burn > 0.05
	for i in _fires.size():
		var f := _fires[i]
		f.visible = lit and (burn > 0.35 or i == 0 or (i == 1 and burn > 0.2))   # 꺼질 땐 하나씩 줄어든다
		f.frame = int(_t * FPS + _fire_phase[i]) % FIRE_FRAMES
	_fire_light.light_energy = (1.6 + randf_range(-0.4, 0.4)) * burn * (1.0 if _t > 0.4 else 0.0)
	var pl := get_tree().get_first_node_in_group("player") as Node3D
	if _fire_snd:
		var d := pl.global_position.distance_to(global_position) if pl else 10.0
		_fire_snd.volume_db = -80.0 if not lit or not Sfx.enabled else -6.0 - d * 0.9 + linear_to_db(maxf(burn, 0.01))
	# 남은 불 근처는 따뜻하다
	if pl and burn > 0.05 and pl.global_position.distance_to(global_position) < 3.5:
		GameState.fire_warmth_t = 0.25   # 불이 여러 개여도 하나라도 가까우면 따뜻함
	if _t > BURN_TIME + 2.0:
		queue_free()
