class_name SidePanel
extends TabContainer
## Painel lateral com as abas "Camadas" e "Física". Não altera o projeto
## sozinho: toda mudança passa por `edit` (Callable(rótulo, função)), que o
## editor liga ao histórico.

signal structure_changed
signal bake_requested
signal tool_requested(mode: int)
signal brush_changed(value: float)

const BOUND_NAMES := ["Limites: nenhum", "Limites: chão", "Limites: caixa"]
const KIND_NAMES := ["Peça: sem física", "Peça: presa ao master", "Peça: solta"]

var project: AnimProject
var piece_id := ""
var active_layer := ""
var edit: Callable
var gesture_begin: Callable
var gesture_end: Callable

var _rows: VBoxContainer
var _name: LineEdit
var _delete: Button
var _assign: Button
var _enabled: Button
var _bounds: Button
var _kind: Button
var _sliders := {}
var _mesh: Button
var _tools := {}
var _loading := false
var _dragging := false


func setup(p: AnimProject, edit_fn: Callable, begin_fn: Callable, end_fn: Callable) -> void:
	project = p
	edit = edit_fn
	gesture_begin = begin_fn
	gesture_end = end_fn
	custom_minimum_size.x = 400
	get_tab_bar().focus_mode = Control.FOCUS_NONE
	_build_layers()
	_build_physics()
	_build_mesh()
	refresh()


# ---------- construção ----------
func _page(title: String) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.name = title
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(sc)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(box)
	return box


func _button(parent: Node, text: String, cb: Callable, width := 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 52)
	if width == 0.0:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	b.focus_mode = Control.FOCUS_NONE # setas e espaço são atalhos do editor
	b.mouse_filter = Control.MOUSE_FILTER_PASS # permite rolar o painel arrastando
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _build_layers() -> void:
	var box := _page("Camadas")
	_rows = VBoxContainer.new()
	box.add_child(_rows)
	_name = LineEdit.new()
	_name.max_length = Limits.MAX_NAME
	_name.placeholder_text = "Nome da camada"
	_name.custom_minimum_size.y = 52
	_name.text_submitted.connect(func(_t): _name.release_focus())
	_name.focus_exited.connect(_rename)
	box.add_child(_name)
	var bar := HBoxContainer.new()
	box.add_child(bar)
	_button(bar, "+ Camada", add_layer)
	_delete = _button(bar, "Excluir", delete_layer)
	_assign = _button(box, "Peça para esta camada", assign_piece)
	var tip := Label.new()
	tip.text = "Grupo: camadas com o mesmo número colidem entre si. Grupo - não colide."
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(tip)


func _build_physics() -> void:
	var box := _page("Física")
	_enabled = _button(box, "", func(): _change("Física", func(): project.physics.enabled = not project.physics.enabled))
	_slider(box, "gravity", "Gravidade", -3000, 3000, 50)
	_slider(box, "bounce", "Quique", 0, 1, 0.05)
	_slider(box, "friction", "Atrito", 0, 1, 0.05)
	_bounds = _button(box, "", func(): _change("Limites", func():
		project.physics.bounds = ((project.physics.bounds + 1) % 3) as PhysicsSettings.Bounds))
	box.add_child(HSeparator.new())
	_kind = _button(box, "", cycle_piece_physics)
	_slider(box, "stiffness", "Firmeza (mole a dura)", 0, 1, 0.05)
	box.add_child(HSeparator.new())
	_button(box, "Gravar física em chaves", func(): bake_requested.emit())


func _build_mesh() -> void:
	var box := _page("Malha")
	_mesh = _button(box, "", cycle_mesh)
	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	for t in [[Stage.Mode.MOVE, "Mover peça"], [Stage.Mode.DEFORM, "Deformar"], [Stage.Mode.SOFTEN, "Amolecer"], [Stage.Mode.HARDEN, "Endurecer"]]:
		var m: int = t[0]
		_tools[m] = _button(grid, t[1], func(): pick_tool(m))
	var l := Label.new()
	l.text = "Tamanho do pincel"
	box.add_child(l)
	var s := HSlider.new()
	s.focus_mode = Control.FOCUS_NONE
	s.min_value = 0.05
	s.max_value = 0.7
	s.step = 0.01
	s.value = 0.25
	s.custom_minimum_size.y = 44
	s.value_changed.connect(func(v): brush_changed.emit(v))
	box.add_child(s)
	_button(box, "Zerar forma neste frame", reset_shape)
	_slider(box, "sway", "Balanço das partes moles", 0, 2, 0.05)
	var tip := Label.new()
	tip.text = "Laranja: mole, balança no Play. Azul: duro, não deforma."
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(tip)


func _slider(box: Node, key: String, title: String, lo: float, hi: float, step: float) -> void:
	var l := Label.new()
	box.add_child(l)
	var s := HSlider.new()
	s.focus_mode = Control.FOCUS_NONE
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.custom_minimum_size.y = 44
	box.add_child(s)
	_sliders[key] = [s, l, title]
	s.drag_started.connect(func(): _dragging = true; gesture_begin.call(title))
	s.value_changed.connect(func(v): _slide(key, v))
	s.drag_ended.connect(func(_c): _dragging = false; gesture_end.call(); refresh())


func _slide(key: String, v: float) -> void:
	if _loading:
		return
	var apply := func():
		if key == "stiffness":
			if project.pieces.has(piece_id):
				(project.pieces[piece_id] as Piece).stiffness = v
		else:
			project.physics.set(key, v)
	if _dragging:
		apply.call()
		_slider_text(key, v)
	else:
		_change(_sliders[key][2], apply)


func _slider_text(key: String, v: float) -> void:
	_sliders[key][1].text = "%s: %s" % [_sliders[key][2], str(snappedf(v, 0.01))]


# ---------- atualização ----------
func refresh() -> void:
	if project.layer_by_id(active_layer) == null:
		active_layer = project.layers[-1].id
	_loading = true
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	for i in range(project.layers.size() - 1, -1, -1): # a da frente em cima
		_rows.add_child(_row(project.layers[i], i))
	if not _name.has_focus():
		_name.text = project.layer_by_id(active_layer).name
	_delete.disabled = project.layers.size() <= 1
	var p: Piece = project.pieces.get(piece_id)
	_assign.disabled = p == null or p.layer_id == active_layer
	var ph := project.physics
	_enabled.text = "Física: LIGADA" if ph.enabled else "Física: desligada"
	_bounds.text = BOUND_NAMES[ph.bounds]
	for key in ["gravity", "bounce", "friction", "sway"]:
		_sliders[key][0].value = ph.get(key)
		_slider_text(key, ph.get(key))
	_mesh.disabled = p == null
	_mesh.text = "Selecione uma peça" if p == null else ("Malha: desligada" if p.mesh == null else "Malha: %d x %d" % [p.mesh.cols, p.mesh.rows])
	_kind.disabled = p == null
	_kind.text = "Selecione uma peça" if p == null else KIND_NAMES[_kind_of(p)]
	var s: HSlider = _sliders["stiffness"][0]
	s.editable = p != null and p.physics and not p.loose
	s.value = p.stiffness if p != null else 0.0
	_slider_text("stiffness", s.value)
	_loading = false


func _row(l: Layer, index: int) -> Control:
	var row := HBoxContainer.new()
	var id := l.id
	var b := _button(row, l.name, func(): select_layer(id))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if id == active_layer:
		b.modulate = Color(1, 0.9, 0.4)
	_button(row, "Vê" if l.visible else "--", func(): _change("Visibilidade", func(): l.visible = not l.visible), 46).tooltip_text = "Mostrar/ocultar"
	_button(row, "Trav" if l.locked else "Livre", func(): _change("Travar camada", func(): l.locked = not l.locked), 62)
	_button(row, "G%d" % l.collision_group if l.collision_group > 0 else "G-", func(): _change("Grupo de colisão", func():
		l.collision_group = (l.collision_group + 1) % (Limits.MAX_COLLISION_GROUP + 1)), 50)
	_button(row, "+", func(): _change("Subir camada", func(): project.move_layer(id, 1)), 40).disabled = index == project.layers.size() - 1
	_button(row, "-", func(): _change("Descer camada", func(): project.move_layer(id, -1)), 40).disabled = index == 0
	return row


func _change(label: String, fn: Callable) -> void:
	edit.call(label, fn)
	refresh()
	structure_changed.emit()


# ---------- comandos ----------
func select_layer(id: String) -> void:
	_name.release_focus() # conclui a renomeação da camada anterior
	active_layer = id
	refresh()


func add_layer() -> void:
	_change("Nova camada", func():
		var l := project.add_layer("Camada %d" % (project.layers.size() + 1))
		if l != null:
			active_layer = l.id)


func delete_layer() -> void:
	_change("Excluir camada", func(): project.remove_layer(active_layer))


func assign_piece() -> void:
	_change("Mudar de camada", func(): project.set_piece_layer(piece_id, active_layer))


func _rename() -> void:
	var l := project.layer_by_id(active_layer)
	var n := Limits.clean_name(_name.text, l.name if l else "Camada")
	if l != null and n != l.name:
		_change("Renomear camada", func(): l.name = n)


const MESH_CELLS := [8, 16, 24]


## Desligada -> grossa -> média -> fina -> desligada.
func cycle_mesh() -> void:
	var p: Piece = project.pieces.get(piece_id)
	if p == null:
		return
	var i := -1 if p.mesh == null else MESH_CELLS.find(maxi(p.mesh.cols, p.mesh.rows))
	var id := piece_id
	_change("Malha", func():
		if i + 1 < MESH_CELLS.size():
			MeshOps.set_detail(project, id, MESH_CELLS[i + 1])
		else:
			MeshOps.remove(project, id))


## Ferramentas de malha ligam a malha sozinhas na peça selecionada.
func pick_tool(m: int) -> void:
	var p: Piece = project.pieces.get(piece_id)
	if m != Stage.Mode.MOVE and p != null and p.mesh == null and not project.is_piece_locked(piece_id):
		var id := piece_id
		_change("Malha", func(): MeshOps.set_detail(project, id, MESH_CELLS[1]))
	tool_requested.emit(m)


func show_tool(m: int) -> void:
	for k in _tools:
		(_tools[k] as Button).modulate = Color(1, 0.9, 0.4) if k == m else Color.WHITE


signal shape_reset_requested


func reset_shape() -> void:
	shape_reset_requested.emit()


static func _kind_of(p: Piece) -> int:
	return 0 if not p.physics else (2 if p.loose else 1)


func cycle_piece_physics() -> void:
	var p: Piece = project.pieces.get(piece_id)
	if p == null:
		return
	var k := (_kind_of(p) + 1) % 3
	_change("Física da peça", func():
		p.physics = k > 0
		p.loose = k == 2)
