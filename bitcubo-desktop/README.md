# Bit Cubo Desktop — Shell e Design System (Fase 0/1)

Implementação do **Bit Cubo Shell** próprio (Quickshell/Qt Quick sobre niri) e do
design system **bitcubo-ui**. Desde 31/12/2026 é o shell padrão da imagem, com o DMS
mantido como rollback (`bitcubo-shell session-mode dms`).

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
│   ├── Config.qml                # settings persistente (schema v1) + watchChanges
│   ├── Launcher.qml              # launcher/spotlight overlay (busca de apps)
│   ├── Clipboard.qml             # histórico da área de transferência (cliphist)
├── bitcubo-auth/
│   └── AuthScreen.qml            # tela de autenticação compartilhada Lock/Greeter
├── lock.qml                      # Bit Cubo Lock (WlSessionLock + PAM, mesmo AuthScreen)
├── greeter.qml                   # Bit Cubo Greeter (greetd + niri, mesmo AuthScreen)
│   ├── SystemStatus.qml          # estado compartilhado (áudio, Bluetooth, rede, bateria)
│   ├── Notifier.qml              # NotificationServer, histórico, DND, toasts, badges
│   ├── NotificationCenter.qml    # central de notificações (overlay à direita)
│   ├── NotificationToasts.qml    # toasts de notificação (canto superior direito)
│   ├── Updates.qml               # atualizações nativas (bootc/uupd, progresso, pós-update)
│   ├── SessionMenu.qml           # menu de energia/sessão (bloquear/suspender/sair/reiniciar/desligar)
│   ├── Osd.qml                   # OSD de volume/microfone/brilho/teclado/manter acordado/cor (pill de vidro)
│   ├── ControlCenter.qml         # control center (toggles, áudio, rede, brilho, bateria)
│   ├── Settings.qml              # painel de configurações (aparência/display/barra/notificações/atalhos/atualizações/sobre)
│   ├── Background.qml            # wallpaper da marca na camada background
│   └── qmldir
└── bitcubo-ui/                   # design system (módulo BitCubo.UI)
    ├── tokens/bitcubo.tokens.json  # fonte de verdade dos tokens
    ├── i18n/en_US.json             # catálogo fonte (inglês)
    ├── i18n/pt_BR.json             # catálogo pt_BR (fallback en_US)
    ├── scripts/generate.py         # gera Theme.qml, IconCatalog.js e I18nCatalog.js
    ├── Theme.qml                   # GERADO (não editar à mão)
    ├── I18n.qml                    # singleton de tradução/formatação de data
    ├── GlassSurface.qml            # superfície de vidro Lucid
    ├── BitIcon.qml                 # ícone semântico (Fluent Regular/Filled, MIT)
    ├── IconButton.qml              # botão de ícone
    ├── BitButton.qml               # botão textual (primary/tonal/outline/ghost/destructive)
    ├── BitChip.qml                 # chip selecionável (pílula)
    ├── BitSwitch.qml               # interruptor on/off
    ├── BitMenuItem.qml             # item de menu/context menu
    ├── BitSlider.qml               # slider (volume, brilho, largura da coluna, escala)
    ├── BitSelect.qml               # seletor suspenso inline (resolução, etc.)
    ├── KineticScroll.qml           # rolagem inercial padronizada (rodinha/touchpad)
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

O gerador reescreve `Theme.qml`, `icons/IconCatalog.js` e `i18n/I18nCatalog.js`, e avisa
se algum SVG do manifesto ou chave de tradução estiver ausente. Os arquivos gerados são
versionados junto com as fontes.

## Configuração e CLI (Fase 2)

- Settings do usuário: `~/.config/bit-cubo/shell/settings.json` (schema `configVersion: 1`).
- Defaults do sistema: `/usr/share/bit-cubo/shell/defaults.json` (fallback embutido).
- CLI: `bitcubo-shell` (em `system_files/usr/bin/bitcubo-shell`):

```bash
bitcubo-shell ensure                 # seed idempotente / migração com backup
bitcubo-shell status                 # configuração efetiva
bitcubo-shell get bar.wideColumnPercent
bitcubo-shell set theme light
bitcubo-shell theme toggle           # dark|light|toggle|get
bitcubo-shell language pt_BR         # auto|en_US|pt_BR|get
bitcubo-shell set bar.wideColumnPercent 70
bitcubo-shell set appearance.blurStrength 80   # 16..160 px (padrão 56)
bitcubo-shell set terminal.opacity 70          # 50..100 % (kitty/Alacritty)
bitcubo-shell set launcher.showWebApps false
bitcubo-shell display set Virtual-1 scale 1.75 # mode|scale|transform|vrr|off|position (auto disponível)
bitcubo-shell display set HDMI-A-1 mode 3840x2160@60.000
bitcubo-shell display set HDMI-A-1 position 1920 0   # posição lógica x y (ou auto)
bitcubo-shell display layout "eDP-1=0,0;HDMI-A-1=1920,0" # arranjo completo em uma reload do niri
bitcubo-shell session lock|suspend|logout|reboot|poweroff   # ações de sessão (binds/menu; lock = Bit Cubo Lock QML/PAM)
bitcubo-shell session-mode status|bitcubo|dms                # sessão padrão do shell + rollback DMS
bitcubo-shell osd volume up|down|mute                        # volume + OSD (PipeWire/wpctl)
bitcubo-shell osd mic-mute toggle                            # microfone + OSD
bitcubo-shell osd brightness up|down                         # brilho da tela (brightnessctl)
bitcubo-shell osd kbd-brightness up|down|toggle              # luz de fundo do teclado (se existir)
bitcubo-shell keyboard set br,us                              # layouts xkb do niri (br,us | us,br | br | us), ao vivo
bitcubo-shell ipc session-menu toggle                         # menu de energia/sessão
bitcubo-shell ipc keep-awake toggle                           # manter acordado (idle inhibit)
bitcubo-shell ipc keep-awake on 30                            # ativa com timer (min; 0 = sem limite)
bitcubo-shell ipc keep-awake off                              # desliga
bitcubo-shell set session.idleLockMinutes 30                  # bloqueio automático por inatividade (0 = nunca; padrão 15)
bitcubo-shell set appearance.wallpaperDark /caminho/wall.png    # wallpaper do modo escuro (ou 'default')
bitcubo-shell set appearance.wallpaperLight default             # wallpaper do modo claro
bitcubo-shell set osd.position top-center                       # bottom-center|top-center|bottom-right|bottom-left
bitcubo-shell set osd.durationMs 2400                           # 800..5000 ms
bitcubo-shell set osd.showKeepAwake false                       # volume/mic/brightness/keyboard/keepAwake/color
bitcubo-shell set bar.pins kitty,dev.duxlabs.files,bitcubo-web
bitcubo-shell launcher toggle       # abre/fecha o launcher via IPC local
bitcubo-shell notifications toggle  # abre/fecha a central de notificações via IPC
bitcubo-shell clipboard toggle|open|close # histórico da área de transferência via IPC (Mod+V)
bitcubo-shell color-pick            # seletor de cor (slurp -p + grim + wl-copy + OSD; Mod+Shift+C)
bitcubo-shell set notifications.dnd true
bitcubo-shell ipc theme toggle      # IPC local (socket ~/run/user/<uid>/bitcubo-shell.sock)
```

- O shell observa o arquivo (`watchChanges`): mudanças feitas pela CLI (tema, idioma,
  percentual, pins, blur) aplicam **ao vivo**, sem reiniciar; mudanças feitas na UI gravam
  no mesmo arquivo.
- **Tema do sistema nos apps:** trocar o tema (UI, IPC ou CLI) chama
  `bitcubo-shell sync-theme`, que atualiza o modo claro/escuro real do sistema:
  `gsettings` (`color-scheme`, `gtk-theme` `adw-gtk3`/`adw-gtk3-dark`, ícones
  `Papirus-Light`/`Papirus-Dark`) e o portal XDG (Qt/Dux/VSCodium/Chromium/Flatpak),
  `~/.config/gtk-{3,4}.0/dank-colors.css` com a paleta Bit Cubo, tema do kitty
  (`~/.config/kitty/bit-cubo-theme.conf`, recarrega com `SIGUSR1`; um
  `~/.config/kitty/kitty.conf` mínimo gerenciado inclui o config do sistema e aplica a
  opacidade, respeitando um kitty.conf próprio do usuário) e do Alacritty
  (`~/.config/alacritty/bit-cubo-theme.toml` + import se não houver config do usuário,
  com a opacidade do terminal),
  `~/.config/dgop/colors.json`, as cores do niri (`~/.config/niri/bitcubo/colors.kdl` —
  foco/bordas seguem dark/light, recarregado ao vivo) e o estado legado do greeter/rollback
  DMS (`session.json` com `isLightMode`, `~/.cache/dms/dms-colors.json` com paletas dark/light
  e `default` sincronizado). Também roda no início da sessão (`bitcubo-shell-session`) para
  o login já nascer coerente. Tema GTK próprio do usuário é preservado (só `adw-gtk3*` é
  gerenciado) e um `colors.kdl` personalizado à mão não é sobrescrito.
- **Intensidade do blur:** `appearance.blurStrength` (16–160 px, padrão 56 = Lucid) é
  aplicada pelo `bitcubo-shell sync-blur` ao bloco global `blur { passes 3; offset N }`
  do niri (mesma conversão do DMS: `offset = round(px / 14, 1)`; 56 → 4, 112 → 8). O
  bloco é atualizado no arquivo de layout incluído (`bitcubo/layout.kdl`; `dms/layout.kdl`
  em configs legadas) sem duplicar seções, recarregado ao vivo pelo niri; vale para o shell
  e janelas translúcidas.
- Migrações de versão fazem backup antes (`settings.json.bak-AAAAmmdd-HHMMSS`); JSON inválido
  ou versão futura bloqueiam gravação em vez de sobrescrever escolhas do usuário.
- i18n: `en_US` é a fonte e o fallback; `pt_BR` é o catálogo traduzido. `language: auto`
  resolve pelo locale do ambiente (`LC_ALL`/`LC_MESSAGES`/`LANG`), sem gravar escolha por
  cima; escolha explícita `en_US`/`pt_BR` sempre prevalece. Datas da barra e menus seguem o
  idioma.

## Control center (Fase 4 inicial)

- **Cluster de status na barra** (agrupado em uma pílula, antes do sino):
  rede com ícone **Wi-Fi** (teal conectada, `wifi-off` desconectada) ou **cabo/ethernet**
  (`Plug Connected`, teal quando conectada por cabo), Bluetooth (só se houver adaptador;
  teal quando ligado), volume (ícone por nível/mudo; neutro ou dourado quando mudo; roda
  do mouse ajusta direto) e bateria em laptop (ícone + percentual sempre juntos; teal
  quando carregando, dourado ≤30%, vermelho ≤15% com pulso suave respeitando
  `reduceMotion`, e ícone `battery-charge` quando carregando). Quando **Manter acordado**
  está ativo, um ícone de olho (`eye` filled, cor ativa) aparece no fim da pílula de
  status como indicador do modo; ele some ao desligar e clicar nele abre o Control Center.
  O cluster é **um único alvo de hover**: passar o mouse em qualquer ícone destaca a
  pílula inteira (como um grupo do DMS); clicar em qualquer ponto do grupo abre o Control
  Center. Não há mais botão de engrenagem dedicado na barra.
- Também abre por `Mod+A` (bind do niri) ou `bitcubo-shell control-center toggle`;
  painel glanceável à direita abaixo da barra (sem scrim).
- Toggles rápidos: **Wi-Fi** (`Quickshell.Networking`), **Bluetooth**
  (`Quickshell.Bluetooth`), **Não perturbar**, **Tema** e **Manter acordado**
  (`IdleInhibitor` do Quickshell → `zwp_idle_inhibitor_v1` no niri) em largura total;
  estados indisponíveis degradam com legenda “Sem adaptador” e ficam desabilitados.
  **Manter acordado** é estado de sessão (não persiste entre reinícios): clique alterna
  ligado/desligado; quando ligado, chips escolhem o timer (15 min, 30 min, 1 h, 2 h ou
  sem limite), com contagem restante no subtítulo e desligamento automático ao expirar.
  Também funciona por `Mod+Alt+I` ou `bitcubo-shell ipc keep-awake <toggle|on [min]|off>`;
  cada mudança mostra um OSD curto no centro inferior (ícone de olho) e, enquanto está
  ativo, um ícone de olho aparece na pílula de status da barra. O Manter acordado também
  pausa o **bloqueio automático por inatividade**: com ele ativo o `IdleMonitor` fica
  desligado e, ao desligar, a contagem recomeça do zero.
- **Áudio**: volume e mute do sink padrão via `Quickshell.Services.Pipewire`
  (`PwObjectTracker` + `PwNodeAudio`); sem sink mostra “Sem saída de áudio”.
- **Rede**: resumo da conexão atual (Wi-Fi/cabeada, nome e estado) via
  `Quickshell.Networking`; **lista de redes Wi-Fi** em cartão recolhível: clique no
  cabeçalho para expandir, com ordenação (conectada/conhecida/sinal), status
  (conectada/conectando), cadeado para redes protegidas, **ícone de sinal em 4 níveis**
  (`wifi-1`…`wifi-4`, também usado na barra e no resumo quando conectado) e **prompt de
  senha inline** (`connectWithPsk`, Enter conecta, Esc cancela). O scanner só é ligado
  enquanto a seção está expandida e é desligado ao recolher/fechar. Redes conhecidas
  conectam direto.
- **Bluetooth**: cartão recolhível com **lista de dispositivos** quando o adaptador está
  ligado; a busca só roda com a seção expandida e para ao recolher/fechar; clique
  conecta/desconecta (pareados) ou pareia (novos), com estados
  Conectado/Pareado/Pareando em cores de estado.
- **Bateria** via `UPower.displayDevice` com percentual normalizado corretamente
  (`percentage` 0–1 convertido para 0–100%).
- **Perfil de energia**: chips Desempenho/Equilibrado/Econômico via
  `Quickshell.Services.UPower` (`PowerProfiles`, power-profiles-daemon); o cartão só
  aparece quando o daemon responde.
- **Brilho** via `brightnessctl` (somente quando há backlight); **Bateria** via
  `Quickshell.Services.UPower` (somente em laptop com bateria).
- **Atualizações**: cartão de resumo (em dia / disponível / preparada / erro / progresso)
  que abre Configurações > Atualizações.
- **Energia e sessão**: botão de energia no cabeçalho abre o `SessionMenu` (bloquear via
  Bit Cubo Lock próprio com wallpaper/tema, suspender, sair, reiniciar, desligar com
  confirmação inline); também em `Mod+X` ou `bitcubo-shell ipc session-menu toggle`.
- **OSD de vidro** (pill 320×50, blur real, respeita `reduceMotion`): posição, duração
  e tipos são configuráveis em Configurações → OSD (`osd.position`, `osd.durationMs`,
  `osd.showVolume/showMic/showBrightness/showKeyboard/showKeepAwake/showColor`). Padrão no centro
  inferior, 1,9 s: volume (ícone por nível, barra e %, dourado quando mudo), microfone
  (mudo/ativo), brilho da tela (ícone `sun`), **brilho do teclado retroiluminado**
  (ícone `keyboard`) quando o laptop expõe um LED `*kbd*backlight*` e feedback de
  **manter acordado** (ligado/desligado/timer) e **cor copiada** (amostra da cor +
  `Copiado #RRGGBB`). Cada tipo pode ser desligado individualmente. As teclas de
  mídia/brilho (volume, mudo, microfone, brilho da tela/teclado, touchpad) chamam
  `bitcubo-shell osd` e o `seed.sh` garante esses binds em configs migradas do DMS que
  os tinham perdido.
- Botão de engrenagem abre o painel de Configurações; fecha com Esc/clique fora.

## Configurações (Fase 4 inicial)

- Overlay central em vidro (sem scrim), aberto pela engrenagem do control center,
  `bitcubo-shell settings toggle` ou IPC `settings toggle`.
- Sidebar agrupada por contexto: **Personalização** (Aparência, Tela e monitores,
  Barra e abas, Teclado, Mouse e touchpad, OSD), **Comportamento** (Launcher,
  Notificações, Atalhos), **Conectividade** (Wi-Fi, Bluetooth) e **Sistema**
  (Atualizações, Energia, Sessão e bloqueio, Terminal, Sobre), com títulos de seção
  dentro das páginas.
- **Aparência**: grupos “Tema e idioma” (tema, idioma) e “Movimento e vidro”
  (reduzir movimento, intensidade do desfoque 16–160 px com `BitSlider`).
- **Tela e monitores** (niri outputs ao vivo via event-stream):
  - **Arranjo dos monitores**: mapa proporcional ao tamanho lógico, com arraste dos
    monitores e encaixe magnético nas bordas dos vizinhos (preferência direcional ao
    soltar sobre outro monitor), além dos presets **Automático / Lado a lado /
    Empilhados**. O layout completo é enviado de uma vez via
    `bitcubo-shell display layout "saída=x,y;..."` (ou `position auto`), gravado como
    `position x=.. y=..` no bloco `output` do niri (ou `bitcubo-display.kdl`) e aplicado
    com um reload.
  - Um cartão por monitor com resolução (seletor suspenso `BitSelect` com todas as
    resoluções do monitor), taxa de atualização (chips quando há mais de uma), escala
    75–300% em passos de 5% (`BitSlider`, com preview local sem saltar até o niri
    aplicar), orientação 0°/90°/180°/270° e VRR quando o monitor suporta. Aplica ao vivo
    e persiste no bloco `output` correspondente da configuração do niri (edita o
    primeiro bloco que casa com a saída ou cria `bitcubo-display.kdl` incluído no config;
    recarrega o niri).
- **Barra e abas**: layout (largura da coluna estendida 55–90%) e apps fixados.
- **Notificações**: preferências (DND) e histórico (contagem + limpar).
- **Wi-Fi e Bluetooth** (grupo **Conectividade**): mesmas listas, senha inline, busca e
  pareamento do control center, em páginas próprias; a busca só roda enquanto a página
  correspondente está aberta.
  - **MAC do adaptador e redes salvas:** a página de Wi-Fi mostra o MAC original
    (permanente) do adaptador Wi-Fi com botão de copiar (`wl-copy`) e, se o MAC atual
    estiver diferente (ex.: randomizado pelo NetworkManager/Fedora), mostra também o
    MAC em uso. Abaixo da lista de redes, a seção **Redes salvas e MAC** lista todos os
    perfis Wi-Fi (`bitcubo-shell wifi info --json`, via `nmcli`/D-Bus) com o MAC de cada
    conexão (em uso quando ativa, manual configurado ou política padrão) e permite
    expandir cada perfil para escolher o **MAC clonado** (`Default`, `Preserve`,
    `Permanent`, `Random`, `Stable` por conexão, `Stable` por SSID ou `Manual` com
    endereço `AA:BB:CC:DD:EE:FF`), além de `Conectar automaticamente`, `Economia de
    energia` e `Reconectar` na conexão ativa. Grava em
    `802-11-wireless.cloned-mac-address`/`connection.autoconnect`/`802-11-wireless.powersave`
    via `bitcubo-shell wifi set-mac|set-autoconnect|set-powersave|reconnect`.
- **Mouse e touchpad** (inspirado no DMS): lê e grava os blocos `mouse`/`touchpad` do
  `~/.config/niri/bitcubo/input.kdl` via `bitcubo-shell input get|set` e recarrega o niri
  ao vivo. Mouse: velocidade do ponteiro, perfil de aceleração (Default/Adaptive/Flat),
  rolagem natural, velocidade e método de rolagem, canhoto e emulação de clique do meio.
  Touchpad: tocar para clicar, velocidade do ponteiro, rolagem natural, velocidade de
  rolagem, sensibilidade de pinçar, perfil de aceleração, métodos de rolagem e de
  clique, arrastar com toque/travar arrasto, desativar ao digitar/com mouse externo,
  clique do meio e canhoto.
- **Energia** (inspirado no DMS): perfis separados para **Na tomada (AC)** e **Bateria**
  (seletor só aparece com bateria; sem bateria vale AC), com **Bloquear automaticamente
  após**, **Desligar telas após** (DPMS via niri), **Desligar telas após bloquear**,
  **Suspender o sistema após**, **Comportamento ao suspender** (Suspender / Hibernar /
  Suspender e depois hibernar, quando `logind CanHibernate` permite) e **Bloquear antes
  de suspender**. O shell usa `IdleMonitor` por perfil (pausados pelo Manter acordado),
  `niri msg action power-off-monitors`/`power-on-monitors` com despertar por atividade,
  lock automático via Bit Cubo Lock e `bitcubo-shell session suspend` (que aplica o
  comportamento, opcionalmente bloqueia e suspende). O lock notifica o shell via IPC
  `lock-state` para desligar telas após bloquear. Persistido em `power.*` no
  `settings.json` (`lockSeconds/displayOffSeconds/displayOffAfterLockSeconds/suspendSeconds`,
  `suspendBehavior`, `lockBeforeSuspend`); o valor legado `session.idleLockMinutes`
  continua respeitado na migração e espelhado para compatibilidade.
- **Teclado**: escolha os layouts xkb configurados no niri (`br,us`, `us,br`, `br` ou
  `us`; ABNT2/US com `Alt+Shift`) e o layout ativo. A CLI `bitcubo-shell keyboard set
  <layouts>` grava o bloco `xkb` em `~/.config/niri/bitcubo/input.kdl` e recarrega o niri
  ao vivo; o `seed.sh` detecta o layout do KDE/locale no primeiro login.
- **Atualizações** (imagem do sistema): versão instalada e imagem preparada via
  `pkexec bootc status --json`, verificação com `pkexec bootc upgrade --check`;
  **Atualizar agora** executa `systemctl start uupd-manual.service` e acompanha o
  progresso pelos registros JSON do uupd no journal (barra, etapa, % e erros
  amigáveis/detalhes). Com imagem pronta, oferece **Reiniciar agora** / **Desligar**
  com contagem regressiva de 5 s cancelável. Estado compartilhado pelo singleton
  `Updates` (também usado no Control Center).
- **Papel de parede**: escolha separada para modo escuro e claro
  (`appearance.wallpaperDark/wallpaperLight`), com miniaturas do catálogo do sistema
  (`/usr/share/bit-cubo/wallpapers/{dark,light}`) e do usuário
  (`~/.local/share/bit-cubo/wallpapers/{dark,light}`), aplicação ao vivo no
  `Background.qml`, no Bit Cubo Lock (`session lock`) e no estado legado do Dux Greeter
  (`session.json`); escolhas atuais aparecem mesmo fora do catálogo.
- **OSD**: cartão de posição (`BitSelect`: centro inferior/superior, canto inferior
  direito/esquerdo), slider de duração (800–5000 ms) e switches por tipo (volume,
  microfone, brilho, luz do teclado, Manter acordado e seletor de cor), tudo ao vivo.
- **Launcher**: switch “mostrar apps web no launcher” (`launcher.showWebApps`, aplica
  ao vivo no launcher) e lista de PWAs instalados (via `pwa-list.sh`) com abrir e
  fixar/remover da barra.
- **Terminal**: tema sincronizado com o shell e slider de opacidade 50–100%
  (`terminal.opacity`), aplicado ao kitty e ao Alacritty pelo `sync-theme`, com botão
  “Reaplicar tema”.
- **Atalhos**: grupos Shell / Sistema / Teclas de mídia e brilho, mais os **layouts de
  teclado** informados pelo niri (chips clicáveis para trocar via `switch-layout`).
  Em niri, `Mod` é a tecla **Super/Windows** por padrão (`Mod+Space` = launcher,
  `Mod+A` = control center, `Mod+Comma` = configurações, `Mod+Alt+L` = lock); o
  `niri-binds-cleanup` e o `seed.sh` restauram binds essenciais do shell que a migração
  antiga do DMS removia (sem sobrescrever binds personalizados).
- **Sessão e bloqueio**: página aponta para **Energia**, onde os tempos de bloqueio,
  desligar telas e suspender ficam por fonte de energia; o bloqueio manual segue em
  `Mod+Alt+L`.
  O bloqueio usa o **Bit Cubo Lock** próprio (`lock.qml` + `bitcubo-auth/AuthScreen.qml`):
  `WlSessionLock`/`WlSessionLockSurface` do Quickshell + PAM (`login`), literalmente o
  mesmo `AuthScreen.qml` do **Bit Cubo Greeter** (`greeter.qml`, greetd + niri).
  O processo roda num scope transitório do `systemd --user`
  (`systemd-run --scope`) com `flock` em `bitcubo-lock.lock`, então sobrevive a
  restart/crash do `bitcubo-shell.service`; `swaylock` fica apenas como fallback legado
  se o runtime/config QML não existir. A tela mostra relógio + data locale, wallpaper
  desfocado, cartão de vidro com avatar/inicial, campo de senha, **Caps Lock em dourado**
  (LED do teclado), layout ativo no canto (pílula igual à do greeter), tentativas falhas
  com feedback e botão Desbloquear/Enter; `Enter` vazio é ignorado. A autenticação usa
  PAM (`login`), limpa o campo e devolve foco após erro.
- **Sobre** (versão, runtime, compositor, caminho do settings).
- Tudo persiste em `settings.json` via `Config` e reflete ao vivo no shell (display
  persiste no niri).
- **Bit Cubo Greeter:** padrão no greetd (`/etc/greetd/config.toml` → `/usr/bin/bitcubo-greeter`),
  rodando sobre niri com a mesma tela `AuthScreen.qml` do lock. Login via
  `Quickshell.Services.Greetd`, seletor de usuário/sessão (quando há mais de um),
  relógio/data no locale do último usuário, Caps Lock, tema/wallpaper/idioma/layout de
  teclado sincronizados por snapshots em `/var/cache/bit-cubo/greeter/users/<usuário>/`
  (o `sync-theme`, `keyboard set` e o seed atualizam sem tocar no `settings.json`), memória
  de último usuário/sessão em `state.json` e retorno automático ao greeter após logout.
  O Dux Greeter continua instalado como rollback (`bitcubo-shell greeter-mode dms`, voltar
  com `greeter-mode bitcubo`).
- Ainda não cobre: HDR/custom modelines, acervo/criador de wallpapers (hoje há os dois
  da marca + imagens colocadas nas pastas do usuário) e editor de binds do niri. O arranjo
  usa posições lógicas do niri; não há espelhamento de monitores (o niri não suporta mirror).

## Tray SNI (Fase 3)

- Itens do `org.kde.StatusNotifierItem` via `Quickshell.Services.SystemTray`, exibidos
  como ícones na direita da barra (antes do sino), com resolução de ícone por pixmap/URL
  ou fallback `Quickshell.iconPath(item.icon)`.
- Clique esquerdo: `activate()` (ou abre menu quando o item é `onlyMenu`); clique do
  meio: `secondaryActivate()`; roda: `scroll()`.
- Botão direito: menu DBusMenu do próprio app renderizado no nosso `PopupWindow` de
  vidro via `QsMenuOpener` (ícones, separadores, itens desabilitados/checados,
  `triggered()`), sem escurecer o fundo; fecha com Esc ou clique fora.
- **Submenus navegáveis**: itens com filhos mostram seta e abrem um nível com cabeçalho
  de voltar + título; cada nível mantém seu próprio `QsMenuOpener` (suporta vários
  níveis, ex.: Mais fundo → Nível 3).
- Sem itens no tray, a faixa e o separador ficam ocultos.

## Notificações (Fase 3)

- Servidor `org.freedesktop.Notifications` via `Quickshell.Services.Notifications`
  (`Notifier.qml`), com histórico de notificações rastreadas, ações e DND persistido
  (`notifications.dnd` em `settings.json`).
- **Toasts** de vidro no canto superior direito (5 s, pausa no hover, fechar dispensa;
  ações inline quando o app envia ações).
- **Central de notificações** (sino na barra ou `bitcubo-shell notifications toggle`):
  agrupada por app (cabeçalho com ícone, nome, contagem e botão de limpar grupo;
  clique no cabeçalho recolhe/expande), notificações com horário, resumo, corpo, ações
  inline e dispensar individual; chip de Não perturbar, limpar tudo e estado vazio;
  fecha com Esc ou clique fora. Não escurece o fundo (scrim é reservado para modais
  como o launcher, como no DMS).
- **Badges**: sino com contagem no canto da barra (preenchido quando há notificações,
  `bell-off` dourado em DND) e badge vermelho nas abas de apps com notificações
  (casamento por desktop entry/app name/ícone, como no DMS).
- Com DND ativo, novas notificações continuam no histórico mas não geram toast.

## Clipboard e Color Picker

- **Histórico da área de transferência** (`Mod+V`, `bitcubo-shell clipboard toggle`):
  overlay modal em vidro com scrim, busca incremental, lista de entradas de texto e
  imagem do `cliphist` (até 120 itens recentes), navegação `↑`/`↓`, `Enter` copia de
  volta via `cliphist decode | wl-copy`, `Delete` remove a entrada, botão **Limpar
  tudo** (`cliphist wipe`), `Esc`/clique fora fecha. O ícone de lixeira aparece na
  linha selecionada ou sob o mouse.
- O histórico é alimentado pelo `bitcubo-clipboard.service` (systemd user, habilitado em
  `graphical-session.target.wants`), que executa
  `/usr/libexec/bit-cubo/clipboard-watch.sh` com dois watchers
  `wl-paste --type text|image --watch cliphist store`; se um watcher sair, o serviço
  reinicia os dois. Os dados ficam em `~/.cache/cliphist/db` (o pacote `cliphist` entra
  na imagem).
- **Color Picker** (`Mod+Shift+C`, `bitcubo-shell color-pick`): `slurp -p` seleciona o
  ponto (clique ou Esc para cancelar), `grim -g <ponto> -t ppm -` captura o pixel, a CLI
  parseia o PPM P6 e copia `#RRGGBB` (maiúsculo) via `wl-copy`; em seguida envia
  `osd color #RRGGBB` ao shell, que mostra o OSD com amostra da cor e `Copiado #RRGGBB`
  (controlado por Configurações → OSD → Seletor de cor / `osd.showColor`). A CLI resolve
  `WAYLAND_DISPLAY`/`NIRI_SOCKET` também pelo ambiente do `systemd --user`, então
  funciona a partir dos binds do niri e de terminais.
- Atalhos listados em Configurações → Atalhos; binds em
  `system_files/usr/share/bit-cubo/niri/bitcubo/binds.kdl` e no `niri-binds-cleanup`.
  Em instalações existentes, o `seed.sh` adiciona `Mod+V`/`Mod+Shift+C` uma única vez
  quando essas teclas ainda não estão definidas, sem sobrescrever binds do usuário.

## Launcher (Fase 3 inicial)

- Overlay layer-shell em tela cheia com cartão de vidro central, scrim e animação de
  entrada; busca em `DesktopEntries` (apps nativos/Flatpak) + **web apps/PWAs** via
  `/usr/libexec/bit-cubo/pwa-list.sh` (bitcubo-web + `chrome-*.desktop` legados),
  ordenada por prefixo e nome, com Enter/↑↓/Esc e clique.
- Web apps aparecem com subtítulo “App web”, deduplicadas dos desktop entries nativos;
  abrem por `bitcubo-web app <slug>` (fonte bitcubo-web) ou `/usr/libexec/bit-cubo/pwa-open.sh`.
  Overrides de dev: `BITCUBO_WEB_CLI`, `BITCUBO_PWA_LIST_CLI`, `BITCUBO_PWA_OPEN_CLI`.
- **Ações de contexto**: Abrir app, **Abrir nova janela** (web app via `pwa-open.sh --new`,
  sem focar a janela existente), Fixar/Remover da barra e as **ações extras declaradas
  pelo app** (`Actions=` do `.desktop`, ex.: “Nova janela privada”).
- Abre pelo botão de apps da barra, por `bitcubo-shell launcher toggle` ou pela tecla
  `Mod+Space` (bind do niri apontando para `bitcubo-shell launcher toggle`).
- **Botão direito no app** abre menu de contexto em vidro: abrir app e fixar/remover da
  barra (persistido em `bar.pins`; a barra atualiza ao vivo).
- IPC local simples via `SocketServer` do Quickshell em
  `$XDG_RUNTIME_DIR/bitcubo-shell.sock` (linhas de texto: `launcher toggle`,
  `theme toggle`, `language pt_BR`).

## Sessão padrão e rollback (systemd user)

- Arquivos na imagem: `/usr/bin/bitcubo-shell-session` (script de sessão) e
  `/usr/bin/bitcubo-qt-runtime` (runner próprio: chama `dqr_main()` direto de
  `libdux-qt-runtime.so.0`, sem depender do binário `dms`), além de
  `/usr/lib/systemd/user/bitcubo-shell.service`.
- A imagem cria `/usr/lib/systemd/user/niri.service.wants/bitcubo-shell.service`;
  o DMS continua instalado, mas não é mais iniciado por padrão.
- `bitcubo-shell-session` usa `BITCUBO_SHELL_CONFIG` (padrão `/usr/share/bit-cubo/shell`),
  garante settings (`ensure`), aplica tema/blur (`sync-theme`/`sync-blur`), destrava o
  keyring em autologin com senha vazia e inicia `bitcubo-qt-runtime -p <config>` com o
  ambiente Wayland/niri da sessão.
- `seed.sh` migra `~/.config/niri/dms/` → `~/.config/niri/bitcubo/` (backup datado em
  `~/.config/niri.pre-bitcubo-migracao-*`), troca os includes do `config.kdl` e limpa binds
  que chamam o binário `dms` (atalhos de screenshot viram ações nativas do niri; Task
  Manager vira Mission Center; cheatsheet abre Settings → Atalhos).
- Troca/rollback por usuário, sem editar unidades à mão:

```bash
bitcubo-shell session-mode status    # mostra enabled/active de bitcubo-shell e dms
bitcubo-shell session-mode dms       # rollback: para/mascara bitcubo, habilita/inicia dms
bitcubo-shell session-mode bitcubo   # volta ao Bit Cubo Shell
```

  O comando também troca os includes dos fragmentos niri (`bitcubo/` ↔ `dms/`) e recarrega
  o niri; o backup da migração permanece intacto. Na VM de desenvolvimento a unidade de
  usuário usa `BITCUBO_SHELL_CONFIG=/home/mauro/bitcubo-desktop` e a árvore niri já foi
  migrada para `bitcubo/` (o rollback acima foi testado ida e volta).

## Rodar na VM de desenvolvimento

Pré-requisitos na VM: `bitcubo-desktop/` sincronizado em `~/bitcubo-desktop`, fontes Inter em
`~/.local/share/fonts/Inter/`, e a regra de blur da barra no niri (já presente em
`system_files/usr/share/bit-cubo/niri/config.kdl`; na VM foi adicionada ao
`~/.config/niri/config.kdl`). Os painéis flutuantes (control center, settings, launcher,
notificações e toasts) pedem blur pelo `ext-background-effect-v1` direto do QML
(`BackgroundEffect.blurRegion`), então não precisam de layer-rule própria:

```kdl
layer-rule {
    match namespace="^bitcubo-shell-bar$"
    background-effect { blur true }
    popups {
        background-effect { blur true; xray false }
    }
}
```

Com a VM ligada (`scripts/vm-up.sh`) e o runner disponível em `~/.local/bin` (ou `/usr/bin`):

```bash
# envia o shell para a VM (a partir do host)
tar czf - bitcubo-desktop | scripts/vm-ssh.sh 'rm -rf ~/bitcubo-desktop && tar xzf - -C ~'

# dentro da VM, parando o shell atual e rodando o config de desenvolvimento:
systemctl --user stop bitcubo-shell.service
BITCUBO_SHELL_LIGHT=0 bitcubo-qt-runtime -p ~/bitcubo-desktop
```

- Tema claro: `BITCUBO_SHELL_LIGHT=1`.
- Reduzir movimento: `BITCUBO_SHELL_REDUCE_MOTION=1`.
- Depurar/desacelerar o motion: `BITCUBO_MOTION_SCALE=4` (multiplica as durações dos tokens; padrão 1).
- O DMS continua instalado como rollback; `bitcubo-shell session-mode` alterna entre os dois.
- O runner precisa exportar `NIRI_SOCKET`, `WAYLAND_DISPLAY` e `DBUS_SESSION_BUS_ADDRESS`
  (na sessão do usuário: `systemctl --user show-environment`).

## O que a Barra v0.2 faz

- **Regiões fluidas**: a barra é um `RowLayout` com áreas independentes — à esquerda
  launcher/workspace dots/pins, no centro a faixa de abas flexível (`Layout.fillWidth`) e
  à direita um grupo próprio (`rightRegions`) com tray, cluster do Control Center,
  notificações e relógio. Cada região expõe `implicitWidth`/`implicitHeight` (inclusive
  as que crescem/recolhem, como o cluster ao mostrar o indicador de Manter acordado), então
  o layout reflui sozinho: nada é posicionado por `x` fixo nem sobrepõe a região vizinha.
- **Multi-monitor**: `shell.qml` instancia um `Background` e uma `Bar` por saída via
  `Variants { model: Quickshell.screens }`; cada barra usa o workspace ativo/abas da sua
  própria saída (`Niri.activeWorkspaceFor/activeColumnsFor/workspaceDotsFor`) e mostra
  tray/status/relógio independentes. Overlays únicos (launcher, settings, control center,
  central de notificações, session menu, OSD e toasts) abrem na tela focada.
- Vidro Lucid real: tinta + gradiente sutil + hairline; blur via `background-effect` do
  niri (fallback visual sem blur se o compositor não suportar). Barra e popups usam
  layer-rule do niri; cartões flutuantes (control center, settings, launcher, central de
  notificações e toasts) fixam a região de blur arredondada no próprio cartão via
  `BackgroundEffect.blurRegion` (`ext-background-effect-v1`).
- Launcher button, workspace dots (até 5, com urgência), pins com indicador de app aberto
  (clique foca/abre; botão do meio abre nova janela), abas = colunas do workspace ativo do
  niri (incluindo janelas flutuantes).
- Abas: ícone do app + título + contagem de janelas empilhadas; aba focada expande com
  container em acento, indicador inferior e ações inline. Janelas do Bit Cubo Web usam o
  favicon PNG do site gravado pelo host CEF em `~/.cache/bit-cubo/web/favicons/`
  (`bitcubo-web watch` transmite linhas JSON ao vivo — título, URL, favicon, loading e
  progresso — enquanto há abas web) e, sem favicon (ex.: New Tab) ou em apps instalados,
  o ícone do app/marca Bit Cubo Web — nunca só a letra inicial. **Barra de carregamento:**
  abas do Bit Cubo Web mostram na base uma trilha fina preenchida com o progresso real do
  CEF (`OnLoadingProgressChange`/`OnLoadingStateChange`), completa e some suavemente ao
  terminar (substitui o indicador de foco durante o carregamento). Abas e pins renderizam
  os ícones em `sourceSize` proporcional ao `devicePixelRatio` da saída (`smooth` +
  `mipmap`), sem serrilhado em HiDPI:
  - ciclo de 3 modos (normal 50% → coluna 65% → maximizado → normal) com ícone/ação
    contextual (expandir / maximizar / restaurar);
  - fechar (também no botão do meio da aba).
- **Rolagem com inércia:** todas as áreas roláveis (abas horizontais da barra, launcher,
  clipboard, control center, central de notificações, settings/sidebar e dropdowns
  `BitSelect`) usam o mesmo `KineticScroll` com o mesmo toque do DMS: touchpad com
  `pixelDelta` (fase de scroll) escala por 3.5, acumula momentum (0.92/0.15) e ao soltar
  os dedos faz fling com velocidade calculada dos últimos 100 ms, atrito 0.96 por frame
  de 16 ms, vel. máx. 2500 px/s e parada em 5 px/s; entalhes de roda usam `angleDelta`
  (60 px por entalhe) animados por mola criticamente amortecida; `flickDeceleration:
  1500` e `maximumFlickVelocity: 2000` para arrasto; listas aninhadas deixam o wheel
  seguir para o painel pai ao atingir o topo/fim.
- **Drag reorder**: arraste pins para reordenar; arraste abas para reordenar as colunas no
  niri (`move-column-to-index`), com transição dos itens deslocados. Janelas flutuantes não
  são arrastadas.
- **Menu de contexto** (botão direito, `PopupWindow` em vidro):
  - na aba: expandir para 65%, largura normal (50%), maximizar/restaurar, fullscreen,
    flutuar/tile, **Instalar como app** (somente em abas do navegador Bit Cubo Web com
    URL http/https: chama `bitcubo-web install-window`, usando o título e o favicon da
    janela; o app entra no launcher/Configurações e mostra notificação de sucesso/erro),
    mover para outro workspace, fechar aba;
  - no pin: focar janela aberta, abrir nova janela;
  - abre com fade/scale a partir do ponteiro, fecha ao clicar fora (ou Escape).
- Botão `+` abre nova aba do Bit Cubo Web (`BITCUBO_WEB_CLI`, padrão `bitcubo-web`).
- Relógio/data à direita.
- Tema dark/light gerado dos tokens (`Theme.dark`) com persistência e troca ao vivo via
  `bitcubo-shell`, propagado para os apps do sistema via `sync-theme` (GTK/Qt/portal,
  terminais, Dux/VSCodium/Chromium); Inter como fonte de UI; componentes base do
  `bitcubo-ui`.
- Intensidade do desfoque configurável (16–160 px, padrão 56) em Configurações >
  Aparência; aplica ao vivo o blur global do niri.
- Config persistente: pins (ordem), percentual da coluna (55–90, padrão 65), tema, idioma e
  `reduceMotion`; i18n `en_US` + `pt_BR` na barra, menus e datas.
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

- Launcher cobre apps de `DesktopEntries` + web apps/PWAs; busca de arquivos, ações
  (calculadora, sistema, etc.) e desinstalar web apps ficam para depois.
- Tray: sem configuração de ordem/ocultar itens ainda.
- Notificações: histórico em memória (não persiste entre reloads/sessões); inline reply
  ainda não; grupos não têm “silenciar app”.
- Control center/Settings: Wi-Fi cobre redes abertas/WPA-PSK (redes enterprise/EAP ainda
  não); Bluetooth pareia/conecta sem UI de confirmação de passkey/agente; a página de
  atualizações só consulta versão/checagem (aplicar e reiniciar/desligar dependem do
  agente polkit); ainda faltam editor de binds do niri e páginas de web apps/terminal;
  Settings é overlay do shell (não janela separada ainda).
- Binds: os padrões da marca foram migrados para `~/.config/niri/bitcubo/binds.kdl` e
  não chamam mais o binário `dms` — `Mod+X`/bloqueio/volume/mudo/microfone/brilho/luz do
  teclado apontam para `bitcubo-shell`, mídia usa `playerctl`, Task Manager abre Mission
  Center, cheatsheet abre Settings → Atalhos e `Print`/`Ctrl+Print`/`Alt+Print` usam as
  ações nativas de screenshot do niri (UI/região, tela cheia, janela). Recursos DMS que
  ainda não têm equivalente (night mode — adiado a pedido do usuário —, notepad,
  scratchpad, dash de mídia/wallpaper, rename workspace, perfis de saída) foram
  removidos dos binds até serem portados. Ações de energia usam `systemctl` no
  contexto da sessão ativa; bloqueio usa o Bit Cubo Lock próprio (fallback legado:
  `swaylock`). O OSD de teclado
  só aparece em hardware que exponha o LED de luz de fundo via
  `brightnessctl`/`/sys/class/leds` (passos de ~20% e toggle).
- O frame usa o runner próprio `bitcubo-qt-runtime` sobre `libdux-qt-runtime` (sem
  `dms`); blur dos cartões usa `ext-background-effect-v1` via `BackgroundEffect` do
  runtime. O pacote DMS permanece apenas para rollback/fallback (e o Dux Greeter de
  rollback segue lendo seu estado legado, mantido em sincronia pelo `sync-theme`; o Bit
  Cubo Greeter padrão usa os snapshots em `/var/cache/bit-cubo/greeter/`).
- `sync-theme` cobre apps GTK/Qt via portal/gsettings, kitty, Alacritty, Dux, VSCodium,
  Chromium, cores do niri e estado legado do greeter/DMS; apps que ignoram o modo do
  sistema (ou têm tema próprio fixo) continuam precisando de configuração no próprio app.
  O blur é global do niri (como no DMS), então a intensidade também afeta janelas
  translúcidas de terceiros.
- Ícones de app/favicon via tema XDG (favicons das janelas do Bit Cubo Web vêm do host
  CEF); fallback por letra do app só quando não há ícone algum.
