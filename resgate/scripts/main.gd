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
	"onda": ["Esse grave estava alto demais.", "Pior balada da minha vida."],
}

var level: Level
var _awake: Level ## fase guardada, fora da árvore, enquanto ela sonha
var hud := Hud.new()
var _backdrop := Backdrop.new()
var _portrait: AnimatedSprite2D
var _scene: Cutscene
var _stats := ""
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
		elif _mode == "over" and hud._menu.get_child_count() > 0:
			_over_menu.call_deferred()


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
	_backdrop.set_dream(false)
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
	if Game.checkpoint >= 0:
		options = [["continue", "Continuar"], ["start", "Nova fuga"]]
	options.append_array(_sound_options())
	var note := "O namorado foi sequestrado. Outra vez."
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
	_open("res://data/fase_01.txt", false)
	level.boss_started.connect(_on_boss)
	level.boss_defeated.connect(_on_boss_down)
	level.reached_boyfriend.connect(_on_rescue)
	level.checkpoint_lit.connect(func() -> void: hud.toast("Banco com luz. Descanso merecido.", 1.4))
	level.fell_asleep.connect(_on_dream)
	level.life_found.connect(func() -> void: hud.toast("Vida extra! Ela vai precisar.", 1.6))
	if intro:
		_say([["TELEFONE", "Amor? Um guaxinim DJ me sequestrou. Tô num telhado, do outro lado da cidade.", TEAL],
			["ELA", "De novo?", PINK], ["TELEFONE", "Traz um casaquinho? Tá ventando.", TEAL], ["ELA", "...", PINK]])


func _open(path: String, dream: bool) -> void:
	level = Level.new()
	level.dream = dream
	level.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(level)
	level.build(FileAccess.get_file_as_string(path))
	level.player.changed.connect(func() -> void: hud.refresh(level.player))
	level.player.died.connect(_on_died)
	_show_level()


func _show_level() -> void:
	level.set_fade(hud.fade)
	_backdrop.level = level
	_backdrop.set_dream(level.dream)
	hud.fade.color.a = 0.0
	hud.show_status(true)
	hud.refresh(level.player)
	Sfx.music("sonho" if level.dream else "fase")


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
	_open("res://data/sonho_01.txt", true)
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


## Sem vidas: cena com o desenho dela e volta ao começo da fase.
func _game_over(stats: String) -> void:
	_clear_level()
	_mode = "over"
	hud.show_status(false)
	hud.fade.color.a = 0.0
	hud.clear_toast()
	_stats = stats
	Sfx.music("fim")
	_scene = Cutscene.new()
	_scene.setup("game_over.jpg", Vector2(480, 200), Rect2(235, 18, 380, 70))
	hud.add_child(_scene)
	hud.move_child(_scene, 0)
	var scene := _scene
	await scene.finished
	if _mode != "over" or _scene != scene:
		return
	_over_menu()


func _over_menu() -> void:
	var view := get_viewport().get_visible_rect().size
	hud.open_menu("GAME OVER", "Vou só descansar os olhos. No asfalto.\n\n" + _stats, [["start", "Levantar"], ["title", "Desistir dele"]],
		Rect2(0.55, 0, 0.43, 1) if view.x > view.y else Rect2(0, 0.55, 1, 0.43), 0.0)


func _on_boss(boss: Boss) -> void:
	Sfx.music("")
	Sfx.play("roar")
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
	_mode = "end"
	Game.finish_run()
	hud.show_status(false)
	hud.open_menu("QUASE RESGATADO", "Seu namorado está em outro telhado.\n\nTempo: %s   |   Derrotas: %d\nMelhor tempo: %s" % [Game.clock(Game.time), Game.deaths, Game.clock(Game.best_time)],
		[["start", "Resgatar de novo"], ["title", "Menu"]])
	Sfx.music("fase")
