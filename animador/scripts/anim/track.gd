class_name Track
extends RefCounted
## Curva de uma propriedade. Arrays empacotados + busca binária:
## amostrar um frame é O(log n) e não aloca memória.

enum Interp { LINEAR, STEP, EASE, EASE_IN, EASE_OUT }

var times := PackedInt32Array()
var values := PackedFloat32Array()
var modes := PackedByteArray()


func is_empty() -> bool:
	return times.is_empty()


func set_key(frame: int, value: float, mode: int = Interp.LINEAR) -> bool:
	if frame < 0 or frame > Limits.MAX_FRAMES or not is_finite(value):
		return false
	var i := times.bsearch(frame) # primeiro índice com times[i] >= frame
	if i < times.size() and times[i] == frame:
		values[i] = value
		modes[i] = mode
	else:
		times.insert(i, frame)
		values.insert(i, value)
		modes.insert(i, mode)
	return true


func remove_key(frame: int) -> void:
	var i := times.bsearch(frame)
	if i < times.size() and times[i] == frame:
		times.remove_at(i)
		values.remove_at(i)
		modes.remove_at(i)


func has_key(frame: int) -> bool:
	var i := times.bsearch(frame)
	return i < times.size() and times[i] == frame


## Retorna `default` se a curva estiver vazia.
func sample(frame: float, default: float) -> float:
	var n := times.size()
	if n == 0:
		return default
	var j := times.bsearch(int(floorf(frame)) + 1) # nº de chaves com tempo <= frame
	if j == 0:
		return values[0]
	if j >= n:
		return values[n - 1]
	var a := j - 1
	var t0 := float(times[a])
	var t := (frame - t0) / (float(times[j]) - t0)
	return lerpf(values[a], values[j], ease_value(modes[a], t))


static func ease_value(mode: int, t: float) -> float:
	match mode:
		Interp.STEP:
			return 0.0
		Interp.EASE:
			return t * t * (3.0 - 2.0 * t)
		Interp.EASE_IN:
			return t * t
		Interp.EASE_OUT:
			return 1.0 - (1.0 - t) * (1.0 - t)
	return t


## Conteúdo da chave de índice i (DeformTrack devolve a forma).
func key_value(i: int) -> Variant:
	return values[i]


func to_dict() -> Dictionary:
	return {"t": Array(times), "v": Array(values), "m": Array(modes)}


static func from_dict(d: Variant) -> Track:
	if typeof(d) != TYPE_DICTIONARY:
		return null
	var t = d.get("t")
	var v = d.get("v")
	var m = d.get("m")
	if not (t is Array and v is Array and m is Array):
		return null
	var n: int = t.size()
	if n > Limits.MAX_FRAMES + 1 or v.size() != n or m.size() != n:
		return null
	var tr := Track.new()
	var last := -1
	for i in n:
		if not Limits.is_num(t[i]) or not Limits.is_num(v[i]) or not Limits.is_num(m[i]):
			return null
		var f := int(t[i])
		if f <= last or f > Limits.MAX_FRAMES:
			return null # tempos devem ser estritamente crescentes
		last = f
		tr.times.append(f)
		tr.values.append(clampf(float(v[i]), -Limits.MAX_COORD, Limits.MAX_COORD))
		tr.modes.append(clampi(int(m[i]), 0, Interp.EASE_OUT))
	return tr
