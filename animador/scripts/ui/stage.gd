class_name Stage
extends Node2D
## Palco: desenha as peças e trata toque/arrasto. Só redesenha quando algo muda
## (queue_redraw), poupando bateria. Edição por arrasto grava keyframe (auto-key).

signal selection_changed(piece_id: String)
signal edited

var project: AnimProject
var clip: AnimClip
var rig := Rig.new()
var frame := 0.0
var selected := ""
var dir_name := "projeto"
var onion_before := 2
var onion_after := 1
var onion_on := true

var _xf := {}
var _order: Array[String] = []
var _tex := {}  # rel -> Texture2D
var _dragging := false
var _drag_offset := Vector2.ZERO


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
		draw_circle(Vector2.ZERO, 6.0, Color(1, 0.2, 0.2))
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
			draw_rect(r, Color(_hue(id), 0.55, 0.9).lerp(Color.WHITE, 0.0) * Color(1, 1, 1, tint.a) if tint != Color.WHITE else Color.from_hsv(_hue(id), 0.55, 0.9), true)
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _hue(id: String) -> float:
	return float(id.hash() % 360) / 360.0


func pick(point: Vector2) -> String:
	for i in range(_order.size() - 1, -1, -1):
		var id := _order[i]
		var layer_locked := false
		var p: Piece = project.pieces[id]
		for l in project.layers:
			if l.id == p.layer_id:
				layer_locked = l.locked
		if layer_locked or not _xf.has(id):
			continue
		var local: Vector2 = (_xf[id] as Transform2D).affine_inverse() * point
		if Rect2(-p.pivot, p.size).has_point(local):
			return id
	return ""


func _unhandled_input(event: InputEvent) -> void:
	if project == null:
		return
	var pt := Vector2.ZERO
	var is_down := false
	var is_up := false
	var is_move := false
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		pt = to_local(event.position) if event is InputEventScreenTouch else get_local_mouse_position()
		is_down = event.pressed
		is_up = not event.pressed
	elif event is InputEventScreenDrag or event is InputEventMouseMotion:
		pt = to_local(event.position) if event is InputEventScreenDrag else get_local_mouse_position()
		is_move = true
	else:
		return
	if is_down:
		var hit := pick(pt)
		if hit != selected:
			selected = hit
			selection_changed.emit(selected)
		if hit != "":
			_dragging = true
			_drag_offset = (_xf[hit] as Transform2D).origin - pt
		queue_redraw()
	elif is_up:
		_dragging = false
	elif is_move and _dragging and selected != "":
		move_selected_to(pt + _drag_offset)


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
