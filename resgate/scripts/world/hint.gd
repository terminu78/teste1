class_name Hint
extends Node2D
## Placa de rua com a dica do controle em uso.

const TEXTS := {
	1: ["CORRER: A/D ou setas\nSegure Q para caminhar", "CORRER: alavanca à esquerda\nDe leve, ela caminha"],
	2: ["PULAR: Espaço ou Z\nSegure para ir mais alto", "PULAR: botão azul\nSegure para ir mais alto"],
	3: ["BOLSADA: J ou X\nTambém para cima e para baixo", "BOLSADA: botão rosa\nTambém para cima e para baixo"],
	4: ["DASH: K, C ou Shift. Atravessa golpes\nDASH + BOLSADA: golpe dourado", "DASH: botão verde. Atravessa golpes\nVERDE + ROSA: golpe dourado"],
	5: ["No ar, baixo + bolsada\nquica até em espinhos", "No ar, alavanca para baixo\n+ rosa: quica em espinhos"],
	7: ["ESPACATE: segure S ou seta para baixo\nPombo mergulhando? Passa por cima", "ESPACATE: alavanca para baixo\nPombo mergulhando? Passa por cima"],
	8: ["PEDRAS: pule, passe com o dash\nou rebata com a bolsa", "PEDRAS: pule, passe com o dash\nou rebata com a bolsa"],
	9: ["CAIXOTE: ande contra ele\nSuba e alcance o café", "CAIXOTE: ande contra ele\nSuba e alcance o café"],
	10: ["TÚNEL: segure S ou seta para baixo\ne ande para rastejar", "TÚNEL: alavanca na diagonal\npara baixo faz rastejar"],
	11: ["GATINHO: L ou E para abraçar\nCura 2 corações. Ele merece", "GATINHO: botão amarelo abraça\nCura 2 corações. Ele merece"],
	12: ["MOUSE: cada botão move uma mão\nClique: tapa. Segure: agarra e joga", "MÃO: encoste o dedo perto dela\nRápido: tapa. Segure: agarra e joga"],
	13: ["R: boneca de pano. R levanta\nSegure V: olhar com o mouse", "BONECA DE PANO: botão roxo\nAperte de novo para levantar"],
	14: ["SONHO: aqui você flutua\nOVELHA: caia em cima e quique", "SONHO: aqui você flutua\nOVELHA: caia em cima e quique"],
	15: ["Nuvem não gosta de peso\nSaia antes que ela suma", "Nuvem não gosta de peso\nSaia antes que ela suma"],
	16: ["REFRI: são 5 em cada fase\nD, M, N, B e ?", "REFRI: são 5 em cada fase\nD, M, N, B e ?"],
	17: ["CAMA ELÁSTICA: caia em cima\nPula o dobro", "CAMA ELÁSTICA: caia em cima\nPula o dobro"],
	18: ["CANHÃO: entre e segure a peruca\nEla jura que é natural", "CANHÃO: entre e segure a peruca\nEla jura que é natural"],
	19: ["CAIXA-SURPRESA: o soco passa\npor cima do espacate", "CAIXA-SURPRESA: o soco passa\npor cima do espacate"],
	20: ["CARRINHO: suba e segure firme\nBola vindo? Espacate", "CARRINHO: suba e segure firme\nBola vindo? Espacate"],
	21: ["RODA-GIGANTE: a vista é linda\nE dá sede", "RODA-GIGANTE: a vista é linda\nE dá sede"],
	22: ["GATINHOS: 1, 2 e 3 chamam\nEles trabalham por moedas", "GATINHOS: toque nas cartas\nEles trabalham por moedas"],
	23: ["GLITTER: a bolsada devolve\nDe costas, ela apanha", "GLITTER: a bolsada devolve\nDe costas, ela apanha"],
	24: ["SHOPPING: fechou às dez\nAs vitrines não sabem disso", "SHOPPING: fechou às dez\nAs vitrines não sabem disso"],
	25: ["ESCADA ROLANTE: siga as setas\nOu brigue com elas", "ESCADA ROLANTE: siga as setas\nOu brigue com elas"],
	26: ["MANEQUIM: só anda pelas suas costas\nEncare, e ele congela", "MANEQUIM: só anda pelas suas costas\nEncare, e ele congela"],
	27: ["PISO ENCERADO: ela não freia\nPule antes do buraco", "PISO ENCERADO: ela não freia\nPule antes do buraco"],
	28: ["CARRINHOS: ninguém está dirigindo\nPule, use o dash ou rebata", "CARRINHOS: ninguém está dirigindo\nPule, use o dash ou rebata"],
	29: ["CHINELO baixo: pule. Alto: espacate\nA bolsada devolve para a dona", "CHINELO baixo: pule. Alto: espacate\nA bolsada devolve para a dona"],
	6: ["CAFÉ: L ou E recupera vida\nBater enche o copo", "CAFÉ: botão amarelo cura\nBater enche o copo"],
}

var id := 1


func _ready() -> void:
	var panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color("171033")
	box.border_color = Color("4de3dc")
	box.set_border_width_all(3)
	box.set_corner_radius_all(8)
	box.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", box)
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", load("res://fonts/LilitaOne.ttf"))
	label.add_theme_font_size_override("font_size", 19)
	label.add_theme_color_override("font_color", Color("dffffb"))
	panel.add_child(label)
	add_child(panel)
	var refresh := func() -> void:
		label.text = TEXTS[id][1 if Game.touch else 0]
		panel.reset_size()
		panel.position = Vector2(-panel.get_combined_minimum_size().x / 2.0, -270)
	refresh.call()
	Game.touch_changed.connect(refresh)


## Aviso solto que aparece sobre algo com que ela pode interagir.
static func tip(y: float) -> Label:
	var t := Label.new()
	t.add_theme_font_override("font", load("res://fonts/LilitaOne.ttf"))
	t.add_theme_font_size_override("font_size", 20)
	t.add_theme_color_override("font_outline_color", Color("08070a"))
	t.add_theme_constant_override("outline_size", 8)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.size = Vector2(300, 30)
	t.position = Vector2(-150, y)
	t.z_index = 9
	return t


func _draw() -> void:
	draw_rect(Rect2(-5, -200, 10, 200), Color("08070a"))
	draw_rect(Rect2(-2, -200, 4, 200), Color("6b6394"))
