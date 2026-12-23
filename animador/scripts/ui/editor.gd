extends Control
## Editor mínimo: palco + barra inferior (reproduzir, linha do tempo, +peça,
## chave de rotação, onion skin, master, salvar, exportar frames).

const PROJECT_DIR := "demo"

var project: AnimProject
var stage: Stage
var slider: HSlider
var label: Label
var playing := false
var mode_btn: Button
var cut_btn: Button
var cut_removes := true


func _ready() -> void:
	var loaded := ProjectIO.load_project(PROJECT_DIR)
	project = loaded["project"] if loaded["project"] != null else AnimProject.create_default()
	stage = Stage.new()
	add_child(stage)
	var err := stage.setup(project, project.clips[0], PROJECT_DIR)
	if err != "":
		push_error(err)
	stage.selection_changed.connect(func(_id): _refresh_label())
	stage.anchor_dragged.connect(func(id, pv): PieceOps.move_pivot(project, id, pv); stage.queue_redraw())
	stage.cut_requested.connect(_on_cut)
	_build_bar()
	_fit_stage()
	resized.connect(_fit_stage)
	get_window().files_dropped.connect(import_paths) # arrastar e soltar (desktop)
	set_process(false)


func _build_bar() -> void:
	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.custom_minimum_size.y = 96
	bar.offset_top = -96
	add_child(bar)
	_btn(bar, "▶", _toggle_play)
	slider = HSlider.new()
	slider.min_value = 0
	slider.max_value = project.clips[0].length - 1
	slider.step = 1
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(func(v): stage.set_frame(v); _refresh_label())
	bar.add_child(slider)
	label = Label.new()
	label.custom_minimum_size.x = 260
	bar.add_child(label)
	_btn(bar, "Importar", _open_picker)
	mode_btn = _btn(bar, "Mover", _cycle_mode)
	cut_btn = _btn(bar, "Corte: tira", func():
		cut_removes = not cut_removes
		cut_btn.text = "Corte: tira" if cut_removes else "Corte: copia")
	_btn(bar, "+Peça", _add_piece)
	_btn(bar, "Girar+", func(): _rotate(0.2))
	_btn(bar, "Girar-", func(): _rotate(-0.2))
	_btn(bar, "Master", _make_master_of_previous)
	_btn(bar, "Onion", func(): stage.onion_on = not stage.onion_on; stage.queue_redraw())
	_btn(bar, "Salvar", func(): label.text = "Salvo" if ProjectIO.save(project, PROJECT_DIR) == OK else "Erro ao salvar")
	_refresh_label()


func _btn(parent: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(88, 88)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _fit_stage() -> void:
	var avail := size - Vector2(0, 96)
	var s := minf(avail.x / project.canvas.x, avail.y / project.canvas.y)
	stage.scale = Vector2(s, s)
	stage.position = (avail - Vector2(project.canvas) * s) * 0.5


func _refresh_label() -> void:
	label.text = "frame %d/%d  sel: %s" % [int(stage.frame), project.clips[0].length, stage.selected if stage.selected != "" else "-"]


func _toggle_play() -> void:
	playing = not playing
	set_process(playing)


func _process(delta: float) -> void:
	var c := project.clips[0]
	stage.set_frame(stage.frame + delta * c.fps)
	slider.set_value_no_signal(stage.frame)
	_refresh_label()


func _add_piece() -> void:
	var p := Piece.new()
	p.id = project.new_id("p")
	p.name = "Peça %s" % p.id
	p.pos = Vector2(200 + 120 * project.pieces.size(), 300)
	if project.add_piece(p):
		stage.refresh_structure()


func _rotate(delta: float) -> void:
	if stage.selected == "":
		return
	var p: Piece = project.pieces[stage.selected]
	var cur := project.clips[0].track(p.id, "r")
	stage.set_pose_key(p.id, "r", (cur.sample(stage.frame, p.rot) if cur else p.rot) + delta)


## Atalho de demonstração: a peça selecionada passa a ser slave da anterior.
func _make_master_of_previous() -> void:
	var i := project.piece_order.find(stage.selected)
	if i > 0 and project.set_master(stage.selected, project.piece_order[i - 1]):
		stage.refresh_structure()


# ---------- Importar imagem ----------
const IMAGE_FILTER := "*.png,*.jpg,*.jpeg,*.webp;Imagens"
var _fallback_dialog: FileDialog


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


## Cria uma peça por imagem válida. Arquivos inválidos são ignorados e contados.
func import_paths(paths: PackedStringArray) -> void:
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
		stage.refresh_structure()
	label.text = "Importadas: %d  rejeitadas: %d" % [added, rejected]


# ---------- Âncora e corte ----------
func _cycle_mode() -> void:
	stage.mode = (stage.mode + 1) % 3
	mode_btn.text = ["Mover", "Âncora", "Cortar ✂"][stage.mode]
	stage.queue_redraw()


func _on_cut(id: String, rect: Rect2i) -> void:
	var res := PieceOps.cut(project, PROJECT_DIR, id, rect, cut_removes)
	if res.has("error"):
		label.text = res["error"]
		return
	stage.invalidate_textures()
	stage.refresh_structure()
	label.text = "Recorte criado: %s" % res["id"]
