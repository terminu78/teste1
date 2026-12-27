extends Node
## Costura menu, fase, diálogos, derrota e final.

const PINK := Color("ff8fb8")
const TEAL := Color("4de3dc")
const LILAC := Color("d9a6ff")
const GOLD := Color("ffe24d")
const ROSE := Color("ff9f7a")
const DEATHS := {
	"queda": ["Ótimo. Sujei o tênis.", "Achei o térreo."],
	"espinho": ["Quem coloca espinho em telhado?", "Esse jeans era novo."],
	"rato": ["Atropelada por um rato de gravata. Perfeito.", "Ele tinha mais pressa que eu."],
	"pombo": ["Derrotada por um pombo. Ninguém precisa saber.", "Eu nem gosto de praça."],
	"lixeira": ["Fui reciclada.", "Perdi pra uma lixeira. Combina com a noite."],
	"vapor": ["Pelo menos fez uma limpeza de pele.", "Escova arruinada."],
	"chefe": ["Ele que aprenda a se soltar sozinho.", "Pior balada da minha vida."],
	"pedra": ["Pedra rolando no telhado. Claro.", "Alguém aprovou essa obra?"],
	"bola": ["Falta! Cadê o juiz?", "Nunca gostei de educação física."],
	"gato": ["Miau pra você também.", "Perdi pra um gato de faixinha."],
	"globo": ["Os anos 70 me atingiram.", "Pior balada da minha vida."],
	"demolicao": ["Demolida. Literalmente.", "Eu vi que ela ia voltar. Eu vi."],
	"piano": ["Um piano. Sério?", "Dó. Ré. Mi. Ai."],
	"glitter": ["Glitter não sai nunca. Nunca.", "Virei globo de discoteca."],
	"bruxa": ["Gata de chapéu. Que original.", "Ela nem descruzou as pernas."],
	"surpresa": ["Levei um soco de uma caixa.", "Surpresa. Que delícia."],
	"sogra": ["Apanhei da sogra. Natal vai ser ótimo.", "Ela bate com bolsa. Isso é MEU."],
	"chinelo": ["Chinelada. Voltei a ter seis anos.", "Ele VOLTA. O chinelo volta."],
	"bronca": ["Ela nem parou para respirar.", "Morri de tanto ouvir."],
	"marmita": ["Era lasanha. Estava boa.", "Doze potes. Nenhum com tampa certa."],
	"manequim": ["Ele estava ali antes?", "Perdi pra um boneco em promoção."],
	"carro": ["Atropelada na seção de congelados.", "Sempre pego o carrinho com a roda torta."],
	"onda": ["Esse grave estava alto demais.", "Pior balada da minha vida."],
}

const PHASES := [
	{"file": "res://data/fase_01.txt", "theme": "", "music": "fase"},
	{"file": "res://data/fase_02.txt", "theme": "parque", "music": "parque"},
	{"file": "res://data/fase_03.txt", "theme": "lixao", "music": "lixao"},
	{"file": "res://data/fase_04.txt", "theme": "shopping", "music": "shopping"},
]
## Sabores revelados só depois do final bom.
const FLAVORS := {"D": "Dengo", "N": "Namoro", "B": "Beijo", "?": "Mistério"}

var level: Level
var _awake: Level ## fase guardada, fora da árvore, enquanto ela sonha
var hud := Hud.new()
var _backdrop := Backdrop.new()
var _portrait: AnimatedSprite2D
var _scene: Control
var _stats := ""
var _kept := {} ## progresso que a segunda chance devolve
var _reopen := Callable() ## remonta o menu da cena quando a tela gira
var _mode := "title"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_backdrop)
	add_child(hud)
	_wire_hud()
	_fit()
	get_window().size_changed.connect(_fit)
	title()


## Celular em pé enxerga menos para os lados, em vez de encolher tudo.
func _fit() -> void:
	var w := get_window()
	var tall := w.size.y > w.size.x
	var base := Vector2i(720, 1280) if tall else Vector2i(1280, 720)
	if w.content_scale_size != base:
		w.content_scale_size = base
		if _mode == "title" and _portrait != null:
			title.call_deferred()
		elif (_scene != null or _mode == "menu") and hud._menu.get_child_count() > 0:
			_reopen.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		_on_choice({"pause": "resume", "mini": "mini:sair", "menu": "fechar"}.get(_mode, "pause"))


func _notification(what: int) -> void:
	# trocar de aba ou de app pausa o jogo
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if is_node_ready():
			_on_choice("pause")


func _wire_hud() -> void:
	hud.choice.connect(_on_choice)
	hud.summon.connect(func(i: int) -> void:
		if _mode == "play" and level != null and level.arena != null:
			level.arena.summon(i))


func title() -> void:
	_clear_level()
	_backdrop.set_theme("")
	_mode = "title"
	Sfx.music("fase")
	hud.show_status(false)
	_portrait = Sprites.make("heroina", "idle", Vector2(210, 384), 1.45)
	var view := get_viewport().get_visible_rect().size
	_portrait.position = Vector2(300 if view.x > view.y else 340, view.y - 30)
	add_child(_portrait)
	_title_menu()


func _title_menu() -> void:
	var options := [["start", "Jogar"]]
	if Game.checkpoint >= 0 or Game.phase > 0:
		options = [["continue", "Continuar"], ["start", "Nova fuga"]]
	if Game.home:
		options.insert(1 if options.size() > 1 else 0, ["home", "Ir para casa"])
	options.append_array(_sound_options())
	var note := "O namorado foi sequestrado. Outra vez."
	if Game.sodas > 0:
		note += "\nRefrigerantes: %d de %d" % [Game.soda_count(), Game.SODA_TOTAL]
	if Game.best_time > 0.0:
		note += "\nMelhor tempo: " + Game.clock(Game.best_time)
	hud.open_menu("DE NOVO, AMOR?", note, options, Rect2(0.36, 0, 0.62, 1) if get_window().size.x > get_window().size.y else Rect2(0, 0, 1, 0.66), 0.25)


func _sound_options() -> Array:
	return [["music", "Música: " + ("ligada" if Game.music_on else "desligada")], ["sfx", "Efeitos: " + ("ligados" if Game.sfx_on else "desligados")]]


func _exit_tree() -> void:
	if _awake != null:
		_awake.free()


func _pause_menu() -> void:
	var options := [["resume", "Continuar"], ["trocar", "Jogar com ela" if level.home != null and level.home.buddy != null else "Jogar com ele"]] if level.home != null else [["resume", "Continuar"]]
	options.append(["fone", "Telefone"] if level.home != null else ["wake", "Acordar"] if level.dream else ["retry", "Recomeçar a onda" if level.arena != null else "Voltar ao último poste"])
	options.append_array(_sound_options())
	options.append_array(_feel_options())
	options.append(_zoom_option())
	options.append(["title", "Menu" if level.home != null else "Desistir dele"])
	hud.open_menu("PAUSA", "Moedas: %d" % Game.purse if level.home != null else "%s   |   %d derrotas" % [Game.clock(Game.time), Game.deaths], options)


func _on_choice(id: String) -> void:
	if id.contains(":"):
		_on_home_choice(id.get_slice(":", 0), id.get_slice(":", 1), int(id.get_slice(":", 2)))
		return
	match id:
		"home":
			go_home()
		"fechar":
			_close_home_menu()
		"trocar":
			_on_choice("resume")
			if level != null and level.home != null:
				level.home.swap()
		"fone":
			if _mode == "pause":
				_on_choice("resume")
			_home_menu("fone", 0)
		"start":
			Game.new_run()
			start_level(true)
		"continue", "retry":
			start_level()
		"pause":
			if _mode == "play" and level != null and not level.player.dead:
				_mode = "pause"
				get_tree().paused = true
				_pause_menu()
		"resume":
			if _mode == "pause":
				_mode = "play"
				get_tree().paused = false
				hud.close_menu()
				hud.touch.visible = Game.touch and not hud.talking
		"wake":
			if _mode == "pause":
				_mode = "play"
				get_tree().paused = false
				hud.close_menu()
				_wake(false)
		"title":
			title()
		"give_up":
			if _mode == "over" and _scene is Faint: # confirma: quem morreu apertando Espaço não perde tudo sem querer
				_scene_menu("DESISTIR?", "Ela fica no asfalto\ne os refris vão embora.", [["insist", "Não, vou insistir"], ["leave", "Deixar ela dormir"]])
		"insist":
			if _mode == "over" and _scene is Faint:
				_faint_menu()
		"leave":
			if _mode == "over":
				_ending(false)
		"poke":
			if _scene is Faint:
				(_scene as Faint).poke()
		"music", "sfx":
			if id == "music":
				Game.music_on = not Game.music_on
				Sfx.refresh_music()
			else:
				Game.sfx_on = not Game.sfx_on
			Game.save()
			if _mode == "pause":
				_pause_menu()
			else:
				_title_menu()


func _clear_level() -> void:
	get_tree().paused = false
	if _portrait != null:
		_portrait.queue_free()
		_portrait = null
	if level != null:
		_backdrop.level = null
		level.queue_free()
		level = null
	if _awake != null:
		_awake.free()
		_awake = null
	if _scene != null:
		_scene.queue_free()
		_scene = null
	hud.close_menu()


## Reinício no meio de um diálogo: troca o HUD inteiro.
func _renew_hud() -> void:
	if hud.talking:
		hud.queue_free()
		hud = Hud.new()
		add_child(hud)
		_wire_hud()


func start_level(intro := false) -> void:
	_renew_hud()
	_clear_level()
	_mode = "play"
	_open(PHASES[Game.phase].file, PHASES[Game.phase].theme)
	level.boss_started.connect(_on_boss)
	level.boss_defeated.connect(_on_boss_down)
	level.reached_boyfriend.connect(_on_rescue)
	level.checkpoint_lit.connect(func() -> void: hud.toast("Banco com luz. Descanso merecido.", 1.4))
	level.fell_asleep.connect(_on_dream)
	level.portal_entered.connect(_through_portal)
	level.smash_wanted.connect(_smash)
	level.life_found.connect(func() -> void: hud.toast("Vida extra! Ela vai precisar.", 1.6))
	level.soda_found.connect(func(i: int) -> void:
		var letter: String = Game.SODAS[i]
		var taste: String = ", de " + FLAVORS[letter] if Game.finished and FLAVORS.has(letter) else ""
		var here := 0
		for k in Game.SODAS.size():
			here += 1 if Game.has_soda(k) else 0
		hud.toast("Refri %s%s!\n%s" % [letter, taste, "Os cinco desta fase!" if here == Game.SODAS.size() else "%d de %d nesta fase" % [here, Game.SODAS.size()]], 2.2))
	if level.arena != null:
		var a := level.arena
		a.purse_changed.connect(func() -> void: hud.shop(a.coins, a.picked))
		a.wave_changed.connect(hud.wave)
		a.announce()
		Game.touch_changed.connect(a.announce)
	if intro and Game.phase == 3:
		_say([["ALTO-FALANTE", "Senhores clientes, o shopping está fechado. Menos para a sogra.", GOLD], ["NAMORADO (AO LONGE)", "Amor! Ela tá me fazendo provar CALÇA!", TEAL],
			["ELA", "Isso é pior que a bruxa.", PINK]])
	elif intro and Game.phase == 2:
		_say([["BRUXA GATA", "Miau, querida. Ele está na gaiola. Combina com ele.", LILAC], ["NAMORADO", "Amor! Ela disse que eu sou petisco!", TEAL],
			["ELA", "Gatinhos, tenho moedas. Quem quer trabalhar?", PINK]])
	elif intro and Game.phase == 1:
		_say([["ELA", "Um parque de diversões. À noite. Claro.", PINK], ["NAMORADO (AO LONGE)", "AMOOOR! Tem montanha-russa! E eu tô com sede!", TEAL],
			["ELA", "Sequestrado e exigente.", PINK]])
	elif intro:
		_say([["TELEFONE", "Amor? Um guaxinim DJ me sequestrou. Tô num telhado, do outro lado da cidade.", TEAL],
			["ELA", "De novo?", PINK], ["TELEFONE", "Traz um casaquinho? E meus refris. São cinco em cada canto.", TEAL], ["ELA", "...", PINK]])


func _open(path: String, theme: String) -> void:
	level = Level.new()
	level.theme = theme
	level.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(level)
	level.build(FileAccess.get_file_as_string(path))
	level.player.changed.connect(func() -> void: hud.refresh(level.player))
	level.player.died.connect(_on_died)
	_show_level()


func _show_level() -> void:
	level.set_fade(hud.fade)
	_backdrop.level = level
	_backdrop.set_theme(level.theme)
	hud.fade.color.a = 0.0
	hud.touch.arms = level.near_hands
	hud.show_status(true, level.home != null)
	hud.refresh(level.player)
	if level.home != null:
		level.home.music()
		_home_status()
	else:
		Sfx.music("sonho" if level.dream else PHASES[Game.phase].music)


func _dim(time: float) -> void:
	var tw := create_tween()
	tw.tween_property(hud.fade, "color:a", 1.0, time)
	await tw.finished


## A cama leva ao mundo dos sonhos. A fase sai da árvore e espera do jeito que estava.
func _on_dream() -> void:
	var current := level
	Sfx.music("")
	await _dim(0.7)
	if _gone(current):
		return
	_awake = level
	remove_child(level)
	_open("res://data/sonho_01.txt", "sonho")
	level.dream_won.connect(_on_dream_won)
	_say([["ELA", "Enfim, silêncio.", PINK], ["ELA", "...Aquela ovelha está me julgando?", PINK]])


func _on_dream_won() -> void:
	var current := level
	var first := Game.dreams & 1 == 0
	Game.dreams |= 1
	Game.save()
	Sfx.play("win")
	current.player.hp = current.player.max_hp()
	hud.refresh(current.player)
	hud.pop_gold()
	hud.toast("Coração dourado! É seu para sempre." if first else "Esse coração dourado já é seu.", 2.4)
	await _say([["NAMORADO DO SONHO", "Amor, você trouxe o casaco?", TEAL], ["ELA", "Nem dormindo.", PINK]])
	if not _gone(current):
		_wake(true)


## Volta para a cama, descansada. Perder no sonho só acorda, sem contar derrota.
func _wake(won: bool) -> void:
	var dream := level
	if _awake == null or not dream.dream:
		return
	dream.player.locked = true
	await _dim(0.4)
	if _gone(dream) or _awake == null:
		return
	dream.queue_free()
	level = _awake
	_awake = null
	_mode = "play"
	add_child(level)
	level.camera.make_current()
	level.snap_camera()
	var p := level.player
	p.wake()
	p.locked = false
	p.hp = p.max_hp()
	_show_level()
	if won:
		_say([["ELA", "Sonhei que ele pedia casaco. Que imaginação a minha.", PINK]])
	else:
		hud.toast("Sempre acordo na melhor parte.", 2.0)


func _say(lines: Array) -> void:
	var p := level.player
	p.locked = true
	await hud.talk(lines)
	if is_instance_valid(p):
		p.locked = false


func _on_died(cause: String) -> void:
	if level.dream:
		var dream := level
		Sfx.play("lamp", 2.0)
		await get_tree().create_timer(0.9, false).timeout
		if not _gone(dream):
			_wake(false)
		return
	Game.deaths += 1
	Game.lives -= 1
	hud.refresh(level.player)
	_mode = "dead"
	Sfx.music("")
	var out := Game.lives <= 0
	var stats := "Tempo: %s   |   Derrotas: %d" % [Game.clock(Game.time), Game.deaths]
	if out: # guardado já como fuga nova: fechar o jogo agora não deixa save sem vidas
		_kept = Game.snapshot()
		Game.lose_sodas()
		Game.new_run()
	else:
		Game.save()
	var current := level
	await get_tree().create_timer(1.7, false).timeout # tempo do tombo
	if _mode != "dead" or _gone(current):
		return
	await _dim(0.35)
	if _mode != "dead" or _gone(current):
		return
	if out:
		_game_over(stats)
		return
	start_level()
	hud.toast("%s\n%s" % [(DEATHS.get(cause, DEATHS["chefe"]) as Array).pick_random(), "Última vida!" if Game.lives == 1 else "Restam %d vidas" % Game.lives], 2.2)


## Sem vidas: ela desmaia. Dá para arrastar e cutucar; se acordar, volta ao último poste.
func _game_over(stats: String) -> void:
	_clear_level()
	_mode = "over"
	hud.show_status(false)
	hud.fade.color.a = 0.0
	hud.clear_toast()
	Sfx.music("fim")
	var faint := Faint.new()
	_show_scene(faint)
	faint.woke.connect(_second_chance)
	faint.gave_up.connect(func() -> void: _on_choice("leave"))
	await faint.finished
	if _scene != faint:
		return
	_stats = stats
	_faint_menu()
	faint.waking.connect(hud.close_menu)


func _faint_menu() -> void:
	var options := [["give_up", "Deixar ela dormir"]]
	if not Input.get_connected_joypads().is_empty(): # sem mouse nem toque
		options.push_front(["poke", "Cutucar"])
	_scene_menu("GAME OVER", "CLIQUE nela para tentar acordar.\nCada clique gasta uma estrela.\nArrastar não acorda, mas é divertido.\n\n" + _stats, options)


func _show_scene(scene: Control) -> void:
	_scene = scene
	hud.add_child(scene)
	hud.move_child(scene, 0)


func _scene_menu(head: String, note: String, options: Array, focus := "") -> void:
	_reopen = func() -> void:
		var view := get_viewport().get_visible_rect().size
		hud.open_menu(head, note, options, Rect2(0.57, 0, 0.42, 1) if view.x > view.y else Rect2(0, 0.57, 1, 0.42), 0.0, focus)
	_reopen.call()


func _second_chance() -> void:
	if _mode != "over":
		return
	Game.restore(_kept)
	start_level()
	Sfx.play("roar", 1.4)
	hud.toast("SEGUNDA CHANCE!\nÚltima vida. Agora é pessoal.", 2.6)


## Finais: imagem em art/cenas/final_bom.jpg ou final_ruim.jpg.
func _ending(good: bool) -> void:
	_clear_level()
	_mode = "end"
	hud.show_status(false)
	hud.fade.color.a = 0.0
	hud.clear_toast()
	Sfx.music("sonho" if good else "fim")
	var cut := Cutscene.new()
	cut.setup("final_bom.jpg" if good else "final_ruim.jpg", Vector2(430, 330) if good else Vector2(480, 300))
	_show_scene(cut)
	await cut.finished
	if _scene != cut:
		return
	if good:
		_scene_menu("FINAL BOM", "Vinte refris, um namorado\ne uma foto para a geladeira.\nAgora cada sabor tem nome.\n\nTempo: %s   |   Derrotas: %d\nMelhor tempo: %s" % [Game.clock(Game.time), Game.deaths, Game.clock(Game.best_time)],
			[["home", "Ir para casa"], ["title", "Menu"]])
	else:
		_scene_menu("FINAL RUIM", "Ela dormiu. Ele foi ao set\nde seis horas. Inteiro.\nOs refris esquentaram.", [["start", "Tentar de novo"], ["title", "Menu"]])


func _on_boss(boss: Boss) -> void:
	Sfx.music("")
	Sfx.play("roar")
	hud.boss_name("BRUXA GATA" if boss is Witch else "DONA NEIDE, A SOGRA" if boss is Mother else "DJ GUAXINIM")
	if boss is Witch:
		await _say([["BRUXA GATA", "Cinco ondas e o cabelo intacto. Que irritante.", LILAC], ["ELA", "Devolve o meu namorado, gata de telhado.", PINK],
			["BRUXA GATA", "Vou te cobrir de glitter. Isso não sai. NUNCA.", LILAC]])
	elif boss is Mother:
		await _say([["DONA NEIDE", "Três semanas sem ligar para a mãe! E a culpa é de QUEM?", ROSE], ["ELA", "Dele. A culpa é dele.", PINK],
			["DONA NEIDE", "Não responde! Olha o chinelo!", ROSE]])
	elif Game.phase == 1:
		await _say([["DJ GUAXINIM", "Bem-vinda ao bis! Trouxe até paletó novo.", GOLD], ["ELA", "Está escrito \"garçom\" nas costas.", PINK]])
	else:
		await _say([["DJ GUAXINIM", "Ele disse que eu toco mal. Agora vai ouvir o set inteiro. Seis horas.", GOLD],
			["ELA", "Eu aguentei três anos de violão dele. Sai da frente.", PINK]])
	if not is_instance_valid(boss):
		return
	Sfx.music("bruxa" if boss is Witch else "sogra" if boss is Mother else "chefe")
	boss.hp_changed.connect(hud.boss_bar)
	hud.boss_bar(1.0)
	boss.begin()


func _on_boss_down() -> void:
	hud.boss_bar(0.0)
	Sfx.music("")
	hud.toast("Bruxa varrida." if level.boss is Witch else "A sogra sentou. É o jeito dela de perder." if level.boss is Mother else "Fim do set.", 2.2)


## O jogador pode reiniciar ou sair no meio da cena.
func _gone(current: Level) -> bool:
	return level != current or not is_instance_valid(current)


func _on_rescue() -> void:
	var current := level
	level.player.locked = true
	level.player.facing = 1.0
	level.boyfriend.play("livre")
	level.effect("poof", level.boyfriend.position - Vector2(0, 80))
	Sfx.play("win")
	if Game.phase == 1:
		_witch_steals(current)
		return
	if Game.phase == 2:
		_mother_steals(current)
		return
	if Game.phase == 3:
		_last_rescue(current)
		return
	await _say([["NAMORADO", "Você veio!", TEAL], ["ELA", "Tinha um karaokê no caminho.", PINK],
		["NAMORADO", "E o casaco?", TEAL], ["ELA", "Anda.", PINK]])
	if _gone(current):
		return
	# como toda princesa que se preze, ele está em outro castelo
	current.player.locked = true
	current.player.facing = -1.0
	Sfx.music("chefe")
	await current.kidnap(current.boss)
	if _gone(current):
		return
	await _say([["DJ GUAXINIM", "Achou que era só isso? O público pediu bis.", GOLD], ["NAMORADO", "Amor! Ele tem mãos geladas!", TEAL]])
	if _gone(current):
		return
	current.player.locked = true
	current.player.facing = 1.0
	await current.carry_away(current.boss)
	if _gone(current):
		return
	Sfx.music("")
	await _say([["NAMORADO", "NÃO ESQUECE O CASAAACO!", TEAL], ["ELA", "De novo, amor?", PINK]])
	if _gone(current):
		return
	current.player.locked = true
	await _dim(0.5)
	if _gone(current):
		return
	_advance("FASE 2: PARQUE DO GUAXINIM")


## Fim da fase 2: a bruxa leva o namorado.
func _witch_steals(current: Level) -> void:
	await _say([["NAMORADO", "Você veio! De novo!", TEAL], ["ELA", "Vamos para casa. Agora.", PINK], ["???", "Miau.", LILAC]])
	if _gone(current):
		return
	current.player.locked = true
	current.player.facing = -1.0
	Sfx.music("bruxa")
	var witch := current.thief(Witch.new())
	await current.kidnap(witch)
	if _gone(current):
		return
	await _say([["BRUXA GATA", "Um humano que pede refrigerante o dia todo? Vou criar.", LILAC], ["NAMORADO", "Amor, ela tem um caldeirão!", TEAL], ["ELA", "Eu tenho uma bolsa.", PINK]])
	if _gone(current):
		return
	current.player.locked = true
	current.player.facing = 1.0
	await current.carry_away(witch)
	if _gone(current):
		return
	await _dim(0.5)
	if _gone(current):
		return
	_advance("FASE 3: FERRO-VELHO DA BRUXA")


## Fim da fase 3: a sogra leva o namorado. O portal fica aberto e a bruxa, caída, para quem quiser smash.
func _mother_steals(current: Level) -> void:
	await _say([["NAMORADO", "Você veio! De novo! De novo!", TEAL], ["ELA", "Acabou. Casa. Sofá.", PINK], ["???", "FI-LHI-NHO!", ROSE], ["NAMORADO", "...Mãe?", TEAL]])
	if _gone(current):
		return
	current.player.locked = true
	current.player.facing = -1.0
	Sfx.music("sogra")
	var mom := current.thief(Mother.new())
	await current.kidnap(mom)
	if _gone(current):
		return
	await _say([["DONA NEIDE", "Magro! Sem casaco! E nem liga para a mãe! Vamos ao shopping. AGORA.", ROSE], ["NAMORADO", "Amor, ela trouxe a carteirinha de desconto!", TEAL], ["ELA", "De novo, amor?", PINK]])
	if _gone(current):
		return
	current.player.locked = true
	current.player.facing = 1.0
	await current.carry_away(mom)
	if _gone(current):
		return
	Sfx.music("")
	current.player.locked = false
	current.open_portal(29.2 * Level.T, "PARA O SHOPPING")
	hud.toast("O portal leva atrás dela.\nA bruxa ficou no chão. Só dizendo.", 3.0)


## Fim da fase 4: a sogra faz as pazes e ele vai na frente pelo portal.
func _last_rescue(current: Level) -> void:
	Game.mother = true
	Game.save()
	var mom := current.boss # chega perto para a conversa
	mom.position.x = current.boyfriend.position.x - 300.0
	mom.reset_physics_interpolation()
	mom.face(1.0)
	mom.sprite.play("idle")
	current.effect("poof", mom.position - Vector2(0, 80))
	await _say([["DONA NEIDE", "Eu só queria que ele ligasse...", ROSE], ["ELA", "Ele liga domingo. Eu garanto.", PINK], ["DONA NEIDE", "Gostei dela. Bate bem com a bolsa.", ROSE]])
	if _gone(current):
		return
	if Game.soda_count() == Game.SODA_TOTAL:
		await _say([["NAMORADO", "Você veio! De novo! De novo! De novo!", TEAL], ["ELA", "Trouxe seus refris.", PINK],
			["NAMORADO", "Os VINTE?! ...Casa comigo.", TEAL], ["DONA NEIDE", "Eu faço o bolo.", ROSE], ["ELA", "Anda. Tem um portal ali.", PINK]])
	else:
		await _say([["NAMORADO", "Você veio! Cadê meus refris?", TEAL], ["ELA", "Tenho %d de %d." % [Game.soda_count(), Game.SODA_TOTAL], PINK],
			["NAMORADO", "...Dá pra voltar e buscar depois?", TEAL], ["ELA", "Entra no portal.", PINK]])
	if _gone(current):
		return
	current.open_portal(296.4 * Level.T)
	hud.toast("O portal leva para casa.\nDona Neide agora atende o telefone.", 3.0)


## Próxima fase, lembrando os refris que ficaram para trás.
func _advance(head: String) -> void:
	var here := 0
	for i in Game.SODAS.size():
		here += 1 if Game.has_soda(i) else 0
	var last := Game.phase + 1
	Game.next_phase()
	start_level(true)
	hud.toast("%s\nFase %d: %d de 5 refris" % [head, last, here], 3.0)


func _through_portal() -> void:
	var current := level
	await _dim(0.6)
	if _gone(current):
		return
	Game.earn(current.arena.coins if current.arena != null else 0)
	if Game.phase < PHASES.size() - 1:
		_advance("FASE 4: SHOPPING DE MADRUGADA")
		return
	Game.home = true
	Game.finish_run()
	if Game.soda_count() == Game.SODA_TOTAL and not Game.finished:
		Game.finished = true
		Game.save()
		_ending(true)
	else:
		go_home(true)


# --- Bruxa caída ---

func _smash(who: Fallen) -> void:
	if _mode != "play":
		return
	var toy := Smash.new()
	_open_mini(toy, "bruxa")
	toy.sorry.connect(func() -> void:
		if not Game.witch_sorry:
			Game.witch_sorry = true
			Game.earn(10)
		hud.close_menu())
	toy.finished.connect(func() -> void:
		_close_mini()
		if is_instance_valid(who):
			who.leave()
		hud.toast("A bruxa pediu desculpas.\nAgora ela atende o telefone.", 2.8))
	_smash_menu()


func _smash_menu() -> void:
	_scene_menu("SMASH!", "Toque nela para bater; arraste para sacudir.\nO medidor FORÇA sobe e desce: bata no alto.", [["mini:luva", "Mão"], ["mini:taco", "Taco"]] + _feel_options() + [["mini:sair", "Deixar quieta"]])


## Minigame por cima da fase, que fica congelada e escondida.
func _open_mini(toy: Toy, music: String) -> void:
	_mode = "mini"
	level.visible = false
	level.process_mode = Node.PROCESS_MODE_DISABLED
	hud.show_status(false)
	hud.clear_toast()
	Sfx.music(music)
	_show_scene(toy)


func _close_mini() -> void:
	if _mode != "mini":
		return
	(_scene as Toy).closed = true
	_scene.queue_free()
	_scene = null
	hud.close_menu()
	_mode = "play"
	level.visible = true
	level.process_mode = Node.PROCESS_MODE_PAUSABLE
	level.camera.make_current()
	level.snap_camera()
	_show_level()
	if level.boss != null and not level.boss.alive:
		Sfx.music("")
	if level.arena != null:
		level.arena.announce()


# --- Casa ---

func go_home(arriving := false) -> void:
	_renew_hud()
	_clear_level()
	hud.clear_toast()
	_mode = "play"
	_open("res://data/casa.txt", "casa")
	level.fell_asleep.connect(_on_dream)
	level.home.menu_wanted.connect(_home_menu)
	level.home.purse_changed.connect(_home_status)
	level.home.lovers_near.connect(func(on: bool) -> void:
		if hud.touch.off["amor"] == on:
			hud.touch.off["amor"] = not on
			hud.touch.queue_redraw())
	if arriving:
		hud.toast("%s: jogar com ele" % ("Botão TROCA" if Game.touch else "Tab"), 3.0)
		_say([["NAMORADO", "Lar, doce lar! Tem comida?", TEAL], ["ELA", "Tem telefone, cozinha e parede vazia. Se vira.", PINK], ["NAMORADO", "Vou te esperar lá em cima, no quarto.", TEAL]])


func _home_status() -> void:
	if level != null and level.home != null:
		hud.wave("CASA   |   %d moedas" % Game.purse)


func _home_menu(id: String, slot: int) -> void:
	if _mode != "play" or level.home == null:
		return
	if id == "quarto":
		var toy := Cuddle.new()
		_open_mini(toy, "sonho")
		toy.menu_changed.connect(func() -> void: _cuddle_menu(hud.focused_id()))
		toy.loved.connect(_on_loved)
		_cuddle_menu()
		return
	_mode = "menu"
	level.player.locked = true
	_reopen = _fill_home_menu.bind(id, slot)
	_reopen.call()


func _fill_home_menu(id: String, slot: int, focus := "") -> void:
	var options := []
	var head := ""
	var note := "Moedas: %d" % Game.purse
	match id:
		"fone":
			head = "TELEFONE"
			note = "Até %d visitas por vez. Quem já está aqui vai embora." % Pantry.PARTY
			for i in Pantry.FRIENDS.size():
				var here: bool = Game.friends >> i & 1
				var known := Pantry.speaks(i)
				options.append(["fone:%d" % i, ("Tchau, " if here else "") + (Pantry.FRIENDS[i].name if known else "??? (de mal)"), null, not known])
		"cozinha":
			head = "COZINHA"
			note += "\nLeve até quem pediu. Acertou, ganha gorjeta."
			for i in Pantry.FOODS.size():
				var f: Array = Pantry.FOODS[i]
				options.append(["cozinha:%d" % i, "%s (%s)" % [f[1], "grátis" if f[2] == 0 else str(f[2])], Sprites.item(f[0]), f[2] > Game.purse])
		"decorar":
			head = "DECORAR"
			for i in Pantry.DECOR.size():
				var d: Array = Pantry.DECOR[i]
				if i > 0 and d[3] != Pantry.SPOTS[slot][2]:
					continue
				var mine: bool = Game.owned >> i & 1 or i == 0
				var label: String = d[1] if mine else "%s (%d)" % [d[1], d[2]]
				options.append(["decorar:%d:%d" % [i, slot], label if Pantry.unlocked(i) else "??? (surpresa)", null if i == 0 or not Pantry.unlocked(i) else Sprites.item(d[0]), not Pantry.unlocked(i) or (not mine and d[2] > Game.purse)])
			options.append(["parede:0:%d" % slot, "Cor da parede"])
		"porta":
			head = "SAIR DE CASA"
			note = "Refris: %d de %d" % [Game.soda_count(), Game.SODA_TOTAL]
			if Game.checkpoint >= 0 or Game.phase > 0:
				options.append(["continue", "Continuar a fuga"])
			for f in PHASES.size():
				var n := 0
				for i in Game.SODAS.size():
					n += 1 if Game.has_soda(i, f) else 0
				options.append(["fase:%d" % f, "Fase %d   (%d de 5)" % [f + 1, n]])
	options.append(["fechar", "Voltar"])
	hud.open_menu(head, note, options, Rect2(0, 0, 1, 1), 0.6, focus)


func _close_home_menu() -> void:
	if _mode != "menu":
		return
	_mode = "play"
	hud.close_menu()
	hud.touch.visible = Game.touch
	await get_tree().physics_frame # o botão que fechou não vira pulo
	await get_tree().physics_frame
	if _mode == "play" and level != null and not hud.talking:
		level.player.locked = false


func _on_home_choice(id: String, what: String, slot: int) -> void:
	if id == "ajuste":
		Game.set(what, clampf(slot / 20.0, 0.0, 1.0))
		if what == "zoom" and level != null: # pausada, a câmera não anda sozinha
			level.snap_camera()
		Game.save_soon()
		return
	if id == "mini":
		_on_mini_choice(what)
		return
	if _mode != "menu" or level == null or level.home == null:
		return
	var h := level.home
	match id:
		"fone":
			var i := int(what)
			if not Pantry.speaks(i):
				hud.toast("Ela desligou na sua cara.", 1.6)
			elif Game.friends >> i & 1 == 0 and h.guests.size() >= Pantry.PARTY:
				hud.toast("Casa cheia.", 1.4)
			else:
				h.call_friend(i)
				_close_home_menu()
		"cozinha":
			if h.cook(int(what)):
				_close_home_menu()
			else:
				hud.toast("Faltam moedas. A pipoca é grátis.", 1.6)
		"decorar":
			if h.decorate(slot, int(what)):
				_close_home_menu()
			else:
				hud.toast("Ainda não dá.", 1.4)
		"parede":
			Game.wall = (Game.wall + 1) % Pantry.WALLS.size()
			Game.save()
			h.refresh()
			_reopen = _fill_home_menu.bind("decorar", slot)
			_fill_home_menu("decorar", slot, "parede:0:%d" % slot)
		"fase":
			Game.new_run()
			Game.phase = clampi(int(what), 0, PHASES.size() - 1)
			Game.save()
			start_level(true)


func _on_mini_choice(what: String) -> void:
	if _mode != "mini":
		return
	if what == "sair":
		if not (_scene is Smash and (_scene as Smash)._awake >= 0.0):
			_close_mini()
	elif _scene is Smash:
		(_scene as Smash).hit(-1, what)
	elif what == "virar":
		(_scene as Cuddle).turn()
	elif what == "refri":
		(_scene as Cuddle).drink()
	else:
		(_scene as Cuddle).do(what)


func _cuddle_menu(focus := "") -> void:
	var options := []
	for a: Dictionary in Cuddle.ACTS:
		var open := Cuddle.open(a)
		options.append(["mini:" + a.id, a.text if open else "Precisa do refri " + Game.SODAS[a.can], null, not open])
	var left := 0
	for b in Game.SODA_TOTAL:
		left += Game.sodas >> b & ~(Game.given >> b) & 1
	options.append(["mini:refri", "Dar refri (%d)" % left, null, left == 0])
	options.append(["mini:virar", "Virar de frente" if _scene is Cuddle and (_scene as Cuddle).back_on else "Virar de costas"])
	options.append_array(_feel_options())
	options.append(["mini:sair", "Sair"])
	_scene_menu("DENGO", "Você é o namorado. Faça o que ela pede.", options, focus)


## Barras deslizantes: amassado e balanço dos golpes.
func _zoom_option() -> Array:
	return ["ajuste:zoom", "Zoom", null, false, "zoom"]


func _feel_options() -> Array:
	return [["ajuste:squash", "Distorção", null, false, "squash"], ["ajuste:sway", "Balanço", null, false, "sway"]]


func _on_loved() -> void:
	Game.love += 1
	Game.earn(8)
	hud.toast("O casaco é seu!\nEla vestiria até no verão." if Game.love == 1 else "Nível %d de dengo! +8 moedas" % Game.love, 2.4)
