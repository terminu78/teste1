class_name Prop
extends RigidBody2D
## Objeto com física real: rola, quica, empilha e pode ser empurrado ou rebatido.
## Os números de cada tipo ficam em KINDS.

const GRAVITY := 1600.0 ## igual a physics/2d/default_gravity
const CRATE_LAYER := 8 ## a heroína pisa e empurra
const LOOSE_LAYER := 16 ## atravessa a heroína e fere por contato
const PUSH := 165.0
const MAX_ROLL := 440.0 ## teto da pedra: sempre dá tempo de reagir

const ROLLING := ["pedra", "carro"]

## r: raio (0 = caixa) | hurt: velocidade mínima que fere a heroína (0 = nunca)
## power: dano nos inimigos | life: segundos até sumir (0 = fica)
const KINDS := {
	"caixote": {"r": 0.0, "size": Vector2(72, 72), "mass": 3.0, "bounce": 0.05, "friction": 0.75, "scale": 0.5, "hurt": 0.0, "power": 1, "life": 0.0},
	"piano": {"r": 0.0, "size": Vector2(148, 118), "mass": 20.0, "bounce": 0.0, "friction": 0.9, "scale": 0.5, "hurt": 150.0, "power": 6, "life": 0.0},
	"pedra": {"r": 34.0, "mass": 8.0, "bounce": 0.12, "friction": 0.9, "scale": 0.52, "hurt": 70.0, "power": 3, "life": 9.0},
	"carro": {"r": 34.0, "mass": 7.0, "bounce": 0.1, "friction": 0.9, "scale": 0.62, "hurt": 70.0, "power": 3, "life": 9.0},
	"bola": {"r": 20.0, "mass": 0.6, "bounce": 0.86, "friction": 0.3, "scale": 0.5, "hurt": 90.0, "power": 2, "life": 4.5},
	"globo": {"r": 27.0, "mass": 1.0, "bounce": 0.8, "friction": 0.3, "scale": 0.52, "hurt": 90.0, "power": 2, "life": 3.6},
	"lasca": {"r": 8.0, "mass": 0.3, "bounce": 0.4, "friction": 0.7, "scale": 0.5, "hurt": 0.0, "power": 0, "life": 1.3},
}

var level: Level
var kind := "caixote"
var friendly := false ## rebatida pela bolsa: agora fere os inimigos
var held := false ## na mão da heroína
var _d: Dictionary
var _age := 0.0
var _slow := 0.0
var _fall := 0.0
var _lean := 0.0
var _hits := {}
var _home := Vector2.ZERO
var _sprite := Sprite2D.new()
var _tip: Label ## ensina o que fazer com o caixote


func _ready() -> void:
	_d = KINDS[kind]
	_home = position
	mass = _d.mass
	z_index = 4
	var m := PhysicsMaterial.new()
	m.bounce = _d.bounce
	m.friction = _d.friction
	physics_material_override = m
	var shape := CollisionShape2D.new()
	if _d.r > 0.0:
		var c := CircleShape2D.new()
		c.radius = _d.r
		shape.shape = c
	else:
		var b := RectangleShape2D.new()
		b.size = _d.size
		shape.shape = b
	add_child(shape)
	collision_layer = CRATE_LAYER if kind == "caixote" else LOOSE_LAYER
	match kind:
		"caixote", "pedra", "carro": collision_mask = 1 | 2 | CRATE_LAYER | LOOSE_LAYER
		"lasca": collision_mask = 1
		_: collision_mask = 1 | 2 | CRATE_LAYER
	if kind == "caixote":
		angular_damp = 4.0
	_sprite.texture = Sprites.item(kind)
	_sprite.scale = Vector2(_d.scale, _d.scale)
	add_child(_sprite)
	if kind == "caixote":
		_tip = Hint.tip(0.0)
		_tip.top_level = true
		_tip.visible = false
		add_child(_tip)


func hit_rect() -> Rect2:
	var half: Vector2 = Vector2(_d.r, _d.r) if _d.r > 0.0 else _d.size * 0.5
	return Rect2(global_position - half, half * 2.0)


func touches(r: Rect2) -> bool:
	if _d.r > 0.0:
		return global_position.distance_to(global_position.clamp(r.position, r.end)) < _d.r * 0.85
	return hit_rect().grow(-6).intersects(r)


## Empurrão da heroína: a caixa acompanha o passo.
func push(dir: float) -> void:
	sleeping = false
	if absf(linear_velocity.x) < PUSH or signf(linear_velocity.x) != dir:
		linear_velocity.x = dir * PUSH


func take_hit(from: Vector2, power := 1) -> void:
	sleeping = false
	match kind:
		"caixote":
			linear_velocity = from * 430.0 * minf(power, 1.6) + Vector2(0, -170)
			_hits.clear()
		"piano":
			drop()
		"pedra", "carro":
			if power > 1: # o golpe dourado quebra a pedra
				shatter()
				return
			friendly = true
			_hits.clear()
			linear_velocity = from * 430.0 + Vector2(0, -140)
		_:
			friendly = true
			_hits.clear()
			_age = 0.0
			gravity_scale = 0.35 # devolvida em linha quase reta
			linear_velocity = from * 900.0 + Vector2(0, -90)
			_sprite.modulate = Color(1.0, 1.0, 0.65)


## Na mão, não empurra a heroína nem a fere, e passa a ferir inimigos.
func grab(on: bool) -> void:
	held = on
	sleeping = false
	_hits.clear()
	if on:
		friendly = true
		gravity_scale = 1.0
	if kind == "caixote":
		collision_layer = 0 if on else CRATE_LAYER


func fling(v: Vector2) -> void:
	sleeping = false
	_hits.clear()
	linear_velocity = v


func drop() -> void:
	if freeze:
		freeze = false
		sleeping = false
		linear_velocity = Vector2(0, 60)


## O motor ignora a troca direta de posição de um corpo ativo: é preciso avisá-lo.
func move_to(at: Vector2) -> void:
	var t := Transform2D(0.0, at)
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, t)
	global_transform = t
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0
	sleeping = false
	reset_physics_interpolation()


func shatter() -> void:
	if is_queued_for_deletion():
		return
	level.effect("poof", global_position)
	Sfx.play("crack", 0.7)
	for i in (7 if kind == "piano" else 4):
		level.spawn("lasca", global_position + Vector2(randf_range(-20, 20), randf_range(-20, 10)), Vector2(randf_range(-260, 260), randf_range(-420, -160)))
	remove()


func remove() -> void:
	level.targets.erase(self)
	level.props.erase(self)
	queue_free()


## Até ela pegar o jeito: primeiro empurrar, depois subir.
func _teach() -> void:
	var d := level.player.global_position - global_position
	var moved := absf(global_position.x - _home.x) > 60.0
	_tip.visible = not held and level.home == null and absf(d.x) < 150.0 and absf(d.y) < 60.0 and not level.player.locked
	if _tip.visible:
		_tip.text = "SUBA: pule em cima" if moved else ("EMPURRE: ande contra ele  >" if d.x < 0.0 else "<  EMPURRE: ande contra ele")
		_tip.global_position = global_position + Vector2(-150, -158)


func _physics_process(delta: float) -> void:
	if _tip != null:
		_teach()
	if freeze:
		return
	if kind == "carro": # só as rodas giram: o carrinho acompanha a ladeira
		var tilt := atan(linear_velocity.y / linear_velocity.x) if absf(linear_velocity.x) > 40.0 else 0.0
		_lean = lerp_angle(_lean, clampf(tilt, -0.6, 0.6), 0.2)
		_sprite.global_rotation = _lean + sin(_age * 40.0) * 0.03
		_sprite.flip_h = linear_velocity.x < 0.0
	_age = 0.0 if held else _age + delta
	if held:
		_slow = 0.0
	if global_position.y > level.bottom + 160.0:
		if kind == "caixote": # caixote perdido volta ao lugar
			move_to(_home)
			level.effect("poof", _home)
		else:
			remove()
		return
	if sleeping:
		return
	var v := linear_velocity
	var speed := v.length()
	if kind in ROLLING:
		linear_velocity.x = clampf(v.x, -MAX_ROLL, MAX_ROLL)
		_slow = _slow + delta if speed < 35.0 else 0.0
	elif kind == "piano" and _fall > 200.0 and v.y < 60.0:
		level.shake(18.0)
		Sfx.play("slam")
		shatter()
		return
	elif _fall > 200.0 and v.y < -40.0 and absf(global_position.x - level.player.global_position.x) < 700.0:
		Sfx.play("land", 1.5)
	_fall = v.y
	if _d.life > 0.0:
		var left: float = _d.life - _age
		if left <= 0.0 or _slow > 0.7:
			if kind in ROLLING:
				shatter()
			else:
				if kind != "lasca":
					level.effect("poof", global_position)
				remove()
			return
		if kind not in ROLLING:
			_sprite.modulate.a = clampf(left * 3.0, 0.0, 1.0)
	if _d.power > 0 and speed > 170.0 and (friendly or kind in ["caixote", "pedra", "carro", "piano"]):
		_hit_enemies(signf(v.x))
	if is_queued_for_deletion() or _d.hurt <= 0.0 or friendly or speed < _d.hurt:
		return
	if not level.player.is_dashing() and touches(level.player.hurtbox()):
		level.player.hurt(global_position, kind, v)


func _hit_enemies(dir: float) -> void:
	for t in level.targets:
		var e := t as Enemy
		if e == null or not e.alive or _hits.has(e.get_instance_id()) or not touches(e.hit_rect()):
			continue
		_hits[e.get_instance_id()] = true
		level.effect("hit", global_position)
		Sfx.play("hit")
		e.take_hit(Vector2(dir, 0), _d.power)
		if kind in ["bola", "globo"]:
			linear_velocity = Vector2(-dir * 220.0, -380.0)
			gravity_scale = 1.0
			_age = _d.life - 0.6
		return # um por quadro: a lista muda quando o inimigo cai
