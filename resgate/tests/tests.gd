extends Node
## godot --headless --path . --fixed-fps 60 res://tests/tests.tscn

var _fails := 0
var _main: Node
var _log := {}


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FALHA ") + what)
	_fails += 0 if ok else 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	seed(11)
	_save_tests()
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)
	await _combat_tests()
	await _playthrough()
	print("\n%d falha(s)" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)


func _save_tests() -> void:
	Game.checkpoint = 1
	Game.deaths = 3
	var good := Game.encode()
	check(Game.decode(good).get("deaths") == 3, "save válido é lido")
	check(Game.decode(good.replace("deaths\\\":3", "deaths\\\":0")).is_empty(), "save editado é recusado")
	for bad in ["", "{", "[]", "null", "{\"version\":1}", good.left(40), "{\"version\":1,\"body\":7,\"sha256\":\"x\"}"]:
		check(Game.decode(bad).is_empty(), "save inválido recusado: " + bad.left(22))
	var odd := "{\"music\":true,\"sfx\":true,\"checkpoint\":9e9,\"deaths\":-5,\"time\":-1,\"best\":1e300}"
	var d := Game.decode(JSON.stringify({"version": 1, "body": odd, "sha256": odd.sha256_text()}))
	check(d.checkpoint == 99 and d.deaths == 0 and d.time == 0.0 and d.best == 359999.0, "valores fora do limite são contidos")
	Game.save()
	Game.save()
	var f := FileAccess.open(Game.SAVE_PATH, FileAccess.WRITE)
	f.store_string("lixo")
	f.close()
	Game.deaths = 0
	Game.load_save()
	check(Game.deaths == 3, "save corrompido recupera a cópia .bak")
	Game.new_run()


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func tap(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)


func _combat_tests() -> void:
	_main.start_level()
	await frames(20)
	var lv: Level = _main.level
	var p := lv.player
	check(p.is_on_floor(), "nasce no chão")
	Input.action_press("right", 0.45)
	await frames(30)
	check(p._sprite.animation == &"walk" and absf(p.velocity.x - Player.WALK) < 5, "alavanca de leve caminha")
	Input.action_press("right", 1.0)
	await frames(20)
	check(p._sprite.animation == &"run" and p.velocity.x > 330, "alavanca toda corre")
	Input.action_release("right")
	await frames(20)
	var cam := lv.camera.position.y
	Input.action_press("up")
	await frames(60)
	check(p._sprite.animation == &"look_up" and lv.camera.position.y < cam - 150, "olhar para cima sobe a câmera")
	Input.action_release("up")
	Input.action_press("jump")
	await frames(12)
	check(p._sprite.animation == &"jump", "pulo usa as poses novas")
	Input.action_release("jump")
	p.global_position.y -= 260
	for i in 60:
		await frames(1)
		if p.is_on_floor():
			break
	await frames(2)
	check(p._sprite.animation == &"land", "queda alta agacha no pouso")
	await tap("attack")
	check(p._sprite.animation == &"attack", "golpe cancela o pouso")
	await frames(40)
	p.global_position = Vector2(28.5 * 64, 14 * 64)
	Input.action_press("down")
	await frames(20)
	check(p._sprite.animation == &"crouch" and p.hurtbox().size.y < 60, "baixo faz o espacate")
	var bird := Rect2(p.global_position + Vector2(-34, -114), Pigeon.new().body.size).grow(-5)
	check(not bird.intersects(p.hurtbox()), "mergulho do pombo passa por cima do espacate")
	Input.action_release("down")
	await frames(3)
	check(not p.crouching and bird.intersects(p.hurtbox()), "em pé, o mergulho acerta")
	p.hp = 2
	await frames(2)
	check(p._sprite.animation == &"idle_dor", "pouca vida mostra dor")
	p.hp = 5
	await frames(2)
	check(p._sprite.animation == &"idle", "curada, volta ao normal")
	var can: Enemy = lv.targets.filter(func(t: Node) -> bool: return t is Trashcan)[0]
	var home := can.position
	can.position = p.position + Vector2(190, 0)
	can.set("_t", 99.0) # sem garrafas durante a medição
	await tap("dash")
	await tap("attack")
	await frames(2)
	check(p._sprite.animation == &"dash_attack", "bolsada no dash solta o golpe dourado")
	await frames(30)
	check(can.hp == 1 and p.hp == 5, "golpe dourado tira 2 e atravessa sem dano")
	can.position = home
	await frames(20)
	p.coffee = 0
	p.global_position = Vector2(28.5 * 64, 14 * 64)
	var rat: Enemy = lv.targets.filter(func(t: Node) -> bool: return t is Rat)[0]
	rat.set_physics_process(false)
	rat.position = p.position + Vector2(95, 0)
	await frames(4)
	await tap("attack")
	await frames(3)
	check(rat.hp == 1 and p.coffee == 1, "bolsada tira 1 de vida e rende café")
	await frames(20)
	rat.position = p.position + Vector2(100, 0)
	rat.set("_push", 0.0)
	rat.set_physics_process(true)
	await tap("dash")
	await frames(6)
	check(p.global_position.x > rat.position.x - 40 and p.hp == 5, "dash atravessa inimigo sem dano")
	await frames(40)
	rat.position = p.position
	await frames(3)
	check(p.hp == 4, "contato tira 1 coração")
	rat.position = p.position
	await frames(20)
	check(p.hp == 4, "há invencibilidade depois do dano")
	if is_instance_valid(rat):
		rat.die()
	await frames(60)
	p.coffee = 3
	await tap("heal")
	await frames(50)
	check(p.hp == 5 and p.coffee == 0, "café recupera vida")
	p.global_position = Vector2(108 * 64, 11.8 * 64)
	p.velocity = Vector2.ZERO
	Input.action_press("down")
	for i in 22:
		await frames(1)
		if p.global_position.y > 12.4 * 64:
			break
	await tap("attack")
	await frames(2)
	check(p.velocity.y < -300.0 and p.hp == 5, "golpe para baixo quica no espinho")
	Input.action_release("down")
	p._safe = Vector2(103 * 64, 14 * 64)
	p.velocity = Vector2.ZERO
	p.global_position = Vector2(108 * 64, 14 * 64)
	await frames(50)
	check(p.hp == 4 and absf(p.global_position.x - 103 * 64) < 40, "espinho fere e devolve ao chão seguro")
	p._inv = 0.0
	p.hp = 1
	p.hurt(p.global_position, "rato")
	await frames(100)
	check(p.dead and Game.deaths == 1 and _main.hud._menu.get_child_count() > 0, "derrota abre o menu")
	_main._on_choice("retry")
	await frames(5)
	check(_main.level.player.hp == 5, "recomeça com vida cheia")
	_main._on_choice("pause")
	check(get_tree().paused, "pausa")
	_main._on_choice("resume")
	check(not get_tree().paused, "retoma")


## Robô simples: prova que a fase pode ser concluída do início ao resgate.
func _playthrough() -> void:
	Game.new_run()
	_main.start_level(true)
	await frames(5)
	var lv: Level = _main.level
	var p := lv.player
	p.god = true
	var hits := 0
	p.changed.connect(func() -> void: _log[p._inv > 1.19] = _log.get(p._inv > 1.19, 0) + 1)
	var movers := lv.get_children().filter(func(n: Node) -> bool: return n is Gondola)
	var hold := 0
	var far := 0.0
	var stuck := 0
	for t in 60 * 240:
		await get_tree().physics_frame
		if _main._mode == "end":
			break
		if _main.hud.talking:
			_main.hud.advanced.emit()
			continue
		if p.locked:
			_axis(0)
			continue
		if p.global_position.x > far + 8:
			far = p.global_position.x
			stuck = 0
		else:
			stuck += 1
			if stuck == 60 * 45 and not lv._fight:
				break
		hold -= 1
		if hold == 0:
			Input.action_release("jump")
		for a in ["attack", "dash"]:
			if t % 3 == 0: # o motor só enxerga o toque no quadro seguinte
				Input.action_release(a)
		var f := p.global_position
		if lv._fight:
			var b := lv.boss
			var dx := b.global_position.x - f.x
			_axis(signf(dx) if absf(dx) > 95 else 0.0)
			if absf(dx) < 100 and signf(dx) != p.facing:
				_axis(signf(dx))
			if absf(dx) < 175 and t % 22 == 0:
				Input.action_press("attack")
			continue
		var near: Enemy = null
		for e in lv.targets:
			if e is Enemy and not e is Boss and absf(e.global_position.x - f.x) < 125 and absf(e.global_position.y - f.y) < 130:
				near = e
		if near != null and t % 22 == 0:
			Input.action_press("attack")
		var ride: Gondola = null
		for m: Gondola in movers:
			if absf(m.position.x - f.x) < 78 and absf(m.position.y - f.y) < 8 and p.is_on_floor():
				ride = m
		if ride != null:
			var end: Vector2 = ride._origin + ride.travel
			if ride.position.distance_to(end) > 6:
				_axis(signf(ride.position.x - f.x) if absf(ride.position.x - f.x) > 14 else 0.0)
				continue
			_axis(1)
			if f.x > ride.position.x + 40 or ride.travel.y != 0:
				Input.action_press("jump")
				hold = 22
			continue
		var aim: Gondola = null # no ar, mira no andaime mais próximo
		for m: Gondola in movers:
			if not p.is_on_floor() and f.x > m._origin.x - 150 and f.x < m._origin.x + 90 and m.position.y > f.y - 10 and m.position.distance_to(m._origin) < 130:
				aim = m
		if aim != null:
			_axis(signf(aim.position.x - f.x) if absf(aim.position.x - f.x) > 20 else 0.0)
			continue
		var pit := true # degrau para baixo não é buraco: basta andar
		for row in range(floori((f.y + 6) / 64), lv.height):
			pit = pit and lv.cell(floori((f.x + 48) / 64), row) != "#"
		var edge := lv.is_solid(f + Vector2(0, 6)) and pit
		if edge and p.is_on_floor():
			var wait := false
			var short := false
			for m: Gondola in movers:
				if m.position.x > f.x and m._origin.x - f.x < 330:
					wait = m.position.distance_to(m._origin) > 5
					short = true
			if wait:
				_axis(0)
				continue
			if short: # a gôndola está perto: pulinho
				_axis(1)
				Input.action_press("jump")
				hold = 4
				continue
		_axis(1)
		if OS.has_environment("BOT") and t % 30 == 0:
			print(t, " ", (f / 64).snappedf(0.1), " piso ", p.is_on_floor())
		if p.is_on_floor():
			var wall := lv.is_solid(f + Vector2(60, -20))
			var spike := lv.cell(floori((f.x + 58) / 64), floori((f.y - 20) / 64)) == "^"
			var ledge := not lv.is_solid(f + Vector2(0, 6)) # placas e toldos
			if edge or wall or spike or ledge:
				Input.action_press("jump")
				hold = 26
		elif not Input.is_action_pressed("dash") and p.velocity.y > 150.0 and not lv.is_solid(f + Vector2(0, 90)) and p._can_dash and lv.cell(floori(f.x / 64) + 1, 13) != "X":
			Input.action_press("dash")
	_axis(0)
	print("      robô: x=%d de %d, golpes sofridos=%d, tempo=%s, postes=%d" % [far / 64, lv.width, _log.get(true, 0), Game.clock(Game.time), Game.checkpoint + 1])
	check(not lv.boss.alive, "chefe derrotado")
	check(_main._mode == "end", "namorado resgatado")
	check(Game.best_time > 0.0 and Game.checkpoint == -1, "final grava o melhor tempo")


func _axis(x: float) -> void:
	for a: Array in [["left", -x], ["right", x]]:
		if a[1] > 0:
			Input.action_press(a[0])
		else:
			Input.action_release(a[0])
