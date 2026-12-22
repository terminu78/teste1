class_name SpringTuner
extends PanelContainer
## Tela de ajuste das molas em tempo real. Criada pelo HUD só em compilações de teste.

const PUSH := Vector2(260, -160)

var _rig: CharacterRig
var _springs: SpringSystem
var _idle: IdleAnimator
var _overlay: BoneOverlay
var _store := SpringTuningStore.new()
var _profiles: Array[SpringProfile] = []
var _defaults: Array[Dictionary] = []
var _current: SpringProfile
var _sliders: Dictionary[StringName, HSlider] = {}
var _values: Dictionary[StringName, Label] = {}
var _selector: OptionButton
var _status: Label


func setup(rig: CharacterRig, springs: SpringSystem, idle: IdleAnimator) -> void:
	_rig = rig
	_springs = springs
	_idle = idle
	_profiles = rig.data.spring_profiles()
	for profile in _profiles:
		var values := {}
		for property in SpringProfile.TUNABLE:
			values[property] = profile.get(property)
		_defaults.append(values)
	if not OS.has_feature("editor"):
		_store.load_into(_profiles)
	_overlay = BoneOverlay.new()
	_overlay.rig = rig
	_overlay.visible = false
	rig.add_child(_overlay)
	_create_controls()
	_select(0)
	hidden.connect(_on_hidden)


func _create_controls() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.07, 0.14, 0.88)
	style.set_content_margin_all(28)
	style.content_margin_bottom = 60
	add_theme_stylebox_override(&"panel", style)
	var ui_theme := Theme.new()
	ui_theme.default_font_size = 32
	for state: Array in [["normal", Color("4a3a5c")], ["hover", Color("4a3a5c")], ["pressed", Color("9360a8")]]:
		var button_style := StyleBoxFlat.new()
		button_style.bg_color = state[1]
		button_style.set_corner_radius_all(14)
		button_style.set_content_margin_all(16)
		ui_theme.set_stylebox(state[0], &"Button", button_style)
		ui_theme.set_stylebox(state[0], &"OptionButton", button_style)
	theme = ui_theme
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 14)
	add_child(box)

	_selector = OptionButton.new()
	_selector.custom_minimum_size.y = 88
	_selector.get_popup().add_theme_font_size_override(&"font_size", 42)
	for profile in _profiles:
		_selector.add_item("SPRING_" + String(profile.id).to_upper())
	_selector.item_selected.connect(_select)
	box.add_child(_selector)

	for property in SpringProfile.TUNABLE:
		var limit := SpringProfile.LIMITS[property]
		var slider := _add_slider(box, "TUNE_" + String(property).to_upper(), limit.x, limit.y, _on_slider.bind(property))
		_sliders[property] = slider
		_values[property] = slider.get_parent().get_child(2)
	_add_slider(box, "TUNE_SIMULATED_TILT", -1.0, 1.0, func(value: float) -> void: _springs.simulated_tilt = value).add_to_group(&"tilt_slider")

	var tests := _add_row(box)
	_add_button(tests, "TUNE_PUSH", func() -> void: _springs.push_profile(_current, PUSH))
	_add_toggle(tests, "TUNE_SWAY", func(on: bool) -> void: _idle.test_sway = on)
	_add_toggle(tests, "TUNE_BONES", func(on: bool) -> void: _overlay.visible = on)
	var files := _add_row(box)
	_add_button(files, "TUNE_RESTORE", _restore)
	_add_button(files, "TUNE_COPY", _copy)
	_add_button(files, "TUNE_SAVE", _save)
	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_status)


func _add_row(box: VBoxContainer) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 14)
	box.add_child(row)
	return row


func _add_slider(box: VBoxContainer, text: String, low: float, high: float, on_change: Callable) -> HSlider:
	var row := _add_row(box)
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = 330
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = 0.01 if high <= 5.0 else 0.5
	slider.custom_minimum_size.y = 62
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value = clampf(0.0, low, high)
	row.add_child(slider)
	var value := Label.new()
	value.custom_minimum_size.x = 110
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.text = "%.2f" % slider.value
	row.add_child(value)
	slider.value_changed.connect(func(number: float) -> void:
		value.text = "%.2f" % number
		on_change.call(number))
	return slider


func _add_button(row: HBoxContainer, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 88
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	row.add_child(button)


func _add_toggle(row: HBoxContainer, text: String, action: Callable) -> void:
	var button := Button.new()
	button.toggle_mode = true
	button.text = text
	button.custom_minimum_size.y = 88
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.toggled.connect(action)
	hidden.connect(func() -> void: button.button_pressed = false)
	row.add_child(button)


func _select(index: int) -> void:
	_current = _profiles[index]
	_overlay.highlighted = _current
	for property in SpringProfile.TUNABLE:
		_sliders[property].set_value_no_signal(_current.get(property))
		_values[property].text = "%.2f" % _current.get(property)


func _on_slider(value: float, property: StringName) -> void:
	_current.set_checked(property, value)
	_status.text = ""


func _restore() -> void:
	var index := _profiles.find(_current)
	for property in SpringProfile.TUNABLE:
		_current.set(property, _defaults[index][property])
	_select(index)
	_springs.reset()
	_status.text = "TUNE_RESTORED"


func _copy() -> void:
	DisplayServer.clipboard_set(SpringTuningStore.to_text(_profiles))
	_status.text = "TUNE_COPIED"


func _save() -> void:
	_status.text = "TUNE_SAVED" if _store.save(_profiles) == OK else "TUNE_SAVE_FAILED"


func _on_hidden() -> void:
	_status.text = ""
	for slider: HSlider in get_tree().get_nodes_in_group(&"tilt_slider"):
		slider.value = 0.0
