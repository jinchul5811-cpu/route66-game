extends Control
## 손그림 수첩 지도. 퀘스트 표시 없이, 가 본 장소만 그려진다.
## 지도 아이템('국도 지도')이 있어야 열 수 있다 (M 키).

const T := 1.41421356
## 지도에 그릴 범위(필드 칸 단위): x, z
const AREA := Rect2(-130, -65, 336, 120)

const PAPER := Color(0.88, 0.82, 0.66)
const INK := Color(0.25, 0.18, 0.12)
const FADED := Color(0.25, 0.18, 0.12, 0.35)

var player_tile := Vector2.ZERO
var player_facing := Vector2(0, 1)


func _to_map(tile: Vector2) -> Vector2:
	var r := Rect2(Vector2(24, 48), size - Vector2(48, 72))
	return r.position + (tile - AREA.position) / AREA.size * r.size


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	draw_rect(Rect2(Vector2(6, 6), size - Vector2(12, 12)), FADED, false, 2.0)
	var font := get_theme_default_font()
	draw_string(font, Vector2(24, 34), "50번 국도 — 내가 가 본 곳", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, INK)
	# 국도는 지도에 원래 인쇄된 것
	var y := _to_map(Vector2(0, 7.5)).y
	draw_line(Vector2(_to_map(AREA.position).x, y), Vector2(_to_map(AREA.end).x, y), INK, 4.0)
	draw_string(font, Vector2(_to_map(AREA.position).x + 4, y - 8), "US-50", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
	for x in range(int(AREA.position.x), int(AREA.end.x), 4):
		var p := _to_map(Vector2(x, 7.5))
		draw_line(p, p + Vector2(10, 0), PAPER, 1.0)
	# 가 본 장소
	for lm in GameState.LANDMARKS:
		if not GameState.discovered.has(lm.name):
			continue
		var p := _to_map(lm.pos)
		match lm.mark:
			"bike":
				draw_arc(p + Vector2(-7, 2), 4, 0, TAU, 10, INK, 2.0)
				draw_arc(p + Vector2(7, 2), 4, 0, TAU, 10, INK, 2.0)
				draw_line(p + Vector2(-7, 2), p + Vector2(2, -4), INK, 2.0)
				draw_line(p + Vector2(2, -4), p + Vector2(7, 2), INK, 2.0)
			"station":
				draw_rect(Rect2(p - Vector2(12, 9), Vector2(24, 18)), INK, false, 2.0)
				draw_line(p - Vector2(12, 9), p + Vector2(0, -18), INK, 2.0)
				draw_line(p + Vector2(0, -18), p + Vector2(12, -9), INK, 2.0)
			"motel":
				draw_rect(Rect2(p - Vector2(22, 7), Vector2(44, 14)), INK, false, 2.0)
				for k in 5:
					draw_line(p + Vector2(-17 + k * 8.5, 7), p + Vector2(-17 + k * 8.5, 1), INK, 2.0)
			"shops":
				draw_rect(Rect2(p - Vector2(20, 6), Vector2(16, 12)), INK, false, 2.0)
				draw_rect(Rect2(p + Vector2(4, -6), Vector2(16, 12)), INK, false, 2.0)
			"train":
				for k in 3:
					var c := p + Vector2(-22 + k * 15, k * 3)
					draw_set_transform(c, deg_to_rad(-10 - k * 12), Vector2.ONE)
					draw_rect(Rect2(Vector2(-7, -3), Vector2(14, 6)), INK, false, 2.0)
					draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
			"camper":
				draw_rect(Rect2(p - Vector2(12, 5), Vector2(24, 10)), INK, false, 2.0)
				draw_circle(p + Vector2(-6, 6), 2.5, INK)
				draw_circle(p + Vector2(6, 6), 2.5, INK)
			"rail":
				var a := Vector2(_to_map(AREA.position).x, p.y)
				var b := Vector2(_to_map(AREA.end).x, p.y)
				draw_line(a, b, INK, 2.0)
				var x := a.x
				while x < b.x:
					draw_line(Vector2(x, p.y - 4), Vector2(x, p.y + 4), INK, 1.0)
					x += 8.0
			"canyon":
				for k in 4:
					draw_line(p + Vector2(-50 + k * 4, -6 - k * 4), p + Vector2(-10, -6 - k * 4), INK, 1.5)
					draw_line(p + Vector2(10, -6 - k * 4), p + Vector2(50 - k * 4, -6 - k * 4), INK, 1.5)
			"cliff":
				# 지도에 인쇄된 도로 위에 손으로 그은 균열 표시
				for k in 7:
					var yy := -30.0 + k * 10.0
					draw_line(p + Vector2(4 + (k % 2) * 6, yy), p + Vector2(10 - (k % 2) * 6, yy + 10), INK, 2.0)
				draw_line(p + Vector2(-6, -6), p + Vector2(6, 6), Color(0.7, 0.15, 0.1), 3.0)
				draw_line(p + Vector2(-6, 6), p + Vector2(6, -6), Color(0.7, 0.15, 0.1), 3.0)
			"bridge":
				draw_line(p + Vector2(-34, -3), p + Vector2(34, -3), INK, 2.0)
				draw_line(p + Vector2(-34, 3), p + Vector2(34, 3), INK, 2.0)
				for k in 12:
					draw_line(p + Vector2(-32 + k * 6, 3), p + Vector2(-29 + k * 6, 12), INK, 1.5)
			"depot":
				# 창고 + 트럭 (철도 노선도에 손글씨로 표시된 곳)
				draw_rect(Rect2(p + Vector2(-4, -16), Vector2(20, 12)), INK, false, 2.0)
				draw_rect(Rect2(p + Vector2(-16, 0), Vector2(14, 7)), INK, false, 2.0)
				draw_circle(p + Vector2(-13, 8), 2.0, INK)
				draw_circle(p + Vector2(-5, 8), 2.0, INK)
				draw_arc(p, 24, 0, TAU, 24, Color(0.7, 0.15, 0.1), 2.0)
			"water":
				draw_circle(p, 12, Color(0.3, 0.45, 0.55, 0.6))
				draw_arc(p, 12, 0, TAU, 20, INK, 2.0)
			_:
				draw_circle(p, 4, INK)
		draw_string(font, p + Vector2(-45, 28), lm.name, HORIZONTAL_ALIGNMENT_CENTER, 90, 14, INK)
	# 현재 위치 (작은 화살표)
	var pp := _to_map(player_tile)
	var f := player_facing.normalized() if player_facing.length() > 0.01 else Vector2(0, 1)
	var side := Vector2(-f.y, f.x)
	draw_colored_polygon(PackedVector2Array([pp + f * 10, pp - f * 6 + side * 6, pp - f * 6 - side * 6]), Color(0.7, 0.15, 0.1))
	draw_string(font, Vector2(24, size.y - 14), "M 닫기", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, FADED)
