# Animador de Peças (Godot 4, iOS + Android)

Animação por peças estilo Flash, offline. Projeto Godot independente (esta pasta).

    godot --headless --path . --import
    godot --headless --path . --script res://tests/run_tests.gd   # testes de lógica
    godot --headless --path . --script res://tests/ui_smoke.gd    # toques simulados na interface
    # abrir project.godot no Godot e F5 para o editor

Editor atual: toque numa peça para selecionar, arraste para mover (grava keyframe),
Girar+/-, Master (liga a peça ao master anterior), Onion, Salvar. Linha do tempo e ▶.

Detalhes e roadmap: `docs/ARQUITETURA.md`.
