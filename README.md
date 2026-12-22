# Letícia: companheira virtual 2D (18+)

Godot **4.7.2**, GDScript, Android. Funciona offline e sem permissões.
Personagem original da autoria do projeto.

## Situação
- [x] 1. Projeto base e personagem provisória
- [x] 2. Malha, ossos, molas e tela de ajuste
- [x] 3. Toque e expressões
- [ ] 4. Necessidades, comida, banho, sono e save
- [ ] 5. Afeto, diálogos, loja e roupas
- [ ] 6. Otimização, testes em aparelho e exportação

## Testar
Abra `project.godot` no Godot e pressione F5. Testes automáticos:

    godot --headless --path . --import
    godot --headless --path . --script res://tests/run_tests.gd

Para rever a tela de idade, apague `settings.cfg` (Projeto > Abrir pasta de dados do usuário).

## Estrutura
| Pasta | Conteúdo |
|---|---|
| `art/leticia` | Um PNG por camada |
| `data/characters` | Ossos, camadas e pesos em `.tres` |
| `data/springs` | Perfis de mola em `.tres` |
| `scripts/core` | Preferências, FPS, pausa e verificação de idade |
| `scripts/character` | Montagem, molas, animação e ajustes salvos |
| `scripts/touch` | Zonas de toque e reconhecimento de gestos |
| `scripts/reactions` | Humor, reações, expressões, olhar e gesto da mão |
| `scripts/ui` | Tela de idade, HUD, tela de ajuste e enquadramento |
| `tools` | Gerador da arte provisória |

## Trocar a arte
Substitua o PNG de mesmo nome em `art/leticia`, com o mesmo tamanho e enquadramento.
Se o tamanho mudar, ajuste `texture_origin` (canto superior esquerdo) e, se preciso,
`texture_scale` da camada em `data/characters/leticia.tres`. Coordenadas: origem entre
os pés, Y negativo para cima, altura de cerca de 1.500 px. `AtlasTexture` também funciona.

`tools/build_placeholder.gd` sobrescreve os PNGs e o `leticia.tres`: não use depois de
colocar a arte final.

## Malha e molas
- `grid`: divisões da malha. Total máximo de 1.500 vértices e 25 molas, validado ao montar.
- `bindings`: `RADIAL` (centro solto, borda presa) ou `GRADIENT` (de preso a solto).
- Botão **Molas**, só em compilações de teste: ajusta em tempo real. No editor, "Salvar"
  grava em `data/springs`; no celular, fica no aparelho, e "Copiar valores" gera o texto
  para passar ao projeto.

## Toque e reações
Tudo fica em `data/characters/leticia.tres`; os textos, em `locale/strings.csv`.
- `zones`: elipses presas a ossos. Com `intimate`, ela afasta a mão do jogador e nenhuma
  mola é acionada.
- `reactions`: regras em ordem; vale a primeira que combinar zona, gesto, humor e afeto.
- `expressions`: boca (camada do grupo `mouth`), pálpebras, sobrancelhas e rubor.
- Os botões de humor e afeto na tela só existem em compilações de teste, até as etapas 4 e 5.
