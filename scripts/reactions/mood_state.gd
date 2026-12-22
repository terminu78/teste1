class_name MoodState
extends Node
## Humor e afeto atuais. As etapas 4 e 5 vão alimentar estes valores
## pelos sistemas de necessidades e afeto.

enum Mood { NEUTRAL, HAPPY, SLEEPY, ANNOYED }

signal changed

const ANNOYED_TIME := 12.0

## Humor de fundo; a irritação é passageira e volta para ele.
var base_mood := Mood.NEUTRAL:
	set(value):
		base_mood = value
		changed.emit()
var affection := 20.0:
	set(value):
		affection = clampf(value, 0.0, 100.0)
		changed.emit()
var _annoyed_left := 0.0


func current() -> Mood:
	return Mood.ANNOYED if _annoyed_left > 0.0 else base_mood


func annoy() -> void:
	_annoyed_left = ANNOYED_TIME
	changed.emit()


func calm_down() -> void:
	_annoyed_left = 0.0
	changed.emit()


func _physics_process(delta: float) -> void:
	if _annoyed_left > 0.0:
		_annoyed_left -= delta
		if _annoyed_left <= 0.0:
			calm_down()
