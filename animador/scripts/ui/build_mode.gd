class_name BuildMode
extends Control
## Modo construção: blocos, rampas, degraus e riscos que seguram (ou não) as
## personagens no jogo e na física. Desenha por cima do palco só as guias; os
## blocos de verdade são pintados pelo cenário.

signal finished
signal play_requested
signal look_requested
signal undo_requested
signal redo_requested
signal edit_begin(label: String)
signal edit_end
signal changed                        # redesenhar o cenário

const TOOLS := [["move", "Mover"], ["box", "Bloco"], ["ramp", "Rampa"], ["stairs", "Degraus"], ["draw", "Risco"], ["straight", "Linha reta"], ["paint", "Pintar"], ["erase", "Apagar"]]
const NAMES := {"box": "Bloco", "ramp": "Rampa", "stairs": "Degraus", "line": "Risco"}
const HINTS := {
	"move": "Toque num bloco para escolher e arraste. Os quadrados mudam o tamanho.",
	"box": "Arraste de um canto ao outro.", "ramp": "Arraste do pé da rampa até o alto.", "stairs": "Arraste do primeiro degrau até o alto.",
	"draw": "Desenhe com o dedo ou o mouse.", "straight": "Arraste do começo ao fim da linha.",
	"paint": "Escolha a cor e toque nos blocos.", "erase": "Toque ou passe por cima para apagar."}
const COLORS := ["8a5a3c", "c98d4b", "e8c77a", "5fa05a", "2f6b45", "6b7078", "b9bec7", "3b5bdb", "49b3e8", "d9485f", "8e44ad", "22242c", "ffffff"]
const GRID := 20.0

var project: AnimProject
var stage: Stage
var tool := "box"
var selected := ""
var color := Color(COLORS[0])
var line_width := 16.0
var shown := true
var solid := true
var snap := true
var buttons := {}
var info: Label
var width_slider: HSlider
var _tools: ButtonGroup = ButtonGroup.new()
var _swatches: Array[Button] = []
var _picker: ColorPickerButton
var _draft: Block             # sendo desenhado
var _from := Vector2.ZERO
var _handle := -1             # canto puxado
var _dragging := false
var _pts := PackedVector2Array()


func _init(p: AnimProject, s: Stage) -> void:
	project = p
	stage = s
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	var row := _row(box)
	_button(row, "Sair", func(): finished.emit())
	for t in TOOLS:
		var id: String = t[0]
		var b := _button(row, t[1], func(): set_tool(id))
		b.toggle_mode = true
		b.button_group = _tools
		buttons[id] = b
	buttons["undo"] = _button(row, "Desfazer", func(): undo_requested.emit())
	buttons["redo"] = _button(row, "Refazer", func(): redo_requested.emit())
	buttons["look"] = _button(row, "Cenário", func(): look_requested.emit())
	buttons["play"] = _button(row, "Jogar", func(): play_requested.emit())
	row = _row(box)
	for q in [["shown", "Visível"], ["solid", "Colisão"], ["snap", "Encaixar"]]:
		var key: String = q[0]
		var b := _button(row, q[1], func(): _toggle(key))
		b.toggle_mode = true
		buttons[key] = b
	for c in COLORS:
		var b := _button(row, "", func(): set_color(Color(c)))
		b.custom_minimum_size.x = 48
		_swatches.append(b)
	_picker = ColorPickerButton.new()
	_picker.edit_alpha = false
	_picker.custom_minimum_size = Vector2(110, 56)
	_picker.focus_mode = Control.FOCUS_NONE
	_picker.popup_closed.connect(func(): set_color(_picker.color))
	var other := Label.new()
	other.text = " Outra cor"
	row.add_child(other)
	row.add_child(_picker)
	var l := Label.new()
	l.text = "Grossura"
	row.add_child(l)
	width_slider = HSlider.new()
	width_slider.min_value = 4
	width_slider.max_value = 80
	width_slider.value = line_width
	width_slider.focus_mode = Control.FOCUS_NONE
	width_slider.custom_minimum_size = Vector2(170, 56)
	width_slider.drag_started.connect(func(): edit_begin.emit("Grossura"))
	width_slider.value_changed.connect(func(v): _set_width(v))
	width_slider.drag_ended.connect(func(_c): edit_end.emit())
	row.add_child(width_slider)
	buttons["flip"] = _button(row, "Virar", flip)
	buttons["copy"] = _button(row, "Duplicar", duplicate_block)
	buttons["front"] = _button(row, "Pôr na frente", to_front)
	buttons["delete"] = _button(row, "Excluir", delete_selected)
	info = Label.new()
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_theme_color_override("font_outline_color", Color.BLACK)
	info.add_theme_constant_override("outline_size", 6)
	box.add_child(info)
	set_tool(tool)


func _row(box: Node) -> HBoxContainer:
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size.y = 64
	sc.mouse_filter = Control.MOUSE_FILTER_STOP # o clique no botão não chega ao desenho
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
	for s in ["pressed", "hover_pressed"]:
		var st := StyleBoxFlat.new()
		st.bg_color = Color("3b5bdb")
		st.set_corner_radius_all(3)
		b.add_theme_stylebox_override(s, st)
	row.add_child(b)
	return b


# ---------- estado ----------
func block() -> Block:
	return project.block_by_id(selected)


func set_tool(t: String) -> void:
	cancel()
	tool = t
	if t != "move":
		selected = ""
	info.text = HINTS[t]
	refresh()


func refresh() -> void:
	var b := block()
	if b == null:
		selected = ""
	for t in TOOLS:
		(buttons[t[0]] as Button).set_pressed_no_signal(t[0] == tool)
	if b != null:
		info.text = "%s: %s, %s" % [NAMES[b.kind], "visível" if b.shown else "invisível", "com colisão" if b.solid else "sem colisão"]
	(buttons["shown"] as Button).set_pressed_no_signal(b.shown if b != null else shown)
	(buttons["solid"] as Button).set_pressed_no_signal(b.solid if b != null else solid)
	(buttons["snap"] as Button).set_pressed_no_signal(snap)
	buttons["shown"].text = "Visível" if buttons["shown"].button_pressed else "Invisível"
	buttons["solid"].text = "Com colisão" if buttons["solid"].button_pressed else "Sem colisão"
	for k in ["flip", "copy", "front", "delete"]:
		buttons[k].disabled = b == null
	var c := b.color if b != null else color
	for i in _swatches.size():
		var st := StyleBoxFlat.new()
		st.bg_color = Color(COLORS[i])
		st.set_corner_radius_all(6)
		if st.bg_color.is_equal_approx(c):
			st.set_border_width_all(5)
			st.border_color = Color(1, 0.85, 0.2)
		for s in ["normal", "hover", "pressed"]:
			_swatches[i].add_theme_stylebox_override(s, st)
	_picker.color = c
	if b == null or b.kind == "line":
		width_slider.set_value_no_signal(b.width if b != null else line_width)
	width_slider.editable = b == null or b.kind == "line"
	queue_redraw()


## Aplica ao bloco escolhido; sem nenhum, vale para os próximos.
func _apply(label: String, fn: Callable) -> void:
	var b := block()
	if b != null:
		edit_begin.emit(label)
		fn.call(b)
		edit_end.emit()
		changed.emit()
	refresh()


func _toggle(key: String) -> void:
	var on: bool = buttons[key].button_pressed
	set(key, on)
	if key != "snap":
		_apply("Visível" if key == "shown" else "Colisão", func(b): b.set(key, on))
	refresh()


func set_color(c: Color) -> void:
	color = Color(c, 1.0)
	_apply("Pintar", func(b): b.color = color)


func _set_width(v: float) -> void:
	line_width = v
	var b := block()
	if b != null and b.kind == "line":
		b.width = v
		changed.emit()
	queue_redraw()


func flip() -> void:
	_apply("Virar", func(b):
		var x: float = b.rect().get_center().x * 2.0
		for i in b.points.size():
			b.points[i].x = x - b.points[i].x)


func duplicate_block() -> void:
	if project.blocks.size() >= Limits.MAX_BLOCKS:
		info.text = "Limite de blocos atingido"
		return
	var made := [""]
	_apply("Duplicar bloco", func(b):
		var c := Block.from_dict(b.to_dict())
		c.id = project.new_id("b")
		c.move(Vector2(GRID * 2, -GRID * 2))
		project.blocks.append(c)
		made[0] = c.id)
	selected = made[0]
	refresh()


func copy_block() -> void:
	if block() != null:
		_copied = block().to_dict()
		_pastes = 1
		info.text = "Bloco copiado"


func cut_block() -> void:
	if block() != null:
		copy_block()
		_pastes = 0
		delete_selected()


## `at` = onde pôr o meio do bloco (folha); sem ele, ao lado da original.
func paste_block(at := Vector2.INF) -> void:
	if _copied.is_empty() or _dragging or _draft != null:
		return
	if project.blocks.size() >= Limits.MAX_BLOCKS:
		info.text = "Limite de blocos atingido"
		return
	var c := Block.from_dict(_copied)
	edit_begin.emit("Colar bloco")
	c.id = project.new_id("b")
	if at.is_finite():
		c.move(_place(at - c.rect().get_center()))
	else:
		c.move(Vector2(GRID * 2, -GRID * 2) * _pastes)
		_pastes += 1
	project.blocks.append(c)
	selected = c.id
	edit_end.emit()
	changed.emit()
	refresh()


func to_front() -> void:
	_apply("Pôr na frente", func(b): project.blocks.erase(b); project.blocks.append(b))


func delete_selected() -> void:
	_apply("Excluir bloco", func(b): project.blocks.erase(b))


static var _copied := {}    # continua valendo ao sair e voltar
static var _pastes := 0
var _viewing := false


## Desfaz o traço em andamento (troca de ferramenta, saída).
func cancel() -> void:
	_draft = null
	_pts.clear()
	if _dragging:
		_dragging = false
		edit_end.emit()
	queue_redraw()


# ---------- toque ----------
func _place(p: Vector2) -> Vector2:
	return p.snapped(Vector2(GRID, GRID)) if snap else p


func _pick(p: Vector2) -> Block:
	var slack := 10.0 / stage.scale.x
	for i in range(project.blocks.size() - 1, -1, -1):
		if project.blocks[i].hit(p, slack):
			return project.blocks[i]
	return null


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var p: Vector2 = stage.make_input_local(event).position
		if event.pressed:
			press(p)
			if _viewing:
				stage.view_dragged.emit(true, event.position)
		elif _viewing:
			_viewing = false
		else:
			release(p)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _viewing: # no vazio, arrastar move a vista
		stage.view_dragged.emit(false, event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and (_dragging or _draft != null):
		drag(stage.make_input_local(event).position)
		get_viewport().set_input_as_handled()


func press(p: Vector2) -> void:
	_from = p
	match tool:
		"move":
			var b := block()
			_handle = -1
			if b != null:
				for i in _handles(b).size():
					if _handles(b)[i].distance_to(p) < 22.0 / stage.scale.x:
						_handle = i
			if _handle < 0:
				b = _pick(p)
				selected = b.id if b != null else ""
			if b != null:
				edit_begin.emit("Mover bloco")
				_dragging = true
			else:
				_viewing = true
			info.text = HINTS["move"]
			refresh()
		"paint", "erase":
			edit_begin.emit("Pintar" if tool == "paint" else "Apagar blocos")
			_dragging = true
			_brush(p)
		_:
			if project.blocks.size() >= Limits.MAX_BLOCKS:
				info.text = "Limite de %d blocos atingido" % Limits.MAX_BLOCKS
				return
			_draft = Block.new()
			_draft.kind = tool if tool in Block.KINDS else "line"
			_draft.color = color
			_draft.shown = shown
			_draft.solid = solid
			_draft.width = line_width
			_from = p if tool == "draw" else _place(p)
			_draft.points = PackedVector2Array([_from, _from])
			_pts = PackedVector2Array([p])
	queue_redraw()


func drag(p: Vector2) -> void:
	if _draft != null:
		if tool == "draw":
			if p.distance_to(_pts[-1]) > 2.0 and _pts.size() < 4000:
				_pts.append(p)
				_draft.points = _pts
		else:
			_draft.points = PackedVector2Array([_from, _place(p)])
	elif tool == "move":
		var b := block()
		if b == null:
			return
		if _handle >= 0:
			var q := _place(p)
			if b.kind == "line":
				b.points[_handle] = q
			else:
				_resize(b, _handle, q)
		else:
			var by := p - _from
			if snap: # o bloco inteiro anda na grade
				by = by.snapped(Vector2(GRID, GRID))
			b.move(by)
			_from += by
		changed.emit()
	elif _dragging:
		_brush(p)
	queue_redraw()


func release(p: Vector2) -> void:
	if _draft != null:
		drag(p)
		var b := _draft
		_draft = null
		if b.kind == "line":
			b.points = Block.simplify(b.points)
		if b.valid():
			edit_begin.emit(NAMES[b.kind])
			b.id = project.new_id("b")
			project.blocks.append(b)
			edit_end.emit()
			info.text = "%s criado. Para mudar, use Mover." % NAMES[b.kind]
		changed.emit()
	elif _dragging:
		var b := block()
		if tool == "move" and b != null and not b.valid(): # achatado ao puxar o canto
			project.blocks.erase(b)
		_dragging = false
		edit_end.emit()
		changed.emit()
	refresh()


func _brush(p: Vector2) -> void:
	var b := _pick(p)
	if b == null:
		return
	if tool == "erase":
		project.blocks.erase(b)
	else:
		b.color = color
	changed.emit()


## Cantos do bloco ou pontas do risco.
func _handles(b: Block) -> Array:
	if b.kind == "line":
		return [b.points[0], b.points[1]] if b.points.size() == 2 else []
	var r := b.rect()
	return [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]


## O canto oposto fica parado, e a rampa continua subindo para o mesmo lado.
func _resize(b: Block, i: int, p: Vector2) -> void:
	var fixed: Vector2 = _handles(b)[(i + 2) % 4]
	if absf(p.x - fixed.x) < 4.0 or absf(p.y - fixed.y) < 4.0:
		return
	var r := Rect2(fixed, p - fixed).abs()
	var right := b._high().x > b._low().x
	b.points = PackedVector2Array([Vector2(r.position.x if right else r.end.x, r.end.y), Vector2(r.end.x if right else r.position.x, r.position.y)])
	for k in 4: # o canto na mão pode ter passado para o outro lado
		if _handles(b)[k].distance_to(p) < 0.5:
			_handle = k


func key(code: Key) -> bool:
	match code:
		KEY_ESCAPE: finished.emit()
		KEY_DELETE, KEY_BACKSPACE: delete_selected()
		KEY_J: play_requested.emit()
		KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN:
			var by := {KEY_LEFT: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT, KEY_UP: Vector2.UP, KEY_DOWN: Vector2.DOWN}[code] as Vector2
			_apply("Mover bloco", func(b): b.move(by * (GRID if snap else 1.0)))
		_:
			if code >= KEY_1 and code <= KEY_8:
				set_tool(TOOLS[code - KEY_1][0])
			else:
				return false
	return true


# ---------- guias ----------
func _draw() -> void:
	draw_set_transform_matrix(get_global_transform().affine_inverse() * stage.get_global_transform())
	var px := 1.0 / stage.scale.x
	if snap and not tool in ["move", "paint", "erase", "draw"]:
		var lines := PackedVector2Array()
		var step := GRID * (2.0 if stage.scale.x * GRID < 12.0 else 1.0)
		for i in range(0, int(project.canvas.x / step) + 1):
			lines.append_array([Vector2(i * step, 0), Vector2(i * step, project.canvas.y)])
		for i in range(0, int(project.canvas.y / step) + 1):
			lines.append_array([Vector2(0, i * step), Vector2(project.canvas.x, i * step)])
		draw_multiline(lines, Color(0, 0, 0, 0.12))
	for b in project.blocks:
		if not b.shown: # aqui aparece em tracejado; no jogo e na exportação, não
			var c := Color(1, 0.35, 0.3) if b.solid else Color(0.6, 0.6, 0.65)
			for q in b.polys():
				draw_colored_polygon(q, Color(c, 0.18)) if absf(Block._area(q)) > 0.5 else null
				for i in q.size():
					draw_dashed_line(q[i], q[(i + 1) % q.size()], c, 2.0 * px, 10.0 * px)
	if _draft != null and (_draft.valid() or _draft.kind == "line"):
		_draft.paint(self)
	var s := block()
	if s != null:
		draw_rect(s.rect().grow(3.0 * px), Color(1, 0.85, 0.2), false, 2.0 * px)
		for h in _handles(s):
			draw_rect(Rect2(h - Vector2(8, 8) * px, Vector2(16, 16) * px), Color(1, 0.85, 0.2))
			draw_rect(Rect2(h - Vector2(8, 8) * px, Vector2(16, 16) * px), Color(0.1, 0.1, 0.15), false, 2.0 * px)
	draw_set_transform_matrix(Transform2D.IDENTITY)
