class_name Arena
extends Node2D
## Fase de sobrevivência: ondas de inimigos, moedas, gatinhos de aluguel e, no fim, a bruxa.
## Game.checkpoint guarda a última onda vencida.

signal wave_changed(text: String)
signal purse_changed
signal broke(missing: int)

const WAVES := [
	{"rato": 4},
	{"rato": 4, "pombo": 3},
	{"rato": 4, "lixeira": 2, "pombo": 2},
	{"rato": 4, "gato": 2, "caixa": 2},
	{"rato": 6, "pombo": 3, "gato": 2, "lixeira": 1},
]
const PAY := {"rato": 1, "pombo": 1, "lixeira": 2, "gato": 2, "caixa": 2}
const CROWD := 6 ## inimigos ao mesmo tempo
const TEAM := 6 ## gatinhos ao mesmo tempo
const REST := 4.0
const START := 3 ## moedas iniciais, mais 4 por onda já vencida

enum { BREAK, FIGHT, BOSS, OVER }

var level: Level
var wave := 0
var coins := 0
var picked := -1 ## carta escolhida no controle
var freed := false
var foes: Array[Enemy] = []
var _state := BREAK
var _t := REST
var _queue: Array[String] = []
var _spawn := 0.0
var _pool: Array[Coin] = []
var _cage := Sprite2D.new()


func _ready() -> void:
	wave = clampi(Game.checkpoint + 1, 0, WAVES.size())
	coins = START + wave * 4
	for i in 26:
		var c := Coin.new()
		c.arena = self
		add_child(c)
		_pool.append(c)
	_cage.texture = Sprites.item("gaiola")
	_cage.scale = Vector2(0.62, 0.62)
	_cage.position = Vector2(0, -92)
	_cage.scale /= level.boyfriend.scale
	_cage.position /= level.boyfriend.scale
	_cage.show_behind_parent = false
	level.boyfriend.add_child(_cage)
	level.boyfriend.z_index = 1
	if not Input.get_connected_joypads().is_empty():
		picked = 0


## Quem chega depois da montagem (o HUD) pede o estado atual.
func announce() -> void:
	purse_changed.emit()
	wave_changed.emit(_title())


func _title() -> String:
	match _state:
		BREAK:
			return ("ONDA %d DE %d EM %d" % [wave + 1, WAVES.size(), ceili(_t)]) if wave < WAVES.size() else "ALGO GRANDE VEM AÍ"
		FIGHT:
			return "ONDA %d DE %d" % [wave + 1, WAVES.size()]
	return ""


func _physics_process(delta: float) -> void:
	var p := level.player
	if p == null or p.dead:
		return
	if not p.locked:
		for i in Ally.ORDER.size():
			if Input.is_action_just_pressed("call_%d" % i):
				summon(i)
		if Input.is_action_just_pressed("call_next"):
			picked = (picked + 1) % Ally.ORDER.size()
			purse_changed.emit()
		if Input.is_action_just_pressed("call"):
			picked = maxi(picked, 0)
			summon(picked)
	foes = foes.filter(func(e: Variant) -> bool: return is_instance_valid(e) and e.alive)
	match _state:
		BREAK:
			if p.locked:
				return
			var before := ceili(_t)
			_t -= delta
			if ceili(_t) != before:
				wave_changed.emit(_title())
			if _t <= 0.0:
				if wave >= WAVES.size():
					_enter_witch()
				else:
					_start_wave()
		FIGHT:
			_spawn -= delta
			if not _queue.is_empty() and _spawn <= 0.0 and foes.size() < CROWD:
				_spawn = 0.9
				release(_queue.pop_back())
			elif _queue.is_empty() and foes.is_empty():
				_cleared()


func _start_wave() -> void:
	_state = FIGHT
	_spawn = 0.0
	for kind: String in WAVES[wave]:
		for i in WAVES[wave][kind]:
			_queue.append(kind)
	_queue.shuffle()
	Sfx.play("roar", 1.2)
	wave_changed.emit(_title())


func _cleared() -> void:
	Game.checkpoint = maxi(Game.checkpoint, wave)
	Game.save()
	wave += 1
	_state = BREAK
	_t = REST
	Sfx.play("win")
	for c in level._coffees: # café novo no intervalo
		c.visible = true
	level.floating_text("ONDA VENCIDA", level.player.global_position - Vector2(0, 170))
	wave_changed.emit(_title())


## Solta um inimigo longe da heroína.
func release(kind: String) -> void:
	var ground := (level.height - 4) * Level.T
	var lo := 3.0 * Level.T
	var hi := (level.width - 3.0) * Level.T
	var px := level.player.global_position.x
	var x := lo if px > (lo + hi) / 2.0 else hi
	if randf() < 0.35: # às vezes pelo outro lado
		x = lo + hi - x
	var e: Enemy
	match kind:
		"rato": e = Rat.new()
		"pombo": e = Pigeon.new()
		"lixeira": e = Trashcan.new()
		"gato": e = Cat.new()
		"caixa": e = JackBox.new()
	var at := Vector2(x, ground)
	if kind == "pombo":
		at.y -= 330.0
	elif kind != "rato": # quem não anda escolhe um canto livre
		for i in 12:
			at.x = randf_range(lo + 80.0, hi - 80.0)
			if absf(at.x - px) > 340.0 and foes.all(func(o: Enemy) -> bool: return absf(o.global_position.x - at.x) > 130.0):
				break
	e.hunter = true
	level._enemy(e, at)
	e.set_meta("pay", PAY[kind])
	e.reset_physics_interpolation()
	foes.append(e)
	level.effect("poof", at - Vector2(0, 40))


func minions(n: int) -> void:
	for i in n:
		if foes.size() < CROWD:
			release(["rato", "pombo"][i % 2])


## Um inimigo caiu: chovem moedas.
func fell(e: Enemy) -> void:
	for i: int in e.get_meta("pay", 0):
		var c: Coin = _pool.pop_front()
		_pool.append(c)
		if c.visible: # estoque cheio: a mais antiga vai direto para o bolso
			earn(1)
		c.drop(e.hit_rect().get_center() + Vector2(0, -10))


func earn(n: int) -> void:
	coins += n
	purse_changed.emit()


func summon(i: int) -> void:
	var p := level.player
	if p.dead or p.locked or _state == OVER:
		return
	var kind: String = Ally.ORDER[i]
	var cost: int = Ally.KINDS[kind].cost
	if level.allies.size() >= TEAM:
		level.floating_text("Time cheio", p.global_position - Vector2(0, 160))
		return
	if coins < cost:
		level.floating_text("Falta%s %d moeda%s" % (["", 1, ""] if cost - coins == 1 else ["m", cost - coins, "s"]), p.global_position - Vector2(0, 160))
		Sfx.play("click", 0.6)
		return
	coins -= cost
	var a := Ally.new()
	a.kind = kind
	a.level = level
	var x := p.global_position.x + p.facing * 60.0
	a.position = Vector2(x if not level.is_solid(Vector2(x, p.global_position.y - 30.0)) else p.global_position.x, p.global_position.y - 6.0)
	level.add_child(a)
	level.allies.append(a)
	level.effect("poof", a.position - Vector2(0, 40))
	Sfx.play("lamp", 1.8)
	purse_changed.emit()


func _enter_witch() -> void:
	_state = BOSS
	wave_changed.emit("")
	var w := Witch.new()
	level.boss = w
	var px := level.player.global_position.x
	var mid := level.width * Level.T / 2.0
	level._enemy(w, Vector2(mid + (450.0 if px < mid else -450.0), (level.height - 4) * Level.T))
	w.left = 2.0 * Level.T + 40.0
	w.right = (level.width - 2.0) * Level.T - 40.0
	w.face(px - w.position.x)
	w.defeated.connect(_won)
	for i in 4:
		level.effect("poof", w.position + Vector2(randf_range(-90, 90), -80.0 * i - 40.0))
	level.shake(18.0)
	Sfx.play("slam")
	level.boss_started.emit(w)


func _won() -> void:
	_state = OVER
	for e in foes:
		if is_instance_valid(e) and e.alive:
			e.die()
	for p in level._pool:
		p.stop()
	level.boss_defeated.emit()
	# a gaiola desce e abre
	var b := level.boyfriend
	var tw := b.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_interval(1.2)
	tw.tween_property(b, "position:y", float((level.height - 4) * Level.T), 0.8).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		_cage.visible = false
		level.effect("poof", b.global_position - Vector2(0, 80))
		Sfx.play("slam", 1.4)
		freed = true)


## Moeda: pula, quica e depois corre para o bolso dela.
class Coin extends Sprite2D:
	const PULL := 230.0
	var arena: Arena
	var _v := Vector2.ZERO
	var _age := 0.0

	func _ready() -> void:
		texture = Sprites.item("moeda")
		z_index = 6
		visible = false
		set_physics_process(false)

	func drop(at: Vector2) -> void:
		global_position = at
		reset_physics_interpolation()
		_v = Vector2(randf_range(-170, 170), randf_range(-560, -380))
		_age = 0.0
		visible = true
		set_physics_process(true)

	func _physics_process(delta: float) -> void:
		_age += delta
		scale = Vector2(0.48 * maxf(0.15, absf(cos(_age * 5.0))), 0.48)
		var to := arena.level.player.center() - global_position
		if _age > 0.45 and to.length() < PULL:
			_v = _v.lerp(to.normalized() * 780.0, 0.2)
			if to.length() < 48.0:
				visible = false
				set_physics_process(false)
				arena.earn(1)
				Sfx.play("lamp", 2.6)
				return
		else:
			_v.y += 1500.0 * delta
			_v.x *= 0.985
			if _v.y > 0.0 and arena.level.is_solid(global_position + Vector2(0, 20)):
				_v.y = -_v.y * 0.5 if _v.y > 120.0 else 0.0
		if arena.level.is_solid(global_position + Vector2(signf(_v.x) * 20.0, 0)):
			_v.x *= -0.6
		global_position += _v * delta
