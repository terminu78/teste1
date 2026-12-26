class_name ProgressBox
extends ColorRect
## Aviso de trabalho demorado, com barra e Cancelar. `step` é entregue a quem trabalha:
## atualiza a barra, deixa a tela respirar e responde se deve continuar.

const SLICE := 50 # ms de trabalho entre duas telas

var _bar := ProgressBar.new()
var _label := Label.new()
var _stop := false
var _last := 0


func _init(text: String) -> void:
	color = Color(0.1, 0.1, 0.13, 0.85)
	_label.text = text


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 460
	center.add_child(box)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_label)
	_bar.max_value = 1.0
	_bar.step = 0.001
	_bar.custom_minimum_size.y = 32
	box.add_child(_bar)
	var b := Button.new()
	b.text = "Cancelar"
	b.custom_minimum_size.y = 60
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cancel)
	box.add_child(b)


func say(text: String) -> void:
	_label.text = text
	_bar.value = 0.0


func cancel() -> void:
	_stop = true


func step(part: float) -> bool:
	if Time.get_ticks_msec() - _last > SLICE:
		_bar.value = part
		await get_tree().process_frame
		_last = Time.get_ticks_msec()
	return not _stop
