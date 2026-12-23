extends SceneTree
## godot --headless --path . --script res://tests/build_tests.gd
## Modo construção: formas, arquivo, colisão no jogo e na física, fundo próprio.

const DT := 1.0 / 60.0
var fails := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("FALHOU: ", msg)


func _init() -> void:
	for t in ["test_shapes", "test_file", "test_photo", "test_empty", "test_walk", "test_wall", "test_jump", "test_ceiling", "test_flags", "test_record", "test_fuzz", "test_physics", "test_canvas", "perf"]:
		print(t)
		call(t)
	print("OK" if fails == 0 else "%d falha(s)" % fails)
	quit(1 if fails > 0 else 0)


func block(kind: String, pts: Array, solid := true) -> Block:
	var b := Block.new()
	b.kind = kind
	b.points = PackedVector2Array(pts)
	b.solid = solid
	return b


func world(blocks: Array, id := "roxa_d", x := 300.0) -> PlayWorld:
	var pr := AnimProject.create_default()
	pr.scene = "praia"
	var root: String = ModelLibrary.add(pr, "teste_obra", id, pr.layers[0].id)["id"]
	pr.pieces[root].pos.x = x
	for b in blocks:
		b.id = pr.new_id("b")
		pr.blocks.append(b)
	var rig := Rig.new()
	rig.rebuild(pr)
	var w := PlayWorld.new()
	check(w.setup(pr, pr.clips[0], rig, "teste_obra", 0, root) == "", "entra")
	return w


func feet(w: PlayWorld) -> float:
	var out := {}
	w.pose(out)
	return w.actor().body.lowest(out)


func run(w: PlayWorld, t: float, each := Callable()) -> void:
	for i in roundi(t / DT):
		w.advance(DT)
		if each.is_valid(): each.call()


func test_shapes() -> void:
	var r := block("ramp", [Vector2(100, 600), Vector2(500, 400)])
	var g := Ground.new([r], 648)
	check(absf(g.top(300, 600, 200) - 500) < 0.5, "meio da rampa")
	var l := block("ramp", [Vector2(500, 600), Vector2(100, 400)])
	check(absf(Ground.new([l], 648).top(200, 600, 200) - 450) < 0.5, "rampa para o outro lado")
	var s := block("stairs", [Vector2(100, 600), Vector2(500, 400)])
	check(s.polys().size() == s.steps() and absf(s.rect().size.y - 200) < 0.1, "degraus")
	g = Ground.new([s], 648)
	var y := 600.0
	for x in range(100, 500, 5):
		var t := g.top(x, y, 60)
		check(t <= y + 0.01 and y - t < 45, "degrau sobe aos poucos")
		y = t
	check(absf(y - 400) < 0.5, "chega ao topo da escada")
	var pts := PackedVector2Array()
	for i in 2000:
		pts.append(Vector2(i * 0.5, 300 + 80 * sin(i * 0.05)))
	var q := Block.simplify(pts)
	check(q.size() <= Block.MAX_POINTS and q[0] == pts[0] and q[-1] == pts[-1], "risco com %d pontos" % q.size())
	check(not block("box", [Vector2.ZERO, Vector2(0, 50)]).valid(), "bloco achatado não vale")
	for k in ["box", "ramp", "stairs"]:
		check(block(k, [Vector2(100, 600), Vector2(500, 400)]).hit(Vector2(480, 590), 4), k + ": toque")


func test_file() -> void:
	var w := world([block("box", [Vector2(1, 2), Vector2(90, 80)]), block("line", [Vector2(1, 2), Vector2(90, 80), Vector2(120, 10)], false)])
	w.project.blocks[0].shown = false
	w.project.blocks[0].color = Color("ff8800")
	var d := w.project.to_dict()
	var back: AnimProject = AnimProject.from_dict(JSON.parse_string(JSON.stringify(d)))["project"]
	check(back != null and JSON.stringify(back.to_dict()) == JSON.stringify(d), "vai e volta igual")
	check(not back.blocks[0].shown and back.blocks[0].solid and not back.blocks[1].solid, "visível e colisão independentes")
	check(not AnimProject.create_default().to_dict().has("blocks"), "projeto sem construção não muda")
	var good: Dictionary = d["blocks"][0]
	for bad in [{"kind": "script"}, {"kind": 3}, {"pts": [1, 2, 3]}, {"pts": [1, 2]}, {"pts": ["a", 1, 2, 3]}, {"pts": [NAN, 1, 60, 60]}, {"pts": 5}, {"id": "../x"}, {"id": null}, {"pts": [1, 1, 1, 1]}]:
		var e := good.duplicate()
		e.merge(bad, true)
		var p := d.duplicate(true)
		p["blocks"] = [e]
		check(AnimProject.from_dict(p)["project"] == null, "recusa %s" % bad)
	var many := d.duplicate(true)
	many["blocks"] = []
	for i in Limits.MAX_BLOCKS + 1:
		var e := good.duplicate()
		e["id"] = "z%d" % i
		many["blocks"].append(e)
	check(AnimProject.from_dict(many)["project"] == null, "recusa blocos demais")
	d["blocks"] = [good, good]
	check(AnimProject.from_dict(d)["project"] == null, "recusa id repetido")


func test_photo() -> void:
	var pr := AnimProject.create_default()
	var img := Image.create(300, 100, false, Image.FORMAT_RGBA8)
	img.fill(Color.RED)
	var dir := "teste_obra_foto"
	var info := ProjectIO.import_bytes(dir, img.save_png_to_buffer(), "f1")
	pr.photo = info["path"]
	pr.scene = Backdrop.PHOTO
	check(pr.new_id("f") != "f1", "não reaproveita o nome da imagem em uso")
	check(ProjectIO.save(pr, dir) == OK, "salva")
	ProjectIO.cleanup_orphans(pr, dir)
	check(ProjectIO.load_image(dir, pr.photo) != null, "a limpeza não apaga o fundo")
	var packed := ProjectFile.pack(pr, dir)
	var r := ProjectFile.unpack(packed["bytes"], dir + "2")
	check(r["project"] != null and r["project"].photo == pr.photo and ProjectIO.load_image(dir + "2", pr.photo) != null, "vai no arquivo do projeto")
	var d := pr.to_dict()
	d["photo"] = "../../segredo.png"
	var bad: AnimProject = AnimProject.from_dict(d)["project"]
	check(bad.photo == "" and bad.scene == "", "caminho estranho é ignorado")
	for n in [dir, dir + "2"]: ProjectFile._wipe(n)


## Sem blocos, o jogo tem de ser o mesmo de antes.
func test_empty() -> void:
	var w := world([])
	var a := w.actor()
	w.walk = 1.0
	w.act("pulo")
	run(w, 2.0, func(): check(a.pos.y == a.ground.floor_y and not a.falling, "chão não muda"))
	var far := world([block("box", [Vector2(1200, 600), Vector2(1260, 640)])])
	var same := world([])
	for i in 60:
		for q: PlayWorld in [far, same]:
			if i == 5: q.act("pulo")
			q.walk = 1.0 if i < 40 else 0.0
			q.advance(DT)
		check(far.actor().pos.distance_to(same.actor().pos) < 0.01 and absf(feet(far) - feet(same)) < 0.01, "bloco longe não interfere (%d)" % i)


func test_walk() -> void:
	for id in ["roxa_d", "preta_lado_d", "stick_d"]:
		for kind in ["ramp", "stairs", "line"]:
			var pts := [Vector2(450, 660), Vector2(850, 480)]
			var w := world([block(kind, pts), block("box", [Vector2(850, 480), Vector2(1000, 660)])], id)
			var a := w.actor()
			w.walk = 1.0
			var peak := [9999.0, 0.0, 0.0]
			run(w, 9.0, func():
				var f := feet(w)
				peak[1] = maxf(peak[1], absf(f - peak[2]) if peak[2] > 0.0 else 0.0)
				peak[2] = f
				peak[0] = minf(peak[0], a.pos.y))
			check(peak[0] < 482.5, "%s sobe %s (chegou a %.0f)" % [id, kind, peak[0]])
			check(a.pos.x > 1010 and a.pos.y == a.ground.floor_y and not a.falling, "%s desce depois de %s (%s)" % [id, kind, a.pos])
			check(peak[1] < 50, "%s em %s sem salto na imagem (%.0f px)" % [id, kind, peak[1]])
			check(absf(feet(w) - a.pos.y) < a.height() * 0.06, "pés no chão")


func test_wall() -> void:
	var w := world([block("box", [Vector2(600, 300), Vector2(660, 660)])])
	var a := w.actor()
	w.walk = 1.0
	run(w, 4.0)
	check(a.pos.x < 600 and a.pos.x > 500 - a.height() * 0.1, "parede segura (%.0f)" % a.pos.x)
	w.act("pulo")
	run(w, 2.0)
	check(a.pos.x < 600, "nem pulando atravessa")
	w.walk = -1.0
	run(w, 1.0)
	check(a.pos.x < 500, "volta")


func test_jump() -> void:
	for id in ["roxa_d", "masc_d", "stick_d"]:
		var w := world([block("box", [Vector2(300, 648), Vector2(700, 660)])], id, 500)
		var a := w.actor()
		var up := a.height() * 0.28
		w.project.blocks.clear()
		var b := block("box", [Vector2(560, 648 - up), Vector2(1280, 648)])
		b.id = "bb"
		w.project.blocks.append(b)
		w.refresh_floor()
		w.walk = 1.0
		run(w, 1.5)
		check(a.pos.x < 560 and a.pos.y > 647, id + ": alto demais para subir andando")
		for i in 3:
			w.act("pulo")
			run(w, 1.4)
		check(absf(a.pos.y - (648 - up)) < 1.0 and a.pos.x > 560, "%s: pula em cima (%s)" % [id, a.pos])
		w.walk = 0.0
		run(w, 1.0)
		check(absf(feet(w) - (648 - up)) < a.height() * 0.05, id + ": pés em cima do bloco")


func test_ceiling() -> void:
	var w := world([])
	var a := w.actor()
	var y := 648 - a.height() * 1.1
	var b := block("box", [Vector2(100, y - 30), Vector2(600, y)])
	b.id = "teto"
	w.project.blocks.append(b)
	w.refresh_floor()
	check(a.pos.y > 647, "nasce embaixo do teto")
	w.act("pulo")
	var top := [9999.0]
	run(w, 1.5, func(): top[0] = minf(top[0], feet(w)))
	check(top[0] > 648 - a.height() * 0.2 and a.pos.y == 648.0 and not a.falling, "bate a cabeça e volta (%.0f)" % top[0])


func test_flags() -> void:
	var g := world([block("box", [Vector2(500, 300), Vector2(600, 660)], false)])
	g.walk = 1.0
	run(g, 4.0)
	check(g.actor().pos.x > 650, "sem colisão atravessa")
	var b := block("box", [Vector2(500, 300), Vector2(600, 660)])
	b.shown = false
	var w := world([b])
	w.walk = 1.0
	run(w, 4.0)
	check(w.actor().pos.x < 500, "invisível com colisão segura")


func test_record() -> void:
	var w := world([block("ramp", [Vector2(400, 660), Vector2(700, 500)]), block("box", [Vector2(700, 500), Vector2(820, 660)])])
	w.record()
	w.walk = 1.0
	run(w, 5.0)
	w.stop()
	var a := w.actor()
	var xs: PackedFloat32Array = w._rec[a.root][0]
	var ys: PackedFloat32Array = w._rec[a.root][1]
	check(a.pos.x > 850, "passou pela rampa")
	check(w.apply() == "", "guarda")
	var out := {}
	var worst := 0.0
	for i in xs.size():
		w.rig.solve(w.project, w.clip, i, out)
		worst = maxf(worst, (out[a.root] as Transform2D).origin.distance_to(Vector2(xs[i], ys[i])))
	check(worst < 3.0, "cena gravada igual ao jogo (%.1f px)" % worst)


## Comandos ao acaso em cenários ao acaso: nada inválido, nada preso no ar.
func test_fuzz() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for n in 12:
		var bs := []
		for i in 10:
			var p := Vector2(rng.randf_range(0, 1280), rng.randf_range(250, 648))
			bs.append(block(Block.KINDS[i % 4], [p, p + Vector2(rng.randf_range(40, 300), rng.randf_range(-200, -20))]))
		var w := world(bs, ["roxa_d", "stick_d", "masc_d"][n % 3], rng.randf_range(50, 1200))
		var a := w.actor()
		for i in 600:
			if i % 15 == 0:
				w.walk = float(rng.randi_range(-1, 1))
				w.crouch = rng.randf() < 0.1
				if rng.randf() < 0.5: w.act(["pulo", "pulo", "soco", "twerk"][rng.randi_range(0, 3)])
			w.advance(DT)
			if not a.pos.is_finite() or a.pos.y > 648.01 or a.pos.y < -400 or not is_finite(feet(w)):
				check(false, "posição inválida %s" % a.pos)
				break
		w.walk = 0.0
		w.crouch = false
		run(w, 3.0)
		check(not a.falling and absf(feet(w) - a.pos.y) < a.height() * 0.07, "acaba apoiada (%d) %s %s" % [n, a.pos, feet(w)])


func piece(pr: AnimProject, at: Vector2, size: Vector2) -> Piece:
	var p := Piece.new()
	p.id = pr.new_id("p")
	p.size = size
	p.pivot = size * 0.5
	p.pos = at
	p.physics = true
	p.layer_id = pr.layers[0].id
	pr.add_piece(p)
	return p


func test_physics() -> void:
	for kind in ["box", "line", "stairs", "ramp"]:
		for solid in [true, false]:
			var pr := AnimProject.create_default()
			pr.layers[0].collision_group = 1
			pr.physics.enabled = true
			pr.physics.friction = 0.9
			var p := piece(pr, Vector2(500, 100), Vector2(50, 40))
			var pts := [Vector2(300, 400), Vector2(700, 430)] if kind != "ramp" else [Vector2(300, 460), Vector2(700, 400)]
			var b := block(kind, pts, solid)
			b.id = "x1"
			pr.blocks.append(b)
			pr.clips[0].length = 100
			var w := PhysicsWorld.new()
			w.setup(pr, pr.clips[0], 0)
			for i in 70: w.step_frame()
			var out := {}
			w.pose(out)
			var o: Vector2 = out[p.id].origin
			if solid:
				check(o.y > 350 and o.y < 440, "%s segura a peça (%s)" % [kind, o])
			else:
				check(o.y > 600, "%s sem colisão deixa cair (%s)" % [kind, o])
	# começa um pouco enfiada: não pode cair através
	var pr := AnimProject.create_default()
	pr.layers[0].collision_group = 1
	pr.physics.enabled = true
	var p := piece(pr, Vector2(500, 384), Vector2(50, 40))
	var b := block("box", [Vector2(300, 400), Vector2(700, 500)])
	b.id = "x1"
	pr.blocks.append(b)
	var w := PhysicsWorld.new()
	w.setup(pr, pr.clips[0], 0)
	for i in 40: w.step_frame()
	var out := {}
	w.pose(out)
	check(absf(out[p.id].origin.y - 380) < 4, "encostada fica em cima (%s)" % out[p.id].origin)


func test_canvas() -> void:
	var w := world([block("box", [Vector2(640, 360), Vector2(1280, 720)])])
	DocOps.resize_canvas(w.project, Vector2i(720, 1280))
	check(w.project.blocks[0].rect().is_equal_approx(Rect2(360, 640, 360, 640)), "a construção acompanha o formato")


func perf() -> void:
	var bs := []
	for i in Limits.MAX_BLOCKS:
		var p := Vector2((i * 37) % 1240, 200 + (i * 53) % 440)
		var b := block(Block.KINDS[i % 4], [p, p + Vector2(60, -40)])
		if b.kind == "line":
			b.points = PackedVector2Array()
			for k in 80: b.points.append(p + Vector2(k * 3, 10 * sin(k)))
		bs.append(b)
	var w := world(bs)
	w.walk = 1.0
	w.advance(DT)
	var t := Time.get_ticks_usec()
	for i in 300: w.advance(DT)
	var ms := (Time.get_ticks_usec() - t) / 300000.0
	print("  200 blocos: %.2f ms por quadro no jogo" % ms)
	check(ms < 4.0, "leve")
	var pr := w.project
	for id in pr.pieces: (pr.pieces[id] as Piece).physics = true
	pr.layers[0].collision_group = 1
	var ph := PhysicsWorld.new()
	check(ph.setup(pr, pr.clips[0], 0) == "", "física com 200 blocos")
	t = Time.get_ticks_usec()
	for i in 24: ph.step_frame()
	print("  física com 200 blocos amontoados: %.2f ms por quadro" % ((Time.get_ticks_usec() - t) / 24000.0))
	for n in [0, 30]:
		pr.blocks.assign(bs.filter(func(b): return b.kind != "line").slice(0, n))
		ph = PhysicsWorld.new()
		ph.setup(pr, pr.clips[0], 0)
		t = Time.get_ticks_usec()
		for i in 24: ph.step_frame()
		print("  física com %d blocos: %.2f ms por quadro" % [n, (Time.get_ticks_usec() - t) / 24000.0])
