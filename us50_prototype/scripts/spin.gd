extends Node3D
## 천장 선풍기처럼 Y축으로 천천히 돈다.
@export var speed := 2.5
func _process(delta: float) -> void:
	rotate_y(speed * delta)
