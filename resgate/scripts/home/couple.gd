class_name Couple
extends Node2D
## Os dois juntos em casa: correm para o abraço, beijo e, se apertar de novo, ele a levanta e gira.
## Enquanto dura, esta cena desenha os dois no lugar dos personagens.

signal finished
signal kissed

const COME := 0.3
const HUG := 1.0
const KISS := 1.0
const SPIN := 1.7
const GAP := 40.0 ## distância entre os pés no abraço
const LINES := ["Achei você. De novo.", "Não some mais.", "Cinco minutinhos assim.", "Você cheira a pipoca."]

var level: Level
var side := 1.0 ## de que lado dela ele está
var far := 90.0 ## distância em que se encontraram
var stage := "abraco"
var encore := false ## pediu o giro

var _t := 0.0
var _heart := 0.0
var _him := Puppet.new()
var _her: AnimatedSprite2D
var _arms: Array[Dictionary] = []
var _word := false


func _ready() -> void:
	z_index = 6
	_him.setup("ele")
	_him.mode = Puppet.SPRING
	_him.scale = Vector2.ONE * Buddy.SIZE
	add_child(_him)
	_her = Sprites.make("heroina", "m_idle", Vector2(210, 384))
	add_child(_her)
	for i in 2: # 0: braço de trás, 1: da frente
		var d := {}
		for k: String in ["braco", "antebraco", "mao"]:
			d[k] = Limbs.make(k)
			(d[k] as Sprite2D).z_index = i * 2 - 1
			add_child(d[k])
		_arms.append(d)
	scale.x = side
	level.floating_text(LINES.pick_random(), global_position - Vector2(0, 190))
	Sfx.play("heal", 0.9)
	_pose(0.0)


## Apertar de novo durante a cena pede o giro; no meio do giro, gira mais.
func again() -> void:
	if stage == "giro":
		_t = minf(_t, SPIN * 0.5)
	else:
		encore = true


func _physics_process(delta: float) -> void:
	_t += delta
	_heart -= delta
	match stage:
		"abraco":
			if _t >= COME + HUG:
				_go("beijo")
		"beijo":
			if _t > 0.35 and not _word:
				_word = true
				kissed.emit()
				level.floating_text("SMACK!", global_position - Vector2(0, 200))
				Sfx.play("click", 0.7)
				_him.dent(Puppet.TOP, _him.pos[Puppet.TOP] + Vector2(-130, 150), Vector2(1, 0), 0.5, 150.0)
				for i in 6:
					Home.heart(level, global_position + Vector2(randf_range(-40, 40), -140))
			if _t >= KISS:
				if encore:
					_go("giro")
				else:
					finished.emit()
					return
		"giro":
			if _t >= SPIN:
				finished.emit()
				return
	if _heart <= 0.0 and _t > COME:
		_heart = 0.28
		Home.heart(level, global_position + Vector2(randf_range(-45, 45), randf_range(-150, -90)))
	_pose(delta)


func _go(to: String) -> void:
	stage = to
	_t = 0.0
	if to == "giro":
		_her.play("jump")
		Sfx.play("jump", 1.2)
		level.floating_text("ME PÕE NO CHÃO! ...Mentira.", global_position - Vector2(0, 220))


## Tudo olhando para a direita, com ele à direita dela; o lado vira pela escala do nó.
func _pose(delta: float) -> void:
	var close := smoothstep(0.0, COME, _t) if stage == "abraco" else 1.0
	var gap := lerpf(far, GAP, close)
	var tilt := 0.0
	var lift := 0.0
	var turn := 1.0
	var squeeze := 1.0 + 0.02 * sin(_t * 9.0) * close
	if stage == "beijo":
		tilt = 0.13 * sin(minf(_t / KISS, 1.0) * PI)
	elif stage == "giro":
		var k := smoothstep(0.0, 0.2, _t) * (1.0 - smoothstep(SPIN - 0.25, SPIN, _t))
		lift = 42.0 * k
		gap = lerpf(GAP, GAP - 8.0, k)
		turn = cos(clampf((_t - 0.15) / (SPIN - 0.4), 0.0, 1.0) * TAU * 2.0)
		if absf(turn) < 0.12: # de perfil para a câmera: nunca some
			turn = 0.12 * signf(turn + 0.001)
	scale = Vector2(side * turn, 1.0)
	var her := Vector2(-gap / 2.0, -lift)
	_her.position = her
	_her.rotation = tilt
	_her.scale = Vector2(0.5 / squeeze, 0.5 * squeeze)
	# ele se inclina para ela e fecha os braços nas costas
	var foot := Vector2(gap / 2.0 + 14.0, 0)
	_him.position = foot - Buddy.FOOT * Buddy.SIZE
	for i in _him.lean.size():
		_him.lean[i] = Vector2.ZERO
	for i: int in [Puppet.TOP, Puppet.NECK, Puppet.SHO_L, Puppet.SHO_R]:
		_him.lean[i] = Vector2(-40.0 - (90.0 * tilt / 0.13 if i == Puppet.TOP else 0.0), 0) * close
	var back := her + Vector2(-16, -92) # mãos dele nas costas dela, na altura dos ombros
	var hold := (back - _him.position) / Buddy.SIZE
	for a: Array in [[Puppet.HAND_L, Puppet.ELB_L, Vector2.ZERO], [Puppet.HAND_R, Puppet.ELB_R, Vector2(130, -40)]]:
		_him.lean[a[0]] = (hold + a[2] - _him.rest[a[0]]) * close
		_him.lean[a[1]] = _him.lean[a[0]] * 0.45
	_him.squash = Game.squash
	_him.sway = Game.sway
	if delta > 0.0:
		_him.step(delta)
	# braços dela em volta do pescoço dele
	var shown := stage != "giro" # o desenho do pulo já tem braços
	var sho := her + Limbs.rest("ombro").rotated(tilt)
	var neck := foot + Vector2(-2, -98)
	for i in 2:
		var goal := (sho + Vector2(6, 42)).lerp(neck + Vector2(12.0 * i, 10.0 * i), close)
		var l := Limbs.length("ombro", "cotovelo")
		var d := maxf(sho.distance_to(goal), 1.0)
		var elbow := sho.lerp(goal, 0.5) + Vector2(0, sqrt(maxf(0.0, l * l - d * d / 4.0)))
		var p := _arms[i]
		for k: String in p:
			(p[k] as Sprite2D).visible = shown
			(p[k] as Sprite2D).modulate = Color.WHITE if i == 1 else Color(0.82, 0.8, 0.9)
		var reach := maxf(1.0, (elbow.distance_to(goal) - 10.0) / Limbs.length("cotovelo", "punho"))
		Limbs.pose(p.braco, "braco", sho, elbow, 1.0, maxf(1.0, sho.distance_to(elbow) / l), 1.15)
		Limbs.pose(p.antebraco, "antebraco", elbow, goal, 1.0, reach, 1.25)
		Limbs.pose(p.mao, "mao", goal - (goal - elbow).normalized() * 12.0, goal, 1.0, 1.4, 1.4)
