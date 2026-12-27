class_name LevelChunk
extends Node2D
## Desenha uma faixa da fase uma única vez; o motor guarda os comandos e
## descarta a faixa inteira quando ela sai da tela.

const WET := preload("res://art/itens/molhado.png")
const SPIKE := preload("res://art/itens/espinho.png") # referência fixa: o desenho guarda só o identificador

var _level: Level
var _x0 := 0
var _x1 := 0


func setup(level: Level, x0: int, x1: int) -> void:
	_level = level
	_x0 = x0
	_x1 = x1
	z_index = 1


func _draw() -> void:
	const T := Level.T
	var tiles: Texture2D = Level.TILES[_level.theme]
	for y in _level.height:
		for x in range(_x0, _x1):
			var r := Rect2(x * T, y * T, T, T)
			if _level.is_inside(x, y): # parede do fundo, escura
				draw_rect(r, Color("1d1540"))
				for k in 4:
					var off := 16.0 if k % 2 else 0.0
					draw_rect(Rect2(r.position + Vector2(2 + off * 0.5, k * 16 + 2), Vector2(26, 12)), Color("261c50"))
					draw_rect(Rect2(r.position + Vector2(34 + off * 0.5, k * 16 + 2), Vector2(22, 12)), Color("261c50"))
				if (x * 7 + y * 3) % 5 == 0 and _level.cell(x, y) == ":": # luminária
					draw_circle(r.get_center(), 24.0, Color(1.0, 0.83, 0.36, 0.13))
					draw_circle(r.get_center(), 13.0, Color(1.0, 0.83, 0.36, 0.22))
					draw_circle(r.get_center(), 5.0, Color("ffe9a3"))
			match _level.cell(x, y):
				"%":
					draw_rect(Rect2(x * T, y * T, T, Level.LINTEL), Color("6b5cad"))
					draw_rect(Rect2(x * T, y * T + Level.LINTEL - 5, T, 5), Color("08070a"))
					for k in 2: # faixas de aviso
						draw_colored_polygon(PackedVector2Array([Vector2(x * T + k * 32 + 4, y * T + 15), Vector2(x * T + k * 32 + 14, y * T), Vector2(x * T + k * 32 + 26, y * T), Vector2(x * T + k * 32 + 16, y * T + 15)]), Color("ffb13d"))
				"#":
					var id := 0
					if _level.is_solid(Vector2((x + 0.5) * T, y * T - 2)): # bloco ou ladeira em cima
						var h := (x * 73 + y * 151) % 11
						id = 1 if y >= _level.height - 1 else (2 if h == 0 else (3 if h == 5 else 1))
					draw_texture_rect_region(tiles, r, Rect2(id * 128, 0, 128, 128))
					if _level.cell(x, y - 1) == "_": # piso encerado: brilho por cima do bloco
						draw_rect(Rect2(x * T, y * T + 2, T, 16), Color("7fe3f5"))
						draw_rect(Rect2(x * T, y * T + 2, T, 5), Color("e6fdff"))
						draw_line(Vector2(x * T + 8, y * T + 12), Vector2(x * T + 34, y * T + 12), Color(1, 1, 1, 0.9), 4.0)
				"-":
					draw_texture_rect_region(tiles, r, Rect2(5 * 128, 0, 128, 128))
				"_":
					if _level.cell(x - 1, y) != "_":
						draw_texture_rect(WET, Rect2(x * T - 26, (y + 1) * T - 63, 50, 63), false)
				"^":
					draw_texture_rect(SPIKE, r, false)
	# prolonga os prédios para telas altas (celular em pé)
	for x in range(_x0, _x1):
		if _level.cell(x, _level.height - 1) == "#":
			var deep := Color({"": "392d66", "sonho": "5a4a9c", "parque": "1d4b57", "lixao": "2a2440", "casa": "6a3b52", "shopping": "4a1c36"}[_level.theme])
			draw_rect(Rect2(x * T, _level.height * T, T, 900), deep)
			var r := Rect2(x * T, (_level.height - 1) * T, T, T) # a última fileira some aos poucos nessa cor
			var clear := Color(deep, 0.0)
			draw_polygon(PackedVector2Array([r.position, r.position + Vector2(T, 0), r.end, r.position + Vector2(0, T)]), PackedColorArray([clear, clear, deep, deep]))
	# contorno das paredes expostas
	for y in _level.height:
		for x in range(_x0, _x1):
			if _level.cell(x, y) != "#":
				continue
			if _level.cell(x - 1, y) != "#" and x > 0:
				draw_rect(Rect2(x * T, y * T, 4, T), Color("08070a"))
			if _level.cell(x + 1, y) != "#" and x < _level.width - 1:
				draw_rect(Rect2((x + 1) * T - 4, y * T, 4, T), Color("08070a"))
