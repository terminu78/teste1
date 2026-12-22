class_name BodyPaint
extends Node2D
## Camada de tinta sobre o corpo, com um mapa de propriedades por pixel.
## Tinta: RGBA. Propriedades (RGBA): R = física, G = dureza, B = campo (0,5 neutro; acima
## atrai, abaixo repele) e A = sucção (0,5) ou vazio (1). Resolução de 0,5 px por unidade.

signal swallowed(item: ItemData, point: Vector2)
signal changed

enum Prop { PHYSICS, HARDNESS, ATTRACT, REPEL, SUCTION, VOID, CLEAR }

## Canto superior esquerdo e tamanho da área, no espaço da personagem.
const ORIGIN := Vector2(-540, -1500)
const PX := 0.5
const SIZE := Vector2i(540, 780)
const NEUTRAL := 0.5
const MAX_UNDO := 6
const SLOTS := 3
const SAVE_DIR := "user://custom"
const VERSION := 1
const MAX_FILE := 4 * 1024 * 1024
const STIFFNESS := 120.0
const DAMPING := 7.0
const MAX_JIGGLE := 20.0
const MAX_KICK := 800.0
const SEARCH := 160.0
const PULL := 0.25
const MAX_PULL := 90.0
const SHADER := preload("res://shaders/body_paint.gdshader")

@export var rig: CharacterRig
@export var touch: TouchSystem
@export var drag: ItemDrag
@export var effects: Effects
@export var reactions: ReactionSystem

var paint: Image
var props: Image
var overlay: Image
var _paint_tex: ImageTexture
var _props_tex: ImageTexture
var _overlay_tex: ImageTexture
var _sprite: Sprite2D
var _overlay_sprite: Sprite2D
var _material: ShaderMaterial
var _undo: Array = []
var _dirty := false
var _wait := 0.0
var _has_field := false
var _offset := Vector2.ZERO
var _velocity := Vector2.ZERO


func _ready() -> void:
	paint = _blank(Color(0, 0, 0, 0))
	props = _blank(Color(0, 0, NEUTRAL, 0))
	overlay = _blank(Color(0, 0, 0, 0))
	_paint_tex = ImageTexture.create_from_image(paint)
	_props_tex = ImageTexture.create_from_image(props)
	_overlay_tex = ImageTexture.create_from_image(overlay)
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"props", _props_tex)
	_sprite = _make_sprite(_paint_tex, 35)
	_sprite.material = _material
	_overlay_sprite = _make_sprite(_overlay_tex, 36)
	_overlay_sprite.visible = false
	touch.touch_started.connect(func(_zone: TouchZone, point: Vector2) -> void: kick(point, Vector2(randf_range(-1, 1), -1) * 350.0))
	touch.slap_made.connect(func(_zone: TouchZone, point: Vector2) -> void: kick(point, Vector2(randf_range(-1, 1), -0.4) * 900.0))
	touch.grab_moved.connect(func(point: Vector2, motion: Vector2) -> void: kick(point, motion * 8.0))
	drag.dropped.connect(func(_item: ItemData, point: Vector2, velocity: Vector2) -> void: kick(point, velocity * 0.4))


func _blank(color: Color) -> Image:
	var image := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return image


func _make_sprite(texture: Texture2D, z: int) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.centered = false
	sprite.position = ORIGIN
	sprite.scale = Vector2.ONE / PX
	sprite.z_index = z
	sprite.z_as_relative = false
	add_child(sprite)
	return sprite


func show_properties(on: bool) -> void:
	_overlay_sprite.visible = on


func _to_px(point: Vector2) -> Vector2:
	return (point - ORIGIN) * PX


func _from_px(pixel: Vector2) -> Vector2:
	return pixel / PX + ORIGIN


func _inside(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < SIZE.x and y < SIZE.y


## 1 até a dureza, caindo a 0 na borda.
func _falloff(t: float, hardness: float) -> float:
	if t >= 1.0:
		return 0.0
	return 1.0 if t <= hardness else 1.0 - (t - hardness) / maxf(1.0 - hardness, 0.001)


func _bounds(center: Vector2, radius: float) -> Rect2i:
	var c := _to_px(center)
	var r := radius * PX
	var x0 := maxi(floori(c.x - r), 0)
	var y0 := maxi(floori(c.y - r), 0)
	var x1 := mini(ceili(c.x + r), SIZE.x - 1)
	var y1 := mini(ceili(c.y + r), SIZE.y - 1)
	return Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)


func stamp_paint(center: Vector2, radius: float, color: Color, hardness: float, erase: bool) -> void:
	var c := _to_px(center)
	var r := radius * PX
	var area := _bounds(center, radius)
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var a := _falloff(Vector2(x + 0.5, y + 0.5).distance_to(c) / r, hardness)
			if a <= 0.0:
				continue
			var old := paint.get_pixel(x, y)
			if erase:
				old.a *= 1.0 - a
				paint.set_pixel(x, y, old)
				continue
			var out_a := a + old.a * (1.0 - a)
			var rgb := (Vector3(color.r, color.g, color.b) * a + Vector3(old.r, old.g, old.b) * old.a * (1.0 - a)) / maxf(out_a, 0.0001)
			paint.set_pixel(x, y, Color(rgb.x, rgb.y, rgb.z, out_a))
	_dirty = true


func stamp_props(center: Vector2, radius: float, prop: Prop, strength: float, hardness: float) -> void:
	var c := _to_px(center)
	var r := radius * PX
	var area := _bounds(center, radius)
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var a := _falloff(Vector2(x + 0.5, y + 0.5).distance_to(c) / r, hardness)
			if a <= 0.0:
				continue
			var p := props.get_pixel(x, y)
			match prop:
				Prop.PHYSICS:
					p.r = lerpf(p.r, strength, a)
				Prop.HARDNESS:
					p.g = lerpf(p.g, strength, a)
				Prop.ATTRACT:
					p.b = lerpf(p.b, NEUTRAL + strength * 0.5, a)
				Prop.REPEL:
					p.b = lerpf(p.b, NEUTRAL - strength * 0.5, a)
				Prop.SUCTION:
					if a >= 0.5:
						p.a = 0.5
				Prop.VOID:
					if a >= 0.5:
						p.a = 1.0
				Prop.CLEAR:
					p = Color(lerpf(p.r, 0.0, a), lerpf(p.g, 0.0, a), lerpf(p.b, NEUTRAL, a), 0.0 if a >= 0.5 else p.a)
			props.set_pixel(x, y, p)
			overlay.set_pixel(x, y, _tint(p))
	if prop == Prop.ATTRACT or prop == Prop.REPEL:
		_has_field = true
	elif prop == Prop.CLEAR:
		_has_field = _scan_field()
	_dirty = true


## Apaga a tinta dentro de um laço (tesoura).
func cut_polygon(points: PackedVector2Array) -> void:
	if points.size() < 3:
		return
	var px := PackedVector2Array()
	var low := INF
	var high := -INF
	for point in points:
		var p := _to_px(point)
		px.append(p)
		low = minf(low, p.y)
		high = maxf(high, p.y)
	for y in range(maxi(floori(low), 0), mini(ceili(high) + 1, SIZE.y)):
		var yc := y + 0.5
		var xs: Array[float] = []
		for i in px.size():
			var a := px[i]
			var b := px[(i + 1) % px.size()]
			if (a.y <= yc) != (b.y <= yc):
				xs.append(a.x + (yc - a.y) / (b.y - a.y) * (b.x - a.x))
		xs.sort()
		for k in range(0, xs.size() - 1, 2):
			for x in range(maxi(ceili(xs[k]), 0), mini(floori(xs[k + 1]) + 1, SIZE.x)):
				paint.set_pixel(x, y, Color(0, 0, 0, 0))
	_dirty = true


func pick_color(point: Vector2) -> Color:
	var pixel := _to_px(point)
	if _inside(int(pixel.x), int(pixel.y)):
		var color := paint.get_pixel(int(pixel.x), int(pixel.y))
		if color.a > 0.05:
			return Color(color.r, color.g, color.b, 1.0)
	return Color(0, 0, 0, 0)


func props_at(point: Vector2) -> Color:
	var pixel := _to_px(point)
	if not _inside(int(pixel.x), int(pixel.y)):
		return Color(0, 0, NEUTRAL, 0)
	return props.get_pixel(int(pixel.x), int(pixel.y))


func is_void(point: Vector2) -> bool:
	return props_at(point).a > 0.75


func _tint(p: Color) -> Color:
	if p.a > 0.75:
		return Color(0.1, 0.1, 0.1, 0.75)
	if p.a > 0.25:
		return Color(0.7, 0.2, 0.9, 0.6)
	if p.b > 0.6:
		return Color(0.2, 0.5, 1.0, 0.55)
	if p.b < 0.4:
		return Color(1.0, 0.3, 0.2, 0.55)
	if p.g > 0.05:
		return Color(0.7, 0.7, 0.7, 0.5)
	if p.r > 0.05:
		return Color(0.3, 0.9, 0.4, 0.5)
	return Color(0, 0, 0, 0)


func _rebuild_overlay() -> void:
	for y in SIZE.y:
		for x in SIZE.x:
			overlay.set_pixel(x, y, _tint(props.get_pixel(x, y)))
	_has_field = _scan_field()
	_dirty = true


func _scan_field() -> bool:
	for y in range(0, SIZE.y, 2):
		for x in range(0, SIZE.x, 2):
			if absf(props.get_pixel(x, y).b - NEUTRAL) > 0.1:
				return true
	return false


# --- Campos: atração e repulsão de itens arrastados -------------------------------

## Centro ponderado das regiões de atração (1) ou repulsão (-1) perto do ponto.
func _field_center(point: Vector2, direction: float) -> Variant:
	var c := _to_px(point)
	var r := int(SEARCH * PX)
	var sum := Vector2.ZERO
	var weight := 0.0
	for y in range(maxi(int(c.y) - r, 0), mini(int(c.y) + r, SIZE.y), 4):
		for x in range(maxi(int(c.x) - r, 0), mini(int(c.x) + r, SIZE.x), 4):
			var v := (props.get_pixel(x, y).b - NEUTRAL) * 2.0 * direction
			if v > 0.1:
				sum += Vector2(x, y) * v
				weight += v
	return _from_px(sum / weight) if weight > 0.0 else null


## Quanto o campo move um item arrastado: para o centro da atração ou para longe da repulsão.
func drag_offset(point: Vector2) -> Vector2:
	if not _has_field:
		return Vector2.ZERO
	var attract: Variant = _field_center(point, 1.0)
	if attract != null:
		return ((attract as Vector2) - point).limit_length(MAX_PULL / PULL) * PULL
	var repel: Variant = _field_center(point, -1.0)
	if repel != null:
		return (point - (repel as Vector2)).limit_length(MAX_PULL / PULL) * PULL
	return Vector2.ZERO


## Decide o destino de um item solto. Dicionário vazio: foi absorvido, atravessou ou foi rebatido.
func judge_drop(item: ItemData, point: Vector2) -> Dictionary:
	var p := props_at(point)
	if p.a > 0.75:
		return {}
	if p.a > 0.25:
		swallowed.emit(item, point)
		effects.burst(&"star", point)
		reactions.trigger(&"swallow")
		return {}
	if (p.b - NEUTRAL) * 2.0 < -0.3:
		effects.burst(&"feather", point)
		reactions.trigger(&"repel")
		return {}
	if _has_field:
		point += drag_offset(point)
	return {"point": point}


# --- Física da tinta ------------------------------------------------------------------

func kick(point: Vector2, impulse: Vector2) -> void:
	var soft := 0.0
	for offset in [Vector2.ZERO, Vector2(40, 0), Vector2(-40, 0), Vector2(0, 40), Vector2(0, -40)]:
		var p := props_at(point + offset)
		soft = maxf(soft, p.r * (1.0 - p.g * 0.85))
	if soft > 0.02:
		_velocity = (_velocity + impulse * soft).limit_length(MAX_KICK)


func _physics_process(delta: float) -> void:
	if _offset.length_squared() > 0.0001 or _velocity.length_squared() > 0.01:
		_velocity += (-STIFFNESS * _offset - DAMPING * _velocity) * delta
		_offset = (_offset + _velocity * delta).limit_length(MAX_JIGGLE)
		_material.set_shader_parameter(&"jiggle", _offset * PX / Vector2(SIZE))
	elif _offset != Vector2.ZERO:
		_offset = Vector2.ZERO
		_velocity = Vector2.ZERO
		_material.set_shader_parameter(&"jiggle", Vector2.ZERO)
	_wait -= delta
	if _dirty and _wait <= 0.0:
		_wait = 0.033
		_dirty = false
		_paint_tex.update(paint)
		_props_tex.update(props)
		_overlay_tex.update(overlay)
		changed.emit()


# --- Desfazer, limpar, salvar e carregar --------------------------------------------

func push_undo() -> void:
	_undo.append([paint.duplicate(), props.duplicate()])
	if _undo.size() > MAX_UNDO:
		_undo.pop_front()


func undo() -> bool:
	if _undo.is_empty():
		return false
	var state: Array = _undo.pop_back()
	paint = state[0]
	props = state[1]
	_rebuild_overlay()
	return true


func clear() -> void:
	push_undo()
	paint.fill(Color(0, 0, 0, 0))
	props.fill(Color(0, 0, NEUTRAL, 0))
	overlay.fill(Color(0, 0, 0, 0))
	_has_field = false
	_dirty = true


func _slot_base(slot: int) -> String:
	return "%s/slot%d" % [SAVE_DIR, clampi(slot, 1, SLOTS)]


func save_slot(slot: int) -> Error:
	var base := _slot_base(slot)
	var error := DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	if error != OK:
		return error
	for pair in [[paint, "_paint.png"], [props, "_props.png"]]:
		error = (pair[0] as Image).save_png(base + pair[1])
		if error != OK:
			return error
	var file := FileAccess.open(base + ".json", FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify({
		"version": VERSION, "size": [SIZE.x, SIZE.y],
		"paint_sha": FileAccess.get_sha256(base + "_paint.png"),
		"props_sha": FileAccess.get_sha256(base + "_props.png"),
	}))
	return OK


func load_slot(slot: int) -> Error:
	var base := _slot_base(slot)
	if not FileAccess.file_exists(base + ".json"):
		return ERR_FILE_NOT_FOUND
	var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(base + ".json"))
	if not (meta is Dictionary) or meta.get("version") != VERSION:
		return ERR_FILE_CORRUPT
	var saved_size: Variant = meta.get("size")
	# O JSON devolve números como float; compara por valor.
	if not (saved_size is Array) or saved_size.size() != 2 or int(saved_size[0]) != SIZE.x or int(saved_size[1]) != SIZE.y:
		return ERR_FILE_CORRUPT
	var loaded: Array[Image] = []
	for pair in [["_paint.png", "paint_sha"], ["_props.png", "props_sha"]]:
		var path: String = base + pair[0]
		if not FileAccess.file_exists(path) or FileAccess.get_sha256(path) != meta.get(pair[1]):
			return ERR_FILE_CORRUPT
		var bytes := FileAccess.get_file_as_bytes(path)
		if bytes.is_empty() or bytes.size() > MAX_FILE:
			return ERR_FILE_CORRUPT
		var image := Image.new()
		if image.load_png_from_buffer(bytes) != OK or image.get_size() != Vector2i(SIZE):
			return ERR_FILE_CORRUPT
		image.convert(Image.FORMAT_RGBA8)
		loaded.append(image)
	push_undo()
	paint = loaded[0]
	props = loaded[1]
	_rebuild_overlay()
	return OK
