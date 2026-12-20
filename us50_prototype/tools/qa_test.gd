extends Node
## QA 자동 점검: 모든 레벨의 조사 지점·문·스폰 위치를 실제 입력으로 확인한다.
## 실행: godot --path . -- --tour --qa --out=DIR

const T := 1.41421356
const LEVELS := {
	"res://scenes/levels/field.tscn": "start",
	"res://scenes/levels/station_interior.tscn": "entrance",
	"res://scenes/levels/motel_room.tscn": "entrance",
	"res://scenes/levels/camper_interior.tscn": "entrance",
	"res://scenes/levels/store_interior.tscn": "entrance",
	"res://scenes/levels/train_car.tscn": "entrance",
	"res://scenes/levels/loco_cab.tscn": "entrance",
}
var main
var fails := 0
var oks := 0


func fail(msg: String) -> void:
	fails += 1
	print("QA FAIL: ", msg)


func ok() -> void:
	oks += 1


func run(m) -> void:
	main = m
	GameState.survival_enabled = false
	for path in LEVELS:
		main.load_level(path, LEVELS[path])
		await _frames(6)
		print("QA level ", path.get_file())
		await _check_spawns(path)
		await _check_props()
	await _check_doors()
	print("QA SUMMARY ok=%d fail=%d" % [oks, fails])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
		await get_tree().physics_frame


func _put(p: Vector3) -> void:
	main.player.global_position = Vector3(p.x, 0, p.z)
	main.player.velocity = Vector3.ZERO
	main.player.reset_physics_interpolation()


func _act(a: String, on: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = a
	ev.pressed = on
	Input.parse_input_event(ev)


## 스폰 지점에서 네 방향으로 움직일 수 있어야 한다 (벽 속에 끼지 않음)
func _check_spawns(path: String) -> void:
	var marks := {}
	for mk in main.level.get_node("Spawns").get_children():
		marks[String(mk.name)] = mk.global_position
	for mk_name in marks:
		var mk_pos: Vector3 = marks[mk_name]
		var free_dirs := 0
		for a in ["move_up", "move_down", "move_left", "move_right"]:
			_put(mk_pos)
			await _frames(2)
			var before: Vector3 = main.player.global_position
			_act(a, true)
			await _frames(10)
			_act(a, false)
			await _frames(1)
			if main.player.global_position.distance_to(before) > 0.15:
				free_dirs += 1
			if main.busy or main.level.scene_file_path != path:
				free_dirs += 1   # 출구 매트로 나간 것도 움직인 것
				await get_tree().create_timer(0.8).timeout
				main.load_level(path, LEVELS[path])
				await _frames(6)
		if free_dirs < 2:
			fail("%s 스폰 '%s'에서 움직일 수 있는 방향 %d개 (끼임?)" % [path.get_file(), mk_name, free_dirs])
		else:
			ok()


## 모든 상호작용 물체: 근처에 서서 바라보면 대상이 되고, 조사는 E 한 번에 창이 열려야 한다
func _check_props() -> void:
	var props: Array = []
	for n in get_tree().get_nodes_in_group("interactable"):
		if main.level.is_ancestor_of(n):
			props.append(n)
	var lvl: Node = main.level
	for prop in props:
		if main.level != lvl:
			fail("조사 중 레벨이 바뀜 (%s)" % GameState.current_level)
			return
		if not is_instance_valid(prop) or not prop.is_in_group("interactable"):
			continue
		var found := false
		var b: Basis = prop.global_basis
		var half: Vector3 = prop.size * 0.5
		for d in [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]:
			var off: Vector3 = b * Vector3(d.x * (half.x + 0.42), 0, d.z * (half.z + 0.42))
			var p: Vector3 = prop.global_position + off
			_put(p)
			main.aim_override = prop.global_position + Vector3(0, 0.9, 0)
			await _frames(4)
			if main.target == prop:
				found = true
				break
		if not found:
			fail("%s: '%s' (%s) 근처 어디에서도 대상이 안 됨" % [GameState.current_level, prop.display_name, prop.name])
			continue
		if prop.kind == BoxProp.Kind.SEARCH and (prop.special != "" or (prop.requires_flag != "" and not GameState.flags.get(prop.requires_flag, false))):
			# 특수 동작·잠긴 곳: E를 눌러도 조사 창 대신 알림만 나와야 한다
			_act("interact", true)
			await _frames(2)
			_act("interact", false)
			await _frames(2)
			if main.hud.window_open or main.busy:
				fail("%s: '%s' 특수/잠김인데 창이 열리거나 멈춤" % [GameState.current_level, prop.display_name])
				main.hud.close_search()
			else:
				ok()
		elif prop.kind == BoxProp.Kind.SEARCH:
			if main.target != prop:
				fail("%s: '%s' 대상이 흔들림 (%s)" % [GameState.current_level, prop.display_name, main.target.display_name if main.target else "없음"])
				continue
			_act("interact", true)
			await _frames(2)
			_act("interact", false)
			await _frames(2)
			if not main.hud.window_open:
				fail("%s: '%s' E 눌러도 조사 창이 안 열림" % [GameState.current_level, prop.display_name])
			else:
				ok()
				main.hud.take_all_requested.emit()
				main.hud.close_search()
				main.hud.close_reader()
				await _frames(2)
		else:
			ok()
	main.aim_override = null


## 필드의 모든 문: 들어가서 실내 출구 매트로 걸어 나오면 원래 문 앞으로 돌아와야 한다
func _check_doors() -> void:
	main.load_level("res://scenes/levels/field.tscn", "start")
	await _frames(6)
	var doors: Array = []
	for n in get_tree().get_nodes_in_group("interactable"):
		if main.level.is_ancestor_of(n) and n.kind == BoxProp.Kind.DOOR:
			doors.append(n.get_path())
	for dp in doors:
		main.load_level("res://scenes/levels/field.tscn", "start")
		await _frames(6)
		var door = get_node_or_null(dp)
		if door == null:
			fail("문 노드 없음 %s" % dp)
			continue
		var name: String = door.display_name
		var tgt: String = door.target_level
		var door_pos: Vector3 = door.global_position
		main._use_door(door)
		await get_tree().create_timer(1.0).timeout
		if main.level.scene_file_path != tgt:
			fail("문 '%s' → %s 로 가지 않음 (지금 %s)" % [name, tgt.get_file(), main.level.scene_file_path.get_file()])
			continue
		# 출구 매트로 걸어 나가기
		_act("move_down", true)
		var t := 0.0
		while t < 4.0 and main.level.is_interior:
			await get_tree().process_frame
			t += get_process_delta_time()
		_act("move_down", false)
		await get_tree().create_timer(0.8).timeout
		if main.level.is_interior:
			fail("문 '%s': 실내에서 아래로 걸어도 밖으로 안 나가짐" % name)
		else:
			var d: float = main.player.global_position.distance_to(door_pos)
			if d > 4.0:
				fail("문 '%s': 나왔을 때 문에서 %.1f 떨어진 곳에 나옴" % [name, d])
			else:
				print("QA door '%s' 왕복 OK (문과 거리 %.1f)" % [name, d])
				ok()
