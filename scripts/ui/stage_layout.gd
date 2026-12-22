extends Node2D
## Mantém o cenário centralizado e o chão visível em qualquer proporção de tela.

const BASE_SIZE := Vector2(1080, 1920)


func _ready() -> void:
	get_viewport().size_changed.connect(_layout)
	_layout()


func _layout() -> void:
	var view := get_viewport_rect().size
	position = Vector2((view.x - BASE_SIZE.x) * 0.5, view.y - BASE_SIZE.y)
