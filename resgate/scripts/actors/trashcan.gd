class_name Trashcan
extends Enemy
## Parada no lugar, arremessa garrafas em arco na direção da heroína.

var _t := 1.0
var _thrown := true


func _ready() -> void:
	hp = 3
	cause = "lixeira"
	body = Rect2(-36, -78, 72, 78)
	sprite = Sprites.make("lixeira", "idle", Vector2(110, 226))
	sprite.animation_finished.connect(func() -> void: sprite.play("idle"))
	add_child(sprite)
	face(-1)


func think(delta: float) -> void:
	_t -= delta
	var to := level.player.center() - global_position
	if _t <= 0.0 and absf(to.x) < 620.0 and absf(to.y) < 420.0:
		face(to.x)
		sprite.play("throw")
		_thrown = false
		_t = 2.3
	if not _thrown and sprite.animation == &"throw" and sprite.frame >= 2:
		_thrown = true
		var start := Vector2(0, -90)
		var fly := 0.85
		# velocidade que alcança o alvo em "fly" segundos
		var v := (to - start) / fly
		v.y = clampf(v.y - 0.5 * Projectile.GRAVITY * fly, -900.0, 200.0)
		v.x = clampf(v.x, -640.0, 640.0)
		level.shoot(global_position + start, v, "garrafa")
		Sfx.play("throw")
