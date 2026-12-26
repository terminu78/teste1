class_name DistortMode
extends PanelContainer
## Modo Distorcer: pinos sobre a imagem que puxam o desenho, e movimentos prontos.
## O palco repassa os toques e o desenho das guias enquanto o modo está ligado.

signal finished
signal edit_begin(label: String)
signal edit_end
signal changed             # chaves mudaram
signal piece_picked(id: String)
signal message(text: String)

const HIT := 20.0          # raio de toque do pino, em pixels da tela

var project: AnimProject
var stage: Stage
var pin := -1              # pino escolhido
var buttons := {}
var motion := "respirar"
var power := 1.0
var turns := 2
var _drag: WarpDrag
var _was := Vector2.ZERO
var _from := Vector2.ZERO
var _turns_label: Label
var _reach := {}           # cache: [imagem, malha] -> {pino -> distâncias}
var _reach_sig := []


func _init(p: AnimProject, s: Stage) -> void:
	project = p
	stage = s


func _ready() -> void:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.1, 0.1, 0.13, 0.94)
	st.set_content_margin_all(4)
	add_theme_stylebox_override("panel", st)
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	var box := VBoxContainer.new()
	add_child(box)
	var row := _row(box)
	_button(row, "Sair", func(): finished.emit())
	buttons["auto"] = _button(row, "Pinos automáticos", auto_pins)
	buttons["remove"] = _button(row, "Tirar pino", remove_pin)
	buttons["reset"] = _button(row, "Zerar neste quadro", reset_shape)
	buttons["clear"] = _button(row, "Limpar tudo", clear_all)
	row = _row(box)
	var l := Label.new()
	l.text = " Movimento pronto"
	row.add_child(l)
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.custom_minimum_size = Vector2(150, 56)
	o.get_popup().add_theme_constant_override("v_separation", 18)
	for k in WarpOps.MOTIONS:
		o.add_item(WarpOps.MOTIONS[k])
	o.item_selected.connect(func(i): motion = WarpOps.MOTIONS.keys()[i])
	row.add_child(o)
	buttons["motion"] = o
	l = Label.new()
	l.text = " Força"
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = 0.2
	s.max_value = 3.0
	s.step = 0.1
	s.value = power
	s.focus_mode = Control.FOCUS_NONE
	s.custom_minimum_size = Vector2(140, 56)
	s.value_changed.connect(func(v): power = v)
	row.add_child(s)
	_turns_label = Label.new()
	_turns_label.custom_minimum_size.x = 96
	_button(row, "-", func(): set_turns(turns - 1)).custom_minimum_size.x = 48
	row.add_child(_turns_label)
	_button(row, "+", func(): set_turns(turns + 1)).custom_minimum_size.x = 48
	buttons["apply"] = _button(row, "Aplicar", apply_motion)
	set_turns(maxi(1, roundi(stage.clip.length / float(stage.clip.fps) / 2.0))) # uma volta a cada 2 s
	refresh()


func _row(box: Node) -> HBoxContainer:
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size.y = 64
	sc.mouse_filter = Control.MOUSE_FILTER_STOP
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


func piece() -> Piece:
	return project.pieces.get(stage.selected)


func _shape() -> PackedVector2Array:
	return MeshOps.shape_at(stage.clip, stage.selected, stage.frame)


func refresh() -> void:
	var p := piece()
	if p == null or pin >= p.pins.size():
		pin = -1
	var ok := p != null and not project.is_piece_locked(p.id)
	for k in ["auto", "apply"]:
		buttons[k].disabled = not ok
	buttons["remove"].disabled = not ok or pin < 0
	buttons["reset"].disabled = not ok or _shape().is_empty()
	buttons["clear"].disabled = not ok or (p.pins.is_empty() and stage.clip.track(p.id, "m") == null)
	stage.queue_redraw()


func set_turns(n: int) -> void:
	turns = clampi(n, 1, 60)
	_turns_label.text = "%d %s" % [turns, "vez" if turns == 1 else "vezes"]


# ---------- comandos ----------
func _do(label: String, fn: Callable) -> void:
	edit_begin.emit(label)
	fn.call()
	edit_end.emit()
	changed.emit()
	refresh()


func auto_pins() -> void:
	var p := piece()
	if p == null:
		return
	var img := ProjectIO.load_image(stage.dir_name, stage.image_of(p, stage.clip, stage.frame))
	var list := WarpOps.auto_pins(p, img)
	_do("Pinos automáticos", func():
		WarpOps.ensure_mesh(project, p.id)
		p.pins = list)
	message.emit("Arraste um pino para mexer a imagem. Vá para outro quadro e arraste de novo: a animação se faz entre os dois.")


func remove_pin() -> void:
	var p := piece()
	if p != null and pin >= 0 and not project.is_piece_locked(p.id):
		_do("Tirar pino", func(): p.pins.remove_at(pin))


func reset_shape() -> void:
	var p := piece()
	if p == null or p.mesh == null:
		return
	var flat := PackedVector2Array()
	flat.resize(p.mesh.count())
	_do("Zerar forma", func(): stage.clip.set_key(p.id, "m", int(stage.frame), flat))


func clear_all() -> void:
	var p := piece()
	if p != null:
		_do("Limpar distorção", func():
			p.pins.clear()
			WarpOps.clear(stage.clip, p.id))
		message.emit("A imagem voltou ao normal")


func apply_motion() -> void:
	var p := piece()
	if p == null:
		return
	if stage.clip.length < 4:
		message.emit("A animação é curta demais: aumente a duração em Formato")
		return
	var n := mini(turns, maxi(1, stage.clip.length / 4))
	_do("Movimento: " + WarpOps.MOTIONS[motion], func(): WarpOps.motion(project, stage.clip, p.id, motion, power, n))
	message.emit("%s na animação inteira, sem emenda. Aperte Play. Endurecer, na aba Malha, segura uma parte parada." % WarpOps.MOTIONS[motion])


# ---------- palco ----------
func _at(p: Piece, i: int) -> Vector2:
	return (stage._xf[p.id] as Transform2D) * (WarpOps.pin_at(p, _shape(), i) - p.pivot)


func draw_guides() -> void:
	var p := piece()
	if p == null or not stage._xf.has(p.id):
		return
	var px := 1.0 / maxf(stage.scale.x, 0.0001)
	for i in p.pins.size():
		var at := _at(p, i)
		stage.draw_circle(at, 10.0 * px, Color(0, 0, 0, 0.6))
		stage.draw_circle(at, 8.0 * px, Color(1, 0.35, 0.3) if i == pin else Color(1, 0.85, 0.2))


func hit(pt: Vector2) -> int:
	var p := piece()
	var best := -1
	if p == null or not stage._xf.has(p.id):
		return best
	var near := HIT / maxf(stage.get_global_transform().get_scale().x, 0.0001)
	for i in p.pins.size():
		var d := _at(p, i).distance_to(pt)
		if d < near:
			near = d
			best = i
	return best


## O arrasto é para a vista? No vazio, longe da peça e dos pinos.
func outside(pt: Vector2) -> bool:
	return hit(pt) < 0 and stage.pick(pt) == ""


func input(kind: int, pt: Vector2) -> void:
	if kind == 1:
		_press(pt)
	elif kind == 3 and _drag != null:
		var p := piece()
		if p == null:
			return
		var d := stage._to_image(p.id, pt) - _was
		if _drag.moved or pt.distance_to(_from) * stage.scale.x > 3.0:
			stage.clip.set_key(p.id, "m", int(stage.frame), _drag.shape(d))
			changed.emit()
			stage.queue_redraw()
	elif kind == 2 and _drag != null:
		_drag = null
		edit_end.emit()
		refresh()


func _press(pt: Vector2) -> void:
	if _drag != null:
		return
	var i := hit(pt)
	if i < 0:
		var id := stage.pick(pt)
		if id != "" and id != stage.selected:
			pin = -1
			piece_picked.emit(id)
			refresh()
			return
	var p := piece()
	if p == null or project.is_piece_locked(p.id) or absf((stage._xf[p.id] as Transform2D).determinant()) < 0.000001:
		return
	if i < 0 and p.pins.size() >= Limits.MAX_PINS:
		message.emit("Limite de pinos atingido")
		return
	edit_begin.emit("Distorcer")
	WarpOps.ensure_mesh(project, p.id)
	var at := stage._to_image(p.id, pt)
	if i < 0: # clique na imagem: pino novo, já na mão
		p.pins.append(WarpOps.to_rest(p, _shape(), at))
		i = p.pins.size() - 1
	pin = i
	_was = at
	_from = pt
	_drag = WarpDrag.new(p, _shape(), i, _distances(p))
	refresh()


func _distances(p: Piece) -> Array[PackedFloat32Array]:
	var rel := stage.image_of(p, stage.clip, stage.frame)
	var sig := [p.id, rel, p.mesh.cols, p.mesh.rows]
	if sig != _reach_sig:
		_reach_sig = sig
		_reach = {}
	var out: Array[PackedFloat32Array] = []
	var on := PackedByteArray()
	for v in p.pins:
		if not _reach.has(v):
			if on.is_empty():
				on = WarpOps.inside(p, stage.solid(rel))
			_reach[v] = WarpOps.reach(p, on, v)
		out.append(_reach[v])
	return out


func key(code: int) -> bool:
	match code:
		KEY_ESCAPE: finished.emit()
		KEY_DELETE, KEY_BACKSPACE:
			if pin < 0:
				return false
			remove_pin()
		_: return false
	return true
