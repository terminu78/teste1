class_name PlayMode
extends Control
## Tela do modo de jogo: botões na tela (vários dedos ao mesmo tempo), teclado e
## gravação da cena. A lógica fica em PlayWorld; quem altera o projeto é o editor.

signal finished                       # sair
signal scene_ready                    # parou de gravar: guardar
signal keep_requested                 # guardar a animação atual como movimento
signal build_requested                # modo construção
signal look_requested                 # cenário e pixelização

const KEYS := "Setas ou A/D: andar.  Espaço ou W: pular.  S: agachar.  J ou Enter: bater.  1 a 9: movimentos.  Tab: trocar.  R: gravar.  C: cenário.  Roda ou + e -: zoom.  Arrastar: olhar em volta.  0: ver tudo.  Esc: sair."
const TOUCH := "Botões embaixo: andar, pular, agachar e bater. Toque numa personagem para controlar. Dois dedos: zoom. Um dedo: olhar em volta."
const MAX_ZOOM := 5.0


## Botão de toque: não usa o mouse emulado, então dois dedos funcionam juntos.
class Pad:
	extends Control
	var label := ""
	var held := false:
		set(v):
			if v != held:
				held = v
				queue_redraw()
	var arrow := 0

	func _init(text: String, dir := 0) -> void:
		label = text
		arrow = dir
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(c.x, c.y) - 3.0
		draw_circle(c, r, Color(1, 0.85, 0.3, 0.75) if held else Color(0.08, 0.08, 0.12, 0.6), true, -1.0, true)
		draw_arc(c, r, 0, TAU, 48, Color(1, 1, 1, 0.8), 3.0, true)
		var ink := Color(0.1, 0.1, 0.1) if held else Color.WHITE
		if arrow != 0:
			var k := r * 0.45 * arrow
			draw_colored_polygon(PackedVector2Array([c + Vector2(k, 0), c + Vector2(-k * 0.7, -r * 0.45), c + Vector2(-k * 0.7, r * 0.45)]), ink)
		else:
			var f := get_theme_default_font()
			var fs := int(r * 0.36)
			var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(f, c + Vector2(-w * 0.5, fs * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)


var world: PlayWorld
var stage: Stage
var pads := {}                # nome -> Pad
var buttons := {}
var info: Label
var top_height := 0.0
var zoom := 1.0               # pedido; a câmera chega nele aos poucos
var _zoom_now := 1.0
var _cam := Vector2.ZERO      # ponto da folha no centro da tela
var _area := Rect2()
var _strip: ColorRect
var _pinch := {}              # dedos fora dos botões: dedo -> posição
var _fingers := {}            # dedo -> nome do pad
var _moves: HBoxContainer
var _shown := []              # movimentos na fileira, na ordem das teclas 1 a 9
var _front := {}


func _init(w: PlayWorld, s: Stage) -> void:
	world = w
	stage = s
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_strip = ColorRect.new() # com zoom o cenário passa por trás dos botões do topo
	_strip.color = Color(0.1, 0.1, 0.13, 0.8)
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.visible = false
	_strip.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	add_child(_strip)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	var row := _row(box)
	for q in [["sair", "Sair", _leave], ["gravar", "Gravar cena", toggle_record], ["descartar", "Descartar", discard], ["ver", "Ver cena", toggle_watch],
			["zoom_menos", "Zoom -", zoom_by.bind(1.0 / 1.25)], ["zoom_mais", "Zoom +", zoom_by.bind(1.25)], ["zoom_tudo", "Ver tudo", zoom_by.bind(0.0)],
			["trocar", "Trocar", swap], ["cenario", "Cenário", func(): look_requested.emit()], ["construir", "Construir", func(): build_requested.emit()],
			["menor", "Menor", resize.bind(1.0 / 1.12)], ["maior", "Maior", resize.bind(1.12)], ["guardar", "Guardar minha animação", func(): keep_requested.emit()]]:
		buttons[q[0]] = _button(row, q[1], q[2])
	_moves = _row(box)
	info = Label.new()
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_color_override("font_outline_color", Color.BLACK)
	info.add_theme_constant_override("outline_size", 6)
	box.add_child(info)
	for q in [["esquerda", "", -1], ["direita", "", 1], ["agachar", "Agachar", 0], ["bater", "Bater", 0], ["pular", "Pular", 0]]:
		var p := Pad.new(q[1], q[2])
		pads[q[0]] = p
		add_child(p)
	_show_zoom()
	resized.connect(_place)
	_place()
	refresh()
	info.text = TOUCH if _touch() else KEYS


static func _touch() -> bool:
	return ["mobile", "web_ios", "web_android"].any(OS.has_feature)


func _row(box: Node) -> HBoxContainer:
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size.y = 64
	box.add_child(sc)
	var row := HBoxContainer.new()
	sc.add_child(row)
	return row


func _button(row: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(84, 56)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.pressed.connect(cb)
	row.add_child(b)
	return b


func _place() -> void:
	var s := clampf(minf(size.x, size.y) * 0.17, 96.0, 170.0) if _touch() else 104.0 # no PC valem as teclas
	var y := size.y - s - 16
	var at := {"esquerda": Vector2(16, y), "direita": Vector2(24 + s, y),
		"pular": Vector2(size.x - s - 16, y), "bater": Vector2(size.x - s * 2 - 24, y), "agachar": Vector2(size.x - s * 1.5 - 20, y - s * 0.92)}
	for k in at:
		pads[k].size = Vector2(s, s)
		pads[k].position = at[k]


## Botões conforme o estado e a personagem.
func refresh() -> void:
	var rec := world.recording
	buttons["gravar"].text = "Parar e guardar" if rec else "Gravar cena"
	buttons["descartar"].visible = rec
	buttons["ver"].text = "Parar de ver" if world.watching else "Ver cena"
	buttons["trocar"].visible = world.actors.size() > 1
	for k in ["sair", "cenario", "construir", "menor", "maior", "guardar", "ver"]:
		buttons[k].disabled = rec
	buttons["guardar"].disabled = rec or world.clip.tracks.is_empty()
	for c in _moves.get_children():
		_moves.remove_child(c)
		c.queue_free()
	_shown = world.choices()
	for i in _shown.size():
		var m: PlayActor.Move = _shown[i]
		_button(_moves, ("%d  " % (i + 1) if i < 9 else "") + m.label, func(): _do(m)).tooltip_text = m.label


func _do(m: PlayActor.Move) -> void:
	world.watch(false)
	world.actor().act(m)


func act(kind: String) -> void:
	if world.watching:
		toggle_watch()
	world.act(kind)


func swap() -> void:
	world.select((world.current + 1) % world.actors.size())
	info.text = "Controlando: " + world.actor().title
	refresh()


func resize(k: float) -> void:
	var a := world.actor()
	a.size = clampf(a.size * k, 0.1, 3.0)


func toggle_watch() -> void:
	world.watch(not world.watching)
	refresh()


func toggle_record() -> void:
	if world.recording:
		world.stop()
		scene_ready.emit()
	else:
		world.record()
	refresh()


func discard() -> void:
	world.stop()
	info.text = "Gravação descartada"
	refresh()


func _leave() -> void:
	if not world.recording:
		finished.emit()


func _process(delta: float) -> void:
	var typing := get_viewport().gui_get_focus_owner() is LineEdit
	var down := func(keys: Array) -> bool: return not typing and keys.any(func(k): return Input.is_physical_key_pressed(k))
	var left: bool = pads["esquerda"].held or down.call([KEY_LEFT, KEY_A])
	var right: bool = pads["direita"].held or down.call([KEY_RIGHT, KEY_D])
	world.walk = float(int(right) - int(left))
	world.crouch = pads["agachar"].held or down.call([KEY_DOWN, KEY_S])
	if world.watching and (world.walk != 0.0 or world.crouch):
		toggle_watch()
	var was := world.watching
	world.advance(delta)
	if was != world.watching:
		refresh()
	if world.recording:
		info.text = "Gravando %.1f s" % ((world.frame - world.start) / world.fps)
		if world.full():
			toggle_record()
	show_pose(delta)
	_follow(delta)


func show_pose(delta: float) -> void:
	var front := {}
	for a in world.actors:
		if a.front_on:
			front[a.root] = true
	if front.size() != _front.size():
		_front = front
		stage._order = world.order()
	world.pose(stage.sim_pose)
	stage.frame = minf(world.frame, world.clip.length - 1)
	stage.sway.update(world.project, world.clip, stage.frame, stage.sim_pose, delta, world)
	stage.queue_redraw()


# ---------- câmera ----------
## Só muda a vista: a cena gravada e a exportação continuam com a folha inteira.
func zoom_by(k: float) -> void:
	zoom = clampf(zoom * k, 1.0, MAX_ZOOM)
	if zoom < 1.01:
		zoom = 1.0
	_show_zoom()


func _show_zoom() -> void:
	buttons["zoom_menos"].disabled = zoom <= 1.0
	buttons["zoom_mais"].disabled = zoom >= MAX_ZOOM
	buttons["zoom_tudo"].visible = zoom > 1.0


## `area` = parte livre do palco. Chamado ao entrar e quando a janela muda.
func fit(area: Rect2) -> void:
	_area = area
	if _zoom_now == 1.0:
		_cam = _focus()
	_apply_camera()


func _focus() -> Vector2:
	var xf: Transform2D = stage.sim_pose.get(world.actor().root, Transform2D(0.0, Vector2(world.project.canvas) * 0.5))
	return xf.origin


func _follow(delta: float) -> void:
	if zoom == 1.0 and _zoom_now == 1.0:
		_cam = _focus()
		return
	var k := 1.0 - exp(-8.0 * delta)
	_zoom_now = lerpf(_zoom_now, zoom, k)
	if absf(_zoom_now - zoom) < 0.002:
		_zoom_now = zoom
	# folga no centro: respirar e dançar não balançam a câmera
	var slack := _area.size * 0.05 / stage.scale.x
	if _looking and _focus().distance_to(_look_at) > slack.x: # ela saiu andando
		_looking = false
	if not _looking:
		var d := _focus() - _cam
		_cam += (d - d.clamp(-slack, slack)) * k
	_apply_camera()


## Arrastar com o botão esquerdo ou um dedo olha em volta; a câmera volta a seguir
## quando a personagem anda.
var _looking := false
var _look_at := Vector2.ZERO    # onde ela estava
var _look_from := Vector2.ZERO
var _look_press := false


func _look(at: Vector2) -> void:
	if _pinch.size() > 1:
		_look_press = false
		return
	if not _looking and at.distance_to(_look_from) < 6.0:
		return
	if zoom == 1.0:
		info.text = "A cena inteira já aparece. Aproxime com a roda ou Zoom + para olhar em volta."
		return
	if not _looking:
		_looking = true
		_look_at = _focus()
	_cam -= (at - _look_from) / stage.scale.x
	_look_from = at
	_apply_camera()
	_cam = (_area.get_center() - stage.position) / stage.scale.x # não acumula além da borda


func _apply_camera() -> void:
	var canvas := Vector2(world.project.canvas)
	if _area.size.x < 1.0 or _area.size.y < 1.0:
		return
	var s := minf(_area.size.x / canvas.x, _area.size.y / canvas.y) * _zoom_now
	var at := _area.get_center() - _cam * s
	for i in 2: # sem mostrar o que está fora da folha
		var spare := _area.size[i] - canvas[i] * s
		at[i] = _area.position[i] + (spare * 0.5 if spare >= 0.0 else clampf(at[i] - _area.position[i], spare, 0.0))
	stage.scale = Vector2(s, s)
	stage.position = at
	_strip.visible = at.y < _area.position.y - 1.0
	_strip.size.y = _area.position.y


## Dois dedos fora dos botões grandes. Devolve true se o gesto é da câmera.
func _pinch_move(i: int, p: Vector2) -> bool:
	if not _pinch.has(i):
		return false
	var q := _pinch.values()
	var before: float = q[0].distance_to(q[1]) if q.size() == 2 else 0.0
	_pinch[i] = p
	if q.size() != 2:
		return false
	q = _pinch.values()
	if before > 20.0:
		zoom_by(q[0].distance_to(q[1]) / before)
	return true


# ---------- entrada ----------
## Some com os botões grandes enquanto o cenário é escolhido: eles ficam embaixo
## dele e pegariam o toque.
func show_pads(on: bool) -> void:
	_pinch.clear()
	for i in _fingers.keys():
		_set_finger(i, "")
	for k in pads:
		pads[k].visible = on


func _pad_at(p: Vector2) -> String:
	for k in pads:
		var q: Pad = pads[k]
		if q.visible and q.get_global_rect().get_center().distance_to(p) < q.size.x * 0.56:
			return k
	return ""


func _set_finger(i: int, name_: String) -> void:
	var old: String = _fingers.get(i, "")
	if old == name_:
		return
	if name_ == "":
		_fingers.erase(i)
	else:
		_fingers[i] = name_
	if old != "":
		pads[old].held = _fingers.values().has(old)
	if name_ != "":
		pads[name_].held = true
		if name_ == "pular":
			act("pulo")
		elif name_ == "bater":
			act("soco")


## Toques nos botões grandes. No PC o Godot também gera toque a partir do mouse.
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var k := _pad_at(event.position) if event.pressed and not event.canceled else ""
		_set_finger(event.index, k)
		_pinch.erase(event.index)
		if event.pressed and not event.canceled and k == "" and _pinch.size() < 2 and pads["pular"].visible and _area.has_point(event.position):
			_pinch[event.index] = event.position
		if k != "":
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if _pinch_move(event.index, event.position):
			get_viewport().set_input_as_handled()
		if _fingers.has(event.index):
			var k := _pad_at(event.position)
			if k in ["esquerda", "direita"] or k == "agachar": # deslizar entre as setas
				_set_finger(event.index, k)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and _pad_at(event.position) != "":
		get_viewport().set_input_as_handled()


## Tocar numa personagem passa o controle para ela; a roda dá zoom.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		zoom_by(1.15 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15)
		get_viewport().set_input_as_handled()
	elif event is InputEventMagnifyGesture:
		zoom_by(event.factor)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _look_press:
		_look(event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_look_press = false
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_look_press = true
		_look_from = event.position
		var id := stage.pick(stage.make_input_local(event).position)
		if id != "" and world.select_piece(id):
			info.text = "Controlando: " + world.actor().title
			refresh()
		get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed:
		return
	# + e - mudam de lugar conforme o teclado: vale o que está escrito na tecla
	if k.keycode in [KEY_PLUS, KEY_EQUAL, KEY_KP_ADD, KEY_MINUS, KEY_KP_SUBTRACT] and not k.is_command_or_control_pressed():
		zoom_by(1.0 / 1.25 if k.keycode in [KEY_MINUS, KEY_KP_SUBTRACT] else 1.25)
		get_viewport().set_input_as_handled()
		return
	if k.echo:
		return
	var code := k.physical_keycode if k.physical_keycode != 0 else k.keycode
	match code:
		KEY_SPACE, KEY_W, KEY_UP: act("pulo")
		KEY_J, KEY_X, KEY_ENTER: act("soco")
		KEY_TAB: swap()
		KEY_R: toggle_record()
		KEY_0, KEY_KP_0: zoom_by(0.0)
		KEY_C:
			if not world.recording:
				look_requested.emit()
		KEY_ESCAPE: _leave()
		_:
			if code >= KEY_1 and code <= KEY_9 and code - KEY_1 < _shown.size():
				_do(_shown[code - KEY_1])
			elif not code in [KEY_LEFT, KEY_RIGHT, KEY_DOWN, KEY_A, KEY_S, KEY_D]:
				return
	get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_pinch.clear()
		for i in _fingers.keys():
			_set_finger(i, "")
