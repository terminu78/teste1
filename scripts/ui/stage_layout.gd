class_name StageLayout
extends Node2D
## Mantém o cenário centralizado e o chão visível em qualquer proporção de tela.

const BASE_SIZE := Vector2(1080, 1920)
## Faixa vertical que precisa continuar visível quando um painel cobre a parte de baixo.
const FOCUS_TOP := 210.0
const FOCUS_BOTTOM := 1790.0
const SHAKE_TIME := 0.35
const SHAKE_PIXELS := 14.0

## Altura coberta por um painel na parte de baixo; 0 mostra a cena normal.
var bottom_inset := 0.0:
	set(value):
		bottom_inset = value
		_layout()


var _shake := 0.0


## Tremor curto da câmera.
func shake() -> void:
	_shake = SHAKE_TIME
	set_process(true)


func _process(delta: float) -> void:
	_shake -= delta
	_layout()
	if _shake <= 0.0:
		set_process(false)
		return
	position += Vector2(sin(_shake * 90.0), cos(_shake * 70.0)) * SHAKE_PIXELS * _shake / SHAKE_TIME


func _ready() -> void:
	get_viewport().size_changed.connect(_layout)
	_layout()
	set_process(false)


func _layout() -> void:
	if not is_inside_tree():
		return
	var view := get_viewport_rect().size
	if bottom_inset <= 0.0:
		scale = Vector2.ONE
		position = Vector2((view.x - BASE_SIZE.x) * 0.5, view.y - BASE_SIZE.y)
		return
	var factor := clampf((view.y - bottom_inset - FOCUS_TOP) / (FOCUS_BOTTOM - FOCUS_TOP), 0.3, 1.0)
	scale = Vector2.ONE * factor
	position = Vector2((view.x - BASE_SIZE.x * factor) * 0.5, FOCUS_TOP - FOCUS_TOP * factor)
