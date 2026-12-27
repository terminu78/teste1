class_name Boss
extends Enemy
## DJ Guaxinim. Investida (fica tonto na parede), salto com ondas de choque e
## arremesso de caixas de som e globos que quicam. Na metade da vida, acelera e encadeia golpes.

signal defeated
signal hp_changed(ratio: float)

enum { WAIT, IDLE, WINDUP, CHARGE, STUN, JUMP, SLAM, THROW }

const MAX_HP := 26

var encore := false ## na fase 2: mais vida, sempre acelerado e chuva de bolas
var left := 0.0
var right := 0.0
var _state := WAIT
var _t := 0.0
var _move := -1
var _next := ""
var _floor := 0.0
var _start := Vector2.ZERO
var _target := 0.0
var _shots := 0


func _ready() -> void:
	hp = full()
	cause = "chefe"
	body = Rect2(-70, -196, 140, 196)
	_floor = position.y
	sprite = Sprites.make("chefe", "idle", Vector2(270, 486))
	add_child(sprite)
	face(-1)
	if encore: # paletó dourado de gala
		sprite.self_modulate = Color(1.15, 0.95, 0.62)


func begin() -> void:
	_go(IDLE, 0.6)


func full() -> int:
	return MAX_HP + 6 if encore else MAX_HP


func angry() -> bool:
	return hp <= full() * (0.75 if encore else 0.5)


func _go(state: int, time: float) -> void:
	_state = state
	_t = time


func think(delta: float) -> void:
	_t -= delta
	var dx := level.player.global_position.x - position.x
	match _state:
		IDLE:
			face(dx)
			if _t <= 0.0:
				_pick(absf(dx))
		WINDUP:
			sprite.position.x = sin(_t * 60.0) * 3.0
			if _t <= 0.0:
				sprite.position.x = 0.0
				if _next == "charge":
					sprite.play("run")
					_go(CHARGE, 3.0)
				else:
					sprite.play("jump")
					_start = position
					_target = clampf(level.player.global_position.x, left + 90, right - 90)
					Sfx.play("jump", 0.5)
					_go(JUMP, 0.75)
		CHARGE:
			position.x += dir * (690.0 if angry() else 560.0) * delta
			if position.x < left + 75 or position.x > right - 75:
				position.x = clampf(position.x, left + 75, right - 75)
				sprite.play("stun")
				level.shake(14.0)
				Sfx.play("slam")
				_go(STUN, 1.1 if angry() else 1.6)
		STUN:
			if _t <= 0.0:
				_rest(0.35)
		JUMP:
			var k := clampf(1.0 - _t / 0.75, 0.0, 1.0)
			position = Vector2(lerpf(_start.x, _target, k), _floor - sin(k * PI) * 290.0)
			if _t <= 0.0:
				position.y = _floor
				sprite.play("slam")
				level.shake(16.0)
				Sfx.play("slam")
				for s: float in [-1.0, 1.0]:
					level.shoot(position + Vector2(s * 70, -34), Vector2(s * (520.0 if angry() else 430.0), 0), "onda")
				_go(SLAM, 0.55)
		SLAM:
			if _t <= 0.0:
				if angry() and _shots == 0:
					_shots = 1
					_windup("jump", 0.3) # emenda um segundo salto
				else:
					_rest(0.75)
		THROW:
			if _shots > 0 and sprite.frame >= 2:
				for i in _shots:
					var fly := 0.8 + i * 0.22
					var at := position + Vector2(dir * 90, -150)
					var v := Vector2(clampf(dx / fly, -900, 900), -0.5 * Projectile.GRAVITY * fly + 60)
					if i == _shots - 1: # o último é um globo de discoteca que quica
						level.spawn("globo", at, v * Vector2(0.7, 1.0))
					else:
						level.shoot(at, v, "caixa")
				_shots = 0
				Sfx.play("throw", 0.7)
			if _t <= 0.0:
				_rest(0.6)


func _pick(dist: float) -> void:
	# nunca repete o mesmo golpe em sequência
	var options := [0, 1, 2]
	options.erase(_move)
	if dist < 200.0:
		options.erase(2)
	_move = options.pick_random()
	_shots = 0
	if encore and randf() < 0.4 and level.count_props("bola") < 3: # chuva de bolas junto com o golpe
		for i in 3:
			level.spawn("bola", Vector2(clampf(level.player.global_position.x + (i - 1) * 260.0, left + 80, right - 80), _floor - 620.0 - i * 90.0), Vector2.ZERO)
	match _move:
		0:
			_windup("charge", 0.65)
			Sfx.play("roar")
		1:
			_windup("jump", 0.45)
		2:
			sprite.play("throw")
			_shots = 3 if angry() else 2
			_go(THROW, 0.7)


func _windup(next: String, time: float) -> void:
	_next = next
	sprite.play("windup")
	_go(WINDUP, time * (0.75 if angry() else 1.0))


func _rest(time: float) -> void:
	sprite.play("idle")
	_go(IDLE, time * (0.55 if angry() else 1.0))


## Tapa ou beliscão: não tira vida, só a pose.
func wobble(way: float) -> void:
	Sfx.play("land", 1.6)
	create_tween().tween_property(sprite, "skew", 0.0, 0.8).from(way * 0.3).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func take_hit(from: Vector2, power := 1) -> void:
	if _state == WAIT:
		return
	super.take_hit(from, power)
	hp_changed.emit(maxf(0.0, hp / float(full())))


func die() -> void:
	alive = false
	level.targets.erase(self)
	position.y = _floor
	modulate = Color.WHITE
	sprite.position.x = 0.0
	sprite.play("stun")
	Sfx.play("roar", 0.8)
	level.shake(20.0)
	level.slow_motion(0.7)
	for i in 6:
		level.effect("poof", hit_rect().get_center() + Vector2(randf_range(-80, 80), randf_range(-80, 80)))
	fallen()


func fallen() -> void:
	defeated.emit()
