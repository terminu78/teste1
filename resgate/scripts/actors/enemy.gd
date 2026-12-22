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
var _flash := 0.0


func hit_rect() -> Rect2:
	return Rect2(global_position + body.position, body.size)


func _physics_process(delta: float) -> void:
	if not alive or absf(global_position.x - level.player.global_position.x) > WAKE:
		return
	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			modulate = Color.WHITE
	think(delta)
	if alive and hit_rect().grow(-5).intersects(level.player.hurtbox()):
		level.player.hurt(global_position, cause)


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


func knock(_from: Vector2) -> void:
	pass


func die() -> void:
	alive = false
	level.targets.erase(self)
	level.effect("poof", hit_rect().get_center())
	level.shake(4.0)
	Sfx.play("kill")
	queue_free()
