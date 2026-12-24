extends SceneTree
## Precisa de tela (sem --headless), pois confere os pixels desenhados:
## xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tests/export_tests.gd

const DIR := "teste_export"
var fails := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("FALHOU: ", msg)


func _export(st: Stage, format: int, scale := 1.0, bg := Color(0, 0, 0, 0), loop := false) -> Dictionary:
	var ex := FrameExporter.new()
	root.add_child(ex)
	var r := await ex.run(st, {"format": format, "scale": scale, "background": bg, "loop_sway": loop})
	ex.queue_free()
	return r


func _frames(res: Dictionary) -> Array[Image]:
	var out: Array[Image] = []
	if not res.has("bytes"):
		return out
	var f := FileAccess.open("user://t.zip", FileAccess.WRITE)
	f.store_buffer(res["bytes"])
	f.close()
	var z := ZIPReader.new()
	check(z.open("user://t.zip") == OK, "zip abre")
	for n in z.get_files():
		check(n == "frame_%04d.png" % out.size(), "nome " + n)
		var im := Image.new()
		check(im.load_png_from_buffer(z.read_file(n)) == OK, "png válido")
		out.append(im)
	z.close()
	return out


func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) + absf(a.a - b.a) < 0.04


## Centro horizontal (px) da área desenhada.
func _mid(im: Image) -> float:
	return im.get_used_rect().get_center().x


func _init() -> void:
	await process_frame
	var pr := AnimProject.create_default()
	pr.canvas = Vector2i(320, 180)
	var im := Image.create(40, 40, false, Image.FORMAT_RGBA8)
	im.fill(Color(1, 0.5, 0, 0.5)) # meio transparente: revela bordas escurecidas
	im.fill_rect(Rect2i(0, 0, 40, 20), Color(0, 0, 1, 1))
	ProjectIO.save_image(DIR, "images/a.png", im)
	var p := Piece.new()
	p.id = "a"; p.image = "images/a.png"; p.size = Vector2(40, 40); p.pivot = Vector2(20, 20); p.pos = Vector2(40, 90)
	pr.add_piece(p)
	var clip: AnimClip = pr.clips[0]
	clip.length = 12
	clip.set_key("a", "x", 0, 40.0)
	clip.set_key("a", "x", 11, 260.0)
	pr.base = BaseShape.from_dict(ModelLibrary.bases()[0]["base"]) # guia: não pode aparecer em nada exportado
	pr.base.fit_to(Rect2(Vector2.ZERO, Vector2(pr.canvas)))
	var st := Stage.new()
	root.add_child(st)
	st.setup(pr, clip, DIR)
	st.selected = "a" # seleção e onion não podem aparecer
	st.set_frame(5)
	var before := JSON.stringify(pr.to_dict())

	var fr := _frames(await _export(st, FrameExporter.Format.ZIP))
	check(fr.size() == 12, "12 frames")
	for i in fr.size():
		check(fr[i].get_size() == Vector2i(320, 180), "tamanho")
		check(absf(_mid(fr[i]) - (40.0 + 20.0 * i)) <= 1.0, "frame %d na posição certa (%.1f)" % [i, _mid(fr[i])])
		var c := Vector2i(40 + 20 * i, 90)
		check(_near(fr[i].get_pixel(c.x, 80), Color(0, 0, 1, 1)), "cor opaca")
		check(_near(fr[i].get_pixel(c.x, 100), Color(1, 0.5, 0, 0.5)), "cor transparente sem escurecer: %s" % fr[i].get_pixel(c.x, 100))
		check(fr[i].get_pixel(c.x, 20).a == 0.0, "fundo transparente")
	fr = _frames(await _export(st, FrameExporter.Format.ZIP, 0.5, Color.WHITE))
	check(fr.size() == 12 and fr[3].get_size() == Vector2i(160, 90) and fr[3].get_pixel(0, 0) == Color.WHITE and _near(fr[3].get_pixel(50, 40), Color(0, 0, 1)), "50% com fundo branco")

	var s := await _export(st, FrameExporter.Format.SHEET)
	var sh := Image.new()
	check(s.has("bytes") and sh.load_png_from_buffer(s["bytes"]) == OK, "folha")
	var g := FrameExporter.sheet_grid(12, Vector2i(320, 180))
	check(sh.get_size() == g * Vector2i(320, 180), "tamanho da folha")
	for i in 12:
		check(_near(sh.get_pixel((i % g.x) * 320 + 40 + 20 * i, (i / g.x) * 180 + 80), Color(0, 0, 1)), "célula %d" % i)

	var cur := await _export(st, FrameExporter.Format.CURRENT)
	var ci := Image.new()
	check(ci.load_png_from_buffer(cur["bytes"]) == OK and absf(_mid(ci) - 140.0) <= 1.0 and cur["name"].ends_with("_frame_0005.png"), "só o frame atual")

	# balanço: a borda mole passa do ponto depois que a peça para
	clip.set_key("a", "x", 3, 200.0)
	clip.set_key("a", "x", 11, 200.0)
	MeshOps.set_detail(pr, "a", 8)
	var rigid := _frames(await _export(st, FrameExporter.Format.ZIP))
	p.mesh.hard.fill(0)
	var soft := _frames(await _export(st, FrameExporter.Format.ZIP))
	check(absf(_mid(rigid[5]) - 200.0) <= 1.0 and absf(_mid(soft[5]) - 200.0) > 1.5, "balanço entra na exportação (%.1f)" % _mid(soft[5]))
	var again := _frames(await _export(st, FrameExporter.Format.ZIP))
	var same := true
	for i in 12:
		same = same and soft[i].get_data() == again[i].get_data()
	check(same, "exportar duas vezes dá o mesmo resultado")
	var lp := _frames(await _export(st, FrameExporter.Format.ZIP, 1.0, Color(0, 0, 0, 0), true))
	check(lp.size() == 12 and _mid(lp[0]) > _mid(soft[0]) + 1.0, "loop começa com o balanço do fim")

	# física: cai, igual à gravação em chaves
	p.mesh = null
	p.physics = true
	p.loose = true
	pr.physics.enabled = true
	clip.length = 20
	var fall := _frames(await _export(st, FrameExporter.Format.ZIP))
	var w := PhysicsWorld.new()
	w.setup(pr, clip, 0)
	for i in fall.size():
		var o := {}
		w.pose(o)
		var y: float = fall[i].get_used_rect().get_center().y
		check(absf(y - (o["a"] as Transform2D).origin.y) <= 1.5, "física frame %d: %.1f" % [i, y])
		w.step_frame()
	check(fall[19].get_used_rect().get_center().y > 95.0, "peça caiu")
	pr.physics.enabled = false

	# cenário e pixelização
	pr.scene = "praia"
	st.refresh_look()
	var sc := _frames(await _export(st, FrameExporter.Format.ZIP))
	check(sc[0].get_pixel(5, 5).a == 1.0 and _near(sc[0].get_pixel(318, 178), Color("f3d9a0")), "cenário entra: %s" % sc[0].get_pixel(318, 178))
	var none := (await _run(st, {"format": FrameExporter.Format.CURRENT, "scale": 1.0, "background": Color(0, 0, 0, 0), "loop_sway": false, "scene": false}))
	var ni := Image.new()
	ni.load_png_from_buffer(none["bytes"])
	check(ni.get_pixel(5, 5).a == 0.0, "exportar sem o cenário")
	for block in [16, 7]: # 320x180 não é múltiplo de 7
		pr.pixel = block
		st.refresh_look()
		var px := _frames(await _export(st, FrameExporter.Format.ZIP))
		var flat := true
		for y in 180:
			for x in 320:
				flat = flat and px[0].get_pixel(x, y).is_equal_approx(px[0].get_pixel(x - x % block, y - y % block))
		check(flat and px[0].get_size() == Vector2i(320, 180), "blocos de %d" % block)
		check(px[0].get_pixel(319, 100).a == 1.0 and px[0].get_pixel(100, 179).a == 1.0, "sem borda vazia")
	pr.scene = ""
	st.refresh_look()
	var cut := _frames(await _export(st, FrameExporter.Format.ZIP))
	check(cut[0].get_pixel(0, 0).a == 0.0 and cut[0].get_used_rect().size.x > 0, "pixelizada com fundo transparente")
	pr.pixel = 1
	st.refresh_look()

	# cancelar e erros
	var n0 := _temps()
	var ex := FrameExporter.new()
	root.add_child(ex)
	ex.progress.connect(func(d, _t): ex.cancelled = d >= 3)
	var r := await ex.run(st, {"format": FrameExporter.Format.ZIP, "scale": 1.0, "background": Color.WHITE, "loop_sway": false})
	check(r.get("error", "") == "Exportação cancelada" and _temps() == n0, "cancelar limpa o temporário")
	check((await _export(st, FrameExporter.Format.ZIP, 100.0)).has("error"), "recusa tamanho absurdo")
	check(st.selected == "a" and st.sim_pose.is_empty() and st.frame == 5.0, "palco do editor intacto")

	# velocidade num caso real
	var big := AnimProject.create_default()
	ModelLibrary.add(big, DIR, "azul_d", big.layers[0].id)
	var s2 := Stage.new()
	root.add_child(s2)
	s2.setup(big, big.clips[0], DIR)
	var t0 := Time.get_ticks_msec()
	var rb := await _export(s2, FrameExporter.Format.ZIP)
	print("  %d frames %s: %d ms, %s (neste computador)" % [big.clips[0].length, big.canvas, Time.get_ticks_msec() - t0, String.humanize_size(rb["bytes"].size())])
	# versão para computador: GIF pelo animador_video (ANIMADOR_VIDEO=/caminho)
	if NativeVideo.path() == "":
		print("  sem ANIMADOR_VIDEO: GIF nativo não testado")
	else:
		t0 = Time.get_ticks_msec()
		var gif := await _export(s2, FrameExporter.Format.GIF, 1.0, Color.WHITE)
		check(gif.has("bytes") and gif["bytes"].slice(0, 6).get_string_from_ascii() == "GIF89a" and gif["bytes"][-1] == 0x3b, "GIF nativo: %s" % gif.get("error", ""))
		print("  GIF nativo: %d ms, %s" % [Time.get_ticks_msec() - t0, String.humanize_size(gif.get("bytes", PackedByteArray()).size())])
		gif = await _export(s2, FrameExporter.Format.GIF)
		check(gif.has("bytes"), "GIF nativo transparente: %s" % gif.get("error", ""))
		t0 = Time.get_ticks_msec()
		var mp4 := await _export(s2, FrameExporter.Format.MP4)
		check(mp4.has("bytes") and mp4["bytes"].slice(4, 8).get_string_from_ascii() == "ftyp", "MP4 nativo: %s" % mp4.get("error", ""))
		print("  MP4 nativo: %d ms, %s" % [Time.get_ticks_msec() - t0, String.humanize_size(mp4.get("bytes", PackedByteArray()).size())])
		big.canvas = Vector2i(4096, 4096)
		mp4 = await _export(s2, FrameExporter.Format.MP4)
		check(mp4.get("error", "").contains("Tente um menor"), "MP4 grande demais avisa: %s" % mp4.get("error", ""))
		var left := Array(DirAccess.get_files_at(OS.get_temp_dir())).filter(func(f): return f.begins_with("animador_%d_" % OS.get_process_id()))
		check(left.is_empty(), "não deixa arquivos temporários")
	print("EXPORTAR RESULTADO: ", "OK" if fails == 0 else "%d falhas" % fails)
	quit(1 if fails else 0)


func _run(st: Stage, opts: Dictionary) -> Dictionary:
	var ex := FrameExporter.new()
	root.add_child(ex)
	var r := await ex.run(st, opts)
	ex.free()
	return r


func _temps() -> int:
	var n := 0
	for f in DirAccess.get_files_at(OS.get_temp_dir()):
		if f.begins_with("animador_"):
			n += 1
	return n
