class_name Backdrop
extends CanvasLayer
## Céu fixo e duas camadas de prédios com paralaxe.

const W := 1600.0

var level: Level
var drift := 0.0
var theme := "" ## "", sonho, parque, lixao ou shopping
var _sky := TextureRect.new()
var _far: TextureRect
var _near: TextureRect


func _ready() -> void:
	layer = -10
	_sky.texture = load("res://art/fundo/ceu.png")
	_sky.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sky.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(_sky)
	_sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_far = _strip("longe")
	_near = _strip("perto")


func set_theme(to: String) -> void:
	if to == theme:
		return
	theme = to
	if to == "casa": # pela janela, a cidade
		to = ""
	var pre := "res://art/fundo/" + (to + "_" if to != "" else "")
	_sky.texture = load(pre + "ceu.png")
	_far.texture = load(pre + "longe.png")
	_near.texture = load(pre + "perto.png")


func _strip(file: String) -> TextureRect:
	var r := TextureRect.new()
	r.texture = load("res://art/fundo/%s.png" % file)
	r.stretch_mode = TextureRect.STRETCH_TILE
	add_child(r)
	return r


func _process(delta: float) -> void:
	var view := get_viewport().get_visible_rect().size
	var c := Vector2.ZERO
	if level != null:
		c = level.camera.get_screen_center_position() - Vector2(0, level.bottom - 360.0)
	else:
		drift += delta * 40.0
		c.x = drift
	for pair: Array in [[_far, 0.12, 40.0], [_near, 0.3, 70.0]]:
		var r: TextureRect = pair[0]
		r.size = Vector2(view.x + W, 620)
		r.position = Vector2(-fposmod(c.x * pair[1], W), view.y - 620.0 + pair[2] - c.y * pair[1] * 0.5)
