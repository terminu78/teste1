class_name Mother
extends Boss
## Dona Neide, a sogra, chefe da fase 4. O chinelo vai e volta, a bronca passa por cima do espacate
## e a bolsada giratória termina em tontura. Chinelo devolvido pela bolsa acerta a dona.

const HP := 30
const SCOLD := ["VOCÊ TÁ MAGRA!", "CADÊ O CASACO?", "NÃO LIGA PRA MIM!", "ISSO É HORA?", "OLHA ESSA POSTURA!"]
const SIZE := 0.44

var slippers := 0 ## chinelos no ar
var _s := "wait"
var _w := 0.0
var _shot := 0
var _last := ""
var _rain := 6.0
var _told := {}


func _ready() -> void:
	hp = HP
	cause = "sogra"
	body = Rect2(-48, -172, 96, 172)
	_floor = position.y
	sprite = Sprites.make("sogra", "idle", Vector2(240, 462), SIZE)
	add_child(sprite)
	face(-1)


func full() -> int:
	return HP


func angry() -> bool:
	return hp <= HP / 2


func harmless() -> bool:
	return super() or _s in ["wait", "dizzy"]


func begin() -> void:
	_state = IDLE
	_to("idle", 0.6)


func _to(state: String, time: float) -> void:
	_s = state
	_w = time


func _tell(text: String) -> void:
	level.floating_text(text, global_position - Vector2(0, 225))


## Dica dita uma vez só.
func _hint(key: String, text: String) -> void:
	if not _told.has(key):
		_told[key] = true
		_tell(text)


func think(delta: float) -> void:
	_w -= delta
	_rain -= delta
	var to := level.player.global_position.x - position.x
	match _s:
		"idle":
			face(to)
			if _w <= 0.0:
				_choose(absf(to))
		"aim":
			face(to)
			sprite.position.x = sin(_w * 60.0) * 2.0
			if _w <= 0.0:
				sprite.position.x = 0.0
				sprite.play("throw")
				_throw()
				_to("throw", 0.45)
		"throw":
			if _w <= 0.0:
				if _shot > 0:
					_aim(0.35)
				else:
					_calm(1.0)
		"inhale":
			if _w <= 0.0:
				sprite.play("shout")
				_tell(SCOLD.pick_random())
				Sfx.play("roar", 1.6)
				_shot = 5 if angry() else 3
				_to("shout", 0.0)
		"shout":
			if _w <= 0.0:
				if _shot > 0:
					_shot -= 1
					_w = 0.3
					level.shake(4.0)
					level.shoot(position + Vector2(dir * 76.0, -100), Vector2(dir * (520.0 if angry() else 430.0), 0), "bronca")
				else:
					_calm(0.8)
		"swing":
			sprite.position.x = sin(_w * 60.0) * 3.0
			if _w <= 0.0:
				sprite.position.x = 0.0
				sprite.play("spin")
				Sfx.play("dash", 0.6)
				_to("spin", 2.0)
		"spin":
			position.x += dir * (580.0 if angry() else 470.0) * delta
			if position.x < left + 60.0 or position.x > right - 60.0 or _w <= 0.0:
				position.x = clampf(position.x, left + 60.0, right - 60.0)
				sprite.play("stun")
				level.shake(12.0)
				Sfx.play("slam")
				_hint("tonta", "TONTA! AGORA!")
				_to("dizzy", 1.4 if angry() else 1.9)
		"dizzy":
			if _w <= 0.0:
				_calm(0.4)
		"crouch":
			if _w <= 0.0:
				sprite.play("jump")
				_start = position
				_target = clampf(level.player.global_position.x, left + 80.0, right - 80.0)
				Sfx.play("jump", 0.5)
				_to("jump", 0.75)
		"jump":
			var k := clampf(1.0 - _w / 0.75, 0.0, 1.0)
			position = Vector2(lerpf(_start.x, _target, k), _floor - sin(k * PI) * 300.0)
			if _w <= 0.0:
				position.y = _floor
				sprite.play("slam")
				level.shake(14.0)
				Sfx.play("slam")
				for s: float in [-1.0, 1.0]:
					level.shoot(position + Vector2(s * 60.0, -34), Vector2(s * 450.0, 0), "onda")
				_to("slam", 0.6)
		"slam":
			if _w <= 0.0:
				_calm(0.6)


func _calm(time: float) -> void:
	sprite.play("idle")
	_to("idle", time * (0.6 if angry() else 1.0))


func _choose(dist: float) -> void:
	if angry() and _rain <= 0.0:
		_rain = 9.0
		_lunch()
	var options := ["chinelo", "bronca", "bolsa", "salto"]
	options.erase(_last) # nunca repete o mesmo golpe em sequência
	if dist < 150.0:
		options.erase("bronca")
	if slippers > 0:
		options.erase("chinelo")
	_last = options.pick_random()
	match _last:
		"chinelo":
			_shot = 2 if angry() else 1
			_hint("chinelo", "OLHA O CHINELO!")
			_aim(0.6)
		"bronca":
			sprite.play("inhale")
			Sfx.play("dash", 0.4)
			_to("inhale", 0.7)
		"bolsa":
			sprite.play("windup")
			Sfx.play("roar", 1.3)
			_to("swing", 0.6)
		"salto":
			sprite.play("slam")
			_to("crouch", 0.4)


func _aim(time: float) -> void:
	sprite.play("windup")
	_to("aim", time * (0.8 if angry() else 1.0))


## Rente ao chão pede pulo; na altura da cabeça pede espacate.
func _throw() -> void:
	_shot -= 1
	slippers += 1
	var high := randf() < 0.5
	level.shoot(position + Vector2(dir * 60.0, -100.0 if high else -34.0), Vector2(dir * Projectile.SLIPPER, 0), "chinelo")
	Sfx.play("throw", 1.2)


## Marmitas caem perto dela, com sombra de aviso.
func _lunch() -> void:
	_tell("LEVA MARMITA!")
	for i in 4:
		var x := clampf(level.player.global_position.x + (i - 1.5) * 190.0 + randf_range(-40, 40), left + 60.0, right - 60.0)
		var mark := Shadow.new()
		mark.position = Vector2(x, _floor)
		level.add_child(mark)
		_drop_lunch(x, 0.55 + i * 0.18)


func _drop_lunch(x: float, wait: float) -> void:
	await get_tree().create_timer(wait, false, true).timeout
	if alive and is_inside_tree():
		level.shoot(Vector2(x, _floor - 700.0), Vector2(0, 160), "marmita")


## O chinelo voltou para a mão, ou se perdeu.
func caught() -> void:
	slippers = maxi(0, slippers - 1)


func backfire(from: Vector2) -> void:
	if _s == "wait" or not alive:
		return
	level.shake(8.0)
	_tell("MEU PRÓPRIO CHINELO!")
	take_hit(from, 3)
	if alive and _s in ["idle", "aim", "throw", "inhale", "shout"]:
		sprite.position.x = 0.0
		_shot = 0
		sprite.play("stun")
		_to("dizzy", 1.2)


func wobble(way: float) -> void:
	Sfx.play("land", 1.6)
	create_tween().tween_property(sprite, "skew", 0.0, 0.8).from(way * 0.2).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Não cai: senta no chão e chora.
func die() -> void:
	super()
	_s = "wait"
	sprite.play("cry")


class Shadow extends Node2D:
	var _t := 0.0

	func _ready() -> void:
		z_index = 2

	func _process(delta: float) -> void:
		_t += delta
		if _t > 1.7:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		draw_set_transform(Vector2(0, -3), 0.0, Vector2(1.0, 0.25))
		draw_circle(Vector2.ZERO, 20.0 + 16.0 * minf(_t, 1.0), Color(0.9, 0.1, 0.25, 0.35 + 0.2 * sin(_t * 18.0)))
