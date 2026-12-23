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
	root.add_child(view)
	stage = Stage.new()
	view.add_child(stage)
	timeline = Timeline.new()
	timeline.custom_minimum_size.y = 260
	root.add_child(timeline)
	var bar := HFlowContainer.new()
	root.add_child(bar)
	_build_bar(bar)

	var err := stage.setup(project, project.clips[0], PROJECT_DIR)
	if err != "":
		push_error(err)
	timeline.setup(project, project.clips[0])
	stage.selection_changed.connect(func(id): timeline.selected_piece = id; timeline.queue_redraw(); _refresh_status())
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
	_fit_stage()
	_refresh_status()
	set_process(false)


# ---------- construção da barra ----------
func _build_bar(bar: Container) -> void:
	_btn(bar, "▶", _toggle_play)
	undo_btn = _btn(bar, "↶", _undo)
	redo_btn = _btn(bar, "↷", _redo)
	_btn(bar, "Importar", _open_picker)
	_btn(bar, "+Peça", _add_piece)
	mode_btn = _btn(bar, "Mover", _cycle_mode)
	cut_btn = _btn(bar, "Corte: tira", func():
		cut_removes = not cut_removes
		cut_btn.text = "Corte: tira" if cut_removes else "Corte: copia")
	_btn(bar, "Master", _make_master_of_previous)
	_btn(bar, "Girar+", func(): _rotate(0.2))
	_btn(bar, "Girar-", func(): _rotate(-0.2))
	_btn(bar, "◆ Chave", timeline_call.bind("add_key_pose"))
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
	_btn(bar, "Salvar", func(): status.text = "Salvo" if ProjectIO.save(project, PROJECT_DIR) == OK else "Erro ao salvar")
	status = Label.new()
	status.custom_minimum_size.x = 300
	bar.add_child(status)


func _btn(parent: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(84, 72)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func timeline_call(method: String) -> void:
	timeline.call(method)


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
	_refresh_status()


func _refresh_status() -> void:
	var c := stage.clip
	status.text = "frame %d/%d  sel: %s" % [int(stage.frame), c.length, stage.selected if stage.selected != "" else "-"]
	undo_btn.disabled = not history.can_undo()
	redo_btn.disabled = not history.can_redo()


func _toggle_play() -> void:
	playing = not playing
	set_process(playing)


func _process(delta: float) -> void:
	stage.set_frame(stage.frame + delta * stage.clip.fps)
	timeline.frame = int(stage.frame)
	timeline.ensure_visible(timeline.frame)
	timeline.queue_redraw()


# ---------- histórico ----------
func _commit() -> void:
	history.commit(project)
	_refresh_status()


## Executa uma edição como uma entrada do histórico.
func _edit(label: String, fn: Callable, files: Variant = []) -> void:
	history.begin(project, label, files)
	fn.call()
	_commit()


func _undo() -> void:
	var l := history.undo(project)
	if l != "":
		_after_restore()
		status.text = "Desfeito: " + l


func _redo() -> void:
	var l := history.redo(project)
	if l != "":
		_after_restore()
		status.text = "Refeito: " + l


func _after_restore() -> void:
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
	_fit_stage()
	undo_btn.disabled = not history.can_undo()
	redo_btn.disabled = not history.can_redo()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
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
		p.pos = Vector2(200 + 120 * project.pieces.size(), 300)
		if project.add_piece(p):
			stage.refresh_structure()
			timeline.layout())


func _rotate(delta: float) -> void:
	if stage.selected == "":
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
	stage.mode = (stage.mode + 1) % 3
	mode_btn.text = ["Mover", "Âncora", "Cortar ✂"][stage.mode]
	stage.queue_redraw()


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


## Cria uma peça por imagem válida (uma única entrada no histórico).
func import_paths(paths: PackedStringArray) -> void:
	history.begin(project, "Importar imagem")
	var added := 0
	var rejected := 0
	for path in paths:
		var p := Piece.new()
		p.id = project.new_id("p")
		var info := ProjectIO.import_image(PROJECT_DIR, path, p.id)
		if info.is_empty():
			rejected += 1
			continue
		p.name = Limits.clean_name(path.get_file().get_basename(), "Peça")
		p.image = info["path"]
		p.size = Vector2(info["size"])
		p.pivot = p.size * 0.5
		p.pos = Vector2(project.canvas) * 0.5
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
