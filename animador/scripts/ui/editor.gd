extends Control
## Editor: palco (em cima), linha do tempo (meio) e barra de ferramentas (embaixo).
## Toda edição passa por `history` (desfazer/refazer).

const MAIN_DIR := "demo"
const TUTORIAL_DIR := "tutorial"
const PREFS := "user://prefs.cfg"

var project: AnimProject
var project_dir := MAIN_DIR # muda só durante o tutorial
var history := History.new(MAIN_DIR)
var auto_tutorial := true   # oferece o tutorial na primeira abertura
var view: Control
var stage: Stage
var timeline: Timeline
var panel: SidePanel
var media := MediaFlow.new(self)
var world: PhysicsWorld      # só existe durante a reprodução com física
var baker: PhysicsBaker
var _bake_box: Control
var _bake_label: Label
var play_btn: Button
var top: BoxContainer
var bar_scroll: ScrollContainer
var _web_cb: JavaScriptObject # precisa ficar referenciado enquanto o JS puder chamar

const CSS_PER_UNIT := 0.61     # no celular: botão de 72 unidades = 44 pt (mínimo da Apple)
const SMALL_SCREEN := 600.0    # menor lado, em pt, abaixo do qual usa o layout compacto
var status: Label
var playing := false
var cut_removes := true
var mode_btn: Button
var cut_btn: Button
var interp_btn: Button
var multi_btn: Button
var undo_btn: Button
var redo_btn: Button
var help_btn: Button
var hand_btn: Button
var bar_buttons := {}         # texto inicial -> Button (usado pelo tutorial)
var _fallback_dialog: FileDialog


func _ready() -> void:
	var loaded := ProjectIO.load_project(project_dir)
	if loaded["project"] != null:
		project = loaded["project"]
		ProjectIO.cleanup_orphans(project, project_dir)
	else:
		project = AnimProject.create_default()

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	view = Control.new()
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.clip_contents = true
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top = BoxContainer.new()
	top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(top)
	top.add_child(view)
	panel = SidePanel.new()
	top.add_child(panel)
	# o palco usa _unhandled_input: estes controles não podem reter o toque
	for c: Control in [self, root, top, view]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage = Stage.new()
	view.add_child(stage)
	timeline = Timeline.new()
	timeline.custom_minimum_size.y = 260
	root.add_child(timeline)
	bar_scroll = ScrollContainer.new()
	bar_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	bar_scroll.custom_minimum_size.y = 84
	root.add_child(bar_scroll)
	var bar := HBoxContainer.new()
	bar_scroll.add_child(bar)
	_build_bar(bar)
	status = Label.new()
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status.position = Vector2(8, 4)
	status.add_theme_color_override("font_outline_color", Color.BLACK)
	status.add_theme_constant_override("outline_size", 6)
	view.add_child(status)

	var err := stage.setup(project, project.clips[0], project_dir)
	if err != "":
		push_error(err)
	timeline.setup(project, project.clips[0])
	panel.setup(project, stage, _edit, func(l): history.begin(project, l), _commit)
	panel.structure_changed.connect(func(): stage.refresh_structure(); timeline.queue_redraw())
	panel.bake_requested.connect(bake_physics)
	panel.tool_requested.connect(_set_mode)
	panel.brush_changed.connect(func(v): stage.brush = v; stage.queue_redraw())
	panel.shape_reset_requested.connect(_reset_shape)
	panel.piece_requested.connect(_select_piece)
	panel.piece_command.connect(_piece_command)
	panel.base_command.connect(_base_command)
	panel.link_command.connect(_link_command)
	panel.reach_changed.connect(_set_reach)
	panel.live_requested.connect(open_live)
	stage.link_requested.connect(_link_at)
	stage.screw_selected.connect(func(_id): panel.refresh())
	stage.screw_dragged.connect(func(id, pt): ScrewOps.move(project, stage.clip, stage.frame, project.screw_by_id(id), pt); stage.queue_redraw())
	panel.base_tool_requested.connect(_base_tool)
	panel.show_tool(Stage.Mode.MOVE)
	stage.selection_changed.connect(func(id): timeline.selection.clear(); timeline.selected_piece = id; timeline.queue_redraw(); _sync_panel(); _refresh_status())
	stage.view_dragged.connect(_drag_view)
	stage.edited.connect(timeline.queue_redraw)
	stage.edit_begin.connect(func(l): history.begin(project, l))
	stage.edit_end.connect(_commit)
	stage.anchor_dragged.connect(_drag_anchor)
	stage.cut_requested.connect(_on_cut)
	timeline.edit_begin.connect(func(l): history.begin(project, l))
	timeline.edit_end.connect(_commit)
	timeline.changed.connect(func(): stage.set_frame(stage.frame); _refresh_status())
	timeline.frame_requested.connect(func(f): _set_frame(f))
	timeline.piece_requested.connect(_select_piece)
	view.resized.connect(_fit_stage)
	get_window().files_dropped.connect(func(p): _import_as = "photo" if look_box != null else "piece"; import_paths(p)) # arrastar e soltar (desktop)
	get_window().size_changed.connect(_adapt_to_screen)
	_adapt_to_screen()
	panel.visible = not _small
	_fit_stage()
	_refresh_status()
	set_process(false)
	if OS.has_feature("pc") and not OS.has_feature("editor"):
		get_tree().auto_accept_quit = false
	if auto_tutorial and project.pieces.is_empty() and not _pref("tutorial_seen"):
		start_tutorial.call_deferred()


# ---------- construção da barra ----------
func _build_bar(bar: Container) -> void:
	play_btn = _btn(bar, "Play", _toggle_play)
	_btn(bar, "Jogar", open_play)
	_btn(bar, "Ao vivo", open_live)
	_btn(bar, "Cenário", toggle_look)
	_btn(bar, "Construir", open_build)
	undo_btn = _btn(bar, "Desfazer", _undo)
	redo_btn = _btn(bar, "Refazer", _redo)
	_btn(bar, "Salvar", _save)
	_btn(bar, "Arquivo", open_file_menu)
	_btn(bar, "Formato", open_format)
	_btn(bar, "Importar", open_import)
	_btn(bar, "Exportar", open_export)
	_btn(bar, "Modelos", open_models)
	_btn(bar, "Distorcer", toggle_distort)
	_btn(bar, "Separar", open_split)
	_btn(bar, "Tutorial", open_lessons)
	_btn(bar, "Painel", func(): panel.visible = not panel.visible)
	_btn(bar, "Tempo", func(): timeline.visible = not timeline.visible)
	mode_btn = _btn(bar, "Mover", _cycle_mode)
	hand_btn = _btn(bar, "Mão: não", toggle_hand)
	cut_btn = _btn(bar, "Corte: tira", func():
		cut_removes = not cut_removes
		cut_btn.text = "Corte: tira" if cut_removes else "Corte: copia")
	_btn(bar, "Girar+", func(): _rotate(0.2))
	_btn(bar, "Girar-", func(): _rotate(-0.2))
	_btn(bar, "+Chave", timeline_call.bind("add_key_pose"))
	_btn(bar, "Copiar", copy_selected)
	_btn(bar, "Recortar", cut_selected)
	_btn(bar, "Colar", paste_copied)
	_btn(bar, "Inverter", flip_selected.bind(true))
	_btn(bar, "Apagar", timeline_call.bind("delete_keys"))
	interp_btn = _btn(bar, "Curva: Degrau", func():
		var applied := timeline.cycle_mode()
		interp_btn.text = "Curva: " + Timeline.MODE_NAMES[timeline.next_mode]
		status.text = "Tipo aplicado: " + applied)
	interp_btn.text = "Curva: " + Timeline.MODE_NAMES[timeline.next_mode]
	_btn(bar, "+Frame", timeline_call.bind("insert_frame"))
	_btn(bar, "-Frame", timeline_call.bind("remove_frame"))
	_btn(bar, "Folha/Curvas", timeline_call.bind("toggle_view"))
	multi_btn = _btn(bar, "Multi: não", func():
		multi_btn.text = "Multi: sim" if timeline.toggle_multi() else "Multi: não")
	_btn(bar, "Zoom+", func(): timeline.zoom(1.25))
	_btn(bar, "Zoom-", func(): timeline.zoom(0.8))
	_btn(bar, "Onion", _toggle_onion)
	help_btn = _btn(bar, "Atalhos", open_help)
	for b in bar.get_children():
		bar_buttons[(b as Button).text] = b


func _btn(parent: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(84, 72)
	b.mouse_filter = Control.MOUSE_FILTER_PASS # permite rolar a barra arrastando
	b.focus_mode = Control.FOCUS_NONE # setas e espaço são atalhos
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func timeline_call(method: String) -> void:
	timeline.call(method)


# ---------- tamanho de tela ----------
var _small := false


func _adapt_to_screen() -> void:
	apply_layout(Vector2(get_window().size) / maxf(DisplayServer.screen_get_scale(), 1.0))


## `pt` = tamanho da janela em pontos (independe da densidade da tela).
func apply_layout(pt: Vector2) -> void:
	if pt.x < 1.0 or pt.y < 1.0:
		return
	_small = minf(pt.x, pt.y) < SMALL_SCREEN
	var win := get_window()
	var units := Vector2i(pt / CSS_PER_UNIT) if _small else Vector2i(1920, 1080)
	if win.content_scale_size != units:
		win.content_scale_size = units
	var portrait := pt.y > pt.x
	top.vertical = portrait
	panel.custom_minimum_size = Vector2(0, 330) if portrait else Vector2(400, 0)
	help_btn.visible = not _small
	timeline.custom_minimum_size.y = 170 if _small and not portrait else 260


# ---------- palco / quadro atual ----------
var _zoom := 1.0
var _pan := Vector2.ZERO
var _panning := false
var _inset := 0.0             # faixa do topo ocupada pelos botões do modo de jogo


## Zoom em torno de um ponto do palco (coordenadas da tela).
func zoom_stage(k: float, at: Vector2) -> void:
	var z := clampf(_zoom * k, 0.25, 16.0)
	k = z / _zoom
	var p := at - view.global_position
	var center := view.size * 0.5
	_pan = p + (center + _pan - p) * k - center
	_zoom = z
	_fit_stage()
	status.text = "Zoom %d%%" % roundi(_zoom * 100)


var _pan_from := Vector2.ZERO


## Por posição, não por passo: no celular o mesmo dedo chega como toque e como mouse.
func _drag_view(start: bool, at: Vector2) -> void:
	if start:
		_pan_from = at - _pan
	else:
		_pan = at - _pan_from
		_fit_stage()


func toggle_hand() -> void:
	stage.hand = not stage.hand
	hand_btn.text = "Mão: sim" if stage.hand else "Mão: não"
	status.text = "Mão: arraste para mover a vista. H volta a mexer nas peças." if stage.hand else "Mão desligada"


func reset_zoom() -> void:
	_zoom = 1.0
	_pan = Vector2.ZERO
	_fit_stage()
	status.text = "Zoom 100%"


## Clicar fora de um campo de texto termina a digitação: os atalhos voltam a valer.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var f := get_viewport().gui_get_focus_owner()
		if f is LineEdit and not f.get_global_rect().has_point(event.position):
			f.release_focus()


## Mouse no palco: roda = zoom, botão do meio ou direito = arrastar a vista.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		var inside := view.get_global_rect().has_point(mb.position) and (not _busy() or build_box != null)
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed and inside: zoom_stage(1.15, mb.position)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed and inside: zoom_stage(1.0 / 1.15, mb.position)
			MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT:
				_panning = mb.pressed and inside
	elif event is InputEventMouseMotion and _panning:
		_pan += (event as InputEventMouseMotion).relative
		_fit_stage()


func _fit_stage() -> void:
	var avail := view.size - Vector2(0, _inset)
	if avail.x < 1 or avail.y < 1:
		return
	var s := minf(avail.x / project.canvas.x, avail.y / project.canvas.y) * _zoom
	var room := (avail + Vector2(project.canvas) * s) * 0.5 - Vector2(60, 60) # a folha nunca some da vista
	_pan = _pan.clamp(-room.max(Vector2.ZERO), room.max(Vector2.ZERO))
	stage.scale = Vector2(s, s)
	stage.position = (avail - Vector2(project.canvas) * s) * 0.5 + _pan + Vector2(0, _inset)
	stage.input_rect = view.get_global_rect()
	if play_box != null:
		play_box.fit(Rect2(Vector2(0, _inset), avail))
	if build_box != null:
		build_box.queue_redraw()


func _set_frame(f: float) -> void:
	stage.set_frame(f)
	timeline.frame = int(stage.frame)
	timeline.queue_redraw()
	panel.sync_frame()
	if distort_box != null:
		distort_box.refresh()
	_refresh_status()


func _select_piece(id: String) -> void:
	stage.selected = id
	timeline.selected_piece = id
	stage.queue_redraw()
	timeline.queue_redraw()
	_sync_panel()
	_refresh_status()


func _sync_panel() -> void:
	panel.piece_id = stage.selected
	panel.refresh()
	if distort_box != null:
		distort_box.refresh()


func _refresh_status() -> void:
	var c := stage.clip
	var p: Piece = project.pieces.get(stage.selected)
	status.text = "frame %d de %d, %d FPS, folha %d x %d%s" % [int(stage.frame), c.length - 1, c.fps, project.canvas.x, project.canvas.y,
		"" if p == null else ", peça: " + p.name]
	undo_btn.disabled = not history.can_undo()
	redo_btn.disabled = not history.can_redo()


func _toggle_play() -> void:
	playing = not playing
	play_btn.text = "Parar" if playing else "Play"
	_reset_sim()
	set_process(playing)


## Descarta a simulação; se ainda estiver tocando, ela recomeça do frame atual.
func _reset_sim() -> void:
	world = null
	stage.sim_pose = {} if build_box == null else _still_pose()
	stage.sway.reset()
	stage.queue_redraw()


func _process(delta: float) -> void:
	if live_box != null:
		_live_step(delta)
		return
	if baker != null:
		_bake_step()
		return
	if project.physics.enabled:
		_process_physics(delta)
		return
	stage.set_frame(stage.frame + delta * stage.clip.fps)
	var pose := {}
	stage.rig.solve(project, stage.clip, stage.frame, pose)
	stage.sway.update(project, stage.clip, stage.frame, pose, delta)
	timeline.frame = int(stage.frame)
	timeline.ensure_visible(timeline.frame)
	timeline.queue_redraw()


## Prévia ao vivo. A física sempre parte da pose animada; no fim do clipe
## recomeça (loop) ou para.
func _process_physics(delta: float) -> void:
	if world != null and world.finished():
		if not stage.clip.loop:
			_toggle_play()
			return
		world = null
		stage.sway.reset()
		stage.frame = 0.0
	if world == null:
		world = PhysicsWorld.new()
		var err := world.setup(project, stage.clip, int(stage.frame))
		if err != "":
			_toggle_play()
			status.text = err
			return
	else:
		world.advance(delta)
	world.pose(stage.sim_pose)
	stage.frame = minf(world.frame, stage.clip.length - 1)
	stage.sway.update(project, stage.clip, stage.frame, stage.sim_pose, delta)
	stage.queue_redraw()
	timeline.frame = int(stage.frame)
	timeline.ensure_visible(timeline.frame)
	timeline.queue_redraw()


# ---------- gravar física em chaves ----------
func bake_physics() -> void:
	if baker != null:
		return
	if playing:
		_toggle_play()
	var b := PhysicsBaker.new()
	var err := b.begin(project, stage.clip, int(stage.frame))
	if err != "":
		status.text = err
		return
	baker = b
	# cobre a tela: o projeto não pode mudar enquanto a simulação o lê
	_bake_box = ColorRect.new()
	(_bake_box as ColorRect).color = Color(0, 0, 0, 0.6)
	_bake_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_bake_box)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_bake_box.add_child(box)
	_bake_label = Label.new()
	box.add_child(_bake_label)
	_btn(box, "Cancelar", _end_bake.bind("Gravação cancelada"))
	set_process(true)


func _bake_step() -> void:
	var done := baker.step(12.0)
	_bake_label.text = "Gravando física: %d%%" % int(baker.progress() * 100.0)
	if not done:
		return
	var b := baker
	var res := [""]
	_edit("Gravar física", func():
		res[0] = b.apply()
		if res[0] == "":
			project.physics.enabled = false) # senão a física rodaria por cima das chaves
	timeline.selection.clear()
	_end_bake(res[0] if res[0] != "" else "Física gravada em chaves (física desligada)")


func _end_bake(msg: String) -> void:
	baker = null
	_bake_box.queue_free()
	set_process(false)
	panel.refresh()
	timeline.layout()
	_set_frame(stage.frame)
	status.text = msg


# ---------- histórico ----------
func _commit() -> void:
	project.clean_links()
	history.commit(project)
	_reset_sim()
	_refresh_status()


## Executa uma edição como uma entrada do histórico.
func _edit(label: String, fn: Callable, files: Variant = []) -> void:
	history.begin(project, label, files)
	fn.call()
	_commit()


func _undo() -> void:
	_drop_text_focus()
	var l := history.undo(project)
	if l != "":
		_after_restore()
		status.text = "Desfeito: " + l


func _redo() -> void:
	_drop_text_focus()
	var l := history.redo(project)
	if l != "":
		_after_restore()
		status.text = "Refeito: " + l


func _drop_text_focus() -> void:
	var f := get_viewport().gui_get_focus_owner()
	if f is LineEdit:
		f.release_focus()


func _after_restore() -> void:
	_build_world = null # desfazer pode trazer ou tirar personagens
	stage.rig.rebuild(project)
	_reset_sim()
	var c: AnimClip = project.clips[0]
	stage.clip = c
	timeline.clip = c
	timeline.selection.clear()
	if not project.pieces.has(stage.selected):
		stage.selected = ""
		timeline.selected_piece = ""
	stage.invalidate_textures()
	stage.refresh_structure()
	timeline.layout()
	_sync_panel()
	_fit_stage()
	if look_box != null:
		look_box.refresh()
	if build_box != null:
		build_box.cancel()
		build_box.refresh()
	undo_btn.disabled = not history.can_undo()
	redo_btn.disabled = not history.can_redo()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or get_viewport().gui_get_focus_owner() is LineEdit: # digitando
		return
	if build_box != null:
		if k.is_command_or_control_pressed():
			if not k.echo and k.keycode == KEY_Z: _redo() if k.shift_pressed else _undo()
			elif not k.echo and k.keycode == KEY_Y: _redo()
			elif not k.echo and k.keycode == KEY_C: build_box.copy_block()
			elif not k.echo and k.keycode == KEY_X: build_box.cut_block()
			elif not k.echo and k.keycode == KEY_V: build_box.paste_block(_mouse_point())
		elif not k.echo or k.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
			build_box.key(k.keycode)
		return
	if play_box != null:
		if k.keycode == KEY_ESCAPE and _menu_box != null:
			_close_menu()
		return
	if live_box != null:
		if not k.echo and k.keycode in [KEY_SPACE, KEY_ESCAPE]:
			end_live(true)
		return
	if _busy():
		if progress_box != null:
			if k.keycode == KEY_ESCAPE:
				progress_box.cancel()
		elif split_box != null:
			if not k.echo:
				split_box.key(k.keycode, k.is_command_or_control_pressed())
		elif k.keycode == KEY_ESCAPE and _menu_box != null:
			_close_menu()
		elif k.keycode == KEY_ESCAPE and format_box != null:
			format_box.close()
		return
	if distort_box != null and not k.is_command_or_control_pressed() and not k.echo and distort_box.key(k.keycode):
		return
	if not k.is_command_or_control_pressed() and k.keycode in [KEY_LEFT, KEY_RIGHT]: # segurar repete
		_step(-1 if k.keycode == KEY_LEFT else 1)
		return
	if k.echo:
		return
	if k.is_command_or_control_pressed():
		match k.keycode:
			KEY_Z:
				if k.shift_pressed: _redo()
				else: _undo()
			KEY_Y: _redo()
			KEY_C: copy_selected()
			KEY_X: cut_selected()
			KEY_V: paste_copied(_mouse_point())
			KEY_S: _save()
	else:
		match k.keycode:
			KEY_DELETE, KEY_BACKSPACE: timeline.delete_keys()
			KEY_SPACE: _toggle_play()
			KEY_HOME: _step(-Limits.MAX_FRAMES)
			KEY_END: _step(Limits.MAX_FRAMES)
			KEY_K: timeline.add_key_pose()
			KEY_O: _toggle_onion()
			KEY_F: reset_zoom()
			KEY_H: toggle_hand()
			KEY_I: flip_selected(not k.shift_pressed)
			KEY_J: open_play()
			KEY_D: toggle_distort()
			KEY_P: open_split()
			KEY_U: panel.only_btn.button_pressed = not panel.only_btn.button_pressed
			KEY_B: open_build()
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6:
				var m: int = k.keycode - KEY_1
				if m >= Stage.Mode.DEFORM:
					panel.pick_tool(m) # liga a malha se precisar
				else:
					_set_mode(m)


const SHORTCUTS := """Espaço: Play / Parar
Setas esquerda e direita: trocar de frame
Home / End: primeiro e último frame
K: criar chave        Delete: apagar chaves
Ctrl+C / Ctrl+X / Ctrl+V: copiar, recortar e colar a peça (ou as chaves escolhidas)
Ctrl+Z / Ctrl+Y: desfazer e refazer
Ctrl+V cola onde está o mouse        U: só esta peça (sem as presas a ela)
D: distorcer a imagem        P: separar personagem e cenário
I: inverter para o outro lado        Shift+I: de ponta-cabeça
Ctrl+S: salvar
1 Mover   2 Âncora   3 Cortar
4 Deformar   5 Amolecer   6 Endurecer
O: onion skin        J: modo de jogo        B: construir
Roda do mouse no palco: zoom
Arrastar no vazio, ou com o botão direito: mover a vista
H: Mão, arrasta a vista em qualquer lugar        F: ajustar à tela
Roda na linha do tempo: rolar (Ctrl: zoom, Shift: lados)
Arraste imagens ou um .animador para a janela para abrir"""


func open_help() -> void:
	_menu(SHORTCUTS, [["Fechar", _close_menu]])


func _step(delta: int) -> void:
	if playing:
		_toggle_play()
	_set_frame(clampi(int(stage.frame) + delta, 0, stage.clip.length - 1))
	timeline.ensure_visible(timeline.frame)


func _toggle_onion() -> void:
	stage.onion_on = not stage.onion_on
	stage.queue_redraw()


## Computador: fechar a janela com mudanças não salvas pergunta antes.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not get_tree().auto_accept_quit:
		ask_quit()


func ask_quit() -> void:
	if _in_tutorial() or not ProjectIO.changed(project, project_dir):
		get_tree().quit()
		return
	_menu("Há mudanças que ainda não foram salvas.", [
		["Salvar e sair", _save_and_quit],
		["Sair sem salvar", func(): get_tree().quit()],
		["Cancelar", _close_menu]])


func _save_and_quit() -> void:
	_close_menu()
	if ProjectIO.save(project, project_dir) == OK:
		get_tree().quit()
	else:
		_say("Erro ao salvar: o programa continua aberto")


func _save() -> void:
	if _in_tutorial():
		return
	status.text = "Salvo" if ProjectIO.save(project, project_dir) == OK else "Erro ao salvar"


## Alguma tela por cima do editor.
func _busy() -> bool:
	return _working or split_box != null or progress_box != null or play_box != null or build_box != null or live_box != null or baker != null or export_box != null or _models_box != null or _menu_box != null or format_box != null


# ---------- menu simples (texto + botões) ----------
var _menu_box: Control


func _menu(text: String, items: Array) -> void:
	_close_menu()
	if playing:
		_toggle_play()
	var bg := ColorRect.new()
	bg.color = Color(0.1, 0.1, 0.13, 0.97)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_menu_box = bg
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 560
	center.add_child(box)
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(560, 60)
	box.add_child(l)
	var grid := GridContainer.new()
	grid.columns = 2 if items.size() > 4 else 1 # cabe no celular deitado
	box.add_child(grid)
	for it in items:
		_btn(grid, it[0], it[1]).size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _close_menu() -> void:
	if _menu_box != null:
		_menu_box.queue_free()
		_menu_box = null
	if play_box != null:
		play_box.process_mode = Node.PROCESS_MODE_INHERIT


# ---------- arquivo do projeto ----------
func open_file_menu() -> void:
	if _in_tutorial():
		return
	if not _busy():
		_menu("O projeto fica guardado neste %s. Baixe uma cópia para ter um backup ou continuar em outro aparelho." % ("navegador" if OS.has_feature("web") else "computador"),
			[["Baixar projeto (.animador)", func(): _close_menu(); download_project()],
			["Abrir projeto", func(): _close_menu(); _pick_project()],
			["Fechar", _close_menu]])


func download_project() -> bool:
	var res := ProjectFile.pack(project, project_dir)
	status.text = res["error"] if res.has("error") else FrameExporter.deliver(res)
	return not res.has("error")


func _pick_project() -> void:
	if OS.has_feature("web"):
		var win := JavaScriptBridge.get_interface("window")
		if win == null or win.animadorOpen == null:
			status.text = "Seletor de arquivos indisponível"
			return
		_web_cb = JavaScriptBridge.create_callback(func(args):
			var ok: bool = args.size() > 0 and args[0] is JavaScriptObject and JavaScriptBridge.is_js_buffer(args[0])
			ask_open(JavaScriptBridge.js_buffer_to_packed_byte_array(args[0]) if ok else PackedByteArray()))
		win.animadorOpen(_web_cb)
		return
	_pick_files("Abrir projeto", "*." + ProjectFile.EXT, "Projeto", func(paths): _open_project_path(paths[0]))


func _open_project_path(path: String) -> void:
	ask_open(ProjectIO._read_limited(path, Limits.MAX_PROJECT_FILE))


## Abrir troca o projeto inteiro e não tem desfazer: pergunta antes.
func ask_open(bytes: PackedByteArray) -> void:
	if _in_tutorial():
		return
	if ProjectFile.entries(bytes).is_empty():
		status.text = "Este arquivo não é um projeto do animador"
	elif project.pieces.is_empty():
		load_project_file(bytes)
	else:
		_menu("Abrir este arquivo substitui o projeto atual, e não dá para desfazer.",
			[["Baixar cópia do atual e abrir", func(): _close_menu(); if download_project(): load_project_file(bytes)],
			["Abrir sem guardar o atual", func(): _close_menu(); load_project_file(bytes)],
			["Cancelar", _close_menu]])


func load_project_file(bytes: PackedByteArray) -> void:
	var res := ProjectFile.unpack(bytes, project_dir)
	if res["project"] == null:
		status.text = res["error"]
		return
	project.assign(res["project"])
	_detach_copy()
	history.clear() # as imagens do projeto anterior não existem mais
	stage.selected = ""
	timeline.selected_piece = ""
	_after_restore()
	_set_frame(0)
	reset_zoom()
	status.text = "Projeto aberto: %d peças" % project.pieces.size()


# ---------- edições ----------
func _add_piece() -> void:
	var made := [""]
	_edit("Adicionar peça", func():
		var p := Piece.new()
		p.id = project.new_id("p")
		p.name = "Peça %d" % (project.pieces.size() + 1)
		p.pos = Vector2(project.canvas) * 0.5 + Vector2(110 * (project.pieces.size() % 5 - 2), 0)
		p.layer_id = panel.active_layer
		p.z = _front_z(p.layer_id)
		if project.add_piece(p):
			made[0] = p.id)
	_after_pieces(made[0])


## Peça nova entra na frente das outras da camada.
func _front_z(layer_id: String) -> int:
	var ids := project.layer_pieces(layer_id)
	return 0 if ids.is_empty() else (project.pieces[ids[-1]] as Piece).z + 1


func _after_pieces(select: String) -> void:
	stage.refresh_structure()
	timeline.layout()
	_select_piece(select)


func _piece_command(cmd: String) -> void:
	match cmd:
		"import":
			_import_as = "piece"
			media.to_models = false
			_open_picker()
		"model": open_models()
		"block": _add_piece()
		"animate": _choose_animation()
		"duplicate": _duplicate_piece()
		"duplicate_tree": _duplicate_tree()
		"copy": _copy_piece()
		"cut": _cut_piece()
		"paste": _paste_piece()
		"flip": flip_selected(true)
		"flip_v": flip_selected(false)
		"split": _split_layers()
		"scene": open_split()
		"prepare":
			var pic := _picture()
			if pic == "":
				status.text = "Escolha antes a imagem, o GIF ou o vídeo"
			else:
				media.auto_prepare(pic)
		"follow": media.follow_again()
		"origin": media.toggle_origin()
		"keep":
			if project.pieces.has(stage.selected):
				if not _busy():
					media.save_menu(stage.selected)
			else:
				status.text = "Escolha antes o que vai guardar"
		"body": choose_body()
		"distort": toggle_distort()
		"delete": _delete_piece()


## Animações prontas para a vista da personagem, com qualquer número de peças.
func _choose_animation() -> void:
	if _busy():
		return
	var id := stage.selected
	if id == "" and not project.piece_order.is_empty():
		id = project.piece_order[0]
	if id == "":
		_menu("Adicione uma personagem primeiro: Modelos, ou a aba Base.", [["Abrir Modelos", func(): _close_menu(); open_models()], ["Fechar", _close_menu]])
		return
	var view := ViewGuess.of_character(project, id)
	var items := []
	for m in ModelLibrary.animations(view):
		var anim: String = m["id"]
		var n: String = (m["name"] as String).get_slice(": ", 1).trim_suffix(" (animação)")
		items.append([n.left(1).to_upper() + n.substr(1), func(): _close_menu(); apply_animation(id, anim)])
	items.append(["Mudar vista", _choose_view.bind(id)])
	items.append(["Fechar", _close_menu])
	var start := "Começa no frame %d e substitui os movimentos do corpo nesse trecho." % int(stage.frame)
	if AnimApply.family(project, id).all(func(k): return stage.clip.key_frames(k).is_empty()):
		start = "Começa no frame 0."
	_menu("Identifiquei: personagem %s. Estas são as animações para essa vista. %s" % [ViewGuess.NAMES[view], start], items)


func _choose_view(id: String) -> void:
	var items := []
	for v in ViewGuess.SHORT:
		items.append([ViewGuess.SHORT[v], func():
			_edit("Vista da personagem", func(): (project.pieces[AnimApply.family(project, id)[0]] as Piece).view = v)
			_sync_panel()
			_choose_animation()])
	_menu("Como a personagem está desenhada?", items)


func apply_animation(id: String, anim: String) -> void:
	history.begin(project, "Aplicar animação")
	var res := AnimApply.apply(project, stage.clip, project_dir, id, anim, int(stage.frame))
	if res.has("error"):
		history.cancel()
		status.text = res["error"]
		return
	_commit()
	_after_pieces(id)
	_set_frame(res["start"])
	timeline.ensure_visible(res["start"])
	status.text = "Animação aplicada em %d peças, frames %d a %d.%s Aperte Play." % [res["parts"], res["start"], res["start"] + res["length"] - 1,
		"" if res["scale"] > 0.995 else " A personagem ficou com %d%% do tamanho para caber na folha." % roundi(res["scale"] * 100)]


func _duplicate_piece() -> void:
	if not project.pieces.has(stage.selected):
		return
	history.begin(project, "Duplicar peça")
	var res := PieceOps.copy_piece(project, project_dir, stage.selected)
	if res.has("error"):
		history.cancel()
		status.text = res["error"]
		return
	_commit()
	_after_pieces(res["id"])


# ---------- copiar, recortar, colar e inverter ----------
var _copied := {}          # ver CopyOps.copy
var _copied_keys := false  # o último Copiar foi de chaves
var _pastes := 0           # cada colagem cai um pouco mais para o lado


## Chaves escolhidas na linha do tempo têm preferência; senão, a peça.
func copy_selected() -> void:
	if _busy():
		return
	if timeline.selection.is_empty():
		_copy_piece()
		return
	timeline.copy_keys()
	_copied_keys = not timeline.clipboard.is_empty()
	status.text = "Chaves copiadas. Vá para outro frame e cole." if _copied_keys else "Não há chaves aí"


func cut_selected() -> void:
	if _busy():
		return
	if timeline.selection.is_empty():
		_cut_piece()
		return
	copy_selected()
	if _copied_keys:
		timeline.delete_keys()
		status.text = "Chaves recortadas. Vá para outro frame e cole."


## Ponto da folha debaixo do mouse, ou INF se ele não está sobre o palco.
func _mouse_point() -> Vector2:
	var at := get_viewport().get_mouse_position()
	return stage.get_global_transform_with_canvas().affine_inverse() * at if view.get_global_rect().has_point(at) else Vector2.INF


func paste_copied(at := Vector2.INF) -> void:
	if _busy():
		return
	if _copied_keys:
		timeline.paste_keys()
	else:
		_paste_piece(at)


func _copy_piece() -> bool:
	var data := CopyOps.copy(project, stage.clip, stage.frame, project_dir, stage.selected, panel.alone)
	if data.has("error"):
		status.text = data["error"]
		return false
	_copied = data
	_copied_keys = false
	_pastes = 1
	var n: int = data["pieces"].size()
	status.text = "Copiada: %s%s" % [(project.pieces[stage.selected] as Piece).name, "" if n == 1 else " e as %d presas a ela" % (n - 1)]
	return true


func _cut_piece() -> void:
	var id := stage.selected
	var only := panel.alone
	if project.pieces.has(id) and (project.is_piece_locked(id) if only else CopyOps.locked(project, LayerOps.tree(project, id))):
		status.text = "Há peças em camada travada"
		return
	if not _copy_piece():
		return
	_pastes = 0 # a primeira colagem volta ao mesmo lugar
	var n := (project.pieces[id] as Piece).name
	_edit("Recortar", func():
		if only:
			PieceOps.remove(project, id, stage.frame) # as presas a ela ficam no lugar
		else:
			CopyOps.remove(project, id))
	timeline.selection.clear()
	_after_pieces("")
	status.text = "Recortada: %s. Ctrl+V cola, Ctrl+Z desfaz." % n


func _paste_piece(at := Vector2.INF) -> void:
	if _copied.is_empty():
		status.text = "Nada copiado ainda"
		return
	var layer := ""
	for l in project.layers:
		if not l.locked:
			layer = l.id
	if project.pieces.has(stage.selected) and not project.is_piece_locked(stage.selected):
		layer = (project.pieces[stage.selected] as Piece).layer_id
	if layer == "":
		status.text = "Todas as camadas estão travadas"
		return
	history.begin(project, "Colar")
	var res := CopyOps.paste(project, stage.clip, stage.frame, project_dir, _copied, _pastes * 20.0, layer, at)
	if res.has("error"):
		_rollback()
		status.text = res["error"]
		return
	_pastes += 0 if at.is_finite() else 1
	_commit()
	_after_pieces(res["id"])
	status.text = "Colada: " + (project.pieces[res["id"]] as Piece).name


func flip_selected(sideways: bool) -> void:
	if _busy():
		return
	if playing:
		_toggle_play()
	history.begin(project, "Inverter")
	var res := CopyOps.flip(project, stage.clip, stage.frame, project_dir, stage.selected, sideways, panel.alone)
	if res.has("error"):
		_rollback()
		status.text = res["error"]
		return
	_commit()
	_after_pieces(stage.selected)
	status.text = "Invertida: %s%s" % [(project.pieces[stage.selected] as Piece).name, "" if res["count"] == 1 else " e as presas a ela"]


## Uma operação falhou no meio: volta ao estado de antes, sem entrada no histórico.
func _rollback() -> void:
	history.rollback(project)
	_after_restore()


## Projeto trocado: os ids da cópia não valem mais nele.
func _detach_copy() -> void:
	timeline.clipboard = {}
	_copied_keys = false
	if not _copied.is_empty():
		_copied["parent"] = "?" if _copied["parent"] != "" else ""
		_copied["outer"] = {}


func _duplicate_tree() -> void:
	var id := stage.selected
	if not project.pieces.has(id):
		return
	history.begin(project, "Duplicar com as presas")
	var res := LayerOps.copy_tree(project, project_dir, id)
	if res.has("error"):
		history.cancel()
		status.text = res["error"]
		return
	_commit()
	_after_pieces(res["id"])
	status.text = "%d peças copiadas, bem em cima das originais. Mande para outra camada em Camadas, ou gire." % res["count"]


func _split_layers() -> void:
	var id := stage.selected
	if not project.pieces.has(id):
		return
	history.begin(project, "Separar em 3 camadas")
	var res := LayerOps.split(project, id)
	if res.has("error"):
		history.cancel()
		status.text = res["error"]
		return
	_commit()
	_after_pieces(id)
	status.text = "Pronto: um lado na Frente, corpo no meio, o outro em Trás. Cada camada só bate nela mesma."


# ---------- parafusos e cola ----------
var _reach_one := true     # ferramenta: parafuso simples ou que fura


func _drag_anchor(id: String, pivot: Vector2) -> void:
	var s := project.screw_of(id)
	if s == null:
		PieceOps.move_pivot(project, id, pivot)
	else: # a âncora de uma peça parafusada é o próprio parafuso
		ScrewOps.move(project, stage.clip, stage.frame, s, (stage._xf[id] as Transform2D) * (pivot - (project.pieces[id] as Piece).pivot))
	stage.queue_redraw()


func _link_command(cmd: String) -> void:
	if _busy():
		return
	if playing:
		_toggle_play()
	match cmd:
		"screw", "through", "glue":
			var m := Stage.Mode.GLUE if cmd == "glue" else Stage.Mode.SCREW
			if stage.mode == m and (cmd == "glue" or _reach_one == (cmd == "screw")):
				_set_mode(Stage.Mode.MOVE) # tocar de novo desliga
				return
			_reach_one = cmd == "screw"
			stage.screw = ""
			_set_mode(m)
			panel.refresh()
			compact_panel()
			status.text = {"screw": "Toque onde as peças da mesma camada se sobrepõem", "through": "Toque no ponto: o parafuso atravessa as camadas",
				"glue": "Toque onde as duas peças se sobrepõem"}[cmd]
		"unglue":
			var id := stage.selected
			_edit("Descolar", func(): ScrewOps.unglue(project, id, stage.frame))
			_after_pieces(id)
		"remove":
			var s := project.screw_by_id(stage.screw)
			if s != null:
				_edit("Tirar parafuso", func(): ScrewOps.remove(project, s, stage.frame))
				stage.screw = ""
				_after_pieces(stage.selected)
				status.text = "Parafuso tirado: as peças ficaram soltas no lugar"


func _link_at(point: Vector2) -> void:
	var ids := ScrewOps.under(project, project_dir, stage._xf, point)
	var glue := stage.mode == Stage.Mode.GLUE
	if not glue or stage.focus_layer != "":
		ids = ScrewOps.within(project, ids, 1 if _reach_one or glue else panel.through, stage.focus_layer)
	history.begin(project, "Colar" if glue else "Parafusar")
	var res := ScrewOps.glue(project, stage.clip, stage.frame, ids) if glue else ScrewOps.add(project, stage.clip, stage.frame, ids, point, 1 if _reach_one else panel.through)
	if res.has("error"):
		history.cancel()
		status.text = res["error"]
		return
	if not glue:
		stage.screw = res["id"]
	_commit()
	stage.refresh_structure()
	timeline.layout()
	_sync_panel()
	if glue:
		status.text = "%s colada em %s" % [(project.pieces[res["id"]] as Piece).name, (project.pieces[res["to"]] as Piece).name]
	else:
		var names := project.screw_by_id(res["id"]).members().map(func(k): return (project.pieces[k] as Piece).name)
		status.text = "Parafusadas: %s. Arraste em Mover para girar." % ", ".join(names)


## Alcance do parafuso escolhido ou, sem um, do próximo que fura.
func _set_reach(n: int) -> void:
	var s := project.screw_by_id(stage.screw)
	if s == null:
		panel.through = n
		return
	history.begin(project, "Alcance do parafuso")
	var res := ScrewOps.set_reach(project, stage.clip, stage.frame, project_dir, s, n)
	if res.has("error"):
		history.cancel()
		status.text = res["error"]
	else:
		stage.screw = res["id"]
		_commit()
		stage.refresh_structure()
		timeline.layout()
	_sync_panel()


# ---------- gravar ao vivo ----------
const LIVE_SECONDS := 60
var live_box: Control


func open_live() -> void:
	if _busy() or playing:
		return
	close_distort()
	if project.pieces.is_empty():
		status.text = "Adicione uma personagem primeiro"
		return
	var id: String = stage.selected if project.pieces.has(stage.selected) else project.piece_order[0]
	var kind := panel.doll_kind(id)
	var items := [["Começar a gravar", func(): _close_menu(); start_live()]]
	for d in SidePanel.DOLLS:
		var k: int = d[1]
		items.append([("• " if k == kind else "") + d[0], func():
			_edit("Física da personagem", func(): LayerOps.set_doll(project, id, k))
			_sync_panel()
			_close_menu()
			open_live()])
	items.append(["Fechar", _close_menu])
	_menu("Gravar ao vivo: a animação toca, a física age e você puxa as peças com o dedo ou o mouse. Tudo vira chaves a partir do frame %d. O ajuste abaixo vale para: %s e tudo que está ligado a ela." % [int(stage.frame), (project.pieces[id] as Piece).name], items)


func start_live() -> void:
	if _busy() or playing:
		return
	_set_mode(Stage.Mode.MOVE)
	var b := PhysicsBaker.new()
	var err := b.begin_live(project, stage.clip, int(stage.frame), stage.clip.fps * LIVE_SECONDS)
	if err != "":
		status.text = err
		return
	baker = b
	stage.sway.reset()
	stage.sim_pose = {}
	b.world.pose(stage.sim_pose)
	stage.live = b.world
	# o projeto não pode mudar enquanto grava: cobre tudo, menos o palco
	live_box = Control.new()
	live_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	live_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(live_box)
	for c: Control in [panel, timeline, bar_scroll]:
		if c.is_visible_in_tree():
			var veil := ColorRect.new()
			veil.color = Color(0, 0, 0, 0.55)
			veil.position = c.global_position - global_position
			veil.size = c.size
			live_box.add_child(veil)
	var row := HBoxContainer.new()
	row.position = view.global_position - global_position + Vector2(8, 40)
	live_box.add_child(row)
	_btn(row, "Parar e guardar", end_live.bind(true))
	_btn(row, "Descartar", end_live.bind(false))
	stage.queue_redraw()
	set_process(true)


func _live_step(delta: float) -> void:
	var w := baker.world
	w.advance(delta)
	w.pose(stage.sim_pose)
	stage.frame = minf(w.frame, stage.clip.length - 1)
	stage.sway.update(project, stage.clip, stage.frame, stage.sim_pose, delta)
	stage.queue_redraw()
	timeline.frame = int(stage.frame)
	timeline.ensure_visible(timeline.frame)
	timeline.queue_redraw()
	status.text = "Gravando: %.1f s. Puxe as peças." % ((w.frame - baker.start) / stage.clip.fps)
	if w.finished():
		end_live(true)


func end_live(keep: bool) -> void:
	if live_box == null:
		return
	var b := baker
	baker = null
	stage.live = null
	live_box.queue_free()
	live_box = null
	set_process(false)
	var msg := "Gravação descartada"
	if keep:
		var res := [""]
		history.begin(project, "Gravar ao vivo")
		res[0] = b.apply()
		if res[0] == "":
			project.physics.enabled = false # senão a física rodaria por cima das chaves
			_commit()
			msg = "Gravado. Aperte Play para ver; Desfazer apaga a gravação."
		else:
			history.cancel()
			msg = res[0]
	_reset_sim()
	timeline.selection.clear()
	timeline.layout()
	panel.refresh()
	_set_frame(b.start)
	status.text = msg


# ---------- modo de jogo ----------
var play_box: PlayMode
var _play_seen := []          # estado da tela antes de jogar
var _filmed := {}             # personagens cuja animação atual veio de uma cena gravada


func open_play() -> void:
	if _busy():
		return
	if playing:
		_toggle_play()
	if _in_tutorial():
		status.text = "Termine ou saia do tutorial para jogar"
		return
	if project.pieces.is_empty():
		status.text = "Adicione uma personagem primeiro, em Modelos"
		return
	close_look()
	_set_mode(Stage.Mode.MOVE)
	var w := PlayWorld.new()
	var err := w.setup(project, stage.clip, stage.rig, project_dir, int(stage.frame), stage.selected)
	if err != "":
		status.text = err
		return
	_filmed.clear()
	_reset_sim()
	_clear_screen(true)
	stage.play = w
	play_box = PlayMode.new(w, stage)
	play_box.finished.connect(close_play)
	play_box.scene_ready.connect(_keep_scene)
	play_box.look_requested.connect(toggle_look)
	play_box.build_requested.connect(func(): close_play(); open_build())
	play_box.keep_requested.connect(_open_moves)
	add_child(play_box)
	reset_zoom()
	play_box.show_pose(0.0)


## Só o palco e os botões do topo (jogo e construção), ou o editor de volta.
func _clear_screen(on: bool) -> void:
	close_distort()
	if on:
		_play_seen = [panel.visible, timeline.visible, stage.frame]
	panel.visible = _play_seen[0] and not on
	timeline.visible = _play_seen[1] and not on
	bar_scroll.visible = not on
	status.visible = not on
	_inset = 170.0 if on else 0.0


# ---------- modo construção ----------
var build_box: BuildMode


func open_build() -> void:
	if _busy():
		return
	if _in_tutorial():
		status.text = "Termine ou saia do tutorial para construir"
		return
	if playing:
		_toggle_play()
	close_look()
	_clear_screen(true)
	build_box = BuildMode.new(project, stage)
	build_box.finished.connect(close_build)
	build_box.play_requested.connect(func():
		if project.pieces.is_empty():
			build_box.info.text = "Para jogar, adicione uma personagem em Modelos"
			return
		close_build()
		open_play())
	build_box.look_requested.connect(toggle_look)
	build_box.undo_requested.connect(_undo)
	build_box.redo_requested.connect(_redo)
	build_box.edit_begin.connect(func(l): history.begin(project, l))
	build_box.edit_end.connect(_commit)
	build_box.changed.connect(stage.refresh_look)
	_build_world = null
	stage.sim_pose = _still_pose() # mostra as personagens sem aceitar edição delas
	stage.queue_redraw()
	add_child(build_box)
	reset_zoom()


func close_build() -> void:
	if build_box == null:
		return
	close_look()
	build_box.cancel()
	build_box.process_mode = Node.PROCESS_MODE_DISABLED
	build_box.queue_free()
	build_box = null
	_build_world = null
	_clear_screen(false)
	_reset_sim()
	reset_zoom()
	_set_frame(_play_seen[2])


var _build_world: PlayWorld


## Na construção a personagem aparece no tamanho e no lugar em que vai jogar:
## serve de medida para degraus e vãos.
func _still_pose() -> Dictionary:
	var out := {}
	if _build_world == null:
		_build_world = PlayWorld.new()
		_build_world.setup(project, stage.clip, stage.rig, project_dir, stage.frame, stage.selected)
	else:
		_build_world.refresh_floor()
	_build_world.pose(out)
	return out


func close_play() -> void:
	if play_box == null:
		return
	close_look()
	play_box.process_mode = Node.PROCESS_MODE_DISABLED # queue_free só vale no fim do quadro: não pode pôr outra pose no palco
	play_box.queue_free()
	play_box = null
	stage.play = null
	_clear_screen(false)
	_reset_sim()
	stage.refresh_structure()
	timeline.layout()
	panel.refresh()
	reset_zoom()
	_set_frame(_play_seen[2])


## A cena vira chaves: uma só entrada no desfazer. Animação feita à mão que seria
## trocada pela cena fica guardada nos movimentos.
func _keep_scene() -> void:
	var w := play_box.world
	history.begin(project, "Gravar cena")
	var saved := ""
	var who := w.actors.filter(func(a): return a.touched)
	if who.any(func(a): return not _filmed.has(a.root) and not a.ids.all(func(id): return stage.clip.key_frames(id).is_empty())):
		saved = _store_move()
	var err := w.apply()
	if err != "":
		if saved != "":
			project.clips.pop_back()
		history.cancel()
		play_box.info.text = err
		return
	project.physics.enabled = false # a física rodaria por cima da cena
	for a in who:
		_filmed[a.root] = true
	_commit()
	_refresh_moves()
	play_box.info.text = "Cena gravada (%.1f s). Ver cena mostra; gravando de novo com outra personagem, as duas tocam juntas.%s" % [
		float(stage.clip.length - w.start) / stage.clip.fps, "" if saved == "" else " Sua animação anterior ficou nos movimentos: %s." % saved]


## Copia a animação atual para a lista de movimentos. Retorna o nome ou "".
func _store_move() -> String:
	if project.clips.size() >= Limits.MAX_CLIPS:
		return ""
	var c := AnimClip.from_dict(stage.clip.to_dict())
	var n := 1
	while project.clips.any(func(o): return o.name == "Movimento %d" % n):
		n += 1
	c.name = "Movimento %d" % n
	project.clips.append(c)
	return c.name


func _refresh_moves() -> void:
	for a in play_box.world.actors:
		a.set_customs(project.clips)
	play_box.refresh()
	play_box.show_pose(0.0)


func _open_moves() -> void:
	var items := [["Guardar a animação atual", func():
		_close_menu()
		var n := [""]
		_edit("Guardar movimento", func(): n[0] = _store_move())
		_refresh_moves()
		play_box.info.text = "Guardada como %s" % n[0] if n[0] != "" else "Limite de movimentos atingido"]]
	for i in range(1, project.clips.size()):
		var c: AnimClip = project.clips[i]
		items.append(["Apagar " + c.name, func():
			_close_menu()
			_edit("Apagar movimento", func(): project.clips.erase(c))
			_refresh_moves()])
	items.append(["Fechar", _close_menu])
	_menu("Movimentos seus. A animação que está na linha do tempo vira um botão no jogo e continua guardada mesmo que você grave uma cena por cima.", items)
	play_box.process_mode = Node.PROCESS_MODE_DISABLED


# ---------- cenário e pixelização ----------
var look_box: LookBox


func toggle_look() -> void:
	if look_box != null:
		close_look()
		return
	if play_box == null and build_box == null and _busy():
		return
	look_box = LookBox.new(project, stage)
	look_box.photo_requested.connect(pick_photo)
	look_box.scene_chosen.connect(set_scene)
	look_box.pixel_changed.connect(set_pixel)
	look_box.closed.connect(close_look)
	add_child(look_box)
	if play_box != null:
		play_box.show_pads(false)


func close_look() -> void:
	if look_box != null:
		look_box.queue_free()
		look_box = null
		if play_box != null:
			play_box.show_pads(true)


## Imagem de fundo: entra no cenário, atrás de tudo, e não vira peça.
func pick_photo() -> void:
	if play_box != null and play_box.world.recording:
		return
	_import_as = "photo"
	_open_picker()


func _import_photo(items: Array) -> void:
	_import_as = "piece"
	if items.is_empty() or _working or (play_box != null and play_box.world.recording):
		return
	var id := project.new_id("f")
	stage.forget("images/%s.png" % id)
	var info: Dictionary = items[0][1].call(id)
	if info.is_empty():
		_say("Não consegui abrir essa imagem. Use PNG, JPG, WebP ou GIF de até 16 MB.")
		return
	_edit("Imagem de fundo", func():
		project.photo = info["path"]
		project.scene = Backdrop.PHOTO)
	_after_look()
	if look_box != null:
		look_box.refresh()
	_say("Imagem de fundo pronta (%d x %d)" % [info["size"].x, info["size"].y])


func _say(t: String) -> void:
	status.text = t
	if play_box != null:
		play_box.info.text = t
	if build_box != null:
		build_box.info.text = t


func open_import() -> void:
	if _busy():
		return
	media.to_models = false
	_menu("O que você quer importar?", [
		["GIF animado ou vídeo", func(): _close_menu(); _import_as = "piece"; _open_picker()],
		["Peça ou personagem", func(): _close_menu(); _import_as = "piece"; _open_picker()],
		["Imagem de fundo", func(): _close_menu(); pick_photo()],
		["Fechar", _close_menu]])


func set_scene(id: String) -> void:
	_edit("Cenário", func(): project.scene = Backdrop.valid(id))
	_after_look()


func set_pixel(block: int, done: bool) -> void:
	history.begin(project, "Pixelização")
	project.pixel = clampi(block, 1, PixelView.SIZES[0])
	if done:
		_commit()
	_after_look()


func _after_look() -> void:
	stage.refresh_look()
	if play_box != null:
		play_box.world.refresh_floor()
		play_box.show_pose(0.0)


func _delete_piece() -> void:
	var id := stage.selected
	if not project.pieces.has(id) or project.is_piece_locked(id):
		return
	var n: String = project.pieces[id].name
	_edit("Excluir peça", func(): PieceOps.remove(project, id, stage.frame))
	timeline.selection.clear()
	_after_pieces("")
	status.text = "Excluída: %s (Desfazer traz de volta)" % n


func _rotate(delta: float) -> void:
	if stage.selected == "":
		return
	if project.is_piece_locked(stage.selected):
		status.text = "Camada travada"
		return
	_edit("Girar", func():
		var p: Piece = project.pieces[ScrewOps.glue_root(project, stage.selected)]
		var cur := stage.clip.track(p.id, "r")
		stage.set_pose_key(p.id, "r", (cur.sample(stage.frame, p.rot) if cur else p.rot) + delta))


func _cycle_mode() -> void:
	_set_mode(stage.mode + 1 if stage.mode < Stage.Mode.CUT else Stage.Mode.MOVE)


func _set_mode(m: int) -> void:
	if m != Stage.Mode.PIN:
		close_distort()
	stage.mode = m as Stage.Mode
	mode_btn.text = ["Mover", "Âncora", "Cortar", "Deformar", "Amolecer", "Endurecer", "Base", "Parafuso", "Cola", "Distorcer"][m]
	panel.show_tool(m)
	panel.show_link_tool({Stage.Mode.SCREW: "screw" if _reach_one else "through", Stage.Mode.GLUE: "glue"}.get(m, ""))
	panel.show_base_tool(stage.base_tool if m == Stage.Mode.BASE else "")
	if m >= Stage.Mode.DEFORM and m < Stage.Mode.BASE and stage.selected == "":
		status.text = "Toque numa peça para escolher"
	stage.queue_redraw()


func _reset_shape() -> void:
	var id := stage.selected
	if id == "" or project.pieces[id].mesh == null or project.is_piece_locked(id):
		return
	_edit("Zerar forma", func():
		var zero := PackedVector2Array()
		zero.resize(project.pieces[id].mesh.count())
		stage.clip.set_key(id, "m", int(stage.frame), zero))
	timeline.queue_redraw()


# ---------- formato, FPS e duração ----------
var format_box: FormatDialog


func open_format() -> void:
	if _busy():
		return
	if playing:
		_toggle_play()
	format_box = FormatDialog.new(project, stage.clip)
	format_box.closed.connect(func(): format_box = null)
	format_box.applied.connect(apply_format)
	add_child(format_box)


func apply_format(o: Dictionary) -> void:
	_edit("Formato", func():
		DocOps.resize_canvas(project, o["size"], o["fit"])
		DocOps.set_fps(stage.clip, o["fps"], o["keep_time"])
		DocOps.set_length(stage.clip, o["length"]))
	timeline.selection.clear()
	timeline.layout()
	stage.refresh_look()
	reset_zoom()
	_set_frame(clampf(stage.frame, 0, stage.clip.length - 1))


# ---------- tutorial ----------
var tutorial: Tutorial
var _kept := {}            # projeto da pessoa, guardado durante o tutorial


func _pref(key: String) -> bool:
	var c := ConfigFile.new()
	return c.load(PREFS) == OK and c.get_value("app", key, false) == true


func _set_pref(key: String) -> void:
	var c := ConfigFile.new()
	c.load(PREFS)
	c.set_value("app", key, true)
	c.save(PREFS)


func _in_tutorial() -> bool:
	if tutorial != null:
		status.text = "Saia do tutorial primeiro"
	return tutorial != null


func open_lessons() -> void:
	if _in_tutorial() or _busy():
		return
	var items := [["Primeiros passos", func(): _close_menu(); start_tutorial()]]
	for l in Lessons.LIST:
		items.append(["Aula: " + l["title"], func(): _close_menu(); start_tutorial(l["id"])])
	items.append(["Fechar", _close_menu])
	_menu("O que a Nica vai ensinar? Seu projeto fica guardado e volta igual no fim.", items)


## O tutorial usa um projeto e uma pasta próprios. O da pessoa fica na memória,
## com o histórico, e volta igual no fim.
func start_tutorial(lesson := "") -> void:
	if tutorial != null or _busy():
		return
	if playing:
		_toggle_play()
	_kept = {"json": JSON.stringify(project.to_dict()), "history": history, "empty": project.pieces.is_empty()}
	ProjectFile._wipe(TUTORIAL_DIR)
	_use_project(TUTORIAL_DIR, History.new(TUTORIAL_DIR), AnimProject.create_default())
	timeline.visible = true
	_set_mode(Stage.Mode.MOVE)
	tutorial = Tutorial.new(self, lesson)
	tutorial.finished.connect(end_tutorial)
	top.get_parent().add_child(tutorial)
	top.get_parent().move_child(tutorial, 1)


func _use_project(dir: String, h: History, p: AnimProject) -> void:
	close_distort()
	_detach_copy()
	project_dir = dir
	history = h
	stage.dir_name = dir
	project.assign(p)
	stage.selected = ""
	timeline.selected_piece = ""
	_after_restore()
	_set_frame(0)
	reset_zoom()


func tutorial_can_keep() -> bool:
	return _kept["empty"]


## `keep` = a cena do tutorial vira o projeto (só se o da pessoa estava vazio).
func end_tutorial(keep: bool) -> void:
	if playing:
		_toggle_play()
	var file := ProjectFile.pack(project, project_dir) if keep and tutorial_can_keep() else {}
	tutorial.queue_free()
	tutorial = null
	var old := AnimProject.from_dict(JSON.parse_string(_kept["json"]))
	_use_project(MAIN_DIR, _kept["history"], old["project"])
	_kept = {}
	ProjectFile._wipe(TUTORIAL_DIR)
	_set_pref("tutorial_seen")
	bar_scroll.scroll_horizontal = 0
	if file.has("bytes"):
		load_project_file(file["bytes"])


func show_panel_tab(i: int) -> void:
	panel.visible = true
	panel.current_tab = i


## Na tela pequena o painel sai da frente do palco.
func compact_panel() -> void:
	if _small:
		panel.visible = false


# ---------- exportar ----------
var export_box: ExportDialog


func open_export() -> void:
	if _busy():
		return
	if playing:
		_toggle_play()
	export_box = ExportDialog.new(stage)
	export_box.closed.connect(func(): export_box = null)
	add_child(export_box)


# ---------- modelos prontos ----------
var _models_box: Control


func open_models() -> void:
	if _busy():
		return
	if playing:
		_toggle_play()
	var bg := ColorRect.new()
	bg.color = Color(0.1, 0.1, 0.13, 0.97)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_models_box = bg
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.add_child(box)
	_btn(box, "Fechar", close_models)
	var filter := HBoxContainer.new()
	box.add_child(filter)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(sc)
	var grid := GridContainer.new()
	grid.columns = maxi(2, int(size.x / 230.0))
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(grid)
	var cards := []
	for f in [["Todas", ""], ["Meus", "meus"], ["Frente", "frente"], ["Lado", "lado"], ["Costas", "costas"]]:
		var want: String = f[1]
		_btn(filter, f[0], func():
			for c in cards:
				(c[0] as Control).visible = want == "" or (c[1] as String).begins_with(want)).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn(filter, "Tirar de um GIF ou vídeo", func():
		close_models()
		media.to_models = true
		_import_as = "piece"
		_open_picker()).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for m in MyModels.list():
		var own: String = m["id"]
		var title: String = m["name"]
		var card := VBoxContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(card)
		cards.append([card, "meus"])
		_model_card(_btn(card, title + ("\nCenário" if m["scene"] else "\nMeu modelo"), func(): media.add_model(own)), MyModels.thumb(own)).custom_minimum_size.y = 190
		_btn(card, "Excluir", func(): media.ask_remove(own, title)).custom_minimum_size.y = 46
	for m in ModelLibrary.list():
		var id: String = m["id"]
		var view: String = m.get("view", "")
		var b := _btn(grid, m["name"] + ("\n" + ViewGuess.SHORT[view] if view != "" else ""), func(): add_model(id))
		cards.append([b, view])
		_model_card(b, ModelLibrary.thumb(id))


func _model_card(b: Button, pic: Texture2D) -> Button:
	b.icon = pic
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(150, 240)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_stylebox_override("normal", _model_style())
	return b


## Fundo claro: as silhuetas são pretas.
func _model_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.42, 0.45, 0.5)
	s.set_corner_radius_all(8)
	return s


func close_models() -> void:
	if _models_box != null:
		_models_box.queue_free()
		_models_box = null


func add_model(id: String) -> void:
	close_models()
	history.begin(project, "Adicionar modelo")
	var res := ModelLibrary.add(project, project_dir, id, panel.active_layer)
	if res.has("error"):
		history.cancel()
		status.text = res["error"]
		return
	_commit()
	stage.refresh_structure()
	timeline.layout()
	_select_piece(res["id"])


# ---------- base, montagem e rig automáticos ----------
var _import_as := "piece"  # o que a próxima imagem escolhida vira: piece, base ou sheet
var _working := false


func _base_tool(tool: String) -> void:
	if project.base == null:
		return
	if playing:
		_toggle_play()
	if stage.mode == Stage.Mode.BASE and stage.base_tool == tool:
		_set_mode(Stage.Mode.MOVE) # tocar de novo desliga
		return
	stage.base_tool = tool
	stage._joint = ""
	_set_mode(Stage.Mode.BASE)
	compact_panel()
	status.text = {"joint": "Arraste as juntas amarelas", "push": "Arraste perto do contorno para puxar a forma",
		"add": "Pinte para aumentar a silhueta", "erase": "Pinte para diminuir a silhueta"}[tool]


func _base_command(cmd: String) -> void:
	if _busy():
		return
	if playing:
		_toggle_play()
	match cmd:
		"image", "sheet":
			_import_as = "base" if cmd == "image" else "sheet"
			_open_picker()
		"library":
			var items := []
			for i in ModelLibrary.bases().size():
				items.append([ModelLibrary.bases()[i]["name"], func(): _close_menu(); use_library_base(i)])
			items.append(["Fechar", _close_menu])
			_menu("Escolha a silhueta. Depois você pode mudar a forma como quiser.", items)
		"pieces":
			var b := BaseOps.from_pieces(project, project_dir)
			if b == null: _base_message("Não há peças com imagem para formar a silhueta")
			else: _set_base(b)
		"remove":
			_edit("Tirar base", func(): project.base = null)
			_set_mode(Stage.Mode.MOVE)
			_sync_panel()
		"cut":
			if stage.selected == "" or (project.pieces[stage.selected] as Piece).image == "":
				_base_message("Escolha antes a imagem que vai ser cortada")
			else:
				await _cut_by_base(stage.selected)
		"fit": await _long_task("Encaixando as peças...", _fit_pieces)
		"make": await _long_task("Criando as peças...", _make_pieces)


func use_library_base(i: int) -> void:
	var b := BaseShape.from_dict(ModelLibrary.bases()[i]["base"])
	b.fit_to(Rect2(Vector2.ZERO, Vector2(project.canvas)).grow(-project.canvas.y * 0.03))
	_set_base(b)


func _set_base(b: BaseShape) -> void:
	_edit("Base", func(): project.base = b)
	stage.queue_redraw()
	_sync_panel()
	_base_message("Base pronta. Identifiquei: personagem %s. Se não for, mude em Vista. Confira as juntas em Mover juntas." % ViewGuess.NAMES.get(b.view, "em vista desconhecida"))


func _base_message(t: String) -> void:
	panel.base_result.text = t
	status.text = t


## Deixa o aviso aparecer antes de ocupar o processador.
func _long_task(text: String, fn: Callable) -> void:
	_working = true
	_base_message(text)
	for i in 2:
		await get_tree().process_frame
	_working = false
	fn.call()


func _make_pieces() -> void:
	history.begin(project, "Criar peças da base")
	var res := AutoRig.make(project, project_dir, project.base, panel.active_layer)
	_finish_rig(res, "%d peças criadas dentro da base, já ligadas e com âncoras nas juntas." % res.get("count", 0))


## Usa a última peça de cada parte do corpo.
func _fit_pieces() -> void:
	var parts := {}
	for id in project.piece_order:
		var p: Piece = project.pieces[id]
		var s := AutoRig.slot_of(p)
		if s != "" and not project.is_piece_locked(id):
			var img := ProjectIO.load_image(project_dir, p.image)
			if img != null:
				parts[s] = {"id": id, "image": img}
	history.begin(project, "Encaixar na base")
	_finish_fit(AutoRig.assemble(project, project_dir, project.base, parts, false))


func _finish_fit(res: Dictionary) -> void:
	_finish_rig(res, "%d peças montadas: %d%% dentro da base, %d%% da base preenchida." % [res.get("count", 0),
		roundi(res.get("inside", 0.0) * 100), roundi(res.get("filled", 0.0) * 100)])


func _finish_rig(res: Dictionary, done: String) -> void:
	if res.has("error"):
		history.cancel()
		_base_message(res["error"])
		return
	_commit()
	_set_mode(Stage.Mode.MOVE)
	_after_pieces(res["id"])
	_base_message(done)


## Imagem escolhida para virar silhueta ou folha de peças: não entra como peça.
func _import_guide(items: Array) -> void:
	var kind := _import_as
	_import_as = "piece"
	if items.is_empty():
		return
	var id := project.new_id("g")
	var info: Dictionary = items[0][1].call(id)
	if info.is_empty():
		_base_message("Não foi possível abrir essa imagem")
		return
	var img := ProjectIO.load_image(project_dir, info["path"])
	DirAccess.remove_absolute(ProjectIO.project_dir(project_dir) + "/" + info["path"])
	if img == null:
		_base_message("Não foi possível abrir essa imagem")
	elif kind == "base":
		await _long_task("Lendo a silhueta...", func():
			var b := BaseOps.from_image(img)
			if b == null:
				_base_message("Não encontrei uma silhueta nessa imagem")
				return
			b.fit_to(Rect2(Vector2.ZERO, Vector2(project.canvas)).grow(-project.canvas.y * 0.03))
			_set_base(b))
	elif project.base != null:
		await _long_task("Separando e montando as peças...", import_sheet.bind(img))


## Folha com as peças separadas: recorta, reconhece e monta na base.
func import_sheet(img: Image) -> void:
	var found := AutoRig.split(img)
	if found.size() < 2:
		_base_message("Não achei peças separadas. Deixe um espaço vazio entre elas.")
		return
	if project.pieces.size() + found.size() > Limits.MAX_PIECES:
		_base_message("Limite de peças atingido")
		return
	var slots := AutoRig.classify(found.map(func(q): return AutoRig.shape_of(q["image"])), project.base, AutoRig.measure(project.base))
	history.begin(project, "Importar folha de peças")
	var k := minf(1.0, minf(project.canvas.x / float(img.get_width()), project.canvas.y / float(img.get_height())))
	var parts := {}
	var last := ""
	for i in found.size():
		var p := Piece.new()
		p.id = project.new_id("p")
		p.slot = slots[i]
		p.name = BaseShape.part(p.slot)[0] if p.slot != "" else "Peça %d" % (i + 1)
		p.image = "images/%s.png" % p.id
		var one: Image = found[i]["image"]
		p.size = Vector2(one.get_size())
		p.pivot = p.size * 0.5
		p.scl = Vector2(k, k)
		p.pos = (Vector2(found[i]["rect"].position) + p.pivot) * k
		p.layer_id = panel.active_layer
		p.z = _front_z(p.layer_id)
		if ProjectIO.save_image(project_dir, p.image, one) != OK or not project.add_piece(p):
			continue
		last = p.id
		if p.slot != "":
			parts[p.slot] = {"id": p.id, "image": one}
	if parts.is_empty(): # menos que um corpo e quatro membros
		_commit()
		_after_pieces(last)
		_base_message("%d peças separadas. Diga em \"Esta peça\" o que é cada uma e toque em Encaixar." % found.size())
		return
	var res := AutoRig.assemble(project, project_dir, project.base, parts, true)
	_finish_fit(res)
	if res.has("error"):
		return
	var text := panel.base_result.text
	if found.size() > parts.size():
		text += " %d peças ficaram soltas (cabelo, roupa, acessório): ponha no lugar e escolha \"Presa a\" na aba Peças." % (found.size() - parts.size())
	if not res["final"]:
		text += " Confira cada peça em \"Esta peça\"; se alguma estiver trocada, corrija e toque em Encaixar."
	_base_message(text)


func _on_cut(id: String, rect: Rect2i) -> void:
	var src := (project.pieces[id] as Piece).image
	history.begin(project, "Cortar", [src])
	var res := PieceOps.cut(project, project_dir, id, rect, cut_removes)
	if res.has("error"):
		history.cancel()
		status.text = res["error"]
		return
	_commit()
	stage.invalidate_textures()
	stage.refresh_structure()
	timeline.layout()
	status.text = "Recorte criado: %s" % res["id"]


# ---------- importar imagem ----------
func _open_picker() -> void:
	if OS.has_feature("web"):
		_open_web_picker()
		return
	_pick_files("Importar imagem", "*.png,*.jpg,*.jpeg,*.webp,*.gif,*.mp4,*.webm,*.m4v,*.mov", "Imagens, GIF e vídeo", import_paths)


func _pick_files(title: String, filter: String, kind: String, cb: Callable) -> void:
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		DisplayServer.file_dialog_show(title, "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILES, ["%s;%s" % [filter, kind]],
			func(ok: bool, paths: PackedStringArray, _f: int): if ok and not paths.is_empty(): cb.call(paths))
		return
	if _fallback_dialog != null:
		_fallback_dialog.queue_free()
	_fallback_dialog = FileDialog.new()
	_fallback_dialog.title = title
	_fallback_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_fallback_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	_fallback_dialog.filters = PackedStringArray(["%s ; %s" % [filter, kind]])
	_fallback_dialog.files_selected.connect(cb)
	_fallback_dialog.size = Vector2i(900, 500)
	add_child(_fallback_dialog)
	_fallback_dialog.popup_centered()


## Web: web/import.js abre as fotos do aparelho e devolve PNGs já reduzidos.
## Os bytes passam pela mesma validação de qualquer arquivo.
func _open_web_picker() -> void:
	var win := JavaScriptBridge.get_interface("window")
	if win == null or win.animadorPick == null:
		status.text = "Seletor de fotos indisponível"
		return
	_web_cb = JavaScriptBridge.create_callback(_on_web_picked)
	win.animadorPick(_web_cb)


## args = [nome, ArrayBuffer, nome, ArrayBuffer, ...]; ArrayBuffer null = falhou.
func _on_web_picked(args: Array) -> void:
	var items := []
	for i in range(0, args.size() - 1, 2):
		var buf: Variant = args[i + 1]
		if VideoImport.is_video(str(args[i])) and (buf is int or buf is float):
			if _import_as == "piece":
				media.open_video(str(args[i]), int(buf))
				return
			continue
		var bytes := PackedByteArray()
		if buf is JavaScriptObject and JavaScriptBridge.is_js_buffer(buf):
			bytes = JavaScriptBridge.js_buffer_to_packed_byte_array(buf)
		items.append([str(args[i]), func(id): return ProjectIO.import_bytes(project_dir, bytes, id), func(): return bytes])
	_import(items)


func import_paths(paths: PackedStringArray) -> void:
	if _busy() and _import_as != "photo":
		return
	for path in paths:
		if path.get_extension().to_lower() == ProjectFile.EXT:
			_open_project_path(path)
			return
	for path in paths:
		if VideoImport.is_video(path) and _import_as == "piece":
			_open_video_path(path)
			return
	var items := []
	for path in paths:
		items.append([path, func(id): return ProjectIO.import_image(project_dir, path, id),
			func(): return ProjectIO.read_gif(path)])
	_import(items)


func _open_video_path(path: String) -> void:
	if OS.has_feature("web"): # o navegador precisa receber o arquivo direto
		status.text = "Para abrir um vídeo aqui, use o botão de importar imagem"
		return
	media.open_video(path, path)


## Cria uma peça por imagem válida (uma única entrada no histórico).
## items = [[nome, Callable(id) -> Dictionary], ...]
func _import(items: Array) -> void:
	if _import_as == "photo":
		_import_photo(items)
		return
	if _busy():
		return
	if _import_as != "piece":
		_import_guide(items)
		return
	var gifs := []
	for item in items: # item[2] = bytes, para saber se é animação
		if item.size() > 2 and (item[0] as String).get_extension().to_lower() == "gif":
			var bytes: PackedByteArray = item[2].call()
			if GifReader.is_gif(bytes):
				gifs.append([item[0], bytes])
	if not gifs.is_empty():
		items = items.filter(func(q): return (q[0] as String).get_extension().to_lower() != "gif")
		if not items.is_empty():
			_import(items)
		for g in gifs:
			await _import_gif(g[0], g[1])
		return
	history.begin(project, "Importar imagem")
	var added := 0
	var rejected := 0
	var last := ""
	for item in items:
		var p := Piece.new()
		p.id = project.new_id("p")
		var info: Dictionary = item[1].call(p.id)
		if info.is_empty():
			rejected += 1
			continue
		p.name = Limits.clean_name((item[0] as String).get_file().get_basename(), "Peça")
		p.image = info["path"]
		p.size = Vector2(info["size"])
		p.pivot = p.size * 0.5
		var fit := Vector2(project.canvas) * 0.8 / p.size # foto grande entra inteira no palco
		p.scl = Vector2.ONE * minf(1.0, minf(fit.x, fit.y))
		p.pos = Vector2(project.canvas) * 0.5
		p.layer_id = panel.active_layer
		p.z = _front_z(p.layer_id)
		if not project.add_piece(p):
			rejected += 1
			continue
		last = p.id
		added += 1
	if added > 0:
		_commit()
		_after_pieces(last) # já selecionada, pronta para dar nome
	else:
		history.cancel()
	status.text = "Importadas: %d  rejeitadas: %d" % [added, rejected]
	if media.to_models:
		if added == 1:
			media.auto_prepare(last)
		else:
			media.to_models = false


# ---------- GIF, separar e distorcer ----------
var progress_box: ProgressBox
var split_box: SplitBox
var distort_box: DistortMode


func _open_progress(text: String) -> Callable:
	if playing:
		_toggle_play()
	progress_box = ProgressBox.new(text)
	add_child(progress_box)
	return progress_box.step


func _close_progress() -> void:
	progress_box.queue_free()
	progress_box = null


func _import_gif(path: String, bytes: PackedByteArray) -> void:
	if _busy():
		return
	var step := _open_progress("Abrindo o GIF...")
	await get_tree().process_frame
	var res := await GifImport.read(project, project_dir, bytes, step)
	_close_progress()
	add_frames(path, res, "GIF")


## Põe na folha os quadros lidos (GifImport ou VideoImport) e pergunta o que fazer.
func add_frames(path: String, res: Dictionary, kind: String) -> void:
	if res.has("error"):
		media.to_models = false
		status.text = res["error"]
		return
	var fresh := project.pieces.is_empty()
	history.begin(project, "Importar " + kind)
	var p := GifImport.add(project, stage.clip, res, path.get_file().get_basename(), panel.active_layer, _front_z(panel.active_layer))
	if p == null:
		_rollback()
		status.text = "Limite de peças atingido"
		return
	_commit()
	_after_restore()
	_after_pieces(p.id)
	reset_zoom()
	var n: int = res["frames"].size()
	var id := p.id
	status.text = "%s aberto: %d quadros%s" % [kind.left(1).to_upper() + kind.substr(1), n, ", só um trecho dele" if res["cut"] else ""]
	if media.to_models:
		media.auto_prepare(id)
		return
	_menu("Abri %d quadros%s. O que você quer fazer?" % [n, "; a folha e o FPS agora são os dele" if fresh else ""], [
		["Preparar para edição (automático)", func(): _close_menu(); media.auto_prepare(id)],
		["Separar personagem e cenário, passo a passo", func(): _close_menu(); _select_piece(id); open_split()],
		["Usar como está", _close_menu]])


## Peça que vai ser separada ou dividida: a escolhida, ou a única com imagem.
func _picture() -> String:
	if project.pieces.has(stage.selected):
		return stage.selected if (project.pieces[stage.selected] as Piece).image != "" else ""
	var found := project.piece_order.filter(func(k): return (project.pieces[k] as Piece).image != "")
	return found[0] if found.size() == 1 else ""


func open_split() -> void:
	if _busy():
		return
	var id := _picture()
	if id == "":
		status.text = "Escolha antes a imagem ou o GIF que vai ser separado"
		return
	if project.is_piece_locked(id):
		status.text = "Camada travada"
		return
	_set_mode(Stage.Mode.MOVE)
	_select_piece(id)
	var p: Piece = project.pieces[id]
	var files := p.images().duplicate()
	var s := SceneSplit.new()
	var loader := func(i: int) -> Image: return ProjectIO.load_image(project_dir, files[i])
	var step := _open_progress("Procurando a personagem...")
	await get_tree().process_frame
	var ok := await s.start(files.size(), Vector2i(p.size), loader, step)
	_close_progress()
	if not ok or not project.pieces.has(id):
		return
	split_box = SplitBox.new(s, loader)
	split_box.cancelled.connect(_close_split)
	split_box.finished.connect(_finish_split.bind(id))
	add_child(split_box)


func _close_split() -> void:
	if split_box != null:
		split_box.queue_free()
		split_box = null


func _finish_split(with_scene: bool, id: String) -> void:
	var s := split_box.split
	var step := _open_progress("Recortando...")
	await get_tree().process_frame
	history.begin(project, "Separar personagem e cenário")
	var res := await SceneBuild.build(project, project_dir, id, s, with_scene, step)
	_close_progress()
	if res.has("error"): # a tela continua aberta, com as marcas
		_rollback()
		split_box.info.text = res["error"]
		return
	_close_split()
	_commit()
	_after_restore()
	_after_pieces(id)
	status.text = "Separado. O cenário ficou numa camada travada, atrás." if res["scene"] else "Personagem recortada"
	_menu(status.text + " E agora?", [
		["Distorcer a personagem", func(): _close_menu(); toggle_distort()],
		["Dividir em partes do corpo", func(): _close_menu(); choose_body()],
		["Pronto", _close_menu]])


## Corta a imagem nas juntas: cabeça, tronco, braços e pernas viram peças ligadas.
func choose_body() -> void:
	if _busy():
		return
	var id := _picture()
	if id == "":
		status.text = "Escolha antes a imagem da personagem"
		return
	_select_piece(id)
	var note := " Num GIF vale o quadro que está na tela, parado." if not (project.pieces[id] as Piece).frames.is_empty() else ""
	_menu("Corto a imagem nas juntas e ligo as partes. Funciona melhor com o corpo aberto, sem braço na frente do tronco, e o fundo já separado." + note, [
		["Cortar agora", func(): _close_menu(); await _long_task("Cortando...", cut_body.bind(id, false))],
		["Conferir as juntas antes", func(): _close_menu(); await _long_task("Lendo a silhueta...", _body_base.bind(id))],
		["Cancelar", _close_menu]])


func _body_image(id: String) -> Image:
	return ProjectIO.load_image(project_dir, stage.image_of(project.pieces[id], stage.clip, stage.frame))


## Da imagem da peça para a folha, no frame atual.
func _body_world(id: String) -> Transform2D:
	return (CopyOps._pose(project, stage.clip, stage.frame)[id] as Transform2D) * Transform2D(0.0, -(project.pieces[id] as Piece).pivot)


func _body_base(id: String) -> void:
	var img := _body_image(id)
	var b := BaseOps.from_image(img) if img != null else null
	if b == null:
		status.text = "Não encontrei uma silhueta nessa imagem"
		return
	LimbFinder.improve(b)
	b.map(_body_world(id))
	_set_base(b)
	_select_piece(id)
	show_panel_tab(1)
	_base_tool("joint")
	_base_message("Arraste as juntas amarelas para o lugar certo e toque em \"Cortar a imagem escolhida pela base\".")


## Juntas conferidas: num GIF dá para já criar as chaves de todos os quadros.
func _cut_by_base(id: String) -> void:
	var p: Piece = project.pieces[id]
	if p.frames.size() < 2:
		await _long_task("Cortando...", cut_body.bind(id, true))
		return
	var t := stage.clip.track(id, "i")
	var at := clampi(int(t.sample(stage.frame, 0.0)), 0, p.frames.size() - 1) if t != null else 0
	_menu("Cortar pelas juntas que estão na folha:", [
		["Cortar e criar as chaves de todos os quadros", func(): _close_menu(); _set_mode(Stage.Mode.MOVE); media.animate(id, BaseShape.from_dict(project.base.to_dict()), at)],
		["Só cortar este quadro", func(): _close_menu(); await _long_task("Cortando...", cut_body.bind(id, true))],
		["Cancelar", _close_menu]])


func cut_body(id: String, by_base: bool) -> void:
	var img := _body_image(id)
	var world := _body_world(id)
	var b: BaseShape = null
	var joined := []
	if img != null and absf(world.determinant()) > 0.000001:
		if by_base:
			b = BaseShape.from_dict(project.base.to_dict())
			b.map(world.affine_inverse())
		else:
			b = BaseOps.from_image(img)
			if b != null:
				joined = LimbFinder.improve(b)
	if b == null:
		_base_message("Não encontrei uma silhueta nessa imagem")
		return
	img.convert(Image.FORMAT_RGBA8)
	var p: Piece = project.pieces[id]
	history.begin(project, "Dividir em partes")
	var res := AutoRig.cut_out(project, project_dir, b, img, world, p.layer_id, joined)
	if res.has("error"):
		_rollback()
		_base_message(res["error"])
		return
	p.visible = false # a imagem inteira fica guardada, escondida
	_commit()
	_set_mode(Stage.Mode.MOVE)
	_after_pieces(res["id"])
	_base_message("%d partes, já ligadas. A imagem inteira está na lista, escondida. Ctrl+Z desfaz." % res["count"])


func toggle_distort() -> void:
	if distort_box != null:
		_set_mode(Stage.Mode.MOVE)
		return
	if _busy():
		return
	if playing:
		_toggle_play()
	var id := _picture()
	if id != "":
		_select_piece(id)
	distort_box = DistortMode.new(project, stage)
	distort_box.finished.connect(func(): _set_mode(Stage.Mode.MOVE))
	distort_box.edit_begin.connect(func(l): history.begin(project, l))
	distort_box.edit_end.connect(_commit)
	distort_box.changed.connect(func(): timeline.queue_redraw(); panel.refresh())
	distort_box.piece_picked.connect(_select_piece)
	distort_box.message.connect(func(t): status.text = t)
	view.add_child(distort_box)
	stage.distort = distort_box
	_set_mode(Stage.Mode.PIN)
	compact_panel()
	_inset = 140.0
	status.position.y = _inset + 4
	_fit_stage()
	var p: Piece = project.pieces.get(stage.selected)
	if p == null:
		status.text = "Clique na peça que você quer distorcer"
	elif p.pins.is_empty() and p.image != "" and not project.is_piece_locked(p.id):
		distort_box.auto_pins()
	else:
		status.text = "Arraste um pino para mexer a imagem; clique nela para pôr outro"


func close_distort() -> void:
	if distort_box == null:
		return
	stage.distort = null
	distort_box.process_mode = Node.PROCESS_MODE_DISABLED
	distort_box.queue_free()
	distort_box = null
	_inset = 0.0
	status.position.y = 4
	if stage.mode == Stage.Mode.PIN:
		stage.mode = Stage.Mode.MOVE
		mode_btn.text = "Mover"
	_fit_stage()
