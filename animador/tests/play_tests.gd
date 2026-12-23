extends SceneTree
## godot --headless --path . --script res://tests/play_tests.gd
## Modo de jogo: comandos, movimentos, gravação de cena, cenário e pixelização.

const CHARS := ["roxa_d", "masc_d", "forte_d", "azul_d", "preta_lado_d", "p1_d", "stick_d", "roxa_apoio_d"]
const DT := 1.0 / 60.0
var fails := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("FALHOU: ", msg)


func _init() -> void:
	for t in ["test_moves", "test_single", "test_record", "test_layers", "test_custom", "test_punch", "test_middle", "test_locked", "test_files", "perf"]:
		print(t)
		call(t)
	print("OK" if fails == 0 else "%d falha(s)" % fails)
	quit(1 if fails > 0 else 0)


func make(ids: Array) -> Dictionary:
	var pr := AnimProject.create_default()
	var dir := "teste_jogo"
	var roots := []
	for id in ids:
		roots.append(ModelLibrary.add(pr, dir, id, pr.layers[0].id)["id"])
	return start(pr, dir, roots)


func start(pr: AnimProject, dir: String, roots: Array, at := 0) -> Dictionary:
	var rig := Rig.new()
	rig.rebuild(pr)
	var w := PlayWorld.new()
	var err := w.setup(pr, pr.clips[0], rig, dir, at, roots[0] if not roots.is_empty() else "")
	return {"pr": pr, "w": w, "rig": rig, "roots": roots, "err": err, "dir": dir}


func run(w: PlayWorld, seconds: float, each := Callable()) -> void:
	for i in roundi(seconds / DT):
		w.advance(DT)
		if each.is_valid():
			each.call()


func low(a: PlayActor, out: Dictionary) -> float:
	return a.body.lowest(out)


func test_moves() -> void:
	for id in CHARS:
		var g := make([id])
		var w: PlayWorld = g["w"]
		var a := w.actor()
		var before := JSON.stringify((g["pr"] as AnimProject).to_dict())
		var out := {}
		check(g["err"] == "", id + ": entra no jogo")
		w.pose(out)
		var floor_y := low(a, out)
		check(absf(floor_y - a.pos.y) < 2.0, "%s: pés no chão (%.1f)" % [id, floor_y - a.pos.y])
		check(a.height() < 720 * 0.63, id + ": cabe com folga")
		# andar para os dois lados, com o pé no chão
		var x0 := a.pos.x
		w.walk = 1.0
		var worst := [0.0]
		run(w, 0.8, func(): w.pose(out); worst[0] = maxf(worst[0], absf(low(a, out) - a.pos.y)))
		check(a.pos.x > x0 + 40 and a.dir == 1.0, "%s: anda para a direita (%.0f)" % [id, a.pos.x - x0])
		check(worst[0] < a.height() * 0.07, "%s: anda no chão (%.1f de %.0f)" % [id, worst[0], a.height()])
		w.walk = -1.0
		var x1 := a.pos.x
		run(w, 0.8)
		check(a.pos.x < x1 - 40 and a.dir == -1.0, id + ": anda para a esquerda")
		w.walk = 0.0
		run(w, 0.4)
		check(a.doing() == "", id + ": para")
		# agachar enquanto segura
		w.crouch = true
		run(w, 0.6)
		w.pose(out)
		var top := INF
		for k in a.body.hull:
			for v in (out[k] as Transform2D) * (a.body.hull[k] as PackedVector2Array):
				top = minf(top, v.y)
		check(a.pos.y - top < a.height() * 0.9, "%s: agacha (%.2f)" % [id, (a.pos.y - top) / a.height()])
		w.crouch = false
		run(w, 0.4)
		check(a.doing() == "", id + ": levanta")
		# pular: sai do chão, anda no ar e volta
		w.act("pulo")
		w.walk = 1.0
		x0 = a.pos.x
		var high := [INF]
		run(w, 0.9, func(): w.pose(out); high[0] = minf(high[0], low(a, out)))
		check(a.pos.y - high[0] > a.height() * 0.12, "%s: pula (%.0f)" % [id, a.pos.y - high[0]])
		check(a.pos.x > x0 + 20, id + ": anda no ar")
		w.walk = 0.0
		run(w, 1.4)
		w.pose(out)
		check(absf(low(a, out) - a.pos.y) < 3.0, id + ": volta ao chão")
		# danças e o resto
		for m in w.choices():
			var ok := [true]
			a.act(m)
			run(w, 2.8, func():
				w.pose(out)
				for k in out:
					ok[0] = ok[0] and (out[k] as Transform2D).is_finite())
			check(ok[0], "%s: %s" % [id, m.label])
			if m.loop:
				check(a.doing() == m.kind, id + ": dança sem parar")
				a.act(m)
			run(w, 0.5)
			check(a.doing() == "", "%s: %s termina" % [id, m.label])
		check(JSON.stringify((g["pr"] as AnimProject).to_dict()) == before, id + ": jogar não muda o projeto")
	# sem salto entre um quadro e outro ao trocar de movimento
	var g := make(["roxa_d"])
	var w: PlayWorld = g["w"]
	var a := w.actor()
	var prev := {}
	var now := {}
	var jump := [0.0, ""]
	var look := func():
		w.pose(now)
		for k in now:
			if prev.has(k):
				var d: float = (now[k] as Transform2D).origin.distance_to((prev[k] as Transform2D).origin)
				if d > jump[0]:
					jump[0] = d
					jump[1] = a.doing()
			prev[k] = now[k]
	for k in ["twerk", "soco", "passinho", "pulo", "espacate"]:
		w.act(k)
		run(w, 0.33, look)
		w.act("twerk")
		run(w, 0.8, look)
	print("  maior passo em 1/60 s: %.1f px (altura %.0f), em %s" % [jump[0], a.height(), jump[1]])
	check(jump[0] < a.height() * 0.12, "movimentos emendam")


## Uma imagem só também joga.
func test_single() -> void:
	var g := make(["masc_frente"])
	var w: PlayWorld = g["w"]
	var out := {}
	check(w.actor().ids.size() == 1, "uma peça")
	var x := w.actor().pos.x
	w.walk = 1.0
	run(w, 0.5)
	check(w.actor().pos.x > x + 20, "anda")
	w.walk = 0.0
	for k in ["pulo", "soco", "twerk", "queda"]:
		w.act(k)
		run(w, 0.4)
		w.pose(out)
		check((out[g["roots"][0]] as Transform2D).is_finite(), k)
		run(w, 3.0)
		w.act("twerk")
		run(w, 0.2)


## Grava e compara a cena com o que foi jogado, frame a frame.
func film(w: PlayWorld, script: Array) -> Array:
	var seen := []
	w.record()
	var snap := func():
		var p := {}
		w.pose(p)
		seen.append(p)
	snap.call()
	for q in script:
		w.walk = q.get("walk", 0.0)
		w.crouch = q.get("crouch", false)
		if q.has("act"):
			w.act(q["act"])
		if q.has("move"):
			w.actor().act(q["move"])
		for i in roundi(q["t"] * w.fps):
			w.advance(1.0 / w.fps)
			snap.call()
	w.walk = 0.0
	w.crouch = false
	w.stop()
	return seen


func worst(g: Dictionary, seen: Array, at := 0) -> float:
	var pr: AnimProject = g["pr"]
	var out := {}
	var d := 0.0
	for f in seen.size():
		(g["rig"] as Rig).solve(pr, pr.clips[0], at + f, out)
		for id in out:
			var p: Piece = pr.pieces[id]
			for c in [Vector2.ZERO, p.size]:
				d = maxf(d, ((out[id] as Transform2D) * (c - p.pivot)).distance_to((seen[f][id] as Transform2D) * (c - p.pivot)))
	return d


const SCRIPT := [{"t": 0.7, "walk": 1.0}, {"t": 0.9, "walk": -1.0, "act": "pulo"}, {"t": 0.6, "walk": -1.0}, {"t": 0.5, "crouch": true},
	{"t": 1.0, "act": "soco"}, {"t": 1.2, "act": "twerk"}, {"t": 0.5, "walk": 1.0}, {"t": 2.6, "act": "espacate"}, {"t": 0.3}]


func test_record() -> void:
	for id in CHARS + ["masc_frente"]:
		var g := make([id])
		var w: PlayWorld = g["w"]
		var pr: AnimProject = g["pr"]
		var seen := film(w, SCRIPT if id != "masc_frente" else SCRIPT.slice(0, 7))
		check(w.apply() == "", id + ": grava")
		var d := worst(g, seen)
		var keys := 0
		for k in pr.clips[0].tracks:
			for prop in pr.clips[0].tracks[k]:
				keys += (pr.clips[0].tracks[k][prop] as Track).times.size()
		print("  %s: %d frames, %d chaves, erro máximo %.2f px" % [id, seen.size(), keys, d])
		check(d < 3.0, "%s: cena igual ao jogo (%.2f)" % [id, d])
		check(pr.clips[0].fps == 24, "24 FPS numa linha do tempo vazia")
		check(pr.clips[0].length == seen.size(), "%s: duração (%d, %d)" % [id, pr.clips[0].length, seen.size()])
		check(AnimProject.from_dict(JSON.parse_string(JSON.stringify(pr.to_dict())))["error"] == "", id + ": salva e abre")
	# a virada não achata a personagem entre um frame e outro
	var g := make(["roxa_d"])
	var w: PlayWorld = g["w"]
	film(w, [{"t": 0.5, "walk": 1.0}, {"t": 0.5, "walk": -1.0}, {"t": 0.5, "walk": 1.0}])
	w.apply()
	var root: String = g["roots"][0]
	var t: Track = w.clip.track(root, "sx")
	var thin := INF
	for i in w.clip.length * 4:
		thin = minf(thin, absf(t.sample(i / 4.0, 1.0)))
	check(thin > w.actor().size * 0.5, "vira sem achatar (%.2f)" % thin)
	w.record()
	w.stop()
	check(w.apply() != "", "recusa cena vazia")


## Uma personagem de cada vez: a segunda tomada mantém a primeira.
func test_layers() -> void:
	var g := make(["roxa_d", "masc_d"])
	var w: PlayWorld = g["w"]
	var pr: AnimProject = g["pr"]
	check(w.actors.size() == 2, "duas personagens")
	film(w, [{"t": 1.0, "walk": 1.0}, {"t": 0.6, "act": "passinho"}])
	check(w.apply() == "", "primeira")
	check(pr.clips[0].key_frames(g["roots"][1]).is_empty(), "a outra não ganhou chaves")
	var one := JSON.stringify(pr.clips[0].tracks[g["roots"][0]]["x"].to_dict())
	var len1 := pr.clips[0].length
	w.select(1)
	var seen := film(w, [{"t": 0.5, "walk": -1.0}, {"t": 0.4, "act": "soco"}])
	check(w.apply() == "", "segunda")
	check(JSON.stringify(pr.clips[0].tracks[g["roots"][0]]["x"].to_dict()) == one, "a primeira ficou igual")
	check(pr.clips[0].length == len1, "a cena mantém a duração maior")
	check(worst(g, seen) < 3.0, "as duas juntas: %.2f" % worst(g, seen))
	w.watch(true)
	check(w.watching, "ver")
	run(w, 5.0)
	check(not w.watching and not w.actor().replay, "ver termina sozinho")


func test_custom() -> void:
	var g := make(["roxa_d"])
	var pr: AnimProject = g["pr"]
	var root: String = g["roots"][0]
	var c := pr.clips[0]
	c.length = 24
	var arm := pr.piece_order.filter(func(k): return (pr.pieces[k] as Piece).name == "Braço E")[0] as String
	for q in [[0, 0.0], [12, -1.2], [23, 0.0]]:
		c.set_key(arm, "r", q[0], q[1])
		c.set_key(arm, "o", q[0], 1.0 + q[1] * 0.5)
	c.set_key(root, "x", 0, 100.0)
	c.set_key(root, "x", 23, 160.0)
	g = start(pr, g["dir"], [root])
	var w: PlayWorld = g["w"]
	check(w.actor().customs.size() == 1, "minha animação aparece")
	var m: PlayActor.Move = w.actor().customs[0]
	var x := w.actor().pos.x
	w.actor().act(m)
	var least := [1.0]
	run(w, 1.0, func(): least[0] = minf(least[0], PieceOps.opacity(w.clip_of(arm), pr.pieces[arm], w.frame_of(arm))))
	check(least[0] < 0.5, "opacidade da animação aparece (%.2f)" % least[0])
	run(w, 3.4)
	var gone := w.actor().pos.x - x
	check(gone > 60.0 * w.actor().size, "a animação que anda continua andando (%.0f)" % gone)
	w.actor().act(m)
	check(w.actor().doing() == "", "de novo para")
	var seen := film(w, [{"t": 1.5, "move": m}, {"t": 0.4, "walk": 1.0}])
	check(w.apply() == "", "grava a minha")
	check(worst(g, seen) < 3.0, "igual (%.2f)" % worst(g, seen))
	check(w.clip.track(arm, "o") != null, "opacidade gravada")
	# cena gravada (já no tamanho do jogo) usada como movimento não encolhe de novo
	g = start(pr, g["dir"], [root])
	w = g["w"]
	var a := w.actor()
	var out := {}
	a.act(a.customs[0])
	run(w, 0.5)
	w.pose(out)
	check(absf((out[root] as Transform2D).get_scale().y / (pr.pieces[root] as Piece).scl.y - a.size) < 0.03, "tamanho da cena como movimento")


func test_punch() -> void:
	for id in ["roxa_d", "preta_lado_d"]:
		var g := make([id, "masc_d", "forte_d"])
		var w: PlayWorld = g["w"]
		var a := w.actors[0]
		a.pos.x = 400
		w.actors[1].pos.x = 400 + a.height() * 0.4
		w.actors[2].pos.x = 1200
		a.dir = 1.0
		w.act("soco")
		run(w, 0.5)
		check(w.actors[1].doing() == "queda", id + ": soco derruba quem está perto")
		check(w.actors[2].doing() == "", id + ": quem está longe fica")
		var x := w.actors[1].pos.x
		run(w, 4.0)
		check(w.actors[1].doing() == "" and w.actors[1].pos.x > x, "%s: cai para longe e levanta (%.0f)" % [id, w.actors[1].pos.x - x])


## Gravar do meio mantém o que vem antes.
func test_middle() -> void:
	var g := make(["masc_d"])
	var pr: AnimProject = g["pr"]
	var root: String = g["roots"][0]
	AnimApply.apply(pr, pr.clips[0], g["dir"], root, "nica_soco", 0)
	var before := []
	for f in 20:
		var o := {}
		(g["rig"] as Rig).solve(pr, pr.clips[0], f, o)
		before.append(o)
	g = start(pr, g["dir"], [root], 20)
	var w: PlayWorld = g["w"]
	var seen := film(w, [{"t": 1.0, "walk": 1.0}])
	check(w.apply() == "", "grava do meio")
	check(worst(g, before) < 0.5, "antes fica igual (%.2f)" % worst(g, before))
	check(worst(g, seen, 20) < 3.0, "depois é a cena (%.2f)" % worst(g, seen, 20))


func test_locked() -> void:
	var g := make(["roxa_d"])
	(g["pr"] as AnimProject).layers[0].locked = true
	check(start(g["pr"], g["dir"], [])["err"] != "", "camada travada não joga")


func test_files() -> void:
	var pr := AnimProject.create_default()
	var d := pr.to_dict()
	check(not d.has("scene") and not d.has("pixel"), "projeto antigo não muda")
	for bad in [5, "x", "../a", null, [], {}]:
		d["scene"] = bad
		check((AnimProject.from_dict(d)["project"] as AnimProject).scene == "", "cenário inválido")
	for q in [[0, 1], [-3, 1], [9999, 64], ["a", 1], [INF, 1], [12, 12]]:
		d["pixel"] = q[0]
		check((AnimProject.from_dict(d)["project"] as AnimProject).pixel == q[1], "pixel %s" % [q[0]])
	pr.scene = "praia"
	pr.pixel = 8
	var o := AnimProject.create_default()
	o.assign(AnimProject.from_dict(JSON.parse_string(JSON.stringify(pr.to_dict())))["project"])
	check(o.scene == "praia" and o.pixel == 8, "salva e abre")


func perf() -> void:
	var t0 := Time.get_ticks_usec()
	var g := make(["roxa_d", "masc_d", "forte_d"])
	var w: PlayWorld = g["w"]
	t0 = Time.get_ticks_usec()
	start(g["pr"], g["dir"], g["roots"])
	var t1 := Time.get_ticks_usec()
	for a in w.actors:
		for k in a.moves:
			a._ready_move(a.moves[k])
	var t2 := Time.get_ticks_usec()
	for a in w.actors:
		a.act(a.moves["twerk"])
	var out := {}
	var t3 := Time.get_ticks_usec()
	for i in 600:
		w.advance(DT)
		w.pose(out)
	var t4 := Time.get_ticks_usec()
	print("  3 personagens: entrar %.0f ms, montar todos os movimentos %.0f ms, quadro %.2f ms" % [(t1 - t0) / 1000.0, (t2 - t1) / 1000.0, (t4 - t3) / 600000.0])
	check((t4 - t3) / 600000.0 < 4.0, "leve")
	w.select(0)
	w.record()
	w.walk = 1.0
	for i in 60 * 24:
		w.advance(1.0 / 24)
		if i % 40 == 0:
			w.walk = -w.walk
	w.stop()
	t0 = Time.get_ticks_usec()
	check(w.apply() == "", "60 s")
	print("  guardar 60 s: %.0f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
