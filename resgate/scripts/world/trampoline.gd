class_name Trampoline
extends Node2D
## Cama elástica: quem cai em cima sobe quase o dobro de um pulo.

const BOUNCE := 1380.0
const TOP := 44.0

var level: Level
var _sprite := Sprite2D.new()
var _wait := 0.0


func _ready() -> void:
	z_index = 2
	_sprite.texture = Sprites.item("trampolim")
	_sprite.centered = false
	_sprite.offset = Vector2(-106, -88)
	_sprite.scale = Vector2(0.6, 0.6)
	add_child(_sprite)


func _physics_process(delta: float) -> void:
	_wait -= delta
	var p := level.player
	var d := p.global_position - global_position
	if _wait > 0.0 or p.dead or p.velocity.y <= 0.0 or absf(d.x) > 66.0 or d.y < -TOP - 6.0 or d.y > -4.0:
		return
	_wait = 0.2
	p.spring(BOUNCE)
	Sfx.play("jump", 0.6)
	create_tween().tween_property(_sprite, "scale", Vector2(0.6, 0.6), 0.7).from(Vector2(0.68, 0.34)).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
