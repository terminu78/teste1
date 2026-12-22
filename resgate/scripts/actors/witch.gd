class_name Witch
extends Boss
## Bruxa gata, chefe da fase de ondas. De frente, uma barreira de glitter segura tudo;
## quando a munição acaba ela vira de costas para recarregar, e aí apanha.
## Bola de glitter devolvida pela bolsa fura a barreira.

const AMMO := 5
const HP := 34
const FLY := 1.0
const SPOTS := [0.18, 0.5, 0.82] ## onde ela reaparece, em fração da arena
const NAP := 3.2 ## tempo dos gatinhos enfeitiçados

var _s := "wait"
var _w := 0.0
var _ammo := AMMO
var _burst := 0
var _barrier := 1.0
var _flare := 0.0
var _charm_cd := 6.0
var _called := false
var _told := false
var _aura := Aura.new()
var _bubble := Sprite2D.new()


func _ready() -> void:
	hp = HP
	cause = "bruxa"
	hunter = true # nunca dorme, mesmo com a heroína do outro lado
	body = Rect2(-66, -330, 132, 330)
	z_index = 3
	_floor = position.y
	sprite = Sprites.make("bruxa", "idle", Vector2(192, 627), 0.62)
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/actors/witch.gdshader")
	sprite.material = m
	add_child(sprite)
	_aura.witch = self
	_aura.position.y = -185
	add_child(_aura)
	_bubble.texture = Sprites.item("feitico")
	_bubble.visible = false
	add_child(_bubble)
	face(-1)


func full() -> int:
	return HP


func angry() -> bool:
	return hp <= HP / 2


func guarded() -> bool:
	return _s != "back"


func harmless() -> bool:
	return _s in ["back", "gone", "wait"]


func begin() -> void:
	_state = IDLE
	_to("idle", 0.6)


func _to(state: String, time: float) -> void:
	_s = state
	_w = time


func _pose(anim: String) -> void:
	_bubble.visible = anim == "charm"
	sprite.play(anim)
	(sprite.material as ShaderMaterial).set_shader_parameter("mood", 1.7 if angry() else 1.0)
	create_tween().tween_property(sprite, "scale", Vector2(0.62, 0.62), 0.35).from(Vector2(0.66, 0.58)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _lean(to: float, time: float) -> void:
	create_tween().tween_property(sprite, "skew", to * dir, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func think(delta: float) -> void:
	_w -= delta
	_charm_cd -= delta
	_flare = move_toward(_flare, 0.0, delta * 4.0)
	_barrier = move_toward(_barrier, 1.0 if guarded() and _s != "gone" else 0.0, delta * 4.0)
	var dx := level.player.global_position.x - global_position.x
	match _s:
		"idle":
			face(dx)
			if _w <= 0.0:
				_choose()
		"windup":
			face(dx)
			if _w <= 0.0:
				_pose("throw")
				_lean(0.16, 0.12)
				_throw()
				_to("throw", 0.42)
		"throw":
			if _w <= 0.0:
				_burst -= 1
				if _burst > 0 and _ammo > 0:
					_wind(0.3)
				else:
					_calm(0.7)
		"charm":
			_bubble.position = Vector2(dir * 150.0, -330.0 + sin(_w * 9.0) * 6.0)
			_bubble.flip_h = dir < 0.0
			if _w <= 0.0:
				_bubble.visible = false
				for a in level.allies:
					a.charm(NAP)
				level.floating_text("MIAU.", global_position - Vector2(0, 390))
				Sfx.play("lamp", 0.6)
				_calm(0.6)
		"back":
			sprite.position.x = sin(_w * 34.0) * 1.5
			if _w <= 0.0:
				sprite.position.x = 0.0
				_reloaded()
		"gone":
			if _w <= 0.0:
				_appear()


func _calm(time: float) -> void:
	_pose("idle")
	_lean(0.0, 0.2)
	_to("idle", time * (0.6 if angry() else 1.0))


func _choose() -> void:
	if angry() and not _called:
		_called = true
		level.arena.minions(4)
		Sfx.play("roar", 1.5)
		level.floating_text("PEGUEM ELA!", global_position - Vector2(0, 390))
	if _ammo <= 0:
		_turn_back()
	elif _charm_cd <= 0.0 and level.allies.size() >= 2:
		_charm_cd = 13.0
		_pose("charm")
		_to("charm", 0.9)
	else:
		_burst = 3 if angry() else 2
		_wind(0.55)


func _wind(time: float) -> void:
	_pose("windup")
	_lean(-0.12, time)
	_to("windup", time)


func _throw() -> void:
	_ammo -= 1
	var at := global_position + Vector2(dir * 70.0, -270.0)
	var aim := level.player.center() - at
	for i in 2 if angry() and _ammo % 2 == 0 else 1:
		var v := Vector2(clampf(aim.x / FLY + i * dir * 190.0, -820.0, 820.0), clampf(aim.y / FLY - 0.5 * Projectile.GRAVITY * FLY, -1150.0, -200.0))
		level.shoot(at, v, "glitter")
	Sfx.play("throw", 1.3)


func _turn_back() -> void:
	face(-signf(level.player.global_position.x - global_position.x))
	_pose("back")
	_lean(0.0, 0.1)
	_to("back", 2.9 if angry() else 3.6)
	Sfx.play("crack", 0.6)
	if not _told:
		_told = true
		level.floating_text("DE COSTAS! AGORA!", global_position - Vector2(0, 390))


func _reloaded() -> void:
	_ammo = AMMO + (2 if angry() else 0)
	Sfx.play("win", 0.6)
	level.shake(10.0)
	for side: float in [-1.0, 1.0]: # espanta quem ficou batendo
		level.shoot(global_position + Vector2(side * 60.0, -34.0), Vector2(side * 460.0, 0), "onda")
	if angry():
		level.arena.minions(2)
	level.effect("poof", global_position - Vector2(0, 180))
	create_tween().tween_property(self, "modulate:a", 0.0, 0.3)
	_to("gone", 0.6)


## Some em glitter e volta longe da heroína.
func _appear() -> void:
	var best := global_position.x
	var far := -1.0
	for k: float in SPOTS:
		var x := lerpf(left, right, k)
		var d := absf(x - level.player.global_position.x)
		if d > far and absf(x - global_position.x) > 100.0:
			far = d
			best = x
	global_position.x = best
	reset_physics_interpolation()
	create_tween().tween_property(self, "modulate:a", 1.0, 0.3)
	level.effect("poof", global_position - Vector2(0, 180))
	Sfx.play("dash", 0.6)
	_calm(0.7)


func take_hit(from: Vector2, power := 1) -> void:
	if _s == "wait" or _s == "gone" or not alive:
		return
	if guarded():
		_flare = 1.0
		Sfx.play("lamp", 2.4)
		return
	super(from, power)


## O próprio glitter de volta: dói mesmo com a barreira.
func backfire(from: Vector2) -> void:
	if _s in ["wait", "gone"] or not alive:
		return
	level.shake(8.0)
	level.floating_text("GLITTER NO OLHO!", global_position - Vector2(0, 390))
	_ammo = maxi(0, _ammo - 1)
	super.take_hit(from, 3)


func wobble(way: float) -> void:
	Sfx.play("land", 1.6)
	create_tween().tween_property(sprite, "skew", 0.0, 0.8).from(way * 0.12).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func die() -> void:
	alive = false
	level.targets.erase(self)
	modulate = Color.WHITE
	_bubble.visible = false
	_aura.visible = false
	sprite.position.x = 0.0
	_pose("stun")
	Sfx.play("roar", 1.3)
	level.shake(20.0)
	for i in 8:
		level.effect("poof", hit_rect().get_center() + Vector2(randf_range(-80, 80), randf_range(-150, 150)))
	# cai sentada no próprio glitter e foge encolhida
	var tw := create_tween()
	tw.tween_property(sprite, "skew", 0.25, 0.5)
	tw.tween_property(self, "scale", Vector2(0.15, 0.15), 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(hide)
	fallen()


## Barreira e, na recarga, o glitter voltando para ela.
class Aura extends Node2D:
	const COLORS := [Color("ff8fe0"), Color("ffe24d"), Color("8ff3ff"), Color("ffffff")]
	var witch: Witch
	var _t := 0.0
	var _star: Texture2D

	func _ready() -> void:
		_star = Sprites.item("estrelinha")

	func _process(delta: float) -> void:
		if visible and witch.alive:
			_t += delta
			queue_redraw()

	func _draw() -> void:
		var b := witch._barrier
		if b > 0.02 and witch._s != "wait":
			var hot := witch._flare
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(0.72, 1.0))
			draw_circle(Vector2.ZERO, 232.0, Color(1.0, 0.55, 0.9, (0.08 + 0.3 * hot) * b))
			draw_arc(Vector2.ZERO, 232.0, 0, TAU, 56, Color(1.0, 0.75, 1.0, (0.4 + 0.6 * hot) * b), 5.0 + 6.0 * hot)
			draw_set_transform(Vector2.ZERO)
			for i in 14:
				var a := _t * (0.9 if i % 2 else -0.7) + i * TAU / 14.0
				_dot(Vector2(cos(a) * 167.0, sin(a) * 232.0), 22.0 + 8.0 * sin(_t * 5.0 + i), i, b)
		if witch._s == "back":
			for i in 26:
				var k := fposmod(_t * 0.9 + i * 0.381, 1.0)
				var a := i * 2.4
				_dot(Vector2(cos(a), sin(a) * 1.1) * 250.0 * (1.0 - k) + Vector2(0, -20), 10.0 + 18.0 * k, i, sin(k * PI))

	func _dot(at: Vector2, side: float, i: int, alpha: float) -> void:
		var c: Color = COLORS[i % 4]
		c.a = alpha
		draw_texture_rect(_star, Rect2(at - Vector2.ONE * side / 2.0, Vector2.ONE * side), false, c)
