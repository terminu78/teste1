class_name BaseShape
extends RefCounted
## Base da personagem: a silhueta (contornos, em coordenadas da folha) e as
## juntas. É só um guia: as peças devem caber dentro dela. Não é exportada.

const MAX_POLYS := 32
const MAX_POINTS := 4000
const JOINTS := ["head", "neck", "waist", "hip_e", "knee_e", "foot_e", "hip_d", "knee_d", "foot_d",
	"sh_e", "el_e", "hand_e", "sh_d", "el_d", "hand_d"]
const JOINT_NAMES := {"head": "Topo da cabeça", "neck": "Pescoço", "waist": "Cintura",
	"hip_e": "Coxa E", "knee_e": "Joelho E", "foot_e": "Pé E", "hip_d": "Coxa D", "knee_d": "Joelho D", "foot_d": "Pé D",
	"sh_e": "Ombro E", "el_e": "Cotovelo E", "hand_e": "Mão E", "sh_d": "Ombro D", "el_d": "Cotovelo D", "hand_d": "Mão D"}

## Partes do corpo, sempre com o master antes: nome, master, osso (de, até) e ordem de desenho.
## E = lado esquerdo da tela, como nos modelos.
const SLOTS := {
	"quadril": ["Quadril", "", "waist", "hips", 7],
	"tronco": ["Tronco", "quadril", "waist", "neck", 6],
	"cabeca": ["Cabeça", "tronco", "neck", "head", 8],
	"be": ["Braço E", "tronco", "sh_e", "el_e", 10],
	"ae": ["Antebraço E", "be", "el_e", "hand_e", 11],
	"bd": ["Braço D", "tronco", "sh_d", "el_d", 1],
	"ad": ["Antebraço D", "bd", "el_d", "hand_d", 0],
	"ce": ["Coxa E", "quadril", "hip_e", "knee_e", 5],
	"pe": ["Perna E", "ce", "knee_e", "foot_e", 4],
	"cd": ["Coxa D", "quadril", "hip_d", "knee_d", 3],
	"pd": ["Perna D", "cd", "knee_d", "foot_d", 2],
}

## Partes que nem toda personagem tem: ficam sobre as regiões das de cima.
const EXTRA := {
	"corpo": ["Corpo inteiro", "", "waist", "neck", 6],
	"he": ["Mão E", "ae", "el_e", "hand_e", 12],
	"hd": ["Mão D", "ad", "el_d", "hand_d", -1],
	"fe": ["Pé E", "pe", "knee_e", "foot_e", 5],
	"fd": ["Pé D", "pd", "knee_d", "foot_d", 3],
}


## Dados de qualquer parte, das 11 principais ou das extras.
static func part(slot: String) -> Array:
	return SLOTS[slot] if SLOTS.has(slot) else EXTRA[slot]


static func is_part(slot: Variant) -> bool:
	return slot is String and (SLOTS.has(slot) or EXTRA.has(slot))


## Todas as partes, sempre com a de cima antes.
static func all_parts() -> Array:
	return ["corpo"] + SLOTS.keys() + ["he", "hd", "fe", "fd"]


var polys: Array[PackedVector2Array] = []
var joints := {}
var color := Color(0.38, 0.38, 0.38)
var visible := true
var view := "" # ViewGuess; "" = não identificada


func joint(n: String) -> Vector2:
	return (joints["hip_e"] + joints["hip_d"]) * 0.5 if n == "hips" else joints[n]


func rect() -> Rect2:
	var r := Rect2(polys[0][0], Vector2.ZERO)
	for p in polys:
		for v in p:
			r = r.expand(v)
	return r


func map(m: Transform2D) -> void:
	for i in polys.size():
		polys[i] = m * polys[i]
	for n in joints:
		joints[n] = m * (joints[n] as Vector2)


func transform(k: float, off: Vector2) -> void:
	for i in polys.size():
		polys[i] = Transform2D(0.0, Vector2(k, k), 0.0, off) * polys[i]
	for n in joints:
		joints[n] = joints[n] * k + off


func fit_to(area: Rect2) -> void:
	var r := rect()
	var k := minf(area.size.x / maxf(r.size.x, 1.0), area.size.y / maxf(r.size.y, 1.0))
	transform(k, area.get_center() - r.get_center() * k)


func to_dict() -> Dictionary:
	var ps := []
	for p in polys:
		var flat := []
		for v in p:
			flat.append(snappedf(v.x, 0.01))
			flat.append(snappedf(v.y, 0.01))
		ps.append(flat)
	var js := {}
	for n in JOINTS:
		js[n] = [snappedf(joints[n].x, 0.01), snappedf(joints[n].y, 0.01)]
	return {"polys": ps, "joints": js, "color": color.to_html(false), "visible": visible, "view": view}


## null se algo não for válido (o dado pode vir de um arquivo de outra pessoa).
static func from_dict(d: Variant) -> BaseShape:
	if not d is Dictionary or not d.get("polys") is Array or not d.get("joints") is Dictionary:
		return null
	var ps: Array = d["polys"]
	if ps.is_empty() or ps.size() > MAX_POLYS:
		return null
	var b := BaseShape.new()
	var total := 0
	for f in ps:
		if not f is Array or f.size() < 6 or f.size() % 2 != 0:
			return null
		total += f.size() / 2
		if total > MAX_POINTS:
			return null
		var p := PackedVector2Array()
		for i in range(0, f.size(), 2):
			if not Limits.is_num(f[i]) or not Limits.is_num(f[i + 1]):
				return null
			p.append(Limits.vec2([f[i], f[i + 1]], Vector2.ZERO))
		b.polys.append(p)
	for n in JOINTS:
		var j: Variant = d["joints"].get(n)
		if not j is Array or j.size() != 2 or not Limits.is_num(j[0]) or not Limits.is_num(j[1]):
			return null
		b.joints[n] = Limits.vec2(j, Vector2.ZERO)
	var c: Variant = d.get("color")
	b.color = Color.from_string(c, b.color) if c is String else b.color
	b.color.a = 1.0
	b.visible = d.get("visible", true) == true
	b.view = ViewGuess.valid(d.get("view"))
	return b
