class_name Rat
extends Enemy
## Patrulha o telhado e, ao ver a heroína, para um instante e dispara.

enum { WALK, ALERT, CHARGE }

var _state := WALK
var _t := 0.0
var _push := 0.0
var _turn := 0.0


func _ready() -> void:
	hp = 2
	cause = "rato"
	body = Rect2(-40, -52, 80, 52)
	sprite = Sprites.make("rato", "run", Vector2(110, 146))
	add_child(sprite)
	face(-1)


func think(delta: float) -> void:
	_t -= delta
	if absf(_push) > 1.0:
		_step(_push * delta)
		_push = move_toward(_push, 0.0, 1800.0 * delta)
		return
	var to := level.player.global_position - global_position
	match _state:
		WALK:
			_turn -= delta
			if hunter and absf(to.x) > 250.0:
				face(to.x)
			if not _step(dir * (190.0 if hunter else 85.0) * delta) and _turn <= 0.0:
				face(-dir)
				_turn = 0.4 # largado num canto apertado, não fica tremendo
			if _t <= 0.0 and absf(to.y) < 90.0 and absf(to.x) < 360.0:
				face(to.x)
				_state = ALERT
				_t = 0.4
				sprite.play("charge")
				sprite.pause()
				create_tween().tween_property(sprite, "position:y", 0.0, 0.2).from(-16.0)
		ALERT:
			if _t <= 0.0:
				_state = CHARGE
				_t = 0.85
				sprite.play("charge")
		CHARGE:
			if not _step(dir * 390.0 * delta) or _t <= 0.0:
				_state = WALK
				_t = 0.7
				sprite.play("run")


func _step(dx: float) -> bool:
	if not level.walkable(global_position + Vector2(dx + signf(dx) * 40.0, 0)):
		return false
	position.x += dx
	return true


func landed() -> void:
	_state = WALK
	_push = 0.0
	_t = 0.5
	sprite.play("run")


func knock(from: Vector2) -> void:
	_push = from.x * 420.0
