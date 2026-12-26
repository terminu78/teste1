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


func _key(code: Key, ctrl := false) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.pressed = down
		e.ctrl_pressed = ctrl
		Input.parse_input_event(e)
		await process_frame
		await process_frame


## Arrastar a vista com o botão esquerdo; copiar, recortar, colar e inverter.
func _view_and_clipboard(ed: Control) -> void:
	var st: Stage = ed.stage
	var proj: AnimProject = ed.project
	var before := _content(proj)
	ed.reset_zoom()
	ed.zoom_stage(1.5, ed.view.get_global_rect().get_center())
	var id: String = st._order[-1]
	ed._select_piece(id)
	var rect: Rect2 = ed.view.get_global_rect()
	var empty := Vector2.INF
	for i in 400: # um ponto sem nada desenhado
		var q := rect.position + rect.size * Vector2(0.05 + 0.9 * (i % 20) / 20.0, 0.1 + 0.8 * (i / 20) / 20.0)
		if empty == Vector2.INF and st.pick(st.get_global_transform().affine_inverse() * q) == "":
			empty = q
	check(empty != Vector2.INF, "há vazio no palco")
	var p0 := st.position
	await _mouse(empty, 1)
	await _mouse(empty + Vector2(20, 10), 3)
	await _mouse(empty + Vector2(50, 30), 3)
	await _mouse(empty + Vector2(50, 30), 2)
	check((st.position - p0).distance_to(Vector2(50, 30)) < 1.0, "botão esquerdo no vazio arrasta a vista (%s)" % (st.position - p0))
	check(st.selected == id and _content(proj) == before, "arrastar a vista não solta nem mexe na peça")
	await _mouse(empty, 1)
	await _mouse(empty, 2)
	check(st.selected == "", "clique simples no vazio solta a peça")
	# Mão: arrasta mesmo em cima da peça
	var at: Vector2 = rect.get_center()
	await _key(KEY_H)
	p0 = st.position
	await _mouse(at, 1)
	await _mouse(at + Vector2(-30, 12), 3)
	await _mouse(at + Vector2(-30, 12), 2)
	check((st.position - p0).distance_to(Vector2(-30, 12)) < 1.0 and _content(proj) == before, "a Mão arrasta em qualquer lugar")
	await _key(KEY_H)
	ed.reset_zoom()
	# peça
	var n := proj.pieces.size()
	ed._select_piece(id)
	ed.timeline.selection.clear()
	var t := LayerOps.tree(proj, id).size()
	await _key(KEY_C, true)
	await _key(KEY_V, true)
	check(proj.pieces.size() == n + t and st.selected != id, "Ctrl+C e Ctrl+V copiam a peça")
	await _key(KEY_X, true)
	check(proj.pieces.size() == n and st.selected == "", "Ctrl+X recorta")
	await _key(KEY_V, true)
	check(proj.pieces.size() == n + t, "Ctrl+V cola a recortada")
	for i in 3:
		await _key(KEY_Z, true)
	check(_content(proj) == before, "Ctrl+Z desfaz os três")
	ed._select_piece(id)
	var turned: Piece = proj.pieces[id]
	var from := turned.pivot
	turned.pivot.x += 3.0 # um bloco com a âncora no meio fica igual invertido
	before = _content(proj)
	await _key(KEY_I)
	check(is_equal_approx(turned.pivot.x, turned.size.x - from.x - 3.0), "I inverte")
	await _key(KEY_Z, true)
	check(_content(proj) == before, "desfaz a inversão")
	(proj.pieces[id] as Piece).pivot = from
	before = _content(proj)
	# digitando um nome, clicar fora devolve os atalhos
	ed.panel.current_tab = 0
	ed.panel._piece_name.grab_focus()
	await _mouse(empty, 1)
	await _mouse(empty, 2)
	check(not ed.panel._piece_name.has_focus(), "clicar fora termina a digitação")
	# chaves escolhidas têm preferência
	ed._select_piece(id)
	ed._set_frame(0)
	ed.timeline.add_key_pose()
	await _key(KEY_C, true)
	ed._set_frame(5)
	await _key(KEY_V, true)
	check(proj.pieces.size() == n and ed.stage.clip.key_frames(id).has(5), "Ctrl+C e Ctrl+V copiam as chaves escolhidas")
	ed._undo()
	ed._undo()
	check(_content(proj) == before, "desfaz as chaves")


## Atalhos e mouse de PC, com eventos reais, e abrir/baixar projeto.
func _desktop(ed: Control) -> void:
	var st: Stage = ed.stage
	ed._set_frame(3)
	await _key(KEY_RIGHT)
	check(int(st.frame) == 4 and ed.timeline.frame == 4, "seta avança um frame")
	await _key(KEY_LEFT)
	await _key(KEY_LEFT)
	check(int(st.frame) == 2, "seta volta")
	await _key(KEY_END)
	check(int(st.frame) == st.clip.length - 1, "End vai ao fim")
	await _key(KEY_RIGHT)
	check(int(st.frame) == st.clip.length - 1, "não passa do fim")
	await _key(KEY_HOME)
	check(int(st.frame) == 0, "Home volta ao início")
	await _key(KEY_SPACE)
	check(ed.playing, "espaço toca")
	await _key(KEY_SPACE)
	check(not ed.playing, "espaço para")
	await _key(KEY_2)
	check(st.mode == Stage.Mode.ANCHOR, "tecla 2 = âncora")
	await _key(KEY_1)
	ed.panel.visible = true
	ed.panel.current_tab = 2
	await process_frame
	ed.panel._name.grab_focus()
	check(ed.panel._name.has_focus(), "campo de nome com foco")
	await _key(KEY_SPACE)
	check(not ed.playing, "digitar um nome não aciona atalho")
	ed.panel._name.release_focus()
	# zoom mantém o ponto sob o cursor
	ed.reset_zoom()
	var at: Vector2 = ed.view.global_position + ed.view.size * Vector2(0.3, 0.4)
	var before: Vector2 = st.get_global_transform().affine_inverse() * at
	var s0 := st.scale.x
	for i in 4:
		var w := InputEventMouseButton.new()
		w.button_index = MOUSE_BUTTON_WHEEL_UP
		w.pressed = true
		w.position = root.get_final_transform() * at
		w.global_position = w.position
		Input.parse_input_event(w)
		await process_frame
	check(st.scale.x > s0 * 1.7 and (st.get_global_transform().affine_inverse() * at).distance_to(before) < 0.5, "roda dá zoom no cursor")
	await _key(KEY_F)
	check(is_equal_approx(st.scale.x, s0), "F ajusta à tela")
	await _view_and_clipboard(ed)
	await _key(KEY_S, true)
	check(ed.status.text == "Salvo", "Ctrl+S salva")
	# abrir projeto
	var other := AnimProject.create_default()
	ModelLibrary.add(other, "teste_ui_pf", "stick_d", other.layers[0].id)
	other.clips[0].length = 7
	var file := ProjectFile.pack(other, "teste_ui_pf")
	var n: int = ed.project.pieces.size()
	ed.ask_open(file["bytes"])
	check(ed._menu_box != null and ed.project.pieces.size() == n, "pergunta antes de substituir")
	await _key(KEY_ESCAPE)
	check(ed._menu_box == null and ed.project.pieces.size() == n, "Esc cancela")
	ed.load_project_file(file["bytes"])
	await process_frame
	check(ed.project.pieces.size() == 12 and st.clip.length == 7 and not ed.history.can_undo(), "projeto aberto")
	check(st._tex.size() >= 12 and st._tex.values().all(func(t): return t != null), "imagens carregadas")
	var sel: String = ed.project.piece_order[0]
	ed._select_piece(sel)
	ed._rotate(0.2)
	check(ed.history.can_undo(), "projeto aberto é editável")
	ed.open_file_menu()
	check(ed._menu_box != null, "menu Arquivo abre")
	ed._close_menu()


func _pieces_tab(ed: Control) -> void:
	var pn: SidePanel = ed.panel
	var proj: AnimProject = ed.project
	ed.show_panel_tab(0)
	ed.add_model("masc_d")
	await process_frame
	var root_id: String = ed.stage.selected
	check(pn.piece_tree.get_selected().get_metadata(0) == root_id, "lista acompanha a seleção")
	var arm := ""
	for id in proj.piece_order:
		if proj.pieces[id].name == "Braço E" and id > root_id: arm = id
	pn._items[arm].select(0)
	await process_frame
	check(ed.stage.selected == arm, "tocar na lista seleciona no palco")
	pn._piece_name.grab_focus()
	pn._piece_name.text = "Bracinho"
	ed._select_piece(root_id) # trocar de peça com o nome ainda aberto
	pn._piece_name.release_focus()
	check(proj.pieces[arm].name == "Bracinho" and proj.pieces[root_id].name == "Quadril", "o nome vai para a peça certa")
	ed._select_piece(arm)
	pn._sliders["opacity"][0].value = 0.5
	check(is_equal_approx(proj.pieces[arm].opacity, 0.5), "opacidade")
	ed._set_frame(0)
	pn._opacity_key.pressed.emit()
	ed._set_frame(4)
	pn._sliders["opacity"][0].value = 1.0
	ed._set_frame(2)
	check(is_equal_approx(pn._sliders["opacity"][0].value, 0.75), "opacidade animada e mostrada no painel")
	pn.set_piece_kind(1)
	check(proj.pieces[arm].physics and proj.physics.enabled, "física pela aba Peças")
	var n := proj.pieces.size()
	ed._duplicate_piece()
	check(proj.pieces.size() == n + 1 and ed.stage.selected != arm, "duplicar")
	ed._delete_piece()
	check(proj.pieces.size() == n and ed.stage.selected == "" and not pn._piece_attrs.visible, "excluir")
	ed._select_piece(root_id)
	ed._delete_piece()
	check(proj.pieces.size() == n - 1 and proj.pieces[arm] != null, "excluir a raiz deixa as outras")
	ed._undo()
	check(proj.pieces.size() == n and proj.pieces.has(root_id), "desfazer traz a peça de volta")


func _format(ed: Control) -> void:
	var before := _content(ed.project)
	ed.open_format()
	await process_frame
	var d: FormatDialog = ed.format_box
	var len0: int = ed.stage.clip.length
	d.size_box.select(3)
	d.size_box.item_selected.emit(3)
	d.fps.value = 24
	check(int(d.frames.value) == len0 * 2 and d.rate_box.selected == 4, "o dobro de FPS pede o dobro de frames")
	d.apply()
	await process_frame
	check(ed.format_box == null and ed.project.canvas == Vector2i(1080, 1920) and ed.stage.clip.fps == 24 and ed.stage.clip.length == len0 * 2, "formato aplicado")
	ed._undo()
	check(_content(ed.project) == before, "um desfazer volta o formato")
	ed.open_format()
	await _key(KEY_ESCAPE)
	check(ed.format_box == null and _content(ed.project) == before, "Esc fecha o formato")


func _animate(ed: Control) -> void:
	ed.add_model("azul_d")
	var id: String = ed.stage.selected
	var before := _content(ed.project)
	ed._piece_command("animate")
	check(ed._menu_box != null, "lista de animações")
	ed._choose_view(id)
	ed._close_menu()
	ed.panel._change("Vista da personagem", func(): ed.panel._root().view = "lado_d")
	check(ViewGuess.of_character(ed.project, id) == "lado_d", "troca a vista")
	ed._sync_panel()
	check(ed.panel._piece_view.text == "Lado (direita)", "a aba Peças mostra a vista: " + ed.panel._piece_view.text)
	ed._undo()
	check(ViewGuess.of_character(ed.project, id) == "frente", "desfaz a vista")
	ed.apply_animation(id, "nica_pulo")
	check(ed.stage.clip.key_frames(id).size() > 4 and ed.status.text.begins_with("Animação aplicada"), "aplica: " + ed.status.text)
	ed._undo()
	check(_content(ed.project) == before, "desfaz a animação")
	ed._undo()


func _base(ed: Control) -> void:
	var before := _content(ed.project)
	var count: int = ed.project.pieces.size()
	check(ed.panel._base_make.disabled, "sem base os botões ficam desligados")
	ed._base_command("library")
	check(ed._menu_box != null, "lista de silhuetas")
	ed._close_menu()
	ed.use_library_base(0)
	check(ed.project.base != null and not ed.panel._base_make.disabled, "silhueta pronta entra")
	ed._base_command("make")
	check(ed._busy(), "avisa e bloqueia enquanto trabalha")
	for k in 6: await process_frame
	check(ed.project.pieces.size() == count + 11 and ed.panel._base_make.text.begins_with("Atualizar"), "cria as peças")
	ed._base_tool("joint")
	check(ed.stage.mode == Stage.Mode.BASE, "modo de editar a base")
	var from: Vector2 = ed.project.base.joints["el_e"]
	ed.stage._input_base(1, from)
	ed.stage._input_base(3, from + Vector2(10, 4))
	ed.stage._input_base(2, from + Vector2(10, 4))
	check((ed.project.base.joints["el_e"] as Vector2).distance_to(from + Vector2(10, 4)) < 0.01, "arrasta a junta")
	ed._undo()
	check((ed.project.base.joints["el_e"] as Vector2).distance_to(from) < 0.02, "desfaz a junta")
	for tool in ["push", "add", "erase"]:
		ed._base_tool(tool)
		var was := JSON.stringify(ed.project.base.to_dict())
		var edge: Vector2 = ed.project.base.polys[0][0]
		ed.stage._input_base(1, edge)
		ed.stage._input_base(3, edge + Vector2(25, 5))
		ed.stage._input_base(2, edge + Vector2(25, 5))
		check(JSON.stringify(ed.project.base.to_dict()) != was, tool + " muda a base")
	ed._base_tool("erase")
	check(ed.stage.mode == Stage.Mode.MOVE, "tocar de novo desliga")
	ed._base_command("fit")
	for k in 6: await process_frame
	check(ed.panel.base_result.text.contains("% dentro"), "encaixar informa o resultado: " + ed.panel.base_result.text)
	ed._base_command("pieces")
	check(ed.project.base.polys.size() >= 1, "silhueta das peças")
	ed._base_command("remove")
	check(ed.project.base == null, "tira a base")
	for i in 40:
		if _content(ed.project) == before: break
		ed._undo()
	check(_content(ed.project) == before, "desfazer volta tudo")


func _tutorial(ed: Control) -> void:
	var before := _content(ed.project)
	var hist: int = ed.history._undo.size()
	var saved := ProjectIO.read_bytes("demo", ed.project.pieces[ed.project.piece_order[0]].image)
	ed.start_tutorial()
	await process_frame
	check(ed.project.pieces.is_empty() and ed.tutorial != null, "tutorial começa numa folha vazia")
	ed._save()
	check(not FileAccess.file_exists("user://projects/tutorial/project.json"), "não salva durante o tutorial")
	for i in 40:
		if ed.tutorial.step == ed.tutorial._steps.size() - 1:
			break
		var at: int = ed.tutorial.step
		if ed.tutorial._help.visible: ed.tutorial.do_it()
		else: ed.tutorial._next.pressed.emit()
		for k in 6: await process_frame
		check(ed.tutorial.step == at + 1, "passo %d avança" % (at + 1))
	check(ed.playing and not ed.tutorial._quit.visible, "chega ao fim tocando; com projeto aberto não oferece guardar a cena")
	ed.tutorial._next.pressed.emit()
	await process_frame
	check(ed.tutorial == null and _content(ed.project) == before and ed.history._undo.size() == hist, "projeto e histórico voltam iguais")
	check(ed.project_dir == "demo" and ProjectIO.read_bytes("demo", ed.project.pieces[ed.project.piece_order[0]].image) == saved, "imagens intactas")
	before = _content(ed.project)
	ed.open_lessons()
	check(ed._menu_box != null, "botão Tutorial lista as aulas")
	ed._close_menu()
	for l in Lessons.LIST:
		ed.start_tutorial(l["id"])
		for k in 3: await process_frame
		check(ed.playing and ed.project.pieces.size() == 11, l["id"] + ": abre tocando")
		var ref := JSON.stringify(ed.stage.clip.to_dict())
		for i in 20:
			if ed.tutorial.step == ed.tutorial._steps.size() - 1: break
			var at: int = ed.tutorial.step
			var s: Dictionary = ed.tutorial._steps[at]
			if s.has("help"):
				check(not s["done"].call(), l["id"] + ": passo não começa pronto")
				ed.tutorial.do_it()
			else: ed.tutorial._next.pressed.emit()
			for k in 6: await process_frame
			check(ed.tutorial.step == at + 1, "%s passo %d avança" % [l["id"], at + 1])
		check(ed.playing and JSON.stringify(ed.stage.clip.to_dict()).length() > ref.length() * 0.9, l["id"] + ": termina com a animação inteira")
		ed.tutorial._next.pressed.emit()
		await process_frame
		check(ed.tutorial == null and _content(ed.project) == before, l["id"] + ": projeto volta igual")
	ed.project.assign(AnimProject.create_default())
	ed._after_restore()
	ed.start_tutorial()
	ed.add_model("masc_d")
	ed.end_tutorial(true)
	await process_frame
	check(ed.project.pieces.size() == 11 and ed.stage._tex.values().all(func(t): return t != null), "guardar a cena vira o projeto")


func _click(p: Vector2) -> void:
	await _mouse(p, 1)
	await _mouse(p, 2)


## Parafuso, cola, duplicar a perna, camadas e gravação ao vivo, com cliques de verdade.
func _links_and_live(ed: Control) -> void:
	ed.project.assign(AnimProject.create_default())
	ed.history.clear()
	ed._after_restore()
	ed._set_frame(0)
	await process_frame
	var proj: AnimProject = ed.project
	var st: Stage = ed.stage
	proj.add_layer("Meio")
	proj.add_layer("Frente")
	for d in [["coxa", "Coxa E", Vector2(500, 200), Vector2(80, 200), 0], ["canela", "Canela E", Vector2(500, 370), Vector2(60, 200), 0], ["quadril", "Quadril", Vector2(500, 110), Vector2(160, 90), 1]]:
		var x := Piece.new()
		x.id = d[0]
		x.name = d[1]
		x.pos = d[2]
		x.size = d[3]
		x.pivot = x.size * 0.5
		x.layer_id = proj.layers[d[4]].id
		proj.add_piece(x)
	ed._after_pieces("coxa")
	ed._fit_stage()
	await process_frame
	var to_screen := func(v: Vector2) -> Vector2: return st.get_global_transform() * v
	ed._link_command("screw")
	check(st.mode == Stage.Mode.SCREW, "ferramenta parafuso")
	await _click(to_screen.call(Vector2(500, 285)))
	check(proj.screws.size() == 1 and proj.screws[0].members().size() == 2, "clique põe um parafuso (%d)" % proj.screws.size())
	ed._link_command("through")
	await _click(to_screen.call(Vector2(500, 130)))
	check(proj.screws.size() == 2 and proj.screws[1].reach == Screw.ALL, "parafuso que atravessa")
	var s: Screw = proj.screws[0]
	var was := ScrewOps.position(proj, st._xf, s)
	await _mouse(to_screen.call(was), 1)
	await _mouse(to_screen.call(was + Vector2(12, 8)), 3)
	await _mouse(to_screen.call(was + Vector2(20, 10)), 3)
	await _mouse(to_screen.call(was + Vector2(20, 10)), 2)
	await process_frame
	check(proj.screws.size() == 2 and ScrewOps.position(proj, st._xf, s).distance_to(was + Vector2(20, 10)) < 3.0, "arrasta o parafuso")
	ed._undo()
	await process_frame
	check(ScrewOps.position(proj, st._xf, proj.screws[0]).distance_to(was) < 0.1, "desfazer volta o parafuso")
	# arrastar peça parafusada gira
	ed._set_mode(Stage.Mode.MOVE)
	ed._set_frame(0)
	await process_frame
	var free: String = "canela" if proj.pieces["canela"].parent_id == "coxa" else "coxa"
	var o: Vector2 = (st._xf[free] as Transform2D).origin
	await _mouse(to_screen.call(o + Vector2(0, 120)), 1)
	await _mouse(to_screen.call(o + Vector2(120, 0)), 3)
	await _mouse(to_screen.call(o + Vector2(120, 0)), 2)
	await process_frame
	check((st._xf[free] as Transform2D).origin.distance_to(o) < 0.1 and absf(PieceOps._sample(proj.clips[0].tracks.get(free, {}), "r", 0, 0.0)) > 1.4, "arrastar gira no parafuso")
	ed._undo()
	# duplicar a perna e mandar para a frente
	var n := proj.pieces.size()
	ed._select_piece("canela" if proj.pieces["coxa"].parent_id == "canela" else "coxa")
	ed._duplicate_tree()
	check(proj.pieces.size() > n, "duplica com as presas")
	ed.panel.active_layer = proj.layers[2].id
	ed.panel.assign_piece()
	check(proj.layer_pieces(proj.layers[2].id).size() == proj.pieces.size() - n, "manda o conjunto para a camada")
	# foco na camada
	ed.panel._focus.button_pressed = true
	check(st.focus_layer == proj.layers[2].id and st.pick(Vector2(500, 90)) == "", "só mexe na camada em foco")
	ed.panel._focus.button_pressed = false
	# ao vivo
	ed._select_piece(proj.pieces.keys()[0])
	ed._edit("boneco", func(): LayerOps.set_doll(proj, st.selected, LayerOps.Doll.RAG))
	var before := JSON.stringify(proj.to_dict())
	ed.start_live()
	check(ed.live_box != null and ed._busy(), "grava ao vivo")
	await process_frame
	var hit: Vector2 = (st.sim_pose["quadril"] as Transform2D).origin
	await _mouse(to_screen.call(hit), 1)
	check(st.live != null and st.live.grab_lines().size() == 1, "o mouse agarra a peça")
	for i in 20:
		await _mouse(to_screen.call(hit + Vector2(i * 8, 0)), 3)
	await _mouse(to_screen.call(hit), 2)
	check(st.live.grab_lines().is_empty(), "soltar larga a peça")
	await create_timer(0.3).timeout
	ed.end_live(true)
	check(ed.live_box == null and st.live == null and not ed._busy() and not proj.clips[0].tracks.is_empty() and not proj.physics.enabled, "guarda a gravação")
	ed._undo()
	check(JSON.stringify(proj.to_dict()) == before, "um desfazer apaga a gravação")
	ed.start_live()
	await create_timer(0.1).timeout
	_key(KEY_ESCAPE)
	await process_frame
	await process_frame
	check(ed.live_box == null, "Esc para a gravação")
	ed.start_live()
	ed.end_live(false)
	check(ed.live_box == null, "descarta")


func _hold(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	await process_frame


func _touch(p: Vector2, finger: int, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = finger
	e.pressed = down
	e.position = root.get_final_transform() * p
	Input.parse_input_event(e)
	await process_frame
	await process_frame


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


## Modo de jogo pela interface: teclado, dois dedos, gravação, cenário e desfazer.
func _play(ed: Control) -> void:
	var proj: AnimProject = ed.project
	root.size = Vector2i(1920, 1080) # sem tela a janela tem 64x64 e os cliques cairiam fora
	ed._adapt_to_screen()
	await process_frame
	ed.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	ed._use_project("teste_jogo_ui", History.new("teste_jogo_ui"), AnimProject.create_default())
	ed.open_play()
	check(ed.play_box == null and ed.status.text.contains("personagem"), "sem personagem não joga")
	ed.add_model("masc_d")
	ed.add_model("roxa_d")
	var clean := JSON.stringify(proj.to_dict())
	ed.bar_scroll.ensure_control_visible(ed.bar_buttons["Jogar"])
	await process_frame
	await process_frame
	await _click((ed.bar_buttons["Jogar"] as Button).get_global_rect().get_center())
	check(ed.play_box != null and not ed.timeline.visible and not ed.bar_scroll.visible, "entra no jogo: %s, ocupada %s" % [ed.status.text, ed._busy()])
	if ed.play_box == null:
		return
	var pb: PlayMode = ed.play_box
	var a: PlayActor = pb.world.actor()
	check(a.ids.size() == 13, "controla a selecionada (roxa)")
	pb.world.actors[1 - pb.world.current].pos.x = 1200.0 # longe do soco
	await _wait(0.1)
	# teclado
	var x := a.pos.x
	await _hold(KEY_D, true)
	await _wait(0.4)
	check(a.doing() == "andar" and a.pos.x > x + 5, "tecla D anda")
	await _hold(KEY_SPACE, true)
	await _hold(KEY_SPACE, false)
	check(a.doing() == "pulo", "espaço pula")
	await _hold(KEY_D, false)
	await _wait(1.4)
	check(a.doing() == "", "para (%s)" % a.doing())
	await _hold(KEY_1, true)
	await _hold(KEY_1, false)
	check(a.doing() == "twerk", "tecla 1 dança (%s)" % a.doing())
	# dois dedos: andar e bater
	var left: Vector2 = pb.pads["esquerda"].get_global_rect().get_center()
	var hit: Vector2 = pb.pads["bater"].get_global_rect().get_center()
	x = a.pos.x
	await _touch(left, 0, true)
	await _wait(0.3)
	check(a.pos.x < x and pb.pads["esquerda"].held, "dedo na seta anda")
	await _touch(hit, 1, true)
	check(a.doing() == "soco" and pb.pads["esquerda"].held, "segundo dedo bate")
	await _touch(hit, 1, false)
	await _touch(left, 0, false)
	check(not pb.pads["esquerda"].held and not pb.pads["bater"].held, "soltou")
	await _wait(1.2)
	check(JSON.stringify(proj.to_dict()) == clean, "jogar não muda o projeto")
	# escolher outra tocando nela
	var other: PlayActor = pb.world.actors[1 - pb.world.current]
	other.pos.x = 250.0
	a.pos.x = 1000.0
	await _wait(0.1)
	pb.world.pose(ed.stage._xf) # sem tela o palco não é desenhado
	await _click(ed.stage.get_global_transform() * Vector2(other.pos.x, other.pos.y - other.height() * 0.55))
	check(pb.world.actor() == other, "toque escolhe a personagem")
	await _hold(KEY_TAB, true)
	await _hold(KEY_TAB, false)
	check(pb.world.actor() == a, "Tab troca")
	# zoom: a câmera segue a personagem sem sair da folha nem mudar o projeto
	var full := [ed.stage.scale, ed.stage.position]
	var inside := func() -> bool:
		var r: Rect2 = ed.stage.get_transform() * Rect2(Vector2.ZERO, Vector2(proj.canvas))
		return r.grow(0.5).encloses(pb._area)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = pb._area.get_center()
	wheel.global_position = wheel.position
	for i in 6:
		Input.parse_input_event(wheel.duplicate())
		await process_frame
	check(absf(pb.zoom - pow(1.15, 6)) < 0.01, "roda dá zoom (%.2f)" % pb.zoom)
	for x2 in [640.0, 1270.0, 5.0]:
		a.pos.x = x2
		await _wait(1.0)
		check(inside.call(), "câmera dentro da folha em %d" % x2)
		var on: Vector2 = ed.stage.get_transform() * (ed.stage.sim_pose[a.root] as Transform2D).origin
		check(pb._area.has_point(on), "personagem à vista em %d (%s)" % [x2, on])
	a.pos.x = 640.0
	await _wait(0.8)
	other.pos.x = 860.0
	pb.world.pose(ed.stage._xf)
	var tap := Vector2(other.pos.x, other.pos.y - other.height() * 0.55)
	check(other.ids.has(ed.stage.pick(tap)) and pb._area.has_point(ed.stage.get_transform() * tap), "alvo livre e à vista")
	await _click(ed.stage.get_global_transform() * tap)
	check(pb.world.actor() == other, "toque acerta com zoom")
	pb.swap()
	var z := pb.zoom
	var c := pb._area.get_center()
	await _touch(c - Vector2(100, 0), 3, true)
	await _touch(c + Vector2(100, 0), 4, true)
	var mv := InputEventScreenDrag.new()
	mv.index = 4
	mv.position = c + Vector2(200, 0)
	Input.parse_input_event(mv)
	await process_frame
	await _touch(c, 3, false)
	await _touch(c, 4, false)
	check(absf(pb.zoom - z * 1.5) < 0.02 and pb._pinch.is_empty(), "pinça (%.2f -> %.2f)" % [z, pb.zoom])
	await _hold(KEY_MINUS, true)
	await _hold(KEY_MINUS, false)
	check(absf(pb.zoom - z * 1.2) < 0.02, "tecla -")
	await _click((pb.buttons["zoom_mais"] as Button).get_global_rect().get_center())
	check(absf(pb.zoom - z * 1.5) < 0.02, "botão Zoom +")
	await _click((pb.buttons["zoom_tudo"] as Button).get_global_rect().get_center())
	await _wait(1.3)
	check(ed.stage.scale == full[0] and ed.stage.position.is_equal_approx(full[1]) and not pb.buttons["zoom_tudo"].visible, "Ver tudo volta ao normal")
	check(JSON.stringify(proj.to_dict()) == clean, "zoom não muda o projeto")
	other.pos.x = 250.0
	a.pos.x = 1000.0
	# cenário e pixelização com cliques
	await _click((pb.buttons["cenario"] as Button).get_global_rect().get_center())
	check(ed.look_box != null, "abre cenário")
	await process_frame
	await _click((ed.look_box.cards["praia"] as Button).get_global_rect().get_center())
	check(proj.scene == "praia" and ed.stage._back.scene == "praia", "praia")
	check(is_equal_approx(a.pos.y, proj.canvas.y * Backdrop.FLOOR), "pisa na areia")
	var sl: Rect2 = ed.look_box.slider.get_global_rect()
	await _mouse(Vector2(sl.end.x - 10, sl.get_center().y), 1)
	await _mouse(Vector2(sl.position.x + sl.size.x * 0.5, sl.get_center().y), 3)
	await _mouse(Vector2(sl.position.x + sl.size.x * 0.4, sl.get_center().y), 3)
	await _mouse(Vector2(sl.position.x + sl.size.x * 0.4, sl.get_center().y), 2)
	check(proj.pixel == 16 and ed.stage._pixels != null, "pixelizada (%d)" % proj.pixel)
	var shut := ed.look_box.find_children("*", "Button", true, false).filter(func(b): return b.text == "Fechar")[0] as Button
	await _click(shut.get_global_rect().get_center())
	check(ed.look_box == null and pb.pads["pular"].visible and a.doing() != "pulo", "fechar não é pego pelos botões do jogo")
	# gravar
	await _hold(KEY_R, true)
	await _hold(KEY_R, false)
	check(pb.world.recording and pb.buttons["sair"].disabled, "gravando")
	await _hold(KEY_LEFT, true)
	await _wait(0.6)
	await _hold(KEY_LEFT, false)
	await _hold(KEY_ESCAPE, true)
	await _hold(KEY_ESCAPE, false)
	check(ed.play_box != null, "Esc não perde a gravação")
	await _click((pb.buttons["gravar"] as Button).get_global_rect().get_center())
	check(not pb.world.recording and not proj.clips[0].key_frames(a.root).is_empty(), "cena gravada: " + pb.info.text)
	check(proj.clips[0].key_frames(other.root).is_empty(), "só quem foi controlada")
	check(not a.customs.is_empty(), "a cena vira movimento")
	await _click((pb.buttons["guardar"] as Button).get_global_rect().get_center())
	check(ed._menu_box != null, "menu de movimentos")
	await _wait(0.1)
	ed._menu_box.get_child(0).get_child(0).get_child(1).get_child(0).pressed.emit()
	check(proj.clips.size() == 2 and ed._menu_box == null and pb.can_process(), "movimento guardado")
	await _click((pb.buttons["sair"] as Button).get_global_rect().get_center())
	check(ed.play_box == null and ed.timeline.visible and ed.stage.play == null and ed.stage.sim_pose.is_empty(), "sai do jogo")
	ed._toggle_play()
	await _wait(0.2)
	ed._toggle_play()
	ed._undo()
	check(proj.clips.size() == 1, "desfaz o movimento")
	ed._undo()
	check(proj.clips[0].tracks.is_empty() and proj.pixel == 16, "uma só vez desfaz a cena")
	ed._undo()
	check(proj.pixel == 1 and ed.stage._pixels == null, "desfaz a pixelização")
	ed._undo()
	check(proj.scene == "" and JSON.stringify(proj.to_dict()) == clean, "desfaz o cenário")
	# animação feita à mão não se perde ao gravar por cima
	ed.apply_animation(a.root, "nica_twerk")
	ed.open_play()
	pb = ed.play_box
	pb.toggle_record()
	await _wait(0.3)
	pb.toggle_record()
	check(proj.clips.size() == 2 and proj.clips[1].length == 24, "guardou a animação anterior")
	ed.close_play()


func _init() -> void:
	ProjectFile._wipe("demo") # começa sempre do zero (dados de teste deste usuário do sistema)
	var ed: Control = load("res://scripts/ui/editor.gd").new()
	ed.size = Vector2(1000, 700)
	ed.auto_tutorial = false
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
	await _desktop(ed)
	await _pieces_tab(ed)
	await _format(ed)
	_animate(ed)
	await _base(ed)
	await _links_and_live(ed)
	await _play(ed)
	await _build(ed)
	await _media(ed)
	await _tutorial(ed)
	print("UI RESULTADO: ", "OK" if fails == 0 else "%d falhas" % fails)
	quit(1 if fails else 0)


## Modo construção com cliques reais.
func _build(ed: Control) -> void:
	var proj: AnimProject = ed.project
	ed._use_project("teste_obra_ui", History.new("teste_obra_ui"), AnimProject.create_default())
	ed.add_model("roxa_d")
	ed.bar_scroll.ensure_control_visible(ed.bar_buttons["Construir"])
	await process_frame
	await process_frame
	await _click((ed.bar_buttons["Construir"] as Button).get_global_rect().get_center())
	var bb: BuildMode = ed.build_box
	check(bb != null and not ed.timeline.visible, "entra na construção")
	if bb == null:
		return
	await process_frame
	await process_frame
	var at := func(p: Vector2) -> Vector2: return ed.stage.get_global_transform() * p
	var drag := func(a: Vector2, b: Vector2) -> void:
		await _mouse(at.call(a), 1)
		await _mouse(at.call((a + b) * 0.5), 3)
		await _mouse(at.call(b), 3)
		await _mouse(at.call(b), 2)
	var use := func(id: String) -> void:
		await _click((bb.buttons[id] as Button).get_global_rect().get_center())
	var pieces := JSON.stringify(proj.pieces.values().map(func(p): return p.to_dict()))
	await drag.call(Vector2(803, 498), Vector2(1001, 642))
	check(proj.blocks.size() == 1 and proj.blocks[0].rect().is_equal_approx(Rect2(800, 500, 200, 140)), "bloco na grade")
	await use.call("ramp")
	await drag.call(Vector2(600, 640), Vector2(800, 500))
	await use.call("stairs")
	await drag.call(Vector2(1200, 640), Vector2(1000, 500))
	await use.call("draw")
	await drag.call(Vector2(100, 300), Vector2(300, 350))
	await use.call("straight")
	await drag.call(Vector2(100, 400), Vector2(300, 400))
	check(proj.blocks.map(func(b): return b.kind) == ["box", "ramp", "stairs", "line", "line"], "todas as formas")
	# pintar
	await use.call("paint")
	await _click(bb._swatches[3].get_global_rect().get_center())
	await _click(at.call(Vector2(900, 570)))
	check(proj.blocks[0].color.is_equal_approx(Color(BuildMode.COLORS[3])), "pinta")
	# invisível com colisão, depois visível sem colisão
	await use.call("move")
	await _click(at.call(Vector2(900, 570)))
	check(bb.selected == proj.blocks[0].id, "escolhe")
	await use.call("shown")
	check(not proj.blocks[0].shown and proj.blocks[0].solid, "invisível com colisão")
	check(bb.info.text == "Bloco: invisível, com colisão", "diz como está")
	await use.call("solid")
	await use.call("shown")
	check(proj.blocks[0].shown and not proj.blocks[0].solid, "visível sem colisão")
	await drag.call(Vector2(900, 570), Vector2(940, 550))
	check(proj.blocks[0].rect().position.is_equal_approx(Vector2(840, 480)), "arrasta (%s)" % proj.blocks[0].rect())
	await drag.call(Vector2(840, 480), Vector2(800, 400))
	check(proj.blocks[0].rect().is_equal_approx(Rect2(800, 400, 240, 220)), "puxa o canto (%s)" % proj.blocks[0].rect())
	await use.call("undo")
	check(proj.blocks[0].rect().position.is_equal_approx(Vector2(840, 480)), "desfaz só o último")
	await use.call("redo")
	check(proj.blocks[0].rect().size.is_equal_approx(Vector2(240, 220)), "refaz")
	bb.selected = proj.blocks[1].id
	bb.refresh()
	await use.call("flip")
	check(proj.blocks[1]._high().x < proj.blocks[1]._low().x, "vira a rampa")
	await use.call("copy")
	check(proj.blocks.size() == 6 and bb.selected == proj.blocks[5].id, "duplica")
	await _hold(KEY_DELETE, true)
	await _hold(KEY_DELETE, false)
	check(proj.blocks.size() == 5, "Delete exclui")
	await use.call("erase")
	await _click(at.call(Vector2(200, 400)))
	check(proj.blocks.size() == 4, "apaga")
	check(JSON.stringify(proj.pieces.values().map(func(p): return p.to_dict())) == pieces, "personagem não muda")
	# imagem de fundo pela caixa de cenário
	await use.call("look")
	check(ed.look_box != null, "cenário na construção")
	var img := Image.create(400, 300, false, Image.FORMAT_RGBA8)
	img.fill(Color.GREEN)
	ed._import_as = "photo"
	ed._import([["fundo.png", func(id): return ProjectIO.import_bytes(ed.project_dir, img.save_png_to_buffer(), id)]])
	check(proj.scene == Backdrop.PHOTO and ed.stage.photo() != null and proj.pieces.size() == 13, "fundo entra no cenário, não como peça")
	ed._import_as = "photo"
	ed._import([["ruim.png", func(id): return ProjectIO.import_bytes(ed.project_dir, PackedByteArray([1, 2, 3]), id)]])
	check(proj.scene == Backdrop.PHOTO and bb.info.text.contains("Não consegui"), "imagem ruim avisa e mantém o fundo")
	check(ed.look_box.cards.values().filter(func(b): return b.button_pressed).size() == 1, "um cartão aceso")
	ed._undo()
	check(proj.photo == "" and proj.scene == "", "desfaz o fundo")
	ed._redo()
	check(proj.photo != "" and ed.stage.photo() != null, "refaz o fundo")
	ed.close_look()
	# desfazer tudo, até a personagem, e refazer
	for i in 40: ed._undo()
	await process_frame
	check(proj.blocks.is_empty() and proj.pieces.is_empty() and ed.build_box != null, "desfaz tudo")
	for i in 40: ed._redo()
	await process_frame
	check(proj.blocks.size() == 4 and ed.stage.sim_pose.size() == 13 and proj.scene == Backdrop.PHOTO, "refaz tudo")
	await use.call("play")
	check(ed.build_box == null and ed.play_box != null and not ed.play_box.world.actor().ground.empty, "jogar com os blocos")
	await _click((ed.play_box.buttons["construir"] as Button).get_global_rect().get_center())
	check(ed.play_box == null and ed.build_box != null, "volta a construir")
	bb = ed.build_box
	bb.set_tool("move")
	var had := proj.blocks.size()
	var state := _content(proj)
	bb.selected = proj.blocks[0].id
	await _key(KEY_C, true)
	await _key(KEY_V, true)
	check(proj.blocks.size() == had + 1 and bb.selected == proj.blocks[-1].id, "construção: Ctrl+C e Ctrl+V copiam o bloco")
	await _key(KEY_X, true)
	check(proj.blocks.size() == had, "construção: Ctrl+X recorta")
	await _key(KEY_Z, true)
	await _key(KEY_Z, true)
	check(_content(proj) == state, "construção: Ctrl+Z desfaz")
	ed.zoom_stage(2.0, ed.view.get_global_rect().get_center())
	var free := Vector2.INF
	for k in 300:
		var q: Vector2 = ed.view.get_global_rect().position + ed.view.size * Vector2(0.1 + 0.8 * (k % 20) / 20.0, 0.4 + 0.5 * (k / 20) / 15.0)
		if bb._pick(ed.stage.get_global_transform().affine_inverse() * q) == null:
			free = q
	var was: Vector2 = ed.stage.position
	await _mouse(free, 1)
	await _mouse(free + Vector2(-40, -20), 3)
	await _mouse(free + Vector2(-40, -20), 2)
	check((ed.stage.position - was).distance_to(Vector2(-40, -20)) < 1.0 and _content(proj) == state, "construção: arrastar no vazio move a vista")
	ed.reset_zoom()
	bb.play_requested.emit()
	await process_frame
	var pb: PlayMode = ed.play_box
	pb.zoom_by(2.5)
	for k in 90:
		await process_frame
	var cam := pb._cam
	var mid: Vector2 = pb._area.get_center()
	await _mouse(mid, 1)
	await _mouse(mid + Vector2(-60, 0), 3)
	await _mouse(mid + Vector2(-120, 40), 3)
	await _mouse(mid + Vector2(-120, 40), 2)
	for k in 30:
		await process_frame
	check(pb._looking and pb._cam.distance_to(cam) > 20.0, "jogo: arrastar olha em volta e a câmera fica (%s)" % (pb._cam - cam))
	pb.build_requested.emit()
	await process_frame
	bb = ed.build_box
	check(ed.stage.scale.x < 1.5, "zoom do jogo não fica no editor")
	await _hold(KEY_ESCAPE, true)
	await _hold(KEY_ESCAPE, false)
	await process_frame
	await process_frame
	check(ProjectIO.changed(proj, ed.project_dir), "sabe que não foi salvo")
	ed.ask_quit()
	check(ed._menu_box != null, "pergunta antes de fechar")
	ed._close_menu()
	ed._save()
	check(not ProjectIO.changed(proj, ed.project_dir), "salvo: fecha sem perguntar")
	check(ed.build_box == null and ed.stage.sim_pose.is_empty() and ed.timeline.visible and ed.bar_scroll.visible, "sai e o editor volta")


## GIF -> preparar sozinho -> guardar como modelo -> usar de novo; menu e botões reais.
func _media(ed: Control) -> void:
	var maker: GDScript = load("res://tests/media_tests.gd")
	var files: Array[String] = []
	var starts := PackedFloat32Array()
	ed.open_import()
	check(ed._menu_box != null, "menu importar")
	ed._close_menu()
	for i in 6:
		files.append("images/%s.png" % ed.project.new_id("q"))
		ProjectIO.save_image(ed.project_dir, files[-1], maker.figure(-0.1 * i, 0.0))
		starts.append(i / 12.0)
	var n: int = ed.project.pieces.size()
	ed.add_frames("boneco.gif", {"frames": files, "starts": starts, "time": 0.5, "size": Vector2i(200, 220), "fps": 12, "cut": false}, "GIF")
	check(ed._menu_box != null and ed.project.pieces.size() == n + 1, "GIF na folha, com a pergunta")
	var src: String = ed.stage.selected
	ed._close_menu()
	await ed.media.auto_prepare(src)
	check(ed.progress_box == null and ed._menu_box != null, "preparado: %s" % ed.status.text)
	var root: String = ed.stage.selected
	check(ed.media.origin_of(root) == src and not (ed.project.pieces[src] as Piece).visible, "peças ligadas ao original")
	ed._close_menu()
	ed.media.toggle_origin()
	check((ed.project.pieces[src] as Piece).visible, "compara com o original")
	ed._undo()
	ed._select_piece(root)
	ed.stage.set_frame(2)
	await ed.media.follow_again()
	check(ed.status.text.begins_with("Chaves refeitas"), "segue de novo: " + ed.status.text)
	var had := MyModels.list().size()
	ed._select_piece(root)
	ed.media.save_menu(root)
	ed.media.ask_name(root, false)
	check(ed._menu_box != null, "pergunta o nome")
	ed.media._save(root, false, "Teste da tela")
	ed._close_menu()
	check(MyModels.list().size() == had + 1, "modelo guardado")
	ed.open_models()
	check(ed._models_box != null, "tela de modelos com os meus")
	n = ed.project.pieces.size()
	var id: String = MyModels.list()[0]["id"]
	ed.media.add_model(id)
	check(ed._models_box == null and ed.project.pieces.size() > n + 5, "meu modelo na folha")
	ed.media.ask_remove(id, "Teste da tela")
	check(ed._menu_box != null and MyModels.list().size() == had + 1, "pergunta antes de excluir")
	ed._close_menu()
	MyModels.remove(id)
	ed._undo()
	ed.media.open_video("a.mp4", "nada.mp4")
	check(ed._busy(), "pergunta o trecho do vídeo")
	ed.media._box.chosen.emit(ed.media._box.cut())
	for i in 5:
		await process_frame
	check(not ed._busy(), "vídeo que não existe: avisa (%s)" % ed.status.text)
	while ed.history.can_undo() and ed.project.pieces.has(src):
		ed._undo()
	await ed.media.redo_split(src) # peça que não existe mais: nada acontece
