class_name MediaFlow
extends RefCounted
## Fluxo de GIF e vídeo no editor: abrir, preparar para edição sozinho (separar,
## cortar em peças e criar as chaves), ajustar à mão e guardar como modelo.

var ed: Control # o editor
var to_models := false # o arquivo foi aberto só para tirar modelos dele
var _box: VideoBox
var _source := "" # última peça preparada


func _init(editor: Control) -> void:
	ed = editor


# ---------- vídeo ----------
func open_video(name: String, source: Variant) -> void:
	if ed._busy():
		return
	_box = VideoBox.new(Limits.clean_name(name.get_file(), "vídeo"))
	ed._menu_box = _box
	_box.cancelled.connect(ed._close_menu)
	_box.chosen.connect(func(cut): ed._close_menu(); _read_video(name, source, cut))
	ed.add_child(_box)


func _read_video(name: String, source: Variant, cut: Dictionary) -> void:
	var step: Callable = ed._open_progress("Lendo o vídeo...")
	await ed.get_tree().process_frame
	var res := await VideoImport.read(ed.project, ed.project_dir, source, cut, step)
	ed._close_progress()
	ed.add_frames(name, res, "vídeo")


# ---------- preparar sozinho ----------
func auto_prepare(id: String) -> void:
	if ed._busy() or not ed.project.pieces.has(id):
		return
	var project: AnimProject = ed.project
	var dir: String = ed.project_dir
	var p: Piece = project.pieces[id]
	if project.is_piece_locked(id):
		ed.status.text = "Camada travada"
		return
	ed._set_mode(Stage.Mode.MOVE)
	var files := p.images().duplicate()
	var step: Callable = ed._open_progress("Procurando a personagem...")
	await ed.get_tree().process_frame
	var s := SceneSplit.new()
	var ok := await s.start(files.size(), Vector2i(p.size), func(i: int) -> Image: return ProjectIO.load_image(dir, files[i]), step)
	if not ok:
		ed._close_progress()
		ed.status.text = "Cancelado"
		return
	ed.progress_box.say("Recortando...")
	ed.history.begin(project, "Separar personagem e cenário")
	var res := await SceneBuild.build(project, dir, id, s, true, step)
	if res.has("error"):
		ed._close_progress()
		ed._rollback()
		ed.status.text = res["error"]
		return
	ed._commit()
	ed._after_restore()
	ed._after_pieces(id)
	await _animate(id, null, -1)


## Corta em peças e segue pelos quadros. Fica como uma etapa própria no desfazer.
func animate(id: String, base: BaseShape, image: int) -> void:
	ed._open_progress("")
	await _animate(id, base, image)


func _animate(id: String, base: BaseShape, image: int) -> void:
	var project: AnimProject = ed.project
	var clip: AnimClip = ed.stage.clip
	var p: Piece = project.pieces[id]
	ed.progress_box.say("Criando as peças e as chaves...")
	await ed.get_tree().process_frame
	ed.history.begin(project, "Peças e chaves automáticas")
	var res: Dictionary
	if p.frames.size() > 1:
		res = await AutoAnimate.run(project, ed.project_dir, clip, id, ed.progress_box.step, base, image)
	else:
		res = AutoAnimate.still(project, ed.project_dir, id)
	ed._close_progress()
	if res.has("error"):
		ed._rollback()
		ed._after_pieces(id)
		ed.status.text = res["error"]
		if res["error"] != "Cancelado":
			ed._menu("Separei a personagem, mas não consegui dividir em peças: %s\n\nEla continua pronta para usar quadro a quadro ou distorcer." % res["error"], [
				["Distorcer a personagem", func(): ed._close_menu(); ed.toggle_distort()],
				["Conferir as juntas e tentar de novo", func(): ed._close_menu(); check_joints(id)],
				["Pronto", ed._close_menu]])
		return
	ed._commit()
	ed._after_restore()
	ed._after_pieces(res["id"])
	_source = id
	var said := "%d peças" % res["count"]
	if res.has("keys"):
		said += " e %d chaves. Semelhança com o original: %d%%." % [res["keys"], roundi(res["quality"] * 100.0)]
	ed.status.text = "Pronto para editar: " + said
	_finished(res["id"], id, said, res.has("keys"))


func _finished(root: String, source: String, said: String, moving: bool) -> void:
	if to_models:
		to_models = false
		save_menu(root)
		return
	var items := [["Ficou bom, começar a editar", ed._close_menu],
		["Guardar como modelo", func(): ed._close_menu(); save_menu(root)],
		["Conferir as juntas e refazer", func(): ed._close_menu(); redo_joints(source)],
		["Corrigir o recorte do cenário", func(): ed._close_menu(); redo_split(source)]]
	if moving:
		items.append(["Ficar com o original, quadro a quadro", func(): ed._close_menu(); ed._undo()])
	var tip := "\n\nPara acertar uma parte: pare no quadro, gire a peça e toque em \"Seguir de novo daqui\" (aba Peças)." if moving else ""
	ed._menu(said + tip, items)


# ---------- ajuste manual ----------
## Volta ao recorte e mostra as juntas para corrigir.
func redo_joints(source: String) -> void:
	ed._undo()
	check_joints(source)


func check_joints(source: String) -> void:
	if ed.project.pieces.has(source):
		ed._select_piece(source)
		ed._long_task("Lendo a silhueta...", ed._body_base.bind(source))


func redo_split(source: String) -> void:
	ed._undo()
	ed._undo()
	if ed.project.pieces.has(source):
		ed._select_piece(source)
		ed.open_split()


## A peça com os quadros de onde esta personagem saiu, ou "".
func origin_of(id: String) -> String:
	var project: AnimProject = ed.project
	if not project.pieces.has(id):
		return ""
	for k in AnimApply.family(project, id):
		var o := (project.pieces[k] as Piece).origin
		if o != "" and project.pieces.has(o) and (project.pieces[o] as Piece).frames.size() > 1:
			return o
	return ""


## Depois de acertar a pose deste quadro: refaz as chaves daqui para a frente.
func follow_again() -> void:
	if ed._busy():
		return
	var project: AnimProject = ed.project
	var clip: AnimClip = ed.stage.clip
	var o := origin_of(ed.stage.selected)
	if o == "":
		ed.status.text = "Escolha uma peça de personagem criada de um GIF ou vídeo"
		return
	var root := ""
	for k in AnimApply.family(project, ed.stage.selected):
		if (project.pieces[k] as Piece).origin == o:
			root = k
	if CopyOps.locked(project, LayerOps.tree(project, root)):
		ed.status.text = "Há peças em camada travada"
		return
	var frame := int(ed.stage.frame)
	var step: Callable = ed._open_progress("Seguindo de novo...")
	await ed.get_tree().process_frame
	ed.history.begin(project, "Seguir de novo daqui")
	var res := await AutoAnimate.follow(project, ed.project_dir, clip, root, o, frame, step)
	ed._close_progress()
	if res.has("error"):
		ed._rollback()
		ed.status.text = res["error"]
		return
	ed._commit()
	ed._after_restore()
	ed.status.text = "Chaves refeitas do quadro %d em diante" % frame


## Mostra ou esconde o original, transparente por cima, para comparar.
func toggle_origin() -> void:
	var o := origin_of(ed.stage.selected)
	if o == "":
		ed.status.text = "Escolha uma peça de personagem criada de um GIF ou vídeo"
		return
	ed._edit("Comparar com o original", func():
		var p: Piece = ed.project.pieces[o]
		p.visible = not p.visible
		p.opacity = 0.5 if p.visible else 1.0)
	ed._after_restore()
	ed.status.text = "Original por cima, transparente" if (ed.project.pieces[o] as Piece).visible else "Original escondido"


# ---------- meus modelos ----------
func _scene_piece() -> String:
	var project: AnimProject = ed.project
	for l in project.layers:
		if l.name == SceneBuild.LAYER:
			var ids := project.layer_pieces(l.id)
			if not ids.is_empty():
				return ids[0]
	return ""


func save_menu(id: String) -> void:
	var items := [["A personagem ou peça inteira", func(): ask_name(id, false)]]
	if ed.stage.selected != "" and ed.project.pieces.has(ed.stage.selected) and LayerOps.tree(ed.project, id).size() > 1:
		items.append(["Só a parte escolhida: " + (ed.project.pieces[ed.stage.selected] as Piece).name, func(): ask_name(ed.stage.selected, true)])
	var scene := _scene_piece()
	if scene != "" and scene != id:
		items.append(["O cenário", func(): ask_name(scene, false)])
	items.append(["Fechar", ed._close_menu])
	ed._menu("O que você quer guardar em \"Meus modelos\"?", items)


func ask_name(id: String, alone: bool) -> void:
	var line := LineEdit.new()
	ed._menu("Nome do modelo", [
		["Guardar", func(): _save(id, alone, line.text)],
		["Cancelar", ed._close_menu]])
	line.text = (ed.project.pieces[id] as Piece).name
	line.max_length = Limits.MAX_NAME
	line.custom_minimum_size.y = 60
	line.select_all_on_focus = true
	var box: Control = ed._menu_box.get_child(0).get_child(0)
	box.add_child(line)
	box.move_child(line, 1)


func _save(id: String, alone: bool, name: String) -> void:
	ed._close_menu()
	var root := id
	if not alone: # a personagem inteira, mesmo com uma parte escolhida
		while ed.project.pieces.has((ed.project.pieces[root] as Piece).parent_id):
			root = (ed.project.pieces[root] as Piece).parent_id
	var err := MyModels.save(ed.project, ed.stage.clip, ed.stage.frame, ed.project_dir, root, alone, name)
	if err != "":
		ed.status.text = err
		return
	save_menu(root)
	ed.status.text = "Guardado em Modelos: " + name


func add_model(id: String) -> void:
	ed.close_models()
	ed.history.begin(ed.project, "Usar meu modelo")
	var res := MyModels.add(ed.project, ed.stage.clip, ed.project_dir, id, ed.panel.active_layer)
	if res.has("error"):
		ed._rollback()
		ed.status.text = res["error"]
		return
	ed._commit()
	ed._after_restore()
	ed._after_pieces(res["id"])


func ask_remove(id: String, name: String) -> void:
	ed.close_models()
	ed._menu("Excluir o modelo \"%s\"? Não dá para desfazer. Os projetos que já usam ele não mudam." % name, [
		["Excluir", func(): ed._close_menu(); MyModels.remove(id); ed.open_models()],
		["Cancelar", func(): ed._close_menu(); ed.open_models()]])
