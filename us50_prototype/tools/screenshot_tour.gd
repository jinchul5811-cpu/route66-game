extends Node
## 스크린샷 자동 촬영: godot --path . -- --tour --out=/경로
## 시간·날씨·장소를 바꿔 가며 PNG를 저장하고 종료한다.

const T := 1.41421356
var main

func _ready() -> void:
	main = get_parent()
	_run()


func _out_dir() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			return a.substr(6)
	return OS.get_user_data_dir()


func _place(x: float, z: float, aim_x: float, aim_z: float) -> void:
	main.player.global_position = Vector3(x, 0, z * T)
	main.player.reset_physics_interpolation()
	main.aim_override = Vector3(aim_x, 0.9, aim_z * T)
	var fd := Vector3(aim_x - x, 0, (aim_z - z) * T)
	if fd.length() > 0.1:
		main.player.facing = fd.normalized()


func _shot(name: String, hour: float, storm := 0.0, flash := false) -> void:
	GameState.hour = hour
	GameState.storm = storm
	GameState.storm_target = storm
	GameState.flashlight_on = flash
	for i in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(_out_dir().path_join(name + ".png"))
	print("saved ", name)


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(_out_dir().path_join(name + ".png"))
	# 주인공 둘레 확대본
	var p: Vector2 = main.camera.unproject_position(main.player.global_position + Vector3(0, 0.7, 0))
	var sp: Vector2 = (p - Vector2(1, 1)) * main.pixel_scale + main.view_clip.position
	var r := Rect2i(int(sp.x) - 170, int(sp.y) - 130, 340, 240).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var z := img.get_region(r)
	z.resize(r.size.x * 3, r.size.y * 3, Image.INTERPOLATE_NEAREST)
	z.save_png(_out_dir().path_join(name + "_z.png"))
	print("saved ", name)


func _tap(a: String) -> void:
	_act(a, true)
	await get_tree().process_frame
	await get_tree().process_frame
	_act(a, false)


func _act(a: String, on: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = a
	ev.pressed = on
	Input.parse_input_event(ev)


func _press_hold(sec: float) -> void:
	var ev := InputEventAction.new()
	ev.action = "interact"
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().create_timer(sec).timeout
	var up := InputEventAction.new()
	up.action = "interact"
	up.pressed = false
	Input.parse_input_event(up)
	await get_tree().process_frame


func _clouds(c: float) -> void:
	GameState.weather_auto = false
	GameState.clouds = c
	GameState.clouds_target = c


## 주인공 주변만 잘라 연속 저장 (GIF용)
func _crop_frames(prefix: String, n: int, every := 2) -> void:
	for i in n:
		for k in every:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var c: Vector2 = main.camera.unproject_position(main.player.global_position + Vector3(0, 0.8, 0))
		c = c * main.pixel_scale + main.view_clip.position - Vector2.ONE * main.pixel_scale * main.MARGIN
		var r := Rect2i(int(c.x) - 160, int(c.y) - 170, 320, 300)
		img.get_region(r).save_png(_out_dir().path_join("%s_%03d.png" % [prefix, i]))
		print("FOOT ", prefix, " ", i, " row=", main.player._row, " mode=", main.player._anim_mode, " fix=", main.player._foot_fix, " off=", main.player.sprite.offset.y, " vel=", main.player.velocity.snapped(Vector3.ONE * 0.1), " face=", main.player.facing.snapped(Vector3.ONE * 0.1))


func _run() -> void:
	GameState.time_running = false
	if "--tone" in OS.get_cmdline_user_args():
		# v54: 캐릭터 톤 전후 비교. 낮·해 질 녘·밤, 주유소 차양 그늘, 코요테
		_clouds(0.0)
		GameState.threats_enabled = false
		for sp in [["t1_noon", 4.0, 3.0, 13.0, false], ["t2_afternoon", 4.0, 3.0, 16.5, false], ["t3_dusk", 4.0, 3.0, 17.9, false], ["t4_night", 4.0, 3.0, 22.0, true], ["t5_canopy_shade", 3.0, -0.6, 13.0, false], ["t6_canopy_dusk", 3.0, -0.6, 17.5, false]]:
			_place(sp[1], sp[2], sp[1] + 1.0, sp[2] + 3.0)
			await _shot(sp[0], sp[3], 0.0, sp[4])
		GameState.threats_enabled = true
		for t in [["t7_coyote_noon", 13.0, false], ["t8_coyote_dusk", 17.9, false], ["t9_coyote_night", 22.0, true]]:
			main.load_level("res://scenes/levels/field.tscn", "start")
			await get_tree().create_timer(0.3).timeout
			GameState.hour = t[1]
			_place(-54.0, 14.0, -60.0, 16.0)
			main.aim_override = Vector3(-60.0, 0.9, 16.0 * T)
			await get_tree().create_timer(1.0).timeout
			await _shot(t[0], t[1], 0.0, t[2])
		get_tree().quit()
		return
	if "--armedwest" in OS.get_cmdline_user_args():
		# 총 들고 왼쪽(서)으로 걷기, 달리다 멈추기 (v79: 걷기 칸의 권총 든 팔 확인)
		GameState.threats_enabled = false
		_clouds(0.0)
		GameState.hour = 13.0
		GameState.equipped.weapon = "산탄총"
		_place(10.0, 1.0, 4.0, 1.0)
		main.aim_override = null
		for i in 10: await get_tree().process_frame
		main.aim_override = main.player.global_position + Vector3(-8.0, 0.9, 0.0)
		Input.action_press("move_left")
		await _crop_frames("aw_walk", 20, 2)
		main.aim_override = null
		Input.action_release("move_left")
		for i in 30: await get_tree().process_frame
		_place(14.0, 1.0, 4.0, 1.0)
		Input.action_press("sprint")
		Input.action_press("move_left")
		await _crop_frames("aw_run", 12, 1)
		Input.action_release("move_left")
		Input.action_release("sprint")
		await _crop_frames("aw_stop", 12, 1)
		get_tree().quit()
		return
	if "--motion52" in OS.get_cmdline_user_args():
		GameState.threats_enabled = false
		_clouds(0.0)
		GameState.hour = 13.0
		# 1) 맨손 남쪽 걷다 멈춤 (발 높이 튐)
		_place(4.0, 1.0, 4.0, 6.0)
		main.aim_override = null
		Input.action_press("move_down")
		await _crop_frames("m1_south_stop", 14)
		Input.action_release("move_down")
		await _crop_frames("m1b_south_stop", 10)
		# 2) 총 들고 동쪽 조준, 남쪽으로 옆걸음
		GameState.equipped.weapon = "산탄총"
		_place(4.0, 1.0, 4.0, 6.0)
		for i in 10: await get_tree().process_frame
		main.aim_override = main.player.global_position + Vector3(8.0, 0.9, 0.0)
		Input.action_press("move_down")
		await _crop_frames("m2_armed_strafe", 16)
		Input.action_release("move_down")
		await _crop_frames("m2b_armed_stop", 8)
		# 3) 총 들고 서쪽으로 달리다 급정지
		_place(10.0, 1.0, 4.0, 1.0)
		main.aim_override = null
		main.player.running = true
		Input.action_press("sprint")
		Input.action_press("move_left")
		await _crop_frames("m3_armed_run", 10)
		Input.action_release("move_left")
		Input.action_release("sprint")
		await _crop_frames("m3b_armed_skid", 14)
		get_tree().quit()
		return
	if "--clouds" in OS.get_cmdline_user_args():
		GameState.cloud_offset = Vector2(20, 5)
		_place(2.0, 3.0, 2.0, 6.0)
		_clouds(0.0)
		await _shot("c0_station_clear", 12.0)
		_clouds(0.5)
		await _shot("c1_station_clouds", 12.0)
		_clouds(0.75)
		await _shot("c2_station_overcast", 12.0)
		_clouds(0.5)
		await _shot("c3_station_afternoon", 16.5)
		await _shot("c4_station_sunset", 18.2)
		_place(30, 1.0, 30, -6)
		await _shot("c5_motel", 13.0)
		_place(-27, 3.5, -27, -3)
		await _shot("c6_oasis", 14.0)
		_place(25, -11.5, 23, -16.4)
		await _shot("c7_train", 15.0)
		await _shot("c8_storm_mix", 13.0, 0.6)
		# 흐르는 모습: 같은 자리에서 오프셋만 옮겨 프레임을 찍는다 (GIF용)
		_place(4.0, 3.0, 4.0, 6.0)
		for i in 24:
			GameState.cloud_offset += Vector2(1.2, 0.4)
			await _shot("anim_%02d" % i, 13.0)
		# 그늘 판정: 주인공 위치가 그늘이면 더위가 줄어든다
		var hits := 0
		for i in 60:
			GameState.cloud_offset += Vector2(3.1, 1.7)
			await get_tree().process_frame
			if GameState.under_cloud > 0.5:
				hits += 1
		print("CLOUD under_cloud hits: ", hits, "/60  heat: ", GameState.heat())
		get_tree().quit()
		return
	await get_tree().process_frame
	if "--etest" in OS.get_cmdline_user_args():
		_place(-1.6, -2.4, -1.6, -3.3)
		await get_tree().create_timer(0.3).timeout
		await _press_hold(0.05)
		print("tap E opened: ", main.hud.window_open)
		get_tree().quit()
		return
	if "--gun" in OS.get_cmdline_user_args():
		GameState.equipped.weapon = "산탄총"
		GameState.ammo = 4
		var spots := [["g1_right", 8.0, 3.0], ["g2_downleft", 1.0, 7.0], ["g3_up", 4.0, -2.0], ["g4_left", -1.0, 3.0]]
		for sp in spots:
			_place(4.0, 3.0, 4.0, 6.0)     # 몸은 남쪽을 봄
			main.aim_override = Vector3(sp[1], 0.9, sp[2] * T)
			await _shot(sp[0], 13.0)
		_place(4.0, 3.0, 4.0, 6.0)
		main.aim_override = Vector3(8.0, 0.9, 4.0 * T)
		for i in 10:
			await get_tree().process_frame
		main.fire_shotgun()
		await get_tree().process_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_out_dir().path_join("g5_fire.png"))
		await get_tree().create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_out_dir().path_join("g6_shell.png"))
		# 총 든 채 왼쪽으로 물러나며 오른쪽 조준 (몸은 조준 방향, 다리는 걷기)
		main.aim_override = Vector3(10.0, 0.9, 3.0 * T)
		Input.action_press("move_left")
		await get_tree().create_timer(0.45).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_out_dir().path_join("g7_backpedal.png"))
		Input.action_release("move_left")
		# 총 든 채 위로 달리기
		main.aim_override = main.player.global_position + Vector3(0, 0.9, -6.0)
		main.player.running = true
		Input.action_press("move_up")
		await get_tree().create_timer(0.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_out_dir().path_join("g8_run.png"))
		Input.action_release("move_up")
		get_tree().quit()
		return
	if "--mesasun" in OS.get_cmdline_user_args():
		# v63: 시간대별 메사 명암 방향 (아침 → 낮 → 늦은 오후 → 해질녘)
		GameState.threats_enabled = false
		for sp in [["ms_mesa0", -99.78, -59.40 + 9.0], ["ms_mesa4", 39.70, 59.40 + 7.0]]:
			_place(sp[1], sp[2] / T, sp[1], sp[2] / T - 3.0)
			for h in [7.5, 10.0, 13.0, 16.0, 18.0]:
				await _shot(sp[0] + "_%02d" % int(h * 10), h)
		get_tree().quit()
		return
	if "--tripomesa" in OS.get_cmdline_user_args():
		# v60: Tripo 메사 비교 (메사 바로 남쪽에서)
		GameState.threats_enabled = false
		for sp in [["tm_mesa0", -99.78, -59.40 + 9.0], ["tm_mesa4", 39.70, 59.40 + 7.0], ["tm_mesa2", 149.79, 50.91 + 9.0]]:
			_place(sp[1], sp[2] / T, sp[1], sp[2] / T - 3.0)
			await _shot(sp[0] + "_day", 11.0)
			await _shot(sp[0] + "_dusk", 18.6)
		get_tree().quit()
		return
	if "--hills" in OS.get_cmdline_user_args():
		# v71: 언덕 (칸 좌표 = 월드 z / 1.414)
		GameState.threats_enabled = false
		for sp in [["hl1_slope", 8.0, 28.0], ["hl2_top", 8.0, 33.2], ["hl3_west", -38.0, 30.4], ["hl4_foot", -20.0, 22.0]]:
			_place(sp[1], sp[2], sp[1], sp[2] - 3.0)
			await _shot(sp[0] + "_day", 11.0)
			await _shot(sp[0] + "_dusk", 17.8)
		get_tree().quit()
		return
	if "--rail" in OS.get_cmdline_user_args():
		# v69: 철길 변화
		GameState.threats_enabled = false
		for sp in [["rl1_west", -58.0, -16.0], ["rl2_mid", -30.0, -16.0], ["rl3_wreck", 55.0, -16.0], ["rl4_east", 140.0, -16.0]]:
			_place(sp[1], sp[2], sp[1], sp[2] - 3.0)
			await _shot(sp[0], 11.0)
		get_tree().quit()
		return
	if "--chasm" in OS.get_cmdline_user_args():
		# v67: 들쭉날쭉한 균열 가장자리 (칸 좌표)
		GameState.threats_enabled = false
		for sp in [["ch5_road", 76.0, 4.0], ["ch6_onbridge", 98.0, -19.0]]:
			_place(sp[1], sp[2], sp[1], sp[2] - 3.0)
			await _shot(sp[0] + "_day", 11.0)
			await _shot(sp[0] + "_dusk", 17.5)
		get_tree().quit()
		return
	if "--terraincut" in OS.get_cmdline_user_args():
		# v77: 메사 뒤(북쪽)에 섰을 때 지형 반투명 (--nocut 이면 v76까지 모습)
		GameState.threats_enabled = false
		for sp in [["tc_mesa2_behind", 149.79, 50.91 - 6.0], ["tc_mesa0_behind", -99.78, -59.40 - 7.0], ["tc_mesa2_front", 149.79, 50.91 + 12.0]]:
			_place(sp[1], sp[2] / T, sp[1], sp[2] / T + 3.0)
			await _shot(sp[0] + "_day", 11.0)
		get_tree().quit()
		return
	if "--finedetail" in OS.get_cmdline_user_args():
		# v73: 지형 가는 결·침식 골 확인 (--nofine 이면 v72 모습)
		GameState.threats_enabled = false
		for sp in [["fd_canyon", 0.0, -20.0 * T, 0.0], ["fd_mesa4", 39.70, 59.40 + 7.0, 0.0], ["fd_mesa0", -99.78, -59.40 + 9.0, 0.0], ["fd_mesa0far", -99.78, -59.40 + 15.0, 0.0], ["fd_mesa2", 149.79, 50.91 + 12.0, 0.0], ["fd_chasm", 74.0, 0.0, 0.0]]:
			_place(sp[1], sp[2] / T, sp[1], sp[2] / T - 3.0)
			await _shot(sp[0] + "_day", 11.0)
			await _shot(sp[0] + "_dusk", 17.8)
		get_tree().quit()
		return
	if "--rockdetail" in OS.get_cmdline_user_args():
		# v59: 협곡벽·메사·절벽 스캔 질감 확인 (--nodetail 이면 질감 없이)
		GameState.threats_enabled = false
		for sp in [["rd_canyon", 0.0, -20.0], ["rd_mesa", 40.0, 34.0], ["rd_chasm", 74.0, 0.0]]:
			_place(sp[1], sp[2], sp[1], sp[2] - 3.0)
			await _shot(sp[0] + "_day", 11.0)
			await _shot(sp[0] + "_dusk", 18.6)
			await _shot(sp[0] + "_night", 22.5, 0.0, true)
		get_tree().quit()
		return
	if "--terrain" in OS.get_cmdline_user_args():
		# v51: 바위·메사·협곡 확인
		GameState.threats_enabled = false
		for sp in [["t1_start_rocks", -16.0, -4.0], ["t2_mesa", 40.0, 34.0], ["t3_canyon", 0.0, -20.0], ["t4_chasm", 74.0, 0.0], ["t5_stones", -40.0, 10.0]]:
			_place(sp[1], sp[2], sp[1], sp[2] - 3.0)
			await _shot(sp[0], 11.0)
		get_tree().quit()
		return
	if "--clip" in OS.get_cmdline_user_args():
		# v51: 물체 앞·뒤에 바짝 붙었을 때 가림 순서
		GameState.threats_enabled = false
		for sp in [["cl1_behind_office", -6.0, -7.32, -6.0, -9.0], ["cl2_front_office", -8.5, -2.6, -8.5, 0.0], ["cl3_behind_pump", 2.5, -1.62 - 0.21, 2.5, -4.0], ["cl4_front_pump", 2.5, -0.75, 2.5, 1.0]]:
			main.player.global_position = Vector3(sp[1], 0, sp[2] * T)
			for i in 12: await get_tree().physics_frame
			_place(main.player.global_position.x, main.player.global_position.z / T, sp[3], sp[4])
			await _shot(sp[0], 11.0)
		get_tree().quit()
		return
	if "--props" in OS.get_cmdline_user_args():
		# v57: 바위·주유기 2D 스프라이트 전후 비교
		GameState.threats_enabled = false
		_place(4.0, 3.2, 4.0, -1.2)
		await _shot("p01_pumps_day", 11.0)
		await _shot("p02_pumps_sunset", 18.3)
		await _shot("p03_pumps_night_flash", 22.5, 0.0, true)
		for sp in [["p04_behind_pump", 2.5, -1.62 - 0.21, 2.5, -4.0], ["p05_front_pump", 2.5, -0.75, 2.5, 1.0]]:
			main.player.global_position = Vector3(sp[1], 0, sp[2] * T)
			for i in 12: await get_tree().physics_frame
			_place(main.player.global_position.x, main.player.global_position.z / T, sp[3], sp[4])
			await _shot(sp[0], 11.0)
		_place(16.0, 5.5, 19.0, 2.0)
		await _shot("p06_crag_day", 11.0)
		await _shot("p07_crag_dusk", 18.6)
		await _shot("p08_crag_night_flash", 22.5, 0.0, true)
		_place(-14.0, -5.0, -18.0, -9.0)
		await _shot("p09_rocks_start", 11.0)
		_place(120.0, -10.0, 120.0, -13.0)
		await _shot("p10_rock_field", 14.0)
		_place(19.0, -0.6, 19.0, -3.0)
		await _shot("p11_behind_crag", 11.0)
		var pump := main.level.get_node_or_null("Props/Canopy/Pump0") as BoxProp
		if pump:
			main.explode(pump)
			_place(4.0, 3.2, 4.0, -1.2)
			await get_tree().create_timer(6.0).timeout
			await _shot("p12_pump_burnt", 11.0)
		get_tree().quit()
		return
	if "--signs" in OS.get_cmdline_user_args():
		# v72: 주유소 간판·가격표·주유기 두께 전후 비교
		GameState.threats_enabled = false
		_place(6.0, 1.5, 6.0, -2.0)
		await _shot("s1_station_day", 11.0)
		await _shot("s2_station_sunset", 18.3)
		await _shot("s3_station_night", 21.5)
		_place(13.0, 2.0, 13.0, -2.0)
		await _shot("s4_pole_price", 13.0)
		_place(-5.5, -1.2, -5.5, -4.0)
		await _shot("s5_office_front", 14.0)
		_place(4.0, 3.2, 4.0, -1.2)
		await _shot("s6_pumps", 11.0)
		_place(7.0, -0.2, 2.5, -1.7)
		await _shot("s7_pumps_side", 15.0)
		get_tree().quit()
		return
	if "--truck" in OS.get_cmdline_user_args():
		# v86: 서부 픽업트럭. 모텔 주차장 운전용(타기 → 달리기·핸들 → 밤 전조등 → 내리기), 정비 기지 탈출 트럭
		GameState.threats_enabled = false
		GameState.time_running = false
		var tr = main.drive_truck
		_place(35.4, 0.1, 37.0, 1.6)
		await _shot("tk01_parked_day", 11.0)
		await _shot("tk02_parked_evening", 17.8)
		GameState.hour = 11.0
		_tap("interact")
		for i in 10: await get_tree().process_frame
		print("truck state: ", tr.state)
		await _snap("tk03_in_cab")
		_act("move_up", true)
		await get_tree().create_timer(1.2).timeout
		await _snap("tk04_driving")
		if "--gif" in OS.get_cmdline_user_args():
			# 바퀴 굴러가는 움직임 확인용 연속 촬영 (주인공=트럭 둘레만 잘라 저장)
			_act("move_left", true)
			for k in 28:
				if k == 14:
					_act("move_left", false)
					_act("move_right", true)
				await get_tree().create_timer(0.07).timeout
				await RenderingServer.frame_post_draw
				var img := get_viewport().get_texture().get_image()
				var p: Vector2 = main.camera.unproject_position(main.player.global_position + Vector3(0, 0.7, 0))
				var sp: Vector2 = (p - Vector2(1, 1)) * main.pixel_scale + main.view_clip.position
				var r := Rect2i(int(sp.x) - 260, int(sp.y) - 190, 520, 380).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
				img.get_region(r).save_png(_out_dir().path_join("gif_%02d.png" % k))
			_act("move_right", false)
		_act("move_left", true)
		await get_tree().create_timer(0.5).timeout
		await _snap("tk05_turn_left_a")
		await get_tree().create_timer(0.6).timeout
		await _snap("tk06_turn_left_b")
		_act("move_left", false)
		_act("move_right", true)
		await get_tree().create_timer(1.0).timeout
		await _snap("tk07_turn_right")
		_act("move_right", false)
		_act("move_up", false)
		_act("move_down", true)
		await get_tree().create_timer(1.4).timeout
		_act("move_down", false)
		await get_tree().create_timer(1.2).timeout
		print("truck speed after brake: ", tr.speed, " pos ", tr.global_position, " heading ", tr.heading)
		GameState.hour = 21.5
		await _shot("tk08_night_headlights", 21.5)
		_tap("interact")
		for i in 10: await get_tree().process_frame
		print("truck state after exit: ", tr.state, " player ", main.player.global_position)
		await _shot("tk09_got_out", 14.0)
		# 정비 기지 탈출 트럭
		_place(121.0, -10.8, 124.0, -13.5)
		await _shot("tk10_depot_day", 11.0)
		await _shot("tk11_depot_evening", 17.8)
		GameState.hour = 11.0
		main.depot_truck.drive_away()
		await get_tree().create_timer(1.3).timeout
		await _snap("tk12_depot_drive_away")
		get_tree().quit()
		return
	if "--car" in OS.get_cmdline_user_args():
		# 주유소 옆 폐차 (첫 차량) 전후 비교용
		GameState.threats_enabled = false
		_place(-10.5, 4.2, -13.0, 1.2)
		await _shot("car_day", 11.0)
		await _shot("car_evening", 17.8)
		_place(4.0, 3.2, 4.0, -1.2)
		await _shot("pump_day", 11.0)
		_place(20.0, -12.5, 20.0, -16.0)
		await _shot("train_loco", 11.0)
		_place(34.0, -10.5, 34.0, -14.0)
		await _shot("train_wreck", 11.0)
		_place(-8.0, -13.5, -8.0, -17.0)
		await _shot("train_boxcar", 11.0)
		var pump := main.level.get_node_or_null("Props/Canopy/Pump0") as BoxProp
		if pump:
			main.explode(pump)
			await get_tree().create_timer(6.0).timeout
			await _shot("pump_burnt", 11.0)
		get_tree().quit()
		return
	if "--hurt" in OS.get_cmdline_user_args():
		# v50: 주인공 피격 동작(맨손·총), 코요테 한 방 사망 → 쓰러짐·핏자국 번짐
		GameState.threats_enabled = false
		GameState.hour = 11.0
		var snap := func(n: String) -> void:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_out_dir().path_join(n + ".png"))
		for pass_ in [0, 1]:
			if pass_ == 1:
				GameState.inventory.append("산탄총")
				GameState.equip(GameState.inventory.find("산탄총"))
			_place(-8.0, 16.0, -8.0, 20.0)
			for i in 30: await get_tree().process_frame
			GameState.damage(3.0, "테스트")
			for k in 4:
				await get_tree().create_timer(0.1).timeout
				await snap.call("h%d_hurt_%d" % [pass_, k])
				print("hurt frame ", main.player.sprite.frame)
			GameState.health = 100.0
		var cs: Array = get_tree().get_nodes_in_group("coyote")
		var c = cs[0]
		c.global_position = main.player.global_position + Vector3(2.5, 0, 0.6)
		c.reset_physics_interpolation()
		for i in 10: await get_tree().physics_frame
		c.hit(1, Vector3(1, 0, 0.2))
		for tt in [0.15, 0.6, 1.4, 3.0, 7.5]:
			await get_tree().create_timer(tt - (0.0 if tt == 0.15 else 0.0)).timeout
			await snap.call("k_dead_%03d" % int(tt * 10))
			print("t ", tt, " anim ", c._anim_t, " vel ", c.velocity.length(), " pool ", c._pool, " sp ", c._pool.get_instance_shader_parameter("spread") if c._pool else -1, " full ", c._pool_full)
		print("coyote dead: ", c.is_dead(), " rec: ", GameState.coyotes_dead.get(c.key))
		get_tree().quit()
		return
	if "--search" in OS.get_cmdline_user_args():
		# 조사 동작: 상자 앞에서 쪼그려 앉아 뒤지고 일어선다 (맨손, 총 든 채)
		GameState.threats_enabled = false
		GameState.hour = 11.0
		var prop: BoxProp = null
		for n in get_tree().get_nodes_in_group("interactable"):
			var bp := n as BoxProp
			if bp and bp.loot.size() > 0 and bp.kind != BoxProp.Kind.DOOR and main.level.is_ancestor_of(bp) and bp.global_position.distance_to(Vector3(0, 0, 0)) < 30.0:
				prop = bp
				break
		print("search prop: ", prop.name if prop else "none")
		for pass_ in [0, 1]:
			if pass_ == 1:
				GameState.inventory.append("산탄총")
				GameState.equip(GameState.inventory.find("산탄총"))
			var pp := prop.global_position + Vector3(0, 0, 1.2)
			main.player.global_position = Vector3(pp.x, 0, pp.z)
			main.player.facing = Vector3(0, 0, -1)
			main.aim_override = prop.global_position
			for i in 20: await get_tree().process_frame
			main._open_search(prop)
			for tt in [0.15, 0.5, 1.2]:
				await get_tree().create_timer(tt).timeout
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(_out_dir().path_join("se%d_open_%d.png" % [pass_, int(tt * 100)]))
				print("frame ", main.player.sprite.frame, " armed ", main.player.armed)
			main.hud.close_search()
			await get_tree().create_timer(0.2).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_out_dir().path_join("se%d_standing.png" % pass_))
			await get_tree().create_timer(0.6).timeout
			print("after frame ", main.player.sprite.frame, " armed ", main.player.armed)
		get_tree().quit()
		return
	if "--moon" in OS.get_cmdline_user_args():
		# 총 든 채 뒷걸음질·질주·질주 중 사격, 뒤돌아 걷기
		GameState.threats_enabled = false
		GameState.hour = 11.0
		GameState.inventory.append("산탄총")
		GameState.inventory.append("산탄 (4발)")
		GameState.equip(GameState.inventory.find("산탄총"))
		GameState.ammo = 4
		var p0 := main.player as Node3D
		var cap := func(n: String):
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_out_dir().path_join(n + ".png"))
			print(n, " facing=", main.player.facing, " back=", main.player.backpedaling, " run=", main.player.running, " frame=", main.player.sprite.frame)
		_place(-54.0, 13.0, -40.0, 13.0)
		for i in 20: await get_tree().process_frame
		Input.action_press("move_left")
		for k in 3:
			await get_tree().create_timer(0.17).timeout
			await cap.call("m1_backpedal_%d" % k)
		Input.action_press("sprint")
		for k in 3:
			await get_tree().create_timer(0.17).timeout
			await cap.call("m2_sprint_%d" % k)
		main.aim_override = p0.global_position + Vector3(8, 0.9, 0)
		main._fire_cd = 0.0
		main.fire_shotgun()
		await get_tree().create_timer(0.1).timeout
		await cap.call("m3_sprint_fire")
		Input.action_release("sprint")
		Input.action_release("move_left")
		_place(-54.0, 13.0, -54.0, 3.0)
		Input.action_press("move_up")
		for k in 3:
			await get_tree().create_timer(0.2).timeout
			main.aim_override = p0.global_position + Vector3(0, 0.9, -8)
			await cap.call("m4_walk_north_%d" % k)
		Input.action_release("move_up")
		get_tree().quit()
		return
	if "--shotfx" in OS.get_cmdline_user_args():
		GameState.threats_enabled = false
		GameState.inventory.append("산탄총")
		GameState.inventory.append("산탄 (4발)")
		GameState.inventory.append("산탄 (4발)")
		GameState.equip(GameState.inventory.find("산탄총"))
		var k := 0
		for aim in [[-46.0, 13.0], [-54.0, 8.0], [-58.0, 17.0]]:
			_place(-54.0, 13.0, aim[0], aim[1])
			GameState.ammo = 4
			GameState.hour = 11.0
			for i in 30:
				await get_tree().process_frame
			await _tap("fire")
			for tt in [0.02, 0.05, 0.12, 0.25]:
				await get_tree().create_timer(tt).timeout
				get_viewport().get_texture().get_image().save_png(_out_dir().path_join("s%d_%d.png" % [k, int(tt * 100)]))
			k += 1
			await get_tree().create_timer(1.0).timeout
		get_viewport().get_texture().get_image().save_png(_out_dir().path_join("s_shells.png"))
		get_tree().quit()
		return
	if "--prints" in OS.get_cmdline_user_args():
		# 발자국·그림자 비교: 모래 위를 걷고 달린 뒤 시간대별로 찍는다
		GameState.threats_enabled = false
		for sp in [["day", 11.0], ["evening", 17.6], ["night", 22.0]]:
			GameState.hour = sp[1]
			main.footprints.clear()
			_place(-58.0, 13.0, -50.0, 13.0)
			main.aim_override = null
			await get_tree().create_timer(0.3).timeout
			Input.action_press("move_right")
			await get_tree().create_timer(1.0).timeout
			Input.action_press("move_down")
			await get_tree().create_timer(0.5).timeout
			Input.action_release("move_down")
			main.player.running = true
			await get_tree().create_timer(0.7).timeout
			main.player.running = false
			Input.action_release("move_right")
			await get_tree().create_timer(0.3).timeout
			await _shot("p_" + sp[0], sp[1], 0.0, sp[0] == "night")
		get_tree().quit()
		return
	if "--shade" in OS.get_cmdline_user_args():
		for pass_ in [0, 1]:
			main.sprite_shading = pass_ == 1
			for sp in [["day", 11.0], ["evening", 17.6], ["night", 22.0]]:
				_place(-54.0, 14.0, -50.0, 18.0)
				GameState.threats_enabled = false
				await _shot("sh%d_%s" % [pass_, sp[0]], sp[1])
			if pass_ == 1:
				GameState.equipped.weapon = "산탄총"
				_place(4.0, 3.0, 8.0, 3.0)
				await _shot("sh1_armed_evening", 17.6)
				main.load_level("res://scenes/levels/station_interior.tscn", "entrance")
				await get_tree().process_frame
				await _shot("sh1_indoor", 12.0)
		get_tree().quit()
		return
	if "--coyote" in OS.get_cmdline_user_args():
		GameState.hour = 10.0
		GameState.health = 100.0
		_place(-54.0, 14.0, -60.0, 16.0)
		await get_tree().process_frame
		var pk: Array = get_tree().get_nodes_in_group("coyote").filter(func(c): return c.key.begins_with("west"))
		main.aim_override = null
		await get_tree().create_timer(0.1).timeout
		await _shot("c1_noticed", 10.0)
		if "--ghost" in OS.get_cmdline_user_args():
			main.player.sprite.visible = false
			await _shot("c1_nosprite", 10.0)
			main.player.sprite.visible = true
			main.player.shadow_sprite.visible = false
			await _shot("c1_noshadowspr", 10.0)
			main.player.shadow_sprite.visible = true
			main.volumetric_rays = false
			main.world_env.environment.ssr_enabled = false
			main.set_process(false)
			await _shot("c1_nossr", 10.0)
			main.set_process(true)
			main.volumetric_rays = true
			for c in main.player.get_children():
				print("PLAYER CHILD ", c.name, " ", c.get_class(), " vis=", c.visible if c is Node3D else "")
			get_tree().quit()
			return
		await get_tree().create_timer(1.2).timeout
		await _shot("c2_chasing", 10.0)
		var h0 := GameState.health
		await get_tree().create_timer(2.5).timeout
		print("health after bites: ", h0, " -> ", GameState.health)
		await _shot("c3_bitten", 10.0)
		GameState.health = 100.0
		GameState.equipped.weapon = "산탄총"
		GameState.ammo = 6
		pk = get_tree().get_nodes_in_group("coyote").filter(func(c): return c.key.begins_with("west"))
		pk.sort_custom(func(a, b): return a.global_position.distance_to(main.player.global_position) < b.global_position.distance_to(main.player.global_position))
		var tgt = pk[0]
		for k in 3:
			if tgt.is_dead(): break
			main.aim_override = tgt.global_position + Vector3(0, 0.6, 0)
			for i in 6: await get_tree().physics_frame
			main._fire_cd = 0.0
			main.fire_shotgun()
			await get_tree().create_timer(0.15).timeout
			if k == 0: await _shot("c4_shot", 10.0)
		await get_tree().create_timer(1.0).timeout
		print("first dead: ", tgt.is_dead(), " states: ", pk.map(func(c): return c.state))
		await _shot("c5_dead_pack_flees", 10.0)
		GameState.health = 100.0
		GameState.hour = 22.0
		_place(46.0, -3.0, 50.0, -7.0)   # 밤: 열차 무리 (더 멀리서 알아챔)
		await get_tree().create_timer(1.5).timeout
		var wk: Array = get_tree().get_nodes_in_group("coyote").filter(func(c): return c.key.begins_with("wreck"))
		print("night wreck states: ", wk.map(func(c): return c.state))
		await _shot("c6_night", 22.0, 0.0, true)
		get_tree().quit()
		return
	if "--buildings" in OS.get_cmdline_user_args():
		for sp in [["b1_motel", 30.0, -1.5], ["b2_shop_cafe", 68.0, -2.5], ["b3_camper", -42.0, 2.5], ["b4_train", 20.0, -12.5], ["b5_wreck", 34.0, -11.0], ["b6_bridge", 92.0, -16.0], ["b7_depot", 133.0, -18.0], ["b8_station", 0.0, 2.0]]:
			_place(sp[1], sp[2], sp[1], sp[2] + 2.0)
			await _shot(sp[0], 10.5)
		for lv in ["motel_room", "store_interior", "camper_interior", "train_car", "loco_cab", "station_interior"]:
			main.load_level("res://scenes/levels/%s.tscn" % lv, "entrance")
			await get_tree().process_frame
			await _shot("bi_" + lv, 10.5, 0.0, true)
		get_tree().quit()
		return
	if "--qa35" in OS.get_cmdline_user_args():
		var pl = main.player
		var res := []
		_place(14.0, 9.5, 17.0, 9.5)
		await get_tree().create_timer(0.3).timeout
		res.append(["맨손 시트 45칸", pl.sprite.hframes == 45 and not pl.armed])
		GameState.equipped.weapon = "산탄총"
		await get_tree().create_timer(0.2).timeout
		res.append(["총 들면 총 든 시트 25칸", pl.sprite.hframes == 25 and pl.armed and pl.shadow_sprite.hframes == 25])
		res.append(["총 레이어 숨김", not pl.gun_sprite.visible])
		main.aim_override = pl.global_position + Vector3(-3, 0.9, 0)
		await get_tree().create_timer(0.2).timeout
		res.append(["총 들면 몸은 조준(서쪽)", pl.facing.x < -0.9])
		pl._still_t = 30.0
		await get_tree().create_timer(0.3).timeout
		res.append(["총 들면 담배 안 피움", not pl.is_smoking()])
		res.append(["프레임 범위", pl.sprite.frame < 25 * 8])
		GameState.equipped.weapon = ""
		main.aim_override = null
		await get_tree().create_timer(0.2).timeout
		res.append(["총 내리면 맨손 시트로", pl.sprite.hframes == 45 and not pl.armed])
		# 전력질주 → 멈춤: 미끄러짐
		GameState.stamina = 100.0
		pl.running = true
		Input.action_press("move_right")
		Input.action_press("sprint")
		await get_tree().create_timer(1.0).timeout
		var vmax: float = pl.velocity.length()
		Input.action_release("move_right")
		var skid_seen := false
		var t0 := Time.get_ticks_msec()
		while pl.velocity.length() > 0.05 and Time.get_ticks_msec() - t0 < 2000:
			if pl.skidding: skid_seen = true
			await get_tree().physics_frame
		var stop_ms := Time.get_ticks_msec() - t0
		Input.action_release("sprint")
		print("vmax ", vmax, " stop_ms ", stop_ms)
		res.append(["질주 후 멈추면 미끄러짐 프레임", skid_seen])
		res.append(["멈추는 데 0.2~0.9초", stop_ms > 200 and stop_ms < 900])
		res.append(["멈춘 뒤 미끄러짐 해제", not pl.skidding])
		# 그림자 판
		res.append(["그림자 판: 그림자 전용", pl.shadow_sprite.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY])
		res.append(["손전등은 주인공 그림자 판 무시", (pl.flashlight.shadow_caster_mask & pl.HERO_SHADOW_LAYER) == 0])
		res.append(["박스 몸 안 보임", ($"/root".find_children("Body", "MeshInstance3D", true, false).all(func(m): return m.layers == 0))])
		# 모래 쌓임
		GameState.road_sand = 0.0
		GameState.storm_target = 1.0
		GameState.storm = 1.0
		await get_tree().create_timer(3.0).timeout
		res.append(["모래바람 중 도로 모래 증가", GameState.road_sand > 0.03])
		GameState.storm_target = 0.0
		GameState.storm = 0.0
		var rs := GameState.road_sand
		await get_tree().create_timer(1.0).timeout
		res.append(["바람 그친 뒤 모래 남음", GameState.road_sand > rs * 0.9])
		# 실내 출구
		main.load_level("res://scenes/levels/motel_room.tscn", "entrance")
		await get_tree().create_timer(0.3).timeout
		var exitm: Node3D = main.level.find_child("ExitMat", true, false)
		if exitm:
			pl.global_position = Vector3(exitm.global_position.x, 0, exitm.global_position.z)
			Input.action_press("move_down")
			await get_tree().create_timer(1.5).timeout
			Input.action_release("move_down")
		res.append(["매트에서 아래로 걸어도 안 나가짐", GameState.current_level == "motel_room"])
		var ok := 0
		for r in res:
			print("QA35 ", "OK " if r[1] else "FAIL ", r[0])
			if r[1]: ok += 1
		print("QA35 SUMMARY ", ok, "/", res.size())
		get_tree().quit()
		return
	if "--road" in OS.get_cmdline_user_args():
		for sp in [["r1_near_start", 14.0], ["r2_mid", 45.0], ["r3_far", 72.0], ["r4_far_west", -90.0]]:
			_place(sp[1], 9.5, sp[1] + 3.0, 9.5)
			await _shot(sp[0], 11.0)
		_place(20.0, 9.5, 23.0, 9.5)
		await _shot("r5_storm_start", 11.0, 1.0)
		GameState.road_sand = 0.5
		await _shot("r6_sand_half", 11.0, 0.0)
		GameState.road_sand = 1.0
		await _shot("r7_sand_full", 11.0, 0.0)
		# 쌓인 모래 위를 걸으면 발자국
		var before: int = main.footprints.count()
		Input.action_press("move_right")
		await get_tree().create_timer(2.0).timeout
		Input.action_release("move_right")
		print("road prints: ", main.footprints.count() - before)
		await _shot("r8_prints_on_road_sand", 11.0, 0.0)
		get_tree().quit()
		return
	if "--indoor" in OS.get_cmdline_user_args():
		# 사막(모래) 걷다 → 사무실 문 → 실내에 모래 발자국, 그리고 아래로 걸어도 안 나가지는지
		_place(-17.0, -1.0, -17.0, -3.0)
		GameState.hour = 11.0
		Input.action_press("move_up")
		await get_tree().create_timer(0.9).timeout
		Input.action_release("move_up")
		print("boots after sand: ", main.footprints.sand_boots)
		main.load_level("res://scenes/levels/station_interior.tscn", "entrance")
		await get_tree().process_frame
		Input.action_press("move_up")
		await get_tree().create_timer(0.8).timeout
		Input.action_release("move_up")
		Input.action_press("move_right")
		await get_tree().create_timer(0.5).timeout
		Input.action_release("move_right")
		await _shot("i1_sandy_prints", 11.0)
		main.camera_pitch = 35.0
		await _shot("i1b_pitch35", 11.0)
		main.camera_pitch = 28.0
		print("indoor prints: ", main.footprints.count())
		main.player.global_position = Vector3(0, 0, 2.6 * T)
		main.player.reset_physics_interpolation()
		Input.action_press("move_down")
		await get_tree().create_timer(1.5).timeout
		Input.action_release("move_down")
		print("after walking down, level=", GameState.current_level)
		await _shot("i2_at_door", 11.0)
		print("target at door: ", main.target.display_name if main.target else "none")
		var ev := InputEventAction.new()
		ev.action = "interact"
		ev.pressed = true
		Input.parse_input_event(ev)
		await get_tree().create_timer(0.1).timeout
		var ev2 := InputEventAction.new()
		ev2.action = "interact"
		ev2.pressed = false
		Input.parse_input_event(ev2)
		await get_tree().create_timer(1.2).timeout
		print("after E, level=", GameState.current_level)
		get_tree().quit()
		return
	if "--pitch" in OS.get_cmdline_user_args():
		for p in [25.0, 30.0, 35.0, 28.0]:
			main.camera_pitch = p
			_place(2.0, 3.0, 2.0, 6.0)
			await _shot("p%d_station" % int(p), 11.0)
			_place(4.0, -1.2, 4.0, 3.0)
			await _shot("p%d_under_canopy" % int(p), 13.0)
			_place(-7.5, -2.75, -7.5, 0.0)
			await _shot("p%d_wall" % int(p), 13.0)
			_place(-14.0, -5.0, -18.0, -9.0)
			await _shot("p%d_rocks" % int(p), 11.0)
		get_tree().quit()
		return
	if "--terrain" in OS.get_cmdline_user_args():
		_place(-14.0, -5.0, -18.0, -9.0)
		await _shot("t1_rocks", 11.0)
		_place(30.0, 7.5, 34.0, 7.5)
		await _shot("t2_road", 11.0)
		_place(-27.0, -1.5, -27.0, -3.0)
		await _shot("t3_oasis_grass", 11.0)
		_place(-90.0, -30.0, -95.0, -40.0)
		await _shot("t4_mesa", 11.0)
		_place(50.0, 0.0, 52.0, 2.0)
		await _shot("t5_open_sand", 11.0)
		_place(76.0, 7.5, 80.0, 7.5)
		await _shot("t6_road_end", 16.0)
		get_tree().quit()
		return
	if "--station" in OS.get_cmdline_user_args():
		var pre := "st_"
		_place(2.0, 3.0, 2.0, 6.0)
		await _shot(pre + "1_day", 11.0)
		await _shot(pre + "2_afternoon", 16.5)
		_place(-5.0, 0.2, -5.0, -3.0)
		await _shot(pre + "3_office", 14.0)
		_place(-11.0, 2.8, -13.0, 1.2)
		await _shot(pre + "4_car", 15.0)
		_place(4.0, -1.2, 4.0, 3.0)
		await _shot(pre + "5_under_canopy", 13.0)
		_place(2.0, 3.0, 2.0, -1.0)
		await _shot(pre + "6_night_flash", 22.0, 0.0, true)
		_place(-7.5, -2.75, -7.5, 0.0)
		await _shot(pre + "7_against_wall", 13.0)
		_place(13.0, -3.75, 13.0, 0.0)
		await _shot(pre + "8_sign_pole", 13.0)
		get_tree().quit()
		return
	if "--dirt" in OS.get_cmdline_user_args():
		_place(4.0, 1.0, 4.0, 6.0)
		await _shot("d0_clean", 13.0)
		GameState.storm = 1.0
		GameState.storm_target = 1.0
		await get_tree().create_timer(12.0).timeout
		print("dirt half: ", main.player.dirt)
		await _shot("d1_storm_half", 13.0, 1.0)
		await get_tree().create_timer(14.0).timeout
		print("dirt full: ", main.player.dirt)
		await _shot("d2_storm_full", 13.0, 1.0)
		await _shot("d3_after_storm", 13.0, 0.0)
		await get_tree().create_timer(20.0).timeout
		print("dirt cleaning: ", main.player.dirt)
		await _shot("d4_cleaning", 13.0, 0.0)
		get_tree().quit()
		return
	if "--night" in OS.get_cmdline_user_args():
		_place(4.0, 5.0, 6, 6.6)
		await _shot("n1_bike_flash", 22.5, 0.0, true)
		await _shot("n2_bike_noflash", 22.5, 0.0, false)
		_place(4.0, 5.0, 10, 5.0)
		await _shot("n3_road_flash_east", 22.5, 0.0, true)
		_place(4.0, 1.0, 4.0, -4.0)
		await _shot("n4_sand_flash_north", 22.5, 0.0, true)
		_place(4.0, 1.0, 4.0, 6.0)
		await _shot("n5_sand_flash_south", 22.5, 0.0, true)
		await _shot("n6_dusk", 19.0, 0.0, true)
		get_tree().quit()
		return
	if "--ride" in OS.get_cmdline_user_args():
		# v79: 모텔 오토바이 타기 → 8방향 운전 → 내리기
		var rb: RideBike = main.ride_bike
		_place(30.4, -1.4 / T, 31.5, -2.0 / T)
		await _shot("r0_near_bike", 14.0)
		Engine.time_scale = 0.12   # 느리게: 폴짝 올라타는 중간을 찍는다
		_tap("interact")
		for i in 6:
			await get_tree().process_frame
		await _snap("r1_mounting")
		Engine.time_scale = 1.0
		for i in 40:
			await get_tree().process_frame
		await _snap("r2_mounted")
		var dirs := [["r3_drive_s", ["move_down"]], ["r4_drive_se", ["move_down", "move_right"]],
			["r5_drive_e", ["move_right"]], ["r6_drive_ne", ["move_up", "move_right"]],
			["r7_drive_n", ["move_up"]], ["r8_drive_nw", ["move_up", "move_left"]],
			["r9_drive_w", ["move_left"]], ["r10_drive_sw", ["move_down", "move_left"]]]
		for d in dirs:
			for a_ in d[1]:
				_act(a_, true)
			for i in 30:
				await get_tree().process_frame
			await _snap(d[0])
			for a_ in d[1]:
				_act(a_, false)
		for i in 40:
			await get_tree().process_frame
		await _snap("r11_stopped")
		print("ride state: ", rb.state, " riding=", main.player.riding)
		Engine.time_scale = 0.12
		_tap("interact")
		for i in 6:
			await get_tree().process_frame
		await _snap("r12_dismounting")
		Engine.time_scale = 1.0
		for i in 40:
			await get_tree().process_frame
		await _snap("r13_dismounted")
		print("after: ", rb.state, " riding=", main.player.riding)
		await _shot("r14_dusk_parked", 18.3)
		get_tree().quit()
		return
	if "--parked" in OS.get_cmdline_user_args():
		# v76: 모텔 주차장에 세워 둔 오토바이
		_place(28.5, 1.0 / T, 31.5, -2.0 / T)
		await _shot("pk1_parked_day", 13.0)
		await _shot("pk2_parked_sunset", 18.3)
		await _shot("pk3_parked_night", 22.5, 0.0, true)
		get_tree().quit()
		return
	if "--bike" in OS.get_cmdline_user_args():
		_place(4.0, 5.0, 6, 6.6)
		await _shot("98_bike_day", 13.0)
		await _shot("98b_bike_dusk", 17.8)
		await _shot("98c_bike_night", 22.5, 0.0, true)
		_place(7.5, 7.5, 6, 6.6)
		await _shot("98d_bike_close", 15.5)
		_place(4.0, 5.0, 4.0, 9.0)
		await get_tree().create_timer(11.5).timeout
		print("smoking: ", main.player.is_smoking())
		await _shot("98e_smoke", 15.5)
		_place(4.0, 5.0, 8.0, 9.0)
		await get_tree().create_timer(12.5).timeout
		await _shot("98f_smoke_se", 15.5)
		print("bike sprite: ", main.bike_sprite != null, " target: ", main.target.name if main.target else "none")
		get_tree().quit()
		return
	if "--sprite" in OS.get_cmdline_user_args():
		_place(4.5, 2.5, 4.5, 6)
		await _shot("90_sprite_day_south", 11.0)
		_place(4.5, 2.5, 9, 2.5)
		await _shot("91_sprite_day_east", 15.0)
		main.aim_override = null
		_act("move_left", true)
		await get_tree().create_timer(0.35).timeout
		var img := get_viewport().get_texture().get_image()
		img.save_png(_out_dir().path_join("92_sprite_walk.png"))
		_act("move_left", false)
		await get_tree().create_timer(0.3).timeout
		print("idle frame=", main.player.sprite.frame)
		_act("sprint", true)
		_act("move_right", true)
		await get_tree().create_timer(0.55).timeout
		print("run frame=", main.player.sprite.frame, " running=", main.player.running)
		img = get_viewport().get_texture().get_image()
		img.save_png(_out_dir().path_join("92b_sprite_run.png"))
		# 모래 위 달리기 (주유소 앞마당 밖)
		_place(-24, 22, -30, 22)
		main.aim_override = null
		GameState.hour = 15.0
		_act("sprint", true)
		_act("move_left", true)
		await get_tree().create_timer(0.7).timeout
		img = get_viewport().get_texture().get_image()
		img.save_png(_out_dir().path_join("92c_run_dust_left.png"))
		_act("move_left", false)
		_act("move_down", true)
		await get_tree().create_timer(0.6).timeout
		img = get_viewport().get_texture().get_image()
		img.save_png(_out_dir().path_join("92d_run_dust_down.png"))
		_act("move_down", false)
		_act("move_up", true)
		await get_tree().create_timer(0.6).timeout
		img = get_viewport().get_texture().get_image()
		img.save_png(_out_dir().path_join("92e_run_dust_up.png"))
		_act("move_up", false)
		_act("sprint", false)
		# 발자국: 모래 위를 걸어서 원을 그리듯 이동
		_place(-30, 24, -30, 30)
		main.aim_override = null
		await get_tree().create_timer(0.2).timeout
		for a in ["move_right", "move_down", "move_left", "move_up"]:
			_act(a, true)
			await get_tree().create_timer(0.9).timeout
			_act(a, false)
		_act("move_right", true)
		await get_tree().create_timer(0.5).timeout
		_act("move_right", false)
		print("footprints=", main.footprints.count())
		await _shot("96_footprints", 15.0)
		await get_tree().create_timer(7.5).timeout
		print("footprints after fade=", main.footprints.count())
		await _shot("97_footprints_fading", 15.0)
		_place(0, 7.5, 3, 7.5)
		_act("move_right", true)
		await get_tree().create_timer(0.8).timeout
		_act("move_right", false)
		print("footprints after road walk=", main.footprints.count())
		_act("move_right", false)
		_act("sprint", false)
		_place(-3, -1.5, -3, -6)
		await _shot("93_sprite_north_station", 18.4)
		_place(4.5, 2.5, 4.5, 6)
		await _shot("94_sprite_night_flash", 22.5, 0.0, true)
		main.load_level("res://scenes/levels/motel_room.tscn", "entrance")
		await get_tree().create_timer(0.3).timeout
		_place(-1.0, 0.8, 1, 0.8)
		await _shot("95_sprite_motel", 14.0)
		get_tree().quit()
		return
	if "--coyote_ai" in OS.get_cmdline_user_args():   # v79: 코요테 행동 테스트
		var cat := Node.new()
		cat.set_script(load("res://tools/coyote_test.gd"))
		add_child(cat)
		await cat.run(main, self)
		get_tree().quit()
		return
	if "--clear" in OS.get_cmdline_user_args():
		var ct := Node.new()
		ct.set_script(load("res://tools/clear_test.gd"))
		add_child(ct)
		await ct.run(main, self)
		get_tree().quit()
		return
	if "--qa" in OS.get_cmdline_user_args():
		var qa := Node.new()
		qa.set_script(load("res://tools/qa_test.gd"))
		add_child(qa)
		await qa.run(main)
		get_tree().quit()
		return
	if "--shoot" in OS.get_cmdline_user_args():
		GameState.inventory.append("산탄총")
		GameState.inventory.append("산탄 (4발)")
		GameState.equip(GameState.inventory.find("산탄총"))
		_place(-2.5, 2.2, 2.5, -1.2)
		await get_tree().create_timer(0.3).timeout
		await _tap("fire")   # 빈 총
		await get_tree().create_timer(0.5).timeout
		await _tap("reload")
		await get_tree().create_timer(1.1).timeout
		print("ammo after reload: ", GameState.ammo)
		await _shot("57_shotgun_ready", 20.5)
		await _tap("fire")
		var tprev := 0.0
		for tt in [0.1, 0.25, 0.45, 0.7, 1.0, 1.4]:
			await get_tree().create_timer(tt - tprev).timeout
			tprev = tt
			get_viewport().get_texture().get_image().save_png(_out_dir().path_join("58_explosion_%02d.png" % int(tt * 100)))
		print("exploded: ", GameState.exploded.keys(), " health: ", GameState.health)
		await get_tree().create_timer(2.5).timeout
		await _shot("60_pumps_burning", 20.5)
		get_tree().quit()
		return
	if "--gen" in OS.get_cmdline_user_args():
		_place(1.5, -3.5, 4, -1)
		await _shot("50_station_night_gen_off", 21.5)
		_place(-0.9, -5.6, -2.0, -5.6)
		await get_tree().create_timer(0.3).timeout
		print("gen target: ", main.target.display_name if main.target else "none")
		await _press_hold(0.05)
		await get_tree().create_timer(1.5).timeout
		print("power on: ", GameState.power.get("station", false))
		_place(1.5, -3.5, 4, -1)
		await _shot("51_station_night_gen_on", 21.5)
		main.load_level("res://scenes/levels/station_interior.tscn", "entrance")
		await get_tree().create_timer(0.5).timeout
		await _shot("52_station_inside_lit", 21.5)
		main.load_level("res://scenes/levels/field.tscn", "start")
		await get_tree().create_timer(0.3).timeout
		# 상태 UI: 데미지, 갈증, 아이템 사용
		GameState.inventory.append("물병 (500ml)")
		GameState.inventory.append("통조림 (콩)")
		GameState.water = 18.0
		GameState.food = 12.0
		GameState.damage(35.0, "테스트")
		_place(4.0, 5.0, 6, 6.6)
		main.hud.toggle_bag()
		GameState.inventory.append("카우보이 모자")
		GameState.inventory.append("두꺼운 외투")
		GameState.equip(GameState.inventory.find("카우보이 모자"))
		main.hud.toggle_equip()
		await _shot("53_status_ui_hurt", 13.0)
		print("equipped: ", GameState.equipped, " air=", GameState.air_temp, " rh=", GameState.humidity)
		var hp := GameState.health
		print("health after 35 dmg: ", hp)
		print(GameState.use_item(GameState.inventory.find("물병 (500ml)")))
		print("water now: ", GameState.water, " inv: ", GameState.inventory)
		await _shot("54_status_ui_after_drink", 13.0)
		GameState.water = 0.0
		GameState.food = 0.0
		GameState.health = 0.5
		await get_tree().create_timer(3.0).timeout
		print("after collapse health: ", GameState.health, " level: ", GameState.current_level)
		# 선인장에 걸어 들어가기
		GameState.health = 100.0
		main.aim_override = null
		_place(-17, -1, -15, -1)
		_act("move_right", true)
		await get_tree().create_timer(1.5).timeout
		_act("move_right", false)
		print("cactus hit health: ", GameState.health)
		await _shot("55_cactus_hit", 13.0)
		main.load_level("res://scenes/levels/motel_room.tscn", "entrance")
		await get_tree().create_timer(0.3).timeout
		var sg: BoxProp = main.level.get_node("Props/Shotgun")
		_place(sg.global_position.x, sg.global_position.z / T + 0.45, sg.global_position.x, sg.global_position.z / T)
		await get_tree().create_timer(0.3).timeout
		print("motel target: ", main.target.display_name if main.target else "none")
		await _press_hold(0.05)
		if main.hud.window_open:
			main.hud.take_all_requested.emit()
		await get_tree().process_frame
		await _shot("56_shotgun_found", 13.0)
		print("inventory: ", GameState.inventory)
		get_tree().quit()
		return
	if "--cliff" in OS.get_cmdline_user_args():
		_place(-1, 0.5, 4, -2)
		await _shot("40_start_recent", 15.5)
		await _shot("41_start_recent_night", 22.0, 0.0, true)
		_place(74, 6.0, 80, 6.0)
		await _shot("42_road_cut", 15.5)
		_place(78, -14.5, 86, -19)
		await _shot("43_rail_bridge", 15.5)
		_place(98, -19, 100, -15)
		await _shot("43b_long_bridge", 15.5)
		_place(-8, 14, -6, 12)
		await _shot("46_stones", 15.0)
		await _shot("44_rail_bridge_dusk", 18.0)
		# 철교 위로는 건널 수 있어야 한다
		_place(77, -19, 80, -19)
		_act("move_right", true)
		await get_tree().create_timer(12.5).timeout
		_act("move_right", false)
		print("bridge walk reached x=", main.player.global_position.x)
		_place(98, -19, 101, -19)
		await _shot("45_on_bridge", 15.5)
		# 균열 가장자리에서 걸어 나가면 떨어진다
		_place(78.6, 0, 82, 0)
		_act("move_right", true)
		await get_tree().create_timer(0.6).timeout
		_act("move_right", false)
		await get_tree().create_timer(0.25).timeout
		var img := get_viewport().get_texture().get_image()
		img.save_png(_out_dir().path_join("47_falling.png"))
		await get_tree().create_timer(3.0).timeout
		print("after fall: level=", GameState.current_level, " pos=", main.player.global_position, " health=", GameState.health)
		main.hud.toggle_map()
		for lm in GameState.LANDMARKS:
			GameState.discovered[lm.name] = true
		await _shot("48_map_wide", 14.0)
		main.hud.toggle_map()
		get_tree().quit()
		return
	if "--places" in OS.get_cmdline_user_args():
		for spot in [["26_strip_shops", 59, 2.0, 59, -4, 16.0], ["27_strip_night", 61, 1.0, 62.4, -1.6, 22.0],
				["28_camper", -42, 2.5, -44, -1, 17.0]]:
			_place(spot[1], spot[2], spot[3], spot[4])
			await _shot(spot[0], spot[5], 0.0, spot[5] > 20.0)
		_place(25, -11.5, 23, -16.4)
		await _shot("32_derailed_train", 16.0)
		await _shot("33_derailed_train_dusk", 18.0)
		for room in [["camper_interior", "34_camper_inside"], ["store_interior", "35_store_inside"], ["train_car", "36_train_inside"]]:
			main.load_level("res://scenes/levels/%s.tscn" % room[0], "entrance")
			await get_tree().create_timer(0.3).timeout
			main.aim_override = Vector3(-2, 0.9, -1)
			await _shot(room[1], 15.5)
		main.load_level("res://scenes/levels/field.tscn", "coach_door")
		await get_tree().create_timer(0.3).timeout
		for lm in GameState.LANDMARKS:
			GameState.discovered[lm.name] = true
		GameState.inventory.append("국도 지도")
		_place(-2, 0, 2, 2)
		main.hud.toggle_map()
		await _shot("31_map_all", 14.0)
		get_tree().quit()
		return
	if "--fog-only" in OS.get_cmdline_user_args():
		_place(4.0, 5.0, 6, 6.6)
		await _shot("23_depth_fog_day", 15.0)
		await _shot("24_depth_fog_dusk", 18.0)
		main.depth_fog_enabled = false
		await _shot("25_no_fog_compare", 15.0)
		get_tree().quit()
		return
	_place(-27, 2.2, -27, -3)
	await _shot("12_oasis_afternoon", 16.3)
	_place(4.0, 5.0, 6, 6.6)
	await _shot("00_player_bike", 15.5)
	_place(-6.5, -8.0, -6.5, -6)
	await _shot("14_fade_behind_office", 15.5)
	_place(3, 3, 6, 5)
	await _shot("01_noon", 12.0)
	await _shot("02_late_afternoon", 16.8)
	await _shot("03_sunset", 17.8)
	_place(-9, 0.5, -3, 3)
	await _shot("04_night_flashlight", 22.5, 0.0, true)
	await _shot("04b_night_no_flashlight", 22.5, 0.0, false)
	_place(3, 3, 6, 5)
	await _shot("05_sandstorm", 14.0, 1.0)
	await _shot("06_morning", 7.2)
	# 상호작용 확인: 쓰레기통 길게 조사 -> 수색 창
	_place(-1.6, -2.4, -1.6, -3.3)
	await _press_hold(1.0)
	main.hud.take_requested.emit(0)
	await _press_hold(0.1)
	await get_tree().create_timer(0.3).timeout
	main.hud.close_search()
	_place(-10.6, 1.8, -13, 1.2)
	await _press_hold(1.0)
	print("search window open: ", main.hud.window_open)
	await _shot("09_search_window", 10.0)
	main.hud.take_requested.emit(0)
	await get_tree().process_frame
	main.hud.close_search()
	print("inventory: ", GameState.inventory)
	await _press_hold(0.1)
	print("closed: ", not main.hud.window_open)
	# 마른 풀 밟기
	main.aim_override = null
	_place(-22, -1, -18, -1)
	_act("move_right", true)
	await get_tree().create_timer(1.6).timeout
	_act("move_right", false)
	main.aim_override = Vector3(-14, 0.9, -1 * T)
	await _shot("10_grass_trampled", 10.0)
	# 문: 사무실 앞에서 E -> 실내
	_place(-5, -2.2, -5, -3)
	await _press_hold(0.2)
	await get_tree().create_timer(1.0).timeout
	print("level after door: ", GameState.current_level)
	_place(0, 2.2, -2, 0.4)
	await _shot("07_interior_afternoon", 16.5)
	await _shot("08_interior_night", 22.5, 0.0, true)
	# 서랍장 수색 -> 열린 상태
	_place(4.3, 1.75, 4.3, 0.6)
	await _press_hold(1.0)
	main.hud.close_search()
	_place(2.6, 1.9, 4.3, 0.6)
	await _shot("11_drawer_opened", 15.5)
	# 출구: 아래로 걸어 나가기
	main.aim_override = null
	_place(0, 2.4, 0, 4)
	_act("move_down", true)
	await get_tree().create_timer(1.5).timeout
	_act("move_down", false)
	await get_tree().create_timer(0.6).timeout
	print("level after walking out: ", GameState.current_level, " z=", main.player.global_position.z / T)
	# 국도 표지판
	_place(-12, 8, -14, 12.6)
	await _shot("21_road_signs", 15.0)
	_place(14, 5, 12, 3.4)
	await _shot("22_distance_sign", 15.0)
	# 폐모텔
	_place(29.9, -1.5, 29.9, -5)
	await _shot("17_motel_dusk", 17.6)
	await _shot("18_motel_night", 22.0, 0.0, true)
	main.load_level("res://scenes/levels/motel_room.tscn", "entrance")
	await get_tree().create_timer(0.3).timeout
	_place(-0.4, 1.8, 0.9, 0.1)
	await _shot("19_motel_room_afternoon", 16.5)
	await _shot("20_motel_room_night", 22.5, 0.0, true)
	GameState.discovered["폐모텔"] = true
	# 지도: 폐차에서 얻은 국도 지도를 M으로 연다
	main.load_level("res://scenes/levels/field.tscn", "start")
	await get_tree().create_timer(0.3).timeout
	GameState.discovered["오아시스"] = true
	_place(-2, 0, 2, 2)
	main.hud.toggle_map()
	await _shot("15_map", 14.0)
	main.hud.toggle_map()
	# 달리기: Shift+D 2.5초 -> 스태미나 감소
	main.aim_override = null
	_place(-2, 0, 2, 2)
	var x0: float = main.player.global_position.x
	_act("sprint", true)
	_act("move_right", true)
	await get_tree().create_timer(2.5).timeout
	print("sprint distance: ", main.player.global_position.x - x0, " stamina: ", GameState.stamina)
	await _shot("16_sprint_stamina", 14.0)
	_act("move_right", false)
	_act("sprint", false)
	get_tree().quit()
