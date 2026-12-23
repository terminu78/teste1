extends SceneTree
## godot --headless --path . --script res://tests/ui_smoke.gd
## Simula toques na linha do tempo e no palco e confere o desfazer.

var fails := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("FALHOU: ", msg)


## Evento de verdade, passando por toda a interface (não chama o palco direto).
func _mouse(p: Vector2, type: int) -> void:
	var e: InputEventMouse
	if type == 3:
		e = InputEventMouseMotion.new()
	else:
		e = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = type == 1
	e.button_mask = 0 if type == 2 else MOUSE_BUTTON_MASK_LEFT
	e.position = root.get_final_transform() * p
	e.global_position = e.position
	Input.parse_input_event(e)
	await process_frame
	await process_frame


func _real_input(ed: Control) -> void:
	var st: Stage = ed.stage
	var proj: AnimProject = ed.project
	ed._fit_stage()
	ed._set_frame(12)
	ed._select_piece("")
	await process_frame
	var id: String = st._order[-1]
	var at: Vector2 = st.get_global_transform() * (st._xf[id] as Transform2D).origin
	await _mouse(at, 1)
	check(st.selected == id, "clique real seleciona a peça no palco")
	await _mouse(at + Vector2(30, 20), 3)
	await _mouse(at + Vector2(30, 20), 2)
	check(proj.clips[0].tracks.has(id) and proj.clips[0].track(id, "x").has_key(12), "arrasto real grava chave")
	ed._undo()
	var layer := proj.layer_by_id(proj.pieces[id].layer_id)
	layer.locked = true
	ed._select_piece("")
	await _mouse(at, 1)
	await _mouse(at, 2)
	check(st.selected != id, "camada travada não é selecionável no palco")
	layer.locked = false


func _panels_and_physics(ed: Control) -> void:
	var proj: AnimProject = ed.project
	var pn: SidePanel = ed.panel
	var st: Stage = ed.stage
	var h: History = ed.history
	var n := proj.layers.size()
	pn.add_layer()
	check(proj.layers.size() == n + 1 and pn.active_layer == proj.layers[-1].id, "nova camada fica ativa")
	pn._name.text = "Braços"
	pn._rename()
	check(proj.layers[-1].name == "Braços", "renomear")
	var id: String = proj.piece_order[0]
	ed._select_piece(id)
	pn.assign_piece()
	check(proj.pieces[id].layer_id == pn.active_layer, "peça muda de camada")
	ed._undo()
	ed._undo()
	ed._undo()
	check(proj.layers.size() == n and proj.pieces[id].layer_id == proj.layers[0].id, "3 desfazer voltam tudo")
	ed._select_piece(id)
	pn.cycle_piece_physics()
	check(proj.pieces[id].physics and not proj.pieces[id].loose, "física: presa")
	pn.cycle_piece_physics()
	check(proj.pieces[id].loose, "física: solta")
	var g := proj.physics.gravity
	pn._sliders["gravity"][0].value = 800
	check(proj.physics.gravity == 800.0 and h.undo(proj) != "" and proj.physics.gravity == g, "gravidade com desfazer")
	ed._after_restore()
	pn._enabled.pressed.emit()
	check(proj.physics.enabled, "liga física")
	ed._set_frame(0)
	var before := JSON.stringify(proj.to_dict())
	ed._toggle_play()
	for i in 200:
		await process_frame
		if ed.world != null and ed.world.frame > 1.0:
			break
	check(not st.sim_pose.is_empty() and ed.world != null, "prévia simula")
	ed._toggle_play()
	check(st.sim_pose.is_empty() and JSON.stringify(proj.to_dict()) == before, "parar não altera o projeto")
	ed._set_frame(0)
	ed.bake_physics()
	check(ed.baker != null, "gravação começou")
	while ed.baker != null:
		await process_frame
	check(proj.clips[0].track(id, "y").times.size() > 2 and not proj.physics.enabled, "física virou chaves")
	ed._undo()
	check(JSON.stringify(proj.to_dict()) == before, "um desfazer remove a gravação")
	ed.bake_physics()
	ed._end_bake("x")
	check(JSON.stringify(proj.to_dict()) == before and not ed.is_processing(), "cancelar não altera nada")


## Projeto sem o contador de ids, que nunca diminui (nem ao desfazer).
func _content(proj: AnimProject) -> String:
	var d := proj.to_dict()
	d.erase("counter")
	return JSON.stringify(d)


## Biblioteca de modelos e malha, com toques reais.
func _models_and_mesh(ed: Control) -> void:
	var proj: AnimProject = ed.project
	var st: Stage = ed.stage
	var n := proj.pieces.size()
	var before := _content(proj)
	ed.open_models()
	await process_frame
	check(ed._models_box != null, "tela de modelos abre")
	ed.add_model("azul_d")
	check(ed._models_box == null and proj.pieces.size() == n + 11, "modelo entra com 11 peças")
	ed._undo()
	check(_content(proj) == before, "um desfazer tira o modelo inteiro")
	ed._redo()
	check(proj.pieces.size() == n + 11, "refazer devolve o modelo")
	ed.add_model("azul_lado")
	var id: String = st.selected
	ed._fit_stage()
	ed._set_frame(5)
	ed.panel.pick_tool(Stage.Mode.DEFORM)
	check(st.mode == Stage.Mode.DEFORM and proj.pieces[id].mesh != null, "ferramenta liga a malha")
	await process_frame
	var at: Vector2 = st.get_global_transform() * (st._xf[id] as Transform2D).origin
	var undo_n: int = ed.history._undo.size()
	await _mouse(at, 1)
	await _mouse(at + Vector2(15, 5), 3)
	await _mouse(at + Vector2(30, 10), 3)
	await _mouse(at + Vector2(30, 10), 2)
	var t := proj.clips[0].track(id, "m") as DeformTrack
	check(t != null and t.has_key(5) and ed.history._undo.size() == undo_n + 1, "arrasto real deforma e vira uma entrada")
	check(not proj.clips[0].tracks[id].has("x"), "deformar não move a peça")
	ed.panel.pick_tool(Stage.Mode.SOFTEN)
	for k in 3:
		await _mouse(at, 1)
		await _mouse(at, 2)
	check(proj.pieces[id].mesh.has_soft(), "amolecer pinta a malha")
	ed._toggle_play()
	for k in 20:
		await process_frame
	check(st.sway.points.has(id), "partes moles simuladas no play")
	ed._toggle_play()
	check(st.sway.points.is_empty(), "parar limpa o balanço")
	ed._set_frame(5)
	ed._reset_shape()
	t = proj.clips[0].track(id, "m")
	check(t.shapes[0][0] == Vector2.ZERO and t.shapes[0].count(Vector2.ZERO) == t.shapes[0].size(), "zerar forma")
	ed.panel.pick_tool(Stage.Mode.MOVE)
	while ed.history.can_undo() and _content(proj) != before:
		ed._undo()
	check(_content(proj) == before, "desfaz tudo da malha")


func _init() -> void:
	var ed: Control = load("res://scripts/ui/editor.gd").new()
	ed.size = Vector2(1000, 700)
	root.add_child(ed)
	await process_frame
	await process_frame
	var tl: Timeline = ed.timeline
	var st: Stage = ed.stage
	var proj: AnimProject = ed.project
	var h: History = ed.history
	tl.size = Vector2(1000, 260)
	tl.layout()

	ed._add_piece()
	ed._add_piece()
	check(proj.pieces.size() >= 2 and h.can_undo(), "peças adicionadas com histórico")
	var ids: Array = proj.piece_order
	var a: String = ids[ids.size() - 2]

	# seleciona a peça pela coluna de nomes e cria chaves
	var row := ids.find(a)
	tl.press(Vector2(20, Timeline.RULER_H + row * Timeline.ROW_H + 10))
	tl.release(Vector2(20, 100))
	check(st.selected == a, "seleciona peça pelo nome")
	ed._set_frame(2)
	tl.add_key_pose()
	ed._set_frame(6)
	tl.add_key_pose()
	check(proj.clips[0].track(a, "x").has_key(2) and proj.clips[0].track(a, "x").has_key(6), "chaves criadas")

	# arrasta a chave do frame 2 para o frame 4
	var y := Timeline.RULER_H + row * Timeline.ROW_H + 20
	tl.press(Vector2(tl.frame_x(2), y))
	check(tl.selection.has(KeyOps.cell_key(a, 2)), "chave selecionada ao tocar")
	tl.drag_to(Vector2(tl.frame_x(4), y))
	tl.release(Vector2(tl.frame_x(4), y))
	var tr := proj.clips[0].track(a, "x")
	check(tr.has_key(4) and not tr.has_key(2), "arrastar move a chave")
	ed._undo()
	check(proj.clips[0].track(a, "x").has_key(2) and not proj.clips[0].track(a, "x").has_key(4), "desfazer devolve a chave")
	ed._redo()
	check(proj.clips[0].track(a, "x").has_key(4), "refazer move de novo")

	# copiar / colar / apagar
	tl.selection = {KeyOps.cell_key(a, 4): [a, 4]}
	tl.copy_keys()
	ed._set_frame(10)
	tl.paste_keys()
	check(proj.clips[0].track(a, "x").has_key(10), "colar no playhead")
	tl.selection = {KeyOps.cell_key(a, 10): [a, 10]}
	tl.delete_keys()
	check(not proj.clips[0].track(a, "x").has_key(10), "apagar chaves")
	ed._undo()
	check(proj.clips[0].track(a, "x").has_key(10), "desfazer apagar")

	# vista de curvas: arrasta ponto
	tl.toggle_view()
	tl.curve_prop = "x"
	var t := proj.clips[0].track(a, "x")
	tl.queue_redraw()
	await process_frame
	tl.press(Vector2(tl.frame_x(6), 10)) # fora de qualquer ponto => scrub
	tl.release(Vector2(tl.frame_x(6), 10))
	var vbefore := t.sample(6.0, 0)
	var pt_y := tl._vy(vbefore)
	tl.press(Vector2(tl.frame_x(6), pt_y))
	tl.drag_to(Vector2(tl.frame_x(8), pt_y - 40))
	tl.release(Vector2(tl.frame_x(8), pt_y - 40))
	var t2 := proj.clips[0].track(a, "x")
	check(t2.has_key(8) and not t2.has_key(6) and t2.sample(8.0, 0) != vbefore, "arrastar ponto da curva")
	ed._undo()
	check(proj.clips[0].track(a, "x").has_key(6), "desfazer edição de curva")
	tl.toggle_view()

	# frames
	var len0: int = proj.clips[0].length
	tl.frame = 1
	tl.insert_frame()
	check(proj.clips[0].length == len0 + 1, "inserir frame")
	ed._undo()
	check(proj.clips[0].length == len0, "desfazer inserir frame")

	# palco: arrasto de peça = UMA entrada de histórico
	ed._select_piece(a)
	ed._set_frame(0)
	st.rig.solve(proj, st.clip, 0, st._xf)
	var o: Vector2 = (st._xf[a] as Transform2D).origin
	st.input_rect = Rect2()
	st._input_move(1, o + Vector2(5, 5))
	for i in 5:
		st._input_move(3, o + Vector2(5 + i * 10, 5))
	st._input_move(2, o + Vector2(50, 5))
	check(proj.clips[0].track(a, "x").has_key(0), "arrasto no palco grava chave no frame 0")
	check(h.undo(proj) == "Mover peça", "um único desfazer para o arrasto")
	ed._after_restore()
	check(proj.clips[0].track(a, "x") == null or not proj.clips[0].track(a, "x").has_key(0), "chave do arrasto sumiu com 1 desfazer")

	# gate de entrada: toque fora do palco é ignorado
	st.input_rect = Rect2(0, 0, 100, 100)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = Vector2(500, 500)
	st._unhandled_input(ev)
	check(not st._dragging, "toque fora do palco ignorado")

	await _real_input(ed)
	await _panels_and_physics(ed)
	await _models_and_mesh(ed)
	print("UI RESULTADO: ", "OK" if fails == 0 else "%d falhas" % fails)
	quit(1 if fails else 0)
