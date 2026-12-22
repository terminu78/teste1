class_name ItemTray
extends PanelContainer
## Barra de interações. Itens são arrastados; os demais botões, tocados.

signal bath_pressed
signal sleep_pressed
signal pose_pressed(id: StringName)

const SLOT := Vector2(100, 124)

@export var catalog: ItemCatalog
@export var fist: FistBump
@export var slap: SlapController
@export var grab: GrabController
@export var dance: DanceController
@export var cats: CatchGame
@export var room: RoomController

var _slots: Dictionary[Button, ItemData] = {}
var _split: Button
var _split_back: Button
var _slap_button: Button
var _grab_button: Button
var _rows: Dictionary[StringName, HBoxContainer] = {}


func _ready() -> void:
	var stack := MarginContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(stack)
	for id: StringName in [&"main", &"food", &"play", &"dance", &"prank", &"bath", &"sleep", &"pose"]:
		_rows[id] = _row(stack)
	_button(&"main", preload("res://art/items/cheese_bread.png"), "TRAY_FOOD").pressed.connect(show_row.bind(&"food"))
	_slot(&"main", catalog.kiss, "TRAY_KISS")
	_slot(&"main", catalog.pillow, "TRAY_PILLOW")
	_button(&"main", preload("res://art/items/heart.png"), "TRAY_PLAY").pressed.connect(show_row.bind(&"play"))
	_button(&"main", preload("res://art/items/bath.png"), "TRAY_BATH").pressed.connect(bath_pressed.emit)
	_button(&"main", preload("res://art/items/sleep.png"), "TRAY_SLEEP").pressed.connect(sleep_pressed.emit)
	_button(&"main", preload("res://art/items/pose.png"), "TRAY_POSE").pressed.connect(show_row.bind(&"pose"))
	_button(&"play", preload("res://art/items/fist.png"), "TRAY_FIST").pressed.connect(func() -> void: fist.ask())
	_slap_button = _button(&"play", preload("res://art/items/star.png"), "TRAY_SLAP")
	_slap_button.toggle_mode = true
	_slap_button.toggled.connect(_on_slap_toggled)
	slap.mode_changed.connect(func(on: bool) -> void: _slap_button.set_pressed_no_signal(on))
	_grab_button = _button(&"play", preload("res://art/items/heart.png"), "TRAY_GRAB")
	_grab_button.toggle_mode = true
	_grab_button.toggled.connect(_on_grab_toggled)
	grab.mode_changed.connect(func(on: bool) -> void: _grab_button.set_pressed_no_signal(on))
	_button(&"play", preload("res://art/items/pillow.png"), "TRAY_PRANK").pressed.connect(show_row.bind(&"prank"))
	_button(&"play", preload("res://art/items/heart.png"), "TRAY_DANCE").pressed.connect(show_row.bind(&"dance"))
	_button(&"play", preload("res://art/items/cat.png"), "TRAY_CATS").pressed.connect(func() -> void: cats.start())
	_button(&"play", preload("res://art/items/tile.png"), "TRAY_ROOM").pressed.connect(func() -> void: room.toggle())
	_button(&"play", null, "TRAY_BACK").pressed.connect(show_row.bind(&"main"))
	for style: StringName in [&"twerk", &"samba", &"ballet"]:
		_button(&"dance", preload("res://art/items/heart.png"), "TRAY_" + String(style).to_upper()).pressed.connect(func() -> void: dance.toggle(style))
	_button(&"dance", null, "TRAY_BACK").pressed.connect(show_row.bind(&"play"))
	_slot(&"prank", catalog.mallet, "TRAY_MALLET")
	_slot(&"prank", catalog.pie, "TRAY_PIE")
	_slot(&"prank", catalog.bucket, "TRAY_BUCKET")
	_slot(&"prank", catalog.anvil, "TRAY_ANVIL")
	_slot(&"prank", catalog.noodle, "TRAY_NOODLE")
	_slot(&"prank", catalog.umbrella, "TRAY_UMBRELLA")
	_button(&"prank", null, "TRAY_BACK").pressed.connect(show_row.bind(&"play"))
	for food in catalog.foods:
		_slot(&"food", food, "")
	_button(&"food", null, "TRAY_BACK").pressed.connect(show_row.bind(&"main"))
	_slot(&"bath", catalog.sponge, "TRAY_SPONGE")
	_slot(&"bath", catalog.shower, "TRAY_SHOWER")
	_button(&"bath", null, "TRAY_BATH_END").pressed.connect(bath_pressed.emit)
	_button(&"sleep", preload("res://art/items/wake.png"), "TRAY_WAKE").pressed.connect(sleep_pressed.emit)
	_button(&"pose", preload("res://art/items/turn.png"), "TRAY_TURN").pressed.connect(pose_pressed.emit.bind(&"turn"))
	_button(&"pose", preload("res://art/items/stretch.png"), "TRAY_STRETCH").pressed.connect(pose_pressed.emit.bind(&"stretch"))
	_split = _button(&"pose", preload("res://art/items/split.png"), "TRAY_SPLIT")
	_split.pressed.connect(pose_pressed.emit.bind(&"split"))
	_split_back = _button(&"pose", preload("res://art/items/split.png"), "TRAY_SPLIT_BACK")
	_split_back.pressed.connect(pose_pressed.emit.bind(&"split_back"))
	_button(&"pose", preload("res://art/items/pose.png"), "TRAY_SELFIE").pressed.connect(pose_pressed.emit.bind(&"selfie"))
	_button(&"pose", null, "TRAY_BACK").pressed.connect(pose_pressed.emit.bind(&"leave"))
	show_row(&"main")


## Espacate bloqueado mostra quanto falta.
func show_agility(value: float) -> void:
	var ready := value >= AgilitySystem.FULL
	_split.text = "TRAY_SPLIT" if ready else "%s %d%%" % [tr("TRAY_SPLIT"), floori(value)]
	_split.self_modulate.a = 1.0 if ready else 0.55
	_split_back.text = "TRAY_SPLIT_BACK" if ready else "%s %d%%" % [tr("TRAY_SPLIT_BACK"), floori(value)]
	_split_back.self_modulate.a = 1.0 if ready else 0.55


func show_row(id: StringName) -> void:
	# O modo de tapa não sobrevive fora da linha "Brincar".
	if id != &"play":
		slap.set_active(false)
		grab.set_active(false)
	for key in _rows:
		_rows[key].visible = key == id


# Tapinha e agarrar não ficam ligados ao mesmo tempo.
func _on_slap_toggled(on: bool) -> void:
	if on:
		grab.set_active(false)
	slap.set_active(on)


func _on_grab_toggled(on: bool) -> void:
	if on:
		slap.set_active(false)
	grab.set_active(on)


func current_row() -> StringName:
	for key in _rows:
		if _rows[key].visible:
			return key
	return &""


## Item arrastável sob o dedo, ou null.
func item_at(point: Vector2) -> ItemData:
	if not is_visible_in_tree():
		return null
	for slot in _slots:
		if slot.is_visible_in_tree() and slot.get_global_rect().has_point(point):
			return _slots[slot]
	return null


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(row)
	return row


func _slot(row: StringName, item: ItemData, text: String) -> void:
	_slots[_button(row, item.texture, text)] = item


func _button(row: StringName, icon: Texture2D, text: String) -> Button:
	var button := Button.new()
	button.custom_minimum_size = SLOT
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.icon = icon
	button.expand_icon = true
	button.text = text
	button.clip_text = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override(&"font_size", 22)
	_rows[row].add_child(button)
	return button
