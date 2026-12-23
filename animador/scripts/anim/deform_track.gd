class_name DeformTrack
extends Track
## Chaves de forma da malha (prop "m"): cada chave guarda o deslocamento de
## todos os vértices, em pixels da imagem. `values` fica zerado, só para manter
## os arrays alinhados com Track (mover, copiar e apagar chaves funcionam igual).

const UNIT := 8.0        # precisão de 1/8 px
const MAX_OFFSET := 4000.0

var shapes: Array[PackedVector2Array] = []


func set_shape(frame: int, shape: PackedVector2Array, mode: int = Interp.LINEAR) -> bool:
	if frame < 0 or frame > Limits.MAX_FRAMES or shape.is_empty() or shape.size() > PieceMesh.MAX_VERTS:
		return false
	var q := shape.duplicate()
	for i in q.size():
		if not q[i].is_finite():
			return false
		q[i] = (q[i].clampf(-MAX_OFFSET, MAX_OFFSET) * UNIT).round() / UNIT
	var i := times.bsearch(frame)
	if has_key(frame):
		shapes[i] = q
		modes[i] = mode
	else:
		times.insert(i, frame)
		values.insert(i, 0.0)
		modes.insert(i, mode)
		shapes.insert(i, q)
	return true


func remove_key(frame: int) -> void:
	if has_key(frame):
		shapes.remove_at(times.bsearch(frame))
	super.remove_key(frame)


func key_value(i: int) -> Variant:
	return shapes[i].duplicate()


## Vazio = sem deformação.
func sample_shape(frame: float) -> PackedVector2Array:
	var n := times.size()
	if n == 0:
		return PackedVector2Array()
	var j := times.bsearch(int(floorf(frame)) + 1)
	if j == 0:
		return shapes[0]
	if j >= n:
		return shapes[n - 1]
	var t0 := float(times[j - 1])
	var t := ease_value(modes[j - 1], (frame - t0) / (times[j] - t0))
	if t == 0.0:
		return shapes[j - 1]
	var a := shapes[j - 1]
	var b := shapes[j]
	var out := PackedVector2Array()
	out.resize(a.size())
	for i in a.size():
		out[i] = a[i].lerp(b[i], t)
	return out


func to_dict() -> Dictionary:
	var s := []
	for sh in shapes:
		var raw := PackedByteArray()
		raw.resize(sh.size() * 4)
		for i in sh.size():
			raw.encode_s16(i * 4, int(sh[i].x * UNIT))
			raw.encode_s16(i * 4 + 2, int(sh[i].y * UNIT))
		s.append(Marshalls.raw_to_base64(raw))
	return {"t": Array(times), "m": Array(modes), "s": s}


static func parse(d: Variant) -> DeformTrack:
	if typeof(d) != TYPE_DICTIONARY:
		return null
	var t: Variant = d.get("t")
	var m: Variant = d.get("m")
	var s: Variant = d.get("s")
	if not (t is Array and m is Array and s is Array):
		return null
	if t.size() != s.size() or m.size() != s.size() or s.size() > Limits.MAX_FRAMES:
		return null
	var out := DeformTrack.new()
	var last := -1
	var bytes := -1
	for k in t.size():
		if not Limits.is_num(t[k]) or not Limits.is_num(m[k]) or typeof(s[k]) != TYPE_STRING:
			return null
		var f := int(t[k])
		if f <= last or f > Limits.MAX_FRAMES or s[k].length() > PieceMesh.MAX_VERTS * 6:
			return null
		last = f
		var raw := Marshalls.base64_to_raw(s[k])
		if raw.is_empty() or raw.size() % 4 != 0 or (bytes >= 0 and raw.size() != bytes):
			return null
		bytes = raw.size()
		var sh := PackedVector2Array()
		sh.resize(bytes / 4)
		for i in sh.size():
			sh[i] = Vector2(raw.decode_s16(i * 4), raw.decode_s16(i * 4 + 2)) / UNIT
		if not out.set_shape(f, sh, clampi(int(m[k]), 0, Interp.EASE_OUT)):
			return null
	return out
