class_name Lessons
extends RefCounted
## Aulas da Nica: cada uma abre uma animação pronta, explica as poses principais
## e termina com a pessoa refazendo um pedaço. Só dados; quem executa é o Tutorial.
## practice: part = peça, frame = onde girar, dir = botão (+1/-1), min = quanto
## girar (rad), flat = frames que ficam sem o movimento até a pessoa acertar.

const LIST := [
	{"id": "nica_twerk", "title": "Twerk", "img": "paz",
		"intro": "Aula de twerk! É uma dança em ciclo: o fim emenda no começo, então ela repete sem parar.",
		"poses": [
			[0, "Frame 0, embaixo: joelhos abertos e quadril baixo. É a pose que marca a batida."],
			[3, "Frame 3, em cima: o quadril sobe e inclina para um lado, e o tronco inclina para o outro. Esse contrário dá o balanço."],
			[9, "Frame 9: a mesma pose espelhada. São só 3 frames entre uma pose e outra, por isso fica rápido e marcado."]],
		"practice": {"part": "Quadril", "frame": 3, "dir": 1, "min": 0.15, "flat": [3, 9, 15, 21, 23],
			"text": "Tirei a inclinação do meu quadril. No frame 3, toque em Girar+ uma ou duas vezes."}},
	{"id": "nica_espacate", "title": "Espacate", "img": "paz",
		"intro": "Aula de espacate! O segredo é o quadril descer ao mesmo tempo que as pernas abrem.",
		"poses": [
			[14, "Frame 14, preparação: subo os braços e fico na ponta. O público entende que vem algo grande."],
			[24, "Frame 24, chão: as coxas giram quase 90 graus e o quadril chega ao chão junto com elas."],
			[28, "Frame 28: um quique pequeno mostra o peso. Depois seguro a pose para dar tempo de ver."]],
		"practice": {"part": "Coxa E", "frame": 24, "dir": 1, "min": 1.2, "flat": [24, 28, 32, 44],
			"text": "Minha Coxa E ficou parada! No frame 24, toque em Girar+ até a perna deitar (umas 7 vezes)."}},
	{"id": "nica_pulo", "title": "Pulo", "img": "pula",
		"intro": "Aula de pulo! Todo pulo tem três partes: agachar, voar e amortecer.",
		"poses": [
			[8, "Frame 8, antecipação: agacho antes de subir. Sem isso o pulo parece sem força."],
			[12, "Frame 12, impulso: o corpo estica um pouco (escala Y maior) e os braços puxam para cima."],
			[19, "Frame 19, topo: subo rápido e freio aqui. A curva Saída na subida e a Entrada na descida imitam a gravidade."],
			[28, "Frame 28, chegada: joelhos dobram e o corpo achata. É o que dá peso."]],
		"practice": {"part": "Braço E", "frame": 12, "dir": 1, "min": 1.6, "flat": [8, 12, 19, 26, 28, 34],
			"text": "Meu Braço E não ajuda no impulso. No frame 12, toque em Girar+ até ele subir (umas 9 vezes)."}},
	{"id": "nica_soco", "title": "Soco", "img": "anda",
		"intro": "Aula de soco! O golpe dura só 3 frames. A força vem do que acontece antes e depois.",
		"poses": [
			[8, "Frame 8, antecipação: o corpo todo vai para trás, devagar."],
			[11, "Frame 11, impacto: 3 frames depois o braço já está esticado e o tronco foi junto."],
			[18, "Frame 18: seguro o golpe quase parada. Essa pausa deixa o olho perceber a força."]],
		"practice": {"part": "Braço D", "frame": 11, "dir": -1, "min": 1.2, "flat": [8, 11, 13, 18],
			"text": "Meu Braço D não foi! No frame 11, toque em Girar- até ele apontar para o lado (umas 7 vezes)."}},
	{"id": "nica_queda", "title": "Caindo", "img": "olha",
		"intro": "Aula de queda! Antes de cair eu tento me salvar. Isso deixa a cena engraçada e real.",
		"poses": [
			[12, "Frame 12, desequilíbrio: balanço de um lado para o outro e abro os braços."],
			[25, "Frame 25, caindo: a curva Entrada faz a queda ficar cada vez mais rápida."],
			[28, "Frame 28, impacto: chego ao chão, com braços e pernas atrasados."],
			[32, "Frame 32: quico um pouco. Cada quique é menor que o anterior, até parar."]],
		"practice": {"part": "Quadril", "frame": 28, "dir": 1, "min": 1.25, "flat": [25, 28, 32, 36, 39, 42, 59],
			"text": "Agora desço em pé! O Quadril leva o corpo todo: no frame 28, toque em Girar+ até eu deitar (umas 8 vezes)."}},
	{"id": "nica_arremesso", "title": "Arremessada", "img": "pula",
		"intro": "Aula de arremesso! Entro voando de fora da folha, giro, bato no chão e deslizo.",
		"poses": [
			[8, "Frame 8: no ar, ando e giro na mesma velocidade o tempo todo (curva Linear)."],
			[24, "Frame 24, primeira batida: encosto no chão e subo de novo, mais baixo."],
			[38, "Frame 38: caio deitada. O giro acaba aqui."],
			[46, "Frame 46: deslizo cada vez mais devagar (curva Saída) até parar."]],
		"practice": {"part": "Braço E", "frame": 16, "dir": 1, "min": 1.6, "flat": [0, 8, 16, 24, 31, 38, 42, 46, 54, 59],
			"text": "Com o braço colado pareço uma tábua. No frame 16, toque em Girar+ até o Braço E abrir (umas 9 vezes)."}},
]


static func find(id: String) -> Dictionary:
	for l in LIST:
		if l["id"] == id:
			return l
	return {}
