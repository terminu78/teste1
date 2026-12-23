extends SceneTree
## godot --headless --path . --script res://tests/ui_smoke.gd
## Simula toques na linha do tempo e no palco e confere o desfazer.

var fails := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("FALHOU: ", msg)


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

	DirAccess.remove_absolute(ProjectIO.project_dir("demo") + "/project.json")
	print("UI RESULTADO: ", "OK" if fails == 0 else "%d falhas" % fails)
	quit(1 if fails else 0)
