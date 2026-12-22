class_name Buddy
extends CharacterBody2D
## O namorado jogável em casa: boneco com ossos, anda, pula, fica mole (R) e usa as mãos.
## Mouse: botão esquerdo mão esquerda, direito mão direita; clique rápido é tapa,
## segurar agarra e soltar arremessa. Toque ou controle: o botão da bolsa faz o mesmo com a mão da frente.

const SIZE := 0.165
const FOOT := Vector2(415, 1100)
const SPEED := 300.0
const JUMP := 940.0
const GRAVITY := 2700.0
const REACH := 600.0 ## alcance da mão em pixels do desenho (braço de borracha, como o dela)
const TAP := 0.16
const HANDS := [Puppet.HAND_L, Puppet.HAND_R]
const ELBOWS := [Puppet.ELB_L, Puppet.ELB_R]
const SHOULDERS := [Puppet.SHO_L, Puppet.SHO_R]
const ACTIONS := ["hand_l", "hand_r"]

var level: Level
var home: Home
var doll := Puppet.new()
var facing := 1.0
var locked := false
var limp := false
var aim_override := Vector2.INF ## só para os testes

var _rig := Node2D.new()
var _jig: Jiggle
var _step := 0.0
var _hold: Array[float] = [-1.0, -1.0]
var _slap: Array[float] = [0.0, 0.0]
var _front: Array[bool] = [false, false] ## golpe pelo botão da bolsa: vai para a frente
var _held: Array = [null, null] ## visita agarrada
var _pet := 0.0
var _drop := 0.0
var _safe := 0.0 ## logo depois de um empurrão
var _daze := 0.0
var _was_floor := true
var _fall := 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1 | 2
	floor_snap_length = 8.0
	z_index = 5
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(40, 150)
	shape.shape = box
	shape.position.y = -75
	add_child(shape)
	add_child(_rig)
	doll.setup("ele")
	doll.mode = Puppet.SPRING
	doll.position = -FOOT
	_rig.scale = Vector2(SIZE, SIZE)
	_rig.add_child(doll)
	_jig = Jiggle.wrap(_rig)


func center() -> Vector2:
	return global_position - Vector2(0, 90)


func aim() -> Vector2:
	return aim_override if aim_override != Vector2.INF else (level.finger_at() if Game.touch else get_global_mouse_position())


## Mão em coordenadas do mundo.
func hand(i: int) -> Vector2:
	return doll.get_global_transform() * doll.pos[HANDS[i]]


func _physics_process(delta: float) -> void:
	locked = level.player.locked # menu, conversa ou abraço
	var free := not locked and not limp
	_safe -= delta
	if _daze > 0.0:
		_daze -= delta
		if _daze <= 0.0 and limp:
			_go_limp(false)
	var axis := Input.get_axis("left", "right") if free else 0.0
	if not locked and Input.is_action_just_pressed("ragdoll"):
		_go_limp(not limp)
	velocity.x = move_toward(velocity.x, axis * SPEED, (2600.0 if is_on_floor() else 1500.0) * delta)
	velocity.y = minf(velocity.y + GRAVITY * delta, 1000.0)
	if free and Input.is_action_just_pressed("jump") and is_on_floor():
		if Input.get_axis("up", "down") > 0.5 and level.on_platform(global_position):
			_drop = 0.22
			set_collision_mask_value(2, false)
			position.y += 2
		else:
			velocity.y = -JUMP
			_jig.bump(Vector2(0, -600))
			Sfx.play("jump", 0.8)
	if _drop > 0.0:
		_drop -= delta
		if _drop <= 0.0:
			set_collision_mask_value(2, true)
	_fall = maxf(_fall, velocity.y)
	move_and_slide()
	if is_on_floor() and not _was_floor and _fall > 300.0:
		doll.kick_all(Vector2(0, -_fall * 0.012)) # barriga e braços continuam descendo
		doll.dent(Puppet.HIP, doll.pos[Puppet.HIP], Vector2(0, 1), clampf(_fall / 1400.0, 0.0, 0.6), 260.0)
		Sfx.play("land", 0.8)
	if is_on_floor():
		_fall = 0.0
	_was_floor = is_on_floor()
	if absf(axis) > 0.2:
		facing = signf(axis)
	_rig.scale.x = SIZE * facing
	_walk(delta)
	_hands(delta, free)
	doll.squash = Game.squash
	doll.sway = Game.sway
	doll.step(delta)


## Visita revidou: voa para trás, e o golpe pesado derruba por um instante.
func shove(way: float, heavy: bool) -> bool:
	if locked or _safe > 0.0:
		return false
	_safe = 1.2
	for i in 2:
		_let_go(i)
	velocity = Vector2(way * 420.0, -380.0)
	if heavy and not limp:
		_go_limp(true)
		_daze = 0.9
	doll.kick_all(Vector2(way * facing * 16.0, -10.0), 5.0)
	Sfx.play("hurt", 0.8)
	level.effect("hit", center())
	level.shake(5.0)
	return true


func _go_limp(on: bool) -> void:
	limp = on
	for i in 2:
		_let_go(i)
	doll.mode = Puppet.FALL if on else Puppet.SPRING
	doll.bounds = Rect2(-3000, -3000, 6000, 3000 + FOOT.y + 25.0) if on else Rect2(-9999, -9999, 19998, 19998)
	if on:
		doll.kick_all(Vector2(-facing * 12.0, -18.0), 5.0)
		Sfx.play("slam", 1.2)
	else:
		doll.wake()


## Passo: pernas e braços balançam com a velocidade; o tronco quica.
func _walk(delta: float) -> void:
	for i in doll.lean.size():
		doll.lean[i] = Vector2.ZERO
	if limp:
		return
	var run := clampf(absf(velocity.x) / SPEED, 0.0, 1.0) if is_on_floor() else 0.0
	_step += delta * 11.0 * run
	var s := sin(_step)
	var lift := 90.0 * run
	doll.lean[Puppet.FOOT_L] = Vector2(s * 150.0 * run, -maxf(0.0, -cos(_step)) * lift)
	doll.lean[Puppet.KNEE_L] = Vector2(s * 70.0 * run, -maxf(0.0, -cos(_step)) * lift * 0.6)
	doll.lean[Puppet.FOOT_R] = Vector2(-s * 150.0 * run, -maxf(0.0, cos(_step)) * lift)
	doll.lean[Puppet.KNEE_R] = Vector2(-s * 70.0 * run, -maxf(0.0, cos(_step)) * lift * 0.6)
	var bob := absf(cos(_step)) * 28.0 * run
	for i: int in [Puppet.TOP, Puppet.NECK, Puppet.SHO_L, Puppet.SHO_R, Puppet.HIP]:
		doll.lean[i] += Vector2(30.0 * run, -bob)
	if not is_on_floor(): # no ar: braços para cima, pernas encolhidas
		for i: int in [Puppet.HAND_L, Puppet.HAND_R]:
			doll.lean[i] += Vector2(0, -160)
		doll.lean[Puppet.KNEE_L] += Vector2(40, -120)
		doll.lean[Puppet.KNEE_R] += Vector2(-30, -90)


# --- Mãos ---

func _hands(delta: float, free: bool) -> void:
	_pet -= delta
	for i in 2:
		var pressed := false
		if free:
			var bag := i == 1 and Input.is_action_pressed("attack")
			# no toque só a mão direita, que segue o dedo (o dedo também simula o botão esquerdo do mouse)
			var point := Input.is_action_pressed(ACTIONS[i]) and (i == 1 or not Game.touch)
			pressed = bag or point
			if pressed and _hold[i] < 0.0:
				_front[i] = bag
		if pressed and _hold[i] < 0.0:
			_hold[i] = 0.0
		elif pressed:
			_hold[i] += delta
		elif _hold[i] >= 0.0:
			if _hold[i] < TAP and _held[i] == null:
				_slap[i] = 0.2
				Sfx.play("swing", 1.3)
			_let_go(i)
			_hold[i] = -1.0
		var target := _target(i)
		if _hold[i] >= 0.0 or _slap[i] > 0.0:
			var sho := doll.rest[SHOULDERS[i]]
			var want := target - sho
			want = want.normalized() * (REACH * 1.1 if _slap[i] > 0.0 else minf(want.length(), REACH))
			doll.lean[HANDS[i]] = sho + want - doll.rest[HANDS[i]]
			doll.lean[ELBOWS[i]] = sho + want * 0.5 - doll.rest[ELBOWS[i]]
		if _slap[i] > 0.0:
			_slap[i] -= delta
			_hit(i)
		elif _hold[i] >= TAP:
			if _held[i] == null:
				_grab(i)
			else:
				_carry(i)


## Alvo da mão em pixels do desenho dele (o mouse, ou à frente no toque e no controle).
func _target(i: int) -> Vector2:
	var world := center() + Vector2(facing * 140.0, -10.0) if _front[i] else aim()
	return doll.get_global_transform().affine_inverse() * world


func _hit(i: int) -> void:
	var at := hand(i)
	var her := level.player
	if her != null and Rect2(her.global_position + Vector2(-26, -112), Vector2(52, 112)).grow(14).has_point(at):
		_slap[i] = 0.0
		level.effect("hit", at)
		Sfx.play("hit", 1.6)
		her.velocity.y = -260.0
		level.floating_text(["Ei! Mão boba!", "Vou contar pra minha mãe.", "Agora é guerra."].pick_random(), her.global_position - Vector2(0, 150))
		return
	for g in home.guests:
		if g.hit_rect().grow(10).has_point(at):
			_slap[i] = 0.0
			level.effect("hit", at)
			Sfx.play("hit", 1.4)
			g.take_hit(Vector2(facing, 0))
			return


func _grab(i: int) -> void:
	var at := hand(i)
	var her := level.player
	if her != null and Rect2(her.global_position + Vector2(-26, -112), Vector2(52, 112)).grow(10).has_point(at):
		if _pet <= 0.0: # segurar nela é cafuné
			_pet = 0.5
			Home.heart(level, her.global_position + Vector2(randf_range(-20, 20), -130))
			Sfx.play("heal", 1.7)
		return
	for g in home.guests:
		if g.hit_rect().grow(6).has_point(at) and not _held.has(g):
			if g.pet(at):
				return
			_held[i] = g
			g.lift()
			return


func _carry(i: int) -> void:
	var g: Guest = _held[i]
	if not is_instance_valid(g):
		_held[i] = null
		return
	var at := hand(i)
	g.position.x = at.x
	g.hang(at.y + g.tall() * 0.6)


func _let_go(i: int) -> void:
	var g: Variant = _held[i]
	_held[i] = null
	if g == null or not is_instance_valid(g):
		return
	(g as Guest).lifted = false
	(g as Guest).toss(velocity.x * 0.5 + facing * 120.0)
