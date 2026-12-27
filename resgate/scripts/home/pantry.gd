class_name Pantry
## Tabelas da casa: comidas, amigos e decoração. A ordem é a do save: só acrescentar no fim.

const FOODS := [["pipoca", "Pipoca", 0], ["sanduiche", "Sanduíche", 1], ["sache", "Sachê", 1], ["cafezinho", "Café", 1], ["suco", "Suco", 1], ["bolo", "Bolo", 2]] ## [desenho, nome, preço]

## folha, animação parada, andando, pé, tamanho, comida favorita
const FRIENDS := [
	{"name": "Rato", "set": "rato", "idle": "run", "walk": "run", "foot": Vector2(110, 146), "size": 0.5, "food": 1, "says": ["Tem queijo?", "Vim de gravata. É formal, né?"]},
	{"name": "Pombo", "set": "pombo", "idle": "fly", "walk": "fly", "foot": Vector2(110, 170), "size": 0.5, "food": 0, "says": ["Pru.", "Bonita praça. Digo, sala."]},
	{"name": "Lixeira", "set": "lixeira", "idle": "idle", "walk": "idle", "foot": Vector2(110, 226), "size": 0.5, "food": 5, "says": ["Vai jogar isso fora?", "Aceito restos."]},
	{"name": "Gato cestinha", "set": "gato", "idle": "idle", "walk": "idle", "foot": Vector2(110, 236), "size": 0.52, "food": 4, "says": ["Cadê a cesta?", "Três pontos!"]},
	{"name": "Caixa-surpresa", "set": "caixa", "idle": "idle", "walk": "idle", "foot": Vector2(90, 190), "size": 0.6, "food": 3, "says": ["Surpresa. Sou eu.", "Prometo não socar."]},
	{"name": "DJ Guaxinim", "set": "chefe", "idle": "idle", "walk": "run", "foot": Vector2(270, 486), "size": 0.42, "food": 3, "says": ["Trouxe o set de seis horas!", "Som na caixa!"]},
	{"name": "Bruxa Gata", "set": "bruxa", "idle": "idle", "walk": "idle", "foot": Vector2(192, 627), "size": 0.42, "food": 2, "says": ["Eu já pedi desculpa.", "Ainda tem glitter no meu olho."]},
	{"name": "Gatinho do garfo", "set": "gato_garfo", "idle": "idle", "walk": "walk", "foot": Vector2(80, 160), "size": 0.62, "food": 2, "says": ["Hora extra é em sachê.", "Miau!"]},
	{"name": "Gatinho do estilingue", "set": "gato_tampinha", "idle": "idle", "walk": "walk", "foot": Vector2(80, 160), "size": 0.62, "food": 4, "says": ["Sofá aprovado.", "Miau."]},
	{"name": "Gatinho da panela", "set": "gato_panela", "idle": "idle", "walk": "walk", "foot": Vector2(80, 160), "size": 0.62, "food": 1, "says": ["Protegendo a geladeira.", "Miau?"]},
	{"name": "Dona Neide", "set": "sogra", "idle": "idle", "walk": "run", "foot": Vector2(240, 462), "size": 0.4, "food": 5, "says": ["Trouxe marmita.", "Quem varreu essa sala?"]},
]
const WITCH := 6
const DJ := 5
const MOTHER := 10
const PARTY := 5 ## convidados ao mesmo tempo

## [desenho, nome, preço, na parede]. O 0 é vazio.
const DECOR := [["", "Vazio", 0, false], ["sofa", "Sofá", 8, false], ["planta", "Planta", 4, false], ["abajur", "Abajur", 5, false], ["vitrola", "Vitrola", 9, false],
	["aquario", "Aquário", 10, false], ["arranhador", "Arranhador", 7, false], ["casaco", "O casaco", 0, false], ["quadro", "Retrato", 6, true], ["relogio", "Relógio", 5, true],
	["poster", "Pôster do DJ", 4, true], ["neon", "Neon", 9, true], ["disco", "Globo", 8, true], ["trofeu", "Chapéu", 0, true]]
const COAT := 7
const HAT := 13
const SPOTS := [[7.5, 14, false], [21.0, 14, false], [10.5, 8, false], [20.0, 8, false], [26.5, 8, false], [8.0, 11, true], [21.0, 11, true], [5.2, 5, true], [18.0, 5, true], [24.0, 5, true]] ## [coluna, linha do pé, na parede]
const WALLS := ["8763b2", "4f8f9c", "c9788a", "6f8f5a"]


## Bruxa e sogra só atendem depois das pazes.
static func speaks(i: int) -> bool:
	return (i != WITCH or Game.witch_sorry) and (i != MOTHER or Game.mother)


## Prêmios só entram no catálogo depois de ganhos.
static func unlocked(i: int) -> bool:
	return (i != COAT or Game.love > 0) and (i != HAT or Game.witch_sorry)
