class_name Level
extends Node3D
## 레벨(필드/실내) 루트. 조명 설정만 담고, 해·달·카메라·플레이어는 main에 있다.

@export var level_id := "field"
@export var is_interior := false
## 실내는 그늘이라 환경광을 낮춘다.
@export var ambient_scale := 1.0
