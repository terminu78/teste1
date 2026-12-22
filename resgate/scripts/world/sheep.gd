class_name Sheep
extends Node2D
## Ovelha-trampolim do mundo dos sonhos. Cada quique conta um carneirinho.

const BOUNCE := 1290.0
const TOP := 62.0

var level: Level
var _sprite: AnimatedSprite2D
var _wait := 0.0


func _ready() -> void:
	z_index = 4
	_sprite = Sprites.make("ovelha", "idle", Vector2(110, 150), 0.56)
	_sprite.frame = int(position.x / Level.T) % 6
	add_child(_sprite)
	Jiggle.wrap(_sprite)


func _physics_process(delta: float) -> void:
	_wait -= delta
	var p := level.player
	var d := p.global_position - global_position
	if _wait > 0.0 or p.dead or p.velocity.y <= 0.0 or absf(d.x) > 62.0 or d.y < -TOP - 6.0 or d.y > -TOP + 34.0:
		return
	_wait = 0.2
	p.spring(BOUNCE)
	Sfx.play("jump", 0.75)
	level.sheep_count += 1
	level.floating_text("%d carneirinho%s" % [level.sheep_count, "" if level.sheep_count == 1 else "s"], global_position - Vector2(0, 90))
	create_tween().tween_property(_sprite, "scale", Vector2(0.56, 0.56), 0.6).from(Vector2(0.7, 0.36)).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
