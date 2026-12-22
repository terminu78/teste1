class_name LevelChunk
extends Node2D
## Desenha uma faixa da fase uma única vez; o motor guarda os comandos e
## descarta a faixa inteira quando ela sai da tela.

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
	for y in _level.height:
		for x in range(_x0, _x1):
			var r := Rect2(x * T, y * T, T, T)
			match _level.cell(x, y):
				"#":
					var id := 0
					if _level.is_solid(Vector2((x + 0.5) * T, y * T - 2)): # bloco ou ladeira em cima
						var h := (x * 73 + y * 151) % 11
						id = 4 if y >= _level.height - 1 else (2 if h == 0 else (3 if h == 5 else 1))
					draw_texture_rect_region(Level.TILES, r, Rect2(id * 128, 0, 128, 128))
				"-":
					draw_texture_rect_region(Level.TILES, r, Rect2(5 * 128, 0, 128, 128))
				"^":
					draw_texture_rect(SPIKE, r, false)
	# prolonga os prédios para telas altas (celular em pé)
	for x in range(_x0, _x1):
		if _level.cell(x, _level.height - 1) == "#":
			draw_rect(Rect2(x * T, _level.height * T, T, 900), Color("392d66"))
	# contorno das paredes expostas
	for y in _level.height:
		for x in range(_x0, _x1):
			if _level.cell(x, y) != "#":
				continue
			if _level.cell(x - 1, y) != "#" and x > 0:
				draw_rect(Rect2(x * T, y * T, 4, T), Color("08070a"))
			if _level.cell(x + 1, y) != "#" and x < _level.width - 1:
				draw_rect(Rect2((x + 1) * T - 4, y * T, 4, T), Color("08070a"))
