class_name Vent
extends Node2D
## Bueiro que solta vapor em ritmo fixo e avisa tremendo antes.

const OFF := 1.5
const WARN := 0.5
const ON := 1.2

var level: Level
var _t := 0.0
var _steam: AnimatedSprite2D
var _grate := Sprite2D.new()


func _ready() -> void:
	_t = fmod(position.x * 0.011, OFF + WARN + ON) # defasa os vizinhos
	_steam = Sprites.make("fx", "vapor", Vector2(64, 392), 0.55)
	_steam.position.y = -20
	_steam.visible = false
	add_child(_steam)
	_grate.texture = Sprites.item("bueiro")
	_grate.scale = Vector2(0.5, 0.5)
	_grate.position.y = -14
	_grate.z_index = 2
	add_child(_grate)


func _physics_process(delta: float) -> void:
	_t = fmod(_t + delta, OFF + WARN + ON)
	var on := _t > OFF + WARN
	_steam.visible = on
	_grate.position.x = sin(_t * 80.0) * 2.0 if _t > OFF else 0.0
	if on and Rect2(global_position + Vector2(-22, -205), Vector2(44, 200)).intersects(level.player.hurtbox()):
		level.player.hurt(global_position, "vapor")
