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

signal link_requested(point: Vector2)                          # modos PARAFUSO e COLA
signal screw_selected(id: String)
signal screw_dragged(id: String, point: Vector2)
signal view_dragged(start: bool, at: Vector2)                  # arrastar a vista com o botão esquerdo ou o dedo

enum Mode { MOVE, ANCHOR, CUT, DEFORM, SOFTEN, HARDEN, BASE, SCREW, GLUE, PIN }
var mode := Mode.MOVE
var hand := false          # ferramenta Mão: arrastar sempre move a vista
var _viewing := false      # este arrasto está movendo a vista
var _view_from := Vector2.ZERO
var _view_moved := false
var _solid := {}           # rel -> BitMap das partes desenhadas (null = sem imagem)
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

var play: PlayWorld        # modo de jogo: quem dá a pose e a animação de cada peça
var distort: DistortMode   # modo Distorcer: recebe os toques e desenha os pinos
var live: PhysicsWorld     # gravação ao vivo: os toques puxam as peças
var focus_layer := ""      # trabalhar só nesta camada: as outras ficam apagadas
var show_links := true
var screw := ""            # parafuso selecionado
var _turn := []            # arrasto que gira peça parafusada: [ângulo do dedo, rotação, sentido]

var _export := false       # desenha só as peças (exportação)
var _scene_on := true      # na exportação o cenário é opcional
var _back := Backdrop.new()
var _pixels: PixelView     # só existe com a imagem pixelizada
var _background := Color(0.86, 0.87, 0.9)

var _xf := {}
var _order: Array[String] = []
var _tex := {}  # rel -> Texture2D
var _ver := {}  # rel -> ProjectIO.stamp de quando foi lida
var _tex_dir := ""
var _dragging := false
var _drag_offset := Vector2.ZERO
var _cut_a := Vector2.ZERO  # coordenadas da imagem da peça selecionada
var _cut_b := Vector2.ZERO
var _cutting := false
var brush := 0.25          # raio do pincel da malha, fração do lado maior da peça
var base_tool := "joint"   # joint, push, add ou erase
var base_radius := 60.0    # pincel da base, em unidades da folha
var _joint := ""
var sway := SwaySim.new()  # balanço das partes moles, só durante a reprodução
var _brush_at := Vector2.ZERO  # coordenadas da imagem
var _grab := PackedFloat32Array()
var _grab_shape := PackedVector2Array()
var _grab_from := Vector2.ZERO


func _init() -> void:
	_back.show_behind_parent = true
	add_child(_back)


func setup(p: AnimProject, c: AnimClip, dname: String) -> String:
	project = p
	clip = c
	dir_name = dname
	return refresh_structure()


## Palco de exportação: mesmas peças e texturas do editor, sem guias.
func setup_export(source: Stage, background: Color, scene := true) -> void:
	_export = true
	_scene_on = scene
	_background = background
	_tex = source._tex
	_ver = source._ver
	_tex_dir = source._tex_dir
	setup(source.project, source.clip, source.dir_name)


func refresh_structure() -> String:
	var err := rig.rebuild(project)
	_order = project.draw_order()
	refresh_look()
	for id in project.pieces:
		for rel in (project.pieces[id] as Piece).images():
			_load(rel)
	queue_redraw()
	return err


## Cenário, pixelização ou tamanho da folha mudou.
func refresh_look() -> void:
	if project.photo != "":
		_load(project.photo)
	if project.pixel > 1:
		if _pixels == null:
			_pixels = PixelView.new()
			_pixels.pen.draw.connect(func(): _paint(_pixels.pen))
			add_child(_pixels)
		_pixels.setup(project.canvas, project.pixel)
	elif _pixels != null:
		_pixels.queue_free()
		_pixels = null
	_back.size = project.canvas
	_back.visible = _pixels == null
	_dress(_back)
	if _pixels != null:
		_dress(_pixels.back)
	queue_redraw()


func _dress(b: Backdrop) -> void:
	b.paper = _background
	b.photo = photo()
	b.blocks = project.blocks if _scene_on else []
	b.scene = project.scene if _scene_on else ""


func forget(path: String) -> void:
	_tex.erase(path)
	_solid.erase(path)
	_ver.erase(path)


func photo() -> Texture2D:
	return _tex.get(project.photo)


func set_frame(f: float) -> void:
	frame = clip.wrap_frame(f)
	queue_redraw()


func _draw() -> void:
	if project == null:
		return
	if _pixels != null: # a folha é desenhada pequena, à parte; aqui ficam só as guias
		_pixels.refresh()
	else:
		_paint(self)
	if _export or not sim_pose.is_empty():
		_xf = sim_pose.duplicate()
		if live != null and not _export:
			for q in live.grab_lines():
				draw_line(q[0], q[1], Color(1, 0.85, 0.2), 3.0 / maxf(scale.x, 0.0001), true)
				draw_circle(q[1], 12.0 / maxf(scale.x, 0.0001), Color(1, 0.85, 0.2, 0.7))
		return
	rig.solve(project, clip, frame, _xf)
	_draw_base()
	if selected != "" and _xf.has(selected):
		var p: Piece = project.pieces[selected]
		draw_set_transform_matrix(_xf[selected])
		draw_rect(Rect2(-p.pivot, p.size), Color(1, 0.9, 0.2), false, 2.0)
		draw_circle(Vector2.ZERO, 6.0 if mode != Mode.ANCHOR else 10.0, Color(1, 0.2, 0.2))
		if mode == Mode.CUT and _cutting:
			var cr := Rect2(_cut_a - p.pivot, _cut_b - _cut_a).abs()
			draw_rect(cr, Color(0.2, 0.7, 1, 0.25), true)
			draw_rect(cr, Color(0.2, 0.7, 1), false, 2.0)
		if mode >= Mode.DEFORM and mode < Mode.BASE and p.mesh != null:
			_draw_mesh_overlay(p)
		draw_set_transform_matrix(Transform2D.IDENTITY)
	if show_links and mode != Mode.PIN or mode in [Mode.SCREW, Mode.GLUE]:
		_draw_links()
	if distort != null:
		distort.draw_guides()


## As peças, sem guias, em `ci` (o próprio palco ou a versão pixelizada).
func _paint(ci: CanvasItem) -> void:
	if _export or not sim_pose.is_empty():
		_xf = sim_pose.duplicate()
		_draw_all(ci, Color.WHITE)
		return
	if onion_on:
		for g in OnionSkin.ghosts(int(frame), onion_before, onion_after, clip.length, clip.loop):
			rig.solve(project, clip, g["frame"], _xf)
			_draw_all(ci, Color(g["tint"], g["alpha"]), g["frame"])
	rig.solve(project, clip, frame, _xf)
	_draw_all(ci, Color.WHITE)


## Parafusos (cinza = uma camada, dourado = atravessa) e cola (azul). Só no editor.
func _draw_links() -> void:
	var px := 1.0 / maxf(scale.x, 0.0001)
	for id in project.pieces:
		if (project.pieces[id] as Piece).glued and _xf.has(id):
			var c := (_xf[id] as Transform2D) * ((project.pieces[id] as Piece).size * 0.5 - (project.pieces[id] as Piece).pivot)
			draw_rect(Rect2(c - Vector2(6, 6) * px, Vector2(12, 12) * px), Color(0.1, 0.1, 0.15))
			draw_rect(Rect2(c - Vector2(4, 4) * px, Vector2(8, 8) * px), Color(0.3, 0.75, 1))
	for s in project.screws:
		if not _xf.has(s.hub):
			continue
		var c := ScrewOps.position(project, _xf, s)
		var through := s.reach != 1
		draw_circle(c, (14.0 if s.id == screw else 11.0) * px, Color(1, 0.3, 0.2) if s.id == screw else Color(0.05, 0.05, 0.1))
		draw_circle(c, 9.0 * px, Color(1, 0.8, 0.25) if through else Color(0.8, 0.82, 0.86))
		for d in [Vector2(5, 0), Vector2(0, 5)] if through else [Vector2(5, 0)]:
			draw_line(c - d * px, c + d * px, Color(0.15, 0.12, 0.1), 2.5 * px)


func _screw_at(pt: Vector2) -> String:
	var best := 26.0 / maxf(scale.x, 0.0001)
	var hit := ""
	for s in project.screws:
		var d := ScrewOps.position(project, _xf, s).distance_to(pt)
		if d < best:
			best = d
			hit = s.id
	return hit


## Toque num parafuso escolhe e arrasta; em outro lugar pede um novo.
func _input_link(kind: int, pt: Vector2) -> void:
	if kind == 1 and not _dragging:
		var hit := _screw_at(pt) if mode == Mode.SCREW else ""
		if hit == "":
			_dragging = true # o toque chega duas vezes (mouse e dedo simulado)
			_joint = ""
			link_requested.emit(pt)
			return
		screw = hit
		_joint = hit
		_brush_at = pt
		_dragging = true
		screw_selected.emit(hit)
		edit_begin.emit("Mover parafuso")
	elif kind == 3 and _dragging and _joint != "" and pt.distance_to(_brush_at) > 3.0 / maxf(scale.x, 0.0001):
		screw_dragged.emit(_joint, pt)
		_brush_at = pt
	elif kind == 2 and _dragging:
		_dragging = false
		if _joint != "":
			edit_end.emit()
		_joint = ""
	queue_redraw()


## Ao vivo cada dedo puxa uma peça.
func _input_live(kind: int, pt: Vector2, finger: int) -> void:
	if kind == 1:
		_xf = sim_pose
		var hit := pick(pt)
		if hit != "":
			live.grab(finger, hit, pt)
	elif kind == 2:
		live.drop(finger)
	else:
		live.drag(finger, pt)


## Silhueta guia: só o contorno, para não esconder as peças.
func _draw_base() -> void:
	var b := project.base
	if b == null or not b.visible:
		return
	var px := 1.0 / maxf(scale.x, 0.0001)
	var line := Color(0.55, 0.2, 0.95, 0.9)
	for p in b.polys:
		var closed := p.duplicate()
		closed.append(p[0])
		draw_polyline(closed, line, (3.0 if mode == Mode.BASE else 2.0) * px, true)
	if mode != Mode.BASE:
		return
	for k in BaseShape.SLOTS:
		var e := AutoRig.bone(b, k)
		draw_line(e[0], e[1], Color(0.1, 0.55, 1, 0.8), 3.0 * px, true)
	for n in BaseShape.JOINTS:
		var on: bool = n == _joint
		draw_circle(b.joints[n], (13.0 if on else 9.0) * px, Color(0.05, 0.05, 0.1))
		draw_circle(b.joints[n], (10.0 if on else 6.5) * px, Color(1, 0.85, 0.2))
	if _joint != "":
		draw_string_outline(ThemeDB.fallback_font, b.joints[_joint] + Vector2(16, -16) * px, BaseShape.JOINT_NAMES[_joint], HORIZONTAL_ALIGNMENT_LEFT, -1, int(20 * px), int(6 * px), Color.BLACK)
		draw_string(ThemeDB.fallback_font, b.joints[_joint] + Vector2(16, -16) * px, BaseShape.JOINT_NAMES[_joint], HORIZONTAL_ALIGNMENT_LEFT, -1, int(20 * px))
	if base_tool != "joint" and _dragging:
		draw_arc(_brush_at, base_radius, 0.0, TAU, 48, Color(1, 0.85, 0.2), 2.0 * px)


func _input_base(kind: int, pt: Vector2) -> void:
	var b := project.base
	if b == null:
		return
	if kind == 1 and not _dragging:
		if base_tool == "joint":
			_joint = ""
			var best := 34.0 / maxf(scale.x, 0.0001) # alvo do tamanho de um dedo
			for n in BaseShape.JOINTS:
				if pt.distance_to(b.joints[n]) < best:
					best = pt.distance_to(b.joints[n])
					_joint = n
			queue_redraw()
			if _joint == "":
				return
		b.visible = true
		edit_begin.emit("Editar base")
		_dragging = true
		_brush_at = pt
		if base_tool in ["add", "erase"]:
			BaseOps.dab(b, pt, base_radius, base_tool == "add")
	elif kind == 3 and _dragging:
		match base_tool:
			"joint": b.joints[_joint] = pt
			"push": BaseOps.push(b, _brush_at, pt - _brush_at, base_radius)
			_:
				if pt.distance_to(_brush_at) < base_radius * 0.2:
					return # menos cortes e contorno mais liso
				BaseOps.dab(b, pt, base_radius, base_tool == "add")
		_brush_at = pt
	elif kind == 2 and _dragging:
		_dragging = false
		if base_tool != "joint":
			BaseOps.simplify(b)
		edit_end.emit()
	queue_redraw()


## Grade e durezas: laranja = mole, cinza = normal, azul = duro.
func _draw_mesh_overlay(p: Piece) -> void:
	var pts := p.mesh.points(p.size, p.pivot, MeshOps.shape_at(clip, p.id, frame))
	var px := 1.0 / maxf(((_xf[p.id] as Transform2D).x * scale.x).length(), 0.0001) # 1 unidade de tela
	var lines := PackedVector2Array()
	var w := p.mesh.cols + 1
	for i in pts.size():
		if i % w < w - 1:
			lines.append_array([pts[i], pts[i + 1]])
		if i + w < pts.size():
			lines.append_array([pts[i], pts[i + w]])
	draw_multiline(lines, Color(1, 1, 1, 0.35), px)
	for i in pts.size():
		var h := p.mesh.hard[i] / 255.0
		var c := Color(1, 0.5, 0.1).lerp(Color(0.75, 0.75, 0.75), h * 2.0) if h < 0.5 else Color(0.75, 0.75, 0.75).lerp(Color(0.2, 0.5, 1), h * 2.0 - 1.0)
		draw_circle(pts[i], 4.0 * px, c)
	if _dragging:
		draw_arc(_brush_at - p.pivot, brush_radius(p), 0.0, TAU, 40, Color(1, 0.9, 0.2), 2.0 * px)


func brush_radius(p: Piece) -> float:
	return brush * maxf(p.size.x, p.size.y)


func _draw_all(ci: CanvasItem, base: Color, at := -1.0) -> void:
	var f := at if at >= 0.0 else frame
	var c := clip
	for id in _order:
		if not _xf.has(id):
			continue
		var p: Piece = project.pieces[id]
		if play != null:
			c = play.clip_of(id)
			f = play.frame_of(id)
		var alpha := PieceOps.opacity(c, p, f)
		if alpha <= 0.0:
			continue
		if focus_layer != "" and p.layer_id != focus_layer and not _export and sim_pose.is_empty():
			alpha *= 0.22
		var tint := Color(base, base.a * alpha)
		ci.draw_set_transform_matrix(_xf[id])
		var r := Rect2(-p.pivot, p.size)
		var tex: Texture2D = _tex.get(image_of(p, c, f))
		if p.mesh != null:
			var pts: PackedVector2Array
			if at < 0.0 and sway.points.has(id):
				pts = sway.points[id]
			else:
				pts = p.mesh.points(p.size, p.pivot, MeshOps.shape_at(c, id, f))
			var col := tint if tex != null else Color.from_hsv(_hue(id), 0.55, 0.9) * tint
			RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), p.mesh.indices, pts,
				PackedColorArray([col]), p.mesh.uvs, PackedInt32Array(), PackedFloat32Array(),
				tex.get_rid() if tex != null else RID())
		elif tex != null:
			ci.draw_texture_rect(tex, r, false, tint)
		else:
			ci.draw_rect(r, Color.from_hsv(_hue(id), 0.55, 0.9) * tint, true)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


## No jogo os movimentos prontos não trocam quadros: vale o GIF, em volta contínua.
func image_of(p: Piece, c: AnimClip, f: float) -> String:
	if play != null and not p.frames.is_empty() and c.track(p.id, "i") == null:
		c = clip
		f = fmod(Time.get_ticks_msec() * 0.001 * clip.fps, clip.length)
	return PieceOps.image_at(c, p, f)


func _hue(id: String) -> float:
	return fmod(float(id.hash() % 1000) * 0.618034, 1.0) # vizinhos com cores bem diferentes


## Peça sob o ponto: vale o que está desenhado, não o retângulo da imagem, para o
## vazio em volta não pegar a peça. Ao vivo e no jogo o retângulo também serve.
func pick(point: Vector2) -> String:
	var hit := _pick(point, true)
	return hit if hit != "" or (live == null and play == null) else _pick(point, false)


func _pick(point: Vector2, drawn: bool) -> String:
	for i in range(_order.size() - 1, -1, -1):
		var id := _order[i]
		var p: Piece = project.pieces[id]
		if project.is_piece_locked(id) or not _xf.has(id):
			continue
		if focus_layer != "" and p.layer_id != focus_layer and live == null and play == null:
			continue
		if PieceOps.opacity(clip if play == null else play.clip_of(id), p, frame if play == null else play.frame_of(id)) < 0.02:
			continue # invisível neste frame
		var local: Vector2 = (_xf[id] as Transform2D).affine_inverse() * point
		if Rect2(-p.pivot, p.size).has_point(local) and (not drawn or _is_drawn(id, local + p.pivot)):
			return id
	return ""


const TOUCH := 7.0 # folga em pixels da tela, para acertar peças finas

func _is_drawn(id: String, at: Vector2) -> bool:
	var p: Piece = project.pieces[id]
	if p.image == "" or (p.mesh != null and not MeshOps.shape_at(clip, id, int(frame)).is_empty()):
		return true # deformada: o desenho não está onde a imagem original diz
	var map := solid(image_of(p, clip, frame))
	if map == null:
		return true
	var reach := TOUCH / maxf(sqrt(absf((get_global_transform() * (_xf[id] as Transform2D)).determinant())), 0.0001)
	var box := Rect2i(Vector2i.ZERO, map.get_size())
	for ring in [0.0, 0.5, 1.0]:
		for i in (1 if ring == 0.0 else 8):
			var q := Vector2i(at + Vector2.from_angle(i * TAU / 8.0) * reach * ring)
			if box.has_point(q) and map.get_bitv(q):
				return true
	return false


## Pontos desenhados da imagem (null = sem imagem).
func solid(rel: String) -> BitMap:
	if not _solid.has(rel): # uma vez por imagem; ocupa um bit por pixel
		var img := ProjectIO.load_image(dir_name, rel)
		var made: BitMap = null
		if img != null:
			made = BitMap.new()
			made.create_from_image_alpha(img, 0.1)
		_solid[rel] = made
	return _solid[rel]


## Arrastar a vista: com a Mão, durante a simulação, no vazio ou fora da folha.
func _drags_view(pt: Vector2) -> bool:
	if hand or not sim_pose.is_empty():
		return true
	if mode == Mode.PIN:
		return distort.outside(pt)
	if mode == Mode.MOVE:
		return pick(pt) == ""
	return mode != Mode.BASE and not Rect2(Vector2.ZERO, project.canvas).has_point(pt) and _pick(pt, false) == ""


func _input_view(kind: int, at: Vector2) -> void:
	if kind == 1:
		_viewing = true
		_view_moved = false
		_view_from = at
		view_dragged.emit(true, at)
	elif kind == 3:
		_view_moved = _view_moved or at.distance_to(_view_from) > 6.0
		if _view_moved:
			view_dragged.emit(false, at)
	else:
		_viewing = false
		if not _view_moved and not hand and mode == Mode.MOVE and sim_pose.is_empty() and selected != "":
			selected = "" # clique no vazio, sem arrastar
			selection_changed.emit("")
			queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if project == null or play != null:
		return
	var pt := Vector2.ZERO
	var kind := 0 # 1 = pressionar, 2 = soltar, 3 = mover
	if (event is InputEventScreenTouch or event is InputEventScreenDrag) and event.index != 0 and live == null:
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
	if live != null:
		_input_live(kind, pt, event.index if event is InputEventScreenTouch or event is InputEventScreenDrag else 0)
		return
	if sim_pose.is_empty():
		rig.solve(project, clip, frame, _xf) # garante transformações atuais
	if _viewing or (kind == 1 and not _dragging and not _cutting and _drags_view(pt)):
		_input_view(kind, event.position)
		return
	if not sim_pose.is_empty():
		return
	match mode:
		Mode.MOVE: _input_move(kind, pt)
		Mode.ANCHOR: _input_anchor(kind, pt)
		Mode.CUT: _input_cut(kind, pt)
		Mode.BASE: _input_base(kind, pt)
		Mode.SCREW, Mode.GLUE: _input_link(kind, pt)
		Mode.PIN: distort.input(kind, pt)
		_: _input_mesh(kind, pt)


func _to_image(id: String, pt: Vector2) -> Vector2:
	return (_xf[id] as Transform2D).affine_inverse() * pt + (project.pieces[id] as Piece).pivot


func _input_move(kind: int, pt: Vector2) -> void:
	if kind == 1:
		var hit := pick(pt)
		if hit != selected:
			selected = hit
			selection_changed.emit(selected)
		if hit != "":
			var moves := ScrewOps.glue_root(project, hit)
			var o := (_xf[moves] as Transform2D).origin
			if not _dragging:
				edit_begin.emit("Mover peça")
				_turn = []
				if project.screw_of(moves) != null: # parafusada: arrastar gira
					var p: Piece = project.pieces[moves]
					var side := -1.0 if p.inherit_rotation and (_xf[p.parent_id] as Transform2D).determinant() < 0.0 else 1.0
					_turn = [(pt - o).angle(), PieceOps._sample(clip.tracks.get(moves, {}), "r", int(frame), p.rot), side]
			_dragging = true
			_drag_offset = o - pt
		queue_redraw()
	elif kind == 2:
		if _dragging:
			_dragging = false
			edit_end.emit()
	elif kind == 3 and _dragging and selected != "":
		var moves := ScrewOps.glue_root(project, selected)
		if _turn.is_empty():
			move_to(moves, pt + _drag_offset)
			return
		var v := pt - (_xf[moves] as Transform2D).origin
		if v.length() > 4.0:
			_turn[1] += angle_difference(_turn[0], v.angle()) * _turn[2]
			_turn[0] = v.angle()
			set_pose_key(moves, "r", _turn[1])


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


func _input_mesh(kind: int, pt: Vector2) -> void:
	if kind == 1 and (selected == "" or project.pieces[selected].mesh == null):
		var hit := pick(pt) # ainda sem malha: o toque escolhe a peça
		if hit != "" and hit != selected:
			selected = hit
			selection_changed.emit(hit)
		return
	if selected == "" or not _xf.has(selected) or project.is_piece_locked(selected):
		return
	var p: Piece = project.pieces[selected]
	if p.mesh == null or absf((_xf[selected] as Transform2D).determinant()) < 0.000001:
		return
	var ip := _to_image(selected, pt)
	if kind == 1 and not _dragging:
		edit_begin.emit(["Deformar", "Amolecer", "Endurecer"][mode - Mode.DEFORM])
		_dragging = true
		_grab_from = ip
		_grab_shape = MeshOps.shape_at(clip, selected, int(frame)).duplicate()
		_grab = MeshOps.grab(p, _grab_shape, ip, brush_radius(p))
	elif kind == 2 and _dragging:
		_dragging = false
		edit_end.emit()
		queue_redraw()
		return
	if not _dragging:
		return
	if mode == Mode.DEFORM:
		_brush_at = ip
		if ip != _grab_from:
			clip.set_key(selected, "m", int(frame), MeshOps.dragged(_grab_shape, _grab, ip - _grab_from))
			edited.emit()
	elif kind == 1 or ip.distance_to(_brush_at) > brush_radius(p) * 0.08: # por distância, não por evento
		_brush_at = ip
		MeshOps.paint(p, _grab_shape, ip, brush_radius(p), -36.0 if mode == Mode.SOFTEN else 36.0)
	queue_redraw()


## Solta as imagens que mudaram no disco e as que ninguém usa mais.
func invalidate_textures() -> void:
	var used := {project.photo: true}
	for id in project.pieces:
		for rel in (project.pieces[id] as Piece).images():
			used[rel] = true
	for rel in _tex.keys():
		if _tex_dir != dir_name or not used.has(rel) or _ver.get(rel, -1) != ProjectIO.stamp(dir_name, rel):
			forget(rel)
	_tex_dir = dir_name


func _load(rel: String) -> void:
	if _tex_dir != dir_name: # outro projeto: os mesmos nomes são outras imagens
		_tex.clear()
		_ver.clear()
		_solid.clear()
		_tex_dir = dir_name
	var v := ProjectIO.stamp(dir_name, rel)
	if not _tex.has(rel) or _ver.get(rel, -1) != v:
		_tex[rel] = ProjectIO.load_texture(dir_name, rel)
		_ver[rel] = v
		_solid.erase(rel)


func move_selected_to(global_pos: Vector2) -> void:
	move_to(selected, global_pos)


## Move a peça para a posição global e grava keyframe.
func move_to(id: String, global_pos: Vector2) -> void:
	var p: Piece = project.pieces[id]
	var local := global_pos
	if p.parent_id != "" and _xf.has(p.parent_id):
		local = (_xf[p.parent_id] as Transform2D).affine_inverse() * global_pos
	set_pose_key(id, "x", local.x)
	set_pose_key(id, "y", local.y)


func set_pose_key(id: String, prop: String, value: float) -> void:
	clip.set_key(id, prop, int(frame), value)
	edited.emit()
	queue_redraw()
