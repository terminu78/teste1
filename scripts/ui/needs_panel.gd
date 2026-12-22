class_name NeedsPanel
extends VBoxContainer
## Barras das necessidades. Só redesenha quando um valor inteiro muda.

const ICONS: Array[Texture2D] = [
	preload("res://art/items/need_hunger.png"), preload("res://art/items/need_hygiene.png"),
	preload("res://art/items/need_energy.png"), preload("res://art/items/need_care.png"),
]
const COLORS: Array[Color] = [Color("e08a4a"), Color("68c2f4"), Color("ffd64c"), Color("ff5c96")]
const LOW_COLOR := Color("e5484d")
const LOW := 25.0

@export var needs: NeedsSystem

var _bars: Array[ProgressBar] = []
var _fills: Array[StyleBoxFlat] = []


func _ready() -> void:
	add_theme_constant_override(&"separation", 10)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.1, 0.07, 0.14, 0.85)
	back.set_corner_radius_all(14)
	for need: NeedsSystem.Need in NeedsSystem.Need.values():
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var icon := TextureRect.new()
		icon.texture = ICONS[need]
		icon.custom_minimum_size = Vector2(46, 46)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.step = 1.0
		bar.custom_minimum_size = Vector2(150, 28)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fill := StyleBoxFlat.new()
		fill.set_corner_radius_all(14)
		bar.add_theme_stylebox_override(&"fill", fill)
		bar.add_theme_stylebox_override(&"background", back)
		row.add_child(bar)
		add_child(row)
		_bars.append(bar)
		_fills.append(fill)
		_show(need, needs.value(need))
	needs.changed.connect(_show)


func _show(need: NeedsSystem.Need, value: float) -> void:
	_bars[need].value = value
	var color := LOW_COLOR if value < LOW else COLORS[need]
	if _fills[need].bg_color != color:
		_fills[need].bg_color = color
