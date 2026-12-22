class_name SpeechBox
extends PanelContainer
## Mostra uma fala por alguns segundos.

const VISIBLE_TIME := 3.2
const FADE_TIME := 0.25

@export var reactions: ReactionSystem

var _tween: Tween
@onready var _text: Label = $Text


func _ready() -> void:
	modulate.a = 0.0
	reactions.line_requested.connect(say)


func say(key: StringName) -> void:
	_text.text = key
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, ^"modulate:a", 1.0, FADE_TIME)
	_tween.tween_interval(VISIBLE_TIME)
	_tween.tween_property(self, ^"modulate:a", 0.0, FADE_TIME)
