class_name Hud
extends CanvasLayer
## Corações, café, vida do chefe, diálogos, avisos, menus e cortina.

signal advanced
signal choice(id: String)
signal summon(index: int)

const CUPS := Player.MAX_COFFEE / Player.CUP

var fade := ColorRect.new()
var touch := TouchControls.new()
var talking := false
var _hearts: Array[TextureRect] = []
var _gold: Array[TextureRect] = [] ## por cima dos vermelhos
var _lives := Label.new()
var _sodas: Array[TextureRect] = []
var _boss_name: Label
var _wave: Label
var _coins: Label
var _shop := HBoxContainer.new() ## cartas dos gatinhos, só na arena
var _cards: Array[Button] = []
var _cups: Array[TextureRect] = []
var _face: TextureRect
var _at_home := false
var _status := Control.new()
var _bar := ProgressBar.new()
var _bar_box := VBoxContainer.new()
var _toast := Label.new()
var _talk := PanelContainer.new()
var _name := Label.new()
var _line := Label.new()
var _menu := Control.new()
var _pause := Button.new()
var _theme := Theme.new()
var _typing: Tween
var _toasting: Tween
var _tex := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	_make_theme()
	for n in ["coracao", "coracao_vazio", "cafe", "cafe_vazio", "coracao_ouro", "coracao_ouro_vazio"]:
		_tex[n] = Sprites.item(n)
	_full(_status)
	for i in Player.MAX_HP:
		_hearts.append(_icon(Vector2(24 + i * 44, 20), 46))
	for i in Player.MAX_HP:
		_gold.append(_icon(Vector2(31 + i * 44, 17), 32))
	for i in CUPS:
		_cups.append(_icon(Vector2(26 + i * 40, 70), 38))
	var face := _icon(Vector2(22, 114), 42)
	_face = face
	face.texture = load("res://art/corpo/cabeca.png")
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_lives = _label("", 26)
	_lives.position = Vector2(70, 119)
	_status.add_child(_lives)
	for i in Game.SODAS.size():
		var can := _icon(Vector2(26 + i * 34, 164), 40)
		can.texture = Sprites.item("refri_%d" % i)
		can.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		can.size.x = 32
		_sodas.append(can)
	_bar_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_bar_box.offset_left = -250
	_bar_box.offset_right = 250
	_bar_box.offset_top = 22
	_boss_name = _label("", 24)
	_bar_box.add_child(_boss_name)
	_bar.custom_minimum_size = Vector2(500, 20)
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar_box.add_child(_bar)
	_status.add_child(_bar_box)
	_make_shop()
	_pause.text = "II"
	_pause.focus_mode = Control.FOCUS_NONE
	_pause.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_pause.offset_left = -84
	_pause.offset_right = -24
	_pause.offset_top = 20
	_pause.offset_bottom = 76
	_pause.pressed.connect(func() -> void: choice.emit("pause"))
	_status.add_child(_pause)
	add_child(touch)
	touch.visible = false
	_toast = _label("", 30)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast.offset_left = -400
	_toast.offset_right = 400
	_toast.offset_top = 150
	_toast.modulate.a = 0.0
	_toast.add_theme_constant_override("outline_size", 10)
	add_child(_toast)
	_make_talk()
	fade.color = Color(0.03, 0.02, 0.08, 0.0)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_full(fade)
	_full(_menu)
	Game.touch_changed.connect(func() -> void: touch.visible = Game.touch and _status.visible and not talking and _menu.get_child_count() == 0)
	_fit()
	get_viewport().size_changed.connect(_fit)
	show_status(false)


## Ajusta larguras fixas à tela (deitada ou em pé).
func _fit() -> void:
	var w := get_viewport().get_visible_rect().size.x
	var talk_w := minf(430.0, w / 2.0 - 16.0)
	_talk.offset_left = -talk_w
	_talk.offset_right = talk_w
	_toast.offset_left = -w / 2.0
	_toast.offset_right = w / 2.0
	_bar_box.offset_top = 22.0 if w > 1000.0 else 118.0
	_wave.offset_top = 20.0 if w > 1000.0 else 84.0
	# deitada: embaixo, entre a alavanca e os botões; em pé: em cima
	_shop.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM if w > 1000.0 else Control.PRESET_CENTER_TOP)
	_shop.offset_left = -205
	_shop.offset_right = 205
	_shop.offset_top = -106.0 if w > 1000.0 else 214.0
	_shop.offset_bottom = _shop.offset_top + 94.0


func _full(c: Control) -> void:
	add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if c != fade:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.theme = _theme


func _label(text: String, size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.theme = _theme
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color("08070a"))
	l.add_theme_constant_override("outline_size", 8)
	return l


func _icon(at: Vector2, side: float) -> TextureRect:
	var t := TextureRect.new()
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.position = at
	t.size = Vector2(side, side)
	_status.add_child(t)
	return t


func _style(bg: Color, border: Color, width := 4, margin := 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(12)
	s.set_content_margin_all(margin)
	return s


func _make_theme() -> void:
	_theme.default_font = load("res://fonts/LilitaOne.ttf")
	_theme.default_font_size = 26
	var ink := Color("08070a")
	_theme.set_stylebox("normal", "Button", _style(Color("d92a72"), ink))
	_theme.set_stylebox("hover", "Button", _style(Color("f0418a"), ink))
	_theme.set_stylebox("pressed", "Button", _style(Color("a51a53"), ink))
	_theme.set_stylebox("focus", "Button", _style(Color(0, 0, 0, 0), Color("ffe24d")))
	_theme.set_color("font_color", "Button", Color.WHITE)
	_theme.set_stylebox("panel", "PanelContainer", _style(Color("171033"), Color("ff5d8f"), 4, 20))
	_theme.set_stylebox("slider", "HSlider", _style(Color("2b2346"), ink, 4, 5))
	_theme.set_stylebox("grabber_area", "HSlider", _style(Color("ff3f74"), ink, 4, 5))
	_theme.set_stylebox("grabber_area_highlight", "HSlider", _style(Color("ff6f98"), ink, 4, 5))
	_theme.set_stylebox("focus", "HSlider", _style(Color(0, 0, 0, 0), Color("ffe24d"), 3, 0))
	for k: String in ["grabber", "grabber_highlight"]:
		var dot := Image.create_empty(30, 30, false, Image.FORMAT_RGBA8)
		for y in 30:
			for x in 30:
				var r := Vector2(x - 14.5, y - 14.5).length()
				dot.set_pixel(x, y, Color("08070a") if r > 11.0 and r < 14.5 else (Color("ffe24d") if k == "grabber_highlight" else Color.WHITE) if r <= 11.0 else Color(0, 0, 0, 0))
		_theme.set_icon(k, "HSlider", ImageTexture.create_from_image(dot))
	_theme.set_stylebox("background", "ProgressBar", _style(Color("2b2346"), ink, 4, 0))
	_theme.set_stylebox("fill", "ProgressBar", _style(Color("ff3f74"), ink, 4, 0))


func _make_talk() -> void:
	_talk.theme = _theme
	add_child(_talk)
	_talk.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_talk.offset_left = -430
	_talk.offset_right = 430
	_talk.offset_top = -190
	_talk.offset_bottom = -40
	_talk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	_name.add_theme_font_size_override("font_size", 22)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_name)
	box.add_child(_line)
	_talk.add_child(box)
	_talk.visible = false


func show_status(on: bool, at_home := false) -> void:
	_at_home = at_home
	touch.off["trocar"] = not at_home
	touch.off["amor"] = true
	touch.queue_redraw()
	for c: CanvasItem in _hearts + _cups + _sodas + [_face, _lives]:
		c.visible = not at_home
	_status.visible = on
	touch.visible = on and Game.touch
	_bar_box.visible = false
	_shop.visible = false
	_wave.visible = false


func refresh(p: Player) -> void:
	_lives.text = "x %d" % Game.lives
	for i in _sodas.size():
		_sodas[i].modulate = Color.WHITE if Game.has_soda(i) else Color(0.32, 0.28, 0.5, 0.85)
	for i in _hearts.size():
		_hearts[i].texture = _tex["coracao" if i < p.hp else "coracao_vazio"]
	for i in _gold.size():
		_gold[i].visible = i < Game.gold() and not _at_home
		_gold[i].texture = _tex["coracao_ouro" if Player.MAX_HP + i < p.hp else "coracao_ouro_vazio"]
	for i in _cups.size():
		var full := p.coffee >= (i + 1) * Player.CUP
		_cups[i].texture = _tex["cafe" if full else "cafe_vazio"]
		# copo em andamento clareia a cada acerto
		_cups[i].modulate = Color.WHITE * (1.0 if full else 1.0 + 0.7 * clampf(p.coffee - i * Player.CUP, 0, 2))
		_cups[i].modulate.a = 1.0


func _make_shop() -> void:
	_wave = _label("", 30, Color("b9ecb4"))
	_wave.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_wave.offset_left = -200
	_wave.offset_right = 200
	_wave.visible = false
	_status.add_child(_wave)
	touch.grab = _touch_card
	_shop.visible = false
	_shop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shop.add_theme_constant_override("separation", 10)
	_status.add_child(_shop)
	var purse := VBoxContainer.new()
	purse.mouse_filter = Control.MOUSE_FILTER_IGNORE
	purse.custom_minimum_size.x = 64
	var coin := TextureRect.new()
	coin.texture = Sprites.item("moeda")
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin.custom_minimum_size = Vector2(46, 46)
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	purse.add_child(coin)
	_coins = _label("0", 28, Color("ffe48a"))
	purse.add_child(_coins)
	_shop.add_child(purse)
	for i in Ally.ORDER.size():
		var kind: String = Ally.ORDER[i]
		var b := Button.new()
		b.theme = _theme
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(104, 94)
		var face := AtlasTexture.new()
		face.atlas = load("res://art/gato_%s/idle.png" % kind)
		face.region = Rect2(14, 6, 132, 160)
		b.icon = face
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.text = str(Ally.KINDS[kind].cost)
		b.add_theme_font_size_override("font_size", 20)
		b.add_theme_constant_override("outline_size", 8)
		b.add_theme_color_override("font_outline_color", Color("08070a"))
		b.add_theme_stylebox_override("normal", _style(Color("33245e"), Color("b9ecb4"), 3, 4))
		b.add_theme_stylebox_override("hover", _style(Color("4a3580"), Color("b9ecb4"), 3, 4))
		b.add_theme_stylebox_override("pressed", _style(Color("241a45"), Color("ffe24d"), 3, 4))
		b.button_down.connect(func() -> void:
			if not touch.is_visible_in_tree(): # no toque quem responde é _touch_card
				summon.emit(i))
		_shop.add_child(b)
		_cards.append(b)


func _touch_card(at: Vector2) -> bool:
	if not _shop.is_visible_in_tree():
		return false
	for i in _cards.size():
		if _cards[i].get_global_rect().grow(4).has_point(at):
			summon.emit(i)
			return true
	return false


## Moedas, cartas que cabem no bolso e, no controle, a carta escolhida.
func shop(coins: int, picked: int) -> void:
	_shop.visible = true
	_coins.text = str(coins)
	for i in _cards.size():
		var cost: int = Ally.KINDS[Ally.ORDER[i]].cost
		_cards[i].text = "%s%d" % ["" if Game.touch or picked >= 0 else "[%d]  " % (i + 1), cost]
		_cards[i].modulate = Color.WHITE if coins >= cost else Color(0.55, 0.55, 0.65)
		_cards[i].scale = Vector2.ONE * (1.08 if picked == i else 1.0)


func wave(text: String) -> void:
	_wave.text = text
	_wave.visible = text != ""


func boss_name(text: String) -> void:
	_boss_name.text = text


func boss_bar(ratio: float) -> void:
	_bar_box.visible = ratio > 0.0
	if ratio >= 1.0:
		_bar.value = ratio
	else: # escorre em vez de saltar
		create_tween().tween_property(_bar, "value", ratio, 0.25).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


## O coração dourado novo cresce e assenta sobre o vermelho.
func pop_gold() -> void:
	var g := _gold[maxi(0, Game.gold() - 1)]
	g.pivot_offset = g.size / 2.0
	create_tween().tween_property(g, "scale", Vector2.ONE, 1.1).from(Vector2(4, 4)).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


func toast(text: String, time := 1.8) -> void:
	_toast.text = text
	if _toasting != null:
		_toasting.kill()
	var tw := create_tween()
	_toasting = tw
	tw.tween_property(_toast, "modulate:a", 1.0, 0.15)
	tw.tween_interval(time)
	tw.tween_property(_toast, "modulate:a", 0.0, 0.4)


func clear_toast() -> void:
	if _toasting != null:
		_toasting.kill()
	_toast.modulate.a = 0.0


## lines: [[quem, fala, cor], ...]
func talk(lines: Array) -> void:
	talking = true
	touch.visible = false
	_shop.modulate.a = 0.0
	_talk.visible = true
	for l: Array in lines:
		_name.text = l[0]
		_name.add_theme_color_override("font_color", l[2])
		_line.text = l[1]
		_line.visible_ratio = 0.0
		if _typing != null:
			_typing.kill()
		_typing = create_tween()
		_typing.tween_property(_line, "visible_ratio", 1.0, l[1].length() * 0.022)
		await advanced
	_talk.visible = false
	_shop.modulate.a = 1.0
	talking = false
	touch.visible = _status.visible and Game.touch


func _unhandled_input(event: InputEvent) -> void:
	if not talking or get_tree().paused:
		return
	var go := event.is_action_pressed("jump") or event.is_action_pressed("attack") or event.is_action_pressed("ui_accept")
	if go or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		get_viewport().set_input_as_handled()
		if _line.visible_ratio < 1.0:
			_typing.kill()
			_line.visible_ratio = 1.0
		else:
			Sfx.play("click")
			advanced.emit()


func close_menu() -> void:
	for c in _menu.get_children():
		_menu.remove_child(c)
		c.queue_free()


## Menu centralizado. options: [[id, texto], ...]; note aparece embaixo.
## Opção com o foco agora, para reabrir o menu no mesmo lugar.
func focused_id() -> String:
	var f := get_viewport().gui_get_focus_owner()
	return f.get_meta("id", "") if f != null else ""


func open_menu(title: String, note: String, options: Array, area := Rect2(0, 0, 1, 1), dim := 0.6, focus := "") -> void:
	close_menu()
	touch.visible = false
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.03, 0.13, dim)
	_menu.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var holder := CenterContainer.new()
	_menu.add_child(holder)
	holder.anchor_left = area.position.x
	holder.anchor_top = area.position.y
	holder.anchor_right = area.end.x
	holder.anchor_bottom = area.end.y
	for edge: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		holder.set_offset(edge, 0.0)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	holder.add_child(col)
	var head := _label(title, 60, Color("ffe24d"))
	head.add_theme_constant_override("outline_size", 16)
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.custom_minimum_size.x = minf(760.0, get_viewport().get_visible_rect().size.x * area.size.x - 30.0)
	col.add_child(head)
	if note != "":
		col.add_child(_label(note, 22, Color("e9e4ff")))
	# lista comprida vira duas colunas
	var list: Container = col
	var many := options.size() > 6
	if many:
		var grid := GridContainer.new()
		grid.columns = 2
		grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 8)
		col.add_child(grid)
		list = grid
	var first: Control
	for o: Array in options: # [id, texto, desenho opcional, desligado opcional, campo de Game para barra deslizante]
		if o.size() > 4:
			var box := VBoxContainer.new()
			box.theme = _theme
			box.custom_minimum_size = Vector2(340, 58) if not many else Vector2(252, 56)
			box.add_theme_constant_override("separation", 0)
			box.add_child(_label(o[1], 18, Color("e9e4ff")))
			var bar := HSlider.new()
			bar.set_meta("id", o[0])
			bar.max_value = 20
			bar.step = 1
			bar.value = roundf(Game.get(o[4]) * 20.0)
			bar.custom_minimum_size = Vector2(box.custom_minimum_size.x, 30)
			bar.value_changed.connect(func(v: float) -> void: choice.emit("%s:%d" % [o[0], int(v)]))
			box.add_child(bar)
			list.add_child(box)
			if o[0] == focus:
				first = bar
			continue
		var b := Button.new()
		b.text = o[1]
		b.custom_minimum_size = Vector2(340, 58) if not many else Vector2(252, 56)
		if many:
			b.add_theme_font_size_override("font_size", 20)
		if o.size() > 2 and o[2] != null:
			b.icon = o[2]
			b.expand_icon = true
			b.add_theme_constant_override("icon_max_width", 44)
		if o.size() > 3 and o[3]:
			b.modulate = Color(0.55, 0.52, 0.7)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.set_meta("id", o[0])
		b.pressed.connect(func() -> void:
			Sfx.play("click")
			choice.emit(o[0]))
		list.add_child(b)
		if first == null or o[0] == focus:
			first = b
	first.grab_focus()
	if dim <= 0.0: # sem cortina, a cena de trás continua recebendo cliques
		for c: Control in [shade, holder, col, list]:
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
