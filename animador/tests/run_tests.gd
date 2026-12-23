extends SceneTree
## godot --headless --path . --import
## godot --headless --path . --script res://tests/run_tests.gd

var fails := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("FALHOU: ", msg)


func _init() -> void:
	test_track()
	test_rig()
	test_project_validation()
	test_limits()
	test_onion()
	test_spritesheet()
	test_io()
	test_import()
	test_piece_ops()
	test_key_ops()
	test_history()
	test_mesh()
	test_sway()
	test_models()
	test_base()
	test_doc_ops()
	test_piece_attrs()
	test_project_file()
	print("RESULTADO: ", "OK" if fails == 0 else "%d falhas" % fails)
	quit(1 if fails else 0)


func test_track() -> void:
	var t := Track.new()
	check(t.sample(3, 7.0) == 7.0, "curva vazia usa padrão")
	t.set_key(10, 100.0)
	t.set_key(0, 0.0)
	check(is_equal_approx(t.sample(5, 0), 50.0), "linear")
	check(t.sample(-3, 0) == 0.0 and t.sample(99, 0) == 100.0, "extremos")
	t.set_key(10, 200.0, Track.Interp.STEP)
	t.set_key(20, 0.0)
	check(t.sample(15, 0) == 200.0, "step mantém valor")
	check(not t.set_key(5, INF), "rejeita infinito")
	t.remove_key(10)
	check(t.times.size() == 2, "remove chave")


func test_rig() -> void:
	var p := AnimProject.create_default()
	var a := Piece.new(); a.id = "a"; a.pos = Vector2(100, 0)
	var b := Piece.new(); b.id = "b"; b.pos = Vector2(10, 0)
	p.add_piece(a); p.add_piece(b)
	check(p.set_master("b", "a"), "master válido")
	check(not p.set_master("a", "b"), "recusa ciclo")
	check(not p.set_master("a", "a"), "recusa auto-master")
	var rig := Rig.new()
	check(rig.rebuild(p) == "", "rebuild ok")
	var out := {}
	var clip: AnimClip = p.clips[0]
	clip.set_key("a", "r", 0, PI / 2)
	rig.solve(p, clip, 0, out)
	var gb: Vector2 = (out["b"] as Transform2D).origin
	check(gb.distance_to(Vector2(100, 10)) < 0.01, "slave segue rotação do master %s" % gb)
	b.inherit_rotation = false
	rig.solve(p, clip, 0, out)
	check((out["b"] as Transform2D).get_rotation() == 0.0, "sem herdar rotação")


func test_project_validation() -> void:
	var p := AnimProject.create_default()
	var a := Piece.new(); a.id = "a"
	p.add_piece(a)
	p.clips[0].set_key("a", "x", 3, 42.0)
	var round := AnimProject.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))
	check(round["error"] == "" and round["project"].pieces.has("a"), "ida e volta")
	check(round["project"].clips[0].track("a", "x").sample(3, 0) == 42.0, "keyframe preservado")
	var bad := p.to_dict()
	bad["pieces"][0]["image"] = "../../etc/passwd"
	check(AnimProject.from_dict(bad)["project"] == null, "recusa caminho de imagem malicioso")
	bad = p.to_dict()
	bad["pieces"][0]["parent"] = "a"
	check(AnimProject.from_dict(bad)["project"] == null, "recusa ciclo no arquivo")
	check(AnimProject.from_dict("lixo")["project"] == null, "recusa tipo errado")
	bad = p.to_dict()
	bad["clips"][0]["tracks"]["a"]["x"] = {"t": [5, 2], "v": [1, 2], "m": [0, 0]}
	check(AnimProject.from_dict(bad)["project"] == null, "recusa tempos fora de ordem")
	var la := p.layers[0]
	var l2 := p.add_layer("L2")
	la.collision_group = 1; l2.collision_group = 1
	check(p.can_collide(la.id, l2.id), "mesmo grupo colide")
	l2.collision_group = 2
	check(not p.can_collide(la.id, l2.id), "grupos diferentes não colidem")


func test_limits() -> void:
	check(Limits.valid_id("p_1") and not Limits.valid_id("../x") and not Limits.valid_id(""), "ids")
	check(Limits.safe_dir_name("../../x y") == "______x_y", "nome de pasta seguro")
	check(Limits.valid_image_path("images/a.png") and not Limits.valid_image_path("images/../a.png") and not Limits.valid_image_path("/etc/a.png"), "caminhos de imagem")


func test_onion() -> void:
	var g := OnionSkin.ghosts(0, 2, 1, 10, true)
	check(g.size() == 3 and g[0]["frame"] == 9, "onion com loop")
	check(OnionSkin.ghosts(0, 2, 1, 10, false).size() == 1, "onion sem loop")


func test_spritesheet() -> void:
	check(FrameExporter.sheet_grid(5, Vector2i(8, 8)) == Vector2i(3, 2), "folha 3x2")
	check(FrameExporter.sheet_grid(1, Vector2i(1280, 720)) == Vector2i(1, 1), "folha de um frame")
	check(FrameExporter.sheet_grid(3600, Vector2i(1280, 720)) == Vector2i.ZERO, "recusa folha gigante")
	for n in range(1, 60):
		var g := FrameExporter.sheet_grid(n, Vector2i(320, 180))
		check(g.x * g.y >= n and g.x * (g.y - 1) < n, "cabem %d frames sem linha vazia" % n)
	check(FrameExporter.free_path("user://", "nao_existe.zip") == "user://nao_existe.zip", "nome livre")
	_tmp("dup.zip", PackedByteArray([1]))
	check(FrameExporter.free_path("user://", "tmp_dup.zip") == "user://tmp_dup (2).zip", "não sobrescreve")


func test_io() -> void:
	var p := AnimProject.create_default()
	var a := Piece.new(); a.id = "a"
	p.add_piece(a)
	check(ProjectIO.save(p, "teste_unit") == OK, "salvar")
	var r := ProjectIO.load_project("teste_unit")
	check(r["project"] != null and r["project"].pieces.has("a"), "carregar")


func _tmp(name: String, bytes: PackedByteArray) -> String:
	var path := "user://tmp_" + name
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	return path


func test_import() -> void:
	var img := Image.create(64, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color.RED)
	var png := img.save_png_to_buffer()
	var jpg := img.save_jpg_to_buffer()
	var webp := img.save_webp_to_buffer(true)
	for pair in [["png", png], ["jpg", jpg], ["webp", webp]]:
		var inf := ImageSniffer.inspect(pair[1])
		check(inf.get("format") == pair[0] and inf["w"] == 64 and inf["h"] == 32, "sniff " + pair[0] + " " + str(inf))
	var r := ProjectIO.import_image("teste_unit", _tmp("a.png", png), "pa")
	check(r.get("size") == Vector2i(64, 32), "importa png")
	check(ProjectIO.load_texture("teste_unit", r["path"]) != null, "carrega textura importada")
	# extensão mentirosa, mas conteúdo válido: aceita pelo conteúdo
	check(not ProjectIO.import_image("teste_unit", _tmp("b.jpg", png), "pb").is_empty(), "png com extensão jpg")
	# não é imagem
	check(ProjectIO.import_image("teste_unit", _tmp("c.png", "#!/bin/sh\nrm -rf".to_utf8_buffer()), "pc").is_empty(), "recusa não-imagem")
	check(ProjectIO.import_image("teste_unit", _tmp("d.txt", png), "pd").is_empty(), "recusa extensão")
	check(ProjectIO.import_image("teste_unit", _tmp("e.png", png), "../x").is_empty(), "recusa id malicioso")
	check(ProjectIO.import_image("teste_unit", "user://nao_existe.png", "pe").is_empty(), "arquivo inexistente")
	# bomba: cabeçalho PNG declarando 60000x60000
	var bomb := png.duplicate()
	for i in 4:
		bomb[16 + i] = [0, 0, 0xEA, 0x60][i]
		bomb[20 + i] = [0, 0, 0xEA, 0x60][i]
	check(ImageSniffer.inspect(bomb).is_empty(), "recusa dimensões enormes no cabeçalho")
	check(ProjectIO.import_image("teste_unit", _tmp("f.png", bomb), "pf").is_empty(), "recusa bomba")
	check(ImageSniffer.inspect(png.slice(0, 10)).is_empty() and ImageSniffer.inspect(PackedByteArray()).is_empty(), "arquivo truncado/vazio")
	# redução de imagem grande
	var big := Image.create(3000, 1000, false, Image.FORMAT_RGBA8)
	var rb := ProjectIO.import_image("teste_unit", _tmp("g.png", big.save_png_to_buffer()), "pg")
	check(rb.get("size") == Vector2i(2048, 683), "reduz para 2048: " + str(rb.get("size")))


func _gpt(p: AnimProject, clip: AnimClip, id: String, frame: float, img_point: Vector2) -> Vector2:
	var rig := Rig.new()
	rig.rebuild(p)
	var out := {}
	rig.solve(p, clip, frame, out)
	return (out[id] as Transform2D) * (img_point - (p.pieces[id] as Piece).pivot)


func test_piece_ops() -> void:
	# --- âncora: a imagem não pode se mover ---
	var p := AnimProject.create_default()
	var a := Piece.new(); a.id = "a"; a.size = Vector2(100, 60); a.pivot = Vector2(50, 30); a.pos = Vector2(200, 100)
	a.rot = 0.3; a.scl = Vector2(1.5, 0.8)
	p.add_piece(a)
	var clip: AnimClip = p.clips[0]
	clip.set_key("a", "r", 0, 0.3)
	clip.set_key("a", "r", 10, 1.2)
	clip.set_key("a", "x", 10, 250.0)
	var q := Vector2(80, 10)
	var before0 := _gpt(p, clip, "a", 0, q)
	var before10 := _gpt(p, clip, "a", 10, q)
	check(PieceOps.move_pivot(p, "a", Vector2(10, 5)), "move_pivot")
	check(a.pivot == Vector2(10, 5), "novo pivô")
	check(_gpt(p, clip, "a", 0, q).distance_to(before0) < 0.01, "imagem imóvel no frame 0")
	check(_gpt(p, clip, "a", 10, q).distance_to(before10) < 0.01, "imagem imóvel no frame 10 (rot animada)")
	PieceOps.move_pivot(p, "a", Vector2(-50, 999))
	check(a.pivot == Vector2(0, 60), "pivô limitado à imagem")

	# --- corte ---
	var p2 := AnimProject.create_default()
	var s := Piece.new(); s.id = "s"; s.size = Vector2(40, 40); s.pivot = Vector2(20, 20); s.pos = Vector2(300, 200); s.rot = 0.7
	var im := Image.create(40, 40, false, Image.FORMAT_RGBA8)
	im.fill(Color(0, 0, 1, 1))
	im.fill_rect(Rect2i(0, 0, 40, 40), Color(0, 0, 1, 1))
	s.image = "images/s.png"
	p2.add_piece(s)
	ProjectIO.save_image("teste_unit", "images/s.png", im)
	var res := PieceOps.cut(p2, "teste_unit", "s", Rect2i(10, 10, 20, 15), true)
	check(res.has("id"), "corte ok " + str(res))
	var np: Piece = p2.pieces[res["id"]]
	check(np.parent_id == "s" and np.size == Vector2(20, 15), "recorte é slave com tamanho certo")
	var rect_center := Vector2(20, 17.5) # centro da região na imagem original
	var orig_pt := _gpt(p2, p2.clips[0], "s", 0, rect_center)
	var new_pt := _gpt(p2, p2.clips[0], np.id, 0, np.size * 0.5)
	check(orig_pt.distance_to(new_pt) < 0.01, "recorte fica no mesmo lugar")
	var after := ProjectIO.load_image("teste_unit", "images/s.png")
	check(after.get_pixel(15, 15).a == 0.0 and after.get_pixel(2, 2).a == 1.0, "região removida do original")
	check(ProjectIO.load_image("teste_unit", np.image) != null, "imagem do recorte gravada")
	# copiar não apaga
	var c := PieceOps.cut(p2, "teste_unit", "s", Rect2i(0, 0, 5, 5), false)
	check(c.has("id") and ProjectIO.load_image("teste_unit", "images/s.png").get_pixel(2, 2).a == 1.0, "copiar mantém original")
	# região transparente / fora / pequena / sem imagem
	check(PieceOps.cut(p2, "teste_unit", "s", Rect2i(12, 12, 10, 10), true).has("error"), "região vazia recusada")
	check(PieceOps.cut(p2, "teste_unit", "s", Rect2i(100, 100, 10, 10), true).has("error"), "fora da imagem recusada")
	check(PieceOps.cut(p2, "teste_unit", "s", Rect2i(0, 0, 1, 1), true).has("error"), "seleção pequena recusada")
	check(PieceOps.cut(p, "teste_unit", "a", Rect2i(0, 0, 10, 10), true).has("error"), "peça sem imagem recusada")
	# corte parcialmente transparente é aparado
	var im2 := Image.create(40, 40, false, Image.FORMAT_RGBA8)
	im2.fill_rect(Rect2i(20, 20, 4, 6), Color.RED)
	ProjectIO.save_image("teste_unit", "images/s.png", im2)
	var t := PieceOps.cut(p2, "teste_unit", "s", Rect2i(0, 0, 40, 40), false)
	check(t.has("id") and (p2.pieces[t["id"]] as Piece).size == Vector2(4, 6), "recorte aparado às bordas opacas")
	var tp: Piece = p2.pieces[t["id"]]
	check(_gpt(p2, p2.clips[0], "s", 0, Vector2(22, 23)).distance_to(_gpt(p2, p2.clips[0], tp.id, 0, tp.size * 0.5)) < 0.01, "aparado continua no lugar")


func _clip_with_keys() -> Array:
	var p := AnimProject.create_default()
	var a := Piece.new(); a.id = "a"; a.pos = Vector2(5, 6)
	var b := Piece.new(); b.id = "b"
	p.add_piece(a); p.add_piece(b)
	var c: AnimClip = p.clips[0]
	c.length = 20
	c.set_key("a", "x", 2, 10.0); c.set_key("a", "y", 2, 20.0); c.set_key("a", "x", 6, 30.0)
	c.set_key("b", "x", 4, 1.0)
	return [p, c]


func test_key_ops() -> void:
	var t := Track.new()
	t.set_key(0, 0.0, Track.Interp.EASE_IN); t.set_key(10, 100.0)
	check(is_equal_approx(t.sample(5, 0), 25.0), "ease in")
	t.modes[0] = Track.Interp.EASE_OUT
	check(is_equal_approx(t.sample(5, 0), 75.0), "ease out")
	check(Track.from_dict({"t": [0], "v": [1], "m": [99]}).modes[0] == Track.Interp.EASE_OUT, "modo limitado")

	var pc := _clip_with_keys()
	var p: AnimProject = pc[0]
	var c: AnimClip = pc[1]
	check(KeyOps.move_keys(c, [["a", 2]], 3), "move chaves")
	check(c.track("a", "x").has_key(5) and c.track("a", "y").has_key(5) and not c.track("a", "x").has_key(2), "todas as props moveram")
	check(not KeyOps.move_keys(c, [["a", 5]], 100), "recusa sair do clipe")
	check(c.track("a", "x").has_key(5), "nada mudou após recusa")
	check(KeyOps.move_keys(c, [["a", 5]], 1) and c.track("a", "x").sample(6, 0) == 10.0, "substitui chave existente no destino")
	check(c.track("a", "x").times.size() == 1, "chave substituída some")

	pc = _clip_with_keys(); p = pc[0]; c = pc[1]
	var cb := KeyOps.copy_keys(c, [["a", 2], ["b", 4]])
	check(cb["items"].size() == 3, "copiou 3 valores")
	check(KeyOps.paste_keys(p, c, cb, 10) == 3, "colou")
	check(c.track("a", "x").has_key(10) and c.track("b", "x").has_key(12), "offsets relativos preservados")
	check(KeyOps.paste_keys(p, c, cb, 19) == 2, "o que passa do fim é ignorado")
	p.remove_piece("b")
	check(KeyOps.paste_keys(p, c, cb, 0) == 2, "peça removida é ignorada")

	pc = _clip_with_keys(); p = pc[0]; c = pc[1]
	check(KeyOps.delete_keys(c, [["b", 4]]) == 1 and not c.tracks.has("b"), "apaga e limpa trilhas vazias")
	check(KeyOps.set_mode(c, [["a", 2]], Track.Interp.STEP, "x") == 1 and c.track("a", "x").modes[0] == Track.Interp.STEP and c.track("a", "y").modes[0] == Track.Interp.LINEAR, "modo só da prop pedida")
	check(KeyOps.set_mode(c, [["a", 2]], 77) == 0, "modo inválido")

	pc = _clip_with_keys(); p = pc[0]; c = pc[1]
	check(KeyOps.insert_frames(c, 3, 2) and c.length == 22 and c.track("a", "x").has_key(8) and c.track("a", "x").has_key(2), "inserir frames")
	check(KeyOps.remove_frames(c, 3, 2) and c.length == 20 and c.track("a", "x").has_key(6), "remover frames")
	check(KeyOps.remove_frames(c, 2, 2) and not c.track("a", "x").has_key(2) and c.track("a", "x").has_key(4), "remover apaga chaves internas")
	check(not KeyOps.remove_frames(c, 0, 99) and not KeyOps.insert_frames(c, 0, Limits.MAX_FRAMES), "limites")

	pc = _clip_with_keys(); p = pc[0]; c = pc[1]
	check(KeyOps.key_pose(p, c, "b", 9) and c.track("b", "sx").sample(9, 0) == 1.0 and c.track("b", "x").has_key(9), "chave de pose")
	check(c.track("b", "x").sample(9, 0) == 1.0, "pose usa valor interpolado")
	check(KeyOps.move_key_value(c, "a", "x", 6, 8, -5.0) and c.track("a", "x").sample(8, 0) == -5.0 and not c.track("a", "x").has_key(6), "mover chave + valor")
	check(not KeyOps.move_key_value(c, "a", "x", 99, 8, 1.0) and not KeyOps.move_key_value(c, "a", "x", 8, 8, NAN), "move_key_value recusa")


func test_history() -> void:
	var p := AnimProject.create_default()
	var h := History.new("teste_unit")
	var a := Piece.new(); a.id = "a"
	h.begin(p, "Adicionar")
	p.add_piece(a)
	check(h.commit(p) and h.can_undo(), "commit")
	h.begin(p, "Nada")
	check(not h.commit(p), "edição sem mudança não gera entrada")
	check(h.undo(p) == "Adicionar" and not p.pieces.has("a"), "desfaz adicionar")
	check(h.can_redo() and h.redo(p) == "Adicionar" and p.pieces.has("a"), "refaz")
	check(h.undo(p) == "Adicionar", "desfaz de novo")
	var b := Piece.new(); b.id = "b"
	h.begin(p, "Outra")
	p.add_piece(b)
	h.commit(p)
	check(not h.can_redo(), "nova ação limpa o refazer")
	check(h.undo(p) == "Outra" and h.undo(p) == "", "pilha esgotada")
	# contador de ids nunca volta
	var n1 := p.new_id("p")
	h.begin(p, "x"); p.add_piece(_mk(n1)); h.commit(p)
	h.undo(p)
	check(p.new_id("p") != n1, "id desfeito não é reutilizado")
	# limite de entradas
	var h2 := History.new("teste_unit")
	for i in History.MAX_ENTRIES + 20:
		h2.begin(p, "e")
		p.name = "n%d" % i
		h2.commit(p)
	var count := 0
	while h2.undo(p) != "":
		count += 1
	check(count == History.MAX_ENTRIES, "limite de %d entradas (%d)" % [History.MAX_ENTRIES, count])
	# corte + desfazer restaura a imagem do original
	var p2 := AnimProject.create_default()
	var s := Piece.new(); s.id = "s"; s.size = Vector2(20, 20); s.pivot = Vector2(10, 10); s.image = "images/hs.png"
	p2.add_piece(s)
	var im := Image.create(20, 20, false, Image.FORMAT_RGBA8); im.fill(Color.RED)
	ProjectIO.save_image("teste_unit", "images/hs.png", im)
	var h3 := History.new("teste_unit")
	h3.begin(p2, "Cortar", ["images/hs.png"])
	var res := PieceOps.cut(p2, "teste_unit", "s", Rect2i(0, 0, 10, 10), true)
	h3.commit(p2)
	check(res.has("id") and ProjectIO.load_image("teste_unit", "images/hs.png").get_pixel(2, 2).a == 0.0, "corte aplicado")
	check(h3.undo(p2) == "Cortar" and p2.pieces.size() == 1, "desfaz corte (peça)")
	check(ProjectIO.load_image("teste_unit", "images/hs.png").get_pixel(2, 2).a == 1.0, "desfaz corte (imagem restaurada)")
	check(h3.redo(p2) == "Cortar" and p2.pieces.size() == 2 and ProjectIO.load_image("teste_unit", "images/hs.png").get_pixel(2, 2).a == 0.0, "refaz corte (imagem recortada de novo)")
	check(ProjectIO.load_texture("teste_unit", (p2.pieces[res["id"]] as Piece).image) != null, "imagem do recorte ainda existe")
	# limpeza de sobras
	ProjectIO.save_image("teste_unit", "images/sobra.png", im)
	check(ProjectIO.cleanup_orphans(p2, "teste_unit") >= 1 and ProjectIO.load_image("teste_unit", "images/sobra.png") == null, "remove imagens órfãs")
	check(ProjectIO.load_image("teste_unit", "images/hs.png") != null, "mantém imagens em uso")


func _mk(id: String) -> Piece:
	var x := Piece.new()
	x.id = id
	return x


func test_mesh() -> void:
	var pr := AnimProject.create_default()
	var p := _mk("a"); p.size = Vector2(100, 200); p.pivot = Vector2(50, 100)
	pr.add_piece(p)
	var clip: AnimClip = pr.clips[0]
	check(not pr.to_dict()["pieces"][0].has("mesh"), "projeto sem malha continua no formato antigo")
	check(MeshOps.set_detail(pr, "a", 10) and p.mesh.cols == 5 and p.mesh.rows == 10, "grade proporcional")
	var n := p.mesh.count()
	check(p.mesh.points(p.size, p.pivot, PackedVector2Array())[n - 1] == Vector2(50, 100), "malha em repouso = retângulo da imagem")
	# partes duras não deformam
	p.mesh.hard[0] = 255
	var w := MeshOps.grab(p, PackedVector2Array(), Vector2(0, 0), 60.0)
	check(w[0] == 0.0 and w[1] > 0.0 and w[n - 1] == 0.0, "duro e fora do raio não se mexem")
	var sh := MeshOps.dragged(PackedVector2Array(), w, Vector2(16, 8))
	check(clip.set_key("a", "m", 0, PackedVector2Array(sh)) and clip.set_key("a", "m", 10, MeshOps.dragged(sh, w, Vector2(16, 8))), "chaves de forma")
	check(not clip.set_key("a", "m", clip.length, sh) and not clip.set_key("a", "m", 2, 3.0), "rejeita chave inválida")
	var bad := sh.duplicate(); bad[3] = Vector2(NAN, 0)
	check(not clip.set_key("a", "m", 3, bad), "rejeita NaN")
	var mid := MeshOps.shape_at(clip, "a", 5)
	check(mid[1].distance_to(sh[1] * 1.5) < 0.2, "forma interpola")
	# operações de chaves
	check(KeyOps.move_keys(clip, [["a", 10]], 5) and MeshOps.shape_at(clip, "a", 15)[1].distance_to(sh[1] * 2) < 0.2, "mover chave de forma")
	var cb := KeyOps.copy_keys(clip, [["a", 15]])
	check(KeyOps.paste_keys(pr, clip, cb, 20) == 1, "colar forma")
	KeyOps.insert_frames(clip, 5, 2)
	KeyOps.remove_frames(clip, 0, 1)
	var t := clip.track("a", "m") as DeformTrack
	check(t.shapes.size() == t.times.size() and t.times == PackedInt32Array([16, 21]), "formas alinhadas ao inserir/remover frames")
	# salvar e abrir
	var res := AnimProject.from_dict(JSON.parse_string(JSON.stringify(pr.to_dict())))
	check(res["error"] == "" and JSON.stringify(res["project"].to_dict()) == JSON.stringify(pr.to_dict()), "ida e volta em JSON")
	# muda a resolução preservando
	MeshOps.set_detail(pr, "a", 16)
	check(MeshOps.shape_at(clip, "a", 16).size() == p.mesh.count() and p.mesh.hard[0] == 255, "trocar resolução preserva")
	check(KeyOps.paste_keys(pr, clip, cb, 25) == 0, "não cola forma de outra malha")
	# arquivos adulterados
	for f in [func(d): d["pieces"][0].erase("mesh"), func(d): d["pieces"][0]["mesh"]["c"] = 9999, func(d): d["pieces"][0]["mesh"]["h"] = "AAAA",
			func(d): d["clips"][0]["tracks"]["a"]["m"]["s"][0] = "AAAAAA==", func(d): d["clips"][0]["tracks"]["a"]["m"]["s"].pop_back(),
			func(d): d["clips"][0]["tracks"]["a"]["m"]["t"][1] = 1]:
		var d: Dictionary = JSON.parse_string(JSON.stringify(pr.to_dict()))
		f.call(d)
		check(AnimProject.from_dict(d)["project"] == null, "malha adulterada é recusada")
	MeshOps.remove(pr, "a")
	check(p.mesh == null and not clip.tracks.has("a"), "desligar malha remove as formas")


func test_sway() -> void:
	var pr := AnimProject.create_default()
	var p := _mk("a"); p.size = Vector2(100, 100); p.pivot = Vector2(50, 0)
	pr.add_piece(p)
	MeshOps.set_detail(pr, "a", 10)
	for i in range(p.mesh.count() - 11, p.mesh.count()):
		p.mesh.hard[i] = 0
	var last := p.mesh.count() - 1
	for fps in [30, 60, 144]:
		var s := SwaySim.new()
		var peak := 0.0
		for k in fps * 4: # anda rápido 0,2 s e para
			var x := minf(k / float(fps), 0.2) * 1000.0
			s.update(pr, pr.clips[0], 0, {"a": Transform2D(0, Vector2(x, 0))}, 1.0 / fps)
			peak = maxf(peak, absf(s.points["a"][last].x - 50.0))
			check(s.points["a"][0] == Vector2(-50, 0), "vértice normal não balança")
			if fails > 5: return
		check(peak > 10.0 and peak <= 30.01, "ponta mole balança dentro do limite (%d FPS: %.1f)" % [fps, peak])
		check(s.points["a"][last].distance_to(Vector2(50, 100)) < 0.5, "balanço para sozinho (%d FPS)" % fps)
	pr.physics.sway = 0.0
	var off := SwaySim.new()
	off.update(pr, pr.clips[0], 0, {"a": Transform2D.IDENTITY}, 0.016)
	check(off.points.is_empty(), "balanço desligado")
	pr.physics.sway = 1.0
	p.mesh.hard.fill(0)
	var many := AnimProject.create_default()
	var pose := {}
	for i in 12:
		var q := _mk("q%d" % i); q.size = Vector2(300, 300)
		many.add_piece(q)
		MeshOps.set_detail(many, q.id, 10)
		q.mesh.hard.fill(0)
	var sim := SwaySim.new()
	var t0 := Time.get_ticks_usec()
	for k in 60:
		for id in many.pieces: pose[id] = Transform2D(0, Vector2(k * 5, 0))
		sim.update(many, many.clips[0], 0, pose, 1.0 / 60)
	print("  balanço, 12 peças todas moles: %.2f ms por quadro (neste computador)" % ((Time.get_ticks_usec() - t0) / 60000.0))


func test_models() -> void:
	var models := ModelLibrary.list()
	check(models.size() == 60, "60 modelos")
	for m in models:
		check(ModelLibrary.thumb(m["id"]) != null, "miniatura " + m["id"])
		var pr := AnimProject.create_default()
		var res := ModelLibrary.add(pr, "teste_modelos", m["id"], pr.layers[0].id)
		check(res.has("id") and pr.pieces.size() == ModelLibrary.parts(m).size(), "adiciona " + m["id"])
		var out := {}
		var rig := Rig.new()
		rig.rebuild(pr)
		rig.solve(pr, pr.clips[0], 0, out)
		var r := Rect2()
		for id in pr.pieces:
			var p: Piece = pr.pieces[id]
			var img := ProjectIO.load_image("teste_modelos", p.image)
			check(img != null and Vector2(img.get_size()) == p.size, "imagem de " + p.name)
			check((p.parent_id == "") == (id == res["id"]) or m["id"] in ["p2_extra", "masc_andando"], "só a raiz fica sem master")
			var used := Rect2(-p.pivot, p.size)
			var b: Rect2 = (out[id] as Transform2D) * used
			r = b if r.size == Vector2.ZERO else r.merge(b)
		check(Rect2(Vector2.ZERO, Vector2(pr.canvas)).grow(12).encloses(r) or (m["id"] as String).ends_with("_arremesso"), "%s cabe na folha %s" % [m["id"], r])
		check(AnimProject.from_dict(JSON.parse_string(JSON.stringify(pr.to_dict())))["error"] == "", "modelo salva e abre")
	for l in Lessons.LIST:
		var id: String = l["id"]
		var m := ModelLibrary.find(id)
		var pr := AnimProject.create_default()
		ModelLibrary.add(pr, "teste_modelos", id, pr.layers[0].id)
		var c := pr.clips[0]
		check(c.fps == 24 and c.length == int(m["length"]), id + ": folha vazia adota FPS e duração")
		if id != "nica_arremesso":
			check(Rect2(Vector2.ZERO, Vector2(pr.canvas)).grow(2).encloses(DocOps.content_rect(pr)), id + " cabe na folha do começo ao fim")
		var pt: Dictionary = l["practice"]
		var t: Track = null
		for pid in pr.pieces:
			if (pr.pieces[pid] as Piece).name == pt["part"]: t = c.track(pid, "r")
		check(t != null and t.has_key(pt["frame"]) and t.sample(pt["frame"], 0.0) * pt["dir"] >= pt["min"], id + ": prática tem solução")
		check(pt["flat"].all(func(f): return t.has_key(f)) and pt["frame"] in pt["flat"], id + ": frames da prática existem")
		check(l["poses"].all(func(q): return q[0] < c.length), id + ": poses dentro da animação")
	var slow := AnimProject.create_default()
	slow.add_piece(_mk("ja"))
	ModelLibrary.add(slow, "teste_modelos", "nica_queda", slow.layers[0].id)
	check(slow.clips[0].fps == 12 and slow.clips[0].length == 30, "projeto em uso mantém o FPS e a animação mantém o tempo")
	var full := AnimProject.create_default()
	for i in Limits.MAX_PIECES - 5: full.add_piece(_mk("z%d" % i))
	check(ModelLibrary.add(full, "teste_modelos", "azul_d", full.layers[0].id).has("error") and full.pieces.size() == Limits.MAX_PIECES - 5, "respeita o limite de peças")
	check(ModelLibrary.add(full, "teste_modelos", "../x", full.layers[0].id).has("error"), "modelo inexistente")


## Folha com todas as peças de um modelo separadas, na ordem dada.
func _sheet(id: String, order: Array) -> Image:
	var out := Image.create_empty(2000, 1200, false, Image.FORMAT_RGBA8)
	var at := Vector2i(10, 10)
	for k in order:
		var im := (load("res://models/%s/%s.png" % [id, k]) as Texture2D).get_image()
		im.decompress()
		im.convert(Image.FORMAT_RGBA8)
		if at.x + im.get_width() > 1990: at = Vector2i(10, at.y + 390)
		out.blit_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), at)
		at.x += im.get_width() + 12
	return out


func _rest(pr: AnimProject) -> Dictionary:
	var rig := Rig.new()
	check(rig.rebuild(pr) == "", "hierarquia sem ciclo")
	var pose := {}
	rig.solve(pr, null, 0, pose)
	return pose


## Distância exata até a base (0 = dentro). A grade do AutoRig é só aproximada.
func _dist_out(b: BaseShape, q: Vector2) -> float:
	var d := INF
	var inside := false
	for p in b.polys:
		if Geometry2D.is_point_in_polygon(q, p): inside = not inside
		for i in p.size():
			d = minf(d, q.distance_to(Geometry2D.get_closest_point_to_segment(q, p[i - 1], p[i])))
	return 0.0 if inside else d


## Fração do contorno das peças que passa da base por mais de 0,75.
func _outside(pr: AnimProject, dir: String) -> float:
	var pose := _rest(pr)
	var n := 0
	var bad := 0
	var worst := 0.0
	for id in pr.pieces:
		var p: Piece = pr.pieces[id]
		var s := AutoRig.shape_of(ProjectIO.load_image(dir, p.image))
		for v in s.edge:
			var d := _dist_out(pr.base, (pose[id] as Transform2D) * (v - p.pivot))
			worst = maxf(worst, d)
			n += 1
			if d > 0.75: bad += 1
	print("  %s: %d de %d pontos fora, pior %.2f" % [dir, bad, n, worst])
	return float(bad) / n


func test_base() -> void:
	for q in [["Cabeça", "cabeca"], ["braco_e", "be"], ["Antebraço D", "ad"], ["coxa esquerda", "ce"], ["perna-dir", "pd"], ["left arm", "be"], ["Braço", ""], ["Chapéu", ""], ["Tronco", "tronco"]]:
		check(AutoRig.guess_slot(q[0]) == q[1], "parte do corpo de " + q[0])
	var pr := AnimProject.create_default()
	var b := BaseShape.from_dict(ModelLibrary.bases()[0]["base"])
	check(b != null and BaseShape.from_dict(ModelLibrary.bases()[1]["base"]) != null, "silhuetas prontas válidas")
	b.fit_to(Rect2(20, 20, 1240, 680))
	pr.base = b
	check(Rect2(19, 19, 1242, 682).encloses(b.rect()), "base cabe na folha")
	# folha de peças fora de ordem: braços e pernas em pares, como a pessoa desenha
	var found := AutoRig.split(_sheet("forte_d", ["cabeca", "tronco", "be", "ae", "quadril", "bd", "ad", "ce", "pe", "cd", "pd"]))
	check(found.size() == 11, "separa as 11 peças")
	var slots := AutoRig.classify(found.map(func(q): return AutoRig.shape_of(q["image"])), b, AutoRig.measure(b))
	check(slots.size() == 11 and not slots.has("") and BaseShape.SLOTS.keys().all(func(k): return slots.has(k)), "reconhece cada parte uma vez")
	var parts := {}
	for i in found.size():
		var p := AutoRig._new_piece(pr, slots[i], pr.layers[0].id)
		p.image = "images/%s.png" % p.id
		p.size = Vector2(found[i]["image"].get_size())
		ProjectIO.save_image("teste_base", p.image, found[i]["image"])
		parts[slots[i]] = {"id": p.id, "image": found[i]["image"]}
	var t0 := Time.get_ticks_msec()
	var res := AutoRig.assemble(pr, "teste_base", b, parts, true)
	print("  montagem automática: %d ms, %.1f%% dentro, %.1f%% preenchida" % [Time.get_ticks_msec() - t0, res["inside"] * 100, res["filled"] * 100])
	check(res["inside"] > 0.98 and res["filled"] > 0.93, "montagem segue a silhueta")
	check(_outside(pr, "teste_base") < 0.01, "peças montadas ficam dentro da base")
	for k in parts:
		var p: Piece = pr.pieces[parts[k]["id"]]
		var up: String = BaseShape.SLOTS[k][1]
		check(p.parent_id == (parts[up]["id"] if up != "" else ""), "rig: %s presa certo" % k)
		check(Rect2(Vector2.ZERO, p.size).grow(0.01).has_point(p.pivot), "âncora dentro de %s: %s em %s" % [k, p.pivot, p.size])
	check(AnimProject.from_dict(JSON.parse_string(JSON.stringify(pr.to_dict())))["project"].base.polys.size() == b.polys.size(), "base salva e abre")
	# peças criadas da silhueta
	var auto := AnimProject.create_default()
	auto.base = b
	check(AutoRig.make(auto, "teste_base2", b, "l1").get("count") == 11, "cria 11 peças da base")
	check(_outside(auto, "teste_base2") < 0.01, "peças criadas ficam dentro da base")
	var arm := ""
	for id in auto.pieces:
		if auto.pieces[id].slot == "be": arm = id
	auto.clips[0].set_key(arm, "r", 5, 0.7)
	auto.clips[0].set_key(arm, "x", 5, auto.pieces[arm].pos.x + 9.0)
	var w0: float = b.rect().size.y
	BaseOps.push(b, b.joints["head"], Vector2(0, -15), 90)
	BaseOps.simplify(b)
	check(b.rect().size.y > w0 + 8, "puxar muda a forma")
	b.joints["sh_e"] += Vector2(6, 0)
	AutoRig.make(auto, "teste_base2", b, "l1")
	check(auto.pieces.size() == 11 and auto.pieces.has(arm), "atualizar reaproveita as peças")
	check(is_equal_approx(auto.clips[0].track(arm, "r").sample(5, 0), 0.7) and absf(auto.clips[0].track(arm, "x").sample(5, 0) - auto.pieces[arm].pos.x - 9.0) < 0.01, "animação continua")
	check(_outside(auto, "teste_base2") < 0.01, "peças seguem a base editada")
	# pincéis
	var sq := BaseShape.new()
	sq.polys = [PackedVector2Array([Vector2(0, 0), Vector2(100, 0), Vector2(100, 100), Vector2(0, 100)])]
	sq.polys[0] = BaseOps._turned(sq.polys[0], false)
	var full := func(): return Array(BaseOps.raster(sq.polys, Rect2(-50, -50, 200, 200), Vector2i(100, 100))).count(255) * 4
	check(absi(full.call() - 10000) < 50, "preenche o quadrado")
	BaseOps.dab(sq, Vector2(50, 50), 20, false)
	check(sq.polys.size() == 2 and absi(full.call() - 8750) < 90, "apagar no meio abre um vão")
	BaseOps.dab(sq, Vector2(50, 50), 25, true)
	check(sq.polys.size() == 1 and absi(full.call() - 10000) < 50, "somar fecha o vão")
	BaseOps.dab(sq, Vector2(50, 50), 500, false)
	check(not sq.polys.is_empty(), "não deixa apagar a base toda")
	# formato e dados inválidos
	var top := auto.base.rect().get_center() / Vector2(auto.canvas)
	DocOps.resize_canvas(auto, Vector2i(1080, 1920))
	check(_outside(auto, "teste_base2") < 0.01 and top != Vector2.ZERO, "mudar o formato leva a base junto")
	var good := b.to_dict()
	for bad in [null, 3, {}, {"polys": [], "joints": {}}, good.merged({"polys": [[1, 2, 3]]}, true), good.merged({"polys": [[1, 2, 3, 4, "x", 6]]}, true), good.merged({"joints": {"head": [0, 0]}}, true), good.merged({"polys": [range(9000)]}, true)]:
		check(BaseShape.from_dict(bad) == null, "recusa base inválida")
	var dd := auto.to_dict()
	dd["base"] = {"polys": 1}
	check(AnimProject.from_dict(dd)["project"] == null, "projeto com base inválida é recusado")
	# imagem sem transparência: fundo liso sai
	var white := Image.create_empty(200, 200, false, Image.FORMAT_RGB8)
	white.fill(Color.WHITE)
	white.fill_rect(Rect2i(60, 20, 80, 160), Color(0.3, 0.3, 0.3))
	var fromw := BaseOps.from_image(white)
	check(fromw != null and absf(fromw.rect().size.x - 80) < 3, "silhueta de imagem com fundo branco")
	check(BaseOps.from_image(Image.create_empty(50, 50, false, Image.FORMAT_RGBA8)) == null, "imagem vazia é recusada")


func test_project_file() -> void:
	var pr := AnimProject.create_default()
	pr.name = "Ação"
	ModelLibrary.add(pr, "teste_pf", "p2_d", pr.layers[0].id)
	pr.clips[0].set_key(pr.piece_order[0], "x", 3, 50.0)
	var res := ProjectFile.pack(pr, "teste_pf")
	check(res.has("bytes") and (res["name"] as String).ends_with(".animador"), "empacota")
	var bytes: PackedByteArray = res["bytes"]
	ProjectIO.save(AnimProject.create_default(), "teste_pf2")
	ProjectIO.save_image("teste_pf2", "images/velha.png", Image.create(4, 4, false, Image.FORMAT_RGBA8))
	var r := ProjectFile.unpack(bytes, "teste_pf2")
	check(r["project"] != null and JSON.stringify(r["project"].to_dict()) == JSON.stringify(pr.to_dict()), "abre igual: " + r["error"])
	for id in pr.pieces:
		var rel: String = pr.pieces[id].image
		check(ProjectIO.load_image("teste_pf2", rel).get_data() == ProjectIO.load_image("teste_pf", rel).get_data(), "imagem igual")
	check(ProjectIO.load_image("teste_pf2", "images/velha.png") == null, "imagens antigas saem")
	check(JSON.stringify(ProjectIO.load_project("teste_pf2")["project"].to_dict()) == JSON.stringify(pr.to_dict()), "fica salvo")
	# arquivos ruins não tocam no projeto atual
	var big := bytes.duplicate()
	var cd := big.decode_u32(big.size() - 22 + 16)
	big.encode_u32(cd + 24, 0x7fffffff) # tamanho mentiroso
	var bad := [PackedByteArray(), PackedByteArray([1, 2, 3]), bytes.slice(0, bytes.size() / 2), big,
		_zip({"project.json": "{}"}), _zip({"project.json": "lixo"}), _zip({"outra.txt": "x"}),
		_zip({"project.json": JSON.stringify(pr.to_dict()), pr.pieces[pr.piece_order[0]].image: "não é imagem"})]
	for i in bad.size():
		var q := ProjectFile.unpack(bad[i], "teste_pf2")
		check(q["project"] == null and q["error"] != "", "recusa arquivo ruim %d" % i)
	check(ProjectIO.load_project("teste_pf2")["project"].pieces.size() == 12, "projeto atual intacto após recusas")
	var evil := _zip({"project.json": JSON.stringify(AnimProject.create_default().to_dict()), "../../fora.txt": "x"})
	check(ProjectFile.unpack(evil, "teste_pf3")["project"] != null and not FileAccess.file_exists("user://fora.txt"), "não extrai nomes estranhos")
	check(not DirAccess.dir_exists_absolute(ProjectIO.project_dir("teste_pf2_novo")) and not DirAccess.dir_exists_absolute(ProjectIO.project_dir("teste_pf2_antigo")), "sem sobras")


func _zip(files: Dictionary) -> PackedByteArray:
	var z := ZIPPacker.new()
	z.open("user://t_pf.zip")
	for n in files:
		z.start_file(n)
		z.write_file((files[n] as String).to_utf8_buffer())
		z.close_file()
	z.close()
	return FileAccess.get_file_as_bytes("user://t_pf.zip")


func _world(pr: AnimProject, id: String, f: float) -> Transform2D:
	var out := {}
	var rig := Rig.new()
	rig.rebuild(pr)
	rig.solve(pr, pr.clips[0], f, out)
	return out[id]


func _close(a: Transform2D, b: Transform2D) -> bool:
	return a.origin.distance_to(b.origin) < 0.05 and a.x.distance_to(b.x) < 0.001 and a.y.distance_to(b.y) < 0.001


func test_doc_ops() -> void:
	var pr := AnimProject.create_default()
	ModelLibrary.add(pr, "teste_doc", "masc_d", pr.layers[0].id)
	var c := pr.clips[0]
	var root_id: String = pr.piece_order[0]
	c.set_key(root_id, "x", 0, 640.0)
	c.set_key(root_id, "x", 12, 680.0, Track.Interp.EASE)
	var r0 := DocOps.content_rect(pr)
	var w0 := _world(pr, pr.piece_order[2], 6)
	check(DocOps.resize_canvas(pr, Vector2i(1080, 1920), true), "troca o formato")
	var r1 := DocOps.content_rect(pr)
	check(absf(maxf(r1.size.x / 1080.0, r1.size.y / 1920.0) - maxf(r0.size.x / 1280.0, r0.size.y / 720.0)) < 0.01, "ocupa a folha nova na mesma proporção")
	check(Rect2(0, 0, 1080, 1920).grow(1).encloses(r1), "cabe na folha nova")
	check(is_equal_approx(r1.size.aspect(), r0.size.aspect()), "sem distorcer")
	DocOps.resize_canvas(pr, Vector2i(1280, 720), true)
	check(_world(pr, pr.piece_order[2], 6).origin.distance_to(w0.origin) < 0.5, "voltar ao formato antigo devolve o desenho")
	DocOps.resize_canvas(pr, Vector2i(1280, 1720), false)
	check(_world(pr, pr.piece_order[2], 6).origin.distance_to(w0.origin + Vector2(0, 500)) < 0.5, "sem ajustar, só recentra")
	check(not DocOps.resize_canvas(pr, pr.canvas), "mesmo tamanho não muda nada")
	DocOps.resize_canvas(pr, Vector2i(999999, 1))
	check(pr.canvas == Vector2i(Limits.MAX_IMAGE_DIM, DocOps.MIN_SIDE), "tamanho limitado")
	check(DocOps.set_fps(c, 24, true) and c.length == 48 and c.track(root_id, "x").has_key(24) and c.track(root_id, "x").modes[1] == Track.Interp.EASE, "24 FPS mantém a duração")
	check(DocOps.set_fps(c, 12, true) and c.length == 24 and c.track(root_id, "x").has_key(12), "e volta")
	check(DocOps.set_fps(c, 30, false) and c.length == 24 and c.track(root_id, "x").has_key(12), "sem manter a duração as chaves ficam")
	c.length = Limits.MAX_FRAMES
	check(not DocOps.set_fps(c, 60, true) and c.fps == 30, "recusa passar do limite de frames")
	check(DocOps.set_length(c, 6) and c.length == 6 and not c.track(root_id, "x").has_key(12), "encurtar apaga o que sobra")


func test_piece_attrs() -> void:
	var pr := AnimProject.create_default()
	ModelLibrary.add(pr, "teste_attr", "masc_d", pr.layers[0].id)
	var c := pr.clips[0]
	var by := {}
	for id in pr.pieces: by[pr.pieces[id].name] = id
	var arm: String = by["Braço E"]
	c.set_key(by["Tronco"], "r", 0, 0.0)
	c.set_key(by["Tronco"], "r", 10, 1.0)
	c.set_key(arm, "r", 0, 0.1)
	c.set_key(arm, "r", 10, 2.0)
	var w0 := _world(pr, arm, 0)
	var w10 := _world(pr, arm, 10)
	check(PieceOps.reparent(pr, arm, "") and pr.pieces[arm].parent_id == "", "solta do master")
	check(_close(_world(pr, arm, 0), w0) and _close(_world(pr, arm, 10), w10), "não sai do lugar ao soltar")
	check(PieceOps.reparent(pr, arm, by["Cabeça"]) and _close(_world(pr, arm, 0), w0) and _close(_world(pr, arm, 10), w10), "nem ao prender noutra")
	check(not PieceOps.reparent(pr, by["Tronco"], arm) and pr.pieces[by["Tronco"]].parent_id == by["Quadril"], "recusa ciclo")
	var hand := _world(pr, by["Antebraço E"], 10)
	PieceOps.remove(pr, arm, 10)
	check(not pr.pieces.has(arm) and pr.pieces[by["Antebraço E"]].parent_id == by["Cabeça"] and _close(_world(pr, by["Antebraço E"], 10), hand), "excluir passa os filhos adiante sem mexer")
	# opacidade
	var head: Piece = pr.pieces[by["Cabeça"]]
	PieceOps.set_opacity(c, head, 5, 2.0)
	check(head.opacity == 1.0, "opacidade limitada")
	PieceOps.set_opacity(c, head, 5, 0.4)
	check(c.track(head.id, "o") == null and is_equal_approx(PieceOps.opacity(c, head, 20), 0.4), "sem chaves vale para tudo")
	PieceOps.toggle_opacity_key(c, head, 0)
	PieceOps.set_opacity(c, head, 10, 0.8)
	check(is_equal_approx(PieceOps.opacity(c, head, 5), 0.6), "opacidade animada")
	PieceOps.toggle_opacity_key(c, head, 0)
	PieceOps.toggle_opacity_key(c, head, 10)
	check(c.track(head.id, "o") == null and is_equal_approx(head.opacity, 0.8), "tirar as chaves mantém o valor")
	# ordem e cópia
	var ids := pr.layer_pieces(head.layer_id)
	var i := ids.find(head.id)
	check(PieceOps.move_z(pr, head.id, -1) and pr.layer_pieces(head.layer_id).find(head.id) == i - 1, "para trás")
	check(PieceOps.move_z(pr, head.id, 1) and not PieceOps.move_z(pr, pr.layer_pieces(head.layer_id)[-1], 1), "para a frente até o topo")
	c.set_key(head.id, "o", 3, 0.5)
	var dup := PieceOps.copy_piece(pr, "teste_attr", head.id)
	var d: Piece = pr.pieces[dup["id"]]
	check(d.image != head.image and ProjectIO.load_image("teste_attr", d.image) != null and c.track(d.id, "o").has_key(3), "cópia com imagem e chaves próprias")
	var back := AnimProject.from_dict(JSON.parse_string(JSON.stringify(pr.to_dict())))
	check(back["error"] == "" and is_equal_approx(back["project"].pieces[head.id].opacity, 0.8), "opacidade salva e abre")
	# caminhada: exatamente um desenho por frame
	pr = AnimProject.create_default()
	ModelLibrary.add(pr, "teste_attr", "masc_andando", pr.layers[0].id)
	for f in pr.clips[0].length:
		var on := pr.piece_order.filter(func(id): return PieceOps.opacity(pr.clips[0], pr.pieces[id], f) > 0.0)
		check(on == [pr.piece_order[f % 12]], "caminhada: frame %d" % f)
