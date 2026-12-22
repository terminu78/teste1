class_name Cannon
extends Node2D
## Canhão de circo: engole a heroína, treme e dispara em arco para a direita.

const SHOT := Vector2(800, -1500) ## cerca de 15 blocos de distância e 7 de altura
const FUSE := 0.7

var level: Level
var _t := -1.0
var _wait := 0.0
var _sprite := Sprite2D.new()


func _ready() -> void:
	z_index = 6
	_sprite.texture = Sprites.item("canhao")
	_sprite.centered = false
	_sprite.offset = Vector2(-92, -200)
	_sprite.scale = Vector2(0.8, 0.8)
	add_child(_sprite)


func _physics_process(delta: float) -> void:
	var p := level.player
	_wait -= delta
	if _t < 0.0:
		var d := p.global_position - global_position
		if _wait <= 0.0 and not p.dead and not p.locked and absf(d.x) < 34.0 and d.y > -90.0 and d.y < 10.0:
			if p.rag.active:
				p._stand_up()
			p.locked = true
			p.velocity = Vector2.ZERO
			p.global_position = global_position
			p.visible = false
			p.reset_physics_interpolation()
			_t = FUSE
			Sfx.play("throw", 0.6)
		return
	_t -= delta
	_sprite.position.x = sin(_t * 80.0) * 3.0
	_sprite.scale = Vector2(0.8 + 0.08 * (1.0 - _t / FUSE), 0.8 - 0.08 * (1.0 - _t / FUSE))
	if _t < 0.0:
		_t = -1.0
		_wait = 0.6
		_sprite.position.x = 0.0
		p.visible = true
		p.locked = false
		p.global_position = global_position + Vector2(70, -90)
		p.reset_physics_interpolation()
		p.launch(SHOT)
		level.effect("poof", global_position + Vector2(90, -130))
		level.shake(12.0)
		Sfx.play("slam", 1.3)
		create_tween().tween_property(_sprite, "scale", Vector2(0.8, 0.8), 0.6).from(Vector2(0.64, 0.96)).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
