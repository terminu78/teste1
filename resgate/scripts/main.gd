extends Node
## Costura menu, fase, diálogos, derrota e final.

const PINK := Color("ff8fb8")
const TEAL := Color("4de3dc")
const GOLD := Color("ffe24d")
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
	"surpresa": ["Levei um soco de uma caixa.", "Surpresa. Que delícia."],
	"onda": ["Esse grave estava alto demais.", "Pior balada da minha vida."],
}

const PHASES := [
	{"file": "res://data/fase_01.txt", "theme": "", "music": "fase"},
	{"file": "res://data/fase_02.txt", "theme": "parque", "music": "parque"},
]
## Refrigerantes do final bom, na ordem de Game.SODAS.
const SODAS := ["Refri D, de Dengo", "Refri M, de Manha", "Refri N, de Namoro", "Refri B, de Beijo", "Refri ?. O rótulo só diz \"confia\""]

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
	hud.choice.connect(_on_choice)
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
		elif _scene != null and hud._menu.get_child_count() > 0:
			_reopen.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		_on_choice("resume" if _mode == "pause" else "pause")


func _notification(what: int) -> void:
	# trocar de aba ou de app pausa o jogo
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if is_node_ready():
			_on_choice("pause")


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
	options.append_array(_sound_options())
	var note := "O namorado foi sequestrado. Outra vez."
	if Game.sodas > 0:
		note += "\nRefrigerantes: %d de %d" % [Game.soda_count(), Game.SODAS.size()]
	if Game.best_time > 0.0:
		note += "\nMelhor tempo: " + Game.clock(Game.best_time)
	hud.open_menu("DE NOVO, AMOR?", note, options, Rect2(0.36, 0, 0.62, 1) if get_window().size.x > get_window().size.y else Rect2(0, 0, 1, 0.66), 0.25)


func _sound_options() -> Array:
	return [["music", "Música: " + ("ligada" if Game.music_on else "desligada")], ["sfx", "Efeitos: " + ("ligados" if Game.sfx_on else "desligados")]]


func _exit_tree() -> void:
	if _awake != null:
		_awake.free()


func _pause_menu() -> void:
	var options := [["resume", "Continuar"], ["wake", "Acordar"] if level.dream else ["retry", "Voltar ao último poste"]]
	options.append_array(_sound_options())
	options.append(["title", "Desistir dele"])
	hud.open_menu("PAUSA", "%s   |   %d derrotas" % [Game.clock(Game.time), Game.deaths], options)


func _on_choice(id: String) -> void:
	match id:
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


func start_level(intro := false) -> void:
	if hud.talking: # reinício no meio de um diálogo: troca o HUD inteiro
		hud.queue_free()
		hud = Hud.new()
		add_child(hud)
		hud.choice.connect(_on_choice)
	_clear_level()
	_mode = "play"
	_open(PHASES[Game.phase].file, PHASES[Game.phase].theme)
	level.boss_started.connect(_on_boss)
	level.boss_defeated.connect(_on_boss_down)
	level.reached_boyfriend.connect(_on_rescue)
	level.checkpoint_lit.connect(func() -> void: hud.toast("Banco com luz. Descanso merecido.", 1.4))
	level.fell_asleep.connect(_on_dream)
	level.life_found.connect(func() -> void: hud.toast("Vida extra! Ela vai precisar.", 1.6))
	level.soda_found.connect(func(i: int) -> void:
		var left := Game.SODAS.size() - Game.soda_count()
		hud.toast("%s!\n%s" % [SODAS[i], "Os cinco! Ele vai chorar." if left == 0 else "Falta%s %d." % ["" if left == 1 else "m", left]], 2.4))
	if intro and Game.phase == 1:
		_say([["ELA", "Um parque de diversões. À noite. Claro.", PINK], ["NAMORADO (AO LONGE)", "AMOOOR! Tem montanha-russa! E eu tô com sede!", TEAL],
			["ELA", "Sequestrado e exigente.", PINK]])
	elif intro:
		_say([["TELEFONE", "Amor? Um guaxinim DJ me sequestrou. Tô num telhado, do outro lado da cidade.", TEAL],
			["ELA", "De novo?", PINK], ["TELEFONE", "Traz um casaquinho? E meus cinco refris. Só bebo aqueles.", TEAL], ["ELA", "...", PINK]])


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
	hud.show_status(true)
	hud.refresh(level.player)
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
		Game.sodas = 0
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


func _scene_menu(head: String, note: String, options: Array) -> void:
	_reopen = func() -> void:
		var view := get_viewport().get_visible_rect().size
		hud.open_menu(head, note, options, Rect2(0.57, 0, 0.42, 1) if view.x > view.y else Rect2(0, 0.57, 1, 0.42), 0.0)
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
	cut.setup("final_bom.jpg" if good else "final_ruim.jpg", Vector2(640, 420) if good else Vector2(380, 780))
	_show_scene(cut)
	await cut.finished
	if _scene != cut:
		return
	if good:
		_scene_menu("FINAL BOM", "Cinco refris, um namorado\ne nenhum casaco.\n\nTempo: %s   |   Derrotas: %d\nMelhor tempo: %s" % [Game.clock(Game.time), Game.deaths, Game.clock(Game.best_time)],
			[["start", "Resgatar de novo"], ["title", "Menu"]])
	else:
		_scene_menu("FINAL RUIM", "Ela dormiu. Ele foi ao set\nde seis horas. Inteiro.\nOs refris esquentaram.", [["start", "Tentar de novo"], ["title", "Menu"]])


func _on_boss(boss: Boss) -> void:
	Sfx.music("")
	Sfx.play("roar")
	if Game.phase == 1:
		await _say([["DJ GUAXINIM", "Bem-vinda ao bis! Trouxe até paletó novo.", GOLD], ["ELA", "Está escrito \"garçom\" nas costas.", PINK]])
	else:
		await _say([["DJ GUAXINIM", "Ele disse que eu toco mal. Agora vai ouvir o set inteiro. Seis horas.", GOLD],
			["ELA", "Eu aguentei três anos de violão dele. Sai da frente.", PINK]])
	if not is_instance_valid(boss):
		return
	Sfx.music("chefe")
	boss.hp_changed.connect(hud.boss_bar)
	hud.boss_bar(1.0)
	boss.begin()


func _on_boss_down() -> void:
	hud.boss_bar(0.0)
	Sfx.music("")
	hud.toast("Fim do set.", 2.2)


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
	await current.kidnap()
	if _gone(current):
		return
	await _say([["DJ GUAXINIM", "Achou que era só isso? O público pediu bis.", GOLD], ["NAMORADO", "Amor! Ele tem mãos geladas!", TEAL]])
	if _gone(current):
		return
	current.player.locked = true
	current.player.facing = 1.0
	await current.carry_away()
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
	Game.next_phase()
	start_level(true)
	hud.toast("FASE 2: PARQUE DO GUAXINIM", 2.6)


## Fim da fase 2: com os cinco refrigerantes, final bom. Sem eles, o namorado vai atrás de bebida.
func _last_rescue(current: Level) -> void:
	if Game.soda_count() == Game.SODAS.size():
		await _say([["NAMORADO", "Você veio! De novo!", TEAL], ["ELA", "Trouxe seus refris.", PINK],
			["NAMORADO", "Os CINCO?! ...Casa comigo.", TEAL], ["DJ GUAXINIM", "Eu... eu toco na festa.", GOLD], ["ELA", "Não.", PINK]])
		if _gone(current):
			return
		current.player.locked = true
		await _dim(0.6)
		if _gone(current):
			return
		Game.sodas = 0
		Game.finish_run()
		_ending(true)
		return
	var missing := PackedStringArray()
	for i in Game.SODAS.size():
		if Game.sodas >> i & 1 == 0:
			missing.append(Game.SODAS[i])
	await _say([["NAMORADO", "Você veio! Cadê meus refris?", TEAL], ["ELA", "Faltou: %s." % ", ".join(missing), PINK],
		["DJ GUAXINIM", "Lá em casa tem open bar.", GOLD], ["NAMORADO", "...Amor, é só um copinho.", TEAL]])
	if _gone(current):
		return
	current.player.locked = true
	Sfx.music("chefe")
	await current.kidnap()
	if _gone(current):
		return
	await current.carry_away()
	if _gone(current):
		return
	await _say([["ELA", "Da próxima vez eu trago um canudo e uma coleira.", PINK]])
	if _gone(current):
		return
	current.player.locked = true
	_mode = "end"
	Game.finish_run()
	hud.show_status(false)
	hud.open_menu("QUASE RESGATADO", "Faltou refrigerante: %s\nOs que você achou continuam guardados.\n\nTempo: %s   |   Derrotas: %d\nMelhor tempo: %s" % [", ".join(missing), Game.clock(Game.time), Game.deaths, Game.clock(Game.best_time)],
		[["start", "Buscar os que faltam"], ["title", "Menu"]])
	Sfx.music("fase")
