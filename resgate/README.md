# De Novo, Amor? (nome provisório)

Plataforma e ação 2D. Ela atravessa a cidade à noite, a bolsadas, para resgatar o namorado
sequestrado por um guaxinim DJ. Godot **4.7.2**, GDScript, offline e sem coleta de dados.
Projeto independente do que está na raiz do repositório.

## Jogar
Abra `resgate/project.godot` no Godot e pressione F5.

| Ação | Teclado | Controle | Toque |
|---|---|---|---|
| Correr | A/D ou setas | analógico ou direcional | alavanca |
| Caminhar | segurar Q | analógico de leve | alavanca de leve |
| Olhar para cima (a câmera sobe) | W ou seta para cima | cima | cima |
| Pular (segure para subir mais) | Espaço, Z | A | PULO |
| Bolsada (com cima/baixo muda a direção) | J, X | X | BOLSA |
| Dash, atravessa golpes sem dano | K, C, Shift | RB | DASH |
| Golpe dourado (dano 2) | bolsada durante o dash | igual | DASH e BOLSA |
| Agachar em espacate | segurar S ou seta para baixo | baixo | baixo |
| Rastejar (túneis) | baixo + lado | igual | alavanca na diagonal para baixo |
| Abraçar gatinho: cura 2 corações | botão do café perto dele | igual | botão amarelo |
| Café: 3 acertos enchem um copo, 1 copo cura 1 coração | L, E | B | CAFÉ |
| Zoom | roda do mouse, + e -, 0 volta | barra na pausa | pinça ou botão ZOOM |
| Olhar ao redor | segurar V e mover o mouse | analógico direito | |
| Mãos: clique dá tapa, segurar agarra, soltar arremessa | mouse: esquerdo = mão esquerda, direito = direita | | encostar o dedo perto dela (ou dele) |
| Boneca de pano (liga e desliga). Rolando rápido, atropela | R | Y | MOLE |
| Dormir em qualquer chão. Na cama, vai ao mundo dos sonhos | F | Back | SONO |
| Descer de toldo | baixo + pular | igual | igual |
| Chamar gatinho de armadura (fase 3) | 1, 2 e 3 | LB chama, LT troca | tocar na carta |
| Interagir (casa, bruxa caída) | E, L | B | botão amarelo |
| Abraço e beijo (casa, os dois perto) | G; de novo gira, pulo solta | LB | botão AMOR |
| Trocar de personagem (casa) | Tab, T | R3 | botão TROCA |
| Pausa | Esc, P | Start | II |

## Vidas
São 3 por fuga (máximo 9). Ao morrer ela vira boneca de pano e volta ao último poste com uma vida a menos.
Balões com o rosto dela (`+` no mapa) dão vida extra, uma vez por fuga (até 4 por fase).

## Game over e segunda chance
Sem vidas, ela desmaia na cena `scripts/ui/faint.gd`: o desenho enviado vira um boneco articulado.
Arrastar puxa o corpo mole; clicar gasta uma das 5 estrelas (`TRIES`) e tem 8% de chance (`CHANCE`) de
acordá-la, cerca de 1 em 3 no total. Se acordar, volta ao último poste com uma vida e tudo o que tinha.
Se não, final ruim. O save já é gravado como fuga nova antes da cena: fechar o jogo não desfaz a derrota.
O recorte e os ossos vêm de `tools/recorta_desmaio.py`.

## Refrigerantes e finais
São 5 em cada fase (D, M, N, B e ?), 20 no total. No mapa: `d`, `m`, `q`, `u` e `?`. Ficam guardados entre fugas
e só se perdem no game over sem acordar (em casa, servem para dar à namorada).

| Final | Como | Imagem |
|---|---|---|
| Bom | entrar no portal com os 20, na primeira vez | `art/cenas/final_bom.jpg` |
| Casa | entrar no portal sem os 20: dá para voltar às fases e buscar | |
| Ruim | game over sem acordar | `art/cenas/final_ruim.jpg` |

Os sabores (`FLAVORS` em `scripts/main.gd`: Dengo, Namoro, Beijo, Mistério) só aparecem depois do primeiro
final bom. O M ainda não tem nome. Saves antigos são convertidos: cada refri achado vai para a fase certa.

As duas imagens vêm dos desenhos enviados (`tools/recorta_casal.py`): o bom é a foto do casal, o ruim é ela derrotada.

## Fase 3: ondas
`data/fase_03.txt`, tema `lixao`. Tudo em `scripts/world/arena.gd`: `WAVES` (inimigos de cada onda), `PAY`
(moedas por inimigo), `CROWD` e `TEAM` (limites na tela). Morrer volta à mesma onda, com algumas moedas.

| Gatinho | Moedas | Papel |
|---|---|---|
| Garfo, lata de sardinha | 3 | rápido, bate de perto |
| Estilingue, capacete de tampa | 4 | atira tampinhas de longe |
| Panela e tampa de lixeira | 5 | aguenta mais e empurra |

Os números ficam em `KINDS` (`scripts/actors/ally.gd`). A bruxa (`witch.gd`) tem barreira de frente: só apanha de
costas, enquanto recarrega, ou com o próprio glitter devolvido pela bolsada. Na metade da vida ela chama capangas.
Os desenhos vêm de `tools/recorta_bruxa.py`; rabo, chapéu e respiração se mexem em `witch.gdshader`. O resto da
arte vem de `tools/build_lixao.cjs`.

## Bruxa caída e smash
Derrotada, a bruxa vira `Fallen` (`scripts/actors/fallen.gd`): boneca articulada com gravidade, que leva bolsada e tapa.
Perto dela, E abre o `Smash` (`scripts/ui/smash.gd`): mão ou taco até encher o JUÍZO (`NEED`). Ela pede desculpas,
passa a atender o telefone e deixa o chapéu como troféu. É opcional.

## Casa
Fase `data/casa.txt`, tema `casa`, lógica em `scripts/home/`. Tabelas de comidas, amigos, móveis e lugares em
`pantry.gd` (a ordem é a do save: só acrescente no fim). Telefone (também no menu de pausa) chama até 5 visitas,
a cozinha serve o que elas pedem em troca de gorjeta, e a porta volta a qualquer fase. As moedas que sobram da fase 3 vão para casa.

Em casa dá para jogar com o namorado (Tab ou "Jogar com ele" na pausa): `Buddy` (`scripts/home/buddy.gd`) é o boneco com ossos dele, que anda, pula, fica mole (R) e usa as mãos como ela: botão esquerdo e direito do mouse (no toque e no controle, o botão da bolsa). Clique rápido é tapa; segurar agarra uma visita e soltar arremessa; segurar nela é cafuné.
As visitas (`scripts/home/guest.gd`) comentam o beijo do casal e apanham de bolsa, dash ou mão: voam girando, derrubam umas às outras e, com três golpes seguidos, caem tontas por 3 segundos.
Elas revidam (`Guest.REVENGE`): umas vão para cima, outras arremessam. O golpe empurra, sem tirar vida; o dash desvia e a bolsa rebate.
Quem apanha muito (7 golpes, com alívio de 1 a cada 3 segundos) desmaia por 14 segundos; comida ou uma sacudida com a mão acorda antes.
As mãos dela também pegam as visitas. Segurar na cabeça da bruxa ou dos gatinhos (`Guest.pet`) faz ronronar; no corpo, levanta.
A bruxa caída da fase 3 também pode ser puxada pela cabeça, pelos braços e pelas pernas (`Fallen.pull`).

Quando os dois se encontram, `Couple` (`scripts/home/couple.gd`) faz o abraço, o beijo e o giro no colo.

No quarto, `Cuddle` (`scripts/ui/cuddle.gd`) é o minigame de dengo. `ACTS` lista as brincadeiras; `can` diz qual refri abre cada uma.
Carinho e tapa valem na cabeça, nas mãos, nas canelas (tapinha na perna) e nos pés; em outro lugar ela desvia, de frente ou de costas.
"Virar de costas" troca o desenho (`ela_costas`, mesmos ossos). A primeira barra cheia dá o casaco.

Golpes (tapa, travesseirada, smash) usam o medidor FORÇA, que sobe e desce sozinho: quanto mais alto, mais a pele
amassa (`Puppet.dent`) e mais o corpo balança. As barras "Distorção" e "Balanço" regulam os dois e ficam no save.

`Puppet` (`scripts/ui/puppet.gd`) anima qualquer desenho com ossos. Recorte e articulações: `tools/recorta_bonecos.py`, `tools/recorta_casal.py` (namorado, costas, finais)
e `tools/ossos.py`. Móveis, comidas e quarto: `tools/build_casa.cjs`.

## Molejo
`Jiggle` (`scripts/actors/jiggle.gd`) embrulha o desenho de cada personagem (heroína, inimigos, chefes, gatinhos, visitas) e o estica, amassa e balança conforme ele acelera: pouso amassa, pulo estica, arrancada inclina. A barra "Distorção" (pausa e minigames) regula o tamanho; "Balanço", quanto tempo treme. Com Distorção no zero, desliga.

## Mundo dos sonhos
Dormir numa cama (`Z` no mapa) abre `data/sonho_01.txt`: gravidade leve, ovelhas-trampolim (`o`), nuvens
que somem (`~`), despertadores (`a`), placas `w` e `n`, e o coração dourado (`h`). Vencer dá um coração
permanente, guardado no save (`dreams`, um bit por sonho) e mantido em fugas novas. Ele aparece em cima do
coração vermelho e é o primeiro a gastar. Perder no sonho só acorda, sem contar derrota, e o tempo não corre.
A arte vem de `tools/build_sonho.cjs`; `sleep` usa o desenho enviado `dormir.png`.

## Trocar a arte
Cada animação é uma folha em `art/<personagem>/<animação>.png`, em grade, lida da esquerda
para a direita. As medidas ficam em `art/sprites.json`: `cw`/`ch` é o quadro na folha; na
heroína, `ox`/`oy` é onde ele se encaixa no quadro cheio (`fw`/`fh`), pois a sobra vazia foi
cortada para economizar memória. As versões `_dor` aparecem com 2 corações ou menos.

**Para usar poses suas**, substitua o PNG e, no JSON, use `cw` 420, `ch` 414 e apague `ox`,
`oy`, `fw` e `fh`. Heroína: quadros de 420x414,
até 6 por linha, virada para a direita, sola do pé em (210, 384), fundo transparente.
Quadros: `idle` 8, `look_up` 6, `walk` 11, `run` 10, `jump` 3, `fall` 2, `land` 3, `dash` 2, `attack` 5, `attack_up` 5,
`attack_down` 4, `dash_attack` 5, `crouch` 4, `crawl` 8, `hug` 8, `sleep` 12, `hurt` 1, `heal` 6, `dead` 4. Se mudar a quantidade, ajuste `n` no JSON.

As folhas atuais são geradas (Node com Playwright, Python com numpy, ffmpeg):

    python3 tools/recorta_poses.py # limpa os desenhos de art_source/enviadas (exige scipy e pillow)
    node tools/build_heroina.cjs   # recorta art_source/heroina.png e anima (poses em heroina.cjs)
    #  também gera art/corpo: partes soltas usadas pelas mãos (hands.gd) e pela boneca de pano (ragdoll.gd)
    node tools/build_mundo.cjs     # inimigos, chefe, namorado, itens, blocos e fundo
    python3 tools/build_audio.py   # efeitos e músicas

`look_up`, `walk`, `jump`, `fall`, `land`, `crouch`, `dash_attack` e o fim de `dead` usam os desenhos enviados inteiros;
as demais são animadas por recorte.
Rodar `build_heroina.cjs` sobrescreve poses trocadas à mão.

## Editar a fase
`data/fase_01.txt`, um caractere por bloco de 64 px:

| | | | |
|---|---|---|---|
| `#` sólido | `-` toldo atravessável | `^` espinho | `X` placa que cai (2 blocos) |
| `G` andaime horizontal | `E` andaime vertical | `S` vapor | `c` café |
| `r` rato | `p` pombo | `l` lixeira | `B` chefe |
| `P` início | `C` poste (salva e cura) | `D` porta da arena (20 blocos) | `N` namorado |

`R` é a base de uma ladeira (6 de largura por 3 de altura, sobe para a direita), `K` caçamba de
pedras, `k` caixote, `b` gato cestinha, `O` bola de demolição, `H` piano pendurado.
`:` fundo de túnel, `%` teto baixo de túnel (só dá para passar rastejando), `g` gatinho,
`T`, `A`, `M` e `V` placas do túnel, do gatinho, das mãos e da boneca de pano. `1` a `9` são as placas de dica (`scripts/world/hint.gd`).
O pulo alcança 3 blocos de altura e 4 de distância; com dash, cerca de 6.
A sensação do movimento se ajusta nas constantes no topo de `scripts/actors/player.gd`.

Fase 2 (`data/fase_02.txt`, parque de diversões): `Q` canhão, `t` cama elástica, `j` caixa-surpresa,
`(` carrinho de montanha-russa (26 blocos de trilho), `W` roda-gigante; placas `y`, `z`, `Y`, `x`, `v` e `s`.
A arte vem de `tools/build_parque.cjs`. Uma fase nova entra na lista `PHASES` de `scripts/main.gd`.

## Testes

    godot --headless --path . --fixed-fps 60 res://tests/tests.tscn

Cobrem save, combate e um robô que joga as três fases até o fim (sem perder vida: prova que
dá para terminar, não que a dificuldade está boa). `tests/shots.tscn` fotografa a fase.

## Gerar
`tools/build.sh` cria `build/pagina` (web) e `build/windows/DeNovoAmor.exe`; precisa dos
modelos de exportação oficiais. O perfil Android existe, mas ainda não foi testado:
exige o SDK e uma chave de assinatura, que nunca deve entrar no repositório.

## Decisões técnicas
- **Desempenho:** arte pré-renderizada, projéteis e efeitos reaproveitados, inimigos dormem
  fora da tela, contato por retângulos, blocos vizinhos fundidos em uma só colisão.
- **Save:** JSON com versão, SHA-256, gravação atômica, cópia `.bak` e limites por campo.
  Detecta corrupção e edição casual; não impede trapaça de quem estiver decidido.

## Física

Pedras, bolas, globos, caixotes, pianos e lascas são `RigidBody2D` do motor
(`scripts/world/prop.gd`). Peso, quique, atrito e dano de cada um ficam na tabela `KINDS`.
A heroína continua com controle direto, para responder na hora, mas troca força com o mundo:
empurra e sobe em caixotes, é lançada conforme a velocidade do que a acerta, perde ritmo na
subida, embala na descida e desliza de espacate na ladeira.

| Armadilha | Como passar | Como usar a favor |
|---|---|---|
| Pedra que rola | pular ou dash | a bolsada devolve; o golpe dourado quebra |
| Bola do gato, globo do chefe | pular, dash ou espacate | a bolsada devolve e tira 2 |
| Bola de demolição | espacate ou dash | a bolsada muda o balanço contra os inimigos |
| Piano pendurado | correr quando a corda ranger | a bolsada derruba em cima dos inimigos |

Testes em paralelo: `tests/tudo.sh`.

## Arte enviada em folha

`tools/recorta_folha.py` corta `art_source/inimigos_grande.png` nos quadros do chefe, da lixeira,
do namorado, do rastro, do vapor e da cidade ao fundo. Os golpes que não vieram na folha
(parado, preparo, pancada e tonto) são montados a partir dos quadros dela.
`tools/recorta_fisica.py` faz o mesmo com `art_source/fisica_grande.png`: gato cestinha e peças de
física. `tools/build_fisica.cjs` desenha a lasca, a corrente e os gatinhos de abraçar
(`tools/gatinho.cjs`) e chama esse recorte no fim. `crawl` é o desenho enviado `rastejar.png`,
cortado em braços, pernas e tronco em `tools/heroina.cjs`.

## Fase 4: shopping de madrugada
Mapa em `data/fase_04.txt`, tema `shopping`, arte em `tools/build_shopping.cjs` (`so-bonecos` refaz só os personagens).
Caracteres novos: `J` escada rolante a favor e `R` contra, `_` piso encerado (no ar, logo acima do chão), `f` manequim,
`K` baia de carrinhos, `B` a sogra. O manequim (`mannequin.gd`) só anda pelas costas dela. A sogra (`mother.gd`) alterna chinelo
que vai e volta, bronca, bolsada giratória e salto; na metade da vida chove marmita. Chinelo rebatido volta nela e a deixa tonta.
Vencida, ela passa a atender o telefone de casa (`Pantry.MOTHER`). O final bom pede os 20 refrigerantes.
F11 ou Alt+Enter liga a tela cheia no PC.
