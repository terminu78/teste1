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
		if prop == "m":
			continue # a forma é relativa à imagem, não à âncora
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
