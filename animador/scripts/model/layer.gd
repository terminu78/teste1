class_name Layer
extends RefCounted
## Camada. collision_group: 0 = não colide; OWN = só bate em peças da mesma
## camada; 1 ou mais = bate também nas camadas com o mesmo número.

const OWN := -1

var id := ""
var name := "Camada"
var visible := true
var locked := false
var collision_group := 0


func to_dict() -> Dictionary:
	return {"id": id, "name": name, "visible": visible, "locked": locked, "cg": collision_group}


static func from_dict(d: Variant) -> Layer:
	if typeof(d) != TYPE_DICTIONARY or not Limits.valid_id(d.get("id")):
		return null
	var l := Layer.new()
	l.id = d["id"]
	l.name = Limits.clean_name(d.get("name"), "Camada")
	l.visible = d.get("visible", true) == true
	l.locked = d.get("locked", false) == true
	l.collision_group = int(Limits.num(d.get("cg"), 0, OWN, Limits.MAX_COLLISION_GROUP))
	return l
