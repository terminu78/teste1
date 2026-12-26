class_name SplitBox
extends ColorRect
## Tela "Separar": mostra o que foi entendido como personagem e como cenário e deixa
## corrigir com um clique (região parecida) ou riscando. Não altera o projeto.

signal finished(with_scene: bool)
signal cancelled

const ROW := 60.0

var split: SceneSplit
var frame := 0
var kind := SceneSplit.PERSON
var buttons := {}
var info: Label
var brush := 0.03          # raio do risco, fração do lado maior
var _load: Callable        # (quadro) -> Image
var _area: Control
var _image: ImageTexture
var _veil: ImageTexture    # o que é cenário aparece escuro
var _cut: ImageTexture     # recorte de verdade, em tamanho real
var _show_cut := false
var _back: Array[Dictionary] = [] # marcas de antes de cada correção
var _drawing := false
var _from := Vector2.ZERO
var _last := Vector2.ZERO
var _moved := false
var _busy := false


func _init(s: SceneSplit, loader: Callable) -> void:
	split = s
	_load = loader
	color = Color(0.13, 0.13, 0.16)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(box)
	info = Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.y = 52
	info.text = "O cenário está escurecido. Errou alguma parte? Escolha \"É personagem\" ou \"É cenário\" e clique nela, ou risque por cima."
	if split.clear:
		info.text = "Esta imagem já vem sem fundo: está tudo certo para recortar a personagem."
	box.add_child(info)
	_area = Control.new()
	_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_area.clip_contents = true
	_area.draw.connect(_draw_area)
	_area.gui_input.connect(_area_input)
	_area.resized.connect(_area.queue_redraw)
	box.add_child(_area)
	if split.count > 1:
		var r := _row(box)
		var l := Label.new()
		l.text = "Quadro 1 de %d" % split.count
		l.custom_minimum_size.x = 170
		r.add_child(l)
		var s := HSlider.new()
		s.max_value = split.count - 1
		s.focus_mode = Control.FOCUS_NONE
		s.custom_minimum_size = Vector2(420, ROW)
		s.value_changed.connect(func(v): l.text = "Quadro %d de %d" % [v + 1, split.count]; show_frame(int(v)))
		r.add_child(s)
		buttons["frame"] = s
	var row := _row(box)
	var group := ButtonGroup.new()
	for t in [["É personagem", SceneSplit.PERSON], ["É cenário", SceneSplit.SCENE]]:
		var k: int = t[1]
		var b := _button(row, t[0], func(): kind = k)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = k == kind
		buttons[k] = b
	var size_ := Label.new()
	size_.text = "  Pincel"
	row.add_child(size_)
	var pen := HSlider.new()
	pen.min_value = 0.006
	pen.max_value = 0.1
	pen.step = 0.002
	pen.value = brush
	pen.focus_mode = Control.FOCUS_NONE
	pen.custom_minimum_size = Vector2(150, ROW)
	pen.value_changed.connect(func(v): brush = v; _area.queue_redraw())
	row.add_child(pen)
	buttons["undo"] = _button(row, "Desfazer marca", undo)
	buttons["reset"] = _button(row, "Automático", reset)
	buttons["cut"] = _button(row, "Ver recorte", toggle_cut)
	buttons["cut"].toggle_mode = true
	row = _row(box)
	buttons["both"] = _button(row, "Separar os dois", func(): if not _busy: finished.emit(true))
	buttons["both"].disabled = split.clear
	buttons["one"] = _button(row, "Só a personagem", func(): if not _busy: finished.emit(false))
	buttons["cancel"] = _button(row, "Cancelar", func(): if not _busy: cancelled.emit())
	_sync()
	show_frame(0)


func _row(box: Node) -> HBoxContainer:
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size.y = ROW + 8
	box.add_child(sc)
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	sc.add_child(row)
	return row


func _button(row: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(120, ROW)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.pressed.connect(cb)
	var st := StyleBoxFlat.new()
	st.bg_color = Color("3b5bdb")
	st.set_corner_radius_all(3)
	for s in ["pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(s, st)
	row.add_child(b)
	return b


# ---------- imagem ----------
func show_frame(f: int) -> void:
	frame = f
	var img: Image = _load.call(f)
	_image = ImageTexture.create_from_image(img) if img != null else null
	_refresh()


func _refresh() -> void:
	var m := split.mask(frame)
	var d := PackedByteArray()
	d.resize(m.size() * 4)
	for i in m.size():
		var o := i * 4
		d[o] = 20
		d[o + 1] = 26
		d[o + 2] = 70
		d[o + 3] = clampi(roundi(105.0 - m[i] * 420.0), 0, 205)
	_veil = ImageTexture.create_from_image(Image.create_from_data(split.w, split.h, false, Image.FORMAT_RGBA8, d))
	_cut = null
	if _show_cut and _image != null:
		var img := _image.get_image()
		img.convert(Image.FORMAT_RGBA8)
		var out := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8)
		out.blit_rect_mask(img, split.full_mask(frame, img), Rect2i(Vector2i.ZERO, img.get_size()), Vector2i.ZERO)
		_cut = ImageTexture.create_from_image(out)
	_area.queue_redraw()


func toggle_cut() -> void:
	_show_cut = not _show_cut
	_refresh()


## Onde a imagem aparece dentro da área.
func image_rect() -> Rect2:
	var room := _area.size
	var k := minf(room.x / split.size.x, room.y / split.size.y)
	var s := Vector2(split.size) * k
	return Rect2((room - s) * 0.5, s)


func _draw_area() -> void:
	if _image == null:
		return
	var r := image_rect()
	if _cut != null:
		var q := 16.0
		for y in ceili(r.size.y / q):
			for x in ceili(r.size.x / q):
				_area.draw_rect(Rect2(r.position + Vector2(x, y) * q, Vector2(q, q)).intersection(r), Color(0.85, 0.85, 0.85) if (x + y) % 2 else Color(0.62, 0.62, 0.62))
		_area.draw_texture_rect(_cut, r, false)
	else:
		_area.draw_texture_rect(_image, r, false)
		_area.draw_texture_rect(_veil, r, false)
	if _drawing:
		_area.draw_arc(_last, brush * maxf(r.size.x, r.size.y), 0.0, TAU, 32, Color(0.3, 1, 0.4) if kind == SceneSplit.PERSON else Color(1, 0.4, 0.3), 3.0)


# ---------- marcas ----------
func _to_small(at: Vector2) -> Vector2:
	var r := image_rect()
	return (at - r.position) / r.size * Vector2(split.w, split.h)


func _area_input(event: InputEvent) -> void:
	if _busy:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and image_rect().has_point(event.position):
			_drawing = true
			_moved = false
			_from = event.position
			_last = _from
			_remember()
		elif not event.pressed and _drawing:
			_drawing = false
			if not _moved:
				split.paint_region(frame, _to_small(_from), kind)
			await _learn()
	elif event is InputEventMouseMotion and _drawing:
		if not _moved and event.position.distance_to(_from) < 6.0:
			return
		_moved = true
		_stroke(_last, event.position)
		_last = event.position
		_area.queue_redraw()


func _stroke(a: Vector2, b: Vector2) -> void:
	var p := _to_small(a)
	var q := _to_small(b)
	var r := brush * maxf(split.w, split.h)
	var n := maxi(1, ceili(p.distance_to(q) / maxf(r * 0.5, 0.5)))
	for i in n + 1:
		split.paint(frame, p.lerp(q, float(i) / n), r, kind)


func _remember() -> void:
	var was := {}
	for f in split.marks:
		was[f] = (split.marks[f] as PackedByteArray).duplicate()
	_back.append(was)
	if _back.size() > 30:
		_back.pop_front()


func undo() -> void:
	if _busy or _back.is_empty():
		return
	split.marks = _back.pop_back()
	await _learn()


func reset() -> void:
	if _busy or split.marks.is_empty():
		return
	_remember()
	split.marks = {}
	await _learn()


func _learn() -> void:
	_busy = true
	var was := info.text
	info.text = "Recalculando..."
	for i in 2:
		await get_tree().process_frame
	split.learn()
	_busy = false
	info.text = was
	_sync()
	_refresh()


func _sync() -> void:
	buttons["undo"].disabled = _back.is_empty()
	buttons["reset"].disabled = split.marks.is_empty()


func key(code: int, ctrl: bool) -> void:
	if ctrl and code == KEY_Z:
		undo()
	elif code == KEY_ESCAPE and not _busy:
		cancelled.emit()
