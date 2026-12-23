class_name Timeline
extends Control
## Linha do tempo com duas vistas:
##  - FOLHA: uma linha por peça, losangos = chaves. Toque seleciona, arraste move.
##  - CURVAS: curva de uma propriedade da peça selecionada; arraste um ponto
##    para mudar valor (vertical) e tempo (horizontal).
## Toda edição emite edit_begin / edit_end (para o desfazer) e changed.

signal frame_requested(frame: int)
signal piece_requested(piece_id: String)
signal edit_begin(label: String)
signal edit_end
signal changed

enum View { DOPESHEET, CURVES }

const NAME_W := 150.0
const RULER_H := 32.0
const ROW_H := 40.0
const BAR_W := 26.0
const MODE_NAMES := ["Linear", "Degrau", "Suave", "Entrada", "Saída"]
const PROP_NAMES := {"x": "Posição X", "y": "Posição Y", "r": "Rotação", "sx": "Largura", "sy": "Altura", "o": "Opacidade"}
const PROP_COLORS := {
	"x": Color(1.0, 0.45, 0.45), "y": Color(0.45, 1.0, 0.5), "r": Color(0.5, 0.65, 1.0),
	"sx": Color(1.0, 0.85, 0.4), "sy": Color(0.9, 0.55, 1.0),
	"o": Color(0.85, 0.85, 0.85),
}

var project: AnimProject
var clip: AnimClip
var frame := 0
var selected_piece := ""
var selection := {}          # "pid:frame" -> [pid, frame]
var view := View.DOPESHEET
var curve_prop := "x"
var multi := false
var cell_w := 20.0
var scroll_x := 0.0
var scroll_y := 0.0
var clipboard := {}
var next_mode := Track.Interp.STEP

var _hbar: HScrollBar
var _vbar: VScrollBar
var _drag := ""              # "", "scrub", "keys", "point"
var _drag_from := 0
var _drag_delta := 0
var _pt_cell := []
var _pt_prop := ""
var _pt_pos := Vector2.ZERO
var _range := Vector2(0, 1)


func _ready() -> void:
	clip_contents = true
	_hbar = HScrollBar.new()
	_hbar.value_changed.connect(func(v): scroll_x = v; queue_redraw())
	add_child(_hbar)
	_vbar = VScrollBar.new()
	_vbar.value_changed.connect(func(v): scroll_y = v; queue_redraw())
	add_child(_vbar)
	resized.connect(layout)
	layout()


func setup(p: AnimProject, c: AnimClip) -> void:
	project = p
	clip = c
	selection.clear()
	layout()


# ---------- geometria ----------
func layout() -> void:
	if _hbar == null:
		return
	var view_w := maxf(size.x - NAME_W - BAR_W, 1.0)
	var content_w := (clip.length if clip else 1) * cell_w
	scroll_x = clampf(scroll_x, 0.0, maxf(content_w - view_w, 0.0))
	_hbar.position = Vector2(NAME_W, size.y - BAR_W)
	_hbar.size = Vector2(view_w, BAR_W)
	_hbar.max_value = maxf(content_w, view_w)
	_hbar.page = view_w
	_hbar.set_value_no_signal(scroll_x)
	var view_h := maxf(size.y - RULER_H - BAR_W, 1.0)
	var content_h := (project.piece_order.size() * ROW_H) if (project and view == View.DOPESHEET) else 0.0
	scroll_y = clampf(scroll_y, 0.0, maxf(content_h - view_h, 0.0))
	_vbar.position = Vector2(size.x - BAR_W, RULER_H)
	_vbar.size = Vector2(BAR_W, view_h)
	_vbar.max_value = maxf(content_h, view_h)
	_vbar.page = view_h
	_vbar.set_value_no_signal(scroll_y)
	_vbar.visible = content_h > view_h
	queue_redraw()


func frame_x(f: float) -> float:
	return NAME_W + (f + 0.5) * cell_w - scroll_x


func frame_at(x: float) -> int:
	return floori((x - NAME_W + scroll_x) / cell_w)


func ensure_visible(f: int) -> void:
	var x := frame_x(f)
	var view_w := size.x - NAME_W - BAR_W
	if x < NAME_W or x > NAME_W + view_w:
		scroll_x = clampf(f * cell_w - view_w * 0.3, 0.0, maxf(clip.length * cell_w - view_w, 0.0))
		_hbar.set_value_no_signal(scroll_x)


func zoom(factor: float) -> void:
	cell_w = clampf(cell_w * factor, 6.0, 80.0)
	layout()


func _row_at(y: float) -> int:
	if y < RULER_H:
		return -1
	var r := floori((y - RULER_H + scroll_y) / ROW_H)
	return r if r >= 0 and r < project.piece_order.size() else -1


# ---------- desenho ----------
func _draw() -> void:
	if project == null or clip == null:
		return
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.11, 0.11, 0.14))
	var view_w := size.x - NAME_W - BAR_W
	var f0 := maxi(0, floori(scroll_x / cell_w))
	var f1 := mini(clip.length - 1, ceili((scroll_x + view_w) / cell_w))
	if view == View.DOPESHEET:
		_draw_sheet(font, f0, f1)
	else:
		_draw_curves(font, f0, f1)
	# régua
	draw_rect(Rect2(NAME_W, 0, size.x - NAME_W, RULER_H), Color(0.2, 0.2, 0.27))
	var step := maxi(1, ceili(34.0 / cell_w))
	for f in range(f0, f1 + 1):
		if f % step == 0:
			draw_string(font, Vector2(frame_x(f) - 6, 21), str(f), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.8, 0.8, 0.9))
			draw_line(Vector2(frame_x(f), RULER_H - 6), Vector2(frame_x(f), RULER_H), Color(0.6, 0.6, 0.7))
	# cabeça de reprodução
	var px := frame_x(frame)
	if px >= NAME_W:
		draw_line(Vector2(px, 0), Vector2(px, size.y - BAR_W), Color(1, 0.3, 0.3), 2.0)
	draw_rect(Rect2(0, 0, NAME_W, RULER_H), Color(0.2, 0.2, 0.27))
	draw_string(font, Vector2(8, 21), "Curvas" if view == View.CURVES else "Folha", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.9, 0.9, 1))


func _draw_sheet(font: Font, f0: int, f1: int) -> void:
	var preview := _drag == "keys" and _drag_delta != 0
	for i in project.piece_order.size():
		var y := RULER_H + i * ROW_H - scroll_y
		if y + ROW_H < RULER_H or y > size.y:
			continue
		var id: String = project.piece_order[i]
		var bg := Color(0.17, 0.2, 0.28) if id == selected_piece else (Color(0.14, 0.14, 0.18) if i % 2 == 0 else Color(0.12, 0.12, 0.16))
		draw_rect(Rect2(NAME_W, y, size.x - NAME_W, ROW_H), bg)
		for f in clip.key_frames(id):
			if f < f0 or f > f1:
				continue
			var sel := selection.has(KeyOps.cell_key(id, f))
			var c := Vector2(frame_x(f), y + ROW_H * 0.5)
			_diamond(c, 9.0, Color(1, 0.85, 0.2) if sel else Color(0.75, 0.78, 0.9), 0.4 if (sel and preview) else 1.0)
		if preview:
			for cell in selection.values():
				if cell[0] == id:
					_diamond(Vector2(frame_x(cell[1] + _drag_delta), y + ROW_H * 0.5), 9.0, Color(1, 0.85, 0.2, 0.9), 1.0)
	# coluna de nomes (sobre as células roladas)
	draw_rect(Rect2(0, RULER_H, NAME_W, size.y - RULER_H), Color(0.14, 0.14, 0.19))
	for i in project.piece_order.size():
		var y := RULER_H + i * ROW_H - scroll_y
		if y + ROW_H < RULER_H or y > size.y:
			continue
		var id: String = project.piece_order[i]
		var col := Color(1, 0.95, 0.6) if id == selected_piece else Color(0.85, 0.85, 0.95)
		draw_string(font, Vector2(8, y + 26), (project.pieces[id] as Piece).name, HORIZONTAL_ALIGNMENT_LEFT, NAME_W - 12, 15, col)


func _diamond(c: Vector2, r: float, col: Color, a := 1.0) -> void:
	col.a *= a
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), col)


func _curve_area() -> Rect2:
	return Rect2(NAME_W, RULER_H + 12, size.x - NAME_W - BAR_W, size.y - RULER_H - BAR_W - 24)


func _vy(v: float) -> float:
	var a := _curve_area()
	return a.position.y + (1.0 - (v - _range.x) / (_range.y - _range.x)) * a.size.y


func _value_at(y: float) -> float:
	var a := _curve_area()
	return _range.x + (1.0 - (y - a.position.y) / a.size.y) * (_range.y - _range.x)


func _fit_range(t: Track) -> void:
	var lo := INF
	var hi := -INF
	for v in t.values:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	if hi - lo < 0.001:
		lo -= 1.0
		hi += 1.0
	var pad := (hi - lo) * 0.15
	_range = Vector2(lo - pad, hi + pad)


## Altura das linhas de propriedade: cabem todas, mesmo na tela pequena.
func _prop_h() -> float:
	return minf(ROW_H, (size.y - RULER_H) / AnimClip.NUMERIC.size())


func _draw_curves(font: Font, f0: int, f1: int) -> void:
	draw_rect(Rect2(NAME_W, RULER_H, size.x - NAME_W, size.y - RULER_H), Color(0.13, 0.13, 0.17))
	var t: Track = clip.track(selected_piece, curve_prop) if selected_piece != "" else null
	if t != null and _drag != "point":
		_fit_range(t)
	if t == null:
		draw_string(font, Vector2(NAME_W + 20, RULER_H + 50), "Sem chaves de %s nesta peça" % PROP_NAMES[curve_prop], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.7, 0.7, 0.8))
	else:
		var pts := PackedVector2Array()
		for f in range(f0, f1 + 1):
			pts.append(Vector2(frame_x(f), _vy(t.sample(float(f), 0.0))))
		var col: Color = PROP_COLORS[curve_prop]
		if pts.size() >= 2:
			draw_polyline(pts, col, 2.0, true)
		for i in t.times.size():
			var f: int = t.times[i]
			var pos := Vector2(frame_x(f), _vy(t.values[i]))
			var sel := selection.has(KeyOps.cell_key(selected_piece, f))
			if _drag == "point" and _pt_cell[1] == f and _pt_prop == curve_prop:
				pos = _pt_pos
			draw_circle(pos, 9.0, Color(1, 0.85, 0.2) if sel else col)
			draw_circle(pos, 4.0, Color(0.1, 0.1, 0.12))
	draw_rect(Rect2(0, RULER_H, NAME_W, size.y - RULER_H), Color(0.14, 0.14, 0.19))
	for i in AnimClip.NUMERIC.size():
		var pr: String = AnimClip.NUMERIC[i]
		var y := RULER_H + i * _prop_h()
		if pr == curve_prop:
			draw_rect(Rect2(0, y, NAME_W, _prop_h()), Color(0.22, 0.24, 0.34))
		draw_string(font, Vector2(12, y + _prop_h() * 0.5 + 5), PROP_NAMES[pr], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, PROP_COLORS[pr])


# ---------- entrada ----------
func _gui_input(event: InputEvent) -> void:
	if project == null or clip == null:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var dir := -1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
			if mb.is_command_or_control_pressed():
				zoom(1.0 / 1.15 if dir > 0.0 else 1.15)
			elif mb.shift_pressed or view == View.CURVES:
				scroll_x = clampf(scroll_x + dir * cell_w * 3.0, 0.0, maxf(clip.length * cell_w - (size.x - NAME_W - BAR_W), 0.0))
			else:
				scroll_y = clampf(scroll_y + dir * ROW_H, 0.0, maxf(project.piece_order.size() * ROW_H - (size.y - RULER_H - BAR_W), 0.0))
			layout()
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				press(mb.position)
			else:
				release(mb.position)
			accept_event()
	elif event is InputEventMouseMotion and _drag != "":
		drag_to((event as InputEventMouseMotion).position)
		accept_event()


func _scrub(x: float) -> void:
	frame_requested.emit(clampi(frame_at(x), 0, clip.length - 1))


func _has_key(id: String, f: int) -> bool:
	var per: Variant = clip.tracks.get(id)
	if per == null:
		return false
	for pr in per:
		if (per[pr] as Track).has_key(f):
			return true
	return false


func press(pt: Vector2) -> void:
	_drag = ""
	if pt.y < RULER_H:
		if pt.x >= NAME_W:
			_drag = "scrub"
			_scrub(pt.x)
		return
	if view == View.DOPESHEET:
		var row := _row_at(pt.y)
		if row < 0:
			return
		var id: String = project.piece_order[row]
		if pt.x < NAME_W:
			piece_requested.emit(id)
			return
		var f := frame_at(pt.x)
		if f < 0 or f >= clip.length:
			return
		if _has_key(id, f):
			var k := KeyOps.cell_key(id, f)
			if multi and selection.has(k):
				selection.erase(k)
			else:
				if not multi and not selection.has(k):
					selection.clear()
				selection[k] = [id, f]
			if selection.has(k):
				_drag = "keys"
				_drag_from = f
				_drag_delta = 0
			piece_requested.emit(id)
		else:
			if not multi:
				selection.clear()
			piece_requested.emit(id)
			_drag = "scrub"
			_scrub(pt.x)
		queue_redraw()
	else:
		if pt.x < NAME_W:
			var i := floori((pt.y - RULER_H) / _prop_h())
			if i >= 0 and i < AnimClip.NUMERIC.size():
				curve_prop = AnimClip.NUMERIC[i]
				queue_redraw()
			return
		var t: Track = clip.track(selected_piece, curve_prop) if selected_piece != "" else null
		if t != null:
			_fit_range(t)
			for i in t.times.size():
				var pos := Vector2(frame_x(t.times[i]), _vy(t.values[i]))
				if pos.distance_to(pt) <= 22.0:
					_pt_cell = [selected_piece, t.times[i]]
					_pt_prop = curve_prop
					_pt_pos = pos
					selection = {KeyOps.cell_key(selected_piece, t.times[i]): _pt_cell.duplicate()}
					_drag = "point"
					queue_redraw()
					return
		_drag = "scrub"
		_scrub(pt.x)


func drag_to(pt: Vector2) -> void:
	match _drag:
		"scrub":
			_scrub(pt.x)
		"keys":
			var lo := clip.length
			var hi := 0
			for c in selection.values():
				lo = mini(lo, c[1])
				hi = maxi(hi, c[1])
			_drag_delta = clampi(frame_at(pt.x) - _drag_from, -lo, clip.length - 1 - hi)
			queue_redraw()
		"point":
			var a := _curve_area()
			_pt_pos = Vector2(clampf(pt.x, a.position.x, a.end.x), clampf(pt.y, a.position.y, a.end.y))
			queue_redraw()


func release(pt: Vector2) -> void:
	var was := _drag
	_drag = ""
	if was == "keys" and _drag_delta != 0:
		var delta := _drag_delta
		var cells := selection.values()
		_drag_delta = 0
		_apply("Mover chaves", func(): KeyOps.move_keys(clip, cells, delta))
		var moved := {}
		for c in KeyOps.shift_cells(cells, delta):
			moved[KeyOps.cell_key(c[0], c[1])] = c
		selection = moved
	elif was == "point":
		var pid: String = _pt_cell[0]
		var f: int = _pt_cell[1]
		var nf := clampi(frame_at(_pt_pos.x), 0, clip.length - 1)
		var nv := _value_at(_pt_pos.y)
		var prop := _pt_prop
		_apply("Editar curva", func(): KeyOps.move_key_value(clip, pid, prop, f, nf, nv))
		selection = {KeyOps.cell_key(pid, nf): [pid, nf]}
	_drag_delta = 0
	queue_redraw()


# ---------- comandos (botões) ----------
func _apply(label: String, fn: Callable) -> void:
	edit_begin.emit(label)
	fn.call()
	edit_end.emit()
	changed.emit()
	layout()


func add_key_pose() -> void:
	if selected_piece == "":
		return
	var pid := selected_piece
	var f := frame
	_apply("Adicionar chave", func(): KeyOps.key_pose(project, clip, pid, f))
	selection = {KeyOps.cell_key(pid, f): [pid, f]}


func _cells() -> Array:
	return selection.values()


func copy_keys() -> void:
	clipboard = KeyOps.copy_keys(clip, _cells(), curve_prop if view == View.CURVES else "")


func paste_keys() -> void:
	if clipboard.is_empty():
		return
	var f := frame
	_apply("Colar chaves", func(): KeyOps.paste_keys(project, clip, clipboard, f))


func delete_keys() -> void:
	if selection.is_empty():
		return
	var cells := _cells()
	var prop := curve_prop if view == View.CURVES else ""
	_apply("Apagar chaves", func(): KeyOps.delete_keys(clip, cells, prop))
	selection.clear()


## Alterna o tipo de curva das chaves selecionadas. Retorna o nome aplicado.
func cycle_mode() -> String:
	var m := next_mode
	var cells := _cells()
	var prop := curve_prop if view == View.CURVES else ""
	if not cells.is_empty():
		_apply("Tipo de curva", func(): KeyOps.set_mode(clip, cells, m, prop))
	next_mode = (m + 1) % MODE_NAMES.size()
	return MODE_NAMES[m]


func insert_frame() -> void:
	var f := frame
	_apply("Inserir frame", func(): KeyOps.insert_frames(clip, f, 1))


func remove_frame() -> void:
	var f := frame
	_apply("Remover frame", func(): KeyOps.remove_frames(clip, f, 1))


func toggle_view() -> void:
	view = View.CURVES if view == View.DOPESHEET else View.DOPESHEET
	layout()


func toggle_multi() -> bool:
	multi = not multi
	return multi
