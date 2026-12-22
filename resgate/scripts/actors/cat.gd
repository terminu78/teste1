class_name Cat
extends Enemy
## Gato cestinha: dribla e arremessa bolas que quicam. Dá para devolver com a bolsa.

const FLY := 0.75
const MAX_BALLS := 4

var _t := 0.9
var _thrown := true


func _ready() -> void:
	hp = 3
	cause = "gato"
	body = Rect2(-32, -104, 64, 104)
	sprite = Sprites.make("gato", "idle", Vector2(110, 236), 0.52)
	sprite.animation_finished.connect(func() -> void: sprite.play("idle"))
	add_child(sprite)
	face(-1)


func think(delta: float) -> void:
	_t -= delta
	var to := level.player.center() - global_position
	if sprite.animation == &"idle":
		face(to.x)
	if _t <= 0.0 and absf(to.x) < 680.0 and absf(to.y) < 460.0:
		_t = 1.9
		if level.count_props("bola") < MAX_BALLS:
			sprite.play("throw")
			_thrown = false
	if not _thrown and sprite.animation == &"throw" and sprite.frame >= 2:
		_thrown = true
		var start := Vector2(dir * 34, -92)
		# cai um pouco antes da heroína e chega nela quicando
		var v := (to - start) * Vector2(0.72, 1.0) / FLY
		v.y = clampf(v.y - 0.5 * Prop.GRAVITY * FLY, -900.0, 150.0)
		v.x = clampf(v.x, -560.0, 560.0)
		level.spawn("bola", global_position + start, v)
		Sfx.play("throw", 1.2)
