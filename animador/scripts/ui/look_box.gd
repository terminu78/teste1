class_name LookBox
extends PanelContainer
## Escolha do cenário e da pixelização, com o palco à vista.

signal scene_chosen(id: String)
signal photo_requested                # escolher a imagem de fundo no aparelho
signal pixel_changed(block: int, done: bool) # done = soltou o controle
signal closed

var slider: HSlider
var upload: Button
var cards := {}
var pics := {}
var _project: AnimProject
var _stage: Stage
var _label: Label
var _sliding := false


func _init(project: AnimProject, stage: Stage) -> void:
	_project = project
	_stage = stage


func _ready() -> void:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.1, 0.1, 0.13, 0.96)
	st.set_content_margin_all(8)
	add_theme_stylebox_override("panel", st)
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	var box := VBoxContainer.new()
	add_child(box)
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(sc)
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	sc.add_child(row)
	var group := ButtonGroup.new()
	for e in Backdrop.LIST:
		var id: String = e[0]
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		b.custom_minimum_size = Vector2(176, 126)
		b.text = e[1]
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_constant_override("outline_size", 6)
		b.pressed.connect(func():
			if id == Backdrop.PHOTO and _project.photo == "":
				refresh() # ainda não há imagem: continua no cenário atual
				photo_requested.emit()
			else:
				scene_chosen.emit(id))
		var pic := Backdrop.new(id)
		pic.position = Vector2(8, 6)
		pic.size = Vector2(160, 90)
		b.add_child(pic)
		pics[id] = pic
		row.add_child(b)
		# o nome fica embaixo da miniatura
		for s in ["normal", "hover", "pressed", "hover_pressed"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color("3b5bdb") if s.contains("pressed") else Color(0.22, 0.23, 0.28)
			sb.set_corner_radius_all(6)
			sb.content_margin_top = 96
			b.add_theme_stylebox_override(s, sb)
		cards[id] = b
	var line := HBoxContainer.new()
	box.add_child(line)
	upload = Button.new()
	upload.focus_mode = Control.FOCUS_NONE
	upload.custom_minimum_size = Vector2(230, 64)
	upload.pressed.connect(func(): photo_requested.emit())
	line.add_child(upload)
	_label = Label.new()
	_label.custom_minimum_size.x = 250
	line.add_child(_label)
	slider = HSlider.new()
	slider.max_value = PixelView.SIZES.size() - 1
	slider.step = 1
	slider.focus_mode = Control.FOCUS_NONE
	slider.custom_minimum_size = Vector2(160, 64)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(slider)
	var close := Button.new()
	close.text = "Fechar"
	close.focus_mode = Control.FOCUS_NONE
	close.custom_minimum_size = Vector2(120, 64)
	close.pressed.connect(func(): closed.emit())
	line.add_child(close)
	refresh()
	slider.drag_started.connect(func(): _sliding = true)
	slider.value_changed.connect(func(_v): _show(); pixel_changed.emit(_block(), not _sliding))
	slider.drag_ended.connect(func(_c): _sliding = false; pixel_changed.emit(_block(), true))


func _block() -> int:
	return PixelView.SIZES[int(slider.value)]


func _show() -> void:
	_label.text = "Imagem lisa" if _block() == 1 else "Pixelizada (pixel de %d)" % _block()


func refresh() -> void:
	pics[Backdrop.PHOTO].photo = _stage.photo()
	pics[Backdrop.PHOTO].queue_redraw()
	upload.text = "Enviar imagem de fundo" if _project.photo == "" else "Trocar imagem de fundo"
	for id in cards:
		(cards[id] as Button).set_pressed_no_signal(id == _project.scene)
	if not _sliding:
		_show_pixel()


func _show_pixel() -> void:
	var i := 0
	while i < PixelView.SIZES.size() - 1 and PixelView.SIZES[i] > _project.pixel:
		i += 1
	slider.set_value_no_signal(i)
	_show()
