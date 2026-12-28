extends SceneTree
## godot --headless --path . --script res://tests/image_tests.gd
## GIF com quadros, separar personagem e cenário, dividir em partes, distorcer.

const DIR := "teste_imagem"
var fails := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("FALHOU: ", msg)


func _init() -> void:
	await test_gif()
	test_gif_bad()
	await test_split_gif()
	await test_split_photo()
	test_body()
	test_warp()
	test_motions()
	test_alone()
	test_paste_at()
	print("IMAGEM RESULTADO: ", "OK" if fails == 0 else "%d falhas" % fails)
	quit(1 if fails else 0)


# ---------- GIF mínimo, sem compressão ----------
static func _u16(v: int) -> Array:
	return [v & 255, v >> 8]


## frames = [[Rect2i, índices, atraso, descarte, transparente], ...]; paleta de 4 cores.
static func make_gif(size: Vector2i, colors: Array, frames: Array) -> PackedByteArray:
	var b := "GIF89a".to_ascii_buffer()
	b.append_array(PackedByteArray(_u16(size.x) + _u16(size.y) + [0x81, 0, 0]))
	for c in colors:
		b.append_array(PackedByteArray([c.r8, c.g8, c.b8]))
	for f in frames:
		var r: Rect2i = f[0]
		b.append_array(PackedByteArray([0x21, 0xF9, 4, (f[3] << 2) | (1 if f[4] >= 0 else 0)] + _u16(f[2]) + [maxi(f[4], 0), 0]))
		b.append_array(PackedByteArray([0x2C] + _u16(r.position.x) + _u16(r.position.y) + _u16(r.size.x) + _u16(r.size.y) + [0, 2]))
		var bits := [] # códigos de 3 bits, com "limpar" antes de crescer
		var n := 0
		for v in f[1]:
			if n % 2 == 0:
				bits.append(4)
			n += 1
			bits.append(v)
		bits.append(5)
		var out := PackedByteArray()
		var acc := 0
		var have := 0
		for v in bits:
			acc |= v << have
			have += 3
			while have >= 8:
				out.append(acc & 255)
				acc >>= 8
				have -= 8
		out.append(acc)
		for i in range(0, out.size(), 255):
			var part := out.slice(i, i + 255)
			b.append(part.size())
			b.append_array(part)
		b.append(0)
	b.append(0x3B)
	return b


static func solid(size: Vector2i, v: int) -> Array:
	var a := []
	a.resize(size.x * size.y)
	a.fill(v)
	return a


func test_gif() -> void:
	var cols := [Color.BLACK, Color.RED, Color.GREEN, Color.BLUE]
	var all := Rect2i(0, 0, 8, 6)
	var dot := Rect2i(2, 1, 3, 2)
	var bytes := make_gif(all.size, cols, [
		[all, solid(all.size, 1), 10, 1, -1],
		[dot, solid(dot.size, 2), 10, 3, -1],   # volta ao vermelho depois
		[Rect2i(6, 4, 2, 2), [3, 0, 0, 3], 10, 2, 0], # 0 transparente; limpa a área depois
		[Rect2i(0, 0, 1, 1), [3], 20, 1, -1]])
	var g := GifReader.new()
	check(g.open(bytes) == "", "abre")
	check(g.count == 4 and g.size == all.size, "conta quadros")
	var f: Array[Image] = []
	while true:
		var img := g.next()
		if img == null:
			break
		f.append(img.duplicate())
	check(f.size() == 4, "decodifica 4 quadros")
	check(f[1].get_pixel(3, 2) == Color.GREEN and f[1].get_pixel(7, 5) == Color.RED, "quadro parcial por cima")
	check(f[2].get_pixel(3, 2) == Color.RED, "descarte 3 volta ao anterior")
	check(f[2].get_pixel(6, 4) == Color.BLUE and f[2].get_pixel(7, 4) == Color.RED, "transparência")
	check(f[3].get_pixel(6, 4).a == 0.0 and f[3].get_pixel(0, 0) == Color.BLUE, "descarte 2 limpa")
	var p := AnimProject.create_default()
	var res := await GifImport.read(p, DIR, bytes, func(_v): return true)
	var c := p.clips[0]
	var q := GifImport.add(p, c, res, "bola", p.layers[0].id, 0)
	check(q != null and q.frames.size() == 4, "peça com 4 quadros")
	check(c.fps == 10 and c.length == 5, "fps e duração do GIF: %d %d" % [c.fps, c.length])
	check(minf(p.canvas.x, p.canvas.y) >= 48, "folha")
	check(PieceOps.image_at(c, q, 0) == q.frames[0] and PieceOps.image_at(c, q, 2.9) == q.frames[2] and PieceOps.image_at(c, q, 4) == q.frames[3], "quadro certo em cada frame")
	var back: AnimProject = AnimProject.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))["project"]
	check(back != null and (back.pieces[q.id] as Piece).frames == q.frames, "salva e reabre")
	check(back.clips[0].track(q.id, "i") != null, "chaves de quadro")
	ProjectIO.cleanup_orphans(p, DIR)
	check(q.frames.all(func(r): return ProjectIO.load_image(DIR, r) != null), "limpeza preserva os quadros")
	# repete para preencher uma animação que já existia
	var p2 := AnimProject.create_default()
	p2.clips[0].length = 24
	var b := Piece.new()
	b.id = "x"
	b.layer_id = p2.layers[0].id
	p2.add_piece(b)
	var old := p2.canvas
	var q2 := GifImport.add(p2, p2.clips[0], res, "bola", p2.layers[0].id, 1)
	check(p2.canvas == old and p2.clips[0].length == 24, "projeto em uso mantém folha e duração")
	check(p2.clips[0].track(q2.id, "i").times.size() > 4, "repete o GIF")
	# copiar, inverter e cortar levam todos os quadros
	var data := CopyOps.copy(p, c, 0, DIR, q.id)
	var np: Piece = p.pieces[CopyOps.paste(p, c, 0, DIR, data, 20.0, p.layers[0].id)["id"]]
	check(np.frames.size() == 4 and np.frames[1] != q.frames[1] and c.track(np.id, "i") != null, "cópia com quadros próprios")
	check(not CopyOps.flip(p, c, 0, DIR, np.id).has("error"), "inverte")
	check(ProjectIO.load_image(DIR, np.frames[3]).get_pixel(7, 0) == Color.BLUE, "todos os quadros viram")
	var cut := PieceOps.cut(p, DIR, q.id, Rect2i(0, 0, 4, 3))
	check(cut.has("id") and (p.pieces[cut["id"]] as Piece).frames.size() == 4 and c.track(cut["id"], "i") != null, "corta em todos os quadros")
	check(ProjectIO.load_image(DIR, q.frames[2]).get_pixel(1, 1).a == 0.0, "tira do original")
	check(not ProjectIO.import_bytes(DIR, bytes, "fundo").is_empty(), "GIF como imagem de fundo")


func test_gif_bad() -> void:
	var ok := make_gif(Vector2i(8, 8), [Color.BLACK, Color.RED, Color.GREEN, Color.BLUE], [[Rect2i(0, 0, 8, 8), solid(Vector2i(8, 8), 1), 5, 1, -1]])
	seed(7)
	for k in 400:
		var x := ok.duplicate()
		for i in 1 + randi() % 5:
			x[6 + randi() % (x.size() - 6)] = randi() % 256
		if k % 2 == 0:
			x.resize(7 + randi() % (x.size() - 7))
		var g := GifReader.new()
		if g.open(x) == "":
			for i in 400:
				var img := g.next()
				if img == null:
					break
				check(img.get_size() == g.size, "tamanho constante")
	check(GifReader.new().open(PackedByteArray()) != "" and GifReader.new().open("GIF89a".to_ascii_buffer()) != "", "recusa lixo")
	var d := AnimProject.create_default().to_dict()
	d["pieces"] = [{"id": "p1", "name": "x", "layer": d["layers"][0]["id"], "image": "images/a.png", "frames": ["images/a.png", "../../x.png"]}]
	check(AnimProject.from_dict(d)["project"] == null, "recusa caminho de fora em quadros")


# ---------- separar ----------
## Fundo em degradê com listras e, na frente, um boneco roxo com contorno.
static func scene(shift: float, person := true) -> Image:
	var img := Image.create(320, 240, false, Image.FORMAT_RGBA8)
	for y in 240:
		for x in 320:
			var c := Color(0.35 + 0.2 * y / 240.0, 0.6 + 0.1 * sin(x / 30.0), 0.85 - 0.3 * y / 240.0)
			if y > 190:
				c = Color(0.35, 0.5, 0.25)
			if person and is_body(x, y, shift, 3.0):
				c = Color(0.55, 0.15, 0.75) if is_body(x, y, shift, 0.0) else Color(0.08, 0.04, 0.12)
			img.set_pixel(x, y, c)
	return img


static func is_body(x: float, y: float, shift: float, more: float) -> bool:
	var q := Vector2(x - 160.0 - shift, y)
	return q.distance_to(Vector2(0, 70)) < 24 + more or (absf(q.x) < 22 + more and q.y > 85 - more and q.y < 150 + more) \
		or (absf(absf(q.x) - 11) < 8 + more and q.y >= 145 and q.y < 215 + more) or (absf(q.x) < 60 + more and absf(q.y - 105) < 7 + more)


func quality(s: SceneSplit, f: int, img: Image, shift: float) -> float:
	var m := s.full_mask(f, img)
	var both := 0
	var any := 0
	for y in range(0, 240, 2):
		for x in range(0, 320, 2):
			var a := m.get_pixel(x, y).a > 0.5
			var b := is_body(x, y, shift, 3.0)
			both += 1 if a and b else 0
			any += 1 if a or b else 0
	return float(both) / any


func test_split_gif() -> void:
	var p := AnimProject.create_default()
	var imgs: Array[Image] = []
	var names: Array[String] = []
	for i in 6:
		imgs.append(scene(sin(i * TAU / 6.0) * 45.0))
		names.append("images/s%d.png" % i)
		ProjectIO.save_image(DIR, names[i], imgs[i])
	var q := GifImport.add(p, p.clips[0], {"frames": names, "starts": PackedFloat32Array([0, .1, .2, .3, .4, .5]), "time": 0.6, "size": Vector2i(320, 240), "fps": 10}, "cena", p.layers[0].id, 0)
	var s := SceneSplit.new()
	check(await s.start(6, Vector2i(320, 240), func(i): return ProjectIO.load_image(DIR, names[i]), func(_v): return true), "analisa")
	check(s.still and not s.clear, "câmera parada")
	for i in 6:
		var v := quality(s, i, imgs[i], sin(i * TAU / 6.0) * 45.0)
		check(v > 0.93, "recorte do quadro %d: %.3f" % [i, v])
	var before := JSON.stringify(p.to_dict())
	var stop := await SceneBuild.build(p, DIR, q.id, s, true, func(_v): return false)
	check(stop.has("error") and p.pieces.size() == 1, "cancelar não mexe nas peças")
	p.assign(AnimProject.from_dict(JSON.parse_string(before))["project"])
	q = p.pieces[p.piece_order[0]]
	var res := await SceneBuild.build(p, DIR, q.id, s, true, func(_v): return true)
	check(not res.has("error") and p.pieces.size() == 2, "duas peças")
	check(not res["moves"], "cenário parado vira uma imagem só")
	var back: Piece = null
	for id in p.pieces:
		if id != q.id:
			back = p.pieces[id]
	check(back.frames.is_empty() and p.layers[0].id == back.layer_id and p.layers[0].locked, "cenário atrás, travado")
	var img := ProjectIO.load_image(DIR, back.image)
	var clean := scene(0, false)
	var worst := 0.0
	for y in range(4, 236, 8):
		for x in range(4, 316, 8):
			var a := img.get_pixel(x, y)
			var b := clean.get_pixel(x, y)
			worst = maxf(worst, maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))))
	check(worst < 0.2, "buraco preenchido: %.2f" % worst)
	check(q.frames.size() == 6 and q.size.x < 300, "personagem recortada justa")
	var pose := CopyOps._pose(p, p.clips[0], 0) # nada sai do lugar
	var at: Vector2 = (pose[q.id] as Transform2D) * (Vector2(160, 70) - Vector2(320, 240) * 0.5 + q.pivot - q.pivot)
	check(pose.has(back.id) and at.is_finite(), "pose")
	var who := ProjectIO.load_image(DIR, q.frames[0])
	check(who.get_pixel(who.get_width() / 2, 12).b > 0.1, "cabeça no recorte")
	check(AnimProject.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))["project"] != null, "salva e reabre")


func test_split_photo() -> void:
	var img := scene(0)
	var s := SceneSplit.new()
	await s.start(1, Vector2i(320, 240), func(_i): return img.duplicate(), func(_v): return true)
	var v := quality(s, 0, img, 0)
	check(v > 0.9, "uma foto só: %.3f" % v)
	# a pessoa manda: marcar a cabeça como cenário tira a cabeça
	s.paint_region(0, Vector2(160, 70) * s.w / 320.0, SceneSplit.SCENE)
	s.learn()
	check(s.mask(0)[int(70 * s.h / 240.0) * s.w + s.w / 2] < 0.0, "marca vale mais que o automático")
	s.marks = {}
	s.learn()
	check(absf(quality(s, 0, img, 0) - v) < 0.001, "tirar as marcas volta ao automático")
	var cut := img.duplicate() as Image
	cut.fill(Color(0, 0, 0, 0))
	cut.blit_rect_mask(img, s.full_mask(0, img), Rect2i(0, 0, 320, 240), Vector2i.ZERO)
	var s2 := SceneSplit.new()
	await s2.start(1, Vector2i(320, 240), func(_i): return cut.duplicate(), func(_v): return true)
	check(s2.clear, "reconhece imagem sem fundo")
	check(quality(s2, 0, cut, 0) > 0.9, "sem fundo: recorte igual")
	# roupa da mesma cor do fundo, fechada por um contorno claro
	var dark := Image.create(320, 240, false, Image.FORMAT_RGBA8)
	dark.fill(Color(0.1, 0.1, 0.11))
	dark.fill_rect(Rect2i(110, 50, 100, 140), Color.WHITE)
	dark.fill_rect(Rect2i(125, 80, 70, 60), Color(0.12, 0.12, 0.13))
	var s3 := SceneSplit.new()
	await s3.start(1, Vector2i(320, 240), func(_i): return dark.duplicate(), func(_v): return true)
	var mid := int(110 * s3.h / 240.0) * s3.w + s3.w / 2
	check(s3.mask(0)[mid] > 0.0 and s3.mask(0)[3] < 0.0, "roupa da cor do fundo fica na personagem")
	s3.paint_region(0, Vector2(160, 110) * s3.w / 320.0, SceneSplit.SCENE)
	s3.learn()
	check(s3.mask(0)[mid] < 0.0, "um clique abre o vão")


func test_body() -> void:
	var src := scene(0)
	var img := Image.create(320, 240, false, Image.FORMAT_RGBA8)
	for y in 240:
		for x in 320:
			if is_body(x, y, 0, 3.0):
				img.set_pixel(x, y, src.get_pixel(x, y))
	var p := AnimProject.create_default()
	var b := BaseOps.from_image(img)
	var world := Transform2D(0.0, Vector2(2, 2), 0.0, Vector2(100, 40))
	var res := AutoRig.cut_out(p, DIR, b, img, world, p.layers[0].id)
	check(res.get("count", 0) >= 8, "partes: %s" % res)
	# montadas de novo, cobrem a imagem inteira com as mesmas cores
	var pose := CopyOps._pose(p, p.clips[0], 0)
	var inv := {}
	var pics := {}
	for id in p.pieces:
		inv[id] = Transform2D(0.0, (p.pieces[id] as Piece).pivot) * (pose[id] as Transform2D).affine_inverse()
		pics[id] = ProjectIO.load_image(DIR, (p.pieces[id] as Piece).image)
	var miss := 0
	var wrong := 0
	var n := 0
	for y in range(1, 240, 3):
		for x in range(1, 320, 3):
			if img.get_pixel(x, y).a < 0.5:
				continue
			n += 1
			var found := false
			for id in p.pieces:
				var q := Vector2i(((inv[id] as Transform2D) * (world * Vector2(x + 0.5, y + 0.5))).floor())
				var pic: Image = pics[id]
				if Rect2i(Vector2i.ZERO, pic.get_size()).has_point(q) and pic.get_pixelv(q).a > 0.5:
					found = true
					wrong += 1 if not Color(pic.get_pixelv(q), 1.0).is_equal_approx(img.get_pixel(x, y)) else 0
			miss += 0 if found else 1
	check(miss < n * 0.01 and wrong < n * 0.02, "partes remontam a imagem: faltam %d, trocadas %d de %d" % [miss, wrong, n])


# ---------- distorcer ----------
func warp_piece(p: AnimProject) -> Piece:
	var q := Piece.new()
	q.id = "p1"
	q.layer_id = p.layers[0].id
	q.size = Vector2(200, 300)
	p.add_piece(q)
	WarpOps.ensure_mesh(p, q.id)
	return q


func test_warp() -> void:
	var p := AnimProject.create_default()
	var q := warp_piece(p)
	q.pins = PackedVector2Array([Vector2(100, 40), Vector2(100, 260), Vector2(30, 150)])
	var on := WarpOps.inside(q, null)
	var far: Array[PackedFloat32Array] = []
	for v in q.pins:
		far.append(WarpOps.reach(q, on, v))
	var none := PackedVector2Array()
	var d := WarpDrag.new(q, none, 0, far)
	var zero := d.shape(Vector2.ZERO)
	check(Array(zero).all(func(v): return v.length() < 0.01), "sem mover nada muda")
	var sh := d.shape(Vector2(40, 10))
	check(WarpOps.pin_at(q, sh, 0).distance_to(Vector2(140, 50)) < 6.0, "o pino chega ao alvo: %s" % WarpOps.pin_at(q, sh, 0))
	check(WarpOps.pin_at(q, sh, 1).distance_to(q.pins[1]) < 6.0 and WarpOps.pin_at(q, sh, 2).distance_to(q.pins[2]) < 6.0, "os outros ficam")
	var at := WarpOps.pin_at(q, sh, 0)
	check(WarpOps.to_rest(q, sh, at).distance_to(q.pins[0]) < 1.0, "volta do deformado ao original")
	var more := WarpDrag.new(q, sh, 1, far).shape(Vector2(0, 20))
	check(WarpOps.pin_at(q, more, 0).distance_to(at) < 6.0, "segundo gesto mantém o primeiro")
	q.pins = PackedVector2Array([Vector2(100, 40)])
	var one := WarpDrag.new(q, none, 0, [far[0]] as Array[PackedFloat32Array]).shape(Vector2(30, 0))
	check(one[0 + q.mesh.cols / 2].x > 15.0 and one[one.size() - 1].length() < 0.01, "um pino puxa só em volta")
	q.mesh.hard.fill(255)
	check(Array(WarpDrag.new(q, none, 0, [far[0]] as Array[PackedFloat32Array]).shape(Vector2(30, 0))).all(func(v): return v == Vector2.ZERO), "duro não deforma")
	# dois braços encostados: puxar um não leva o outro
	q.mesh.hard.fill(0)
	var bm := BitMap.new()
	bm.create(Vector2i(200, 300))
	bm.set_bit_rect(Rect2i(0, 0, 80, 300), true)
	bm.set_bit_rect(Rect2i(120, 0, 80, 300), true)
	bm.set_bit_rect(Rect2i(0, 270, 200, 30), true)
	var r := WarpOps.reach(q, WarpOps.inside(q, bm), Vector2(40, 10))
	var i := q.mesh.cols - 2
	check(r[i] > (q.mesh.uvs[i] * q.size).distance_to(Vector2(40, 10)) * 1.3, "distância por dentro do desenho")
	var auto := WarpOps.auto_pins(q, null)
	check(auto.size() == 5, "pinos automáticos num retângulo")
	q.pins = auto
	var back := Piece.from_dict(JSON.parse_string(JSON.stringify(q.to_dict())))
	check(back != null and back.pins.size() == 5, "pinos salvos")


func test_motions() -> void:
	var p := AnimProject.create_default()
	var q := warp_piece(p)
	var c := p.clips[0]
	c.length = 48
	for k in WarpOps.MOTIONS:
		WarpOps.motion(p, c, q.id, k, 1.0, 2)
		var t := c.track(q.id, "m") as DeformTrack
		check(t != null and t.times.size() >= 16, "%s grava chaves" % k)
		var size := 0.0
		var a := WarpOps._offset(k, Vector2(0.9, 0.1), 0.0)
		check(a.distance_to(WarpOps._offset(k, Vector2(0.9, 0.1), 1.0)) < 0.0001, "%s emenda" % k)
		for sh in t.shapes:
			for v in sh:
				size = maxf(size, v.length())
		check(size > 1.0 and size < 90.0, "%s: tamanho %.1f" % [k, size])
	WarpOps.clear(c, q.id)
	check(c.track(q.id, "m") == null, "limpar")
	c.length = Limits.MAX_FRAMES
	c.fps = 60
	WarpOps.motion(p, c, q.id, "vento", 1.0, 8)
	check((c.track(q.id, "m") as DeformTrack).times.size() <= 260, "animação longa continua leve")


# ---------- só esta peça e colar no mouse ----------
func char_proj() -> AnimProject:
	var p := AnimProject.create_default()
	p.clips[0].length = 24
	ModelLibrary.add(p, DIR, "roxa_d", p.layers[0].id)
	return p


func part(p: AnimProject, k: String) -> String:
	return AutoRig.parts_of(p, AnimApply.family(p, p.piece_order[0]))[k]


func test_alone() -> void:
	var p := char_proj()
	var c := p.clips[0]
	var arm := part(p, "be")
	var ids := LayerOps.tree(p, arm)
	check(ids.size() > 1, "o braço tem peças presas")
	var a := CopyOps._pose(p, c, 0)
	var img := ProjectIO.load_image(DIR, (p.pieces[arm] as Piece).image)
	check(not CopyOps.flip(p, c, 0, DIR, arm, true, true).has("error"), "inverte sozinha")
	p.clean_links()
	var b := CopyOps._pose(p, c, 0)
	for k in p.pieces:
		check((a[k] as Transform2D).is_equal_approx(b[k]), "ninguém sai do lugar: " + k)
	var now := ProjectIO.load_image(DIR, (p.pieces[arm] as Piece).image)
	img.flip_x()
	check(now.get_data() == img.get_data(), "só a imagem dela virou")
	var data := CopyOps.copy(p, c, 0, DIR, arm, true)
	check(data["pieces"].size() == 1 and data["screws"].is_empty(), "copia sozinha")
	var n := p.pieces.size()
	PieceOps.remove(p, arm, 0)
	b = CopyOps._pose(p, c, 0)
	for k in p.pieces:
		check((a[k] as Transform2D).origin.distance_to((b[k] as Transform2D).origin) < 0.1, "recortar sozinha: as outras ficam")
	check(p.pieces.size() == n - 1, "só uma saiu")


func middle(p: AnimProject, root: String, f: float) -> Vector2:
	var pose := CopyOps._pose(p, p.clips[0], f)
	var box := Rect2()
	for k in LayerOps.tree(p, root):
		var q: Piece = p.pieces[k]
		var r := (pose[k] as Transform2D) * Rect2(-q.pivot, q.size)
		box = r if not box.has_area() else box.merge(r)
	return box.get_center()


func test_paste_at() -> void:
	var p := char_proj()
	var c := p.clips[0]
	var arm := part(p, "be")
	c.set_key(arm, "x", 0, (p.pieces[arm] as Piece).pos.x)
	c.set_key(arm, "x", 10, (p.pieces[arm] as Piece).pos.x + 30)
	c.set_key((p.pieces[arm] as Piece).parent_id, "r", 0, 0.6)
	for id: String in [arm, p.piece_order[0]]:
		var root := id
		while id != arm and (p.pieces[root] as Piece).parent_id != "":
			root = (p.pieces[root] as Piece).parent_id
		var to := Vector2(333, 222)
		var res := CopyOps.paste(p, c, 5, DIR, CopyOps.copy(p, c, 5, DIR, root), 0.0, p.layers[0].id, to)
		check(middle(p, res["id"], 5).distance_to(to) < 0.5, "cola no ponto do mouse: %s" % middle(p, res["id"], 5))
	check(c.track(arm, "x").values.size() == 2, "original intacta")
