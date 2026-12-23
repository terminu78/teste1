class_name KeyOps
extends RefCounted
## Edição de keyframes (sem UI). "Célula" = [piece_id, frame] e representa
## todas as propriedades da peça naquele frame (ou só uma, se `prop` for dado).


static func cell_key(pid: String, frame: int) -> String:
	return "%s:%d" % [pid, frame]


static func _collect(clip: AnimClip, cells: Array, prop := "") -> Array:
	var out := []
	var seen := {}
	for c in cells:
		var per: Variant = clip.tracks.get(c[0])
		if per == null:
			continue
		for pr in per:
			if prop != "" and pr != prop:
				continue
			var t: Track = per[pr]
			var i := t.times.bsearch(c[1])
			var id := "%s/%s/%d" % [c[0], pr, c[1]]
			if i < t.times.size() and t.times[i] == c[1] and not seen.has(id):
				seen[id] = true
				out.append({"pid": c[0], "prop": pr, "frame": c[1], "value": t.key_value(i), "mode": t.modes[i]})
	return out


static func _remove_items(clip: AnimClip, items: Array) -> void:
	for it in items:
		var t := clip.track(it["pid"], it["prop"])
		if t != null:
			t.remove_key(it["frame"])
	_prune(clip)


## Apaga trilhas vazias.
static func _prune(clip: AnimClip) -> void:
	for pid in clip.tracks.keys():
		for prop in clip.tracks[pid].keys():
			if (clip.tracks[pid][prop] as Track).is_empty():
				clip.tracks[pid].erase(prop)
		if clip.tracks[pid].is_empty():
			clip.tracks.erase(pid)


static func shift_cells(cells: Array, delta: int) -> Array:
	return cells.map(func(c): return [c[0], c[1] + delta])


## Move as chaves das células por `delta` frames. Chaves não selecionadas no
## destino são substituídas. Falha (sem alterar nada) se algo sair do clipe.
static func move_keys(clip: AnimClip, cells: Array, delta: int, prop := "") -> bool:
	var items := _collect(clip, cells, prop)
	if items.is_empty() or delta == 0:
		return false
	for it in items:
		var nf: int = it["frame"] + delta
		if nf < 0 or nf >= clip.length:
			return false
	_remove_items(clip, items)
	for it in items:
		clip.set_key(it["pid"], it["prop"], it["frame"] + delta, it["value"], it["mode"])
	return true


## Move UMA chave (uma propriedade) e define seu valor. Usado pela vista de curvas.
static func move_key_value(clip: AnimClip, pid: String, prop: String, frame: int, new_frame: int, value: float) -> bool:
	var t := clip.track(pid, prop)
	if t == null or not t.has_key(frame) or new_frame < 0 or new_frame >= clip.length or not is_finite(value):
		return false
	var mode := t.modes[t.times.bsearch(frame)]
	t.remove_key(frame)
	return clip.set_key(pid, prop, new_frame, clampf(value, -Limits.MAX_COORD, Limits.MAX_COORD), mode)


static func copy_keys(clip: AnimClip, cells: Array, prop := "") -> Dictionary:
	var items := _collect(clip, cells, prop)
	if items.is_empty():
		return {}
	var base: int = items[0]["frame"]
	for it in items:
		base = mini(base, it["frame"])
	var out := []
	for it in items:
		out.append({"pid": it["pid"], "prop": it["prop"], "dt": it["frame"] - base, "value": it["value"], "mode": it["mode"]})
	return {"items": out}


## Cola a partir de `at`. Ignora peças que não existem mais e frames fora do clipe.
static func paste_keys(project: AnimProject, clip: AnimClip, clipboard: Dictionary, at: int) -> int:
	var n := 0
	for it in clipboard.get("items", []):
		if it["prop"] == "m" and project.pieces.has(it["pid"]):
			var mesh := (project.pieces[it["pid"]] as Piece).mesh
			if mesh == null or mesh.count() != it["value"].size():
				continue # a malha mudou desde a cópia
		if project.pieces.has(it["pid"]) and clip.set_key(it["pid"], it["prop"], at + it["dt"], it["value"], it["mode"]):
			n += 1
	return n


static func delete_keys(clip: AnimClip, cells: Array, prop := "") -> int:
	var items := _collect(clip, cells, prop)
	_remove_items(clip, items)
	return items.size()


static func set_mode(clip: AnimClip, cells: Array, mode: int, prop := "") -> int:
	if mode < 0 or mode > Track.Interp.EASE_OUT:
		return 0
	var items := _collect(clip, cells, prop)
	for it in items:
		var t := clip.track(it["pid"], it["prop"])
		t.modes[t.times.bsearch(it["frame"])] = mode
	return items.size()


## Insere `count` frames em branco antes de `at`: chaves a partir de `at` avançam.
static func insert_frames(clip: AnimClip, at: int, count := 1) -> bool:
	if count < 1 or at < 0 or at > clip.length or clip.length + count > Limits.MAX_FRAMES:
		return false
	for pid in clip.tracks:
		for prop in clip.tracks[pid]:
			var t: Track = clip.tracks[pid][prop]
			for i in range(t.times.bsearch(at), t.times.size()):
				t.times[i] += count
	clip.length += count
	return true


## Remove `count` frames a partir de `at` (e as chaves dentro deles).
static func remove_frames(clip: AnimClip, at: int, count := 1) -> bool:
	if count < 1 or at < 0 or at + count > clip.length or clip.length - count < 1:
		return false
	for pid in clip.tracks:
		for prop in clip.tracks[pid]:
			var t: Track = clip.tracks[pid][prop]
			for f in range(at, at + count):
				t.remove_key(f)
			for i in range(t.times.bsearch(at), t.times.size()):
				t.times[i] -= count
	clip.length -= count
	_prune(clip)
	return true


## Grava uma chave de todas as propriedades com a pose atual daquele frame.
static func key_pose(project: AnimProject, clip: AnimClip, pid: String, frame: int) -> bool:
	if not project.pieces.has(pid) or frame < 0 or frame >= clip.length:
		return false
	var p: Piece = project.pieces[pid]
	var rest := {"x": p.pos.x, "y": p.pos.y, "r": p.rot, "sx": p.scl.x, "sy": p.scl.y}
	var vals := {}
	for prop in AnimClip.PROPS:
		var t := clip.track(pid, prop)
		vals[prop] = rest[prop] if t == null else t.sample(float(frame), rest[prop])
	for prop in AnimClip.PROPS:
		clip.set_key(pid, prop, frame, vals[prop])
	if clip.track(pid, "o") != null: # só se a opacidade já é animada
		clip.set_key(pid, "o", frame, PieceOps.opacity(clip, p, frame))
	var shape := MeshOps.shape_at(clip, pid, frame)
	if not shape.is_empty():
		clip.set_key(pid, "m", frame, shape)
	return true
