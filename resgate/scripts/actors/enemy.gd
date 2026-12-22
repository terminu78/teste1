class_name Enemy
extends Node2D
## Base dos inimigos: vida, piscar ao levar golpe, contato e sono fora da tela.
## A colisão é feita com retângulos simples, bem mais barata que corpos físicos.

const WAKE := 1000.0

var hp := 2
var body := Rect2(-30, -50, 60, 50) ## área relativa à origem
var cause := "inimigo"
var level: Level
var sprite: AnimatedSprite2D
var dir := -1.0
var alive := true
var hunter := false ## na arena: persegue a heroína de qualquer distância
var limp := false ## na mão da heroína ou voando pelos ares
var _held := false
var _dizzy := 0.0
var _fly := Vector2.ZERO
var _hurts := false ## arremessado de verdade: a queda machuca
var _bumped := {}
var _flash := 0.0



func _init() -> void:
	ready.connect(func() -> void: # depois do _ready de cada inimigo, que cria o desenho
		if sprite != null:
			Jiggle.wrap(sprite))

func hit_rect() -> Rect2:
	return Rect2(global_position + body.position, body.size)


func _physics_process(delta: float) -> void:
	if not alive or (not hunter and absf(global_position.x - level.player.global_position.x) > WAKE):
		return
	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			modulate = Color.WHITE
	if limp:
		if not _held:
			_tumble(delta)
		return
	if _dizzy > 0.0:
		_dizzy -= delta
		sprite.rotation = sin(_dizzy * 22.0) * 0.16 * minf(1.0, _dizzy * 2.0)
		if _dizzy <= 0.0:
			sprite.rotation = 0.0
		return # tonto não anda nem fere
	think(delta)
	if alive and not harmless() and hit_rect().grow(-5).intersects(level.player.hurtbox()):
		level.player.hurt(global_position, cause)


## Encostar nele não machuca agora?
func harmless() -> bool:
	return limp or _dizzy > 0.0


func think(_delta: float) -> void:
	pass


func face(to: float) -> void:
	if to != 0.0:
		dir = signf(to)
		sprite.flip_h = dir < 0


func take_hit(from: Vector2, power := 1) -> void:
	if not alive:
		return
	hp -= power
	_flash = 0.09
	modulate = Color(3, 3, 3)
	knock(from)
	if hp <= 0:
		die()


# --- Física de desenho animado: agarrar, arremessar e estapear ---

func grab() -> void:
	limp = true
	_held = true
	_dizzy = 0.0
	sprite.position.x = 0.0


func carried(at: Vector2, time: float) -> void:
	global_position = at - body.get_center()
	sprite.rotation = sin(time * 26.0) * 0.22 # esperneia


func fling(v: Vector2, hurts: bool) -> void:
	limp = true
	_held = false
	_fly = v
	_hurts = hurts and v.length() > 380.0
	_bumped.clear()


func slapped(way: float) -> void:
	face(-way)
	fling(Vector2(way * 300.0, -330.0), false)


func _spin(angle: float) -> void:
	var c := body.get_center()
	sprite.rotation = angle
	sprite.position = c - c.rotated(angle)


func _tumble(delta: float) -> void:
	_fly.y = minf(_fly.y + 1700.0 * delta, 1100.0)
	var c := global_position + body.get_center()
	var half := body.size * 0.5
	if level.is_solid(c + Vector2(signf(_fly.x) * half.x, 0)):
		_fly.x *= -0.6
		_thud()
	if _fly.y < 0.0 and level.is_solid(c - Vector2(0, half.y)):
		_fly.y = 0.0
	global_position += _fly * delta
	_spin(sprite.rotation + _fly.x * delta * 0.022)
	if not alive:
		return
	if level.spikes_in(hit_rect()):
		take_hit(Vector2.ZERO, 9)
		return
	if global_position.y > level.bottom + 200.0:
		die()
		return
	if _fly.y > 0.0 and level.is_solid(global_position + Vector2(0, 2)):
		for i in 24: # encosta o pé no chão
			if not level.is_solid(global_position):
				break
			global_position.y -= 3.0
		if _fly.y > 420.0:
			_fly = Vector2(_fly.x * 0.6, _fly.y * -0.4)
			_thud()
		else:
			_get_up()
		return
	if _hurts:
		for t in level.targets:
			var e := t as Enemy
			if e != null and e != self and e.alive and not _bumped.has(e.get_instance_id()) and e.hit_rect().intersects(hit_rect()):
				_bumped[e.get_instance_id()] = true
				level.effect("hit", c)
				Sfx.play("hit")
				e.take_hit(Vector2(signf(_fly.x), 0), 2)
				_fly.x *= -0.5
				_thud()
				return


func _thud() -> void:
	Sfx.play("land", 1.3)
	if _hurts:
		_hurts = false
		level.effect("hit", hit_rect().get_center())
		take_hit(Vector2.ZERO, 1)


func _get_up() -> void:
	limp = false
	_dizzy = 0.9
	_spin(0.0)
	landed()


## Para quem precisa retomar o próprio caminho.
func landed() -> void:
	pass


func knock(_from: Vector2) -> void:
	pass


func die() -> void:
	alive = false
	level.targets.erase(self)
	if level.arena != null:
		level.arena.fell(self)
	level.effect("poof", hit_rect().get_center())
	level.shake(4.0)
	Sfx.play("kill")
	queue_free()
