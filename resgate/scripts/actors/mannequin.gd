class_name Mannequin
extends Enemy
## Manequim: só anda quando ela está de costas. Encarado, congela na pose e não machuca.

const STEP := 0.2
const STRIDE := 46.0
const SIGHT := 620.0

var _t := 0.0
var _pose := 0
var _from := 0.0
var _push := 0.0


func _ready() -> void:
	hp = 3
	cause = "manequim"
	body = Rect2(-24, -118, 48, 118)
	sprite = Sprites.make("manequim", "pose", Vector2(120, 306), 0.5)
	sprite.pause()
	add_child(sprite)
	face(-1)


func watched() -> bool:
	var d := global_position - level.player.global_position
	return d.x == 0.0 or signf(d.x) == level.player.facing


func harmless() -> bool:
	return super() or watched()


func think(delta: float) -> void:
	if absf(_push) > 1.0:
		_step(_push * delta)
		_push = move_toward(_push, 0.0, 1800.0 * delta)
		return
	var d := level.player.global_position - global_position
	if watched() or absf(d.x) > SIGHT or absf(d.y) > 150.0:
		_t = maxf(_t, 0.25) # um instante parado antes de voltar a andar
		sprite.position.y = 0.0
		return
	_t -= delta
	sprite.position.y = -absf(sin(_t / STEP * PI)) * 9.0
	if _t <= 0.0: # passos secos, uma pose por passo
		_t = STEP
		face(d.x)
		_pose = (_pose + randi_range(1, 3)) % 4
		sprite.frame = _pose
		if absf(d.x) > 26.0: # encosta, sem passar por cima
			_step(dir * minf(STRIDE, absf(d.x) - 22.0))
		if absf(d.x) < 420.0:
			Sfx.play("click", 0.7)


func _step(dx: float) -> bool:
	if not level.walkable(global_position + Vector2(dx + signf(dx) * 26.0, 0)):
		return false
	position.x += dx
	return true


func landed() -> void:
	_push = 0.0
	_t = 0.6
	sprite.frame = 4 # tchauzinho


func knock(from: Vector2) -> void:
	_push = from.x * 380.0
	sprite.frame = 2
