extends Control
## Editor mínimo: palco + barra inferior (reproduzir, linha do tempo, +peça,
## chave de rotação, onion skin, master, salvar, exportar frames).

const PROJECT_DIR := "demo"

var project: AnimProject
var stage: Stage
var slider: HSlider
var label: Label
var playing := false


func _ready() -> void:
	var loaded := ProjectIO.load_project(PROJECT_DIR)
	project = loaded["project"] if loaded["project"] != null else AnimProject.create_default()
	stage = Stage.new()
	add_child(stage)
	var err := stage.setup(project, project.clips[0], PROJECT_DIR)
	if err != "":
		push_error(err)
	stage.selection_changed.connect(func(_id): _refresh_label())
	_build_bar()
	_fit_stage()
	resized.connect(_fit_stage)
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
	_btn(bar, "+Peça", _add_piece)
	_btn(bar, "Girar+", func(): _rotate(0.2))
	_btn(bar, "Girar-", func(): _rotate(-0.2))
	_btn(bar, "Master", _make_master_of_previous)
	_btn(bar, "Onion", func(): stage.onion_on = not stage.onion_on; stage.queue_redraw())
	_btn(bar, "Salvar", func(): label.text = "Salvo" if ProjectIO.save(project, PROJECT_DIR) == OK else "Erro ao salvar")
	_refresh_label()


func _btn(parent: Node, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(88, 88)
	b.pressed.connect(cb)
	parent.add_child(b)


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
