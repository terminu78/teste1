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
	var odd := "{\"music\":true,\"sfx\":true,\"checkpoint\":9e9,\"deaths\":-5,\"time\":-1,\"best\":1e300,\"phase\":0}"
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
	check(not lv.boss.alive, "chefe derrotado")
	check(_main._mode == "end", "cena final termina no menu")
	check(not lv.boss.visible and lv.boyfriend.get_parent() == lv.boss, "sem os refris, ele vai embora com o chefe")
	check(Game.best_time > 0.0 and Game.checkpoint == -1 and Game.phase == 0, "final grava o melhor tempo")


## Refrigerantes alcançáveis, final bom, desmaio interativo, segunda chance e final ruim.
func _endings() -> void:
	Game.sodas = 0
	Game.new_run()
	_main.start_level()
	var lv: Level = _main.level
	check(lv._sodas.keys() == [0, 1] or lv._sodas.keys() == [1, 0], "fase 1 tem D e M")
	var p := lv.player
	p.god = true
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
	Game.phase = 1
	Game.checkpoint = -1
	_main.start_level()
	lv = _main.level
	p = lv.player
	p.god = true
	check(lv._sodas.size() == 3, "fase 2 tem N, B e ?")
	# N: cama elástica
	p.global_position = Vector2(38.5 * 64, 11 * 64)
	await frames(90)
	check(Game.sodas & 4 == 4, "N: a cama elástica alcança")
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
	check(Game.sodas & 8 == 8, "B: um pulo do alto da roda alcança")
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
	check(Game.sodas & 16 == 16, "?: um pulo do carrinho alcança")
	check(p.is_on_floor() and p.global_position.x > 149 * 64, "e ela cai de volta no carrinho")
	check(Game.soda_count() == 5 and _main.hud._sodas[4].modulate == Color.WHITE, "os cinco aparecem na barra")
	# final bom
	Game.save()
	Game.load_save()
	check(Game.sodas == 31 and Game.phase == 1, "refris e fase ficam no save")
	lv.boss.alive = false
	lv.boss._state = Boss.WAIT
	p.global_position = lv.boyfriend.position - Vector2(80, 0)
	await frames(10)
	await _skip_talk()
	await frames(240)
	check(_main._mode == "end" and _main._scene is Cutscene and _main.hud._menu.get_child_count() > 0, "cinco refris levam ao final bom")
	check(Game.sodas == 0 and Game.phase == 0 and Game.best_time > 0.0, "final bom recomeça a coleção")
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
