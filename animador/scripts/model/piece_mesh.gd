class_name PieceMesh
extends RefCounted
## Malha de deformação: grade de (cols+1) x (rows+1) vértices sobre a imagem.
## `hard` = dureza de cada vértice:
##   0   = mole: deforma fácil e balança sozinho com o movimento
##   128 = normal: deforma, não balança
##   255 = duro: não deforma

const MAX_CELLS := 24
const MAX_VERTS := (MAX_CELLS + 1) * (MAX_CELLS + 1)
const NORMAL := 128

var cols := 0
var rows := 0
var hard := PackedByteArray()

# derivados da grade (não mudam)
var uvs := PackedVector2Array()
var indices := PackedInt32Array()


static func create(c: int, r: int) -> PieceMesh:
	var m := PieceMesh.new()
	m.cols = clampi(c, 1, MAX_CELLS)
	m.rows = clampi(r, 1, MAX_CELLS)
	m.hard.resize(m.count())
	m.hard.fill(NORMAL)
	for y in m.rows + 1:
		for x in m.cols + 1:
			m.uvs.append(Vector2(float(x) / m.cols, float(y) / m.rows))
	for y in m.rows:
		for x in m.cols:
			var a := y * (m.cols + 1) + x
			var b := a + m.cols + 1
			m.indices.append_array([a, a + 1, b, a + 1, b + 1, b])
	return m


## Grade com `cells` divisões no lado maior e células quase quadradas.
static func for_size(size: Vector2, cells: int) -> PieceMesh:
	var k := cells / maxf(maxf(size.x, size.y), 1.0)
	return create(maxi(2, roundi(size.x * k)), maxi(2, roundi(size.y * k)))


func count() -> int:
	return (cols + 1) * (rows + 1)


func has_soft() -> bool:
	for h in hard:
		if h < NORMAL:
			return true
	return false


## Quanto o vértice obedece ao dedo: 1 (mole/normal) a 0 (duro).
func give(i: int) -> float:
	return minf(1.0, (255 - hard[i]) / float(255 - NORMAL))


## Quanto o vértice balança: 0 (normal/duro) a 1 (mole).
func sway(i: int) -> float:
	return maxf(0.0, 1.0 - hard[i] / float(NORMAL))


## Vértices no espaço local da peça (âncora na origem).
func points(size: Vector2, pivot: Vector2, shape: PackedVector2Array) -> PackedVector2Array:
	var out := uvs.duplicate()
	if shape.size() == out.size():
		for i in out.size():
			out[i] = out[i] * size + shape[i] - pivot
	else:
		for i in out.size():
			out[i] = out[i] * size - pivot
	return out


## Valor interpolado de um campo por vértice (para trocar de resolução).
func sample_field(field: Variant, uv: Vector2) -> Variant:
	var gx := clampf(uv.x * cols, 0.0, cols)
	var gy := clampf(uv.y * rows, 0.0, rows)
	var x := mini(int(gx), cols - 1)
	var y := mini(int(gy), rows - 1)
	var i := y * (cols + 1) + x
	var j := i + cols + 1
	return lerp(lerp(field[i], field[i + 1], gx - x), lerp(field[j], field[j + 1], gx - x), gy - y)


func to_dict() -> Dictionary:
	return {"c": cols, "r": rows, "h": Marshalls.raw_to_base64(hard)}


static func from_dict(d: Variant) -> PieceMesh:
	if typeof(d) != TYPE_DICTIONARY or not Limits.is_num(d.get("c")) or not Limits.is_num(d.get("r")):
		return null
	var c := int(d["c"])
	var r := int(d["r"])
	var h: Variant = d.get("h")
	if c < 1 or r < 1 or c > MAX_CELLS or r > MAX_CELLS or typeof(h) != TYPE_STRING or h.length() > MAX_VERTS * 2:
		return null
	var m := create(c, r)
	var raw := Marshalls.base64_to_raw(h)
	if raw.size() != m.count():
		return null
	m.hard = raw
	return m
