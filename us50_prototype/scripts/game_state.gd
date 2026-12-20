extends Node
## 전역 상태: 시간, 날씨, 손전등, 인벤토리, 수색 기록.
## 씬을 바꿔도 유지된다 (오토로드).

const DAY_SECONDS := 18.0 * 60.0  # 게임 하루 = 실시간 18분

var hour := 16.5               # 0~24
var game_hours := 0.0          # 시작부터 흐른 게임 속 시간(시간 단위, 배속 반영). 코요테 시체 등
var time_running := true
var time_scale := 1.0          # 디버그 배속
var storm_target := 0.0        # 모래바람 목표 세기 0~1
var storm := 0.0               # 현재 세기 (서서히 따라감)
## v52 구름 낀 날씨: 하늘의 구름 덮인 비율 0~1. 구름 그림자가 바람 따라 땅 위를 흘러간다.
## weather_auto면 게임 속 한두 시간마다 맑음/구름 조금/구름 많음이 바뀐다. H 키·디버그 패널로 직접 켜고 끄면 자동 변화는 멈춤.
const CLOUDS_DEFAULT := 0.5
var clouds_target := CLOUDS_DEFAULT
var clouds := CLOUDS_DEFAULT
var weather_auto := true
var _next_weather_h := 2.0     # 다음 날씨 변화까지 남은 게임 시간(시간)
var cloud_wind := Vector2(1.6, 0.7)   # 구름이 흘러가는 속도 (m/게임 초, 배속 반영)
var cloud_offset := Vector2.ZERO      # 흘러간 누적 거리 (m)
var under_cloud := 0.0         # 주인공이 구름 그늘 속에 있는 정도 0~1 (main.gd가 채움). 한낮 더위를 줄인다
## 도로 위에 쌓인 모래 0~1. 모래바람이 불면 쌓이고(센 바람 약 1분이면 가득), 그친 뒤에도 남아
## 아주 천천히(게임 속 반나절쯤) 바람에 쓸려 간다. 셰이더 전역값 road_sand로 도로에 그린다.
var road_sand := 0.0
const ROAD_SAND_GAIN := 1.0 / 60.0
const ROAD_SAND_LOSS := 1.0 / 1200.0
var flashlight_on := false
var inventory: PackedStringArray = []
var looted := {}               # "레벨/노드이름" -> 남은 아이템 목록 (재생성 없음)
var current_level := ""
var stamina := 100.0           # 0~100. 달리면 줄고, 쉬면 찬다
var exhausted := false         # 바닥나면 30까지 찰 때까지 못 달림
var discovered := {}           # 가 본 장소 이름 -> true (지도에 그려짐)
var power := {}                # 전기 회로 이름 -> 켜짐 여부 (발전기 "station")

# ---- 생존 수치 (0~100) ----
var health := 100.0            # 체력: 데미지, 배고픔, 날씨(모래바람·한낮 더위)에 깎인다
var water := 100.0             # 수분: 시간이 지나면 줄고, 한낮 야외·달리기에 더 빨리 준다
var food := 100.0              # 포만감: 0이 되면 체력이 깎인다 (체력 막대 아래 얇은 줄)
# ---- 날씨: 네바다 중부(50번 국도 오스틴 부근, 해발 약 2,000m) 7월 평년값 ----
# 평균 최고 28.3°C(82.9°F) / 최저 15.6°C(60.1°F), 평균 상대습도 26%.
# 습도는 새벽에 높고(약 42%) 오후에 낮다(약 14%). 출처: weather-us.com 오스틴 NV 기후표
const CLIMATE_HIGH := 28.3
const CLIMATE_LOW := 15.6
const HUMID_DAWN := 42.0
const HUMID_AFTERNOON := 14.0
var air_temp := 20.0           # 현재 기온 (°C)
var humidity := 30.0           # 현재 상대습도 (%)

# ---- 장비: 무기 / 모자 / 의상 ----
const EQUIP_SLOTS := {"weapon": "무기", "hat": "모자", "outfit": "의상"}
## 착용 가능한 아이템 -> 슬롯. 효과는 temp_target()에서 쓴다.
const EQUIPPABLE := {
	"산탄총": "weapon",
	"카우보이 모자": "hat", "야구모자": "hat", "기관사 모자": "hat",
	"두꺼운 외투": "outfit", "낡은 재킷": "outfit", "여름 셔츠": "outfit",
}
var equipped := {"weapon": "", "hat": "", "outfit": ""}

var body_temp := 36.5          # 체온(°C). 밤 야외는 내려가고 한낮 더위엔 올라간다. 실내·불 근처·외투로 유지
var near_fire := false
var fire_warmth_t := 0.0       # 불이 매 프레임 갱신, 0이 되면 near_fire 꺼짐
var ammo := 0                  # 산탄총에 장전된 탄 (최대 MAG)
var loose_shells := 0          # 상자를 뜯고 남은 낱개 산탄
const MAG := 4
var coyotes_dead := {}         # 죽은 코요테 (무리/번호) -> true
var threats_enabled := true    # 코요테 등 위협 (클리어 테스트는 끔)
var exploded := {}             # 폭발한 물건 (레벨/경로) -> true                  # 산탄총에 장전된 탄         # 불 근처 (폭발 후 남은 불 등)
var sprinting := false         # 플레이어가 달리는 중 (player.gd가 갱신)
var survival_enabled := true
signal damaged(amount: float, reason: String)
signal collapsed

const WATER_DRAIN := 0.10      # 초당 (x1 기준: 약 17분이면 바닥)
const FOOD_DRAIN := 0.06
## 먹고 마실 수 있는 것: 아이템 -> [수분, 포만감, 체력]
const CONSUMABLES := {
	"물병 (500ml)": [30, 0, 0],
	"물병 (1L)": [55, 0, 0],
	"탄산음료 (미지근함)": [18, 4, 0],
	"통조림 (콩)": [0, 35, 0],
	"통조림 (복숭아)": [10, 25, 0],
	"말린 육포": [-6, 28, 0],
	"상한 통조림": [0, 15, -12],
	"흙탕물 한 병": [35, 0, -4],
	"빈 물병": [0, 0, 0],
}

# ---- 탈출 루트 (데모 클리어: 철교 건너 정비반 트럭) ----
var flags := {}                # 진행 플래그: diary_read, photo_read, rail_map_read, siphoned, cleared
const FUEL_ITEMS := ["휘발유 든 기름통", "휘발유 반 통"]
const BATTERY := "자동차 배터리"
const TRUCK_KEY := "정비반 트럭 열쇠"
## 배터리를 넣어 두던 곳 (죽으면 여기로 돌아간다)
const BATTERY_HOME := "camper_interior/Props/FloorHatch"
## 읽을 수 있는 것: 아이템 -> [제목, 본문, 켜지는 플래그]
const READABLE := {
	"누군가의 일기장": ["누군가의 일기장 (마지막 장)",
		"열차가 뒤집힌 지 사흘째.\n기관사 행크 아저씨는 정비반 트럭 열쇠를 운전실 사물함에 넣고 잠갔다.\n번호는 다리 번호랑 같다고 했다. 0507.\n\n트럭은 철교 BR. 50-7 건너 정비 기지에 있다.\n기름도 없고 배터리도 빼 갔다고. 주유소엔 발전기가 있었는데.\n\n나는 그 다리를 건널 자신이 없어서 이 방으로 도망쳤다.\n물이 다 떨어져 간다.",
		"diary_read"],
	"누렇게 바랜 사진": ["누렇게 바랜 사진",
		"캠핑카 앞에서 웃고 있는 노부부.\n\n뒷면에 연필로 쓴 메모:\n'여보, 새 배터리는 바닥 밑 수납칸에 넣어 뒀어요.\n깔개만 들추면 돼요. — M'",
		"photo_read"],
	"철도 노선도": ["대륙횡단선 노선도",
		"네바다 구간 노선도. 낭떠러지 위 BR. 50-7 철교에 빨간 동그라미가 쳐져 있다.\n다리 건너편(서쪽)에 손글씨:\n'정비 기지 7 — 정비반 픽업 있음'\n\n(지도에 철교와 정비 기지가 표시되었다)",
		"rail_map_read"],
	"샌프란시스코 바다 엽서": ["샌프란시스코 바다 엽서",
		"파란 바다와 붉은 다리.\n오션시티를 떠나던 날 산 엽서다.\n\n'이 바다 앞에 서면 다 끝나는 거다.'",
		""],
}

## 지도에 기록되는 장소 (필드 칸 좌표). 가까이(radius 칸) 가면 기록된다.
const LANDMARKS := [
	{"name": "내 오토바이", "pos": Vector2(6, 6.6), "radius": 8.0, "mark": "bike"},
	{"name": "폐주유소", "pos": Vector2(0, -2), "radius": 10.0, "mark": "station"},
	{"name": "오아시스", "pos": Vector2(-27, -3), "radius": 10.0, "mark": "water"},
	{"name": "폐모텔", "pos": Vector2(30, -6), "radius": 11.0, "mark": "motel"},
	{"name": "길가 상가", "pos": Vector2(59, -3), "radius": 11.0, "mark": "shops"},
	{"name": "캠핑카", "pos": Vector2(-44, -1), "radius": 9.0, "mark": "camper"},
	{"name": "철길", "pos": Vector2(-8, -19), "radius": 9.0, "mark": "rail"},
	{"name": "탈선한 열차", "pos": Vector2(27, -15.5), "radius": 11.0, "mark": "train"},
	{"name": "협곡", "pos": Vector2(0, -28), "radius": 9.0, "mark": "canyon"},
	{"name": "끊긴 도로", "pos": Vector2(79, 7.5), "radius": 9.0, "mark": "cliff"},
	{"name": "철교", "pos": Vector2(98, -19), "radius": 14.0, "mark": "bridge"},
	{"name": "철도 정비 기지", "pos": Vector2(128, -17), "radius": 12.0, "mark": "depot"},
]
const MAP_ITEM := "국도 지도"


func _init() -> void:
	_add_key("move_up", [KEY_W, KEY_UP])
	_add_key("move_down", [KEY_S, KEY_DOWN])
	_add_key("move_left", [KEY_A, KEY_LEFT])
	_add_key("move_right", [KEY_D, KEY_RIGHT])
	_add_key("interact", [KEY_E])
	_add_key("toggle_flashlight", [KEY_F])
	_add_key("toggle_storm", [KEY_G])
	_add_key("toggle_clouds", [KEY_H])
	_add_key("toggle_time", [KEY_T])
	_add_key("open_map", [KEY_M])
	_add_key("sprint", [KEY_SHIFT])
	_add_key("reload", [KEY_R])
	_add_key("toggle_bag", [KEY_I])
	_add_key("toggle_equip", [KEY_C])
	var rmb := InputEventMouseButton.new()
	rmb.button_index = MOUSE_BUTTON_LEFT
	InputMap.add_action("fire")
	InputMap.action_add_event("fire", rmb)


func _add_key(action: StringName, keys: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


func _process(delta: float) -> void:
	if time_running:
		var dh := delta * time_scale * 24.0 / DAY_SECONDS
		hour = fposmod(hour + dh, 24.0)
		game_hours += dh
	storm = move_toward(storm, storm_target, delta / 4.0)  # 약 4초에 걸쳐 변화
	_update_clouds(delta)
	if storm > 0.2:
		road_sand = minf(1.0, road_sand + ROAD_SAND_GAIN * storm * delta)
	else:
		road_sand = maxf(0.0, road_sand - ROAD_SAND_LOSS * delta)
	RenderingServer.global_shader_parameter_set("road_sand", road_sand)
	_update_weather()
	fire_warmth_t = maxf(0.0, fire_warmth_t - delta)
	near_fire = fire_warmth_t > 0.0
	if survival_enabled:
		_survival(delta)


## 구름: 목표 비율을 천천히 따라가고(약 8초), 바람에 흘러간다. 자동 날씨면 가끔 목표가 바뀐다.
func _update_clouds(delta: float) -> void:
	clouds = move_toward(clouds, clouds_target, delta / 8.0)
	var ts := time_scale if time_running else 0.0
	cloud_offset += cloud_wind * delta * minf(ts, 10.0)
	if time_running and weather_auto:
		_next_weather_h -= delta * time_scale * 24.0 / DAY_SECONDS
		if _next_weather_h <= 0.0:
			_next_weather_h = randf_range(1.0, 3.0)
			clouds_target = [0.0, 0.3, 0.5, 0.5, 0.7].pick_random()
			var a := randf_range(-0.6, 0.6)
			cloud_wind = Vector2(cos(a), sin(a)) * randf_range(1.0, 2.2) * (1.0 if randf() < 0.7 else -1.0)


func set_clouds(on: bool) -> void:
	weather_auto = false
	clouds_target = CLOUDS_DEFAULT if on else 0.0


## 한낮 더위 0~1 (야외에서만). 구름 그늘 속이면 직사광이 가려져 덜 덥다.
func heat() -> float:
	if current_level != "field":
		return 0.0
	var h := smoothstep(0.55, 0.95, sin(PI * (hour - 6.0) / 12.0)) if hour > 6.0 and hour < 18.0 else 0.0
	return h * (1.0 - 0.6 * under_cloud)


func outdoor_storm() -> float:
	return storm if current_level == "field" else 0.0


## 하루 기온: 새벽 5시 반 최저, 오후 3시 반 최고 (코사인 곡선). 모래바람은 3°C 낮추고 습도를 올린다.
func _update_weather() -> void:
	var phase := cos(TAU * (hour - 15.5) / 24.0)        # 15:30에 1, 03:30에 -1
	var t01 := (phase + 1.0) * 0.5
	air_temp = lerpf(CLIMATE_LOW, CLIMATE_HIGH, t01) - 3.0 * storm
	humidity = lerpf(HUMID_DAWN, HUMID_AFTERNOON, t01) + 8.0 * storm


## 지금 있는 곳의 기온 (실내는 그늘이라 덜 덥고 덜 춥다)
func local_temp() -> float:
	return air_temp if current_level == "field" else lerpf(air_temp, 22.0, 0.5)


func _survival(delta: float) -> void:
	var h := heat()
	water = maxf(0.0, water - WATER_DRAIN * (1.0 + 1.2 * h + (1.2 if sprinting else 0.0)) * delta)
	food = maxf(0.0, food - FOOD_DRAIN * (1.0 + (0.8 if sprinting else 0.0)) * delta)
	_update_temp(delta, h)
	var loss := 0.0
	if body_temp < 35.0: loss += 0.3 * (35.0 - body_temp + 0.5)   # 저체온
	if body_temp > 38.0: loss += 0.15 * (body_temp - 38.0 + 0.3)  # 열사병
	if water <= 0.0: loss += 0.6
	if food <= 0.0: loss += 0.35
	loss += 0.25 * outdoor_storm()                 # 모래바람에 숨이 막힘
	if h > 0.5 and water < 25.0: loss += 0.15      # 갈증 + 한낮 더위
	if loss > 0.0:
		_hurt(loss * delta)
	elif temp_ok() and food > 50.0 and water > 20.0:
		# 체력 회복 아이템은 없다. 배부르고 체온이 유지되면 저절로 회복된다.
		health = minf(100.0, health + 0.25 * delta)


func temp_ok() -> bool:
	return body_temp >= 35.8 and body_temp <= 37.4


## 체온이 서서히 따라가는 목표값: 기온 + 한낮 직사광선 + 장비 + 불
func temp_target(h: float) -> float:
	var air := local_temp()
	# 추위는 기온에 민감하게, 더위는 완만하게 (QA 밸런스: 한낮 맨머리로 걸어도 '더위 먹음' 정도)
	var t := 36.6 + (air - 22.0) * (0.25 if air < 22.0 else 0.12)
	var sun := h * 0.75
	if equipped.hat != "":
		sun *= 0.4                               # 모자는 햇볕을 가려 준다
	t += sun
	if water < 25.0:
		t += 0.5                                 # 목마르면 열을 못 식힌다
	var o: String = equipped.outfit
	if t < 36.6:
		var warm := 0.0
		if o == "두꺼운 외투": warm = 2.2
		elif o == "낡은 재킷": warm = 1.2
		elif o == "여름 셔츠": warm = 0.2
		if "담요" in inventory: warm += 0.6
		t = minf(36.6, t + warm)
	else:
		if o == "두꺼운 외투": t += 0.6 * h      # 한낮의 외투는 덥다
		elif o == "여름 셔츠": t -= 0.4
	if near_fire:
		t = maxf(t, 37.0)
	if sprinting:
		t += 0.6
	return t


func _update_temp(delta: float, h: float) -> void:
	body_temp = move_toward(body_temp, temp_target(h), 0.03 * delta)


## 외부 데미지 (넘어짐, 날카로운 것, 나중에 적 등)
func damage(amount: float, reason := "") -> void:
	if health > 0.0:
		Sfx.play("hurt")
	_hurt(amount)
	damaged.emit(amount, reason)


func _hurt(amount: float) -> void:
	if health <= 0.0:
		return
	health = maxf(0.0, health - amount)
	if health <= 0.0:
		collapsed.emit()


## 지금 체력을 깎고 있는 원인들 (HUD 표시용)
func status_effects() -> PackedStringArray:
	var out: PackedStringArray = []
	if food <= 0.0: out.append("굶주림")
	elif food < 25.0: out.append("배고픔")
	if water <= 0.0: out.append("탈수")
	elif water < 25.0: out.append("갈증")
	if body_temp < 35.0: out.append("저체온")
	elif body_temp < 35.8: out.append("추위")
	elif body_temp > 38.0: out.append("열사병")
	elif body_temp > 37.4: out.append("더위 먹음")
	if outdoor_storm() > 0.3: out.append("모래바람")
	if carrying_battery(): out.append("무거운 배터리 (달리기 불가)")
	if heat() > 0.5 and body_temp <= 37.4: out.append("한낮 더위")
	elif under_cloud > 0.5 and current_level == "field" and hour > 9.0 and hour < 17.0: out.append("구름 그늘")
	if health < 100.0 and out.is_empty() and temp_ok() and food > 50.0 and water > 20.0:
		out.append("회복 중")
	return out


func spare_shells() -> int:
	return loose_shells + inventory.count("산탄 (4발)") * 4


func equip_slot(item: String) -> String:
	return EQUIPPABLE.get(item, "")


## 가방의 index번째를 착용 (같은 칸에 있던 것은 가방으로)
func equip(index: int) -> String:
	var item := inventory[index]
	var slot := equip_slot(item)
	if slot == "":
		return ""
	inventory.remove_at(index)
	if equipped[slot] != "":
		inventory.append(equipped[slot])
	equipped[slot] = item
	return "%s 착용." % item


func unequip(slot: String) -> void:
	if equipped[slot] != "":
		inventory.append(equipped[slot])
		equipped[slot] = ""


func is_consumable(item: String) -> bool:
	return CONSUMABLES.has(item) and item != "빈 물병"


## 가방의 index번째를 먹거나 마신다. 알림 문구를 돌려준다.
func use_item(index: int) -> String:
	var item := inventory[index]
	if not is_consumable(item):
		return ""
	var e: Array = CONSUMABLES[item]
	water = clampf(water + e[0], 0.0, 100.0)
	food = clampf(food + e[1], 0.0, 100.0)
	inventory.remove_at(index)
	if e[2] < 0:
		damage(-e[2], "상한 음식")
		return "%s... 속이 좋지 않다." % item
	if item.begins_with("물병") or item.begins_with("흙탕물"):
		inventory.append("빈 물병")
	return ("%s을(를) 마셨다." if e[0] > e[1] else "%s을(를) 먹었다.") % item


func get_loot(key: String, default_loot: PackedStringArray) -> PackedStringArray:
	if not looted.has(key):
		looted[key] = default_loot.duplicate()
	return looted[key]


func take_item(key: String, index: int) -> void:
	var items: PackedStringArray = looted[key]
	inventory.append(items[index])
	items.remove_at(index)
	looted[key] = items


func clock_text() -> String:
	var h := int(hour)
	var m := int((hour - h) * 60.0)
	return "%02d:%02d" % [h, m]


# ---------------- 탈출 루트 ----------------

func is_readable(item: String) -> bool:
	return READABLE.has(item)


## 읽기: [제목, 본문]을 돌려주고 플래그를 켠다
func read_item(item: String) -> Array:
	var r: Array = READABLE[item]
	if r[2] != "":
		flags[r[2]] = true
	if r[2] == "rail_map_read":
		discovered["철교"] = true
		discovered["철도 정비 기지"] = true
	return [r[0], r[1]]


func has_fuel() -> bool:
	for f in FUEL_ITEMS:
		if f in inventory:
			return true
	return false


func carrying_battery() -> bool:
	return BATTERY in inventory


## 지금 할 일 (HUD 상단). 퀘스트 마커 없이 단서에서 알게 된 것만 보여 준다.
func objective_text() -> String:
	if flags.get("cleared", false):
		return ""
	var know_truck: bool = flags.get("diary_read", false) or flags.get("rail_map_read", false)
	if not know_truck:
		return "오토바이는 고칠 수 없다. 서쪽(오른쪽)으로 갈 방법을 찾자."
	var missing: PackedStringArray = []
	if not has_fuel(): missing.append("기름")
	if not carrying_battery(): missing.append("배터리")
	if not TRUCK_KEY in inventory: missing.append("트럭 열쇠")
	if missing.is_empty():
		return "철교를 건너 정비 기지의 트럭으로 가자."
	var hints: PackedStringArray = []
	if "기름" in missing:
		hints.append("기름: 주유소 발전기 + 주유기" if flags.get("diary_read", false) else "기름")
	if "배터리" in missing:
		hints.append("배터리: 캠핑카 바닥 밑" if flags.get("photo_read", false) else "배터리")
	if "트럭 열쇠" in missing:
		hints.append("열쇠: 기관차 운전실 (0507)" if flags.get("diary_read", false) else "트럭 열쇠")
	return "정비반 트럭을 움직이려면 — " + " · ".join(hints)


## 처음부터: 모든 진행 상태를 시작값으로
func reset() -> void:
	hour = 16.5
	game_hours = 0.0
	time_running = true
	storm_target = 0.0
	storm = 0.0
	clouds_target = CLOUDS_DEFAULT
	clouds = CLOUDS_DEFAULT
	weather_auto = true
	_next_weather_h = 2.0
	cloud_wind = Vector2(1.6, 0.7)
	cloud_offset = Vector2.ZERO
	under_cloud = 0.0
	road_sand = 0.0
	flashlight_on = false
	inventory = PackedStringArray()
	looted = {}
	stamina = 100.0
	exhausted = false
	discovered = {}
	power = {}
	health = 100.0
	water = 100.0
	food = 100.0
	equipped = {"weapon": "", "hat": "", "outfit": ""}
	body_temp = 36.5
	fire_warmth_t = 0.0
	ammo = 0
	loose_shells = 0
	exploded = {}
	coyotes_dead = {}
	flags = {}
