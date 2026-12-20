extends Node
## 효과음·환경음 (자동 로드 'Sfx'). 소리는 /sounds의 OGG (v48: ElevenLabs 녹음, 변환 convert_eleven.sh — 한 번 소리는 최고점 -1dB, 루프는 평균 -20dB로 맞춤).
## 한 번 울리는 소리: Sfx.play("door"), 위치가 있는 소리: Sfx.play_at("coyote_yelp", pos) (주인공과 멀수록 작게).
## 바람·모래바람은 루프로 계속 돌며 날씨·실내 여부에 따라 볼륨만 바뀐다.

const DIR := "res://sounds/"
const VARIANTS := {   # 여러 벌 중 하나를 고르는 소리
	"step_sand": 4, "step_asphalt": 4, "step_indoor": 4, "coyote_howl": 2, "shotgun": 2, "hurt": 2, "coyote_yelp": 1,
}
const VOL := {   # 소리별 기본 볼륨(dB). 파일은 모두 최고점 -1dB로 맞춰 두었으니 여기서 섞는다
	"step_sand": -17.0, "step_asphalt": -18.0, "step_indoor": -16.0,
	"shotgun": -3.0, "shotgun_pump": -9.0, "gun_empty": -10.0,
	"door": -8.0, "pickup": -10.0, "search_open": -10.0,
	"coyote_yelp": -6.0, "coyote_bite": -6.0, "coyote_growl": -6.0, "coyote_howl": -10.0,
	"hurt": -8.0, "explosion": -1.0,
}
const POOL := 12
const HEAR_RANGE := 28.0   # 이보다 먼 소리는 안 들린다

var enabled := true
var master_db := 0.0
var _streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _wind: AudioStreamPlayer
var _storm: AudioStreamPlayer
var _wind_in: AudioStreamPlayer
var _gen: AudioStreamPlayer
var _howl_t := 40.0
var played: Array[String] = []   # 테스트용: 지금까지 울린 소리 이름


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for f in ["wind_loop", "storm_loop", "wind_indoor_loop", "generator_loop", "shotgun_pump", "gun_empty", "door", "pickup",
			"search_open", "explosion", "fire_loop", "coyote_bite", "coyote_growl"]:
		_streams[f] = [load(DIR + f + ".ogg")]
	for k in VARIANTS:
		var arr := []
		for i in VARIANTS[k]:
			arr.append(load(DIR + "%s_%d.ogg" % [k, i + 1]))
		_streams[k] = arr
	for i in POOL:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_wind = _loop_player("wind_loop")
	_storm = _loop_player("storm_loop")
	_wind_in = _loop_player("wind_indoor_loop")
	_gen = _loop_player("generator_loop")


## 루프 소리 재생기 (붙일 곳에 add_child해서 쓴다: 폭발 뒤 불 타는 소리 등)
func loop_player(name: String) -> AudioStreamPlayer:
	var p := _loop_player(name, false)
	return p


func _loop_player(name: String, attach := true) -> AudioStreamPlayer:
	var s: AudioStreamOggVorbis = (_streams[name][0] as AudioStreamOggVorbis).duplicate()
	s.loop = true
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = -80.0
	p.autoplay = true
	if attach:
		add_child(p)
	return p


## 한 번 울림. vol은 기본 볼륨에 더해지는 dB, pitch_jitter는 매번 조금씩 다른 높이.
func play(name: String, vol := 0.0, pitch_jitter := 0.06) -> void:
	if not enabled or not _streams.has(name):
		return
	played.append(name)
	var arr: Array = _streams[name]
	var p := _pool[_next]
	_next = (_next + 1) % POOL
	p.stream = arr[randi() % arr.size()]
	p.volume_db = VOL.get(name, -8.0) + vol + master_db
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()


## 주인공과의 거리만큼 작아지는 소리
func play_at(name: String, pos: Vector3, vol := 0.0) -> void:
	var main := get_tree().current_scene
	var who: Node3D = main.get("player") if main else null
	if who == null:
		play(name, vol)
		return
	var d := Vector2(pos.x - who.global_position.x, pos.z - who.global_position.z).length()
	if d > HEAR_RANGE:
		return
	play(name, vol - d * 0.6)


const GEN_POS := Vector3(-2.0, 0.0, -7.92)   # 주유소 발전기 (gen_levels.py: 칸 -2, -5.6)


func _process(delta: float) -> void:
	var indoor: bool = GameState.current_level != "field"
	var storm: float = GameState.storm
	# 밖: 사막 바람이 늘 깔리고 모래바람이 오면 거센 소리가 겹친다. 실내: 벽 너머로 웅웅대는 실내 바람으로 바뀐다
	var wind_lin := 0.0 if indoor else (0.55 + 0.25 * storm)
	var in_lin := (0.5 + 0.5 * storm) if indoor else 0.0
	var storm_lin := smoothstep(0.1, 0.8, storm) * (0.0 if indoor else 0.9)
	# 발전기: 켜져 있으면 가까이 갈수록 크게 (실내 주유소 사무실에선 벽 너머로)
	var gen_lin := 0.0
	if GameState.power.get("station", false):
		if not indoor:
			var pl := get_tree().get_first_node_in_group("player") as Node3D
			if pl:
				gen_lin = clampf(1.0 - pl.global_position.distance_to(GEN_POS) / 16.0, 0.0, 1.0)
				gen_lin *= gen_lin
		elif GameState.current_level == "station_interior":
			gen_lin = 0.12
	if not enabled:
		wind_lin = 0.0
		in_lin = 0.0
		storm_lin = 0.0
		gen_lin = 0.0
	_wind.volume_db = move_toward(_wind.volume_db, _lin_db(wind_lin) - 8.0 + master_db, 30.0 * delta)
	_wind_in.volume_db = move_toward(_wind_in.volume_db, _lin_db(in_lin) - 10.0 + master_db, 30.0 * delta)
	_storm.volume_db = move_toward(_storm.volume_db, _lin_db(storm_lin) - 3.0 + master_db, 30.0 * delta)
	_gen.volume_db = move_toward(_gen.volume_db, _lin_db(gen_lin) - 6.0 + master_db, 30.0 * delta)
	# 밤이면 가끔 멀리서 코요테가 운다
	var h: float = GameState.hour
	if not indoor and (h > 20.0 or h < 5.0) and storm < 0.3:
		_howl_t -= delta
		if _howl_t <= 0.0:
			_howl_t = randf_range(35.0, 80.0)
			play("coyote_howl", randf_range(-6.0, 0.0), 0.08)


func _lin_db(v: float) -> float:
	return -80.0 if v < 0.001 else linear_to_db(v)


func _exit_tree() -> void:
	if "--sfxlog" in OS.get_cmdline_user_args():   # 테스트: 울린 소리 집계
		var n := {}
		for s in played:
			n[s] = n.get(s, 0) + 1
		print("SFX PLAYED: ", n)
