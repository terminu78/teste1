class_name Stage
extends Node2D
## Palco: desenha as peças e trata toque/arrasto. Só redesenha quando algo muda
## (queue_redraw), poupando bateria. Edição por arrasto grava keyframe (auto-key).

signal selection_changed(piece_id: String)
signal edited
signal edit_begin(label: String)  # início de um gesto de edição (para o desfazer)
signal edit_end
signal anchor_dragged(piece_id: String, new_pivot: Vector2)  # modo ÂNCORA
signal cut_requested(piece_id: String, rect: Rect2i)          # modo CORTAR

enum Mode { MOVE, ANCHOR, CUT }
var mode := Mode.MOVE
var input_rect := Rect2()  # área (coords. da tela) que aceita toques novos; vazio = tudo

var project: AnimProject
var clip: AnimClip
var rig := Rig.new()
var frame := 0.0
var selected := ""
var dir_name := "projeto"
var onion_before := 2
var onion_after := 1
var onion_on := true

## Pose vinda da física (id -> Transform2D). Não vazia = simulando: o palco
## mostra esta pose e não aceita edição.
var sim_pose := {}

var _xf := {}
var _order: Array[String] = []
var _tex := {}  # rel -> Texture2D
var _dragging := false
var _drag_offset := Vector2.ZERO
var _cut_a := Vector2.ZERO  # coordenadas da imagem da peça selecionada
var _cut_b := Vector2.ZERO
var _cutting := false


func setup(p: AnimProject, c: AnimClip, dname: String) -> String:
	project = p
	clip = c
	dir_name = dname
	return refresh_structure()


func refresh_structure() -> String:
	var err := rig.rebuild(project)
	_order = project.draw_order()
	for id in project.pieces:
		var rel: String = (project.pieces[id] as Piece).image
		if rel != "" and not _tex.has(rel):
			_tex[rel] = ProjectIO.load_texture(dir_name, rel)
	queue_redraw()
	return err


func set_frame(f: float) -> void:
	frame = clip.wrap_frame(f)
	queue_redraw()


func _draw() -> void:
	if project == null:
		return
	draw_rect(Rect2(Vector2.ZERO, Vector2(project.canvas)), Color(0.16, 0.16, 0.2), true)
	if not sim_pose.is_empty():
		_xf = sim_pose.duplicate()
		_draw_all(Color.WHITE)
		return
	if onion_on:
		for g in OnionSkin.ghosts(int(frame), onion_before, onion_after, clip.length, clip.loop):
			rig.solve(project, clip, g["frame"], _xf)
			_draw_all(Color(g["tint"], g["alpha"]))
	rig.solve(project, clip, frame, _xf)
	_draw_all(Color.WHITE)
	if selected != "" and _xf.has(selected):
		var p: Piece = project.pieces[selected]
		draw_set_transform_matrix(_xf[selected])
		draw_rect(Rect2(-p.pivot, p.size), Color(1, 0.9, 0.2), false, 2.0)
		draw_circle(Vector2.ZERO, 6.0 if mode != Mode.ANCHOR else 10.0, Color(1, 0.2, 0.2))
		if mode == Mode.CUT and _cutting:
			var cr := Rect2(_cut_a - p.pivot, _cut_b - _cut_a).abs()
			draw_rect(cr, Color(0.2, 0.7, 1, 0.25), true)
			draw_rect(cr, Color(0.2, 0.7, 1), false, 2.0)
		draw_set_transform_matrix(Transform2D.IDENTITY)


func _draw_all(tint: Color) -> void:
	for id in _order:
		if not _xf.has(id):
			continue
		var p: Piece = project.pieces[id]
		draw_set_transform_matrix(_xf[id])
		var r := Rect2(-p.pivot, p.size)
		var tex: Texture2D = _tex.get(p.image)
		if tex != null:
			draw_texture_rect(tex, r, false, tint)
		else:
			draw_rect(r, Color.from_hsv(_hue(id), 0.55, 0.9) * tint, true)
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _hue(id: String) -> float:
	return fmod(float(id.hash() % 1000) * 0.618034, 1.0) # vizinhos com cores bem diferentes


func pick(point: Vector2) -> String:
	for i in range(_order.size() - 1, -1, -1):
		var id := _order[i]
		var p: Piece = project.pieces[id]
		if project.is_piece_locked(id) or not _xf.has(id):
			continue
		var local: Vector2 = (_xf[id] as Transform2D).affine_inverse() * point
		if Rect2(-p.pivot, p.size).has_point(local):
			return id
	return ""


func _unhandled_input(event: InputEvent) -> void:
	if project == null or not sim_pose.is_empty():
		return
	var pt := Vector2.ZERO
	var kind := 0 # 1 = pressionar, 2 = soltar, 3 = mover
	if (event is InputEventScreenTouch or event is InputEventScreenDrag) and event.index != 0:
		return # só o primeiro dedo edita
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		kind = 1 if event.pressed else 2
	elif event is InputEventScreenDrag or event is InputEventMouseMotion:
		kind = 3
	else:
		return
	pt = make_input_local(event).position # posição do evento, não do cursor do sistema
	if kind == 1 and input_rect.size != Vector2.ZERO and not input_rect.has_point(event.position):
		return # toque começou fora do palco (ex.: na linha do tempo)
	rig.solve(project, clip, frame, _xf) # garante transformações atuais
	match mode:
		Mode.MOVE: _input_move(kind, pt)
		Mode.ANCHOR: _input_anchor(kind, pt)
		Mode.CUT: _input_cut(kind, pt)


func _to_image(id: String, pt: Vector2) -> Vector2:
	return (_xf[id] as Transform2D).affine_inverse() * pt + (project.pieces[id] as Piece).pivot


func _input_move(kind: int, pt: Vector2) -> void:
	if kind == 1:
		var hit := pick(pt)
		if hit != selected:
			selected = hit
			selection_changed.emit(selected)
		if hit != "":
			if not _dragging:
				edit_begin.emit("Mover peça")
			_dragging = true
			_drag_offset = (_xf[hit] as Transform2D).origin - pt
		queue_redraw()
	elif kind == 2:
		if _dragging:
			_dragging = false
			edit_end.emit()
	elif kind == 3 and _dragging and selected != "":
		move_selected_to(pt + _drag_offset)


func _input_anchor(kind: int, pt: Vector2) -> void:
	if selected == "" or not _xf.has(selected) or project.is_piece_locked(selected):
		return
	if kind == 1:
		if not _dragging:
			edit_begin.emit("Mover âncora")
		_dragging = true
	elif kind == 2:
		if _dragging:
			_dragging = false
			edit_end.emit()
	if _dragging and kind != 2:
		anchor_dragged.emit(selected, _to_image(selected, pt))
		queue_redraw()


func _input_cut(kind: int, pt: Vector2) -> void:
	if selected == "" or not _xf.has(selected) or project.is_piece_locked(selected):
		return
	var size := (project.pieces[selected] as Piece).size
	var ip := _to_image(selected, pt).clamp(Vector2.ZERO, size)
	if kind == 1:
		_cutting = true
		_cut_a = ip
		_cut_b = ip
	elif kind == 3 and _cutting:
		_cut_b = ip
	elif kind == 2 and _cutting:
		_cutting = false
		var r := Rect2(_cut_a, _cut_b - _cut_a).abs()
		cut_requested.emit(selected, Rect2i(Vector2i(r.position.round()), Vector2i(r.size.round())))
	queue_redraw()


func invalidate_textures() -> void:
	_tex.clear()


## Move a peça selecionada para a posição global e grava keyframe.
func move_selected_to(global_pos: Vector2) -> void:
	var p: Piece = project.pieces[selected]
	var local := global_pos
	if p.parent_id != "" and _xf.has(p.parent_id):
		local = (_xf[p.parent_id] as Transform2D).affine_inverse() * global_pos
	set_pose_key(selected, "x", local.x)
	set_pose_key(selected, "y", local.y)


func set_pose_key(id: String, prop: String, value: float) -> void:
	clip.set_key(id, prop, int(frame), value)
	edited.emit()
	queue_redraw()
