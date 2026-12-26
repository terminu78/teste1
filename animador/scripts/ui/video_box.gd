class_name VideoBox
extends ColorRect
## Pergunta que trecho do vídeo abrir e com quantos quadros por segundo.

signal chosen(cut: Dictionary)
signal cancelled

var _name := ""
var _start := SpinBox.new()
var _span := SpinBox.new()
var _fps := OptionButton.new()
var _note := Label.new()


func _init(file: String) -> void:
	_name = file
	color = Color(0.1, 0.1, 0.13, 0.97)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 520
	center.add_child(box)
	var l := Label.new()
	l.text = "Abrir um trecho de \"%s\"" % _name
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 520
	box.add_child(l)
	_row(box, "Começar no segundo", _start, 0.0, 86000.0, 0.0)
	_row(box, "Duração (segundos)", _span, 0.1, VideoImport.MAX_SECONDS, 5.0)
	var h := HBoxContainer.new()
	var t := Label.new()
	t.text = "Quadros por segundo"
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	for v in [8, 12, 15, 24, 30]:
		_fps.add_item(str(v), v)
	_fps.select(1)
	_fps.focus_mode = Control.FOCUS_NONE
	_fps.custom_minimum_size = Vector2(180, 52)
	_fps.item_selected.connect(func(_i): _tell())
	h.add_child(_fps)
	box.add_child(h)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size = Vector2(520, 60)
	box.add_child(_note)
	_button(box, "Abrir", func(): chosen.emit(cut()))
	_button(box, "Cancelar", func(): cancelled.emit())
	_tell()


func cut() -> Dictionary:
	_start.apply()
	_span.apply()
	return {"start": _start.value, "seconds": _span.value, "fps": _fps.get_selected_id()}


func _row(box: Control, text: String, s: SpinBox, lo: float, hi: float, v: float) -> void:
	var h := HBoxContainer.new()
	var t := Label.new()
	t.text = text
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	s.min_value = lo
	s.max_value = hi
	s.step = 0.1
	s.value = v
	s.custom_minimum_size = Vector2(180, 52)
	s.value_changed.connect(func(_v): _tell())
	h.add_child(s)
	box.add_child(h)


func _button(box: Control, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 60
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	box.add_child(b)


func _tell() -> void:
	var n := ceili(_span.value * _fps.get_selected_id())
	_note.text = "%d quadros. Menos quadros = mais nitidez e mais rapidez." % n
	if n > Limits.MAX_GIF_FRAMES:
		_note.text = "Passa do limite: abro só os primeiros %d quadros. Diminua a duração ou os quadros por segundo." % Limits.MAX_GIF_FRAMES
