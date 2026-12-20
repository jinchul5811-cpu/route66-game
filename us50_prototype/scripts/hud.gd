extends CanvasLayer
## 원래 해상도로 그리는 UI: 디버그 패널, 상호작용 안내, 수색 창, 가방, 페이드.
## 모든 컨트롤은 키보드 포커스를 받지 않는다 (키보드는 이동/상호작용 전용, 마우스는 창 조작 전용).

signal take_requested(index: int)
signal take_all_requested
signal restart_requested
var reader_open := false
var _reader: PanelContainer
var _reader_title: Label
var _reader_text: Label
var _objective: Label
var _ending: ColorRect
var _toast_len := 2.0

var window_open := false
var map_open := false
var _map: Control
var _toast: Label
var _stamina: ProgressBar
var _bag_sig := "-"
var _bag_panel: PanelContainer
var _equip_panel: PanelContainer
var _equip_box: VBoxContainer
var _weather: Label
var _stamina_fill: StyleBoxFlat
var _health: ProgressBar
var _water: ProgressBar
var _food: ProgressBar
var _effects: Label
var _temp: Label
var _ammo: Label
var _hurt: ColorRect
var _toast_t := 0.0

var _time_label: Label
var _slider: HSlider
var _run_check: CheckBox
var _speed: OptionButton
var _flash_check: CheckBox
var _storm_check: CheckBox
var _cloud_check: CheckBox
var _prompt: Label
var _progress: ProgressBar
var _bag: VBoxContainer
var _bag_title: Label
var _bag_count := -1
var _window: PanelContainer
var _win_title: Label
var _win_list: VBoxContainer
var _fade: ColorRect

const SPEEDS := [1.0, 10.0, 60.0]


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- 디버그 패널 (좌상단) ---
	var panel := PanelContainer.new()
	panel.position = Vector2(12, 12)
	root.add_child(panel)
	var vb := VBoxContainer.new()
	panel.add_child(vb)
	_time_label = Label.new()
	vb.add_child(_time_label)
	_slider = HSlider.new()
	_slider.min_value = 0.0
	_slider.max_value = 24.0
	_slider.step = 0.05
	_slider.custom_minimum_size.x = 260
	_slider.value_changed.connect(func(v): GameState.hour = v)
	_no_focus(_slider)
	vb.add_child(_slider)
	var hb := HBoxContainer.new()
	vb.add_child(hb)
	_run_check = _check("시간 흐름 (T)", hb, func(on): GameState.time_running = on)
	_speed = OptionButton.new()
	for s in ["x1 (하루 18분)", "x10", "x60"]:
		_speed.add_item(s)
	_speed.item_selected.connect(func(i): GameState.time_scale = SPEEDS[i])
	_no_focus(_speed)
	hb.add_child(_speed)
	var cam_row := HBoxContainer.new()
	vb.add_child(cam_row)
	var cam_label := Label.new()
	cam_row.add_child(cam_label)
	var cam := HSlider.new()
	cam.min_value = 20.0
	cam.max_value = 55.0
	cam.step = 1.0
	cam.custom_minimum_size.x = 140
	cam.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_no_focus(cam)
	cam.value_changed.connect(func(v):
		get_parent().camera_pitch = v
		cam_label.text = "카메라 %d°" % v)
	cam.value = get_parent().camera_pitch
	cam_label.text = "카메라 %d°" % cam.value
	cam_row.add_child(cam)
	var blur_row := HBoxContainer.new()
	vb.add_child(blur_row)
	_check("배경 흐림", blur_row, func(on): get_parent().blur_enabled = on).button_pressed = get_parent().blur_enabled
	var blur := HSlider.new()
	blur.min_value = 0.0
	blur.max_value = 0.4
	blur.step = 0.01
	blur.custom_minimum_size.x = 120
	blur.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_no_focus(blur)
	blur.value = get_parent().blur_amount
	blur.value_changed.connect(func(v): get_parent().blur_amount = v)
	blur_row.add_child(blur)
	var fog_row := HBoxContainer.new()
	vb.add_child(fog_row)
	_check("원경 안개", fog_row, func(on): get_parent().depth_fog_enabled = on).button_pressed = get_parent().depth_fog_enabled
	var fog := HSlider.new()
	fog.min_value = 0.0
	fog.max_value = 1.0
	fog.step = 0.05
	fog.custom_minimum_size.x = 120
	fog.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_no_focus(fog)
	fog.value = get_parent().fog_strength
	fog.value_changed.connect(func(v): get_parent().fog_strength = v)
	fog_row.add_child(fog)
	_check("소리", vb, func(on): Sfx.enabled = on).button_pressed = Sfx.enabled
	_check("캐릭터 입체 음영", vb, func(on): get_parent().sprite_shading = on).button_pressed = get_parent().sprite_shading
	_flash_check = _check("손전등 (F)", vb, func(on): GameState.flashlight_on = on)
	_storm_check = _check("모래바람 (G)", vb, func(on): GameState.storm_target = 1.0 if on else 0.0)
	_cloud_check = _check("구름 그림자 (H)", vb, func(on): GameState.set_clouds(on))
	var dbg := HBoxContainer.new()
	vb.add_child(dbg)
	_button("데미지 -15", dbg).pressed.connect(func(): GameState.damage(15.0, "테스트"))
	_button("허기·갈증 -30", dbg).pressed.connect(func():
		GameState.water = maxf(0.0, GameState.water - 30.0)
		GameState.food = maxf(0.0, GameState.food - 30.0))

	# --- 조작 안내 (좌하단) ---
	var help := Label.new()
	help.text = "WASD 이동 · 마우스 시선/조준 · E 상호작용 · Shift 달리기 · 좌클릭 사격 · R 장전 · I 가방 · C 장비 · M 지도"
	help.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	help.position = Vector2(12, -30)
	help.add_theme_color_override("font_outline_color", Color.BLACK)
	help.add_theme_constant_override("outline_size", 6)
	root.add_child(help)

	# --- 가방 (우상단) ---
	var bag_panel := PanelContainer.new()
	_bag_panel = bag_panel
	bag_panel.visible = false   # I 키로 열고 닫는다
	bag_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	bag_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	bag_panel.position = Vector2(-12, 12)
	bag_panel.custom_minimum_size.x = 200
	root.add_child(bag_panel)
	_bag = VBoxContainer.new()
	bag_panel.add_child(_bag)
	_bag_title = Label.new()
	_bag.add_child(_bag_title)

	# --- 장비창 (C): 무기 / 모자 / 의상 ---
	_equip_panel = PanelContainer.new()
	_equip_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_equip_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_equip_panel.position = Vector2(-12, -90)
	_equip_panel.custom_minimum_size.x = 260
	_equip_panel.visible = false
	root.add_child(_equip_panel)
	_equip_box = VBoxContainer.new()
	_equip_panel.add_child(_equip_box)

	# --- 날씨 (우하단): 기온 / 습도 ---
	_weather = Label.new()
	_weather.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_weather.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_weather.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_weather.offset_left = -360
	_weather.offset_right = -14
	_weather.offset_top = -40
	_weather.offset_bottom = -12
	_weather.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_weather.add_theme_font_size_override("font_size", 15)
	_weather.add_theme_color_override("font_outline_color", Color.BLACK)
	_weather.add_theme_constant_override("outline_size", 6)
	root.add_child(_weather)

	# --- 상호작용 안내 (하단 중앙) ---
	var pbox := VBoxContainer.new()
	pbox.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	pbox.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pbox.position.y = -110
	pbox.custom_minimum_size.x = 320
	pbox.offset_left = -160
	pbox.offset_right = 160
	pbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(pbox)
	_prompt = Label.new()
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_font_size_override("font_size", 20)
	_prompt.add_theme_color_override("font_outline_color", Color.BLACK)
	_prompt.add_theme_constant_override("outline_size", 8)
	pbox.add_child(_prompt)
	_progress = ProgressBar.new()
	_progress.max_value = 1.0
	_progress.show_percentage = false
	_progress.custom_minimum_size = Vector2(160, 8)
	_progress.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pbox.add_child(_progress)

	# --- 수색 창 ---
	_window = PanelContainer.new()
	_window.set_anchors_preset(Control.PRESET_CENTER)
	_window.custom_minimum_size = Vector2(340, 0)
	_window.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_window.grow_vertical = Control.GROW_DIRECTION_BOTH
	_window.visible = false
	root.add_child(_window)
	var wv := VBoxContainer.new()
	wv.add_theme_constant_override("separation", 8)
	_window.add_child(wv)
	_win_title = Label.new()
	_win_title.add_theme_font_size_override("font_size", 20)
	wv.add_child(_win_title)
	_win_list = VBoxContainer.new()
	wv.add_child(_win_list)
	var bh := HBoxContainer.new()
	bh.alignment = BoxContainer.ALIGNMENT_END
	wv.add_child(bh)
	var all := _button("모두 가져가기", bh)
	all.pressed.connect(func(): take_all_requested.emit())
	var close := _button("닫기 (E)", bh)
	close.pressed.connect(close_search)

	# --- 지도 (M) ---
	_map = Control.new()
	_map.set_script(load("res://scripts/map_view.gd"))
	_map.set_anchors_preset(Control.PRESET_CENTER)
	_map.custom_minimum_size = Vector2(1000, 560)
	_map.size = Vector2(1000, 560)
	_map.position = -_map.size / 2
	_map.visible = false
	root.add_child(_map)

	# --- 상태 (좌하단): 체력 / 수분 / 스태미나 ---
	var st_panel := PanelContainer.new()
	st_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	st_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	st_panel.position = Vector2(12, -48)
	st_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sp := StyleBoxFlat.new()
	sp.bg_color = Color(0.05, 0.04, 0.03, 0.6)
	sp.set_content_margin_all(8)
	sp.set_corner_radius_all(3)
	st_panel.add_theme_stylebox_override("panel", sp)
	root.add_child(st_panel)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 3)
	sv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	st_panel.add_child(sv)
	_health = _stat_row(sv, "체력", Color(0.85, 0.25, 0.2))
	_food = _stat_bar(Color(0.75, 0.55, 0.3), Vector2(170, 3))   # 포만감: 체력 아래 얇은 줄
	_food.get_parent().remove_child(_food)
	var frow := HBoxContainer.new()
	frow.add_theme_constant_override("separation", 6)
	var fpad := Label.new()
	fpad.custom_minimum_size.x = 64
	fpad.text = "포만감"
	fpad.add_theme_font_size_override("font_size", 11)
	fpad.modulate = Color(1, 1, 1, 0.65)
	frow.add_child(fpad)
	frow.add_child(_food)
	_food.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sv.add_child(frow)
	_water = _stat_row(sv, "수분", Color(0.3, 0.6, 0.9))
	_stamina = _stat_row(sv, "스테미나", Color(0.95, 0.8, 0.35))
	_stamina_fill = _stamina.get_theme_stylebox("fill") as StyleBoxFlat
	_temp = Label.new()
	_temp.add_theme_font_size_override("font_size", 13)
	sv.add_child(_temp)
	_ammo = Label.new()
	_ammo.add_theme_font_size_override("font_size", 13)
	_ammo.add_theme_color_override("font_color", Color(0.95, 0.85, 0.6))
	sv.add_child(_ammo)
	_effects = Label.new()
	_effects.add_theme_font_size_override("font_size", 13)
	_effects.add_theme_color_override("font_color", Color(1.0, 0.6, 0.45))
	sv.add_child(_effects)

	# 피격 시 화면 가장자리 붉은 번쩍임
	_hurt = ColorRect.new()
	_hurt.color = Color(0.7, 0.05, 0.02, 0.0)
	_hurt.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hurt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_hurt)

	# --- 짧은 알림 ---
	_toast = Label.new()
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.offset_left = -420
	_toast.offset_right = 420
	_toast.offset_top = 64
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_size_override("font_size", 18)
	_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast.add_theme_constant_override("outline_size", 6)
	root.add_child(_toast)

	# --- 지금 할 일 (상단 중앙) ---
	_objective = Label.new()
	_objective.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_objective.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_objective.offset_left = -360
	_objective.offset_right = 360
	_objective.offset_top = 18
	_objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_objective.add_theme_font_size_override("font_size", 15)
	_objective.add_theme_color_override("font_color", Color(0.98, 0.9, 0.7))
	_objective.add_theme_color_override("font_outline_color", Color.BLACK)
	_objective.add_theme_constant_override("outline_size", 6)
	_objective.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_objective)

	# --- 읽기 창 (일기장, 사진 뒷면, 노선도) ---
	_reader = PanelContainer.new()
	_reader.set_anchors_preset(Control.PRESET_CENTER)
	_reader.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_reader.grow_vertical = Control.GROW_DIRECTION_BOTH
	_reader.custom_minimum_size = Vector2(460, 0)
	var rs := StyleBoxFlat.new()
	rs.bg_color = Color(0.93, 0.88, 0.74)
	rs.set_content_margin_all(18)
	rs.set_corner_radius_all(2)
	_reader.add_theme_stylebox_override("panel", rs)
	_reader.visible = false
	root.add_child(_reader)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	_reader.add_child(rv)
	_reader_title = Label.new()
	_reader_title.add_theme_font_size_override("font_size", 19)
	_reader_title.add_theme_color_override("font_color", Color(0.25, 0.15, 0.1))
	rv.add_child(_reader_title)
	_reader_text = Label.new()
	_reader_text.custom_minimum_size.x = 420
	_reader_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reader_text.add_theme_font_size_override("font_size", 15)
	_reader_text.add_theme_color_override("font_color", Color(0.2, 0.17, 0.15))
	rv.add_child(_reader_text)
	var rb := HBoxContainer.new()
	rb.alignment = BoxContainer.ALIGNMENT_END
	rv.add_child(rb)
	_button("닫기 (E)", rb).pressed.connect(close_reader)

	# --- 페이드 ---
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_fade)

	# --- 데모 엔딩 ---
	_ending = ColorRect.new()
	_ending.color = Color(0.02, 0.02, 0.03, 1)
	_ending.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ending.visible = false
	root.add_child(_ending)
	var ec := CenterContainer.new()
	ec.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ending.add_child(ec)
	var ev := VBoxContainer.new()
	ev.add_theme_constant_override("separation", 18)
	ev.alignment = BoxContainer.ALIGNMENT_CENTER
	ec.add_child(ev)
	var et := Label.new()
	et.text = "트럭은 철길 옆 흙길을 따라 서쪽으로 달렸다.\n백미러 속 주유소의 네온이 작은 점이 되어 사라졌다.\n\n샌프란시스코까지 470마일.\n바다는 아직 멀다."
	et.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	et.add_theme_font_size_override("font_size", 20)
	et.add_theme_color_override("font_color", Color(0.9, 0.86, 0.78))
	ev.add_child(et)
	var big := Label.new()
	big.text = "DEMO END"
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big.add_theme_font_size_override("font_size", 44)
	big.add_theme_color_override("font_color", Color(1.0, 0.55, 0.2))
	ev.add_child(big)
	var sub := Label.new()
	sub.text = "US50 데모를 플레이해 주셔서 고맙습니다. 본편에서는 정착지와 바다까지 이어집니다."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 14)
	sub.modulate = Color(1, 1, 1, 0.7)
	ev.add_child(sub)
	var again := Button.new()
	again.text = "처음부터 다시"
	again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	again.custom_minimum_size = Vector2(200, 40)
	again.pressed.connect(func(): restart_requested.emit())
	ev.add_child(again)


func _stat_bar(col: Color, sz: Vector2) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = sz
	b.max_value = 100.0
	b.show_percentage = false
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.6)
	var fill := StyleBoxFlat.new()
	fill.bg_color = col
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fill)
	add_child(b)
	return b


func _stat_row(parent: Control, title: String, col: Color) -> ProgressBar:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new()
	l.text = title
	l.custom_minimum_size.x = 64
	l.add_theme_font_size_override("font_size", 14)
	row.add_child(l)
	var b := _stat_bar(col, Vector2(170, 10))
	b.get_parent().remove_child(b)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(b)
	parent.add_child(row)
	return b


func flash_damage(amount: float) -> void:
	_hurt.color.a = clampf(0.15 + amount * 0.02, 0.15, 0.45)
	var tw := create_tween()
	tw.tween_property(_hurt, "color:a", 0.0, 0.6)


func _check(text: String, parent: Control, cb: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.toggled.connect(cb)
	_no_focus(c)
	parent.add_child(c)
	return c


func _button(text: String, parent: Control) -> Button:
	var b := Button.new()
	b.text = text
	_no_focus(b)
	parent.add_child(b)
	return b


func _no_focus(c: Control) -> void:
	c.focus_mode = Control.FOCUS_NONE


func _process(delta: float) -> void:
	_toast_t -= delta
	_stamina.value = GameState.stamina
	_stamina_fill.bg_color = Color(0.85, 0.3, 0.2) if GameState.exhausted else Color(0.95, 0.8, 0.35)
	_health.value = GameState.health
	_water.value = GameState.water
	_food.value = GameState.food
	var hour_txt := "실내 " if GameState.current_level != "field" else ""
	_weather.text = "%s기온 %.1f°C · 습도 %d%%" % [hour_txt, GameState.local_temp(), int(round(GameState.humidity))]
	var bt := GameState.body_temp
	_temp.text = "체온 %.1f°C" % bt
	_temp.add_theme_color_override("font_color", Color(0.55, 0.75, 1.0) if bt < 35.8 else (Color(1.0, 0.55, 0.35) if bt > 37.4 else Color(0.85, 0.85, 0.8)))
	_ammo.visible = GameState.equipped.weapon == "산탄총"
	_ammo.text = "산탄총 %d/%d · 여분 %d발  [좌클릭 사격 · R 장전]" % [GameState.ammo, GameState.MAG, GameState.spare_shells()]
	var fx := GameState.status_effects()
	_effects.text = " · ".join(fx)
	_effects.visible = not fx.is_empty()
	# 위험할 때 막대가 깜빡인다
	var blink := 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.012)
	_health.modulate.a = blink if GameState.health < 25.0 else 1.0
	_water.modulate.a = blink if GameState.water < 20.0 else 1.0
	_toast.visible = _toast_t > 0.0
	_objective.text = GameState.objective_text()
	_time_label.text = "시간 %s  (%s)" % [GameState.clock_text(), "실내" if GameState.current_level != "field" else "필드"]
	_slider.set_value_no_signal(GameState.hour)
	_run_check.set_pressed_no_signal(GameState.time_running)
	_flash_check.set_pressed_no_signal(GameState.flashlight_on)
	_storm_check.set_pressed_no_signal(GameState.storm_target > 0.5)
	_cloud_check.set_pressed_no_signal(GameState.clouds_target > 0.01)
	var sig := "|".join(GameState.inventory) + "#" + "|".join(GameState.equipped.values())
	if _bag_sig != sig:
		_bag_sig = sig
		_bag_count = GameState.inventory.size()
		_bag_title.text = "가방 (%d)" % _bag_count
		for c in _bag.get_children():
			if c != _bag_title:
				c.queue_free()
		_refresh_equip()
		for i in GameState.inventory.size():
			var item := GameState.inventory[i]
			var row := _item_row(item)
			if GameState.equip_slot(item) != "":
				var eb := _button("착용", row)
				eb.pressed.connect(func():
					toast(GameState.equip(i)))
			if GameState.is_readable(item):
				var rb := _button("읽기", row)
				rb.pressed.connect(func(): read(item))
			if GameState.is_consumable(item):
				var b := _button("사용", row)
				b.pressed.connect(func():
					var msg := GameState.use_item(i)
					if msg != "":
						toast(msg))
			_bag.add_child(row)


func toggle_equip() -> void:
	_equip_panel.visible = not _equip_panel.visible


## 장비창 다시 그리기: 칸마다 아이콘 + 이름 + 벗기 버튼
func _refresh_equip() -> void:
	for c in _equip_box.get_children():
		c.queue_free()
	var title := Label.new()
	title.text = "장비 (C)"
	_equip_box.add_child(title)
	for slot in GameState.EQUIP_SLOTS:
		var item: String = GameState.equipped[slot]
		var row: HBoxContainer
		if item == "":
			row = HBoxContainer.new()
			var pad := ColorRect.new()
			pad.color = Color(1, 1, 1, 0.08)
			pad.custom_minimum_size = Vector2(32, 32)
			row.add_child(pad)
			var l := Label.new()
			l.text = "(비어 있음)"
			l.modulate = Color(1, 1, 1, 0.5)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(l)
		else:
			row = _item_row(item)
			var b := _button("벗기", row)
			b.pressed.connect(func(): GameState.unequip(slot))
		var sl := Label.new()
		sl.text = GameState.EQUIP_SLOTS[slot]
		sl.custom_minimum_size.x = 36
		sl.add_theme_font_size_override("font_size", 13)
		row.add_child(sl)
		row.move_child(sl, 0)
		_equip_box.add_child(row)


func toggle_bag() -> void:
	_bag_panel.visible = not _bag_panel.visible


func toggle_map() -> void:
	map_open = not map_open
	_map.visible = map_open
	_map.queue_redraw()


func update_map_player(tile: Vector2, facing: Vector2) -> void:
	_map.player_tile = tile
	_map.player_facing = facing
	if map_open:
		_map.queue_redraw()


func toast(text: String, secs := 2.0) -> void:
	_toast.text = text
	_toast_t = maxf(secs, 1.2 + text.length() * 0.06)


## 아이템을 읽는다 (플래그도 켜짐)
func read(item: String) -> void:
	var r := GameState.read_item(item)
	_reader_title.text = r[0]
	_reader_text.text = r[1]
	_reader.visible = true
	reader_open = true


func close_reader() -> void:
	_reader.visible = false
	reader_open = false


func show_ending(on: bool) -> void:
	_ending.visible = on
	_fade.color.a = 0.0


func set_prompt(text: String, progress: float) -> void:
	_prompt.text = text
	_progress.visible = progress > 0.0
	_progress.value = progress


func open_search(title: String, items: PackedStringArray) -> void:
	_win_title.text = title
	refresh_search(items)
	_window.visible = true
	window_open = true


func refresh_search(items: PackedStringArray) -> void:
	for c in _win_list.get_children():
		c.queue_free()
	if items.is_empty():
		var l := Label.new()
		l.text = "더 이상 쓸 만한 게 없다."
		l.modulate = Color(0.8, 0.8, 0.8)
		_win_list.add_child(l)
		return
	for i in items.size():
		var row := _item_row(items[i])
		var b := _button("가져가기", row)
		b.pressed.connect(func(): take_requested.emit(i))
		_win_list.add_child(row)


## 아이콘(16px을 2배로) + 이름 한 줄
func _item_row(item: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var ic := TextureRect.new()
	ic.texture = Items.icon(item)
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.custom_minimum_size = Vector2(32, 32)
	row.add_child(ic)
	var l := Label.new()
	l.text = item
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	return row


func close_search() -> void:
	_window.visible = false
	window_open = false


func fade_to(alpha: float, time: float) -> void:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", alpha, time)
	await tw.finished
