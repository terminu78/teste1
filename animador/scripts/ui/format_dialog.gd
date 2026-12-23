class_name FormatDialog
extends ColorRect
## Formato da folha, quadros por segundo e duração.

signal closed
signal applied(opts: Dictionary) # {size: Vector2i, fit, fps, keep_time, length}

const SIZES := [["Personalizado", Vector2i.ZERO],
	["Horizontal 16:9 (1280 x 720)", Vector2i(1280, 720)], ["Horizontal Full HD (1920 x 1080)", Vector2i(1920, 1080)],
	["Vertical 9:16: Reels, TikTok, Shorts (1080 x 1920)", Vector2i(1080, 1920)], ["Vertical leve (720 x 1280)", Vector2i(720, 1280)],
	["Quadrado 1:1 (1080 x 1080)", Vector2i(1080, 1080)], ["Retrato 4:5: feed (1080 x 1350)", Vector2i(1080, 1350)],
	["Clássico 4:3 (960 x 720)", Vector2i(960, 720)]]
const RATES := [["Personalizado", 0], ["8: poucos desenhos", 8], ["12: desenho animado", 12], ["15", 15], ["24: cinema", 24],
	["25", 25], ["30: vídeo", 30], ["60: muito fluido", 60]]

var project: AnimProject
var clip: AnimClip
var size_box: OptionButton
var rate_box: OptionButton
var w: SpinBox
var h: SpinBox
var fps: SpinBox
var frames: SpinBox
var fit: CheckBox
var keep: CheckBox
var _info: Label
var _ok: Button


func _init(p: AnimProject, c: AnimClip) -> void:
	project = p
	clip = c
	color = Color(0.1, 0.1, 0.13, 0.97)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sc := ScrollContainer.new()
	sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(sc)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 560
	center.add_child(box)
	size_box = _option(box, "Formato da folha", SIZES)
	var row := HBoxContainer.new()
	box.add_child(row)
	w = _spin(row, "Largura", DocOps.MIN_SIDE, Limits.MAX_IMAGE_DIM, project.canvas.x)
	h = _spin(row, "Altura", DocOps.MIN_SIDE, Limits.MAX_IMAGE_DIM, project.canvas.y)
	fit = _check(box, "Ajustar as peças ao novo formato")
	rate_box = _option(box, "Quadros por segundo", RATES)
	row = HBoxContainer.new()
	box.add_child(row)
	fps = _spin(row, "FPS", 1, maxi(DocOps.MAX_FPS, clip.fps), clip.fps)
	frames = _spin(row, "Total de frames", 1, Limits.MAX_FRAMES, clip.length)
	keep = _check(box, "Manter a duração ao mudar os FPS")
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size.y = 84
	box.add_child(_info)
	_ok = _button(box, "Aplicar", apply)
	_button(box, "Cancelar", close)
	size_box.item_selected.connect(func(i):
		if i > 0:
			w.value = SIZES[i][1].x
			h.value = SIZES[i][1].y)
	rate_box.item_selected.connect(func(i): if i > 0: fps.value = RATES[i][1])
	fps.value_changed.connect(func(_v): _retime())
	keep.toggled.connect(func(_v): _retime())
	for s: SpinBox in [w, h, frames]:
		s.value_changed.connect(func(_v): _refresh())
	_refresh()


func _option(box: Node, title: String, items: Array) -> OptionButton:
	var l := Label.new()
	l.text = title
	box.add_child(l)
	var o := OptionButton.new()
	for i in items:
		o.add_item(i[0])
	o.custom_minimum_size.y = 56
	o.get_popup().add_theme_constant_override("v_separation", 18)
	box.add_child(o)
	return o


func _spin(row: Node, title: String, lo: int, hi: int, value: int) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.value = value
	s.prefix = title + ":"
	s.custom_minimum_size.y = 56
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(s)
	return s


func _check(box: Node, text: String) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = true
	c.custom_minimum_size.y = 52
	box.add_child(c)
	return c


func _button(box: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 64
	b.pressed.connect(cb)
	box.add_child(b)
	return b


func _retime() -> void:
	frames.value = DocOps.length_for(clip, int(fps.value)) if keep.button_pressed else clip.length
	_refresh()


func _refresh() -> void:
	var size_i := 0
	for i in range(1, SIZES.size()):
		if SIZES[i][1] == Vector2i(int(w.value), int(h.value)):
			size_i = i
	size_box.select(size_i)
	var rate_i := 0
	for i in range(1, RATES.size()):
		if RATES[i][1] == int(fps.value):
			rate_i = i
	rate_box.select(rate_i)
	var n := int(frames.value)
	var need := DocOps.length_for(clip, int(fps.value)) if keep.button_pressed else clip.length
	_ok.disabled = need > Limits.MAX_FRAMES
	_info.text = "%d frames a %d FPS = %.1f segundos" % [n, int(fps.value), n / fps.value]
	if _ok.disabled:
		_info.text = "Passaria de %d frames. Use menos FPS ou desmarque \"Manter a duração\"." % Limits.MAX_FRAMES
	elif n < need:
		_info.text += ". As chaves depois do frame %d serão apagadas (dá para desfazer)." % (n - 1)
	elif int(fps.value) < clip.fps and keep.button_pressed:
		_info.text += ". Com menos FPS, chaves muito próximas se juntam."


func apply() -> void:
	for s: SpinBox in [w, h, fps, frames]: # número digitado e ainda não confirmado
		if s.get_line_edit().has_focus():
			s.apply()
	if _ok.disabled:
		return
	applied.emit({"size": Vector2i(int(w.value), int(h.value)), "fit": fit.button_pressed,
		"fps": int(fps.value), "keep_time": keep.button_pressed, "length": int(frames.value)})
	close()


func close() -> void:
	closed.emit()
	queue_free()
