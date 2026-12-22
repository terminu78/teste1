class_name Pigeon
extends Enemy
## Plana, mira e mergulha em arco; depois volta para o alto.

enum { HOVER, AIM, DIVE, BACK }

var _state := HOVER
var _t := 1.0
var _clock := 0.0
var _home := Vector2.ZERO
var _from := Vector2.ZERO
var _to := Vector2.ZERO


func _ready() -> void:
	hp = 1
	cause = "pombo"
	body = Rect2(-34, -28, 68, 52)
	_home = position
	_clock = position.x
	sprite = Sprites.make("pombo", "fly", Vector2(110, 110))
	add_child(sprite)
	face(-1)


## Jogado longe, volta voando para o seu lugar.
func landed() -> void:
	_state = BACK
	sprite.play("fly")


func think(delta: float) -> void:
	_t -= delta
	_clock += delta
	var to := level.player.center() - global_position
	match _state:
		HOVER:
			if hunter and absf(level.player.global_position.x - _home.x) > 300.0:
				_home.x = move_toward(_home.x, level.player.global_position.x, 170.0 * delta)
			position = _home + Vector2(sin(_clock * 0.9) * 70.0, sin(_clock * 2.6) * 14.0)
			face(to.x)
			if _t <= 0.0 and absf(to.x) < 390.0 and to.y > -20.0 and to.y < 460.0:
				_state = AIM
				_t = 0.45
		AIM:
			sprite.position.x = sin(_t * 70.0) * 3.0
			face(to.x)
			if _t <= 0.0:
				sprite.position.x = 0.0
				sprite.play("dive")
				_from = position
				# mira na altura da cabeça: o espacate passa por baixo
				_to = _from + Vector2(to.x * 2.0, to.y - 26.0)
				_state = DIVE
				_t = 1.0
				Sfx.play("throw", 1.5)
		DIVE:
			var k := 1.0 - maxf(_t, 0.0)
			position = Vector2(lerpf(_from.x, _to.x, k), _from.y + sin(k * PI) * (_to.y - _from.y))
			if _t <= 0.0:
				_state = BACK
				sprite.play("fly")
		BACK:
			face(_home.x - position.x)
			position = position.move_toward(_home, 190.0 * delta)
			if position.distance_to(_home) < 4.0:
				_state = HOVER
				_clock = 0.0
				_t = 0.6
