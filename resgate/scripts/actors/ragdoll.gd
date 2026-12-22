class_name Ragdoll
extends Node2D
## Boneca de pano: onze pontos ligados por hastes (Verlet), que batem no cenário.
## Só o desenho é mole. Quem anda no mundo é o corpo da heroína, então ela nunca
## atravessa parede nem fica presa.

const NAMES := ["topo", "ombro", "quadril", "cotovelo", "mao", "cotovelo", "mao", "joelho", "pe", "joelho", "pe"]
const BONES := [[0, 1], [1, 2], [1, 3], [3, 4], [1, 5], [5, 6], [2, 7], [7, 8], [2, 9], [9, 10]]
## [parte, de, até], de trás para a frente
const DRAW := [["braco", 1, 5], ["antebraco", 5, 6], ["mao", 5, 6], ["coxa", 2, 9], ["canela", 9, 10], ["quadril", 2, 1], ["coxa", 2, 7], ["canela", 7, 8],
	["tronco", 2, 1], ["cabeca", 1, 0], ["braco", 1, 3], ["antebraco", 3, 4], ["mao", 3, 4]]
const GRAVITY := 1900.0
const STEPS := 8

var level: Level
var player: Player
var active := false
var p := PackedVector2Array()
var _old := PackedVector2Array()
var _len: Array[float] = []
var _sprites: Array[Sprite2D] = []


func _ready() -> void:
	top_level = true
	z_index = 5
	visible = false
	for b: Array in BONES:
		_len.append(Limbs.length(NAMES[b[0]], NAMES[b[1]]))
	for d: Array in DRAW:
		var s := Limbs.make(d[0])
		add_child(s)
		_sprites.append(s)
	set_physics_process(false)


func start(v: Vector2) -> void:
	active = true
	visible = true
	global_position = Vector2.ZERO
	p.clear()
	_old.clear()
	for i in NAMES.size():
		var at := player.global_position + Limbs.rest(NAMES[i], player.facing)
		if i in [5, 6, 9, 10]: # separa os membros de trás
			at.x += player.facing * 5.0
		p.append(at)
		_old.append(at - (v + Vector2(randf_range(-160, 160), randf_range(-160, 60))) / 60.0)
	_place()
	for s in _sprites:
		s.reset_physics_interpolation()
	set_physics_process(true)


func stop() -> void:
	active = false
	visible = false
	set_physics_process(false)


func kick(v: Vector2) -> void:
	for i in p.size():
		_old[i] -= v * randf_range(0.3, 1.2) / 60.0


## Volta tudo para perto dela depois de um salto de posição (queda no buraco).
func _physics_process(delta: float) -> void:
	if p[2].distance_to(player.global_position) > 240.0:
		start(Vector2.ZERO)
	for i in p.size():
		var v := (p[i] - _old[i]).limit_length(26.0) * 0.985
		_old[i] = p[i]
		p[i] += v + Vector2(0, GRAVITY * delta * delta)
	if not Game.touch and not player.locked and not player.dead:
		_pull(4, "hand_l" if player.facing < 0.0 else "hand_r")
		_pull(6, "hand_r" if player.facing < 0.0 else "hand_l")
	var anchor := player.global_position + Vector2(0, -20)
	for n in STEPS:
		p[2] = p[2].lerp(anchor, 0.3)
		for b in BONES.size():
			_link(BONES[b][0], BONES[b][1], _len[b])
		_apart(0, 2, (_len[0] + _len[1]) * 0.72) # o pescoço dobra, mas não dá nó
		_apart(8, 2, 22.0)
		_apart(10, 2, 22.0)
	for i in p.size():
		_collide(i)
	_place()


func _pull(i: int, action: String) -> void:
	if Input.is_action_pressed(action):
		p[i] += (player.hands.aim() - p[i]).limit_length(12.0)


func _link(a: int, b: int, length: float) -> void:
	var d := p[b] - p[a]
	var push := d * (0.5 * (1.0 - length / maxf(d.length(), 0.01)))
	p[a] += push
	p[b] -= push


func _apart(a: int, b: int, least: float) -> void:
	if p[a].distance_to(p[b]) < least:
		_link(a, b, least)


func _collide(i: int) -> void:
	var r := Vector2(0, 14 if i == 0 else 6) # raio da cabeça
	if not level.is_solid(p[i] + r):
		return
	for step in range(4, 72, 4): # saída mais curta
		for dir: Vector2 in [Vector2.UP, Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]:
			if not level.is_solid(p[i] + r + dir * step):
				p[i] += dir * step
				_old[i] = _old[i].lerp(p[i], 0.55)
				return


func _place() -> void:
	for k in DRAW.size():
		var d: Array = DRAW[k]
		var a := p[d[1]]
		var b := p[d[2]]
		if d[0] == "mao":
			a = b - (b - a).normalized() * 8.0
		Limbs.pose(_sprites[k], d[0], a, b, player.facing)
