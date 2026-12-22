# Luna: companheira virtual 2D (18+)

Godot **4.7.2**, GDScript, Android. Funciona offline e sem permissões.

## Situação
- [x] 1. Projeto base e personagem provisória
- [ ] 2. Malha, ossos, molas e tela de ajuste
- [ ] 3. Toque e expressões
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
| `scripts/core` | Preferências, FPS, pausa e verificação de idade |
| `scripts/character` | Dados, montagem e animação parada |
| `scripts/ui` | Tela de idade, HUD e enquadramento |
| `data/characters` | Personagens em `.tres` |
| `tools` | Gerador da personagem provisória |

## Trocar a arte
Em `data/characters/luna.tres`, preencha `texture` e `texture_origin` da camada:
o PNG substitui as formas. Coordenadas: origem entre os pés, Y negativo para cima,
altura de cerca de 1.500 px. O `pivot` é o ponto em torno do qual a camada gira.
Atenção: `tools/build_placeholder.gd` sobrescreve esse arquivo.
