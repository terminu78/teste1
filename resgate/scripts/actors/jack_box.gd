class_name JackBox
extends Enemy
## Caixa-surpresa: treme e solta um soco de mola. O soco passa por cima do espacate.

const REACH := 175.0

var _t := 0.6


func _ready() -> void:
	hp = 3
	cause = "surpresa"
	body = Rect2(-36, -72, 72, 72)
	sprite = Sprites.make("caixa", "idle", Vector2(90, 190), 0.74)
	add_child(sprite)
	face(-1)


func face(to: float) -> void:
	super.face(to)
	sprite.offset.x = -90.0 if dir > 0.0 else -230.0 # o quadro não é simétrico


func think(delta: float) -> void:
	_t -= delta
	var to := level.player.global_position - global_position
	match sprite.animation:
		&"idle":
			if _t <= 0.0 and absf(to.x) < REACH + 60.0 and absf(to.y) < 110.0:
				face(to.x)
				sprite.play("warn")
				_t = 0.55
				Sfx.play("crack", 1.5)
		&"warn":
			if _t <= 0.0:
				sprite.play("punch")
				_t = 0.6
				Sfx.play("throw", 0.8)
		&"punch":
			var far := REACH if sprite.frame in [1, 2, 3] else 90.0
			var fist := Rect2(global_position + Vector2(0.0 if dir > 0.0 else -far, -92), Vector2(far, 34))
			if _t > 0.15 and fist.intersects(level.player.hurtbox()):
				level.player.hurt(global_position, cause, Vector2(dir * 700.0, 0))
			if _t <= 0.0:
				_rest(1.3)


func _rest(time: float) -> void:
	sprite.play("idle")
	_t = time


func landed() -> void:
	_rest(0.8)
