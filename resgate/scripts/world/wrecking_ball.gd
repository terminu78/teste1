class_name WreckingBall
extends Node2D
## Bola de demolição: pêndulo simulado. Bolsada muda o balanço e ela acerta quem
## estiver no caminho, inclusive inimigos e caixotes. O espacate passa por baixo.

const AMPLITUDE := 0.95
const PULL := 900.0
const RADIUS := 38.0
const GAP := 64.0 ## folga até o chão

var level: Level
var angle := AMPLITUDE
var speed := 0.0
var _length := 430.0
var _arm := Node2D.new()
var _hits := {}


func _ready() -> void:
	z_index = 4
	angle = AMPLITUDE * (1.0 if int(position.x / Level.T) % 2 == 0 else -1.0)
	var y := position.y
	while y < level.bottom and not level.is_solid(Vector2(position.x, y + 1)):
		y += Level.T
	_length = floorf(y / Level.T) * Level.T - position.y - GAP - RADIUS
	add_child(_arm)
	var links := int((_length - RADIUS) / 22.0)
	for i in links:
		var s := Sprite2D.new()
		s.texture = Sprites.item("elo")
		s.scale = Vector2(0.55, 0.55)
		s.position.y = 12.0 + i * (_length - RADIUS - 10.0) / links
		_arm.add_child(s)
	var ball := Sprite2D.new()
	ball.texture = Sprites.item("demolicao")
	ball.scale = Vector2(0.72, 0.72)
	ball.position.y = _length
	_arm.add_child(ball)
	var beam := Sprite2D.new()
	beam.texture = Sprites.item("viga")
	beam.scale = Vector2(0.6, 0.6)
	beam.position.y = -10
	add_child(beam)
	_arm.rotation = -angle
	level.targets.append(self)


func _draw() -> void:
	for x: float in [-70.0, 70.0]:
		draw_line(Vector2(x, -20), Vector2(x * 0.4, -900), Color("08070a"), 5.0)


func ball_at() -> Vector2:
	return global_position + Vector2(sin(angle), cos(angle)) * _length


func hit_rect() -> Rect2:
	return Rect2(ball_at() - Vector2(RADIUS, RADIUS), Vector2(RADIUS, RADIUS) * 2.0)


func take_hit(from: Vector2, power := 1) -> void:
	speed = clampf(speed + from.x * 1.1 * power, -2.6, 2.6)
	_hits.clear()


func _physics_process(delta: float) -> void:
	if absf(global_position.x - level.player.global_position.x) > 1300.0:
		return
	var before := angle
	speed -= PULL / _length * sin(angle) * delta
	angle = clampf(angle + speed * delta, -1.35, 1.35)
	if absf(angle) >= 1.35:
		speed = 0.0
	# devolve aos poucos a energia do balanço normal
	var energy := 0.5 * speed * speed + PULL / _length * (1.0 - cos(angle))
	speed *= 1.0 + clampf(PULL / _length * (1.0 - cos(AMPLITUDE)) - energy, -0.5, 0.5) * delta
	_arm.rotation = -angle
	if signf(angle) != signf(before):
		_hits.clear() # um acerto por passagem
		if absf(global_position.x - level.player.global_position.x) < 600.0:
			Sfx.play("swing", 0.5)
	var at := ball_at()
	var v := Vector2(cos(angle), -sin(angle)) * speed * _length
	if v.length() < 60.0:
		return
	if not level.player.is_dashing() and _near(at, level.player.hurtbox()):
		level.player.hurt(at - v, "demolicao", v)
	for p in level.props:
		if not p.freeze and _near(at, p.hit_rect()):
			p.sleeping = false
			p.linear_velocity = v + Vector2(0, -120)
	for t in level.targets:
		var e := t as Enemy
		if e != null and e.alive and not _hits.has(e.get_instance_id()) and _near(at, e.hit_rect()):
			_hits[e.get_instance_id()] = true
			level.effect("hit", at)
			e.take_hit(Vector2(signf(v.x), 0), 2)
			break


func _near(at: Vector2, r: Rect2) -> bool:
	return at.distance_to(at.clamp(r.position, r.end)) < RADIUS * 0.9
