class_name Hands
extends Node2D
## Mãos guiadas pelo mouse: botão esquerdo move a esquerda, direito move a direita.
## No toque, a mão direita segue o dedo encostado perto dela.
## Clique rápido dá um tapa; segurar agarra e soltar arremessa. Os braços esticam.

const REACH := 125.0
const TAP := 0.16 ## mais curto que isto é tapa
const SPRING := 420.0
const DAMP := 17.0
const MAX_THROW := 1000.0
const REST_TIME := 0.6
const ESCAPE := 3.5 ## inimigo agarrado se solta depois disto
const ACTIONS := ["hand_l", "hand_r"]

var level: Level
var player: Player
var active := false
var aim_override := Vector2.INF ## só para os testes

var _pos: Array[Vector2] = [Vector2(0, -58), Vector2(0, -58)] # relativo à heroína
var _vel: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _hold: Array[float] = [-1.0, -1.0]
var _slap: Array[float] = [0.0, 0.0]
var _slapped: Array[Dictionary] = [{}, {}]
var _held: Array[Node2D] = [null, null]
var _held_t: Array[float] = [0.0, 0.0]
var _rest := 0.0
var _last_v := Vector2.ZERO
var _parts: Array[Dictionary] = []
var _loose: Array[Prop] = [] # soltos que ainda encostam nela


func _ready() -> void:
	for i in 2:
		var d := {}
		for k: String in ["braco", "antebraco", "mao"]:
			d[k] = Limbs.make(k)
			add_child(d[k])
		_parts.append(d)
	visible = false


func aim() -> Vector2:
	return aim_override if aim_override != Vector2.INF else (level.finger_at() if Game.touch else get_global_mouse_position())


func hand(i: int) -> Vector2:
	return player.global_position + _pos[i]


func shoulder() -> Vector2:
	return Limbs.rest("ombro", player.facing)


## Chamado pela heroína a cada passo. usable: ela está livre para usar as mãos.
func tick(delta: float, usable: bool, shown: bool) -> void:
	_free_loose()
	if not usable:
		if active:
			stop()
		return
	var busy := false
	for i in 2:
		if Input.is_action_just_pressed(ACTIONS[i]) and (i == 1 or not Game.touch): # o dedo simula o botão esquerdo
			if not active:
				_start()
			_hold[i] = 0.0
		elif _hold[i] >= 0.0 and not Input.is_action_pressed(ACTIONS[i]):
			if _hold[i] < TAP and _held[i] == null:
				_begin_slap(i)
			_hold[i] = -1.0
			_release(i)
		elif _hold[i] >= 0.0:
			_hold[i] += delta
		busy = busy or _hold[i] >= 0.0 or _slap[i] > 0.0
	if not active:
		return
	_rest = REST_TIME if busy else _rest - delta
	if _rest <= 0.0:
		stop()
		return
	var jerk := player.velocity - _last_v
	_last_v = player.velocity
	for i in 2:
		_move(i, delta, jerk)
		if _slap[i] > 0.0:
			_slap[i] -= delta
			_hit(i)
		elif _hold[i] >= TAP:
			if _held[i] == null:
				_grab(i)
			else:
				_carry(i, delta)
	visible = shown
	_draw_arms()


func stop() -> void:
	for i in 2:
		_release(i)
		_hold[i] = -1.0
		_slap[i] = 0.0
	active = false
	visible = false


func _start() -> void:
	active = true
	_rest = REST_TIME
	_last_v = player.velocity
	for i in 2:
		_pos[i] = shoulder() + Vector2(0, 45)
		_vel[i] = Vector2.ZERO
	reset_physics_interpolation()


func _move(i: int, delta: float, jerk: Vector2) -> void:
	var s := shoulder()
	var goal := s + Vector2(player.facing * 4.0, 44)
	if _hold[i] >= 0.0 or _slap[i] > 0.0:
		goal = s + (aim() - player.global_position - s).limit_length(REACH)
		if _slap[i] > 0.0:
			goal = s + (goal - s).normalized() * REACH
	else:
		_vel[i] -= jerk * 0.35 # braço solto balança com o corpo
	_vel[i] += (goal - _pos[i]) * (SPRING * (2.6 if _slap[i] > 0.0 else 1.0)) * delta
	_vel[i] *= exp(-(DAMP if _hold[i] >= 0.0 else 8.0) * delta)
	var to := s + (_pos[i] + _vel[i] * delta - s).limit_length(REACH * 1.15)
	# a mão não atravessa parede: anda do ombro até o destino e para antes dela
	var base := player.global_position
	var n := ceili(s.distance_to(to) / 10.0)
	for k in range(1, n + 1):
		if level.is_solid(base + s.lerp(to, k / float(n))):
			to = s.lerp(to, (k - 1) / float(n))
			_vel[i] *= 0.4
			break
	_pos[i] = to


func _begin_slap(i: int) -> void:
	_slap[i] = 0.18
	_slapped[i] = {}
	Sfx.play("swing", 1.5)


func _hit(i: int) -> void:
	var at := hand(i)
	var dir := signf(_pos[i].x - shoulder().x + 0.01)
	var area := Rect2(at - Vector2(14, 14), Vector2(28, 28))
	for t in _touchables(area):
		if _slapped[i].has(t.get_instance_id()):
			continue
		_slapped[i][t.get_instance_id()] = true
		level.effect("hit", at)
		Sfx.play("hit", 1.5)
		level.shake(3.0)
		if t is Boss:
			(t as Boss).wobble(dir)
		elif t is Enemy:
			(t as Enemy).slapped(dir)
		elif t is Kitten:
			(t as Kitten).pet()
		elif t == level.boyfriend:
			_wobble(t, dir)
		elif t is Prop and (t as Prop).kind in ["caixote", "pedra"]:
			(t as Prop).friendly = true
			(t as Prop).fling(Vector2(dir * 260.0, -260.0))
		elif t.has_method("take_hit"):
			t.take_hit(Vector2(dir, 0))
		return


func _touchables(area: Rect2) -> Array[Node2D]:
	var out: Array[Node2D] = []
	for t in level.targets:
		if area.intersects(t.hit_rect()) and not _held.has(t):
			out.append(t)
	for k in level.kittens:
		if area.intersects(Rect2(k.global_position + Vector2(-28, -58), Vector2(56, 58))):
			out.append(k)
	var b := level.boyfriend
	if b != null and b.is_visible_in_tree() and area.intersects(Rect2(b.global_position + Vector2(-30, -140), Vector2(60, 140))):
		out.append(b)
	return out


func _grab(i: int) -> void:
	for t in _touchables(Rect2(hand(i) - Vector2(9, 9), Vector2(18, 18))):
		if t is Kitten:
			(t as Kitten).pet()
			return
		if t is Prop:
			var p := t as Prop
			if _standing_on(p):
				continue
			if p.freeze: # piano pendurado: puxou, caiu
				p.drop()
				return
			if p.kind == "piano":
				continue
			p.grab(true)
		elif t is Guest:
			if (t as Guest).pet(hand(i)):
				return
			(t as Guest).lift()
		elif t is Fallen:
			(t as Fallen).pull(hand(i))
		elif t is Boss or t == level.boyfriend:
			pass # grande demais: só estica
		elif t is Enemy:
			(t as Enemy).grab()
		else:
			continue
		_held[i] = t
		_held_t[i] = 0.0
		Sfx.play("land", 1.8)
		return


func _standing_on(p: Prop) -> bool:
	return p.kind == "caixote" and p.hit_rect().grow(8).has_point(player.global_position + Vector2(0, 4))


func _carry(i: int, delta: float) -> void:
	var t := _held[i]
	if not is_instance_valid(t) or t.is_queued_for_deletion():
		_held[i] = null
		return
	_held_t[i] += delta
	var at := hand(i)
	if t is Prop:
		var p := t as Prop
		if at.distance_to(p.global_position) > 130.0:
			_release(i)
			return
		p.linear_velocity = ((at - p.global_position) * 16.0).limit_length(520.0 if p.kind == "pedra" else 1100.0)
	elif t is Guest:
		t.position.x = clampf(at.x, 1.6 * Level.T, (level.width - 1.6) * Level.T)
		(t as Guest).hang(at.y + (t as Guest).tall() * 0.6)
	elif t is Fallen:
		(t as Fallen).drag(at)
	elif t is Boss or t == level.boyfriend:
		_stretch(t, at)
		if t is Boss and not (t as Boss).alive:
			_release(i)
	else:
		var e := t as Enemy
		if not e.alive:
			_held[i] = null
			return
		e.carried(at, _held_t[i])
		if _held_t[i] > ESCAPE:
			_held[i] = null
			e.fling(Vector2(signf(e.global_position.x - player.global_position.x) * 160.0, -380.0), false)


func _release(i: int) -> void:
	var t := _held[i]
	_held[i] = null
	if not is_instance_valid(t) or t.is_queued_for_deletion():
		return
	var v := (_vel[i] * 1.5 + player.velocity * 0.6).limit_length(MAX_THROW)
	if v.length() > 300.0:
		Sfx.play("throw", 1.2)
	if t is Prop:
		(t as Prop).linear_velocity = v
		_loose.append(t)
	elif t is Guest:
		(t as Guest).lifted = false
		(t as Guest).toss(clampf(v.x, -500.0, 500.0))
	elif t is Fallen:
		(t as Fallen).doll.grab = -1
	elif t is Boss or t == level.boyfriend:
		_wobble(t, signf(t.global_position.x - player.global_position.x))
	elif (t as Enemy).alive:
		(t as Enemy).fling(v, true)


## O objeto solto só volta a ser sólido para ela quando sai de cima dela.
func _free_loose() -> void:
	for p: Variant in _loose.duplicate():
		if not is_instance_valid(p):
			_loose.erase(p)
		elif not _held.has(p) and not (p as Prop).hit_rect().grow(4).intersects(Rect2(player.global_position + Vector2(-19, -112), Vector2(38, 112))):
			(p as Prop).grab(false)
			_loose.erase(p)


## Bochecha de borracha: o desenho inclina e estica atrás da mão.
func _stretch(t: Node2D, at: Vector2) -> void:
	var s: Node2D = (t as Boss).sprite if t is Boss else t
	var d := at - t.global_position
	s.skew = clampf(-d.x * 0.0035, -0.4, 0.4)


func _wobble(t: Node2D, dir: float) -> void:
	if t is Boss:
		(t as Boss).wobble(dir)
		return
	Sfx.play("land", 1.6)
	t.create_tween().tween_property(t, "skew", 0.0, 0.8).from(dir * 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _draw_arms() -> void:
	var f := player.facing
	var s := shoulder()
	var l1 := Limbs.length("ombro", "cotovelo")
	var l2 := Limbs.length("cotovelo", "mao")
	for i in 2:
		var h := _pos[i]
		var d := maxf(s.distance_to(h), 1.0)
		var k := maxf(1.0, d / (l1 + l2))
		var a := l1 * k
		var b := l2 * k
		var c := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
		var elbow := s + (h - s).normalized().rotated(acos(c) * f) * a
		var p := _parts[i]
		var near := (i == 1) == (f > 0.0)
		# a mão do lado de trás passa por trás do corpo
		for part: String in p:
			(p[part] as Sprite2D).z_index = 1 if near else -1
			(p[part] as Sprite2D).modulate = Color.WHITE if near else Color(0.82, 0.8, 0.9)
		# estica só até o punho; a mão mantém o tamanho
		var wrist := maxf(1.0, (elbow.distance_to(h) - 10.0) / Limbs.length("cotovelo", "punho"))
		Limbs.pose(p.braco, "braco", s, elbow, f, k, 1.15)
		Limbs.pose(p.antebraco, "antebraco", elbow, h, f, wrist, 1.25)
		Limbs.pose(p.mao, "mao", h - (h - elbow).normalized() * 12.0, h, f, 1.7, 1.7) # mão de desenho animado
