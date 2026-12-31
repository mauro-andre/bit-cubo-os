# Bit Cubo Desktop — Shell e Design System (Fase 0/1)

Implementação inicial do **Bit Cubo Shell** próprio (Quickshell/Qt Quick sobre niri) e do
design system **bitcubo-ui**, sem substituir o DMS.

Documentos de referência:

- [`../docs/BITCUBO-SHELL.md`](../docs/BITCUBO-SHELL.md) — arquitetura e roadmap;
- [`../docs/BITCUBO-DESIGN.md`](../docs/BITCUBO-DESIGN.md) — identidade visual e design system;
- [`../docs/BITCUBO-MVP.md`](../docs/BITCUBO-MVP.md) — escopo do MVP e critérios de migração.

## Estrutura

```
bitcubo-desktop/
├── shell.qml                     # entrada Quickshell (config root = bitcubo-desktop/)
├── bitcubo-shell/                # componentes do shell (módulo BitCubo.Shell)
│   ├── Bar.qml                   # barra de vidro, dots, pins, abas/colunas, relógio
│   ├── Niri.qml                  # adaptador niri via event-stream (tempo real)
│   ├── Background.qml            # wallpaper da marca na camada background
│   └── qmldir
└── bitcubo-ui/                   # design system (módulo BitCubo.UI)
    ├── tokens/bitcubo.tokens.json  # fonte de verdade dos tokens
    ├── scripts/generate.py         # gera Theme.qml e icons/IconCatalog.js
    ├── Theme.qml                   # GERADO (não editar à mão)
    ├── GlassSurface.qml            # superfície de vidro Lucid
    ├── BitIcon.qml                 # ícone semântico (Fluent Regular/Filled, MIT)
    ├── IconButton.qml              # botão de ícone
    ├── BitButton.qml               # botão textual (primary/tonal/outline/ghost/destructive)
    ├── BitChip.qml                 # chip selecionável (pílula)
    ├── BitSwitch.qml               # interruptor on/off
    ├── BitMenuItem.qml             # item de menu/context menu
    └── icons/                      # SVGs + icons.json + IconCatalog.js (gerado) + licença MIT
```

Inter no design system: os arquivos `Inter-{Regular,Medium,SemiBold,Bold}.ttf` (OFL) estão
em `system_files/usr/share/fonts/bitcubo/Inter/` na imagem; na VM de desenvolvimento ficam em
`~/.local/share/fonts/Inter/`.

## Desenvolvimento de tokens/ícones

```bash
cd bitcubo-desktop/bitcubo-ui
# edite tokens/bitcubo.tokens.json ou icons/icons.json
python3 scripts/generate.py
```

O gerador reescreve `Theme.qml` e `icons/IconCatalog.js` e avisa se algum SVG do manifesto
estiver ausente. `Theme.qml` e `IconCatalog.js` são versionados junto com as fontes.

## Rodar na VM de desenvolvimento

Pré-requisitos na VM: `bitcubo-desktop/` sincronizado em `~/bitcubo-desktop`, fontes Inter em
`~/.local/share/fonts/Inter/`, e a regra de blur no niri (já presente em
`system_files/usr/share/bit-cubo/niri/config.kdl`; na VM foi adicionada ao
`~/.config/niri/config.kdl`):

```kdl
layer-rule {
    match namespace="^bitcubo-shell-bar$"
    background-effect { blur true }
}
```

Com a VM ligada (`scripts/vm-up.sh`) e o runtime do DMS/Quickshell disponível:

```bash
# envia o shell para a VM (a partir do host)
tar czf - bitcubo-desktop | scripts/vm-ssh.sh 'rm -rf ~/bitcubo-desktop && tar xzf - -C ~'

# dentro da VM, parando o DMS só na sessão de preview:
systemctl --user stop dms.service
BITCUBO_SHELL_LIGHT=0 dms qs -c ~/bitcubo-desktop
```

- Tema claro: `BITCUBO_SHELL_LIGHT=1`.
- Reduzir movimento: `BITCUBO_SHELL_REDUCE_MOTION=1`.
- Depurar/desacelerar o motion: `BITCUBO_MOTION_SCALE=4` (multiplica as durações dos tokens; padrão 1).
- O DMS continua instalado; voltar é só reiniciar `dms.service`.
- O runner precisa exportar `NIRI_SOCKET`, `WAYLAND_DISPLAY` e `DBUS_SESSION_BUS_ADDRESS`
  (na sessão do usuário: `systemctl --user show-environment`).

## O que a Barra v0.2 faz

- Vidro Lucid real: tinta + gradiente sutil + hairline; blur via `background-effect` do
  niri (fallback visual sem blur se o compositor não suportar).
- Launcher button, workspace dots (até 5, com urgência), pins com indicador de app aberto
  (clique foca/abre; botão do meio abre nova janela), abas = colunas do workspace ativo do
  niri (incluindo janelas flutuantes).
- Abas: ícone do app + título + contagem de janelas empilhadas; aba focada expande com
  container em acento, indicador inferior e ações inline:
  - ciclo de 3 modos (normal 50% → coluna 65% → maximizado → normal) com ícone/ação
    contextual (expandir / maximizar / restaurar);
  - fechar (também no botão do meio da aba).
- **Drag reorder**: arraste pins para reordenar; arraste abas para reordenar as colunas no
  niri (`move-column-to-index`), com transição dos itens deslocados. Janelas flutuantes não
  são arrastadas.
- **Menu de contexto** (botão direito, `PopupWindow` em vidro):
  - na aba: expandir para 65%, largura normal (50%), maximizar/restaurar, fullscreen,
    flutuar/tile, mover para outro workspace, fechar aba;
  - no pin: focar janela aberta, abrir nova janela;
  - abre com fade/scale a partir do ponteiro, fecha ao clicar fora (ou Escape).
- Botão `+` abre nova aba do Bit Cubo Web (`BITCUBO_WEB_CLI`, padrão `bitcubo-web`).
- Relógio/data à direita.
- Tema dark/light gerado dos tokens (`Theme.dark`), Inter como fonte de UI; componentes
  base do `bitcubo-ui` já usados pela barra.
- **Movimento (tokens do design system):**
  - abas com modelo estável (`ListModel` atualizado in-place): a aba focada
    expande/contrai, ações entram com fade/scale, indicador inferior anima e abas
    novas/removidas fazem fade;
  - workspace dots com pill ativo deslizando entre posições;
  - hover/press com realce e micro-escala em pins, botões e abas;
  - barra surge com fade + deslize curto no início da sessão;
  - tudo respeita `reduceMotion` (durações viram 0) e o `motionScale` de depuração.
- Estado do niri via `niri msg --json event-stream` (sem polling contínuo), com
  reconexão automática e leitura inicial de outputs.

## Limitações conscientes desta fase

- Ordem dos pins fica em memória nesta fase; persistência entra no settings da Fase 2.
- Launcher button chama `bitcubo-launcher` (CLI padrão); o launcher próprio entra na Fase 3.
- Percentual da coluna (65%) ainda vem dos tokens, sem settings persistente (Fase 2).
- Sem i18n/catálogos ainda (textos em inglês; Fase 2).
- Sem blur via `ext-background-effect` no runtime ainda; usando layer-rule do niri.
- Sem lock/greeter/notificações/tray/control center/settings (fases seguintes do MVP).
- Ícones de app/favicon via tema XDG; fallback por letra do app.
