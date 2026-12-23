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
	var fr: Array[Image] = []
	for i in 5:
		fr.append(Image.create(8, 8, false, Image.FORMAT_RGBA8))
	var s := FrameExporter.build_spritesheet(fr, 3)
	check(s != null and s.get_width() == 24 and s.get_height() == 16, "spritesheet 3x2")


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
