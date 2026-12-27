class_name Projectile
extends Sprite2D
## Arremesso ou onda de choque. Fica num estoque do Level e é reaproveitado.

const GRAVITY := 1500.0
const SLIPPER := 960.0 ## o chinelo sai assim, freia e volta
const SLIPPER_BACK := 740.0

var level: Level
var active := false
var vel := Vector2.ZERO
var wave := false
var kind := ""
var friendly := false ## fere inimigos, não a heroína
var _bounces := 0
var _home := 0.0 ## sentido de volta do chinelo
var _life := 0.0


func _ready() -> void:
	visible = false
	z_index = 6
	set_physics_process(false)


func launch(at: Vector2, v: Vector2, what: String) -> void:
	kind = what
	friendly = kind == "tampinha" and level.home == null
	_bounces = 2 if kind == "glitter" else 0
	modulate = Color.WHITE
	wave = kind == "onda"
	texture = load("res://art/fx/onda.png") if wave else Sprites.item(kind)
	region_enabled = wave
	region_rect = Rect2(0, 0, 124, 124)
	scale = Vector2(0.62, 0.62) if wave else Vector2(0.55, 0.55)
	flip_h = v.x < 0 and kind != "bronca"
	_home = -signf(v.x)
	rotation = 0.0
	global_position = at
	vel = v
	_life = 4.0
	active = true
	visible = true
	reset_physics_interpolation()
	set_physics_process(true)
	if not wave and not friendly:
		level.targets.append(self)


func hit_rect() -> Rect2:
	return Rect2(global_position - Vector2(20, 24), Vector2(40, 48))


func take_hit(from: Vector2, _power := 1) -> void:
	if kind not in ["glitter", "chinelo"]:
		_break()
		return
	# bolsada devolve o glitter e o chinelo para a dona
	level.targets.erase(self)
	friendly = true
	modulate = Color(1.0, 1.0, 0.55)
	_bounces = 0
	_life = 3.0
	var goal: Vector2 = level.boss.hit_rect().get_center() if level.boss != null and level.boss.alive else global_position + from * 500.0
	vel = (goal - global_position) / 0.35 if kind == "chinelo" else (goal - global_position) / 0.55 - Vector2(0, 0.5 * GRAVITY * 0.55)
	Sfx.play("hit", 1.4)


func _physics_process(delta: float) -> void:
	_life -= delta
	if wave:
		region_rect.position.x = 124.0 if fmod(_life, 0.16) > 0.08 else 0.0
	elif kind == "bronca":
		scale = Vector2.ONE * (0.5 + 0.06 * sin(_life * 30.0))
	elif kind == "chinelo" and level.home == null:
		rotation += delta * 22.0
		if not friendly:
			vel.x = clampf(vel.x + _home * SLIPPER_BACK * delta, -SLIPPER, SLIPPER)
			var mom := level.boss as Mother
			if mom != null and signf(vel.x) == _home and (global_position.x - mom.global_position.x) * _home > -40.0:
				stop() # voltou para a mão
				return
	else:
		vel.y += GRAVITY * delta
		rotation += vel.x * delta * 0.02
	global_position += vel * delta
	if friendly:
		_seek_enemy()
	elif not level.allies.is_empty() and _hit_ally():
		return
	elif kind == "glitter" and _bounces > 0 and vel.y > 0.0 and level.is_solid(global_position + Vector2(0, 26)):
		_bounces -= 1
		vel.y *= -0.72
		Sfx.play("lamp", 2.2)
	if not active:
		return
	if level.home != null: # em casa é só travessura
		if not friendly and level.home.struck(hit_rect().grow(-7), global_position - vel, wave or kind == "glitter"):
			_break()
			return
	elif not friendly and hit_rect().grow(-7).intersects(level.player.hurtbox()) and not level.player.is_dashing():
		level.player.hurt(global_position, "onda" if wave else (kind if kind in ["glitter", "chinelo", "bronca", "marmita"] else "lixeira"))
		_break()
		return
	if _life <= 0.0 or level.is_solid(global_position) or global_position.y > level.bottom:
		_break()


func _seek_enemy() -> void:
	if level.home != null:
		for g in level.home.guests:
			if g.hit_rect().intersects(hit_rect()):
				g.take_hit(Vector2(signf(vel.x), 0), 2)
				_break()
				return
	for t in level.targets:
		var e := t as Enemy
		if e == null or not e.alive or not e.hit_rect().intersects(hit_rect()):
			continue
		if kind in ["glitter", "chinelo"] and e.has_method("backfire"):
			e.call("backfire", Vector2(signf(vel.x), 0))
		else:
			e.take_hit(Vector2(signf(vel.x), 0), 2 if kind == "glitter" else 1)
		_break()
		return


func _hit_ally() -> bool:
	for a in level.allies:
		if a.hit_rect().intersects(hit_rect()):
			a.hurt(1, signf(vel.x))
			if not wave:
				_break()
			return true
	return false


func stop() -> void:
	if active and kind == "chinelo" and level.boss is Mother:
		(level.boss as Mother).caught()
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
