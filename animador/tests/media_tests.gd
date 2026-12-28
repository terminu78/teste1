extends SceneTree
## godot --headless --path . --script res://tests/media_tests.gd
## Peças e chaves automáticas, meus modelos e abrir vídeo. O vídeo só é testado com
## ANIMADOR_VIDEO=<animador_video que saiba "read"> e VIDEO=<arquivo mp4>.

const DIR := "teste_midia"
const SIZE := Vector2i(200, 220)
var fails := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("FALHOU: ", msg)


func _init() -> void:
	await test_auto()
	await test_stuck()
	test_models()
	await test_video()
	print("MIDIA RESULTADO: ", "OK" if fails == 0 else "%d falhas" % fails)
	quit(1 if fails else 0)


static func yes(_v: float) -> bool:
	return true


## Boneco de braços abertos: `a` gira o braço direito inteiro no ombro.
static func figure(a: float, move: float) -> Image:
	var img := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	var o := Vector2(100 + move, 0)
	var sh := o + Vector2(16, 72)
	var el := sh + Vector2(34, 0).rotated(a)
	var parts := [
		[o + Vector2(0, 30), o + Vector2(0, 38), 20.0, Color.SANDY_BROWN],
		[o + Vector2(-8, 70), o + Vector2(-6, 118), 14.0, Color.FIREBRICK], [o + Vector2(8, 70), o + Vector2(6, 118), 14.0, Color.FIREBRICK],
		[o + Vector2(-16, 72), o + Vector2(-50, 72), 7.0, Color.GOLD], [o + Vector2(-50, 72), o + Vector2(-84, 72), 7.0, Color.SEA_GREEN],
		[sh, el, 7.0, Color.GOLD], [el, el + (el - sh), 7.0, Color.SEA_GREEN],
		[o + Vector2(-11, 120), o + Vector2(-16, 160), 9.0, Color.ROYAL_BLUE], [o + Vector2(-16, 160), o + Vector2(-18, 200), 9.0, Color.INDIGO],
		[o + Vector2(11, 120), o + Vector2(16, 160), 9.0, Color.ROYAL_BLUE], [o + Vector2(16, 160), o + Vector2(18, 200), 9.0, Color.INDIGO]]
	for q in parts:
		var box := Rect2(q[0], Vector2.ZERO).expand(q[1]).grow(q[2] + 1)
		for y in range(maxi(int(box.position.y), 0), mini(int(box.end.y), SIZE.y)):
			for x in range(maxi(int(box.position.x), 0), mini(int(box.end.x), SIZE.x)):
				var v := Vector2(x + 0.5, y + 0.5)
				if v.distance_to(Geometry2D.get_closest_point_to_segment(v, q[0], q[1])) < q[2]:
					img.set_pixel(x, y, q[3])
	return img


func start() -> Dictionary:
	ProjectFile._wipe(DIR)
	var p := AnimProject.create_default()
	var files: Array[String] = []
	var starts := PackedFloat32Array()
	for i in 12:
		files.append("images/%s.png" % p.new_id("q"))
		ProjectIO.save_image(DIR, files[-1], figure(-0.09 * i, i * 1.0))
		starts.append(i / 12.0)
	var src := GifImport.add(p, p.clips[0], {"frames": files, "starts": starts, "time": 1.0, "size": SIZE, "fps": 12}, "boneco", p.layers[0].id, 0)
	return {"p": p, "src": src}


func _arm(p: AnimProject, slot: String) -> Piece:
	for id in p.pieces:
		if (p.pieces[id] as Piece).slot == slot:
			return p.pieces[id]
	return null


func _angle(p: AnimProject, id: String, f: int) -> float:
	return (CopyOps._pose(p, p.clips[0], f)[id] as Transform2D).get_rotation()


func test_auto() -> void:
	var q := start()
	var p: AnimProject = q["p"]
	var src: Piece = q["src"]
	var c := p.clips[0]
	check(c.length == 12 and c.fps == 12, "duração do GIF")
	var res := await AutoAnimate.run(p, DIR, c, src.id, yes)
	check(not res.has("error"), "prepara: %s" % res)
	if res.has("error"):
		return
	check(res["count"] >= 9, "partes: %d" % res["count"])
	check(not src.visible and (p.pieces[res["id"]] as Piece).origin == src.id, "original guardado e escondido")
	check(res["quality"] > 0.6, "semelhança %.2f" % res["quality"])
	var arm := _arm(p, "bd")
	check(arm != null, "braço direito achado")
	if arm == null:
		return
	var got := _angle(p, arm.id, 11) - _angle(p, arm.id, 0)
	check(absf(wrapf(got + 0.99, -PI, PI)) < 0.2, "braço gira como no original: %.2f" % got)
	var other := _arm(p, "be")
	check(other != null and absf(_angle(p, other.id, 11) - _angle(p, other.id, 0)) < 0.15, "o outro braço fica parado")
	var root: Piece = p.pieces[res["id"]]
	var moved: float = CopyOps._pose(p, c, 11)[root.id].origin.x - CopyOps._pose(p, c, 0)[root.id].origin.x
	check(absf(moved / src.scl.x - 11.0) < 4.0, "anda junto: %.1f" % (moved / src.scl.x))
	check(res["keys"] < 12 * (int(res["count"]) + 2), "poucas chaves: %d" % res["keys"])
	# correção manual: refaz só do quadro 6 em diante
	var before := _angle(p, arm.id, 3)
	c.set_key(arm.id, "r", 6, arm.rot if c.track(arm.id, "r") == null else c.track(arm.id, "r").sample(6, arm.rot) + 0.2)
	var again := await AutoAnimate.follow(p, DIR, c, root.id, src.id, 6, yes)
	check(not again.has("error"), "segue de novo: %s" % again)
	check(absf(_angle(p, arm.id, 11) - _angle(p, arm.id, 0) - got) < 0.2, "acha o braço de novo")
	check(absf(_angle(p, arm.id, 3) - before) < 0.12, "o começo não muda")
	# desiste no meio
	var stop := await AutoAnimate.run(start()["p"], DIR, c, "p13", func(_v): return false)
	check(stop.get("error", "") == "Cancelado" or stop.has("error"), "cancelar")
	var back: AnimProject = AnimProject.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))["project"]
	check(back != null and (back.pieces[root.id] as Piece).origin == src.id, "origem guardada no arquivo")
	var bad := (back.pieces[root.id] as Piece).to_dict()
	bad["origin"] = {"x": 1}
	check(Piece.from_dict(bad).origin == "", "origem inválida é ignorada")


## Mãos na frente do corpo e pernas fora da imagem: essas partes não são cortadas.
func test_stuck() -> void:
	ProjectFile._wipe(DIR)
	var size := Vector2i(200, 170)
	var p := AnimProject.create_default()
	var files: Array[String] = []
	var starts := PackedFloat32Array()
	for i in 6:
		var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
		var x: int = 100 + [0, 2, 4, 5, 3, 1][i]
		for y in size.y:
			for xx in size.x:
				var v := Vector2(xx + 0.5, y + 0.5)
				if v.distance_to(Vector2(x, 34)) < 24.0:
					img.set_pixel(xx, y, Color.SADDLE_BROWN)
				elif v.y > 56 and v.y < 112 and absf(v.x - x) < 26.0:
					img.set_pixel(xx, y, Color.GOLD if absf(v.x - x) < 5.0 else Color.FIREBRICK)
				elif v.y >= 112 and absf(v.x - x) < 36.0:
					img.set_pixel(xx, y, Color.ROYAL_BLUE)
		files.append("images/%s.png" % p.new_id("q"))
		ProjectIO.save_image(DIR, files[-1], img)
		starts.append(i / 12.0)
	check(AutoAnimate._legs_cut(DIR, files), "pernas saem da imagem")
	var src := GifImport.add(p, p.clips[0], {"frames": files, "starts": starts, "time": 0.5, "size": size, "fps": 12}, "busto", p.layers[0].id, 0)
	var res := await AutoAnimate.run(p, DIR, p.clips[0], src.id, yes)
	check(not res.has("error"), "prepara o busto: %s" % res)
	for slot in ["be", "ae", "bd", "ad", "pe", "pd"]:
		check(_arm(p, slot) == null, "não corta " + slot)
	check(_arm(p, "tronco") != null and _arm(p, "cabeca") != null, "tronco e cabeça separados")


func test_models() -> void:
	var had := MyModels.list().map(func(m): return m["id"])
	var q := start()
	var p: AnimProject = q["p"]
	var c := p.clips[0]
	var res := AutoRig.cut_out(p, DIR, BaseOps.from_image(figure(0, 0)), figure(0, 0), Transform2D(), p.layers[0].id)
	c.set_key(res["id"], "r", 0, 0.0)
	c.set_key(res["id"], "r", 11, 0.5)
	(q["src"] as Piece).layer_id = SceneBuild.scene_layer(p).id
	check(MyModels.save(p, c, 0, DIR, res["id"], false, "Boneco <1>") == "", "guarda a personagem")
	check(MyModels.save(p, c, 0, DIR, (q["src"] as Piece).id, true, "Fundo") == "", "guarda o cenário")
	var mine := MyModels.list().filter(func(m): return not had.has(m["id"]))
	check(mine.size() == 2, "dois na lista: %s" % [mine])
	var r := AnimProject.create_default()
	for m in mine:
		check(MyModels.thumb(m["id"]) != null, "miniatura")
		var n := r.pieces.size()
		var a := MyModels.add(r, r.clips[0], DIR, m["id"], r.layers[-1].id)
		check(not a.has("error"), "usa: %s" % a)
		if a.has("error"):
			continue
		check(r.pieces.size() - n == (1 if m["scene"] else res["count"]), "todas as peças")
		if m["scene"]:
			var l := r.layer_by_id((r.pieces[a["id"]] as Piece).layer_id)
			check(l == r.layers[0] and l.locked and l.name == SceneBuild.LAYER, "cenário atrás e travado")
			check((r.pieces[a["id"]] as Piece).frames.size() == 12, "cenário com os quadros")
		else:
			check(absf(r.clips[0].track(a["id"], "r").sample(11, 0.0) - 0.5) < 0.01, "movimento junto")
	for m in mine: # arquivo estragado não entra no projeto
		var path := MyModels._file(m["id"], ProjectFile.EXT)
		var bytes := FileAccess.get_file_as_bytes(path)
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_buffer(bytes.slice(0, bytes.size() / 2))
		f.close()
		var n := r.pieces.size()
		check(MyModels.add(r, r.clips[0], DIR, m["id"], r.layers[-1].id).has("error") and r.pieces.size() == n, "modelo estragado é recusado")
		MyModels.remove(m["id"])
	check(MyModels.add(r, r.clips[0], DIR, "../x", "").has("error"), "nome inválido")
	check(MyModels.list().size() == had.size(), "excluídos")


func test_video() -> void:
	check(VideoImport.is_video("a.MP4") and VideoImport.is_video("b.webm") and not VideoImport.is_video("c.gif"), "extensões")
	var p := AnimProject.create_default()
	ProjectFile._wipe(DIR)
	var temp := OS.get_temp_dir().path_join("animador_teste.raw") # respostas estragadas do leitor
	for b in [PackedByteArray(), "AVF1".to_ascii_buffer(), PackedByteArray([65, 86, 70, 49, 255, 255, 255, 255, 9, 0, 0, 0, 5, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1])]:
		var f := FileAccess.open(temp, FileAccess.WRITE)
		f.store_buffer(b)
		f.close()
		check(await VideoImport._take(temp, VideoImport.Out.new(p, DIR, 12), yes, 0.0) != "", "resposta estragada")
	DirAccess.remove_absolute(temp)
	var video := OS.get_environment("VIDEO")
	if NativeVideo.path() == "" or video == "":
		print("  sem ANIMADOR_VIDEO e VIDEO: leitura de vídeo não testada")
		return
	var res := await VideoImport.read(p, DIR, video, {"start": 0.0, "seconds": 1.0, "fps": 10}, yes)
	check(not res.has("error") and res["frames"].size() > 5 and absf(res["time"] - 1.0) < 0.11, "vídeo: %s" % res)
	res = await VideoImport.read(p, DIR, video, {"start": 0.0, "seconds": 1.0, "fps": 10}, func(_v): return false)
	check(res.get("error", "") == "Cancelado", "cancelar o vídeo")
	res = await VideoImport.read(p, DIR, "res://project.godot", {"start": 0.0, "seconds": 1.0, "fps": 10}, yes)
	check(res.has("error"), "não é vídeo")
