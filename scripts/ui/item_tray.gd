class_name ItemTray
extends PanelContainer
## Barra de interações. Itens são arrastados; os demais botões, tocados.

const SLOT := Vector2(132, 124)

@export var catalog: ItemCatalog
@export var fist: FistBump

var _slots: Dictionary[Button, ItemData] = {}
var _main: HBoxContainer
var _foods: HBoxContainer


func _ready() -> void:
	var stack := MarginContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(stack)
	_main = _row(stack)
	_foods = _row(stack)
	_foods.visible = false
	_button(_main, preload("res://art/items/cheese_bread.png"), "TRAY_FOOD").pressed.connect(show_foods.bind(true))
	_slots[_button(_main, catalog.kiss.texture, "TRAY_KISS")] = catalog.kiss
	_slots[_button(_main, catalog.pillow.texture, "TRAY_PILLOW")] = catalog.pillow
	_button(_main, preload("res://art/items/fist.png"), "TRAY_FIST").pressed.connect(func() -> void: fist.ask())
	for food in catalog.foods:
		_slots[_button(_foods, food.texture, "")] = food
	var back := _button(_foods, null, "TRAY_BACK")
	back.pressed.connect(show_foods.bind(false))


func show_foods(on: bool) -> void:
	_foods.visible = on
	_main.visible = not on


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
	row.add_theme_constant_override(&"separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(row)
	return row


func _button(row: HBoxContainer, icon: Texture2D, text: String) -> Button:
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
	button.add_theme_font_size_override(&"font_size", 28)
	row.add_child(button)
	return button
