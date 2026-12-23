class_name Limbs
## Partes soltas da heroína (art/corpo), presas entre dois pontos.
## J são as juntas nas coordenadas do desenho original; o pé fica em (610, 1284).

const SHEET := 0.236 ## escala do desenho nas folhas
const K := SHEET * 0.5 ## e no jogo
const FOOT := Vector2(610, 1284)
const J := {
	"topo": Vector2(610, 120), "ombro": Vector2(605, 385), "quadril": Vector2(612, 715), "cotovelo": Vector2(609, 572),
	"punho": Vector2(635, 706), "mao": Vector2(638, 775), "joelho": Vector2(598, 932), "pe": Vector2(600, 1230),
}
const PARTS := {
	"cabeca": ["ombro", "topo"], "tronco": ["quadril", "ombro"], "quadril": ["quadril", "ombro"], "coxa": ["quadril", "joelho"],
	"canela": ["joelho", "pe"], "braco": ["ombro", "cotovelo"], "antebraco": ["cotovelo", "mao"], "mao": ["punho", "mao"], "manga": ["ombro", "cotovelo"],
}

static var _corner := {}


static func make(part: String) -> Sprite2D:
	if _corner.is_empty():
		_corner = JSON.parse_string(FileAccess.get_file_as_string("res://art/corpo.json"))
	var s := Sprite2D.new()
	s.texture = load("res://art/corpo/%s.png" % part)
	s.centered = false
	s.offset = (Vector2(_corner[part].x, _corner[part].y) - J[PARTS[part][0]]) * SHEET
	return s


## Junta na pose parada, relativa ao pé.
static func rest(joint: String, facing := 1.0) -> Vector2:
	return (J[joint] - FOOT) * K * Vector2(facing, 1)


static func length(a: String, b: String) -> float:
	return J[a].distance_to(J[b]) * K


## Leva a parte de a até b. stretch estica como borracha no comprimento.
static func pose(s: Sprite2D, part: String, a: Vector2, b: Vector2, facing: float, stretch := 1.0, thick := 1.0) -> void:
	var v: Vector2 = J[PARTS[part][1]] - J[PARTS[part][0]]
	s.position = a
	s.scale = Vector2(facing * thick, stretch) * 0.5
	s.rotation = (b - a).angle() - (v * s.scale).angle()
