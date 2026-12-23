extends SceneTree
## Animações prontas em outras personagens e montagem com outras quantidades de
## peças. Rodar: godot --headless --path . --script res://tests/anim_tests.gd

const CHARS := ["masc_d", "roxa_d", "forte_d", "azul_d", "semcab_d", "preta_lado_d", "preta_costas_d", "sil2_d", "sil_d", "p1_d", "p2_d", "p3_d", "stick_d"]
var fails := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("FALHOU: ", msg)


func _add(id: String) -> AnimProject:
	var pr := AnimProject.create_default()
	ModelLibrary.add(pr, "teste_anim_" + id, id, pr.layers[0].id)
	return pr


func _init() -> void:
	test_same_as_original()
	test_everyone()
	test_views()
	test_middle()
	test_base_follows()
	test_bad()
	test_pieces()
	print("ANIMAR RESULTADO: ", "OK" if fails == 0 else "%d falhas" % fails)
	quit(1 if fails > 0 else 0)


## Na própria Nica, o resultado é a animação original.
func test_same_as_original() -> void:
	for anim in ["nica_twerk", "nica_soco", "nica_espacate", "nica_queda"]:
		var pr := _add("masc_d")
		var rest: Vector2 = pr.pieces[pr.piece_order[0]].scl
		AnimApply.apply(pr, pr.clips[0], "teste_anim_masc_d", pr.piece_order[0], anim, 0)
		var orig := AnimProject.create_default()
		ModelLibrary.add(orig, "teste_anim_orig", anim, orig.layers[0].id)
		var a := {}
		var b := {}
		var rig := Rig.new()
		rig.rebuild(pr)
		var rig2 := Rig.new()
		rig2.rebuild(orig)
		var worst := 0.0
		for f in range(0, pr.clips[0].length, 3):
			rig.solve(pr, pr.clips[0], f, a)
			rig2.solve(orig, orig.clips[0], f, b)
			for i in pr.piece_order.size():
				var turn: float = (a[pr.piece_order[i]] as Transform2D).x.angle_to((b[orig.piece_order[i]] as Transform2D).x)
				worst = maxf(worst, absf(turn))
		print("  %s: maior diferença de giro %.1f graus" % [anim, rad_to_deg(worst)])
		check(worst < deg_to_rad(6.0), "%s igual ao original na Nica" % anim)
		check(rest != Vector2.ZERO, "escala")


func test_everyone() -> void:
	var t := 0
	for id in CHARS:
		var view: String = ModelLibrary.find(id)["view"]
		var base := JSON.stringify(_add(id).to_dict())
		var list := ModelLibrary.animations(view)
		check(list.size() == 9, "nove animações para " + id)
		for m in list:
			var pr: AnimProject = AnimProject.from_dict(JSON.parse_string(base))["project"]
			var dir: String = "teste_anim_" + id
			var c := pr.clips[0]
			var name := "%s em %s" % [m["id"], id]
			var t0 := Time.get_ticks_msec()
			var res := AnimApply.apply(pr, c, dir, pr.piece_order[-1], m["id"], 0) # qualquer peça serve
			t = maxi(t, Time.get_ticks_msec() - t0)
			check(res.has("length") and c.fps == 24 and c.length == int(m["length"]), name)
			var keys := 0
			for pid in c.tracks:
				for prop in c.tracks[pid]:
					for v in (c.tracks[pid][prop] as Track).values:
						keys += 1
						if not is_finite(v):
							check(false, name + ": valor inválido")
			check(keys > 40, name + ": tem movimento")
			var body := AnimApply._measure(pr, AnimApply.family(pr, pr.piece_order[0]), func(p: Piece): return ProjectIO.load_image(dir, p.image))
			var pose := {}
			var low := -INF
			var high := INF
			for f in c.length:
				body.rig.solve(pr, c, f, pose)
				low = maxf(low, body.lowest(pose))
				for pid in body.hull:
					for v in (pose[pid] as Transform2D) * (body.hull[pid] as PackedVector2Array):
						high = minf(high, v.y)
			if not (m["id"] as String).ends_with("_arremesso"):
				check(high > -8.0 and low < pr.canvas.y + 8.0, "%s cabe na altura (%.0f a %.0f)" % [name, high, low])
				check(low > pr.canvas.y * 0.5, name + ": toca o chão")
			check(AnimProject.from_dict(JSON.parse_string(JSON.stringify(pr.to_dict())))["error"] == "", name + ": salva e abre")
	print("  aplicar: até %d ms" % t)


func _flip(pr: AnimProject, dir: String) -> void:
	for id in pr.pieces:
		var p: Piece = pr.pieces[id]
		var im := ProjectIO.load_image("teste_anim_forte_d", p.image)
		im.flip_x()
		ProjectIO.save_image(dir, p.image, im)
		p.pivot.x = p.size.x - p.pivot.x
		p.rot = -p.rot
		p.pos.x = pr.canvas.x - p.pos.x if p.parent_id == "" else -p.pos.x
		p.view = ""


func test_views() -> void:
	# pelas peças: todas as prontas
	for id in CHARS:
		var pr := _add(id)
		var want: String = ModelLibrary.find(id)["view"]
		check(pr.pieces[pr.piece_order[0]].view == want, "modelo %s já vem com a vista" % id)
		check(ViewGuess.from_pieces(pr, pr.piece_order[-1]) == ("frente" if want == "costas" else want), "vista pelas peças: " + id)
	# pelo contorno, nos dois sentidos
	for q in [["masc_frente", "frente"], ["fem_t", "frente"], ["sil_t", "frente"], ["bracos", "frente"], ["masc_lado", "lado_d"], ["masc_lado2", "lado_d"], ["preta_lado", "lado_d"], ["azul_lado", "lado_d"]]:
		var img := (load("res://models/%s/%s.png" % [q[0], ModelLibrary.find(q[0])["parts"][0]["key"]]) as Texture2D).get_image()
		if img.is_compressed():
			img.decompress()
		var b := BaseOps.from_image(img)
		check(b.view == q[1], "vista pelo contorno: %s = %s" % [q[0], b.view])
		img.flip_x()
		check(BaseOps.from_image(img).view == ("lado_e" if q[1] == "lado_d" else q[1]), "contorno espelhado: " + q[0])
		check(BaseShape.from_dict(JSON.parse_string(JSON.stringify(b.to_dict()))).view == q[1], "a base guarda a vista")
	# quem olha para a esquerda recebe a animação espelhada
	var a := _add("forte_d")
	var c := _add("forte_d")
	_flip(c, "teste_anim_flip")
	check(ViewGuess.of_character(c, c.piece_order[0]) == "lado_e", "identifica quem olha para a esquerda")
	AnimApply.apply(a, a.clips[0], "teste_anim_forte_d", a.piece_order[0], "lado_soco", 0)
	AnimApply.apply(c, c.clips[0], "teste_anim_flip", c.piece_order[0], "lado_soco", 0)
	var rig := Rig.new()
	rig.rebuild(a)
	var pa := {}
	var pc := {}
	var worst := 0.0
	for f in range(0, 36, 3):
		rig.solve(a, a.clips[0], f, pa)
		rig.solve(c, c.clips[0], f, pc)
		for i in a.piece_order.size():
			var v: Vector2 = (pa[a.piece_order[i]] as Transform2D).origin
			var w: Vector2 = (pc[c.piece_order[i]] as Transform2D).origin
			worst = maxf(worst, Vector2(a.canvas.x - v.x, v.y).distance_to(w))
	print("  espelhada: diferença máxima %.1f" % worst)
	check(worst < 12.0, "animação espelhada")
	# de lado, os dois joelhos dobram para a frente
	var pr := _add("preta_lado_d")
	AnimApply.apply(pr, pr.clips[0], "teste_anim_preta_lado_d", pr.piece_order[0], "lado_twerk", 0)
	var by := AutoRig.parts_of(pr, pr.piece_order)
	rig.rebuild(pr)
	rig.solve(pr, pr.clips[0], 0, pa)
	for q in [["ce", "pe"], ["cd", "pd"]]:
		check((pa[by[q[1]]] as Transform2D).origin.x > (pa[by[q[0]]] as Transform2D).origin.x + 20.0, "joelho para a frente: " + q[0])
	# a escolha da pessoa vale mais, é salva, e valor estranho é ignorado
	pr.pieces[pr.piece_order[0]].view = "frente"
	var d := pr.to_dict()
	check(ViewGuess.of_character(AnimProject.from_dict(JSON.parse_string(JSON.stringify(d)))["project"], pr.piece_order[3]) == "frente", "vista escolhida é salva")
	d["pieces"][0]["view"] = "../x"
	check(ViewGuess.of_character(AnimProject.from_dict(JSON.parse_string(JSON.stringify(d)))["project"], pr.piece_order[3]) == "lado_d", "vista inválida volta à automática")


## Emendar: o que vem antes e depois do trecho não muda.
func test_middle() -> void:
	var pr := _add("azul_d")
	var c := pr.clips[0]
	var dir := "teste_anim_azul_d"
	var id := pr.piece_order[0]
	AnimApply.apply(pr, c, dir, id, "nica_twerk", 0)
	var rig := Rig.new()
	rig.rebuild(pr)
	var before := []
	for f in 24:
		var pose := {}
		rig.solve(pr, c, f, pose)
		before.append(pose)
	var res := AnimApply.apply(pr, c, dir, id, "nica_soco", 24)
	check(res["start"] == 24 and c.length == 60, "emenda no fim aumenta a duração")
	var worst := 0.0
	for f in 24:
		var pose := {}
		rig.solve(pr, c, f, pose)
		for k in pose:
			worst = maxf(worst, (pose[k] as Transform2D).origin.distance_to((before[f][k] as Transform2D).origin))
	check(worst < 0.5, "o trecho anterior continua igual (%.2f)" % worst)
	c.fps = 12
	res = AnimApply.apply(pr, c, dir, id, "nica_twerk", 40)
	check(res["length"] == 12 and c.fps == 12, "adapta ao FPS do projeto")


## Se a personagem diminui para caber, a silhueta dela diminui junto.
func test_base_follows() -> void:
	var pr := _add("azul_d")
	pr.base = BaseOps.from_pieces(pr, "teste_anim_azul_d")
	var res := AnimApply.apply(pr, pr.clips[0], "teste_anim_azul_d", pr.piece_order[0], "nica_pulo", 0)
	check(res["scale"] < 0.95, "pulo reduz quem ocupa a folha toda")
	var now := BaseOps.from_pieces(pr, "teste_anim_azul_d").rect()
	check(now.position.distance_to(pr.base.rect().position) < 2.0 and now.end.distance_to(pr.base.rect().end) < 2.0, "a base acompanha")


func test_bad() -> void:
	var pr := _add("azul_d")
	var c := pr.clips[0]
	var was := JSON.stringify(pr.to_dict())
	check(AnimApply.apply(pr, c, "teste_anim_azul_d", pr.piece_order[0], "nada", 0).has("error"), "animação inexistente")
	check(AnimApply.apply(pr, c, "teste_anim_azul_d", "nada", "nica_soco", 0).has("error"), "peça inexistente")
	pr.layers[0].locked = true
	check(AnimApply.apply(pr, c, "teste_anim_azul_d", pr.piece_order[0], "nica_soco", 0).has("error"), "camada travada")
	pr.layers[0].locked = false
	check(JSON.stringify(pr.to_dict()) == was, "erro não muda nada")
	var one := AnimProject.create_default()
	var p := Piece.new()
	p.id = "a"
	one.add_piece(p)
	check(AnimApply.apply(one, one.clips[0], "teste_anim_x", "a", "nica_soco", 0).has("error"), "peça solta não é personagem")


## Reconhecer e montar com outras quantidades.
func test_pieces() -> void:
	for q in [["Mão E", "he"], ["pé direito", "fd"], ["Corpo", "corpo"], ["Perna E", "pe"], ["Peruca D", ""]]:
		check(AutoRig.guess_slot(q[0]) == q[1], "nome " + q[0])
	for id in ["masc_d", "semcab_d", "p3_d", "p2_d"]: # 9 a 11 partes
		var pr := _add(id)
		var dir: String = "teste_anim_" + id
		pr.base = BaseOps.from_pieces(pr, dir)
		var by := AutoRig.parts_of(pr, pr.piece_order)
		var parts := {}
		for k in by:
			parts[k] = {"id": by[k], "image": ProjectIO.load_image(dir, pr.pieces[by[k]].image)}
		if id in ["masc_d", "semcab_d"]:
			var got := AutoRig.classify(parts.values().map(func(q): return AutoRig.shape_of(q["image"])), pr.base, AutoRig.measure(pr.base))
			check(got == parts.keys(), "reconhece as peças de %s: %s" % [id, got])
		var res := AutoRig.assemble(pr, dir, pr.base, parts, true)
		print("  %s: %d partes, %.1f%% dentro, %.1f%% preenchida" % [id, by.size(), res["inside"] * 100, res["filled"] * 100])
		check(res["inside"] > 0.99 and res["filled"] > 0.9, "monta " + id)
		check(Rig.new().rebuild(pr) == "", "sem ciclo")
		var root: String = by["corpo"] if by.has("corpo") else by["quadril"]
		for k in by:
			check(AnimApply.family(pr, by[k])[0] == root, "%s: %s presa ao corpo" % [id, k])
	# desenhos que sobram não atrapalham; poucos desenhos não são adivinhados
	var pr := _add("masc_d")
	pr.base = BaseOps.from_pieces(pr, "teste_anim_masc_d")
	var f := AutoRig.measure(pr.base)
	var shapes := pr.piece_order.map(func(k): return AutoRig.shape_of(ProjectIO.load_image("teste_anim_masc_d", pr.pieces[k].image)))
	var hair := Image.create_empty(500, 30, false, Image.FORMAT_RGBA8)
	hair.fill(Color.BLACK)
	var more := shapes + [AutoRig.shape_of(hair)]
	var got := AutoRig.classify(more, pr.base, f)
	check(got[-1] == "" and got.slice(0, 11) == ["quadril", "tronco", "cabeca", "be", "ae", "bd", "ad", "ce", "pe", "cd", "pd"], "12 desenhos: o acessório sobra %s" % [got])
	check(AutoRig.classify(shapes.slice(0, 4), pr.base, f).all(func(k): return k == ""), "4 desenhos: não adivinha")
	check(AutoRig.classify([null, null, null, null, null, null], pr.base, f).size() == 6, "desenhos vazios")
	# trocar de papel
	var a := pr.piece_order[0]
	var b := pr.piece_order[2]
	AutoRig.set_slot(pr, a, "cabeca")
	check(AutoRig.slot_of(pr.pieces[a]) == "cabeca" and AutoRig.slot_of(pr.pieces[b]) == "quadril", "corrigir uma peça troca as duas")
