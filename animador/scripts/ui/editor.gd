extends Control
## Editor: palco (em cima), linha do tempo (meio) e barra de ferramentas (embaixo).
## Toda edição passa por `history` (desfazer/refazer).

const PROJECT_DIR := "demo"
const IMAGE_FILTER := "*.png,*.jpg,*.jpeg,*.webp;Imagens"

var project: AnimProject
var history := History.new(PROJECT_DIR)
var view: Control
var stage: Stage
var timeline: Timeline
var panel: SidePanel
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
var _fallback_dialog: FileDialog


func _ready() -> void:
	var loaded := ProjectIO.load_project(PROJECT_DIR)
	if loaded["project"] != null:
		project = loaded["project"]
		ProjectIO.cleanup_orphans(project, PROJECT_DIR)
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

	var err := stage.setup(project, project.clips[0], PROJECT_DIR)
	if err != "":
		push_error(err)
	timeline.setup(project, project.clips[0])
	panel.setup(project, _edit, func(l): history.begin(project, l), _commit)
	panel.structure_changed.connect(func(): stage.refresh_structure(); timeline.queue_redraw())
	panel.bake_requested.connect(bake_physics)
	panel.tool_requested.connect(_set_mode)
	panel.brush_changed.connect(func(v): stage.brush = v; stage.queue_redraw())
	panel.shape_reset_requested.connect(_reset_shape)
	panel.show_tool(Stage.Mode.MOVE)
	stage.selection_changed.connect(func(id): timeline.selected_piece = id; timeline.queue_redraw(); _sync_panel(); _refresh_status())
	stage.edited.connect(timeline.queue_redraw)
	stage.edit_begin.connect(func(l): history.begin(project, l))
	stage.edit_end.connect(_commit)
	stage.anchor_dragged.connect(func(id, pv): PieceOps.move_pivot(project, id, pv); stage.queue_redraw())
	stage.cut_requested.connect(_on_cut)
	timeline.edit_begin.connect(func(l): history.begin(project, l))
	timeline.edit_end.connect(_commit)
	timeline.changed.connect(func(): stage.set_frame(stage.frame); _refresh_status())
	timeline.frame_requested.connect(func(f): _set_frame(f))
	timeline.piece_requested.connect(_select_piece)
	view.resized.connect(_fit_stage)
	get_window().files_dropped.connect(import_paths) # arrastar e soltar (desktop)
	get_window().size_changed.connect(_adapt_to_screen)
	_adapt_to_screen()
	panel.visible = not _small
	_fit_stage()
	_refresh_status()
	set_process(false)


# ---------- construção da barra ----------
func _build_bar(bar: Container) -> void:
	play_btn = _btn(bar, "Play", _toggle_play)
	undo_btn = _btn(bar, "Desfazer", _undo)
	redo_btn = _btn(bar, "Refazer", _redo)
	_btn(bar, "Salvar", func(): status.text = "Salvo" if ProjectIO.save(project, PROJECT_DIR) == OK else "Erro ao salvar")
	_btn(bar, "Importar", _open_picker)
	_btn(bar, "Exportar", open_export)
	_btn(bar, "Modelos", open_models)
	_btn(bar, "+Peça", _add_piece)
	_btn(bar, "Painel", func(): panel.visible = not panel.visible)
	_btn(bar, "Tempo", func(): timeline.visible = not timeline.visible)
	mode_btn = _btn(bar, "Mover", _cycle_mode)
	cut_btn = _btn(bar, "Corte: tira", func():
		cut_removes = not cut_removes
		cut_btn.text = "Corte: tira" if cut_removes else "Corte: copia")
	_btn(bar, "Master", _make_master_of_previous)
	_btn(bar, "Girar+", func(): _rotate(0.2))
	_btn(bar, "Girar-", func(): _rotate(-0.2))
	_btn(bar, "+Chave", timeline_call.bind("add_key_pose"))
	_btn(bar, "Copiar", timeline_call.bind("copy_keys"))
	_btn(bar, "Colar", timeline_call.bind("paste_keys"))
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
	_btn(bar, "Onion", func(): stage.onion_on = not stage.onion_on; stage.queue_redraw())


func _btn(parent: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(84, 72)
	b.mouse_filter = Control.MOUSE_FILTER_PASS # permite rolar a barra arrastando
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
	timeline.custom_minimum_size.y = 170 if _small and not portrait else 260


# ---------- palco / quadro atual ----------
func _fit_stage() -> void:
	var avail := view.size
	if avail.x < 1 or avail.y < 1:
		return
	var s := minf(avail.x / project.canvas.x, avail.y / project.canvas.y)
	stage.scale = Vector2(s, s)
	stage.position = (avail - Vector2(project.canvas) * s) * 0.5
	stage.input_rect = view.get_global_rect()


func _set_frame(f: float) -> void:
	stage.set_frame(f)
	timeline.frame = int(stage.frame)
	timeline.queue_redraw()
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


func _refresh_status() -> void:
	var c := stage.clip
	status.text = "frame %d/%d  sel: %s" % [int(stage.frame), c.length, stage.selected if stage.selected != "" else "-"]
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
	stage.sim_pose = {}
	stage.sway.reset()
	stage.queue_redraw()


func _process(delta: float) -> void:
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
	undo_btn.disabled = not history.can_undo()
	redo_btn.disabled = not history.can_redo()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or baker != null or export_box != null:
		return
	if k.is_command_or_control_pressed():
		match k.keycode:
			KEY_Z:
				if k.shift_pressed: _redo()
				else: _undo()
			KEY_Y: _redo()
			KEY_C: timeline.copy_keys()
			KEY_V: timeline.paste_keys()
	elif k.keycode == KEY_DELETE or k.keycode == KEY_BACKSPACE:
		timeline.delete_keys()


# ---------- edições ----------
func _add_piece() -> void:
	_edit("Adicionar peça", func():
		var p := Piece.new()
		p.id = project.new_id("p")
		p.name = "Peça %s" % p.id
		p.pos = Vector2(200 + 120 * (project.pieces.size() % 8), 300)
		p.layer_id = panel.active_layer
		if project.add_piece(p):
			stage.refresh_structure()
			timeline.layout())


func _rotate(delta: float) -> void:
	if stage.selected == "":
		return
	if project.is_piece_locked(stage.selected):
		status.text = "Camada travada"
		return
	_edit("Girar", func():
		var p: Piece = project.pieces[stage.selected]
		var cur := stage.clip.track(p.id, "r")
		stage.set_pose_key(p.id, "r", (cur.sample(stage.frame, p.rot) if cur else p.rot) + delta))


## Atalho de demonstração: a peça selecionada passa a ser slave da anterior.
func _make_master_of_previous() -> void:
	var i := project.piece_order.find(stage.selected)
	if i > 0:
		_edit("Definir master", func():
			if project.set_master(stage.selected, project.piece_order[i - 1]):
				stage.refresh_structure())


func _cycle_mode() -> void:
	_set_mode(stage.mode + 1 if stage.mode < Stage.Mode.CUT else Stage.Mode.MOVE)


func _set_mode(m: int) -> void:
	stage.mode = m as Stage.Mode
	mode_btn.text = ["Mover", "Âncora", "Cortar", "Deformar", "Amolecer", "Endurecer"][m]
	panel.show_tool(m)
	if m >= Stage.Mode.DEFORM and stage.selected == "":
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


# ---------- exportar ----------
var export_box: ExportDialog


func open_export() -> void:
	if export_box != null or baker != null:
		return
	if playing:
		_toggle_play()
	export_box = ExportDialog.new(stage)
	export_box.closed.connect(func(): export_box = null)
	add_child(export_box)


# ---------- modelos prontos ----------
var _models_box: Control


func open_models() -> void:
	if _models_box != null or baker != null:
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
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(sc)
	var grid := GridContainer.new()
	grid.columns = maxi(2, int(size.x / 230.0))
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(grid)
	for m in ModelLibrary.list():
		var id: String = m["id"]
		var b := _btn(grid, m["name"], func(): add_model(id))
		b.icon = ModelLibrary.thumb(id)
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(150, 240)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_stylebox_override("normal", _model_style())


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
	var res := ModelLibrary.add(project, PROJECT_DIR, id, panel.active_layer)
	if res.has("error"):
		history.cancel()
		status.text = res["error"]
		return
	_commit()
	stage.refresh_structure()
	timeline.layout()
	_select_piece(res["id"])


func _on_cut(id: String, rect: Rect2i) -> void:
	var src := (project.pieces[id] as Piece).image
	history.begin(project, "Cortar", [src])
	var res := PieceOps.cut(project, PROJECT_DIR, id, rect, cut_removes)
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
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		DisplayServer.file_dialog_show("Importar imagem", "", "", false,
			DisplayServer.FILE_DIALOG_MODE_OPEN_FILES, [IMAGE_FILTER], _on_native_picked)
		return
	if _fallback_dialog == null:
		_fallback_dialog = FileDialog.new()
		_fallback_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_fallback_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
		_fallback_dialog.filters = PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp ; Imagens"])
		_fallback_dialog.files_selected.connect(import_paths)
		_fallback_dialog.size = Vector2i(900, 500)
		add_child(_fallback_dialog)
	_fallback_dialog.popup_centered()


func _on_native_picked(ok: bool, paths: PackedStringArray, _filter: int) -> void:
	if ok:
		import_paths(paths)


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
		var bytes := PackedByteArray()
		if buf is JavaScriptObject and JavaScriptBridge.is_js_buffer(buf):
			bytes = JavaScriptBridge.js_buffer_to_packed_byte_array(buf)
		items.append([str(args[i]), func(id): return ProjectIO.import_bytes(PROJECT_DIR, bytes, id)])
	_import(items)


func import_paths(paths: PackedStringArray) -> void:
	var items := []
	for path in paths:
		items.append([path, func(id): return ProjectIO.import_image(PROJECT_DIR, path, id)])
	_import(items)


## Cria uma peça por imagem válida (uma única entrada no histórico).
## items = [[nome, Callable(id) -> Dictionary], ...]
func _import(items: Array) -> void:
	if baker != null or export_box != null:
		return
	history.begin(project, "Importar imagem")
	var added := 0
	var rejected := 0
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
		if not project.add_piece(p):
			rejected += 1
			continue
		added += 1
	if added > 0:
		_commit()
		stage.refresh_structure()
		timeline.layout()
	else:
		history.cancel()
	status.text = "Importadas: %d  rejeitadas: %d" % [added, rejected]
