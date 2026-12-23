class_name PhysicsSettings
extends RefCounted
## Ajustes globais da física, salvos no projeto.

enum Bounds { NONE, FLOOR, BOX }

var enabled := false
var gravity := 1500.0   # px/s², para baixo
var bounce := 0.2       # 0..1
var friction := 0.5     # 0..1
var bounds := Bounds.FLOOR
var sway := 1.0         # força do balanço das partes moles (0 = desligado)


func to_dict() -> Dictionary:
	return {"on": enabled, "g": gravity, "bounce": bounce, "fric": friction, "bounds": bounds, "sway": sway}


## Projetos antigos não têm este bloco: usa os padrões.
static func from_dict(d: Variant) -> PhysicsSettings:
	var s := PhysicsSettings.new()
	if typeof(d) != TYPE_DICTIONARY:
		return s
	s.enabled = d.get("on", false) == true
	s.gravity = Limits.num(d.get("g"), 1500.0, -5000.0, 5000.0)
	s.bounce = Limits.num(d.get("bounce"), 0.2, 0.0, 1.0)
	s.friction = Limits.num(d.get("fric"), 0.5, 0.0, 1.0)
	s.sway = Limits.num(d.get("sway"), 1.0, 0.0, 2.0)
	s.bounds = int(Limits.num(d.get("bounds"), Bounds.FLOOR, 0, 2)) as Bounds
	return s
