class_name Tutorial
extends PanelContainer
## Tutorial com a mascote: uma faixa entre o palco e a linha do tempo (não
## cobre nada). Cada passo avança sozinho quando a pessoa faz a ação de verdade.
## Roda num projeto à parte: o editor guarda e devolve o projeto da pessoa.

signal finished(keep: bool)

var ed: Control            # editor
var step := -1
var _steps: Array = []
var _pic: TextureRect
var _text: Label
var _next: Button
var _help: Button
var _quit: Button
var _glow: Control
var _rect := Rect2()


func _init(editor: Control) -> void:
	ed = editor


func _ready() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.27, 0.15, 0.5)
	style.set_content_margin_all(8)
	add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	_pic = TextureRect.new()
	_pic.custom_minimum_size = Vector2(130, 130)
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(_pic)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text.add_theme_font_size_override("font_size", 19)
	row.add_child(_text)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(box)
	_next = _button(box, "Próximo", func(): go(step + 1))
	_help = _button(box, "Fazer por mim", do_it)
	_quit = _button(box, "Sair", func(): finished.emit(false))
	_glow = Control.new()
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_glow.draw.connect(func():
		if _rect.size != Vector2.ZERO:
			_glow.draw_rect(_rect.grow(3), Color(1, 0.85, 0.2), false, 5.0))
	ed.add_child(_glow)
	_build()
	go(0)


func _exit_tree() -> void:
	if is_instance_valid(_glow):
		_glow.queue_free()


func _button(box: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(150, 44)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	box.add_child(b)
	return b


# ---------- passos ----------
## img, text; opcionais: at (controle destacado), enter (ao chegar),
## done (condição para avançar) e help (faz a ação pela pessoa).
func _build() -> void:
	_steps = [
		{"img": "oi", "text": "Oi! Eu sou a mascote do Animador. Em dois minutos você vai me fazer acenar. Seu projeto está guardado: aqui é só treino."},
		{"img": "paz", "text": "Primeiro, me coloque no palco: toque em Modelos e escolha \"Mascote (peças)\", a primeira da lista.",
			"at": func(): return ed.bar_buttons["Modelos"], "done": func(): return arm() != "", "help": func(): ed.add_model("masc_d")},
		{"img": "olha", "text": "Eu sou feita de peças! Elas ficam na aba Peças: dá para trocar o nome, a camada, a física e a opacidade de cada uma. Escolha \"Braço E\" na lista.",
			"enter": func(): ed.show_panel_tab(0), "at": func(): return ed.panel.piece_tree,
			"done": func(): return ed.stage.selected == arm(), "help": func(): ed._select_piece(arm())},
		{"img": "olha", "text": "Toque em +Chave. A chave guarda a pose do braço neste frame: é o começo do movimento.",
			"enter": func(): ed.compact_panel(); ed._set_frame(0), "at": func(): return ed.bar_buttons["+Chave"],
			"done": func(): return has_key(0), "help": func(): ed._select_piece(arm()); ed._set_frame(0); ed.timeline.add_key_pose()},
		{"img": "anda", "text": "Agora vá para o frame 12: toque no número 12, no alto da linha do tempo. No PC, use também as setas do teclado.",
			"at": func(): return ed.timeline, "done": func(): return ed.timeline.frame == 12, "help": func(): ed._set_frame(12)},
		{"img": "pula", "text": "Toque em Girar+ até o meu braço levantar bem (umas 8 vezes). A chave do frame 12 é criada sozinha.",
			"enter": func(): ed._select_piece(arm()), "at": func(): return ed.bar_buttons["Girar+"],
			"done": func(): return raised(), "help": func(): raise()},
		{"img": "anda", "text": "Para o braço voltar, vá ao último frame (23) e toque em Girar- até ele descer.",
			"at": func(): return ed.bar_buttons["Girar-"], "done": func(): return lowered(), "help": func(): lower()},
		{"img": "pula", "text": "Pronto! Toque em Play e me veja acenar. No PC, a barra de espaço faz o mesmo.",
			"at": func(): return ed.play_btn, "done": func(): return ed.playing, "help": func(): if not ed.playing: ed._toggle_play()},
		{"img": "paz", "text": "Você animou! O botão Formato troca a folha (horizontal, vertical, quadrada) e os quadros por segundo. Mais FPS deixa o movimento mais liso.",
			"at": func(): return ed.bar_buttons["Formato"]},
		{"img": "olha", "text": "Para usar seus desenhos, toque em Importar. Depois, na aba Peças, escolha em \"Presa a\" quem a peça deve acompanhar.",
			"at": func(): return ed.bar_buttons["Importar"]},
		{"img": "paz", "text": "Em Exportar você baixa GIF, MP4 ou os frames em PNG. Em Arquivo você guarda o projeto para continuar depois.",
			"at": func(): return ed.bar_buttons["Exportar"]},
		{"img": "dorme", "text": "É isso! O tutorial fica no botão Tutorial. Agora é com você, vou descansar...", "last": true},
	]


func go(i: int) -> void:
	if i >= _steps.size():
		finished.emit(false)
		return
	step = i
	var s: Dictionary = _steps[i]
	_pic.texture = load("res://assets/tut_%s.png" % s["img"])
	_text.text = "%d de %d. %s" % [i + 1, _steps.size(), s["text"]]
	_next.text = "Começar" if i == 0 else "Próximo"
	_next.visible = not s.has("done")
	_help.visible = s.has("help")
	if s.has("last"):
		_next.text = "Terminar"
		_quit.text = "Guardar a cena"
		_quit.visible = ed.tutorial_can_keep()
		_quit.pressed.disconnect(_quit.pressed.get_connections()[0]["callable"])
		_quit.pressed.connect(func(): finished.emit(true))
	if s.has("enter"):
		s["enter"].call()
	await get_tree().process_frame # o painel e a faixa mudam de tamanho
	if not is_inside_tree() or step != i:
		return
	var at: Control = s["at"].call() if s.has("at") else null
	if at != null and ed.bar_scroll.is_ancestor_of(at):
		ed.bar_scroll.ensure_control_visible(at)


func do_it() -> void:
	if not ed._busy():
		_steps[step]["help"].call()


## Só compara; redesenha o destaque quando ele muda de lugar.
func _process(_d: float) -> void:
	var s: Dictionary = _steps[step]
	var r := Rect2()
	if not ed._busy():
		if s.has("done") and s["done"].call():
			go(step + 1)
			return
		var at: Control = s["at"].call() if s.has("at") else null
		if at != null and at.is_visible_in_tree():
			r = at.get_global_rect()
	if r != _rect:
		_rect = r
		_glow.queue_redraw()


# ---------- o que os passos conferem ----------
func arm() -> String:
	for id in ed.project.piece_order:
		if (ed.project.pieces[id] as Piece).name == "Braço E":
			return id
	return ""


func _rot() -> Track:
	return ed.stage.clip.track(arm(), "r")


func has_key(f: int) -> bool:
	var t := _rot()
	return t != null and t.has_key(f)


func _angle(f: int) -> float:
	var t := _rot()
	return 0.0 if t == null else t.sample(f, 0.0)


func raised() -> bool:
	return has_key(12) and absf(_angle(12) - _angle(0)) > 1.5


func lowered() -> bool:
	var last: int = ed.stage.clip.length - 1
	return has_key(last) and absf(_angle(last) - _angle(0)) < 0.35


func raise() -> void:
	ed._select_piece(arm())
	ed._set_frame(12)
	ed._rotate(_angle(0) + 1.8 - _angle(12))


func lower() -> void:
	ed._select_piece(arm())
	ed._set_frame(ed.stage.clip.length - 1)
	ed._rotate(_angle(0) - _angle(ed.stage.clip.length - 1))
