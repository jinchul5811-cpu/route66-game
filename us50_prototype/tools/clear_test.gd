extends Node
## 데모 탈출 루트 자동 클리어 테스트: 실제 입력(E, 이동)으로 처음부터 엔딩까지.
## 실행: godot --path . -- --tour --clear --out=DIR

const T := 1.41421356
const FIELD := "res://scenes/levels/field.tscn"
var main
var tour
var fails := 0
var oks := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		oks += 1
		print("CLEAR OK: ", msg)
	else:
		fails += 1
		print("CLEAR FAIL: ", msg)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
		await get_tree().physics_frame


func _act(a: String, on: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = a
	ev.pressed = on
	Input.parse_input_event(ev)


func _tap(a: String) -> void:
	_act(a, true)
	await _frames(2)
	_act(a, false)
	await _frames(2)


func _put(p: Vector3) -> void:
	main.player.global_position = Vector3(p.x, 0, p.z)
	main.player.velocity = Vector3.ZERO
	main.player.reset_physics_interpolation()


func _find(display: String) -> BoxProp:
	for n in get_tree().get_nodes_in_group("interactable"):
		if main.level.is_ancestor_of(n) and n.display_name == display:
			return n
	return null


## 물체 옆에 서서 바라보고 E. 조사 창이 열리면 모두 가져간다. 읽기 창은 열린 채로 둔다.
func use(display: String, take := true) -> bool:
	var prop := _find(display)
	if prop == null:
		check(false, "'%s' 없음 (%s)" % [display, GameState.current_level])
		return false
	var b: Basis = prop.global_basis
	var half: Vector3 = prop.size * 0.5
	var found := false
	for d in [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]:
		_put(prop.global_position + b * Vector3(d.x * (half.x + 0.42), 0, d.z * (half.z + 0.42)))
		main.aim_override = prop.global_position + Vector3(0, 0.9, 0)
		await _frames(4)
		if main.target == prop:
			found = true
			break
	if not found:
		check(false, "'%s' 대상이 안 됨" % display)
		return false
	await _tap("interact")
	await _frames(3)
	if take and main.hud.window_open:
		main.hud.take_all_requested.emit()
		await _frames(2)
		main.hud.close_search()
		await _frames(2)
	return true


func _close_reader(shot := "") -> void:
	if shot != "":
		await tour._shot(shot, GameState.hour)
	await _tap("interact")   # 읽기 창 E로 닫기
	await _frames(2)


func _go(path: String, spawn: String) -> void:
	main.load_level(path, spawn)
	await _frames(8)


func has(item: String) -> bool:
	return item in GameState.inventory


func run(m, t) -> void:
	main = m
	tour = t
	GameState.reset()
	GameState.time_running = false
	GameState.survival_enabled = false
	GameState.threats_enabled = false   # 진행 경로만 확인 (코요테는 --coyote 투어에서 따로)
	GameState.hour = 10.0
	await _go(FIELD, "start")
	main.aim_override = null
	check(GameState.objective_text().begins_with("오토바이는"), "시작 목표 표시: " + GameState.objective_text())
	await tour._shot("70_start_objective", 10.0)

	# --- 트럭: 아무것도 없으면 시동 안 걸림 (건너편 미리 확인)
	await use("정비반 픽업트럭 (시동 걸기)")
	check(not main.ending_shown and not main.busy, "빈손으로 트럭 E: 엔딩 안 됨")
	await tour._shot("71_truck_missing", 10.0)

	# --- 기관차 운전실: 일기 전엔 사물함이 잠겨 있다 (문은 E로 실제로 통과)
	await _go(FIELD, "loco_door")
	await use("기관차 운전실에 들어가기")
	await get_tree().create_timer(1.0).timeout
	check(GameState.current_level == "loco_cab", "기관차 문 → 운전실 (%s)" % GameState.current_level)
	await use("기관사 사물함")
	check(not main.hud.window_open and not has(GameState.TRUCK_KEY), "일기 전 사물함 잠김")
	await tour._shot("72_locker_locked", 10.0)
	await use("운전 제어대")
	check(has("기관사 모자"), "운전 제어대: 기관사 모자")

	# --- 모텔 백골: 일기장 → 읽기 창 자동 → diary_read
	await _go("res://scenes/levels/motel_room.tscn", "entrance")
	await use("백골 시체")
	check(main.hud.reader_open, "일기장 줍자 읽기 창 열림")
	await _close_reader("73_diary")
	check(GameState.flags.get("diary_read", false), "diary_read 플래그")
	check(GameState.objective_text().contains("0507"), "목표에 열쇠 힌트: " + GameState.objective_text())

	# --- 운전실 다시: 사물함 열림 → 열쇠
	await _go("res://scenes/levels/loco_cab.tscn", "entrance")
	await tour._shot("74_loco_cab", 10.0)
	await use("기관사 사물함")
	check(has(GameState.TRUCK_KEY), "사물함에서 정비반 트럭 열쇠")

	# --- 화물칸: 철도 노선도 → 지도에 정비 기지
	await _go(FIELD, "start")
	await use("버려진 화물칸")
	check(main.hud.reader_open, "노선도 읽기 창")
	await _close_reader()
	check(GameState.discovered.has("철도 정비 기지"), "지도에 정비 기지 표시")

	# --- 캠핑카: 사진(메모) + 깔개 밑 배터리 + 고무 호스
	await _go("res://scenes/levels/camper_interior.tscn", "entrance")
	await use("접이식 침대")
	check(main.hud.reader_open, "사진 읽기 창")
	await _close_reader("75_photo_memo")
	await use("간이 주방 찬장")
	check(has("고무 호스"), "찬장: 고무 호스")
	await use("바닥 깔개")
	check(GameState.carrying_battery(), "바닥 깔개: 자동차 배터리")
	await tour._shot("76_battery", 10.0)
	# 배터리를 들면 달리기 불가
	main.player.global_position.x = 0.0
	_act("sprint", true)
	_act("move_left", true)
	await _frames(10)
	check(not GameState.sprinting, "배터리 들고 달리기 불가")
	_act("move_left", false)
	_act("sprint", false)

	# --- 배터리를 든 채 쓰러지면 캠핑카로 돌아간다
	GameState.damage(1000.0, "테스트")
	await get_tree().create_timer(3.5).timeout
	check(not GameState.carrying_battery(), "쓰러지면 배터리 잃음")
	check(GameState.looted.get(GameState.BATTERY_HOME, PackedStringArray()).has(GameState.BATTERY), "배터리가 캠핑카 바닥 수납칸으로 돌아감")
	await _go("res://scenes/levels/camper_interior.tscn", "entrance")
	await use("바닥 깔개")
	check(GameState.carrying_battery(), "배터리 다시 들기")

	# --- 기름: 대체 경로(호스) → 폐차 연료 탱크
	await _go(FIELD, "start")
	await use("드럼통")
	check(has("빈 기름통"), "드럼통: 빈 기름통")
	await use("폐차 연료 탱크 (호스로 빼기)")
	check(has("휘발유 반 통"), "호스로 폐차에서 휘발유 반 통")
	# 정석 경로도 확인하려고 반 통을 빈 통으로 되돌림 (테스트용)
	GameState.inventory[GameState.inventory.find("휘발유 반 통")] = "빈 기름통"
	await use("주유기 (기름 넣기)")
	check(not has("휘발유 든 기름통"), "발전기 꺼져 있으면 주유 안 됨")
	await use("발전기")
	check(GameState.power.get("station", false), "발전기 켬")
	await use("주유기 (기름 넣기)")
	check(has("휘발유 든 기름통"), "주유기: 휘발유 든 기름통")

	# --- 오아시스 물 뜨기
	GameState.inventory.append("빈 물병")
	await use("오아시스 물가 (물 뜨기)")
	check(has("흙탕물 한 병"), "오아시스: 흙탕물 한 병")
	await tour._shot("77_oasis", 10.0)
	check(GameState.objective_text().contains("철교"), "세 가지 모음 목표: " + GameState.objective_text())

	# --- 철교를 걸어서 건넌다 (배터리 때문에 걷기만)
	main.aim_override = null
	_put(Vector3(77, 0, -19 * T))
	await _frames(3)
	_act("move_right", true)
	var t0 := 0.0
	while t0 < 25.0 and main.player.global_position.x < 120.0 and not main.busy:
		await get_tree().process_frame
		t0 += get_process_delta_time()
	_act("move_right", false)
	await _frames(3)
	check(main.player.global_position.x >= 120.0 and GameState.current_level == "field" and GameState.carrying_battery(),
		"배터리 들고 철교 도보 횡단 (x=%.1f, %.0f초)" % [main.player.global_position.x, t0])
	await tour._shot("78_depot", 10.0)

	# --- 트럭 시동 → 엔딩
	_put(Vector3(124.5, 0, -12.0 * T))
	await _frames(20)
	await tour._shot("78b_truck", 10.0)
	await use("정비반 픽업트럭 (시동 걸기)")
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(tour._out_dir().path_join("79_truck_start.png"))
	var t1 := 0.0
	while t1 < 10.0 and not main.ending_shown:
		await get_tree().process_frame
		t1 += get_process_delta_time()
	check(main.ending_shown and GameState.flags.get("cleared", false), "엔딩 화면")
	await tour._shot("80_demo_end", 10.0)

	# --- 처음부터 다시
	main.hud.restart_requested.emit()
	await get_tree().create_timer(1.5).timeout
	check(GameState.inventory.is_empty() and GameState.flags.is_empty() and GameState.current_level == "field" and not main.busy and main.player.visible,
		"처음부터: 초기화 후 오토바이 옆")
	print("CLEAR SUMMARY ok=%d fail=%d" % [oks, fails])
