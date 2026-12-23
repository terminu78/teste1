class_name Screw
extends RefCounted
## Parafuso: prende peças num ponto e deixa girar. É só ancoragem, nunca sai na
## exportação. As peças de `hung` são slaves de `hub` e giram neste ponto, então
## animação, física e exportação usam a mesma ligação de sempre. `pins` guarda
## pontos extras (peça que já tem outra ligação): valem só na física.

const ALL := 0 # atravessa todas as camadas

var id := ""
var hub := ""
var at := Vector2.ZERO        # ponto na imagem do hub
var hung: Array[String] = []
var pins := {}                # id -> ponto na imagem dessa peça
var reach := 1                # camadas que ele alcança (1 = simples)


func members() -> Array[String]:
	var out: Array[String] = [hub]
	out.append_array(hung)
	for k in pins:
		out.append(k)
	return out


func to_dict() -> Dictionary:
	var ps := []
	for k in pins:
		ps.append([k, pins[k].x, pins[k].y])
	return {"id": id, "hub": hub, "at": [at.x, at.y], "hung": hung, "pins": ps, "reach": reach}


static func from_dict(d: Variant) -> Screw:
	if typeof(d) != TYPE_DICTIONARY or not Limits.valid_id(d.get("id")) or not Limits.valid_id(d.get("hub")):
		return null
	var rh: Variant = d.get("hung", [])
	var rp: Variant = d.get("pins", [])
	if not (rh is Array and rp is Array) or rh.size() + rp.size() > Limits.MAX_PIECES:
		return null
	var s := Screw.new()
	s.id = d["id"]
	s.hub = d["hub"]
	s.at = Limits.vec2(d.get("at"), Vector2.ZERO)
	s.reach = int(Limits.num(d.get("reach"), 1, 0, Limits.MAX_LAYERS))
	for k in rh:
		if not Limits.valid_id(k):
			return null
		s.hung.append(k)
	for e in rp:
		if not (e is Array and e.size() == 3 and Limits.valid_id(e[0])):
			return null
		s.pins[e[0]] = Limits.vec2([e[1], e[2]], Vector2.ZERO)
	return s
