class_name ContactShadow
## 발밑 접지 그림자 (contact_shadow.gdshader) 만들기
static func make(w_px: float, h_px: float, inner := 0.6, outer := 0.8) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(w_px, h_px) * 0.0277
	q.orientation = PlaneMesh.FACE_Y
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/contact_shadow.gdshader")
	m.set_shader_parameter("px", Vector2(w_px, h_px))
	m.set_shader_parameter("inner", inner)
	m.set_shader_parameter("outer", outer)
	q.material = m
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = 0.016
	return mi
