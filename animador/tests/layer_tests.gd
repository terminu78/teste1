extends SceneTree
## godot --headless --path . --script res://tests/layer_tests.gd
## Camadas, parafusos, cola, boneco e gravação ao vivo.

const DIR := "teste_camadas"
var fails := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("FALHOU: ", msg)


func _init() -> void:
	test_screw()
	test_reach()
	test_pins()
	test_glue()
	test_glue_body()
	test_copy_and_send()
	test_split()
	test_rider()
	test_live()
	test_puppet()
	test_bad_files()
	perf()
	print("CAMADAS RESULTADO: ", "OK" if fails == 0 else "%d falhas" % fails)
	quit(1 if fails else 0)


func proj(layers := 1) -> AnimProject:
	var p := AnimProject.create_default()
	p.clips[0].length = 48
	p.clips[0].fps = 24
	for i in range(1, layers):
		p.add_layer("C%d" % (i + 1))
	return p


func add(p: AnimProject, id: String, pos: Vector2, size := Vector2(100, 100), layer := 0, parent := "") -> Piece:
	var x := Piece.new()
	x.id = id
	x.name = id
	x.size = size
	x.pivot = size * 0.5
	x.pos = pos
	x.layer_id = p.layers[layer].id
	x.parent_id = parent
	p.add_piece(x)
	return x


func pose(p: AnimProject, frame := 0.0) -> Dictionary:
	return ScrewOps._pose(p, p.clips[0], frame)


## Onde cada imagem aparece (não depende de onde está a âncora).
func look(p: AnimProject) -> Dictionary:
	var out := pose(p)
	for id in out:
		out[id] = (out[id] as Transform2D).translated_local(-p.pieces[id].pivot)
	return out


func same(a: Dictionary, b: Dictionary, tol := 0.05) -> bool:
	for id in a:
		if not b.has(id):
			return false
		var x: Transform2D = a[id]
		var y: Transform2D = b[id]
		for v in [Vector2.ZERO, Vector2(80, 0), Vector2(0, 80)]:
			if (x * v).distance_to(y * v) > tol:
				return false
	return true


func screw(p: AnimProject, at: Vector2, reach: int) -> Dictionary:
	var ids := ScrewOps.within(p, ScrewOps.under(p, DIR, pose(p), at), reach)
	return ScrewOps.add(p, p.clips[0], 0.0, ids, at, reach)


## Coxa, canela e pé: dois parafusos simples; as imagens não saem do lugar.
func leg(p: AnimProject, layer := 0) -> void:
	add(p, "coxa", Vector2(300, 200), Vector2(80, 200), layer)
	add(p, "canela", Vector2(300, 370), Vector2(60, 200), layer)
	add(p, "pe", Vector2(330, 470), Vector2(120, 50), layer)


func test_screw() -> void:
	var p := proj()
	leg(p)
	p.clips[0].set_key("canela", "x", 0, 300.0)
	var before := look(p)
	var r := screw(p, Vector2(300, 285), 1)
	check(r.has("id"), "parafusa coxa e canela")
	check(screw(p, Vector2(300, 460), 1).has("id"), "parafusa canela e pé")
	check(same(before, look(p)), "parafusar não move nada")
	check(p.pieces["canela"].parent_id == "coxa" and p.pieces["pe"].parent_id == "canela", "pé preso à canela, canela presa à coxa")
	check(p.clips[0].track("canela", "x") == null, "peça parafusada perde as chaves de posição")
	p.pieces["coxa"].rot = 0.7
	p.pieces["canela"].rot = -0.4
	var xf := pose(p)
	var s := p.screw_by_id(r["id"])
	var a := ScrewOps.position(p, xf, s)
	var c: Piece = p.pieces["canela"]
	check(a.distance_to((xf["canela"] as Transform2D).origin) < 0.01, "girando, o parafuso continua unindo as duas")
	ScrewOps.move(p, p.clips[0], 0.0, s, a + Vector2(15, 20))
	check(ScrewOps.position(p, pose(p), s).distance_to(a + Vector2(15, 20)) < 0.01, "arrastar muda o ponto")
	check(c.pivot != Vector2(30, 100), "âncora acompanha o parafuso")
	var d: Dictionary = JSON.parse_string(JSON.stringify(p.to_dict()))
	var q: AnimProject = AnimProject.from_dict(d)["project"]
	check(q.screws.size() == 2 and same(pose(p), pose(q)), "salva e abre com os parafusos")
	var kept := look(p)
	ScrewOps.remove(p, s, 0.0)
	check(p.screws.size() == 1 and c.parent_id == "" and same(kept, look(p)), "tirar o parafuso solta no lugar")
	p.remove_piece("pe")
	check(p.screws.is_empty(), "apagar a peça leva o parafuso")
	check(screw(p, Vector2(300, 120), 1).has("error"), "uma peça só não parafusa")


func test_reach() -> void:
	for want in [[Screw.ALL, 4], [2, 2], [3, 3], [1, 0]]:
		var p := proj(4)
		for i in 4:
			add(p, "k%d" % i, Vector2(300, 300), Vector2(100, 100 + 20 * i), i)
		var r := screw(p, Vector2(300, 300), want[0])
		if want[1] == 0:
			check(r.has("error"), "parafuso simples não passa da camada")
			continue
		var s := p.screw_by_id(r["id"])
		check(s.members().size() == want[1] and s.members().has("k3"), "alcance %d prende %d" % want)
		if want[0] == 2:
			var r2 := ScrewOps.set_reach(p, p.clips[0], 0.0, DIR, s, Screw.ALL)
			check(r2.has("id") and p.screws.size() == 1 and p.screws[0].members().size() == 4, "aumenta o alcance depois")
			r2 = ScrewOps.set_reach(p, p.clips[0], 0.0, DIR, p.screws[0], 3)
			check(p.screws[0].members().size() == 3 and not p.screws[0].members().has("k0"), "diminui o alcance")


## Três barras em triângulo: a terceira ligação fecha o laço e vale na física.
func test_pins() -> void:
	var p := proj()
	add(p, "a", Vector2(300, 200), Vector2(220, 30))
	add(p, "b", Vector2(250, 290), Vector2(220, 30)).rot = 1.1
	add(p, "c", Vector2(350, 290), Vector2(220, 30)).rot = -1.1
	for k in p.pieces:
		p.pieces[k].physics = true
	var xf := pose(p)
	var before := look(p)
	var tips := [(xf["b"] as Transform2D) * Vector2(-95, 0), (xf["c"] as Transform2D) * Vector2(95, 0), Vector2(300, 385)]
	ScrewOps.add(p, p.clips[0], 0.0, ["a", "b"] as Array[String], tips[0], 1)
	ScrewOps.add(p, p.clips[0], 0.0, ["a", "c"] as Array[String], tips[1], 1)
	var r := ScrewOps.add(p, p.clips[0], 0.0, ["b", "c"] as Array[String], tips[2], 1)
	var s := p.screw_by_id(r["id"])
	check(s.pins.size() == 1 and same(before, look(p)), "laço vira ponto extra")
	var w := PhysicsWorld.new()
	w.setup(p, p.clips[0], 0)
	var worst := 0.0
	var out := {}
	for i in 47:
		w.step_frame()
		w.pose(out)
		var k: String = s.pins.keys()[0]
		worst = maxf(worst, ScrewOps.position(p, out, s).distance_to((out[k] as Transform2D) * (s.pins[k] - p.pieces[k].pivot)))
	print("  laço de três peças: folga máxima %.2f px" % worst)
	check(worst < 4.0, "laço fica fechado na queda")
	check((out["a"] as Transform2D).origin.y > 400, "o triângulo caiu")


func test_glue() -> void:
	var p := proj()
	add(p, "a", Vector2(200, 200))
	add(p, "b", Vector2(260, 200))
	p.clips[0].set_key("b", "r", 5, 1.0)
	var before := look(p)
	var r := ScrewOps.glue(p, p.clips[0], 0.0, ["b", "a"] as Array[String])
	check(r.get("id") == "b" and p.pieces["b"].glued and same(before, look(p)), "cola sem mover")
	check(not p.clips[0].tracks.has("b"), "colada não se mexe sozinha")
	check(ScrewOps.glue_root(p, "b") == "a", "quem comanda é a de trás")
	check(AnimProject.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))["project"].pieces["b"].glued, "salva a cola")
	ScrewOps.unglue(p, "b", 0.0)
	check(not p.pieces["b"].glued and p.pieces["b"].parent_id == "" and same(before, look(p)), "descola no lugar")
	check(ScrewOps.glue(p, p.clips[0], 0.0, ["a"] as Array[String]).has("error"), "cola pede duas")


## Colada, a peça vira parte do corpo: bate com o contorno dela e não abre folga.
func test_glue_body() -> void:
	var p := proj()
	p.layers[0].collision_group = Layer.OWN
	add(p, "a", Vector2(300, 200), Vector2(60, 60)).physics = true
	add(p, "b", Vector2(300, 320), Vector2(60, 200)).physics = true
	add(p, "chao", Vector2(300, 640), Vector2(600, 60))
	ScrewOps.glue(p, p.clips[0], 0.0, ["b", "a"] as Array[String])
	p.physics.bounds = PhysicsSettings.Bounds.NONE
	var w := PhysicsWorld.new()
	w.setup(p, p.clips[0], 0)
	var rel := (pose(p)["a"] as Transform2D).affine_inverse() * (pose(p)["b"] as Transform2D)
	var out := {}
	for i in 40:
		w.step_frame()
	w.pose(out)
	check(((out["a"] as Transform2D).affine_inverse() * (out["b"] as Transform2D)).origin.distance_to(rel.origin) < 0.01, "coladas não se separam")
	var low := (out["b"] as Transform2D) * Vector2(0, 100)
	check(absf(low.y - 610.0) < 4.0, "a parte colada apoia no bloco (y %.1f)" % low.y)


func test_copy_and_send() -> void:
	var p := proj(3)
	add(p, "quadril", Vector2(300, 120), Vector2(140, 90), 1)
	leg(p, 0)
	p.pieces["coxa"].name = "Coxa E"
	screw(p, Vector2(300, 285), 1)
	screw(p, Vector2(300, 460), 1)
	var r := screw(p, Vector2(300, 130), Screw.ALL)
	check(p.pieces["coxa"].parent_id == "quadril" or p.pieces["quadril"].parent_id == "coxa", "perna no quadril")
	if p.pieces["coxa"].parent_id != "quadril":
		ScrewOps.remove(p, p.screw_by_id(r["id"]), 0.0)
		ScrewOps.add(p, p.clips[0], 0.0, ["coxa", "quadril"] as Array[String], Vector2(300, 130), Screw.ALL, "quadril")
	var before := look(p)
	var c := LayerOps.copy_tree(p, DIR, "coxa")
	check(c.get("count") == 3 and p.pieces.size() == 7, "copia a perna inteira")
	check(p.pieces[c["id"]].name == "Coxa D", "a cópia vira o outro lado: " + p.pieces[c["id"]].name)
	check((look(p)[c["id"]] as Transform2D).origin.distance_to((before["coxa"] as Transform2D).origin) < 0.01, "cópia no mesmo lugar")
	check(p.screws.size() == 5 and p.pieces[c["id"]].parent_id == "quadril", "parafusos copiados")
	LayerOps.send(p, c["id"], p.layers[2].id)
	check(p.layer_pieces(p.layers[2].id).size() == 3 and p.layer_pieces(p.layers[0].id).size() == 3 and p.layer_pieces(p.layers[1].id).size() == 1, "uma perna em cada camada, quadril no meio")
	check(same(before, look(p)), "mudar de camada não move")
	p.clean_links()
	check(p.screws.size() == 5, "ligações válidas")


func test_split() -> void:
	for id in ["masc_d", "forte_d", "azul_d", "semcab_d", "preta_lado_d", "sil_d", "p1_d", "roxa_d", "roxa_sentada_d", "roxa_apoio_d"]:
		var p := AnimProject.create_default()
		var root: String = ModelLibrary.add(p, DIR, id, p.layers[0].id)["id"]
		var before := look(p)
		var r := LayerOps.split(p, root)
		check(r.has("front"), "%s separa: %s" % [id, r])
		if not r.has("front"):
			continue
		check(same(before, look(p)) and p.layers.size() == 3, id + " não muda de pose")
		check(p.layers.all(func(l): return p.layer_pieces(l.id).size() >= 1), id + " usa as três camadas")
		check(not p.can_collide(p.layers[0].id, p.layers[2].id) and p.can_collide(p.layers[1].id, p.layers[1].id), id + " camadas não se batem")


## Cavaleiro: o quadril (camada 2) assenta na sela; as pernas (1 e 3) descem dos dois lados.
func test_rider() -> void:
	var p := proj(3)
	for l in p.layers:
		l.collision_group = Layer.OWN
	add(p, "sela", Vector2(400, 480), Vector2(500, 140), 1)
	add(p, "quadril", Vector2(400, 200), Vector2(120, 80), 1).physics = true
	for i in [0, 2]:
		var t := add(p, "coxa%d" % i, Vector2(0, 20), Vector2(50, 170), i, "quadril")
		t.pivot = Vector2(25, 15)
		t.physics = true
		var c := add(p, "canela%d" % i, Vector2(0, 60), Vector2(40, 170), i, "coxa%d" % i)
		c.pivot = Vector2(20, 15)
		c.pos = Vector2(0, 140)
		c.physics = true
	var w := PhysicsWorld.new()
	check(w.setup(p, p.clips[0], 0) == "", "simula o cavaleiro")
	for i in 47:
		w.step_frame()
	var out := {}
	w.pose(out)
	var bottom := ((out["quadril"] as Transform2D) * Vector2(0, 40)).y
	check(absf(bottom - 410.0) < 5.0, "quadril assenta na sela (y %.1f)" % bottom)
	for i in [0, 2]:
		check(((out["canela%d" % i] as Transform2D) * Vector2(0, 100)).y > 480.0, "perna %d desce ao lado da sela" % i)


## O que a pessoa fez com o dedo é o que toca depois.
func test_live() -> void:
	var p := proj()
	p.clips[0].length = 12
	leg(p)
	screw(p, Vector2(300, 285), 1)
	screw(p, Vector2(300, 460), 1)
	for k in p.pieces:
		p.pieces[k].physics = true
	var b := PhysicsBaker.new()
	check(b.begin_live(p, p.clips[0], 4, 60) == "", "começa ao vivo")
	var w := b.world
	var seen := {}
	check(w.grab(0, "coxa", Vector2(300, 130)), "agarra")
	for i in 62:
		w.drag(0, Vector2(300 + i * 5, 130 + 60 * sin(i * 0.3)))
		if i == 45:
			w.drop(0)
		if not w.finished():
			w.step_frame()
		var now := {}
		w.pose(now)
		seen[roundi(w.frame)] = now
	check(w.finished(), "para no limite")
	check((seen[40]["coxa"] as Transform2D).origin.x > 380.0, "a peça seguiu o dedo")
	check(b.apply() == "" and p.clips[0].length == 65, "guarda e aumenta o clipe (%d)" % p.clips[0].length)
	var worst := 0.0
	for f in range(6, 64):
		var q := pose(p, f)
		for k in seen[f]:
			worst = maxf(worst, (q[k] as Transform2D).origin.distance_to((seen[f][k] as Transform2D).origin))
	print("  gravação ao vivo: diferença máxima %.2f px" % worst)
	check(worst < 3.0, "a gravação reproduz o movimento")
	check(AnimProject.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))["error"] == "", "gravação salva e abre")


## Marionete numa personagem pronta: quadril na mão, o resto balança.
func test_puppet() -> void:
	for id in ["masc_d", "roxa_d"]:
		var p := AnimProject.create_default()
		var root: String = ModelLibrary.add(p, DIR, id, p.layers[0].id)["id"]
		LayerOps.set_doll(p, root, LayerOps.Doll.PUPPET)
		check(not p.pieces[root].physics and p.pieces.values().filter(func(q): return q.physics).size() == p.pieces.size() - 1, id + " vira marionete")
		var b := PhysicsBaker.new()
		check(b.begin_live(p, p.clips[0], 0, 48) == "", id + " ao vivo")
		var start := pose(p)
		var at := (start[root] as Transform2D).origin
		b.world.grab(1, root, at)
		var far := 0.0
		var out := {}
		var steps := 0
		while not b.world.finished() and steps < 5000:
			steps += 1
			b.world.drag(1, at + Vector2(minf(b.world.frame, 24.0) * 8.0, 0))
			b.world.advance(1.0 / 60.0)
			b.world.pose(out)
			for k in out:
				far = maxf(far, (out[k] as Transform2D).origin.distance_to((out[root] as Transform2D).origin))
		check((out[root] as Transform2D).origin.distance_to(at + Vector2(192, 0)) < 3.0, id + ": o quadril ficou onde foi solto")
		check(far < 600.0, id + " não se desmonta (%.0f)" % far)
		check(b.apply() == "" and p.clips[0].tracks.has(root), id + " grava o quadril")
		var w := PhysicsWorld.new()
		w.setup(p, p.clips[0], 0)
		var trunk: String = p.piece_order[1]
		var c := (start[trunk] as Transform2D).origin
		check(w.grab(0, trunk, c) and w._grabs[0][0].id == root, id + ": puxar o tronco leva o corpo")
		w.drop(0)
		for i in 240: # os braços balançam como pêndulo até assentar
			w.step_frame()
		var rest := {}
		w.pose(rest)
		var shake := 0.0
		for i in 12:
			w.step_frame()
			w.pose(out)
			for k in out:
				shake = maxf(shake, (out[k] as Transform2D).origin.distance_to((rest[k] as Transform2D).origin))
		print("  %s parada: tremor de %.2f px" % [id, shake])
		check(shake < 1.0, id + " fica quieta sem ninguém puxar")
		LayerOps.set_doll(p, root, LayerOps.Doll.NONE)
		check(p.pieces.values().all(func(q): return not q.physics), id + " volta ao normal")


func test_bad_files() -> void:
	var p := proj()
	leg(p)
	screw(p, Vector2(300, 285), 1)
	var good: Dictionary = JSON.parse_string(JSON.stringify(p.to_dict()))
	for bad in [5, [5], [{"id": "../x", "hub": "coxa"}], [{"id": "s1", "hub": "coxa", "hung": 3}], [{"id": "s1", "hub": "coxa", "pins": [[1, 2, 3]]}],
			[{"id": "s1", "hub": "coxa", "hung": ["canela"]}, {"id": "s1", "hub": "coxa", "hung": ["canela"]}], range(300)]:
		var d := good.duplicate(true)
		d["screws"] = bad
		check(AnimProject.from_dict(d)["project"] == null, "recusa parafuso inválido: %s" % str(bad).left(60))
	var d := good.duplicate(true)
	d["screws"] = [{"id": "s1", "hub": "sumiu", "hung": ["canela"]}, {"id": "s2", "hub": "coxa", "hung": ["pe"], "at": [1e40, "x"], "reach": -9}]
	var r := AnimProject.from_dict(d)
	check(r["project"] != null and r["project"].screws.is_empty(), "ignora ligação que não existe")
	d["layers"][0]["cg"] = -50
	d["pieces"][0]["glued"] = true
	r = AnimProject.from_dict(d)
	check(r["project"].layers[0].collision_group == Layer.OWN and not r["project"].pieces[d["pieces"][0]["id"]].glued, "limita colisão e cola sem dono")
	good.erase("screws")
	check(AnimProject.from_dict(good)["project"] != null, "projeto antigo abre")


func perf() -> void:
	for n in [1, 3]:
		var p := AnimProject.create_default()
		var root := ""
		for i in n:
			root = ModelLibrary.add(p, DIR, "roxa_d", p.layers[0].id)["id"]
			LayerOps.set_doll(p, root, LayerOps.Doll.RAG)
		p.layers[0].collision_group = Layer.OWN
		var b := PhysicsBaker.new()
		b.begin_live(p, p.clips[0], 0, 200)
		b.world.grab(0, root, Vector2(600, 300))
		var t := Time.get_ticks_usec()
		for i in 120:
			b.world.advance(1.0 / 60.0)
		print("  %d personagem(ns), %d peças ao vivo: %.2f ms por quadro de 60 FPS (neste computador)" % [n, p.pieces.size(), (Time.get_ticks_usec() - t) / 120000.0])
