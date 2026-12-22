class_name EditMode
extends Control
## Modo edição: pincel, conta-gotas, tesoura, borracha e pincéis de propriedade
## (física, dureza, atração, repulsão, sucção, vazio) sobre o corpo da personagem.

signal mode_changed(active: bool)

enum Tool { BRUSH, DROPPER, SCISSORS, ERASER, PROP }

const PROPS: Array[BodyPaint.Prop] = [
	BodyPaint.Prop.PHYSICS, BodyPaint.Prop.HARDNESS, BodyPaint.Prop.ATTRACT, BodyPaint.Prop.REPEL,
	BodyPaint.Prop.SUCTION, BodyPaint.Prop.VOID, BodyPaint.Prop.CLEAR,
]
const PROP_KEYS: Array[String] = ["PHYSICS", "HARDNESS", "ATTRACT", "REPEL", "SUCTION", "VOID", "CLEAR"]
const TOOL_KEYS: Array[String] = ["BRUSH", "DROPPER", "SCISSORS", "ERASER", "PROP"]
const FONT := 22
const MIN_LASSO_STEP := 8.0

@export var paint: BodyPaint
@export var touch: TouchSystem
@export var stage: StageLayout
@export var tray: ItemTray
@export var rig: CharacterRig

var active := false
var tool := Tool.BRUSH
var color := Color(0.9, 0.2, 0.5)
var brush_size := 30.0
var hardness := 0.6
var strength := 0.8
var prop_index := 0
var slot := 1

var _finger := -1
var _last := Vector2.ZERO
var _lasso := PackedVector2Array()
var _line: Line2D
var _open: Button
var _panel: PanelContainer
var _status: Label
var _color_button: ColorPickerButton
var _tool_buttons: Array[Button] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line = Line2D.new()
	_line.width = 5.0
	_line.default_color = Color(1, 1, 1, 0.9)
	_line.closed = true
	_line.z_index = 90
	rig.add_child(_line)
	_build()


func _build() -> void:
	_open = _button(tr("EDIT_OPEN"), toggle)
	_open.anchor_left = 1.0
	_open.anchor_right = 1.0
	_open.offset_left = -230.0
	_open.offset_right = -20.0
	_open.offset_top = 330.0
	_open.offset_bottom = 390.0
	add_child(_open)
	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_panel)
	var box := VBoxContainer.new()
	_panel.add_child(box)
	var tools := _flow(box)
	var group := ButtonGroup.new()
	for i in TOOL_KEYS.size():
		var b := _button(tr("EDIT_TOOL_" + TOOL_KEYS[i]), func() -> void: tool = i as Tool)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == 0
		tools.add_child(b)
		_tool_buttons.append(b)
	tools.add_child(_button(tr("EDIT_UNDO"), func() -> void: _say(tr("EDIT_UNDONE") if paint.undo() else tr("EDIT_NOTHING"))))
	tools.add_child(_button(tr("EDIT_CLEAR"), func() -> void: paint.clear()))
	var settings := _flow(box)
	settings.add_child(_slider("EDIT_SIZE", 8.0, 120.0, brush_size, func(v: float) -> void: brush_size = v))
	settings.add_child(_slider("EDIT_HARDNESS", 0.0, 1.0, hardness, func(v: float) -> void: hardness = v))
	settings.add_child(_slider("EDIT_STRENGTH", 0.1, 1.0, strength, func(v: float) -> void: strength = v))
	_color_button = ColorPickerButton.new()
	_color_button.color = color
	_color_button.custom_minimum_size = Vector2(110, 60)
	_color_button.color_changed.connect(func(c: Color) -> void: color = c)
	settings.add_child(_color_button)
	var props_option := OptionButton.new()
	props_option.add_theme_font_size_override(&"font_size", FONT)
	for key in PROP_KEYS:
		props_option.add_item(tr("EDIT_PROP_" + key))
	props_option.item_selected.connect(func(i: int) -> void: prop_index = i)
	settings.add_child(props_option)
	var files := _flow(box)
	var slots := OptionButton.new()
	slots.add_theme_font_size_override(&"font_size", FONT)
	for i in BodyPaint.SLOTS:
		slots.add_item(tr("EDIT_SLOT") % (i + 1))
	slots.item_selected.connect(func(i: int) -> void: slot = i + 1)
	files.add_child(slots)
	files.add_child(_button(tr("EDIT_SAVE"), func() -> void: _say(tr("EDIT_SAVED") if paint.save_slot(slot) == OK else tr("EDIT_FAILED"))))
	files.add_child(_button(tr("EDIT_LOAD"), func() -> void: _say(tr("EDIT_LOADED") if paint.load_slot(slot) == OK else tr("EDIT_FAILED"))))
	var show_check := CheckButton.new()
	show_check.text = tr("EDIT_SHOW_PROPS")
	show_check.add_theme_font_size_override(&"font_size", FONT)
	show_check.toggled.connect(paint.show_properties)
	files.add_child(show_check)
	files.add_child(_button(tr("EDIT_EXIT"), toggle))
	_status = Label.new()
	_status.add_theme_font_size_override(&"font_size", FONT)
	box.add_child(_status)


func _flow(parent: Control) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override(&"h_separation", 8)
	parent.add_child(flow)
	return flow


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(110, 60)
	button.add_theme_font_size_override(&"font_size", FONT)
	button.pressed.connect(action)
	return button


func _slider(key: String, low: float, high: float, value: float, action: Callable) -> Control:
	var box := HBoxContainer.new()
	var label := Label.new()
	label.text = tr(key)
	label.add_theme_font_size_override(&"font_size", FONT)
	box.add_child(label)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = 0.01
	slider.value = value
	slider.custom_minimum_size = Vector2(180, 40)
	slider.focus_mode = Control.FOCUS_NONE
	slider.value_changed.connect(action)
	box.add_child(slider)
	return box


func _say(text: String) -> void:
	_status.text = text


func toggle() -> void:
	set_active(not active)


func set_active(value: bool) -> void:
	if value == active:
		return
	if value and not touch.enabled:
		return
	active = value
	_finger = -1
	_lasso.clear()
	_line.clear_points()
	touch.enabled = not value
	tray.visible = not value
	_panel.visible = value
	_open.visible = not value
	paint.show_properties(false)
	if value:
		await get_tree().process_frame
		stage.bottom_inset = _panel.size.y
	else:
		stage.bottom_inset = 0.0
	mode_changed.emit(value)


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventScreenTouch:
		if event.pressed and _finger == -1:
			_finger = event.index
			_begin(touch.to_character(event.position))
		elif not event.pressed and event.index == _finger:
			_end()
	elif event is InputEventScreenDrag and event.index == _finger:
		_move(touch.to_character(event.position))


func _begin(point: Vector2) -> void:
	_last = point
	match tool:
		Tool.DROPPER:
			_pick(point)
		Tool.SCISSORS:
			_lasso = PackedVector2Array([point])
			_line.points = _lasso
		_:
			paint.push_undo()
			_stamp(point)


func _move(point: Vector2) -> void:
	match tool:
		Tool.DROPPER:
			_pick(point)
		Tool.SCISSORS:
			if _lasso.is_empty() or _lasso[-1].distance_to(point) >= MIN_LASSO_STEP:
				_lasso.append(point)
				_line.points = _lasso
		_:
			var step := maxf(2.0, brush_size * 0.3)
			var distance := _last.distance_to(point)
			var count := int(distance / step)
			for i in range(1, count + 1):
				_stamp(_last.lerp(point, float(i) / count))
			if count > 0:
				_last = _last.move_toward(point, count * step)


func _end() -> void:
	_finger = -1
	match tool:
		Tool.SCISSORS:
			if _lasso.size() >= 3:
				paint.push_undo()
				paint.cut_polygon(_lasso)
			_lasso.clear()
			_line.clear_points()
		Tool.DROPPER:
			tool = Tool.BRUSH
			_tool_buttons[Tool.BRUSH].button_pressed = true


func _stamp(point: Vector2) -> void:
	match tool:
		Tool.BRUSH:
			paint.stamp_paint(point, brush_size, color, hardness, false)
		Tool.ERASER:
			paint.stamp_paint(point, brush_size, color, hardness, true)
		Tool.PROP:
			paint.stamp_props(point, brush_size, PROPS[prop_index], strength, hardness)


func _pick(point: Vector2) -> void:
	var picked := paint.pick_color(point)
	if picked.a == 0.0:
		var image := get_viewport().get_texture().get_image()
		var screen := rig.get_global_transform_with_canvas() * point
		var ratio := Vector2(image.get_size()) / get_viewport_rect().size
		var pixel := Vector2i((screen * ratio).clamp(Vector2.ZERO, Vector2(image.get_size()) - Vector2.ONE))
		picked = image.get_pixelv(pixel)
		picked.a = 1.0
	color = picked
	_color_button.color = picked
