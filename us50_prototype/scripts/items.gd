class_name Items
extends RefCounted
## 아이템 목록과 아이콘.
## res://icons/<id>.png 파일이 있으면 그 그림을 쓰고, 없으면 16×16 임시 아이콘을 코드로 그린다.
## 새 도트 아이콘을 그리면 icons 폴더에 같은 id 이름으로 넣기만 하면 된다.

const DB := {
	"물병 (500ml)": {"id": "water_small", "shape": "bottle", "color": Color(0.45, 0.7, 0.95)},
	"물병 (1L)": {"id": "water_large", "shape": "bottle", "color": Color(0.35, 0.6, 0.95)},
	"통조림 (콩)": {"id": "can_beans", "shape": "can", "color": Color(0.75, 0.45, 0.25)},
	"통조림 (복숭아)": {"id": "can_peach", "shape": "can", "color": Color(0.95, 0.6, 0.35)},
	"타이어 레버": {"id": "tire_lever", "shape": "tool", "color": Color(0.6, 0.62, 0.66)},
	"빈 기름통": {"id": "jerry_can", "shape": "jerry", "color": Color(0.8, 0.2, 0.15)},
	"손전등 배터리": {"id": "battery", "shape": "battery", "color": Color(0.9, 0.75, 0.2)},
	"지도 조각": {"id": "map_piece", "shape": "paper", "color": Color(0.85, 0.78, 0.6)},
	"녹슨 열쇠": {"id": "rusty_key", "shape": "key", "color": Color(0.7, 0.45, 0.25)},
	"손전등": {"id": "flashlight", "shape": "battery", "color": Color(0.3, 0.3, 0.35)},
	"담요": {"id": "blanket", "shape": "paper", "color": Color(0.6, 0.25, 0.2)},
	"흙탕물 한 병": {"id": "muddy_water", "shape": "bottle", "color": Color(0.55, 0.5, 0.35)},
	"국도 지도": {"id": "road_map", "shape": "map", "color": Color(0.88, 0.82, 0.62)},
	"샌프란시스코 바다 엽서": {"id": "sf_postcard", "shape": "paper", "color": Color(0.55, 0.78, 0.9)},
	"동전 몇 개": {"id": "coins", "shape": "box", "color": Color(0.8, 0.75, 0.4)},
	"탄산음료 (미지근함)": {"id": "soda", "shape": "can", "color": Color(0.8, 0.2, 0.18)},
	"구겨진 지폐": {"id": "cash", "shape": "paper", "color": Color(0.55, 0.7, 0.45)},
	"낡은 재킷": {"id": "jacket", "shape": "box", "color": Color(0.45, 0.35, 0.25)},
	"50번 국도 관광 안내 책자": {"id": "brochure", "shape": "paper", "color": Color(0.9, 0.6, 0.3)},
	"누군가의 일기장": {"id": "diary", "shape": "paper", "color": Color(0.35, 0.25, 0.3)},
	"빈 지갑": {"id": "wallet", "shape": "box", "color": Color(0.35, 0.22, 0.15)},
	"여름 셔츠": {"id": "shirt", "shape": "box", "color": Color(0.85, 0.5, 0.45)},
	"말린 육포": {"id": "jerky", "shape": "box", "color": Color(0.50, 0.28, 0.18)},
	"녹슨 캔따개": {"id": "opener", "shape": "tool", "color": Color(0.55, 0.40, 0.30)},
	"상한 통조림": {"id": "can_bad", "shape": "can", "color": Color(0.45, 0.50, 0.30)},
	"빈 병": {"id": "bottle_empty", "shape": "bottle", "color": Color(0.60, 0.75, 0.65)},
	"그을린 라이터": {"id": "lighter", "shape": "battery", "color": Color(0.25, 0.25, 0.25)},
	"스프레이 캔 (빨강)": {"id": "spray", "shape": "can", "color": Color(0.85, 0.15, 0.10)},
	"가스 버너": {"id": "burner", "shape": "box", "color": Color(0.50, 0.50, 0.55)},
	"캠핑용 물통 (빈 것)": {"id": "jug", "shape": "jerry", "color": Color(0.30, 0.50, 0.80)},
	"누렇게 바랜 사진": {"id": "photo", "shape": "paper", "color": Color(0.85, 0.75, 0.50)},
	"숯": {"id": "charcoal", "shape": "box", "color": Color(0.15, 0.14, 0.13)},
	"철도 노선도": {"id": "rail_map", "shape": "map", "color": Color(0.80, 0.78, 0.65)},
	"빈 깡통": {"id": "tin", "shape": "can", "color": Color(0.60, 0.60, 0.62)},
	"열차 승차권 (샌프란시스코행)": {"id": "ticket", "shape": "paper", "color": Color(0.90, 0.85, 0.60)},
	"건전지 (AA)": {"id": "aa", "shape": "battery", "color": Color(0.80, 0.60, 0.20)},
	"담배 한 갑": {"id": "cigs", "shape": "box", "color": Color(0.85, 0.85, 0.80)},
	"가게 열쇠": {"id": "store_key", "shape": "key", "color": Color(0.75, 0.70, 0.40)},
	"빈 물병": {"id": "bottle_empty2", "shape": "bottle", "color": Color(0.70, 0.80, 0.85)},
	"두꺼운 외투": {"id": "coat", "shape": "box", "color": Color(0.35, 0.30, 0.25)},
	"산탄총": {"id": "shotgun", "shape": "gun", "color": Color(0.45, 0.3, 0.18)},
	"산탄 (4발)": {"id": "shells", "shape": "shells", "color": Color(0.75, 0.15, 0.12)},
	"카우보이 모자": {"id": "cowboy_hat", "shape": "hat", "color": Color(0.55, 0.38, 0.22)},
	"야구모자": {"id": "cap", "shape": "hat", "color": Color(0.2, 0.3, 0.55)},
	"찢어진 엽서": {"id": "postcard", "shape": "paper", "color": Color(0.9, 0.85, 0.8)},
	"휘발유 든 기름통": {"id": "jerry_full", "shape": "jerry", "color": Color(0.95, 0.35, 0.1)},
	"휘발유 반 통": {"id": "jerry_half", "shape": "jerry", "color": Color(0.85, 0.45, 0.2)},
	"고무 호스": {"id": "hose", "shape": "tool", "color": Color(0.15, 0.4, 0.2)},
	"자동차 배터리": {"id": "car_battery", "shape": "battery", "color": Color(0.15, 0.15, 0.18)},
	"정비반 트럭 열쇠": {"id": "truck_key", "shape": "key", "color": Color(0.85, 0.8, 0.3)},
	"기관사 모자": {"id": "engineer_cap", "shape": "hat", "color": Color(0.25, 0.3, 0.45)},
	"무전기 (고장)": {"id": "radio", "shape": "battery", "color": Color(0.3, 0.32, 0.28)},
	"녹슨 공구 상자": {"id": "toolbox", "shape": "box", "color": Color(0.6, 0.2, 0.15)},
}

static var _cache := {}


static func icon(item_name: String) -> Texture2D:
	if _cache.has(item_name):
		return _cache[item_name]
	var info: Dictionary = DB.get(item_name, {"id": "unknown", "shape": "box", "color": Color(0.6, 0.5, 0.4)})
	var path := "res://icons/%s.png" % info.id
	var tex: Texture2D
	if ResourceLoader.exists(path):
		tex = load(path)
	else:
		tex = ImageTexture.create_from_image(_draw(info.shape, info.color))
	_cache[item_name] = tex
	return tex


static func _draw(shape: String, c: Color) -> Image:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	var dark := c.darkened(0.45)
	var light := c.lightened(0.35)
	var o := Color(0.08, 0.06, 0.05)  # 외곽선
	match shape:
		"bottle":
			_rect(img, 6, 1, 4, 3, o); _rect(img, 7, 2, 2, 2, Color(0.9, 0.9, 0.9))
			_rect(img, 4, 4, 8, 11, o); _rect(img, 5, 5, 6, 9, c); _rect(img, 6, 6, 1, 6, light)
			_rect(img, 5, 9, 6, 2, Color(1, 1, 1, 0.9))
		"can":
			_rect(img, 3, 3, 10, 11, o); _rect(img, 4, 4, 8, 9, c)
			_rect(img, 4, 4, 8, 1, light); _rect(img, 4, 12, 8, 1, dark); _rect(img, 4, 7, 8, 3, Color(0.95, 0.92, 0.85))
		"tool":
			for i in 11:
				_rect(img, 2 + i, 12 - i, 2, 2, o)
				_rect(img, 3 + i, 12 - i, 1, 1, c)
			_rect(img, 11, 1, 4, 3, o); _rect(img, 12, 2, 2, 1, light)
		"jerry":
			_rect(img, 3, 2, 6, 3, o); _rect(img, 4, 3, 4, 1, dark)
			_rect(img, 2, 4, 12, 11, o); _rect(img, 3, 5, 10, 9, c); _rect(img, 4, 6, 2, 6, light)
			_rect(img, 11, 1, 2, 3, o)
		"battery":
			_rect(img, 7, 1, 2, 2, o); _rect(img, 5, 3, 6, 12, o); _rect(img, 6, 4, 4, 10, c)
			_rect(img, 6, 4, 4, 3, Color(0.2, 0.2, 0.2)); _rect(img, 7, 8, 2, 1, dark)
		"key":
			_rect(img, 2, 4, 6, 6, o); _rect(img, 3, 5, 4, 4, c); _rect(img, 4, 6, 2, 2, Color(0, 0, 0, 0))
			_rect(img, 7, 6, 8, 2, o); _rect(img, 8, 6, 6, 1, c); _rect(img, 11, 8, 2, 3, o); _rect(img, 13, 8, 2, 2, o)
		"map":
			_rect(img, 1, 3, 14, 11, o); _rect(img, 2, 4, 12, 9, c)
			_rect(img, 5, 4, 1, 9, c.darkened(0.15)); _rect(img, 10, 4, 1, 9, c.darkened(0.15))
			_rect(img, 2, 9, 12, 1, Color(0.3, 0.3, 0.32)); _rect(img, 11, 6, 2, 2, Color(0.8, 0.2, 0.15))
		"paper":
			_rect(img, 2, 3, 12, 10, o); _rect(img, 3, 4, 10, 8, c)
			_rect(img, 4, 6, 6, 1, dark); _rect(img, 4, 8, 7, 1, dark); _rect(img, 11, 4, 2, 2, Color(0.8, 0.2, 0.2))
		"gun":
			# 대각선으로 놓인 산탄총: 나무 개머리판 + 검은 총열
			for i in 9:
				_rect(img, 5 + i, 9 - i, 2, 2, o)
				_rect(img, 6 + i, 9 - i, 1, 1, Color(0.32, 0.32, 0.35))
			_rect(img, 1, 9, 6, 5, o); _rect(img, 2, 10, 4, 3, c); _rect(img, 2, 10, 4, 1, light)
			_rect(img, 6, 10, 2, 3, o); _rect(img, 8, 6, 3, 3, o); _rect(img, 8, 7, 2, 1, c)
		"hat":
			_rect(img, 1, 10, 14, 3, o); _rect(img, 2, 11, 12, 1, c.darkened(0.2))
			_rect(img, 4, 4, 8, 7, o); _rect(img, 5, 5, 6, 5, c); _rect(img, 5, 5, 6, 1, light)
			_rect(img, 5, 8, 6, 1, dark)
		"shells":
			for k in 3:
				var x := 2 + k * 4
				_rect(img, x, 3, 4, 11, o); _rect(img, x + 1, 4, 2, 6, c); _rect(img, x + 1, 4, 1, 6, light)
				_rect(img, x + 1, 10, 2, 3, Color(0.85, 0.7, 0.3))
		_:
			_rect(img, 3, 3, 10, 10, o); _rect(img, 4, 4, 8, 8, c); _rect(img, 7, 6, 2, 3, light); _rect(img, 7, 10, 2, 1, light)
	return img


static func _rect(img: Image, x: int, y: int, w: int, h: int, col: Color) -> void:
	img.fill_rect(Rect2i(x, y, w, h), col)
