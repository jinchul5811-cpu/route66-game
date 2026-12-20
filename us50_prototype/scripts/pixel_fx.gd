class_name PixelFx
extends Sprite3D
## 한 번 재생하고 사라지는 도트 효과 스프라이트 (총구 화염, 탄착, 피격 등).
## PixelFx.spawn(parent, tex, cols, rows, frames, fps, pos, px)

var frames := 1
var fps := 12.0
var _t := 0.0


static func spawn(parent: Node, tex: Texture2D, cols: int, rows: int, n: int, fps_: float, pos: Vector3, px_scale := 1.0, billboard_ := true) -> PixelFx:
	var s := PixelFx.new()
	s.texture = tex
	s.hframes = cols
	s.vframes = rows
	s.frames = n
	s.fps = fps_
	var m := parent.get_tree().current_scene
	var tx = m.get("texel") if m else null
	s.pixel_size = (tx if tx != null else 15.0 / 542.0) * px_scale
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED if billboard_ else BaseMaterial3D.BILLBOARD_DISABLED
	s.shaded = false
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(s)
	s.global_position = pos
	return s


func _process(delta: float) -> void:
	_t += delta
	var f := int(_t * fps)
	if f >= frames:
		queue_free()
		return
	frame = f
