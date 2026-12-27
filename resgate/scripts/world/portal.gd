class_name Portal
extends Node2D
## Porta para casa. Abre depois do resgate.

signal entered

var level: Level
var text := "PARA CASA"
var _swirl := Sprite2D.new()
var _used := false
var _tip := Hint.tip(-290.0)


func _ready() -> void:
	z_index = 2
	_swirl.texture = Sprites.item("portal")
	_swirl.position.y = -125
	add_child(_swirl)
	_tip.text = text
	add_child(_tip)
	scale = Vector2(0.05, 0.05)
	create_tween().tween_property(self, "scale", Vector2.ONE, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.play("win", 0.8)


func _physics_process(delta: float) -> void:
	_swirl.rotation += delta * 2.4
	_swirl.scale = Vector2(0.55, 0.72) * (1.0 + 0.03 * sin(_swirl.rotation * 3.0))
	var p := level.player
	if not _used and scale.x > 0.95 and not p.locked and not p.dead and p.center().distance_to(_swirl.global_position) < 75.0:
		_used = true
		p.locked = true
		Sfx.play("dash", 0.6)
		entered.emit()
