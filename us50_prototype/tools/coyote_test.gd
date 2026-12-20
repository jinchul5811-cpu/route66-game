extends Node
## v79 코요테 행동 테스트: 간 보기 → 물고 빠지기 → 맞서면 물러남 등 실제 코요테 패턴을 확인한다.
## 실행: godot --path . -- --tour --coyote_ai --out=DIR

const T := 1.41421356
const C := preload("res://scripts/coyote.gd")
var main
var tour
var fails := 0
var oks := 0
var _hold_face := Vector3.ZERO


func check(cond: bool, msg: String) -> void:
	if cond:
		oks += 1
		print("COYOTE OK: ", msg)
	else:
		fails += 1
		print("COYOTE FAIL: ", msg)


func _physics_process(_d: float) -> void:
	if main and _hold_face != Vector3.ZERO:
		main.player.facing = _hold_face


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _secs(s: float) -> void:
	await _frames(int(s * Engine.physics_ticks_per_second))


func _act(a: String, on: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = a
	ev.pressed = on
	Input.parse_input_event(ev)


func _release_all() -> void:
	for a in ["move_left", "move_right", "move_up", "move_down", "sprint"]:
		_act(a, false)


func _dist(c) -> float:
	var d: Vector3 = main.player.global_position - c.global_position
	return Vector2(d.x, d.z / T).length()


## 주인공을 놓고, 코요테 한 마리를 오른쪽(동쪽) dx칸에 둔다
func _setup(c, hour: float, dx: float) -> void:
	_release_all()
	main.hud.close_search()
	GameState.hour = hour
	GameState.health = 100.0
	GameState.equipped.weapon = ""
	main.player.global_position = Vector3(-56, 0, 14 * T)
	main.player.velocity = Vector3.ZERO
	main.player.reset_physics_interpolation()
	c._go(C.State.WANDER)
	c.bold = 0.0
	c._calm = 0.0
	c._confronts = 0
	c._bite_cd = 0.0
	c.velocity = Vector3.ZERO
	c.global_position = main.player.global_position + Vector3(dx, 0, 0)
	c._wander_to = c.global_position
	c.home = c.global_position   # 영역 = 놓은 자리 (어슬렁거리다 주인공 쪽으로 오지 않게)
	c._t = 0.0
	_hold_face = Vector3(-1, 0, 0)   # 기본: 코요테에게 등을 보인다
	await _frames(2)


## 첫 물림까지 걸린 시간 (최대 limit초). 물리지 않으면 -1
func _time_to_bite(limit: float) -> float:
	var h0 := GameState.health
	var t := 0.0
	while t < limit:
		await get_tree().physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		if GameState.health < h0:
			return t
	return -1.0


func run(m, t) -> void:
	main = m
	tour = t
	GameState.time_running = false
	GameState.survival_enabled = false
	GameState.threats_enabled = true
	main.aim_override = null
	await _frames(10)

	# --- 무리 크기: 혼자 또는 둘
	var groups := {}
	for c in get_tree().get_nodes_in_group("coyote"):
		var g: String = c.key.split("/")[0]
		groups[g] = groups.get(g, 0) + 1
	check(groups.values().all(func(n): return n <= 2), "무리는 1~2마리: %s" % str(groups))

	var west: Array = get_tree().get_nodes_in_group("coyote").filter(func(c): return c.key.begins_with("west"))
	var c = west[0]
	var home0: Vector3 = c.home
	var mate = west[1] if west.size() > 1 else null
	for o in get_tree().get_nodes_in_group("coyote"):   # 혼자 시험: 나머지는 멈춰 둔다
		if o != c:
			o.set_physics_process(false)
			o.global_position += Vector3(0, 0, 400)

	# --- A. 한낮: 바로 달려들지 않고 간을 본다 → 등 뒤에서 낮게 물고 바로 빠진다
	await _setup(c, 13.0, 5.5)
	await _secs(1.0)
	check(c.state == C.State.STALK, "알아채면 먼저 간을 본다 (state=%d)" % c.state)
	var h0 := GameState.health
	var min_d := 99.0
	for i in 4 * 60:
		await get_tree().physics_frame
		min_d = minf(min_d, _dist(c))
	check(GameState.health == h0 and min_d > 2.5, "처음 4초는 물지 않고 거리를 둔다 (최소 거리 %.1f)" % min_d)
	var t_mid := await _time_to_bite(40.0)
	check(t_mid > 0.0, "등을 보이고 있으면 결국 달려들어 문다 (알아챈 뒤 %.1f초)" % (t_mid + 5.0))
	check(is_equal_approx(100.0 - GameState.health, C.BITE_DAMAGE), "가벼운 물림 한 번 = %.0f" % (100.0 - GameState.health))
	await _secs(1.4)
	check(c.state in [C.State.BACKOFF, C.State.STALK] and _dist(c) > 2.5, "물고 바로 물러난다 (state=%d, 거리 %.1f)" % [c.state, _dist(c)])
	check(GameState.health == 100.0 - C.BITE_DAMAGE, "매달려 계속 물지 않는다")
	await tour._shot("ca2_backed_off", 13.0)

	# --- B. 쪼그려 뒤지는 중이면 훨씬 빨리 대담해지고, 물리면 조사 창이 닫힌다
	await _setup(c, 13.0, 5.5)
	await tour._shot("ca1_stalk_noon", 13.0)
	await _setup(c, 13.0, 5.5)
	main.hud.open_search("테스트", PackedStringArray())
	await _frames(3)
	var t_search := await _time_to_bite(40.0)
	check(t_search > 0.0 and t_search < (t_mid + 5.0) * 0.6, "뒤지는 중엔 더 빨리 문다 (%.1f초 vs 서 있을 때 %.1f초)" % [t_search, t_mid + 5.0])
	await _frames(3)
	check(not main.hud.window_open, "물리면 조사 창이 닫힌다")

	# --- C. 마주 보고 서 있으면 머뭇거린다 (15초 동안 물지 않음)
	await _setup(c, 18.5, 5.5)
	var faced := true
	for i in 15 * 60:
		await get_tree().physics_frame
		var d: Vector3 = c.global_position - main.player.global_position
		d.y = 0
		_hold_face = d.normalized()
		if GameState.health < 100.0:
			faced = false
			break
	check(faced, "마주 보고 있으면 달려들지 않는다 (bold=%.2f)" % c.bold)
	await tour._shot("ca3_faced_dusk", 18.5)

	# --- D. 마주 보며 다가가면 물러난다
	_hold_face = Vector3.ZERO
	c.global_position = main.player.global_position + Vector3(5.0, 0, 0)
	c._go(C.State.STALK)
	await _frames(2)
	_act("move_right", true)
	var fled := false
	for i in int(2.5 * 60):
		await get_tree().physics_frame
		if c.state == C.State.FLEE:
			fled = true
			break
	_act("move_right", false)
	check(fled and c.last_reason == "confronted", "맞서서 다가가면 달아난다 (reason=%s)" % c.last_reason)
	var d0 := _dist(c)
	await _secs(1.0)
	check(_dist(c) > d0 + 2.0, "실제로 멀어진다 (%.1f → %.1f)" % [d0, _dist(c)])

	# --- E. 질주해 도망치면 쫓아온다
	await _setup(c, 13.0, 5.5)
	await _secs(1.0)
	_act("move_left", true)
	_act("sprint", true)
	var chased := false
	for i in 2 * 60:
		await get_tree().physics_frame
		if c.state == C.State.CHASE:
			chased = true
			break
	await tour._shot("ca4_chase", 13.0)
	_release_all()
	check(chased, "도망치면 쫓는다 (state=%d, reason=%s)" % [c.state, c.last_reason])

	# --- F. 시간대: 해 질 녘엔 한낮보다 멀리서 알아챈다
	await _setup(c, 13.0, 9.5)
	await _secs(1.5)
	var noon_state: int = c.state

	await _setup(c, 18.5, 9.5)
	await _secs(1.5)
	check(noon_state == C.State.WANDER and c.state == C.State.STALK, "9.5칸: 한낮엔 못 알아채고(%d) 해 질 녘엔 알아챈다(%d)" % [noon_state, c.state])
	check(C.activity_at(6.0) == 1.0 and C.activity_at(19.0) == 1.0 and C.activity_at(13.0) < 0.5, "새벽·황혼 활동도 최대, 한낮 최저")

	# --- G. 총소리: 빗나가도 놀라 달아난다
	await _setup(c, 18.5, 6.0)
	await _secs(1.0)
	GameState.equipped.weapon = "산탄총"
	GameState.ammo = 4
	main.aim_override = main.player.global_position + Vector3(0, 0.9, 8)   # 코요테 반대쪽(아래)으로 쏜다
	await _frames(6)
	main._fire_cd = 0.0
	main.fire_shotgun()
	await _frames(2)
	check(c.state == C.State.FLEE and not c.is_dead(), "빗나간 총소리에 달아난다 (state=%d)" % c.state)
	main.aim_override = null
	GameState.equipped.weapon = ""

	# --- H. 짝: 둘이 반대 방향으로 돌고, 한 번에 한 마리만 달려든다
	if mate:
		mate.set_physics_process(true)
		mate.global_position = main.player.global_position + Vector3(-5.0, 0, 0)
		mate._go(C.State.WANDER)
		await _setup(c, 18.5, 5.5)
		mate.global_position = main.player.global_position + Vector3(-5.0, 0, 1.0)
		mate.bold = 0.0
		mate._calm = 0.0
		mate._go(C.State.WANDER)
		await _secs(1.0)
		check(c.state == C.State.STALK and mate.state == C.State.STALK and c._orbit_dir != mate._orbit_dir, "짝은 같이 간을 보며 반대 방향으로 돈다 (%d/%d, %.0f/%.0f, %s/%s)" % [c.state, mate.state, c._orbit_dir, mate._orbit_dir, c.last_reason, mate.last_reason])
		var both := false
		main.hud.open_search("테스트", PackedStringArray())
		for i in 12 * 60:
			await get_tree().physics_frame
			var busy := [c, mate].filter(func(x): return x.state in [C.State.RUSH, C.State.BITE])
			if busy.size() > 1:
				both = true
		check(not both, "둘이 동시에 달려들지 않는다")
		await tour._shot("ca5_pair", 18.5)
		main.hud.close_search()

	_release_all()
	_hold_face = Vector3.ZERO
	c.home = home0
	print("COYOTE RESULT: %d ok, %d fail" % [oks, fails])
