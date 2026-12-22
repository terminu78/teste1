class_name Projectile
extends Sprite2D
## Arremesso ou onda de choque. Fica num estoque do Level e é reaproveitado.

const GRAVITY := 1500.0

var level: Level
var active := false
var vel := Vector2.ZERO
var wave := false
var _life := 0.0


func _ready() -> void:
	visible = false
	z_index = 6
	set_physics_process(false)


func launch(at: Vector2, v: Vector2, kind: String) -> void:
	wave = kind == "onda"
	texture = load("res://art/fx/onda.png") if wave else Sprites.item(kind)
	region_enabled = wave
	region_rect = Rect2(0, 0, 124, 124)
	scale = Vector2(0.62, 0.62) if wave else Vector2(0.55, 0.55)
	flip_h = v.x < 0
	rotation = 0.0
	global_position = at
	vel = v
	_life = 4.0
	active = true
	visible = true
	reset_physics_interpolation()
	set_physics_process(true)
	if not wave:
		level.targets.append(self)


func hit_rect() -> Rect2:
	return Rect2(global_position - Vector2(20, 24), Vector2(40, 48))


func take_hit(_from: Vector2, _power := 1) -> void:
	_break()


func _physics_process(delta: float) -> void:
	_life -= delta
	if wave:
		region_rect.position.x = 124.0 if fmod(_life, 0.16) > 0.08 else 0.0
	else:
		vel.y += GRAVITY * delta
		rotation += vel.x * delta * 0.02
	global_position += vel * delta
	if hit_rect().grow(-7).intersects(level.player.hurtbox()) and not level.player.is_dashing():
		level.player.hurt(global_position, "onda" if wave else "lixeira")
		_break()
	elif _life <= 0.0 or level.is_solid(global_position) or global_position.y > level.bottom:
		_break()


func stop() -> void:
	active = false
	visible = false
	set_physics_process(false)
	level.targets.erase(self)


func _break() -> void:
	if not active:
		return
	stop()
	if not wave:
		level.effect("poof", global_position)
		Sfx.play("crack")
