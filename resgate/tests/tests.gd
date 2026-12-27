extends Node
## godot --headless --path . --fixed-fps 60 res://tests/tests.tscn
## PARTE=combate, fisica ou robo roda só um pedaço; tests/tudo.sh roda os três juntos.

var _fails := 0
var _main: Node
var _log := {}


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FALHA ") + what)
	_fails += 0 if ok else 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	seed(11)
	var part := OS.get_environment("PARTE")
	if part in ["", "combate"]:
		_save_tests()
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)
	if part in ["", "combate"]:
		await _combat_tests()
	if part in ["", "vidas"]:
		await _lives()
	if part in ["", "maos"]:
		await _hands()
	if part in ["", "sonho"]:
		await _dream()
	if part in ["", "fisica"]:
		await _physics()
	if part in ["", "robo"]:
		await _playthrough(0)
	if part in ["", "robo2"]:
		await _playthrough(1)
	if part in ["", "robo4"]:
		await _playthrough(3)
	if part in ["", "sogra"]:
		await _mall()
	if part in ["", "robo3"]:
		await _survive()
	if part in ["", "ondas"]:
		await _waves()
	if part in ["", "casa"]:
		await _house()
	if part in ["", "finais"]:
		await _endings()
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
	var odd := "{\"music\":true,\"sfx\":true,\"checkpoint\":9e9,\"deaths\":-5,\"time\":-1,\"best\":1e300,\"phase\":0,\"cans\":0,\"phases\":4}"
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
	await frames(30)
	check(p.dead and p.rag.active and not p._sprite.visible, "ao morrer vira boneca de pano")
	check(Game.deaths == 1 and Game.lives == 2, "derrota tira uma vida")
	await frames(120)
	check(_main.level.player != p and not _main.level.player.dead, "volta sozinha ao poste")
	check(_main.level.player.hp == 5, "recomeça com vida cheia")
	_main._on_choice("pause")
	check(get_tree().paused, "pausa")
	_main._on_choice("resume")
	check(not get_tree().paused, "retoma")


## Dormir, cama, mundo dos sonhos e corações dourados.
func _dream() -> void:
	Game.dreams = 0
	Game.new_run()
	_main.start_level()
	var p: Player = _main.level.player
	await frames(20)
	await tap("sleep")
	await frames(130)
	check(p.sleeping and p._sprite.animation == &"sleep" and not _main.level.dream, "dorme no chão sem sair do lugar")
	await tap("right")
	await frames(3)
	check(not p.sleeping and p._sprite.animation != &"sleep", "andar acorda")
	await tap("sleep")
	p.hurt(p.global_position + Vector2(50, 0), "rato")
	check(not p.sleeping and p.hp == 4, "golpe acorda")
	await frames(40)
	p.global_position = Vector2(163 * 64, 14 * 64)
	p.velocity = Vector2.ZERO
	await frames(4)
	await tap("sleep")
	await frames(10)
	check(p.sleeping, "dorme até no túnel")
	p.wake()
	var awake: Level = _main.level
	await _go_to_bed(p)
	check(_main.level.dream and not awake.is_inside_tree(), "a cama leva ao sonho")
	var lv: Level = _main.level
	# perder no sonho só acorda
	var deaths := Game.deaths
	await _skip_talk()
	lv.player.hp = 1
	lv.player._inv = 0.0
	lv.player.hurt(Vector2.ZERO, "despertador")
	await frames(110)
	check(_main.level == awake and p.is_inside_tree() and not p.sleeping and not p.locked, "perder no sonho acorda na cama")
	check(Game.deaths == deaths and p.hp == 5, "sem contar derrota, e descansada")
	Input.action_press("right")
	await frames(20)
	Input.action_release("right")
	check(p.velocity.x > 100.0, "volta a andar depois do sonho")
	await _go_to_bed(p)
	lv = _main.level
	await _skip_talk()
	# robô atravessa o sonho
	p = lv.player
	p.god = true
	var hits := [0]
	p.changed.connect(func() -> void: hits[0] += 1)
	var n := 0
	var back := false # parede alta: volta até a ovelha
	while _main.level == lv and n < 60 * 70 and not _main.hud.talking:
		n += 1
		await frames(1)
		var f := p.global_position
		_axis(1)
		var sheep := lv.get_children().filter(func(c: Node) -> bool: return c is Sheep and (c as Sheep).position.x > f.x - 160.0 and (c as Sheep).position.x < f.x + 420.0)
		if p.is_on_floor() and lv.is_solid(f + Vector2(50, -20)) and lv.is_solid(f + Vector2(50, -380)):
			back = true
		if back:
			_axis(-1)
			for c in lv.get_children():
				if c is Sheep and p.is_on_floor() and absf((c as Sheep).position.x - f.x - 120.0) < 8.0:
					back = false
					Input.action_press("jump")
			continue
		if p.is_on_floor():
			var gap := not lv.is_solid(f + Vector2(44, 6)) and not lv.is_solid(f + Vector2(44, 70))
			if gap or lv.is_solid(f + Vector2(50, -20)) or (n % 50 == 0 and lv.on_platform(f)) or (sheep.size() > 0 and absf((sheep[0] as Sheep).position.x - f.x - 110.0) < 14.0):
				Input.action_press("jump")
		elif p.velocity.y > 0.0:
			Input.action_release("jump")
			if sheep.size() > 0: # mira a ovelha
				_axis(clampf(((sheep[0] as Sheep).position.x - f.x) / 30.0, -1.0, 1.0))
		if n % 30 == 0:
			Input.action_press("attack")
		elif n % 30 == 3:
			Input.action_release("attack")
		if OS.has_environment("SO_LOG") and n % 60 == 0:
			prints(n / 60, f / 64, p.is_on_floor(), lv.sheep_count)
	_axis(0)
	Input.action_release("jump")
	Input.action_release("attack")
	print("      sonho: %d s, x=%d, carneirinhos=%d, avisos de vida=%d" % [n / 60, p.global_position.x / 64, lv.sheep_count, hits[0]])
	check(Game.dreams == 1 and Game.gold() == 1, "fim do sonho dá um coração dourado")
	await _skip_talk()
	await frames(60)
	await _skip_talk()
	p = awake.player
	check(_main.level == awake and p.hp == 6 and p.max_hp() == 6, "acorda com 6 de vida")
	check(_main.hud._gold[0].visible and not _main.hud._gold[1].visible, "dourado aparece na barra")
	p._inv = 0.0
	p.hurt(p.global_position + Vector2(50, 0), "rato")
	check(p.hp == 5 and _main.hud._hearts[4].texture == _main.hud._tex["coracao"] and _main.hud._gold[0].texture == _main.hud._tex["coracao_ouro_vazio"], "o dourado gasta primeiro")
	Game.dreams = 0
	Game.load_save()
	check(Game.dreams == 1, "coração dourado fica no save")
	Game.new_run()
	check(Game.gold() == 1, "e continua em uma fuga nova")
	var old := "{\"music\":true,\"sfx\":true,\"checkpoint\":1,\"deaths\":2,\"time\":3,\"best\":4}"
	check(Game.decode(JSON.stringify({"version": 1, "body": old, "sha256": old.sha256_text()})).get("dreams") == 0, "save antigo continua valendo")
	Game.dreams = 0
	Game.save()


## Balão, game over e volta ao começo.
func _lives() -> void:
	Game.new_run()
	Game.dreams = 1
	_main.start_level()
	var lv: Level = _main.level
	lv.player.global_position = lv._balloons[0].global_position + Vector2(0, 40)
	await frames(4)
	check(Game.lives == 4 and not lv._balloons[0].visible, "balão dá uma vida")
	Game.checkpoint = 0
	_main.start_level()
	await frames(4)
	check(not _main.level._balloons[0].visible and _main.level._balloons[1].visible, "balão pego não volta na mesma fuga")
	Game.lives = 1
	var p: Player = _main.level.player
	p.hp = 1
	p._inv = 0.0
	p.hurt(p.global_position + Vector2(40, 0), "rato")
	await frames(2)
	check(Game.decode(Game._read(Game.SAVE_PATH)).get("lives") == 3, "save nunca fica sem vidas")
	await frames(140)
	check(_main._mode == "over" and _main._scene is Faint and _main.level == null, "sem vidas, toca a cena de game over")
	check(_main.hud._menu.get_child_count() == 0, "menu só depois da cena")
	await frames(160)
	check(_main.hud._menu.get_child_count() > 0, "menu do game over aparece")
	_main._on_choice("start")
	await frames(5)
	check(_main._scene == null and Game.lives == 3 and Game.checkpoint == -1 and Game.gold() == 1, "recomeça do início com 3 vidas e o coração dourado")
	await _skip_talk()
	# morrer na queda
	p = _main.level.player
	p.hp = 1
	p.global_position = Vector2(68.5 * 64, 14 * 64)
	await frames(260)
	check(Game.lives == 2 and _main.level.player != p, "queda com 1 de vida também volta ao poste")
	Game.dreams = 0
	Game.new_run()


func _go_to_bed(p: Player) -> void:
	p.global_position = p.level.beds[0].global_position + Vector2(-40, 0)
	p.velocity = Vector2.ZERO
	await frames(10)
	await tap("sleep")
	await frames(160)


func _skip_talk() -> void:
	for i in 200:
		if not _main.hud.talking:
			return
		_main.hud.advanced.emit()
		await frames(2)


## Mãos pelo mouse, boneca de pano e olhar ao redor.
func _hands() -> void:
	_main.start_level()
	var lv: Level = _main.level
	var p := lv.player
	var h := p.hands
	await frames(10)
	var base := Vector2(28 * 64, 14 * 64)
	var rat: Rat
	for t in lv.targets:
		if t is Rat:
			rat = t
			break
	for t in lv.targets: # sem visitas durante o teste
		if t is Enemy and t != rat and absf((t as Enemy).global_position.x - base.x) < 1500.0:
			(t as Enemy).process_mode = Node.PROCESS_MODE_DISABLED
			(t as Enemy).global_position = Vector2(200 * 64, -3000)
	p.global_position = base
	rat.global_position = base + Vector2(95, 0)
	h.aim_override = rat.global_position - Vector2(0, 26)
	await frames(2)
	p.hp = 5
	p._inv = 0.0
	Input.action_press("hand_r")
	await frames(4)
	Input.action_release("hand_r")
	await frames(14)
	check(rat.limp and rat.hp == 2, "tapa joga o rato longe sem tirar vida")
	for i in 130:
		await frames(1)
		if not rat.limp:
			break
	rat._dizzy = 9.0
	await frames(45)
	check(not rat.limp and rat.alive and absf(rat.global_position.y - base.y) < 4.0, "rato estapeado cai em pé no chão")
	check(not h.active and p._sprite.animation == &"idle", "mãos voltam ao normal")
	rat.global_position = base + Vector2(100, 0)
	rat._dizzy = 9.0
	Input.action_press("hand_l")
	await frames(30)
	check(rat.limp and h._held[0] == rat, "segurar agarra o rato")
	h.aim_override = p.global_position + Vector2(60, -260)
	await frames(30)
	check(rat.global_position.y < base.y - 90.0 and p.hp == 5, "rato erguido não fere")
	h.aim_override = p.global_position + Vector2(400, -160)
	await frames(5)
	Input.action_release("hand_l")
	await frames(100)
	check(not is_instance_valid(rat) or rat.hp < 2, "rato arremessado se machuca")
	if is_instance_valid(rat):
		rat.die()
	# caixote
	p.velocity = Vector2.ZERO
	p.global_position = base
	var box := lv.spawn("caixote", base + Vector2(90, -40), Vector2.ZERO)
	h.aim_override = base + Vector2(90, -36)
	await frames(30)
	Input.action_press("hand_r")
	await frames(30)
	check(box.held, "agarra o caixote")
	h.aim_override = base + Vector2(0, -400)
	await frames(50)
	check(box.global_position.y < base.y - 150.0 and p.is_on_floor() and absf(p.global_position.x - base.x) < 6.0, "ergue o caixote sem voar com ele")
	h.aim_override = base + Vector2(0, 300)
	await frames(40)
	check(p.global_position.y <= base.y + 2.0 and absf(p.global_position.y - base.y) < 6.0, "caixote puxado para baixo dela não a levanta")
	h.aim_override = base + Vector2(400, -60)
	await frames(30)
	Input.action_release("hand_r")
	await frames(60)
	check(not box.held and box.collision_layer == Prop.CRATE_LAYER, "caixote solto volta a ser sólido")
	h.aim_override = Vector2(p.global_position.x, base.y + 900)
	Input.action_press("hand_r")
	await frames(20)
	check(not lv.is_solid(h.hand(1)), "mão não atravessa o chão")
	Input.action_release("hand_r")
	box.remove()
	# boneca de pano
	await tap("ragdoll")
	check(p.rag.active and not p._sprite.visible, "vira boneca de pano")
	await frames(120)
	var inside := 0
	var far := 0.0
	for q in p.rag.p:
		inside += 1 if lv.is_solid(q + Vector2(0, -6)) else 0
		far = maxf(far, q.distance_to(p.global_position))
	check(inside == 0 and far < 170.0, "corpo mole fica inteiro e fora do chão")
	check(p.is_on_floor() and absf(p.velocity.x) < 5.0, "boneca para no chão")
	await tap("ragdoll")
	await frames(3)
	check(not p.rag.active and p._sprite.visible and p._box.size == Player.STAND, "levanta")
	p.go_limp()
	p.velocity = Vector2(700, 0)
	var other: Enemy
	for t in lv.targets:
		if t is Rat and t != rat:
			other = t
	other.process_mode = Node.PROCESS_MODE_INHERIT
	other.global_position = p.global_position + Vector2(110, 0)
	var hp := p.hp
	var had := other.hp
	await frames(25)
	check((not is_instance_valid(other) or other.hp < had) and p.hp == hp, "boneca de pano atropela sem se ferir")
	p._stand_up()
	# dentro do túnel não levanta de vez
	p.global_position = Vector2(163 * 64, 14 * 64)
	p.velocity = Vector2.ZERO
	await frames(4)
	p.go_limp()
	await frames(40)
	p._stand_up()
	await frames(4)
	check(p._low and p._box.size == Player.LOW, "no túnel, sai da boneca de pano rastejando")
	p.global_position = base
	lv.snap_camera()
	await frames(20)
	var cam := lv.camera.position
	Input.action_press("look")
	await frames(40)
	check(p.look != Vector2.ZERO and lv.camera.position.distance_to(cam) > 60.0, "V move a câmera")
	Input.action_release("look")
	await frames(2)
	check(p.look == Vector2.ZERO, "soltar V devolve a câmera")
	h.aim_override = Vector2.INF


func _physics() -> void:
	Game.new_run()
	_main.start_level()
	await frames(3)
	var lv: Level = _main.level
	var p := lv.player
	var ramp := lv.ramps[0]
	var base := ramp.position
	var chute: Node = lv.get_children().filter(func(n: Node) -> bool: return n is RockChute)[0]
	chute.set_physics_process(false)
	# --- túnel e gatinho
	var kit := lv.kittens[0]
	p.global_position = Vector2(157 * 64, base.y)
	await frames(5)
	Input.action_press("right")
	await frames(60)
	check(p.global_position.x < 159 * 64, "em pé, bate na entrada do túnel")
	Input.action_press("down")
	await frames(60)
	Input.action_release("down")
	await frames(5)
	check(p._low and p.crawling and p._sprite.animation == &"crawl", "rasteja e não levanta dentro do túnel")
	check(absf(p.velocity.x - Player.CRAWL) < 5.0, "velocidade de rastejar")
	Input.action_press("jump")
	await frames(3)
	check(p.is_on_floor(), "não pula dentro do túnel")
	Input.action_release("jump")
	for i in 400:
		await frames(1)
		if not p._low:
			break
	await frames(4)
	check(not p.crouching and p._box.size == Player.STAND, "levanta ao sair do túnel")
	Input.action_release("right")
	await frames(20)
	p.global_position = kit.global_position + Vector2(-50, 0)
	p.hp = 2
	p.coffee = 3
	await frames(3)
	await tap("heal")
	await frames(10)
	check(p._sprite.animation == &"hug" and not kit._sprite.visible, "abraça o gatinho")
	await frames(60)
	check(p.hp == 4 and p.coffee == 3 and kit.used, "abraço cura 2 sem gastar café")
	await tap("heal")
	await frames(70)
	check(p.hp == 5 and p.coffee == 0, "gatinho usado não cura de novo; vale o café")
	# --- pedra na ladeira
	p.global_position = base - Vector2(200, 0)
	var rock := lv.spawn("pedra", base + Vector2(330, -215), Vector2(-60, 0))
	await frames(70)
	check(is_instance_valid(rock) and rock.global_position.x < base.x + 60 and absf(rock.rotation) > 2.0, "pedra desce a ladeira rolando")
	for i in 80:
		await frames(1)
		if p.hp < 5:
			break
	check(p.hp == 4, "pedra em movimento fere")
	if is_instance_valid(rock):
		rock.remove()
	await frames(90)
	p.hp = 5
	var calm := lv.spawn("pedra", p.global_position + Vector2(48, -35), Vector2.ZERO)
	await frames(25)
	check(p.hp == 5, "pedra parada não fere")
	calm.shatter()
	await frames(100)
	check(lv.count_props("lasca") == 0 and lv.count_props("pedra") == 0, "lascas e pedras somem sozinhas")
	# --- ladeira
	p.global_position = base + Vector2(330, -190)
	await frames(10)
	check(p.is_on_floor(), "fica em pé na ladeira")
	Input.action_press("down")
	await frames(35)
	check(p.velocity.x < -380.0, "espacate desliza ladeira abaixo")
	Input.action_release("down")
	# --- desenhos: nenhum objeto invisível, e o passo segue a velocidade
	for f in DirAccess.get_files_at("res://art/itens"):
		if f.ends_with(".png.import") or f.ends_with(".png"):
			var img := (load("res://art/itens/" + f.trim_suffix(".import")) as Texture2D).get_image()
			if img.is_compressed():
				img.decompress()
			if img.get_used_rect().get_area() < 100:
				check(false, "desenho vazio: " + f)
	check(p._sprite.sprite_frames.has_animation("m_walk") and p._sprite.sprite_frames.has_animation("hug_low"), "caminhada sem braços e abraço ajoelhada existem")
	# --- zoom
	var wide := lv._view.x
	Game.zoom = 1.0
	await frames(90)
	check(absf(lv.camera.zoom.x - 1.8) < 0.01 and lv._view.x < wide * 0.6, "zoom aproxima")
	Game.zoom_by(-9.0)
	await frames(90)
	check(absf(lv.camera.zoom.x - 0.8) < 0.01, "e afasta, com limite")
	Game.zoom = Game.ZOOM_REST
	await frames(90)
	check(absf(lv.camera.zoom.x - 1.0) < 0.01, "e volta ao normal")
	var pad: TouchControls = _main.hud.touch
	pad.visible = true
	for y: float in [300.0, pad.size.y * 0.5]: # em cima e na área da alavanca
		Game.zoom = Game.ZOOM_REST
		pad._press(0, Vector2(100, y))
		pad._press(1, Vector2(300, y))
		check(pad._pinch.size() == 2 and pad._stick < 0, "dois dedos viram pinça, não alavanca")
		var drag := InputEventScreenDrag.new()
		drag.index = 1
		drag.position = Vector2(500, y)
		pad._input(drag)
		check(Game.zoom > Game.ZOOM_REST + 0.3, "abrir os dedos aproxima")
		pad._release(0)
		pad._release(1)
		check(pad._pinch.is_empty() and pad._stick < 0 and pad._free < 0, "soltar encerra a pinça")
	pad.visible = false
	Game.zoom = Game.ZOOM_REST
	# --- abraço agachada
	var cat0: Kitten = lv.kittens[0]
	p.velocity = Vector2.ZERO
	p.global_position = cat0.global_position + Vector2(-40, 0)
	Input.action_press("down")
	await frames(30)
	check(p.crouching and p._jig.loose, "agachada, o corpo fica mais solto")
	await tap("heal")
	await frames(10)
	check(p._hug > 0.0 and p._sprite.animation == "hug_low", "abraça o gatinho sem levantar")
	Input.action_release("down")
	await frames(90)
	check(p._hug <= 0.0 and p._kitten == null and p.crouching == false, "e depois levanta")
	# --- caixote
	var crates := lv.props.filter(func(q: Prop) -> bool: return q.kind == "caixote")
	crates.sort_custom(func(a: Prop, b: Prop) -> bool: return a.position.x < b.position.x)
	var crate: Prop = crates[0]
	var x0 := crate.global_position.x
	p.global_position = crate.global_position + Vector2(-90, 36)
	p.velocity = Vector2.ZERO
	Input.action_press("right")
	await frames(50)
	Input.action_release("right")
	check(crate.global_position.x > x0 + 50 and p.global_position.x < crate.global_position.x - 40, "empurra o caixote sem atravessar")
	await frames(20)
	p.global_position = crate.global_position + Vector2(0, -60)
	p.velocity = Vector2.ZERO
	await frames(25)
	check(p.is_on_floor() and p.global_position.y < crate.global_position.y - 30, "sobe no caixote")
	Input.action_press("jump")
	await frames(24)
	Input.action_release("jump")
	check(p.global_position.y < 7 * 64, "do caixote alcança o café do alto")
	await frames(60)
	p.global_position = crate.global_position + Vector2(-75, 36)
	p.facing = 1.0
	p.coffee = 0
	await frames(3)
	await tap("attack")
	await frames(4)
	check(crate.linear_velocity.x > 200.0 and p.coffee == 0, "bolsada lança o caixote e não rende café")
	var home := crate._home
	crate.move_to(Vector2(base.x - 480, lv.bottom + 100)) # dentro do buraco
	await frames(40)
	check(crate.global_position.distance_to(home) < 20, "caixote caído volta ao lugar")
	# --- bola do gato
	var cat: Enemy = lv.targets.filter(func(t: Node) -> bool: return t is Cat)[0]
	p.god = true
	p.global_position = cat.global_position + Vector2(-260, 128)
	var ball: Prop = null
	for i in 200:
		await frames(1)
		var found := lv.props.filter(func(q: Prop) -> bool: return q.kind == "bola")
		if not found.is_empty():
			ball = found[0]
			break
	check(ball != null, "gato arremessa a bola")
	var bounces := 0
	var vy := 0.0
	for i in 110:
		await frames(1)
		if not is_instance_valid(ball):
			break
		if vy > 100.0 and ball.linear_velocity.y < -100.0:
			bounces += 1
		vy = ball.linear_velocity.y
	check(bounces >= 2, "bola quica (%d vezes)" % bounces)
	cat.set_physics_process(false)
	for q: Prop in lv.props.duplicate():
		if q.kind == "bola":
			q.remove()
	cat.hp = 3
	p.global_position = cat.global_position + Vector2(-230, 0)
	ball = lv.spawn("bola", p.global_position + Vector2(60, -70), Vector2(-100, 0))
	p.facing = 1.0
	await tap("attack")
	await frames(25)
	check(cat.hp == 1, "bola devolvida tira 2 do gato")
	# --- bola de demolição
	var wreck: WreckingBall = lv.targets.filter(func(t: Node) -> bool: return t is WreckingBall)[0]
	var floor_y := base.y
	p.god = false
	p._inv = 0.0
	p.hp = 5
	p.global_position = Vector2(wreck.global_position.x, floor_y)
	Input.action_press("down")
	await frames(200)
	check(p.hp == 5, "espacate escapa da bola de demolição")
	Input.action_release("down")
	var top := 0.0
	for i in 260:
		await frames(1)
		top = maxf(top, absf(wreck.angle))
	check(p.hp < 5, "em pé, a bola de demolição acerta")
	check(top > 0.8 and top < 1.15, "o balanço se mantém (%.2f)" % top)
	# --- globo do chefe
	var boss := lv.boss
	p.god = true
	p.global_position = Vector2(lv._gate_x + 200, floor_y)
	await frames(5)
	boss.set("_shots", 2)
	boss.sprite.play("throw")
	boss.call("_go", Boss.THROW, 0.7)
	await frames(40)
	check(lv.count_props("globo") == 1, "chefe arremessa um globo que quica")
	var life := boss.hp
	var disco: Prop = lv.props.filter(func(q: Prop) -> bool: return q.kind == "globo")[0]
	disco.move_to(boss.global_position + Vector2(-190, -90))
	disco.take_hit(Vector2.RIGHT)
	await frames(20)
	check(boss.hp == life - 2, "globo devolvido fere o chefe")
	# --- piano
	var piano: Prop = lv.props.filter(func(q: Prop) -> bool: return q.kind == "piano")[0]
	var rat: Enemy = null
	for t in lv.targets:
		if t is Rat and absf(t.global_position.x - piano.global_position.x) < 400:
			rat = t
	rat.set_physics_process(false)
	rat.position.x = piano.position.x
	piano.take_hit(Vector2.UP)
	await frames(60)
	check(not is_instance_valid(rat) and not is_instance_valid(piano), "piano esmaga o rato e se despedaça")


## Robô simples: prova que a fase pode ser concluída do início ao resgate.
func _playthrough(phase: int) -> void:
	Game.sodas = 0
	Game.new_run()
	Game.phase = phase
	_main.start_level(true)
	await frames(5)
	var lv: Level = _main.level
	var wide := lv.width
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
		if _main._mode == "end" or _main.level != lv:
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
		if p._shot > 0.0:
			_axis(1)
			continue
		# camas elásticas: em ilha, mira nela; antes de parede alta, volta e cai em cima
		var bed: Trampoline = null
		for c in lv.get_children():
			if c is Trampoline and (c as Trampoline).position.x > f.x - 210.0 and (c as Trampoline).position.x < f.x + 330.0:
				if bed == null or bed.position.x < f.x - 70.0:
					bed = c
		if bed != null:
			var gap := bed.position.x - f.x
			var high := lv.is_solid(bed.position + Vector2(230, -200))
			if not p.is_on_floor():
				if p.velocity.y > 0.0 and gap > -70.0 and f.y < bed.position.y - 10.0 and not (high and f.y < bed.position.y - 330.0):
					_axis(clampf(gap / 24.0, -1.0, 1.0))
				else:
					_axis(1.0 if gap < 30.0 or not high else signf(gap))
				continue
			if high and f.y > bed.position.y - 100.0:
				if absf(gap) < 100.0 or gap < 0.0:
					if gap > 40.0:
						_axis(1)
						Input.action_press("jump")
						hold = 12
					else:
						_axis(-1)
				else:
					_axis(1)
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
		# teto baixo à frente ou em cima: agacha e rasteja
		if p._low or (p.is_on_floor() and lv.is_solid(f + Vector2(56, -110)) and not lv.is_solid(f + Vector2(56, -20))):
			_axis(1)
			Input.action_press("down")
			continue
		Input.action_release("down")
		_axis(1)
		if OS.get_environment("BOT") != "" and t % 30 == 0:
			print(t, " ", (f / 64).snappedf(0.1), " piso ", p.is_on_floor())
		if p.is_on_floor():
			var wall := lv.is_solid(f + Vector2(60, -20))
			var spike := lv.cell(floori((f.x + 58) / 64), floori((f.y - 20) / 64)) == "^"
			var ledge := not lv.is_solid(f + Vector2(0, 6)) # placas e toldos
			if edge or wall or spike or ledge or p.is_on_wall():
				Input.action_press("jump")
				hold = 26
		elif not Input.is_action_pressed("dash") and p.velocity.y > 150.0 and not lv.is_solid(f + Vector2(0, 90)) and p._can_dash and lv.cell(floori(f.x / 64) + 1, 13) != "X":
			Input.action_press("dash")
	_axis(0)
	if OS.get_environment("BOT") != "":
		print("fim ", p.global_position / 64 if is_instance_valid(p) else Vector2.ZERO)
	print("      robô: x=%d de %d, golpes sofridos=%d, tempo=%s, postes=%d" % [far / 64, wide, _log.get(true, 0), Game.clock(Game.time), Game.checkpoint + 1])
	if phase == 0:
		check(Game.phase == 1 and Game.checkpoint == -1 and _main.level != null and _main.level.theme == "parque", "fim da fase 1 abre a fase 2")
		check(Game.decode(Game._read(Game.SAVE_PATH)).get("phase") == 1, "a fase 2 fica no save")
		return
	if phase == 3:
		check(_main.level != null and _main.level.home != null and Game.mother, "fim da fase 4 leva para casa, de bem com a sogra")
		check(Game.best_time > 0.0 and Game.phase == 0 and not Game.finished, "sem os vinte, chega em casa sem final bom")
		return
	check(Game.phase == 2 and _main.level != null and _main.level.arena != null, "a bruxa leva o namorado e abre a fase 3")


## Refrigerantes alcançáveis, final bom, desmaio interativo, segunda chance e final ruim.
func _endings() -> void:
	Game.sodas = 0
	Game.new_run()
	_main.start_level()
	var lv: Level = _main.level
	check(lv._sodas.size() == 5, "fase 1 tem 5 refris")
	var p := lv.player
	p.god = true
	_clear_foes(lv)
	# D: pulo do toldo do café
	p.global_position = Vector2(50.5 * 64, 9 * 64 - 4)
	await _leap_for(p, 0)
	check(Game.sodas & 1 == 1, "D: um pulo do toldo alcança")
	# M: pulo do alto do andaime vertical
	var lift: Gondola
	for c in lv.get_children():
		if c is Gondola and (c as Gondola).travel.y < 0.0:
			lift = c
	p.global_position = lift.position
	p.velocity = Vector2.ZERO
	for i in 60 * 14:
		await frames(1)
		if lift.position.y < lift._origin.y + lift.travel.y + 4.0:
			break
	await _leap_for(p, 1)
	check(Game.sodas & 2 == 2, "M: um pulo do alto do andaime alcança")
	p.global_position = Vector2(228.7 * 64, 7 * 64 - 4)
	await _leap_for(p, 2)
	check(Game.has_soda(2), "fase 1, N: um pulo da placa alcança")
	p.global_position = Vector2(162.5 * 64, 14 * 64)
	p.velocity = Vector2.ZERO
	Input.action_press("down")
	_axis(1)
	await frames(70)
	_axis(0)
	Input.action_release("down")
	check(Game.has_soda(3), "fase 1, B: no caminho do túnel")
	p.global_position = Vector2(246.5 * 64, 12 * 64 - 2)
	p.velocity = Vector2.ZERO
	await _leap_for(p, 4)
	check(Game.has_soda(4), "fase 1, ?: um pulo do bloco alcança")
	check(Game.sodas == 31 and Game.soda_count() == 5, "cinco da fase 1")
	Game.phase = 1
	Game.checkpoint = -1
	_main.start_level()
	lv = _main.level
	p = lv.player
	p.god = true
	_clear_foes(lv)
	check(lv._sodas.size() == 5 and lv._sodas[0].visible, "fase 2 tem outros 5")
	p.global_position = Vector2(175.5 * 64, 11 * 64 - 2)
	await _leap_for(p, 1)
	check(Game.has_soda(1), "fase 2, M: um pulo do terraço alcança")
	p.global_position = Vector2(223.5 * 64, 12 * 64 - 2)
	p.velocity = Vector2.ZERO
	await _leap_for(p, 0)
	check(Game.has_soda(0), "fase 2, D: um pulo do bloco alcança")
	# N: cama elástica
	p.global_position = Vector2(38.5 * 64, 11 * 64)
	await frames(90)
	check(Game.has_soda(2), "N: a cama elástica alcança")
	# B: roda-gigante, uma volta de carona
	var wheel: FerrisWheel
	var cart: Coaster
	for c in lv.get_children():
		if c is FerrisWheel:
			wheel = c
		elif c is Coaster:
			cart = c
	var low: Node2D = wheel._cabins[0]
	for c in wheel._cabins:
		if c.global_position.y > low.global_position.y:
			low = c
	p.global_position = low.global_position - Vector2(0, 4)
	p.velocity = Vector2.ZERO
	var top := INF
	for i in 60 * 13:
		await frames(1)
		_axis(clampf((low.global_position.x - p.global_position.x) / 60.0, -1.0, 1.0))
		top = minf(top, p.global_position.y)
		if low.position.y < FerrisWheel.HUB.y + FerrisWheel.DECK - FerrisWheel.RADIUS + 12.0:
			_axis(0)
			await _leap_for(p, 3)
			break
	_axis(0)
	check(top < 7.2 * 64, "roda-gigante leva ao alto")
	check(Game.has_soda(3), "B: um pulo do alto da roda alcança")
	# ?: pulo no meio da montanha-russa
	await frames(100)
	p.global_position = cart.position - Vector2(0, 4)
	p.velocity = Vector2.ZERO
	var jumped := false
	for i in 60 * 7:
		await frames(1)
		_axis(clampf((cart.position.x - p.global_position.x) / 40.0, -1.0, 1.0) if p.is_on_floor() else 1.0)
		if not jumped and p.global_position.x > 146.5 * 64 - 175.0:
			jumped = true
			Input.action_press("jump")
		if cart._x >= Coaster.LENGTH:
			break
	Input.action_release("jump")
	_axis(0)
	await frames(30)
	check(Game.has_soda(4), "?: um pulo do carrinho alcança")
	check(p.is_on_floor() and p.global_position.x > 149 * 64, "e ela cai de volta no carrinho")
	check(Game.soda_count() == 10 and _main.hud._sodas[4].modulate == Color.WHITE, "os cinco aparecem na barra")
	# final bom
	Game.save()
	Game.load_save()
	check(Game.sodas == 1023 and Game.phase == 1, "refris e fase ficam no save")
	Game.phase = 2
	Game.checkpoint = -1
	_main.start_level()
	lv = _main.level
	p = lv.player
	p.god = true
	# fase 3: cama elástica nos cantos, pulo das placas no resto
	for spot: Array in [[0, Vector2(3.5, 11)], [1, Vector2(32.5, 11)], [2, Vector2(10.5, 8)], [3, Vector2(25.5, 8)], [4, Vector2(18.5, 5)]]:
		lv.arena._t = 99.0
		p.global_position = (spot[1] as Vector2) * 64 - Vector2(0, 4)
		p.velocity = Vector2.ZERO
		if spot[0] < 2:
			await frames(80)
		else:
			await _leap_for(p, 0)
		check(Game.has_soda(spot[0]), "fase 3, %s: alcançável" % Game.SODAS[spot[0]])
	check(Game.soda_count() == 15 and Game.missing_sodas().size() == 1, "quinze até a fase 3")
	lv.arena._enter_witch()
	await _skip_talk()
	lv.boss.begin()
	lv.boss.die()
	await frames(160)
	check(lv.arena.freed and absf(lv.boyfriend.position.y - 14 * 64) < 2.0, "a gaiola desce e abre")
	p.global_position = lv.boyfriend.position - Vector2(80, 0)
	await frames(10)
	check(await _to_portal(), "a sogra leva o namorado e deixa um portal")
	check(not Game.home and Game.phase == 2, "ainda não é o fim")
	await _walk_portal()
	await frames(80)
	await _skip_talk()
	check(Game.phase == 3 and _main.level.theme == "shopping", "o portal leva ao shopping")
	lv = _main.level
	p = lv.player
	p.god = true
	_clear_foes(lv)
	for spot: Array in [[0, 38.3, 11], [4, 205.4, 9], [2, 170.6, 8]]:
		p.global_position = Vector2(spot[1] * 64, spot[2] * 64 - 2)
		p.velocity = Vector2.ZERO
		await _leap_for(p, spot[0])
		check(Game.has_soda(spot[0]), "fase 4, %s: um pulo alcança" % Game.SODAS[spot[0]])
	p.global_position = Vector2(127.5 * 64, 14 * 64)
	p.velocity = Vector2.ZERO
	Input.action_press("down")
	_axis(1)
	await frames(60)
	_axis(0)
	Input.action_release("down")
	check(Game.has_soda(1), "fase 4, M: no corredor de serviço")
	var ride: Gondola
	for c in lv.get_children():
		if c is Gondola:
			ride = c
	for i in 60 * 14:
		await frames(1)
		if absf(ride.position.x - 186.4 * 64) < 4.0:
			break
	p.global_position = ride.position
	p.velocity = Vector2.ZERO
	await _leap_for(p, 3)
	check(Game.has_soda(3), "fase 4, B: um pulo do andaime alcança")
	check(Game.soda_count() == 20 and Game.missing_sodas().is_empty(), "vinte no total")
	await _end_mall()
	await _walk_portal()
	await frames(200)
	check(_main._mode == "end" and _main._scene is Cutscene and _main.hud._menu.get_child_count() > 0, "os vinte levam ao final bom")
	check(Game.sodas == (1 << 20) - 1 and Game.home and Game.phase == 0 and Game.best_time > 0.0 and Game.finished, "final bom guarda os refris para dar em casa")
	# desmaio
	Game.new_run()
	Game.phase = 1
	Game.checkpoint = 1
	Game.sodas = 5
	Game.deaths = 4
	Game.lives = 1
	await _faint_now()
	check(_main._mode == "over" and _main._scene is Faint, "sem vidas, ela desmaia na cena")
	var saved := Game.decode(Game._read(Game.SAVE_PATH))
	check(saved.phase == 0 and saved.sodas == 0 and saved.checkpoint == -1, "fechar o jogo no game over não salva a pele dela")
	var f: Faint = _main._scene
	f.chance = 0.0
	await frames(170)
	check(_main.hud._menu.get_child_count() > 0, "menu do game over aparece")
	for i in 7: # Espaço por reflexo
		_main._on_choice(["give_up", "insist"][i % 2])
		await frames(2)
	check(_main._scene == f and _main._mode == "over", "desistir pede confirmação")
	_main._on_choice("insist")
	# arrastar pela mão: o corpo vem junto, inteiro, e não gasta estrela
	var hand := f._origin + f.pos[Faint.HAND_L] * f._zoom
	var hip := f.pos[Faint.HIP]
	_mouse(hand, true)
	await frames(1)
	for i in 50:
		_point(hand + Vector2(i * 6.0, -i * 5.0))
		await frames(1)
	_mouse(hand + Vector2(300, -250), false)
	await frames(5)
	check(f.pos[Faint.HIP].distance_to(hip) > 40.0 and f.stars == Faint.TRIES, "arrastar puxa o corpo e não gasta estrela")
	var stretch := 0.0
	for b: Array in f._bones:
		stretch = maxf(stretch, absf(f.pos[b[0]].distance_to(f.pos[b[1]]) / f._len(b[0], b[1]) - 1.0))
	check(stretch < 0.12, "ossos não esticam (%.3f)" % stretch)
	await frames(200)
	var still := f.pos.duplicate()
	await frames(20)
	check(still[0].distance_to(f.pos[0]) < 0.5, "depois ela fica parada")
	# clicar gasta estrela
	for i in Faint.TRIES:
		var at := f._origin + f.pos[Faint.HIP] * f._zoom
		_mouse(at, true)
		await frames(3)
		_mouse(at, false)
		await frames(20)
		if i == 0:
			check(f.stars == Faint.TRIES - 1, "clique gasta uma estrela")
	await frames(330)
	check(_main._mode == "end" and _main._scene is Cutscene and _main.hud._menu.get_child_count() > 0, "sem estrelas, final ruim")
	check(Game.sodas == 0 and Game.lives == 3 and Game.phase == 0, "final ruim perde os refris")
	# segunda chance
	Game.phase = 1
	Game.checkpoint = 1
	Game.sodas = 5
	Game.lives = 1
	await _faint_now()
	f = _main._scene
	f.chance = 1.0
	await frames(170)
	f.poke()
	await frames(6)
	check(_main.hud._menu.get_child_count() == 0, "acordando, o menu sai da frente")
	await frames(260)
	check(_main._mode == "play" and Game.phase == 1 and Game.checkpoint == 1 and Game.sodas == 5 and Game.lives == 1, "segunda chance devolve o progresso com uma vida")
	check(_main.level.player.global_position.distance_to(_main.level.checkpoints[1]) < 20.0 and _main.level.player.hp == 5, "de pé no último poste")
	# a chance é pequena mesmo
	var won := 0
	for i in 20000:
		won += 1 if randf() < Faint.CHANCE else 0
	check(won > 1300 and won < 1900, "chance por clique perto de 8%")
	Game.sodas = 0
	Game.new_run()


## Ondas, moedas, gatinhos e as regras da bruxa.
func _waves() -> void:
	Game.sodas = 0
	Game.new_run()
	Game.phase = 2
	_main.start_level()
	var lv: Level = _main.level
	var a := lv.arena
	var p := lv.player
	await frames(5)
	check(a.coins == Arena.START and _main.hud._shop.visible and _main.hud._coins.text == str(Arena.START), "começa com moedas e cartas na tela")
	await tap("call_2")
	check(lv.allies.is_empty() and a.coins == Arena.START, "sem moeda, sem gatinho")
	await tap("call_0")
	check(lv.allies.size() == 1 and a.coins == 0, "tecla 1 chama o do garfo e cobra")
	a.release("rato")
	var rat := a.foes[0] as Rat
	rat.global_position = p.global_position + Vector2(420, 0)
	for i in 60 * 12:
		await frames(1)
		p._inv = 1.0
		if not is_instance_valid(rat) or not rat.alive:
			break
	check(not is_instance_valid(rat) or not rat.alive, "gatinho derrota o rato sozinho")
	var coin: Array = a._pool.filter(func(c: Node2D) -> bool: return c.visible)
	check(coin.size() == 1 or a.coins == 1, "rato derrotado solta moeda")
	if coin.size() == 1:
		p.global_position.x = (coin[0] as Node2D).global_position.x
	await frames(90)
	check(a.coins == 1, "moeda corre para o bolso")
	a.earn(60)
	for i in 9:
		a.summon(i % 3)
	check(lv.allies.size() == Arena.TEAM, "time tem limite")
	# toque: segundo dedo na carta, com o primeiro na alavanca
	for x in lv.allies.duplicate():
		x.nap()
	_main.hud.touch.visible = true
	await frames(2)
	var purse := a.coins
	_finger(0, Vector2(150, 560), true)
	await frames(2)
	_finger(1, _main.hud._cards[0].get_global_rect().get_center(), true)
	await frames(2)
	check(lv.allies.size() == 1 and a.coins == purse - 3 and _main.hud.touch._stick == 0, "segundo dedo na carta chama um gatinho só")
	_finger(1, Vector2.ZERO, false)
	_finger(0, Vector2(150, 560), false)
	_main.hud.touch.visible = false
	for k in 6:
		a.summon(k % 3)
	# pombo e lixeira só com os gatinhos
	p.god = true
	a.release("lixeira")
	a.release("pombo")
	await frames(60 * 16)
	check(a.foes.filter(func(e: Variant) -> bool: return is_instance_valid(e) and e is Trashcan and e.alive).is_empty(), "time derrota a lixeira")
	# morrer recomeça na mesma onda
	Game.checkpoint = 2
	p.god = false
	p.hp = 1
	p._inv = 0.0
	p.locked = false
	p.hurt(p.global_position + Vector2(40, 0), "rato")
	await frames(190)
	check(_main.level != lv and _main.level.arena.wave == 3 and _main.level.arena.coins == Arena.START + 12, "morrer volta à mesma onda, com moedas")
	# bruxa
	Game.checkpoint = 4
	_main.start_level()
	lv = _main.level
	p = lv.player
	p.god = true
	for i in 60 * 6:
		await frames(1)
		if lv.boss != null:
			break
	check(lv.boss is Witch and _main.hud.talking, "depois das ondas, a bruxa")
	await _skip_talk()
	var w := lv.boss as Witch
	await frames(3)
	var hp := w.hp
	w.take_hit(Vector2.RIGHT, 2)
	check(w.hp == hp and w.guarded(), "de frente, a barreira segura")
	for i in 60 * 8:
		await frames(1)
		if lv._pool.any(func(q: Projectile) -> bool: return q.active and q.kind == "glitter"):
			break
	var ball: Projectile = lv._pool.filter(func(q: Projectile) -> bool: return q.active and q.kind == "glitter")[0]
	ball.take_hit(Vector2.RIGHT)
	await frames(60)
	check(w.hp == hp - 3, "glitter devolvido fura a barreira")
	w._ammo = 0
	for i in 60 * 6:
		await frames(1)
		if w._s == "back":
			break
	check(w._s == "back" and w.sprite.animation == &"back" and w.harmless(), "sem munição, vira de costas")
	hp = w.hp
	w.take_hit(Vector2.RIGHT, 2)
	check(w.hp == hp - 2, "de costas, apanha")
	var x := w.global_position.x
	await frames(320)
	check(w._ammo > 0 and absf(w.global_position.x - x) > 100.0, "recarrega e reaparece em outro lugar")
	a = lv.arena
	a.earn(20)
	a.summon(0)
	a.summon(1)
	w._charm_cd = 0.0
	w._ammo = 4
	for i in 60 * 6:
		await frames(1)
		if lv.allies.any(func(c: Ally) -> bool: return c._charm > 0.0):
			break
	check(lv.allies.any(func(c: Ally) -> bool: return c._charm > 0.0), "feitiço distrai os gatinhos")
	w._s = "back"
	w.take_hit(Vector2.RIGHT, 99)
	check(not w.alive, "bruxa derrotada")
	Game.sodas = 5
	var old := "{\"music\":true,\"sfx\":true,\"checkpoint\":1,\"deaths\":2,\"time\":3,\"best\":4,\"phase\":1,\"sodas\":21}"
	var d := Game.decode(JSON.stringify({"version": 1, "body": old, "sha256": old.sha256_text()}))
	check(d.sodas == (1 | 1 << 7 | 1 << 9) and d.phase == 1 and d.best == 0.0, "save anterior leva os refris para as fases certas")
	Game.sodas = 0
	Game.new_run()


## Robô joga a fase 3 inteira, chamando gatinhos.
func _survive() -> void:
	Game.sodas = 0
	Game.new_run()
	Game.phase = 2
	_main.start_level(true)
	await _skip_talk()
	var lv: Level = _main.level
	var a := lv.arena
	var p := lv.player
	p.god = true
	var hits := [0]
	p.changed.connect(func() -> void: hits[0] += 1 if p._inv > 1.19 else 0)
	var called := 0
	var log := []
	var last := -1
	var t := 0
	var beaten := false
	while t < 60 * 170 and not Game.home:
		beaten = beaten or (is_instance_valid(lv) and lv.boss != null and not lv.boss.alive)
		t += 1
		await frames(1)
		if _main.hud.talking:
			_main.hud.advanced.emit()
			continue
		if _main.level != lv:
			break
		if a.wave != last:
			last = a.wave
			log.append("%d:%ds" % [last, t / 60])
		if OS.get_environment("BOT") != "" and t % 60 == 0 and lv.boss != null:
			prints(t / 60, (lv.boss as Witch)._s, lv.boss.hp, (lv.boss as Witch)._ammo, lv.boss.global_position / 64, p.global_position / 64, lv.allies.size(), a.coins, a.foes.size())
		if p.locked:
			_axis(0)
			continue
		for i in [2, 1, 0]:
			if a.coins >= 6 and lv.allies.size() < 5:
				var n := lv.allies.size()
				a.summon((called + i) % 3)
				called += lv.allies.size() - n
		var f := p.global_position
		var goal: Node2D = null
		var near := INF
		for e in lv.targets:
			if e is Enemy and e.alive and not (e is Witch and e.guarded()):
				var d := absf(e.global_position.x - f.x)
				if d < near:
					near = d
					goal = e
		if goal == null and a.freed:
			goal = lv.boyfriend
			for c in lv.get_children():
				if c is Portal:
					goal = c
			near = absf(goal.global_position.x - f.x)
		for act in ["attack", "jump"]:
			Input.action_release(act)
		if goal == null: # bruxa protegida: devolve glitter
			_axis(0)
			for q in lv._pool:
				if q.active and q.kind == "glitter" and not q.friendly and q.global_position.distance_to(p.center()) < 130.0 and t % 6 == 0:
					Input.action_press("attack")
			continue
		var dx := goal.global_position.x - f.x
		var reach := 135.0 if goal is Witch else 100.0
		if goal is Portal:
			reach = 8.0
		_axis(signf(dx) if near > reach or signf(dx) != p.facing else 0.0)
		if near < reach + 20.0 and t % 21 == 0 and goal is Enemy:
			Input.action_press("attack")
		if goal is Pigeon and near < 150.0 and t % 50 == 0:
			Input.action_press("jump")
	_axis(0)
	print("      robô 3: %d s, golpes sofridos=%d, gatinhos=%d, ondas=%s" % [t / 60, hits[0], called, " ".join(log)])
	check(beaten, "bruxa derrotada")
	check(Game.phase == 3 and _main.level.theme == "shopping" and not Game.home, "o portal da bruxa leva à fase 4")


## Passa as falas e a cena do sequestro até o portal abrir.
func _to_portal() -> bool:
	for i in 900:
		await frames(1)
		if _main.hud.talking:
			_main.hud.advanced.emit()
		for c in _main.level.get_children():
			if c is Portal:
				await frames(4)
				return true
	return false


## Da fase 4 direto ao resgate.
func _end_mall() -> void:
	var lv: Level = _main.level
	var p := lv.player
	p.god = true
	p.locked = false
	p.global_position = Vector2(271 * 64, 14 * 64)
	await frames(8)
	await _skip_talk()
	await frames(4)
	lv.boss.die()
	await frames(60)
	p.global_position = lv.boyfriend.position - Vector2(90, 0)
	await _to_portal()


## Peças do shopping e golpes da sogra.
func _mall() -> void:
	Game.sodas = 0
	Game.new_run()
	Game.phase = 3
	_main.start_level()
	var lv: Level = _main.level
	var p := lv.player
	check(lv._sodas.size() == 5 and lv.boss is Mother and lv.checkpoints.size() == 5, "shopping: 5 refris, 5 postes e a sogra")
	_clear_foes(lv)
	# manequim
	var m := Mannequin.new()
	lv._enemy(m, Vector2(60, 14) * 64)
	p.global_position = Vector2(55, 14) * 64
	p.facing = 1.0
	await frames(90)
	check(absf(m.position.x - 60 * 64) < 1.0 and m.harmless(), "manequim encarado fica parado")
	p.facing = -1.0
	await frames(70)
	check(m.position.x < 58.5 * 64, "de costas, ele vem")
	p.facing = 1.0
	await frames(2)
	var at := m.position.x
	await frames(60)
	check(absf(m.position.x - at) < 1.0, "virou, congelou")
	p.facing = -1.0
	var hp := p.hp
	await frames(120)
	check(p.hp < hp, "e pega quem não olha")
	m.die()
	# escadas rolantes
	await _rest_at(p, Vector2(31.5 * 64, 14 * 64 - 170))
	var x0 := p.global_position.x
	await frames(40)
	check(p.global_position.x > x0 + 40.0, "escada a favor leva para cima (%d px)" % (p.global_position.x - x0))
	await _rest_at(p, Vector2(145.5 * 64, 14 * 64 - 190))
	x0 = p.global_position.x
	await frames(40)
	check(p.global_position.x < x0 - 40.0, "escada contra leva para baixo (%d px)" % (p.global_position.x - x0))
	x0 = p.global_position.x
	_axis(1)
	await frames(40)
	_axis(0)
	check(p.global_position.x > x0 + 40.0, "correndo, ela vence a escada")
	# cera
	var slid: Array[float] = []
	for x: float in [52.0, 86.0]:
		await _rest_at(p, Vector2(x * 64, 14 * 64 - 2))
		p.velocity.x = 335.0
		x0 = p.global_position.x
		await frames(50)
		slid.append(p.global_position.x - x0)
	check(slid[1] > slid[0] * 4.0 and slid[1] < 5.0 * 64, "na cera ela escorrega (%d contra %d px)" % [slid[1], slid[0]])
	# carrinho
	p._inv = 0.0
	p.hp = 5
	await _rest_at(p, Vector2(150.5 * 64, 11 * 64 - 2))
	var cart: Prop
	for i in 60 * 5:
		await frames(1)
		for o in lv.props:
			if o.kind == "carro":
				cart = o
		if cart != null:
			break
	check(cart != null, "a baia solta carrinho")
	for i in 60 * 7:
		await frames(1)
		if p.hp < 5:
			break
	check(p.hp == 4 and p.rag.active, "o carrinho desce as escadas e atropela")
	await frames(60)
	cart = lv.spawn("carro", p.global_position + Vector2(200, -40), Vector2(-300, 0))
	cart.take_hit(Vector2.RIGHT)
	check(cart.linear_velocity.x > 300.0 and cart.friendly, "a bolsada devolve o carrinho")
	cart.remove()
	# sogra
	p.hp = 5
	p.wake()
	p.global_position = Vector2(271 * 64, 14 * 64)
	await frames(8)
	await _skip_talk()
	await frames(4)
	var b := lv.boss as Mother
	check(lv._fight and b._s != "wait", "a luta com a sogra começa")
	p.god = false
	for high: bool in [false, true]:
		for dodge: bool in [false, true]:
			b._calm(99.0)
			b.position.x = 283.0 * 64
			p.hp = 5
			p._inv = 0.0
			await _rest_at(p, Vector2(277 * 64, 14 * 64 - 2))
			b.face(-1)
			b.slippers = 1
			lv.shoot(b.position + Vector2(-60, -100.0 if high else -34.0), Vector2(-Projectile.SLIPPER, 0), "chinelo")
			if dodge and high:
				Input.action_press("down")
			for i in 200:
				await frames(1)
				if dodge and not high: # pula na ida e na volta
					for q in lv._pool:
						if q.active and absf(q.global_position.x - p.global_position.x) < 150.0 and p.is_on_floor() and (p.global_position.x - q.global_position.x) * q.vel.x > 0.0:
							Input.action_press("jump")
						elif p.velocity.y > 0.0:
							Input.action_release("jump")
				if b.slippers == 0:
					break
			Input.action_release("down")
			Input.action_release("jump")
			check((p.hp == 5) == dodge, "chinelo %s: %s" % ["alto" if high else "baixo", "dá para desviar" if dodge else "acerta quem fica parada"])
			check(b.slippers == 0, "e volta para a mão")
	b._calm(99.0)
	hp = b.hp
	b.slippers = 1
	lv.shoot(b.position + Vector2(-200, -40), Vector2(-300, 0), "chinelo")
	for q in lv._pool:
		if q.active and q.kind == "chinelo":
			q.take_hit(Vector2.RIGHT)
			break
	await frames(60)
	check(b.hp == hp - 3 and b._s == "dizzy" and b.slippers == 0, "chinelo devolvido dói e deixa tonta")
	for low: bool in [false, true]:
		b.position.x = 283.0 * 64
		p.hp = 5
		p._inv = 0.0
		await _rest_at(p, Vector2(278 * 64, 14 * 64 - 2))
		b.face(-1)
		if low:
			Input.action_press("down")
			await frames(10)
		b.sprite.play("inhale")
		b._to("inhale", 0.05)
		await frames(100)
		Input.action_release("down")
		check((p.hp == 5) == low, "bronca %s" % ("passa por cima do espacate" if low else "acerta quem está em pé"))
	b.position.x = 283.0 * 64
	await _rest_at(p, Vector2(272 * 64, 14 * 64 - 2))
	p.god = true
	b.face(-1)
	b._to("swing", 0.05)
	await frames(60 * 2 + 20)
	check(b._s == "dizzy" and b.harmless(), "a bolsada giratória termina em tontura")
	b.hp = 10
	b._rain = 0.0
	b._to("idle", 0.0)
	var pots := 0
	for i in 110:
		await frames(1)
		pots = maxi(pots, lv._pool.filter(func(q: Projectile) -> bool: return q.active and q.kind == "marmita").size())
	check(pots >= 2, "com raiva, chove marmita (%d no ar)" % pots)
	for i in 60 * 40: # luta solta: nada trava, ninguém sai da arena
		await frames(1)
		if b.position.x < b.left or b.position.x > b.right or b.position.y > b._floor + 1.0:
			check(false, "a sogra saiu da arena")
			break
	check(b.alive and b.slippers <= 2, "quarenta segundos de luta sem travar")
	b.take_hit(Vector2.RIGHT, 50)
	await frames(30)
	check(not b.alive and b.sprite.animation == "cry" and not lv._fight, "derrotada, ela senta e chora")
	check(Engine.time_scale == 1.0 or lv._stopping, "a câmera lenta do golpe final acaba")
	# save
	var was := Game.friends
	Game.friends = 1 << Pantry.MOTHER
	Game.mother = false
	check(Game.decode(Game.encode()).friends == 0, "sogra sem as pazes não entra na festa pelo save")
	Game.mother = true
	check(Game.decode(Game.encode()).friends == 1 << Pantry.MOTHER and Game.decode(Game.encode()).mother, "com as pazes, sim")
	Game.friends = was
	Game.mother = false
	Game.new_run()


func _rest_at(p: Player, at: Vector2) -> void:
	_axis(0)
	if p.rag.active:
		p._stand_up()
	p._hurt = 0.0
	p.global_position = at
	p.velocity = Vector2.ZERO
	p.reset_physics_interpolation()
	await frames(14)


func _walk_portal() -> void:
	await frames(60)
	for c in _main.level.get_children():
		if c is Portal:
			_main.level.player.global_position = c.global_position
	await frames(20)


func _press(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)
	await frames(2)


## Bruxa caída, smash, portal, casa, visitas, cozinha, decoração e quarto.
func _house() -> void:
	Game.sodas = 1 | 1 << 5 | 1 << 13 # dois D e um B
	Game.new_run()
	Game.phase = 2
	Game.checkpoint = 4
	_main.start_level()
	var lv: Level = _main.level
	var p := lv.player
	p.god = true
	p.global_position.x = 5.0 * 64
	lv.arena.coins = 12
	lv.arena._enter_witch()
	await _skip_talk()
	lv.boss.begin()
	lv.boss.die()
	await frames(4)
	var down: Fallen
	for c in lv.get_children():
		if c is Fallen:
			down = c
	check(down != null and not lv.boss.visible, "bruxa vira boneca de pano")
	await frames(300)
	var ground := true
	for i in down.doll.pos.size():
		ground = ground and down.doll.pos[i].y <= Fallen.FLOOR_Y + 1.0
	check(ground and down.doll.asleep and down.hit_rect().size.y < 190.0, "cai deitada e para (altura %d)" % down.hit_rect().size.y)
	var bend := 0.0
	for b: Array in down.doll._bones:
		bend = maxf(bend, absf(down.doll.pos[b[0]].distance_to(down.doll.pos[b[1]]) / down.doll.gap(b[0], b[1]) - 1.0))
	check(bend < 0.15, "ossos da bruxa não esticam (%.3f)" % bend)
	down.take_hit(Vector2.RIGHT)
	check(not down.doll.asleep, "bolsada mexe o corpo")
	await frames(200)
	var paw2 := down._joint(Puppet.HAND_L)
	p.global_position = Vector2(paw2.x - 50.0, 14 * 64)
	await frames(5)
	p.hands.aim_override = down._joint(Puppet.HAND_L)
	Input.action_press("hand_r")
	await frames(20)
	var pulled := down.doll.grab
	p.hands.aim_override = p.global_position + Vector2(40, -160)
	await frames(25)
	check(pulled >= 0 and down._joint(pulled).y < 14 * 64 - 70.0, "a mão puxa a bruxa caída (parte %d)" % pulled)
	Input.action_release("hand_r")
	await frames(3)
	check(down.doll.grab == -1, "e solta")
	p.hands.aim_override = Vector2.INF
	await frames(60)
	p.global_position = Vector2(down.middle().x - 60.0, 14 * 64)
	await frames(5)
	await _press("heal")
	check(_main._scene is Smash and _main._mode == "mini" and not lv.visible, "perto dela, E abre o smash")
	var s: Smash = _main._scene
	await frames(20)
	var hand := s.to_screen(s.doll.pos[Puppet.HAND_R])
	_mouse(hand, true)
	await frames(3)
	_mouse(hand, false)
	await frames(20)
	check(s.sense >= 1.0, "toque bate")
	var weak := s.sense
	_main._on_choice("mini:taco")
	await frames(30)
	check(s.sense >= weak + 3.0, "taco bate mais forte")
	for i in 60:
		_main._on_choice("mini:taco")
		await frames(12)
		if s._awake >= 0.0:
			break
	check(s._awake >= 0.0 and Game.witch_sorry, "de tanto apanhar, acorda e pede desculpas")
	await frames(330)
	check(_main._mode == "play" and lv.visible and not is_instance_valid(down), "a luta volta e ela foi embora")
	p.global_position = lv.boyfriend.position - Vector2(80, 0)
	await frames(10)
	check(await _to_portal() and not p.locked, "dá para andar até o portal")
	var purse := Game.purse
	await _walk_portal()
	await frames(80)
	await _skip_talk()
	await _end_mall()
	await _walk_portal()
	await frames(80)
	await _skip_talk()
	lv = _main.level
	var h := lv.home
	p = lv.player
	check(h != null and Game.home and Game.purse == purse + 12, "o portal leva para casa com as moedas")
	# telefone
	p.global_position = Vector2(4.4, 14) * 64
	await frames(5)
	check(h.near.get("id") == "fone", "telefone ao alcance")
	await _press("heal")
	check(_main._mode == "menu" and p.locked and _main.hud._menu.get_child_count() > 0, "telefone abre a agenda")
	_main._on_choice("fone:%d" % Pantry.WITCH)
	await frames(5)
	check(h.guests.size() == 1 and _main._mode == "play" and not p.locked, "a bruxa vem visitar")
	Game.mother = false
	_main._mode = "menu"
	_main._on_choice("fone:%d" % Pantry.MOTHER)
	check(h.guests.size() == 1, "sem as pazes, a sogra não atende")
	Game.mother = true
	for i in 7:
		if i != Pantry.WITCH:
			_main._mode = "menu"
			_main._on_choice("fone:%d" % i)
	check(h.guests.size() == Pantry.PARTY, "casa tem lotação")
	_main._close_home_menu()
	await frames(120)
	# comida
	var g := h.guests[0]
	g.ask(2)
	check(h.cook(2), "cozinha entrega o prato")
	g._goal = 12.0 * 64
	g.position.x = 12.0 * 64
	g._wait = 99.0
	for o in h.guests:
		if o != g:
			o.position.x = 22.0 * 64
			o._goal = o.position.x
	p.global_position = Vector2(12, 14) * 64
	await frames(5)
	purse = Game.purse
	await _press("heal")
	check(h.carrying == -1 and Game.purse == purse + 4 and g.wants < 0, "acertar o pedido dá gorjeta")
	# decoração
	Game.purse = 20
	check(h.decorate(0, 1) and Game.purse == 12 and Game.decor[0] == 1, "sofá comprado")
	check(h.decorate(1, 1) and Game.purse == 12, "de novo é de graça")
	check(not h.decorate(5, 2) and not h.decorate(0, Pantry.COAT), "planta não vai na parede, casaco só com dengo")
	check(h.decorate(5, Pantry.HAT), "chapéu da bruxa vira troféu")
	# encontro: abraço, beijo e giro, com ela e com ele
	for as_him: bool in [false, true]:
		h.boyfriend.position = Vector2(12, 14) * 64
		p.global_position = Vector2(12, 14) * 64 - Vector2(100, 0)
		await frames(20)
		if as_him:
			await _press("trocar")
			await frames(20)
		check(not _main.hud.touch.off["amor"], "perto, aparece o botão AMOR")
		await _press("amor")
		check(h.couple != null and not p.visible and not h.him().visible and p.locked, "abraço junta os dois")
		var seen := {}
		await _press("amor")
		for i in 360:
			await frames(1)
			if h.couple == null:
				break
			seen[h.couple.stage] = true
		check(seen.size() == 3 and h.couple == null, "abraço, beijo e giro")
		check(p.visible and not p.locked and h.him().visible and absf(p.global_position.x - h.him().global_position.x) < 90.0, "depois voltam lado a lado")
		await _press("amor")
		await _press("jump")
		await frames(2)
		check(h.couple == null and not p.locked, "pulo solta o abraço")
		await frames(60)
		if as_him:
			h.buddy.global_position = Vector2(20, 14) * 64
			await frames(5)
			await _press("trocar")
	h.boyfriend.position = Vector2(8.6, 8) * 64
	await frames(5)
	check(h.couple == null and _main.hud.touch.off["amor"], "longe, sem abraço")
	# visitas: comentam o beijo, voam com a bolsada, derrubam as outras e caem tontas
	check(Guest.OUCH.size() == Pantry.FRIENDS.size() and Guest.KISS.size() == Pantry.FRIENDS.size() and h.guests.size() > 1, "toda visita tem fala de tapa e de beijo")
	h.boyfriend.position = Vector2(12, 14) * 64
	p.global_position = h.boyfriend.position - Vector2(100, 0)
	await frames(20)
	await _press("amor")
	var jumped := {}
	for i in 330:
		await frames(1)
		for o in h.guests:
			if o._hop < 0.0:
				jumped[o] = true
	check(jumped.size() == h.guests.size(), "todas reagem ao beijo (%d de %d)" % [jumped.size(), h.guests.size()])
	h.boyfriend.position = Vector2(8.6, 8) * 64
	var g0 := h.guests[0]
	var g1 := h.guests[1]
	for o in h.guests:
		o.position.x = 26.0 * 64
		o._goal = o.position.x
		o._wait = 99.0
	g0.position.x = 12.0 * 64
	g1.position.x = 13.6 * 64
	g0._goal = g0.position.x
	g1._goal = g1.position.x
	p.global_position = Vector2(12.0 * 64 - 70.0, 14 * 64)
	p.facing = 1.0
	await frames(10)
	await _press("attack")
	var flew := false
	var domino := false
	for i in 60:
		await frames(1)
		flew = flew or (g0._hop < -20.0 and absf(g0._turn) > 0.3)
		domino = domino or g1._hop < 0.0
	check(flew and g0.position.x > 12.5 * 64, "bolsada faz a visita voar girando")
	check(domino and g1._hits == 0, "e ela derruba quem está perto")
	await frames(120)
	for i in Guest.KNOCKOUT:
		g0.take_hit(Vector2.RIGHT)
		await frames(12)
	await frames(70)
	check(g0.dizzy > 0.0 and g0._stars[0].visible and absf(absf(g0._turn) - PI / 2.0) < 0.1, "três seguidas: cai tonta, com estrelas")
	await frames(200)
	check(g0.dizzy <= 0.0 and absf(g0._turn) < 0.05 and g0._hop == 0.0 and not g0._stars[0].visible, "e levanta sozinha")
	# revide: cada tipo acerta, empurra e não tira vida; o dash e a distância salvam
	var hp0 := p.hp
	var real := g0.who
	for o in h.guests:
		o.position.x = 26.0 * 64
		o._goal = o.position.x
		o._wait = 999.0
		o._foe = null
	for as_him: bool in [false, true]:
		if as_him:
			h.boyfriend.position = Vector2(12, 14) * 64
			await _press("trocar")
			p.global_position = Vector2(4, 14) * 64
		for kind in Pantry.FRIENDS.size():
			var foe := h.actor()
			var o := Guest.new()
			o.level = lv
			o.home = h
			o.who = kind
			o.position = Vector2(14.5, 14) * 64
			h.add_child(o)
			foe.global_position = Vector2(12, 14) * 64
			foe.velocity = Vector2.ZERO
			p._inv = 0.0
			if as_him:
				h.buddy._safe = 0.0
				if h.buddy.limp:
					h.buddy._go_limp(false)
			elif p.rag.active:
				p._stand_up()
			await frames(2)
			o.take_hit(Vector2.RIGHT)
			var pushed := false
			var facing_foe := true
			for i in 260:
				await frames(1)
				if o._act > 0.0:
					facing_foe = o._sprite.flip_h == (foe.global_position.x < o.global_position.x)
				if foe.global_position.x < 11.8 * 64:
					pushed = true
					break
			check(pushed and facing_foe, "%s revida %s" % [Pantry.FRIENDS[kind].name, "nele" if as_him else "nela"])
			o.leave()
			await frames(50)
		if as_him:
			await _press("trocar")
			h.boyfriend.position = Vector2(8.6, 8) * 64
	if p.rag.active:
		p._stand_up()
	p._inv = 0.0
	p.global_position = Vector2(12, 14) * 64
	p.facing = 1.0
	await frames(40)
	p._inv = 0.0
	await _press("dash")
	check(not h.struck(Rect2(p.global_position - Vector2(60, 120), Vector2(120, 120)), p.global_position, false), "dash desvia do revide")
	await frames(40)
	g0.position.x = p.global_position.x + 260.0
	g0._goal = g0.position.x
	g0._foe = null
	var bruise := g0._bruise
	lv.shoot(p.global_position + Vector2(70, -60), Vector2.ZERO, "glitter")
	for t in lv.targets.duplicate():
		if t is Projectile:
			t.take_hit(Vector2.RIGHT)
	await frames(50)
	check(g0._bruise > bruise, "glitter rebatido volta na visita")
	await frames(60)
	g0._foe = null
	check(p.hp == hp0 and not p.dead, "revide não tira vida")
	if p.rag.active:
		p._stand_up()
	# apanhou demais: desmaia; comida ou sacudida acorda
	g0.position.x = 14.0 * 64
	g0._goal = g0.position.x
	p.global_position = Vector2(20, 14) * 64
	for cure: String in ["comida", "sacudida", "tempo"]:
		for i in int(Guest.FAINT) + 1:
			g0.take_hit(Vector2.RIGHT if i % 2 else Vector2.LEFT)
			await frames(6)
		await frames(60)
		check(g0.out and g0.dizzy > 5.0 and g0._foe == null and not g0._stars[0].visible, "apanhou muito: desmaia")
		await frames(200)
		check(g0.out, "e continua apagada depois do tempo de tonta")
		match cure:
			"comida":
				g0.feed(0)
			"sacudida":
				g0.lift()
				await frames(100)
				g0.lifted = false
			"tempo":
				await frames(700)
		await frames(60)
		check(not g0.out and g0.dizzy <= 0.0 and g0._hop == 0.0, "acorda com " + cure)
	check(g0.who == real, "a visita é a mesma")
	for o in h.guests:
		check(o.position.x > 64.0 and o.position.x < (lv.width - 1) * 64.0, "visita dentro da casa")
	# mãos dela na bruxa: tapa, cafuné, levantar; no mouse e no dedo
	var w := h.guests[0]
	for o in h.guests:
		o._wait = 99.0
		o._goal = 24.0 * 64 if o != w else 15.0 * 64
		o.position.x = o._goal
	p.global_position = Vector2(14, 14) * 64
	await frames(20)
	check(w.who == Pantry.WITCH, "a bruxa está em casa")
	p.hands.aim_override = w.global_position - Vector2(0, 70)
	Input.action_press("hand_r")
	await frames(3)
	Input.action_release("hand_r")
	var hopped := false
	for i in 14:
		await frames(1)
		hopped = hopped or w._hop < 0.0
	check(hopped, "tapa dela faz a bruxa pular")
	check(w._foe == p, "e ela promete troco")
	w._foe = null
	await frames(60)
	for by_finger: bool in [false, true]:
		w.position.x = 15.0 * 64
		w._goal = w.position.x
		w._wait = 99.0
		var hold := func(at: Vector2) -> void:
			if by_finger:
				Game.finger = lv.get_canvas_transform() * at
			else:
				p.hands.aim_override = at
		p.hands.aim_override = Vector2.INF
		Game.touch = by_finger
		var spot := w.global_position - Vector2(0, 70)
		await frames(40)
		if by_finger:
			_main.hud.touch.visible = true
			_main.hud.touch._press(3, lv.get_canvas_transform() * spot)
			check(_main.hud.touch._arm == 3, "dedo perto dela vira mão, não alavanca")
		else:
			hold.call(spot)
			Input.action_press("hand_r")
		await frames(25)
		check(w.lifted, "segurar agarra a bruxa (%s)" % ("dedo" if by_finger else "mouse"))
		hold.call(p.global_position + Vector2(50, -180))
		await frames(25)
		check(w._hop < -8.0, "a bruxa sai do chão (%d)" % w._hop)
		if by_finger:
			_main.hud.touch._release(3)
		else:
			Input.action_release("hand_r")
		await frames(90)
		check(not w.lifted and w._hop == 0.0, "solta, cai em pé")
	Game.touch = false
	w.position.x = 15.0 * 64
	w._wait = 99.0
	check(w.pet(w.global_position - Vector2(0, w.tall() * 0.9)) and not w.pet(w.global_position - Vector2(0, 60)), "cafuné só na cabeça")
	# jogar com ele
	p.global_position = Vector2(12, 14) * 64
	await frames(20)
	await _press("trocar")
	await frames(5)
	var b := h.buddy
	check(b != null and p.benched and lv.focus == b and not h.boyfriend.visible, "Tab troca para o namorado")
	b.global_position = Vector2(10, 14) * 64
	await frames(30)
	var x0 := b.global_position.x
	var px := p.global_position.x
	_axis(1.0)
	await frames(30)
	_axis(0)
	check(b.global_position.x > x0 + 60.0 and absf(p.global_position.x - px) < 2.0, "ele anda, ela fica parada")
	Input.action_press("jump")
	await frames(10)
	Input.action_release("jump")
	check(b.global_position.y < 14 * 64 - 40.0, "ele pula")
	await frames(70)
	check(b.is_on_floor(), "e volta ao chão")
	var bend2 := 0.0
	for bone: Array in b.doll._bones:
		bend2 = maxf(bend2, absf(b.doll.pos[bone[0]].distance_to(b.doll.pos[bone[1]]) / b.doll.gap(bone[0], bone[1]) - 1.0))
	check(bend2 < 0.1, "ossos dele não esticam (%.3f)" % bend2)
	# mãos: tapa numa visita, agarra, arremessa
	var v: Guest = h.guests[1]
	v._goal = b.global_position.x + 70.0
	v.position.x = v._goal
	v._wait = 99.0
	v._hop = 0.0
	v._vy = 0.0
	await frames(5)
	b.aim_override = v.global_position - Vector2(0, 40)
	Input.action_press("hand_r")
	await frames(3)
	Input.action_release("hand_r")
	await frames(8)
	check(v._vy != 0.0 or v._hop < 0.0, "tapa dele faz a visita pular (mão em %s)" % b.hand(1))
	await frames(60)
	check(v.global_position.x > b.global_position.x + 90.0, "e o tapa empurra a visita")
	v._foe = null
	v.position.x = b.global_position.x + 70.0
	v._goal = v.position.x
	v._wait = 99.0
	await frames(5)
	b.aim_override = v.global_position - Vector2(0, 40)
	Input.action_press("hand_l")
	await frames(25)
	check(b._held[0] == v and v.lifted, "segurar agarra a visita")
	b.aim_override = b.center() + Vector2(0, -200)
	await frames(20)
	check(v._hop < -40.0, "a visita sobe com a mão")
	Input.action_release("hand_l")
	await frames(3)
	check(not v.lifted, "soltar larga")
	await frames(80)
	check(v._hop == 0.0, "a visita cai no chão")
	# cafuné nela
	b.global_position = p.global_position + Vector2(-90, 0)
	await frames(20)
	b.aim_override = p.global_position - Vector2(0, 80)
	var hearts := lv.get_child_count()
	Input.action_press("hand_r")
	await frames(30)
	Input.action_release("hand_r")
	check(lv.get_child_count() > hearts, "segurar nela é cafuné")
	b.aim_override = Vector2.INF
	# mole
	await _press("ragdoll")
	await frames(60)
	var low := true
	for i in b.doll.pos.size():
		low = low and b.doll.pos[i].y <= Buddy.FOOT.y + 26.0
	check(b.limp and b.doll.mode == Puppet.FALL and low, "R deixa ele mole no chão")
	await _press("ragdoll")
	await frames(90)
	check(not b.limp and b.doll.pos[Puppet.TOP].distance_to(b.doll.rest[Puppet.TOP]) < 80.0, "R de novo levanta")
	# brincar com ela a partir dele
	b.global_position = p.global_position
	await frames(5)
	check(h.near.get("id") == "quarto", "perto dela, E abre a brincadeira")
	await _press("trocar")
	await frames(3)
	check(h.buddy == null and not p.benched and h.boyfriend.visible and lv.focus == null, "Tab volta para ela")
	h.boyfriend.position = Vector2(8.6, 8) * 64
	# molejo: pouso amassa
	p.global_position = Vector2(12, 11) * 64
	p.velocity = Vector2(0, 600)
	var jig: Jiggle = p._sprite.get_parent()
	var squashed := 1.0
	for i in 40:
		await frames(1)
		squashed = minf(squashed, jig.scale.y)
	check(squashed < 0.95, "pouso amassa a heroína (%.2f)" % squashed)
	Game.squash = 0.0
	p.global_position = Vector2(12, 11) * 64
	await frames(40)
	check(is_equal_approx(jig.scale.y, 1.0), "distorção zero desliga o molejo")
	Game.squash = 0.5
	# subir a escada pulando
	p.global_position = Vector2(17.5, 14) * 64
	await frames(5)
	for way: float in [0.0, -1.0, 0.0]:
		Input.action_press("jump")
		_axis(way)
		await frames(26)
		Input.action_release("jump")
		_axis(0)
		await frames(45)
		if OS.get_environment("BOT") != "":
			prints("escada", p.global_position / 64, p.locked, _main._mode)
	check(p.global_position.y < 8.2 * 64, "a escada leva ao segundo andar (y=%.1f)" % (p.global_position.y / 64))
	# quarto
	p.global_position = h.boyfriend.position
	await frames(5)
	await _press("heal")
	check(_main._scene is Cuddle, "no quarto começa o minigame")
	var c: Cuddle = _main._scene
	await frames(40)
	c._wish_t = 999.0
	c.wish = 0
	_main._on_choice("mini:carinho")
	check(c.love >= 18.0, "atender o pedido enche a barra")
	c._busy = 0.0
	var before := c.love
	_main._on_choice("mini:beijo")
	check(c.love == before, "beijo precisa do refri B")
	c._busy = 0.0
	_main._on_choice("mini:refri")
	c._busy = 0.0
	_main._on_choice("mini:refri")
	check(Game.bond == 9 and Game.next_can() == 0, "D e B abrem brincadeiras; sobra um D")
	c._busy = 0.0
	before = c.love
	_main._on_choice("mini:beijo")
	check(c.love > before, "beijo aberto")
	# corpo: tocar o tronco só faz ela desviar
	await frames(90)
	before = c.love
	var belly := c.to_screen(c.doll.pos[Puppet.HIP])
	_mouse(belly, true)
	await frames(3)
	_mouse(belly, false)
	await frames(10)
	check(c.love == before and c.doll.grab == -1, "no tronco ela desvia e não conta")
	# puxar a mão estica e volta para a pose
	var paw := c.to_screen(c.doll.pos[Puppet.HAND_R])
	_mouse(paw, true)
	for i in 30:
		_point(paw + Vector2(i * 4.0, i * 2.0))
		await frames(1)
	var far := c.doll.pos[Puppet.HAND_R].distance_to(c.doll.rest[Puppet.HAND_R])
	_mouse(paw + Vector2(120, 60), false)
	await frames(150)
	check(far > 50.0 and c.doll.pos[Puppet.HAND_R].distance_to(c.doll.rest[Puppet.HAND_R]) < 40.0, "a mão puxada volta (%d px)" % far)
	# tapinha na perna
	c._busy = 0.0
	c._same = 0
	var shin := c.to_screen(c.doll.pos[Puppet.KNEE_R].lerp(c.doll.pos[Puppet.FOOT_R], 0.1))
	before = c.love
	_mouse(shin, true)
	await frames(3)
	_mouse(shin, false)
	await frames(14)
	check(c.love > before and c._last == "perna" and not c.doll.dents.is_empty(), "tapinha na perna amassa a canela")
	await frames(120)
	# força: tapa no alto do medidor amassa e balança mais que tapa fraco
	var moved := []
	for top: bool in [false, true]:
		c._t = 0.0 if not top else PI / 3.4
		c._busy = 0.0
		c.doll.place(c.doll.rest)
		c.do("tapa")
		await frames(10)
		moved.append(c.doll.pos[Puppet.HAND_R].distance_to(c.doll.rest[Puppet.HAND_R]))
		await frames(90)
	check(moved[1] > moved[0] * 2.0, "tapa forte balança mais (%d contra %d px)" % [moved[1], moved[0]])
	var ink := func() -> float:
		var most := 0.0
		for d: Array in c.doll.dents:
			most = maxf(most, d[4])
		return most
	c._t = PI / 3.4
	c._busy = 0.0
	c.do("tapa")
	await frames(9)
	check(ink.call() > 0.9 and not c.doll.asleep, "tapa forte amassa a pele")
	await frames(200)
	check(c.doll.dents.is_empty(), "o amassado passa")
	# barras
	_main._on_choice("ajuste:squash:0")
	_main._on_choice("ajuste:sway:20")
	await frames(2)
	check(c.doll.squash == 0.0 and c.doll.sway == 1.0, "barras chegam no boneco")
	c._busy = 0.0
	c.do("tapa")
	await frames(9)
	check(c.doll.dents.is_empty(), "distorção zero não amassa")
	await frames(60)
	_main._on_choice("ajuste:squash:10")
	_main._on_choice("ajuste:sway:10")
	# virar
	c._busy = 0.0
	_main._on_choice("mini:virar")
	await frames(30)
	check(c.back_on and c.doll == c._back and c._back.visible and not c._front.visible and c.squeeze > 0.95, "vira de costas")
	c._busy = 0.0
	before = c.love
	var hip := c.to_screen(c.doll.pos[Puppet.HIP])
	_mouse(hip, true)
	await frames(3)
	_mouse(hip, false)
	await frames(10)
	check(c.love == before and c.doll.grab == -1, "de costas, no tronco ela também desvia")
	paw = c.to_screen(c.doll.pos[Puppet.HAND_R])
	c._busy = 0.0
	c._same = 0
	_mouse(paw, true)
	await frames(3)
	_mouse(paw, false)
	await frames(30)
	check(c.love > before, "de costas, toca aqui na mão vale")
	c._busy = 0.0
	c.do("comida")
	await frames(40)
	check(not c.back_on, "para comer ela vira de frente")
	Game.bond = 31
	for a: Dictionary in Cuddle.ACTS:
		c._busy = 0.0
		c._limp = 0.0
		c.do(a.id)
		await frames(20)
	await frames(260)
	check(c.doll.mode == Puppet.SPRING and c.doll.pos[Puppet.TOP].distance_to(c.doll.rest[Puppet.TOP]) < 60.0, "depois da boneca de pano, levanta")
	c.love = 99.0
	c._busy = 0.0
	var level_before := Game.love
	c.do("tapa")
	check(Game.love == level_before + 1 and Pantry.unlocked(Pantry.COAT), "barra cheia dá o casaco")
	_main._on_choice("mini:sair")
	await frames(3)
	check(_main._mode == "play" and h.level.visible, "sair volta para a casa")
	# save
	Game.wall = 2
	Game.save()
	var d := Game.decode(Game.encode())
	check(d.squash == Game.squash and d.decor == Game.decor and d.friends == Game.friends and d.owned == Game.owned and d.bond == 31 and d.wall == 2 and d.home and d.witch and d.love == Game.love and d.given == Game.given, "casa inteira no save")
	Game.decor[0] = Pantry.HAT
	Game.friends = 1023
	d = Game.decode(Game.encode())
	check(d.decor[0] == 0 and d.friends == 31, "decoração impossível e lotação são corrigidas")
	Game.decor[0] = 1
	Game.friends = 0
	# porta
	p.global_position = Vector2(1.9, 14) * 64
	await frames(5)
	await _press("heal")
	_main._on_choice("fase:1")
	await frames(3)
	await _skip_talk()
	check(Game.phase == 1 and _main.level.theme == "parque" and Game.sodas > 0, "a porta leva à fase escolhida, sem perder refris")
	Game.lose_sodas()
	Game.new_run()


func _finger(i: int, at: Vector2, down: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = i
	ev.position = at
	ev.pressed = down
	get_viewport().push_input(ev, true)


func _clear_foes(lv: Level) -> void:
	for t in lv.targets.duplicate():
		if t is Enemy and not t is Boss:
			(t as Enemy).die()


func _leap_for(p: Player, _soda: int) -> void:
	await frames(4)
	Input.action_press("jump")
	await frames(45)
	Input.action_release("jump")
	await frames(20)


func _faint_now() -> void:
	_main.start_level()
	await frames(4)
	var p: Player = _main.level.player
	p.hp = 1
	p.hurt(p.global_position + Vector2(40, 0), "rato")
	await frames(140)


func _point(at: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = at
	ev.global_position = at
	get_viewport().push_input(ev, true) # a janela sem tela é minúscula: usa a escala do jogo


func _mouse(at: Vector2, down: bool) -> void:
	_point(at)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = at
	ev.global_position = at
	get_viewport().push_input(ev, true) # a janela sem tela é minúscula: usa a escala do jogo


func _axis(x: float) -> void:
	for a: Array in [["left", -x], ["right", x]]:
		if a[1] > 0:
			Input.action_press(a[0])
		else:
			Input.action_release(a[0])
