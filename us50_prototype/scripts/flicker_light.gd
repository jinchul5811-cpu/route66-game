extends Light3D
## 낡은 전구처럼 가끔 깜빡이는 빛.
## power_id가 있으면 그 회로(GameState.power)가 켜졌을 때만 들어온다 (예: 주유소 발전기).

@export var base_energy := 1.5
@export var power_id := ""
@export var steady := false
var _t := 0.0
var _was_on := false
var _startup := 0.0

func _process(delta: float) -> void:
	if power_id != "":
		var on: bool = GameState.power.get(power_id, false)
		if on and not _was_on:
			_startup = 0.9   # 켜질 때 몇 번 깜빡이다 들어온다
		_was_on = on
		visible = on
		if not on:
			return
		if _startup > 0.0:
			_startup -= delta
			light_energy = base_energy * (1.0 if randf() < 0.45 else 0.0)
			return
	if steady:
		light_energy = base_energy
		return
	_t -= delta
	if _t <= 0.0:
		_t = randf_range(0.05, 0.4)
		light_energy = base_energy * (0.15 if randf() < 0.08 else randf_range(0.85, 1.0))
