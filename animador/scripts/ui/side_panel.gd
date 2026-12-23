class_name SidePanel
extends TabContainer
## Painel lateral com as abas "Peças", "Base", "Camadas", "Física" e "Malha". Não altera o projeto
## sozinho: toda mudança passa por `edit` (Callable(rótulo, função)), que o
## editor liga ao histórico.

signal structure_changed
signal bake_requested
signal tool_requested(mode: int)
signal brush_changed(value: float)
signal piece_requested(id: String)
signal base_command(command: String) # image, pieces, library, remove, sheet, fit, make
signal base_tool_requested(tool: String)
signal piece_command(command: String) # import, block, model, duplicate, delete

const BOUND_NAMES := ["Limites: nenhum", "Limites: chão", "Limites: caixa"]
const KIND_NAMES := ["Peça: sem física", "Peça: presa ao master", "Peça: solta"]

var project: AnimProject
var piece_id := ""
var stage: Stage
var piece_tree: Tree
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


func setup(p: AnimProject, st: Stage, edit_fn: Callable, begin_fn: Callable, end_fn: Callable) -> void:
	project = p
	stage = st
	edit = edit_fn
	gesture_begin = begin_fn
	gesture_end = end_fn
	custom_minimum_size.x = 400
	get_tab_bar().focus_mode = Control.FOCUS_NONE
	_build_pieces()
	_build_base()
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


func _option(box: Node, title: String, cb: Callable) -> OptionButton:
	var row := HBoxContainer.new()
	box.add_child(row)
	var l := Label.new()
	l.text = title
	l.custom_minimum_size.x = 84
	row.add_child(l)
	var o := OptionButton.new()
	o.custom_minimum_size.y = 48
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.clip_text = true
	o.fit_to_longest_item = false
	o.focus_mode = Control.FOCUS_NONE
	o.get_popup().add_theme_constant_override("v_separation", 18)
	o.item_selected.connect(func(i): cb.call(o.get_item_metadata(i)))
	row.add_child(o)
	return o


var _piece_name: LineEdit
var _piece_attrs: Control
var _piece_layer: OptionButton
var _piece_parent: OptionButton
var _piece_kind: OptionButton
var _piece_visible: CheckBox
var _opacity_key: Button
var _dup: Button
var _del: Button
var _renaming := ""        # peça cujo nome está sendo digitado
var _tree_sig := []


func _build_pieces() -> void:
	var box := _page("Peças")
	var add := HBoxContainer.new()
	box.add_child(add)
	for c in [["+ Imagem", "import"], ["+ Modelo", "model"], ["+ Bloco", "block"]]:
		var cmd: String = c[1]
		_button(add, c[0], func(): piece_command.emit(cmd))
	_button(box, "Animar personagem", func(): piece_command.emit("animate"))
	piece_tree = Tree.new()
	piece_tree.columns = 2
	piece_tree.hide_root = true
	piece_tree.custom_minimum_size.y = 250
	piece_tree.focus_mode = Control.FOCUS_NONE
	piece_tree.select_mode = Tree.SELECT_ROW
	piece_tree.set_column_expand(1, false)
	piece_tree.set_column_custom_minimum_width(1, 52)
	piece_tree.add_theme_constant_override("v_separation", 10)
	piece_tree.item_selected.connect(func():
		if not _loading:
			piece_requested.emit(piece_tree.get_selected().get_metadata(0)))
	piece_tree.item_edited.connect(func(): # caixinha "aparece"
		var it := piece_tree.get_edited()
		var p: Piece = project.pieces.get(it.get_metadata(0))
		if p != null and not _loading:
			var on := it.is_checked(1)
			_change.call_deferred("Mostrar peça", func(): p.visible = on))
	box.add_child(piece_tree)
	var attrs := VBoxContainer.new()
	_piece_attrs = attrs
	box.add_child(attrs)
	_piece_name = LineEdit.new()
	_piece_name.max_length = Limits.MAX_NAME
	_piece_name.placeholder_text = "Nome da peça"
	_piece_name.custom_minimum_size.y = 52
	_piece_name.focus_entered.connect(func(): _renaming = piece_id)
	_piece_name.text_submitted.connect(func(_t): _piece_name.release_focus())
	_piece_name.focus_exited.connect(_rename_piece)
	attrs.add_child(_piece_name)
	_piece_layer = _option(attrs, "Camada", func(v): _change("Mudar de camada", func(): project.set_piece_layer(piece_id, v)))
	_piece_parent = _option(attrs, "Presa a", func(v): _change("Mudar master", func(): PieceOps.reparent(project, piece_id, v, stage.frame)))
	_piece_view = _option(attrs, "Vista", func(v): _change("Vista da personagem", func(): _root().view = v))
	_piece_kind = _option(attrs, "Física", set_piece_kind)
	_slider(attrs, "opacity", "Opacidade", 0, 1, 0.05)
	_opacity_key = _button(attrs, "", func(): _change("Chave de opacidade", func():
		PieceOps.toggle_opacity_key(stage.clip, project.pieces[piece_id], int(stage.frame))))
	var bar := HBoxContainer.new()
	attrs.add_child(bar)
	_button(bar, "Para trás", func(): _change("Ordem", func(): PieceOps.move_z(project, piece_id, -1)))
	_button(bar, "Para a frente", func(): _change("Ordem", func(): PieceOps.move_z(project, piece_id, 1)))
	bar = HBoxContainer.new()
	attrs.add_child(bar)
	_dup = _button(bar, "Duplicar", func(): piece_command.emit("duplicate"))
	_del = _button(bar, "Excluir", func(): piece_command.emit("delete"))


func _rename_piece() -> void:
	var p: Piece = project.pieces.get(_renaming)
	_renaming = ""
	if p == null:
		return
	var n := Limits.clean_name(_piece_name.text, p.name)
	if n != p.name:
		_change("Renomear peça", func(): p.name = n)


## 0 = sem física, 1 = presa ao master, 2 = solta. Liga a física do projeto junto.
func set_piece_kind(k: int) -> void:
	var p: Piece = project.pieces.get(piece_id)
	if p == null:
		return
	_change("Física da peça", func():
		p.physics = k > 0
		p.loose = k == 2
		if k > 0:
			project.physics.enabled = true)


## Só o que depende do frame atual (chamado ao trocar de frame).
func sync_frame() -> void:
	var p: Piece = project.pieces.get(piece_id)
	if p == null or _dragging:
		return
	var was := _loading
	_loading = true
	var v := PieceOps.opacity(stage.clip, p, stage.frame)
	_sliders["opacity"][0].value = v
	_opacity_text(v)
	_loading = was
	var t := stage.clip.track(piece_id, "o")
	_opacity_key.text = "Animar opacidade: criar chave" if t == null else ("Tirar chave de opacidade" if t.has_key(int(stage.frame)) else "Criar chave de opacidade")


func _opacity_text(v: float) -> void:
	_sliders["opacity"][1].text = "Opacidade: %d%%" % roundi(v * 100)


func _refresh_pieces() -> void:
	var sig := []
	for id in project.piece_order:
		var q: Piece = project.pieces[id]
		sig.append([id, q.name, q.parent_id, q.visible])
	if sig != _tree_sig: # a lista só é refeita quando muda
		_tree_sig = sig
		_fill_tree()
	piece_tree.deselect_all()
	if _items.has(piece_id):
		(_items[piece_id] as TreeItem).select(0)
		piece_tree.scroll_to_item(_items[piece_id])
	var p: Piece = project.pieces.get(piece_id)
	_piece_attrs.visible = p != null
	if p == null:
		return
	if not _piece_name.has_focus():
		_piece_name.text = p.name
	_fill(_piece_layer, project.layers.map(func(l): return [l.name, l.id]), p.layer_id)
	var parents := [["Nada (livre)", ""]]
	for id in project.piece_order:
		if id != piece_id and not _is_under(id, piece_id):
			parents.append([(project.pieces[id] as Piece).name, id])
	_fill(_piece_parent, parents, p.parent_id)
	var auto := ViewGuess.from_pieces(project, piece_id)
	_fill(_piece_view, [["Automática: " + ViewGuess.SHORT[auto].to_lower(), ""]] + _views(), _root().view)
	_fill(_piece_kind, [["Sem física", 0], ["Balança, presa", 1], ["Cai, solta", 2]], _kind_of(p))
	var locked := project.is_piece_locked(piece_id)
	_piece_parent.disabled = locked
	_opacity_key.disabled = locked
	_del.disabled = locked
	(_sliders["opacity"][0] as HSlider).editable = not locked
	sync_frame()


func _fill(o: OptionButton, items: Array, current: Variant) -> void:
	o.clear()
	for i in items.size():
		o.add_item(items[i][0])
		o.set_item_metadata(i, items[i][1])
		if items[i][1] == current:
			o.select(i)


func _is_under(id: String, root_id: String) -> bool:
	while id != "" and project.pieces.has(id):
		if id == root_id:
			return true
		id = (project.pieces[id] as Piece).parent_id
	return false


var _items := {}           # id -> TreeItem


func _fill_tree() -> void:
	piece_tree.clear()
	_items = {"": piece_tree.create_item()}
	var rig := Rig.new()
	rig.rebuild(project)
	var kids := {}
	for id in project.piece_order:
		kids.get_or_add((project.pieces[id] as Piece).parent_id, []).append(id)
	for id in rig.order: # master sempre antes; irmãos na ordem de criação
		for k in kids.get((project.pieces[id] as Piece).parent_id, []):
			if _items.has(k):
				continue
			var p: Piece = project.pieces[k]
			var it := piece_tree.create_item(_items.get(p.parent_id, _items[""]))
			it.set_text(0, p.name)
			it.set_metadata(0, k)
			it.disable_folding = true # um toque perto do nome esconderia peças
			it.set_cell_mode(1, TreeItem.CELL_MODE_CHECK)
			it.set_editable(1, true)
			it.set_checked(1, p.visible)
			it.set_tooltip_text(1, "Mostrar ou ocultar")
			_items[k] = it


# ---------- base ----------
var base_result: Label
var _base_tools := {}
var _base_need: Array[Button] = [] # só funcionam com uma base
var _base_show: CheckBox
var _base_make: Button
var _base_view: OptionButton
var _piece_view: OptionButton
var _slot: OptionButton


func _label(box: Node, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(l)
	return l


func _build_base() -> void:
	var box := _page("Base")
	base_result = _label(box, "")
	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	for c in [["Silhueta de imagem", "image"], ["Silhuetas prontas", "library"], ["Silhueta das peças", "pieces"], ["Tirar base", "remove"]]:
		var cmd: String = c[1]
		var b := _button(grid, c[0], func(): base_command.emit(cmd))
		if cmd == "remove":
			_base_need.append(b)
	_base_show = CheckBox.new()
	_base_show.text = "Mostrar a base"
	_base_show.custom_minimum_size.y = 44
	_base_show.focus_mode = Control.FOCUS_NONE
	_base_show.toggled.connect(func(on):
		if not _loading and project.base != null:
			_change("Mostrar base", func(): project.base.visible = on))
	box.add_child(_base_show)
	_base_view = _option(box, "Vista", func(v): _change("Vista da base", func(): _set_base_view(v)))
	_label(box, "Editar a base")
	grid = GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	for c in [["Mover juntas", "joint"], ["Puxar forma", "push"], ["Somar forma", "add"], ["Apagar forma", "erase"]]:
		var tool: String = c[1]
		_base_tools[tool] = _button(grid, c[0], func(): base_tool_requested.emit(tool))
		_base_need.append(_base_tools[tool])
	_label(box, "Tamanho do pincel")
	var s := HSlider.new()
	s.focus_mode = Control.FOCUS_NONE
	s.min_value = 8
	s.max_value = 240
	s.value = stage.base_radius
	s.custom_minimum_size.y = 44
	s.value_changed.connect(func(v): stage.base_radius = v)
	box.add_child(s)
	_label(box, "Montagem e rig automáticos")
	_base_need.append(_button(box, "Importar folha de peças", func(): base_command.emit("sheet")))
	_base_need.append(_button(box, "Encaixar as peças na base", func(): base_command.emit("fit")))
	_base_make = _button(box, "", func(): base_command.emit("make"))
	_base_need.append(_base_make)
	_slot = _option(box, "Esta peça", func(v): _change("Parte do corpo", func(): AutoRig.set_slot(project, piece_id, v)))


func _refresh_base() -> void:
	var b := project.base
	for c in _base_need:
		c.disabled = b == null
	_base_show.disabled = b == null
	_base_show.button_pressed = b != null and b.visible
	if b == null:
		base_result.text = "A base é a silhueta guia: as peças se encaixam dentro dela. Escolha uma para começar."
	elif base_result.text.begins_with("A base é"):
		base_result.text = "Ajuste a forma e as juntas; depois monte as peças."
	_base_make.text = "Criar peças a partir da base"
	for id in project.pieces:
		if (project.pieces[id] as Piece).auto:
			_base_make.text = "Atualizar as peças da base"
	_base_view.disabled = b == null
	_fill(_base_view, ([["Não identificada", ""]] if b == null or b.view == "" else []) + _views(), b.view if b != null else "")
	var p: Piece = project.pieces.get(piece_id)
	_slot.disabled = p == null
	var items := []
	if p != null:
		var g := AutoRig.guess_slot(p.name)
		items.append(["Pelo nome: " + (BaseShape.part(g)[0] if g != "" else "nenhuma"), ""])
		for k in BaseShape.all_parts():
			items.append([BaseShape.part(k)[0], k])
	_fill(_slot, items, p.slot if p != null else "")


static func _views() -> Array:
	return ViewGuess.SHORT.keys().map(func(v): return [ViewGuess.SHORT[v], v])


func _root() -> Piece:
	return project.pieces[AnimApply.family(project, piece_id)[0]]


## A personagem montada nesta base muda junto.
func _set_base_view(v: String) -> void:
	project.base.view = v
	for id in project.pieces:
		var p: Piece = project.pieces[id]
		if p.parent_id == "" and p.slot != "":
			p.view = v


func show_base_tool(tool: String) -> void:
	for k in _base_tools:
		(_base_tools[k] as Button).modulate = Color(1, 0.9, 0.4) if k == tool else Color.WHITE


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
		elif key == "opacity":
			if project.pieces.has(piece_id):
				PieceOps.set_opacity(stage.clip, project.pieces[piece_id], int(stage.frame), v)
				stage.queue_redraw()
		else:
			project.physics.set(key, v)
	if _dragging:
		apply.call()
		_slider_text(key, v)
	else:
		_change(_sliders[key][2], apply)


func _slider_text(key: String, v: float) -> void:
	if key == "opacity":
		_opacity_text(v)
		return
	_sliders[key][1].text = "%s: %s" % [_sliders[key][2], str(snappedf(v, 0.01))]


# ---------- atualização ----------
func refresh() -> void:
	if project.layer_by_id(active_layer) == null:
		active_layer = project.layers[-1].id
	_loading = true
	_refresh_pieces()
	_refresh_base()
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
