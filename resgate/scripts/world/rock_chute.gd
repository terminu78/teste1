class_name RockChute
extends Node2D
## Cesto suspenso: treme e despeja uma pedra que rola telhado abaixo.
## No shopping é a baia: solta um carrinho desgovernado.

const EVERY := 2.7
const WARN := 0.55

var level: Level
var _t := 1.0
var mall := false
var _sprite := Sprite2D.new()


func _ready() -> void:
	z_index = 5
	mall = level.theme == "shopping"
	if mall:
		z_index = 2
		_sprite.texture = Sprites.item("baia")
		_sprite.scale = Vector2(0.72, 0.72)
		_sprite.position.y = -68
		add_child(_sprite)
		return
	_sprite.texture = Sprites.item("cacamba")
	_sprite.scale = Vector2(0.75, 0.75)
	add_child(_sprite)


func _draw() -> void:
	if mall:
		return
	draw_line(Vector2(0, -110), Vector2(0, -900), Color("08070a"), 6.0)
	for x: float in [-52.0, 52.0]:
		draw_line(Vector2(x, -22), Vector2(0, -110), Color("08070a"), 6.0)


func _physics_process(delta: float) -> void:
	var dx := level.player.global_position.x - global_position.x
	if dx < -1100.0 or dx > 60.0: # só enquanto ela sobe
		_t = 1.0
		_sprite.rotation = 0.0
		return
	_t -= delta
	_sprite.rotation = sin(_t * 55.0) * 0.06 if _t < WARN else lerpf(_sprite.rotation, 0.0, 0.12)
	if _t <= 0.0 and mall:
		_t = EVERY
		Sfx.play("crack", 0.6)
		level.spawn("carro", global_position + Vector2(-50, -36), Vector2(-330, 0))
	elif _t <= 0.0:
		_t = EVERY
		_sprite.rotation = -0.7
		Sfx.play("throw", 0.5)
		level.spawn("pedra", global_position + Vector2(-20, 60), Vector2(-280, 60))
