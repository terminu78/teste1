class_name Alarm
extends Enemy
## Despertador: o único inimigo do sonho. Pula atrás dela tocando.

const HOP := Vector2(230, -620)

var _t := 0.8
var _air := false
var _vy := 0.0


func _ready() -> void:
	hp = 2
	cause = "despertador"
	body = Rect2(-32, -76, 64, 76)
	sprite = Sprites.make("despertador", "idle", Vector2(100, 170), 0.5)
	add_child(sprite)


func think(delta: float) -> void:
	if _air:
		_vy += 1500.0 * delta
		var at := global_position + Vector2(dir * HOP.x * delta, _vy * delta)
		if level.is_solid(Vector2(at.x + dir * 34.0, global_position.y - 20.0)):
			at.x = global_position.x
		global_position = at
		if _vy > 0.0 and level.is_solid(at + Vector2(0, 2)):
			global_position.y = floorf((at.y + 2.0) / Level.T) * Level.T
			landed()
			Sfx.play("lamp", 2.0)
		elif at.y > level.bottom + 200.0:
			die()
		return
	_t -= delta
	var to := level.player.global_position - global_position
	if _t > 0.0 or absf(to.x) > 620.0 or absf(to.y) > 420.0:
		return
	dir = signf(to.x + 0.01)
	# só pula se houver chão onde vai cair
	if level.walkable(global_position + Vector2(dir * HOP.x * -2.0 * HOP.y / 1500.0, 0)):
		_air = true
		_vy = HOP.y
		sprite.play("hop")
	else:
		_t = 0.4


func landed() -> void:
	_air = false
	_vy = 0.0
	_t = 0.7
	sprite.play("idle")


func grab() -> void:
	landed()
	super.grab()


func slapped(way: float) -> void:
	landed()
	super.slapped(way)
