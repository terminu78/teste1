class_name PieceOps
extends RefCounted
## Operações de edição sobre peças (sem UI, testáveis): mover âncora e cortar.


## Move a âncora (pivô) para `new_pivot` (coordenadas da imagem) sem que a
## imagem mude de lugar. Compensa a posição de repouso e as chaves x/y.
## Entre chaves com rotação animada a compensação é aproximada (como no Flash).
static func move_pivot(project: AnimProject, id: String, new_pivot: Vector2) -> bool:
	if not project.pieces.has(id):
		return false
	var p: Piece = project.pieces[id]
	new_pivot = new_pivot.clamp(Vector2.ZERO, p.size)
	var delta := new_pivot - p.pivot
	if delta.is_zero_approx():
		return true
	var old_pos := p.pos
	p.pos += Transform2D(p.rot, p.scl, 0.0, Vector2.ZERO).basis_xform(delta)
	p.pivot = new_pivot
	for clip in project.clips:
		_compensate_clip(clip, p, delta, old_pos)
	return true


static func _compensate_clip(clip: AnimClip, p: Piece, delta: Vector2, old_pos: Vector2) -> void:
	if not clip.tracks.has(p.id):
		return
	var tr: Dictionary = clip.tracks[p.id]
	var frames := {}
	for prop in tr:
		if not prop in AnimClip.PROPS:
			continue # forma e opacidade não dependem da âncora
		for f in (tr[prop] as Track).times:
			frames[f] = true
	var updates := []  # calcula tudo antes de gravar: amostrar após alterar distorceria
	for f in frames:
		var r := _sample(tr, "r", f, p.rot)
		var sx := _sample(tr, "sx", f, p.scl.x)
		var sy := _sample(tr, "sy", f, p.scl.y)
		var d := Transform2D(r, Vector2(sx, sy), 0.0, Vector2.ZERO).basis_xform(delta)
		var x := _sample(tr, "x", f, old_pos.x)
		var y := _sample(tr, "y", f, old_pos.y)
		updates.append([f, x + d.x, y + d.y, _mode_at(tr, "x", f), _mode_at(tr, "y", f)])
	for u in updates:
		clip.set_key(p.id, "x", u[0], u[1], u[3])
		clip.set_key(p.id, "y", u[0], u[2], u[4])


static func _sample(tr: Dictionary, prop: String, f: int, default: float) -> float:
	var t: Track = tr.get(prop)
	return default if t == null else t.sample(float(f), default)


static func _mode_at(tr: Dictionary, prop: String, f: int) -> int:
	var t: Track = tr.get(prop)
	if t == null:
		return Track.Interp.LINEAR
	var i := t.times.bsearch(f)
	return t.modes[i] if i < t.times.size() and t.times[i] == f else Track.Interp.LINEAR


## Recorta `rect` (coordenadas da imagem) da peça `id` numa nova peça slave.
## A nova peça é aparada às bordas não transparentes e fica exatamente no mesmo
## lugar (em todos os frames, pois herda o movimento do original).
## remove_from_source: apaga a região do original (cortar) ou deixa (copiar).
## Retorna {"id": novo_id} ou {"error": mensagem}.
static func cut(project: AnimProject, dir_name: String, id: String, rect: Rect2i, remove_from_source := true) -> Dictionary:
	if not project.pieces.has(id):
		return {"error": "Peça inexistente"}
	var src: Piece = project.pieces[id]
	if src.image.is_empty():
		return {"error": "A peça não tem imagem"}
	if not src.frames.is_empty():
		return _cut_frames(project, dir_name, src, rect, remove_from_source)
	if project.pieces.size() >= Limits.MAX_PIECES:
		return {"error": "Limite de peças atingido"}
	var img := ProjectIO.load_image(dir_name, src.image)
	if img == null:
		return {"error": "Não foi possível ler a imagem"}
	img.convert(Image.FORMAT_RGBA8)
	rect = rect.abs().intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	if rect.size.x < 2 or rect.size.y < 2:
		return {"error": "Seleção pequena demais"}
	var piece_img := img.get_region(rect)
	var used := piece_img.get_used_rect()
	if used.size.x < 1 or used.size.y < 1:
		return {"error": "A região está vazia (transparente)"}
	piece_img = piece_img.get_region(used)
	var origin := rect.position + used.position # canto da nova imagem dentro do original

	var np := Piece.new()
	np.id = project.new_id("p")
	np.name = Limits.clean_name(src.name + " (recorte)", "Recorte")
	np.layer_id = src.layer_id
	np.parent_id = src.id
	np.image = "images/%s.png" % np.id
	np.size = Vector2(piece_img.get_size())
	np.pivot = np.size * 0.5
	np.pos = Vector2(origin) + np.pivot - src.pivot
	np.z = src.z + 1
	if ProjectIO.save_image(dir_name, np.image, piece_img) != OK:
		return {"error": "Falha ao gravar a imagem"}
	if remove_from_source:
		img.fill_rect(rect, Color(0, 0, 0, 0))
		if ProjectIO.save_image(dir_name, src.image, img) != OK:
			return {"error": "Falha ao gravar o original"}
	if not project.add_piece(np):
		return {"error": "Não foi possível adicionar a peça"}
	return {"id": np.id}


## O mesmo corte em todos os quadros. A peça original ganha arquivos novos, e o
## desfazer usa os antigos.
static func _cut_frames(project: AnimProject, dir: String, src: Piece, rect: Rect2i, remove_from_source: bool) -> Dictionary:
	rect = rect.abs().intersection(Rect2i(Vector2i.ZERO, Vector2i(src.size)))
	if rect.size.x < 2 or rect.size.y < 2:
		return {"error": "Seleção pequena demais"}
	var cuts: Array[String] = []
	var rest: Array[String] = []
	var any := false
	for rel in src.frames:
		var img := ProjectIO.load_image(dir, rel)
		if img == null:
			return {"error": "Não foi possível ler a imagem"}
		img.convert(Image.FORMAT_RGBA8)
		var part := img.get_region(rect)
		any = any or part.get_used_rect().has_area()
		cuts.append("images/%s.png" % project.new_id("q"))
		if ProjectIO.save_image(dir, cuts[-1], part) != OK:
			return {"error": "Falha ao gravar a imagem"}
		if remove_from_source:
			img.fill_rect(rect, Color(0, 0, 0, 0))
			rest.append("images/%s.png" % project.new_id("q"))
			if ProjectIO.save_image(dir, rest[-1], img) != OK:
				return {"error": "Falha ao gravar a imagem"}
	if not any:
		return {"error": "A região está vazia (transparente)"}
	var np := Piece.new()
	np.id = project.new_id("p")
	np.name = Limits.clean_name(src.name + " (recorte)", "Recorte")
	np.layer_id = src.layer_id
	np.parent_id = src.id
	np.frames = cuts
	np.image = cuts[0]
	np.size = Vector2(rect.size)
	np.pivot = np.size * 0.5
	np.pos = Vector2(rect.position) + np.pivot - src.pivot
	np.z = src.z + 1
	if not project.add_piece(np):
		return {"error": "Não foi possível adicionar a peça"}
	if remove_from_source:
		src.set_images(rest)
	copy_frames(project, src.id, np.id)
	return {"id": np.id}


## A peça nova troca de quadro junto com a outra.
static func copy_frames(project: AnimProject, from: String, to: String) -> void:
	for c in project.clips:
		var t := c.track(from, "i")
		if t != null:
			for i in t.times.size():
				c.set_key(to, "i", t.times[i], t.values[i])


# ---------- quadros ----------
## Arquivo de imagem que a peça mostra neste frame.
static func image_at(clip: AnimClip, p: Piece, frame: float) -> String:
	if p.frames.is_empty():
		return p.image
	var t: Track = clip.tracks.get(p.id, {}).get("i") if clip != null else null
	return p.image if t == null else p.frames[clampi(int(t.sample(floorf(frame), 0.0)), 0, p.frames.size() - 1)]


# ---------- opacidade ----------
static func opacity(clip: AnimClip, p: Piece, frame: float) -> float:
	var tr: Dictionary = clip.tracks.get(p.id, {}) if clip else {}
	var t: Track = tr.get("o")
	return p.opacity if t == null else clampf(t.sample(frame, p.opacity), 0.0, 1.0)


## Sem chaves de opacidade muda a peça inteira; com chaves, grava no frame.
static func set_opacity(clip: AnimClip, p: Piece, frame: int, value: float) -> void:
	value = clampf(value, 0.0, 1.0)
	if clip.track(p.id, "o") == null:
		p.opacity = value
	else:
		clip.set_key(p.id, "o", frame, value, _mode_at(clip.tracks[p.id], "o", frame))


static func toggle_opacity_key(clip: AnimClip, p: Piece, frame: int) -> void:
	var v := opacity(clip, p, frame)
	var t := clip.track(p.id, "o")
	if t == null or not t.has_key(frame):
		clip.set_key(p.id, "o", frame, v)
		return
	t.remove_key(frame)
	if t.is_empty():
		p.opacity = v
	KeyOps._prune(clip)


# ---------- master, ordem, duplicar, excluir ----------
## Troca o master sem a peça sair do lugar: recalcula o repouso e cada chave
## de movimento. `frame` = o que está na tela, usado se a peça não tem chaves.
static func reparent(project: AnimProject, id: String, parent: String, frame := 0.0) -> bool:
	if not project.pieces.has(id):
		return false
	var p: Piece = project.pieces[id]
	var old_parent := p.parent_id
	if parent == old_parent:
		return true
	var rig := Rig.new()
	rig.rebuild(project)
	var rest_clip: AnimClip = null
	if project.clips.all(func(c): return _move_frames(c, id).is_empty()):
		rest_clip = project.clips[0]
	var pose := {}
	rig.solve(project, rest_clip, frame, pose)
	var rest: Transform2D = pose[id]
	var world := [] # por clipe: {frame: [transformação global, modo]}
	for c in project.clips:
		var w := {}
		for f in _move_frames(c, id):
			rig.solve(project, c, f, pose)
			w[f] = [pose[id], _mode_at(c.tracks[id], "x", f)]
		world.append(w)
	if not project.set_master(id, parent):
		return false
	p.glued = false
	project.clean_links()
	rig.rebuild(project)
	rig.solve(project, rest_clip, frame, pose)
	var l := _local(pose, p, rest)
	p.pos = l["pos"]
	p.rot = l["r"]
	p.scl = l["scl"]
	for i in project.clips.size():
		var c: AnimClip = project.clips[i]
		var prev: float = p.rot
		for f in world[i]:
			rig.solve(project, c, f, pose)
			l = _local(pose, p, world[i][f][0])
			prev += wrapf(l["r"] - prev, -PI, PI) # não dá uma volta a mais entre chaves
			var vals := {"x": l["pos"].x, "y": l["pos"].y, "r": prev, "sx": l["scl"].x, "sy": l["scl"].y}
			for prop in vals:
				c.set_key(id, prop, f, vals[prop], world[i][f][1])
	return true


static func _move_frames(c: AnimClip, id: String) -> Array:
	var out := {}
	var tr: Dictionary = c.tracks.get(id, {})
	for prop in tr:
		if prop in AnimClip.PROPS:
			for f in (tr[prop] as Track).times:
				out[f] = true
	var frames := out.keys()
	frames.sort()
	return frames


static func _local(pose: Dictionary, p: Piece, world: Transform2D) -> Dictionary:
	var par: Variant = pose.get(p.parent_id) if p.parent_id != "" else null
	if par == null or absf((par as Transform2D).determinant()) < 0.000001:
		return {"pos": world.origin, "r": world.get_rotation(), "scl": world.get_scale()}
	var inv := (par as Transform2D).affine_inverse()
	var l := inv * world if p.inherit_rotation else world
	return {"pos": inv * world.origin, "r": l.get_rotation(), "scl": l.get_scale()}


## Um passo para a frente (+1) ou para trás (-1) dentro da camada.
static func move_z(project: AnimProject, id: String, dir: int) -> bool:
	if not project.pieces.has(id):
		return false
	var ids := project.layer_pieces((project.pieces[id] as Piece).layer_id)
	var i := ids.find(id)
	var j := i + signi(dir)
	if j < 0 or j >= ids.size() or i == j:
		return false
	ids[i] = ids[j]
	ids[j] = id
	for n in ids.size():
		(project.pieces[ids[n]] as Piece).z = n
	return true


## Copia a peça (imagem, malha e chaves), um pouco deslocada.
static func copy_piece(project: AnimProject, dir_name: String, id: String, offset := 20.0) -> Dictionary:
	if not project.pieces.has(id):
		return {"error": "Peça inexistente"}
	if project.pieces.size() >= Limits.MAX_PIECES:
		return {"error": "Limite de peças atingido"}
	var src: Piece = project.pieces[id]
	var np := Piece.from_dict(src.to_dict())
	np.id = project.new_id("p")
	np.name = Limits.clean_name(src.name.left(Limits.MAX_NAME - 8) + " (cópia)", "Cópia")
	var own: Array[String] = []
	for rel in src.images(): # imagem própria: cortar uma não muda a outra
		own.append("images/%s.png" % project.new_id("q"))
		var bytes := ProjectIO.read_bytes(dir_name, rel)
		if bytes.is_empty() or ProjectIO.write_bytes(dir_name, own[-1], bytes) != OK:
			return {"error": "Falha ao copiar a imagem"}
	np.set_images(own)
	np.pos += Vector2(offset, offset)
	np.glued = false if offset != 0.0 else src.glued
	if not project.add_piece(np):
		return {"error": "Não foi possível adicionar a peça"}
	for c in project.clips:
		var tr: Dictionary = c.tracks.get(id, {})
		for prop in tr:
			var t: Track = tr[prop]
			for i in t.times.size():
				var v: Variant = t.key_value(i)
				c.set_key(np.id, prop, t.times[i], v + offset if prop in ["x", "y"] else v, t.modes[i])
	return {"id": np.id}


## As peças presas a ela passam para o master dela, sem sair do lugar.
static func remove(project: AnimProject, id: String, frame := 0.0) -> void:
	if not project.pieces.has(id):
		return
	var par := (project.pieces[id] as Piece).parent_id
	for pid in project.piece_order:
		if (project.pieces[pid] as Piece).parent_id == id:
			reparent(project, pid, par, frame)
	project.remove_piece(id)
