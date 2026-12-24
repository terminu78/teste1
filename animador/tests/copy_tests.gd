extends SceneTree
## godot --headless --path . --script res://tests/copy_tests.gd
## Copiar, recortar, colar e inverter peças.

const DIR := "teste_copia"
var fails := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("FALHOU: ", msg)


func _init() -> void:
	test_paste()
	test_cut()
	test_flip("roxa_d")
	test_flip("preta_lado_d")
	test_flip_part()
	test_flip_mesh()
	print("COPIAR RESULTADO: ", "OK" if fails == 0 else "%d falhas" % fails)
	quit(1 if fails else 0)


func proj(model: String) -> AnimProject:
	var p := AnimProject.create_default()
	p.clips[0].length = 48
	var res := ModelLibrary.add(p, DIR, model, p.layers[0].id)
	check(not res.has("error"), "modelo %s" % model)
	return p


func part(p: AnimProject, k: String) -> String:
	return AutoRig.parts_of(p, AnimApply.family(p, p.piece_order[0]))[k]


func pose(p: AnimProject, f := 0.0) -> Dictionary:
	return CopyOps._pose(p, p.clips[0], f)


func test_paste() -> void:
	var p := proj("roxa_d")
	var c := p.clips[0]
	var hand := part(p, "ae")
	c.set_key(hand, "r", 0, 0.1)
	c.set_key(hand, "r", 10, 0.7)
	c.set_key(hand, "x", 3, 5.0)
	var n := p.pieces.size()
	var t := LayerOps.tree(p, hand).size()
	var data := CopyOps.copy(p, c, 0, DIR, hand)
	var r := CopyOps.paste(p, c, 0, DIR, data, 20.0, p.layers[0].id)
	check(not r.has("error") and p.pieces.size() == n + t, "cola a peça e as presas")
	var np: Piece = p.pieces[r["id"]]
	check(np.parent_id == (p.pieces[hand] as Piece).parent_id, "continua presa ao mesmo master")
	check(np.image != (p.pieces[hand] as Piece).image and ProjectIO.load_image(DIR, np.image) != null, "imagem própria")
	check(c.track(np.id, "r").times == c.track(hand, "r").times, "leva as chaves")
	for f in [0.0, 3.0, 10.0]:
		var d: Vector2 = (pose(p, f)[np.id] as Transform2D).origin - (pose(p, f)[hand] as Transform2D).origin
		check(absf(d.length() - Vector2(20, 20).length()) < 0.5, "deslocada 20 na folha (frame %d: %s)" % [f, d])
	check(AnimProject.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))["project"] != null, "projeto colado reabre")
	var had := p.pieces.size()
	CopyOps.paste(p, c, 0, DIR, CopyOps.copy(p, c, 0, DIR, p.piece_order[0]), 20.0, p.layers[0].id)
	var order := p.draw_order()
	check(order.slice(0, had).all(func(k): return p.piece_order.find(k) < had), "personagem colada fica inteira na frente")
	# outro projeto: a peça fica solta, onde estava
	var q := AnimProject.create_default()
	var w: Transform2D = pose(p)[hand]
	data["parent"] = "?"
	data["outer"] = {}
	r = CopyOps.paste(q, q.clips[0], 0, DIR, data, 0.0, q.layers[0].id)
	check((pose(q)[r["id"]] as Transform2D).is_equal_approx(w), "em outro projeto aparece no mesmo lugar")


func test_cut() -> void:
	var p := proj("roxa_d")
	var c := p.clips[0]
	var arm := part(p, "be")
	var up := (p.pieces[arm] as Piece).parent_id
	var at: Vector2 = (pose(p)[arm] as Transform2D).origin
	var s := ScrewOps.add(p, c, 0, [arm, up] as Array[String], at, 1, up)
	check(not s.has("error"), "parafuso no ombro")
	var before := pose(p)
	var n := p.pieces.size()
	var h := History.new(DIR)
	var data := CopyOps.copy(p, c, 0, DIR, arm)
	h.begin(p, "Recortar")
	CopyOps.remove(p, arm)
	h.commit(p)
	check(p.pieces.size() == n - data["pieces"].size() and p.screws.is_empty(), "recorta a peça, as presas e o parafuso")
	var r := CopyOps.paste(p, c, 0, DIR, data, 0.0, p.layers[0].id)
	check(p.pieces.size() == n and p.screw_of(r["id"]) != null, "colar devolve o parafuso")
	check((pose(p)[r["id"]] as Transform2D).is_equal_approx(before[arm]), "volta ao mesmo lugar")
	h.undo(p)
	check(p.pieces.size() == n and p.pieces.has(arm) and p.screws.size() == 1, "desfazer o recorte")


## Cada peça desenhada tem de ser o espelho da original, em todos os frames.
func mirrored(p: AnimProject, q: AnimProject, axis: float, what: String) -> void:
	var worst := 0.0
	for f in range(0, p.clips[0].length, 5):
		var a := pose(p, f)
		var b := pose(q, f)
		for k in p.piece_order:
			var s: Piece = p.pieces[k]
			var t: Piece = q.pieces[k]
			for u in [Vector2.ZERO, Vector2(1, 0), Vector2(0, 1)]:
				var v: Vector2 = (a[k] as Transform2D) * (u * s.size - s.pivot)
				var w: Vector2 = (b[k] as Transform2D) * (Vector2(1.0 - u.x, u.y) * t.size - t.pivot)
				worst = maxf(worst, Vector2(2.0 * axis - v.x, v.y).distance_to(w))
	check(worst < 0.05, "%s: espelho exato (erro %.3f)" % [what, worst])


func test_flip(model: String) -> void:
	var p := proj(model)
	var root: String = p.piece_order[0]
	var side := ViewGuess.of_character(p, root)
	var anim: String = ModelLibrary.animations(side)[0]["id"]
	AnimApply.apply(p, p.clips[0], DIR, root, anim, 0)
	p.clips[0].set_key(root, "x", 0, 300.0)
	p.clips[0].set_key(root, "x", 20, 420.0)
	var q: AnimProject = AnimProject.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))["project"]
	var t := Time.get_ticks_msec()
	check(not CopyOps.flip(q, q.clips[0], 5, DIR, root).has("error"), "inverte")
	print("  inverter %s: %d ms" % [model, Time.get_ticks_msec() - t])
	mirrored(p, q, (pose(p, 5)[root] as Transform2D).origin.x, model)
	var img := ProjectIO.load_image(DIR, (p.pieces[root] as Piece).image)
	img.flip_x()
	check(img.get_data() == ProjectIO.load_image(DIR, (q.pieces[root] as Piece).image).get_data(), "imagem espelhada")
	var now := ViewGuess.of_character(q, root)
	check(now == {"lado_d": "lado_e", "lado_e": "lado_d"}.get(side, side), "vista passa a ser a do outro lado (%s)" % now)
	for k in q.pieces:
		check((q.pieces[k] as Piece).scl.x * (p.pieces[k] as Piece).scl.x > 0.0, "sem escala negativa")
	# a animação pronta continua valendo: braço de cada lado aponta para o seu lado
	check(not AnimApply.apply(q, q.clips[0], DIR, root, anim, 0).has("error"), "animação pronta na invertida")
	var fresh := proj(model)
	AnimApply.apply(fresh, fresh.clips[0], DIR, fresh.piece_order[0], anim, 0)
	for m in [["be", "ae"], ["bd", "ad"], ["ce", "pe"], ["cd", "pd"]]:
		var a := aim(q, m, 6)
		var b := aim(fresh, m, 6)
		if ViewGuess.is_side(side):
			b.x = -b.x
		check(absf(a.angle_to(b)) < 0.4, "%s: %s anima para o lado certo (%.2f)" % [model, m[0], a.angle_to(b)])
	if not ViewGuess.is_side(side):
		check(signf((pose(q)[part(q, "be")] as Transform2D).origin.x - (pose(q)[part(q, "bd")] as Transform2D).origin.x)
			== signf((pose(p)[part(p, "be")] as Transform2D).origin.x - (pose(p)[part(p, "bd")] as Transform2D).origin.x), "braço E continua do lado E")
	# duas vezes = como era
	var z: AnimProject = AnimProject.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))["project"]
	for i in 2:
		CopyOps.flip(z, z.clips[0], 5, DIR, root)
	var same := true
	for f in [0.0, 7.0, 20.0]:
		var a := pose(p, f)
		var b := pose(z, f)
		for k in a:
			same = same and (a[k] as Transform2D).origin.distance_to((b[k] as Transform2D).origin) < 0.02
	check(same, "inverter duas vezes volta ao original")


func aim(p: AnimProject, m: Array, f: float) -> Vector2:
	var a := pose(p, f)
	return (a[part(p, m[1])] as Transform2D).origin - (a[part(p, m[0])] as Transform2D).origin


func test_flip_part() -> void:
	for sideways in [true, false]:
		var p := proj("roxa_d")
		var arm := part(p, "be")
		(p.pieces[LayerOps.tree(p, arm)[-1]] as Piece).inherit_rotation = false
		var a := pose(p)
		var q: AnimProject = AnimProject.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))["project"]
		CopyOps.flip(q, q.clips[0], 0, DIR, arm, sideways)
		var b := pose(q)
		var x: Transform2D = a[arm]
		var m := x * Transform2D(0.0, Vector2(-1, 1) if sideways else Vector2(1, -1), 0.0, Vector2.ZERO) * x.affine_inverse()
		check((b[arm] as Transform2D).is_equal_approx(x), "presa: âncora e giro não mudam")
		for k in LayerOps.tree(p, arm):
			var s: Piece = p.pieces[k]
			var t: Piece = q.pieces[k]
			var v: Vector2 = m * ((a[k] as Transform2D) * -s.pivot)
			var w: Vector2 = (b[k] as Transform2D) * ((Vector2(t.size.x, 0) if sideways else Vector2(0, t.size.y)) - t.pivot)
			check(v.distance_to(w) < 0.05, "presa: %s vira junto (%.2f)" % [s.name, v.distance_to(w)])


func test_flip_mesh() -> void:
	var p := proj("roxa_d")
	var id: String = p.piece_order[0]
	var x: Piece = p.pieces[id]
	x.mesh = PieceMesh.create(3, 2)
	x.mesh.hard[0] = 7
	var sh := PackedVector2Array()
	sh.resize(x.mesh.count())
	sh[0] = Vector2(4, 9)
	p.clips[0].set_key(id, "m", 2, sh)
	CopyOps.flip(p, p.clips[0], 0, DIR, id)
	check(x.mesh.hard[3] == 7 and x.mesh.hard[0] == PieceMesh.NORMAL, "dureza espelhada")
	check((p.clips[0].track(id, "m") as DeformTrack).shapes[0][3] == Vector2(-4, 9), "forma espelhada")
