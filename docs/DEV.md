# Desenvolvimento & iteração (máquina de dev)

> Esta máquina é a FÁBRICA. Nada de instalar/rebasear aqui.
> Toda validação é feita em **VM local** (QEMU em container rootless, sem sudo).
> Instalação real: `docs/INSTALACAO.md` (máquina alvo com Kinoite).

## Estado atual (01/01/2027): Bit Cubo Shell padrão

- **Shell padrão:** Bit Cubo Shell (`bitcubo-desktop/`, QML/Quickshell) via
  `bitcubo-shell.service` (`niri.service.wants/bitcubo-shell.service`); runtime próprio
  `/usr/bin/bitcubo-qt-runtime` chama `dqr_main()` da `libdux-qt-runtime` (sem `dms qs`).
  O DMS continua instalado como rollback (`bitcubo-shell session-mode dms|bitcubo|status`).
- **Niri:** fragmentos em `~/.config/niri/bitcubo/*.kdl`; o `seed.sh` migra de `dms/`
  preservando edições e cria backup datado (`~/.config/niri.pre-bitcubo-migracao-*`).
  `niri-binds-cleanup` remove binds que chamam o binário `dms` (screenshots viram ações
  nativas do niri; Task Manager vira Mission Center flatpak; cheatsheet abre
  `bitcubo-shell settings open shortcuts`).
- **Tema:** `bitcubo-shell sync-theme` atualiza gsettings/GTK/Qt/kitty/Alacritty/Dux/
  VSCodium/Chromium, cores do niri (`bitcubo/colors.kdl`) e o estado legado do Dux
  Greeter/rollback DMS (`session.json`, `~/.cache/dms/dms-colors.json`).
- **Bit Cubo Web:** app/runtime independente (CEF `custom.3`, sem abas unificadas no shell;
- **Rolagem inercial padronizada (01/01/2027):** componente `bitcubo-ui/KineticScroll.qml`
  (WheelHandler com mola criticamente amortecida, `responsiveness: 18`, `wheelStep: 72`)
  aplicado em Bar tabs, Launcher, Clipboard, ControlCenter (painel + listas Wi-Fi/BT),
  NotificationCenter, Settings (sidebar, página, listas Wi-Fi/BT) e BitSelect; também
  padroniza `flickDeceleration`/`maximumFlickVelocity` para flick por arrasto.
- **Correções da rolagem inercial (02/01/2027):** o handler usava
  `PointerDevice.Touchpad` (inexistente; o enum é `PointerDevice.TouchPad`), então
  `acceptedDevices` ficava só com Mouse e o touchpad caía sempre na rolagem nativa;
  além disso `blocking: false` deixava o Flickable processar a mesma roda em paralelo à
  mola (rolagem dupla/saltos no mouse) e o pixelDelta sintético de 15px de entalhes de
  roda era usado no lugar do angleDelta 120. Agora: `blocking: true` (sem rolagem nativa
  concorrente; propagação ao Flickable pai é feita pela própria mola, inclusive quando a
  lista interna não tem overflow), entalhes sem fase usam `angleDelta` (72px) e scroll
  contínuo com fase de touchpad usa `pixelDelta`; mudanças externas de contentX/contentY
  (ex.: `positionViewAtIndex`) cancelam a animação em vez de brigar com ela. Validado na
  VM via QMP (Device TouchPad): handler aceita o evento, `flickable.wheel` nativo não roda
  e a mola converge suave de 0→72px.
- **Inércia real no touchpad (02/01/2027):** o KineticScroll anterior só seguia o alvo
  com mola; no touchpad real (eventos `ScrollUpdate` com `pixelDelta`) isso acompanhava o
  dedo sem fling, então parecia rolagem direta. Reimplementado no modelo do `DFlickable`
  do DMS: touchpad direto com `touchpadSpeed: 3.5`, momentum acumulado
  (`momentumRetention: 0.92`, `momentumDeltaFactor: 0.15` enquanto eventos < 50 ms),
  amostras de velocidade em janela de 100 ms, fling ao fim do gesto (`active` do
  WheelHandler / ScrollEnd) com `maxMomentumVelocity: 2500`, `minMomentumVelocity: 50`,
  atrito `friction: 0.96` por 16 ms e parada em 5 px/s; entalhes de roda usam 60 px
  (`wheelStep`) na mola amortecida; `flickDeceleration: 1500` e
  `maximumFlickVelocity: 2000`. Validado na VM com sequência sintética de 8 eventos de
  touchpad + release: posição acelerou 0→243 px, velocidade de fling 1615 px/s e o
  conteúdo continuou deslizando após soltar (log `KIN_TEST`), sem warnings QML.
- **Rolagem inercial — detecção robusta do gesto (02/01/2027):** no build anterior o
  touchpad só era reconhecido com `phase != NoScrollPhase` (falha se o Qt/niri entrega
  `pixelDelta` com `NoScrollPhase`/source contínuo) e o fling dependia só de
  `onActiveChanged`/ScrollEnd; sem ScrollEnd o `active` do WheelHandler ficava preso em
  true e o momentum nunca começava. Agora qualquer evento com `pixelDelta` é tratado como
  scroll contínuo (speed/momentum/fling), há um `settleTimer` de 80 ms como fim de gesto
  alternativo, `ScrollEnd` é tratado direto em `onWheel`, e o cálculo de velocidade por
  timeout usa a janela de amostras relativa ao último evento (evita velocidade zero por
  expiração dos 100 ms). Validado na VM via QMP (cujos eventos são
  `pixelDelta` + fase 0): 2 notches resultaram em `finish vel 2500` e fling até o fim da
  lista do launcher; o caminho sintético de touchpad segue coberto.
- **Correção de atalhos removidos na migração DMS→bitcubo (02/01/2027):** usuários
  migrados de um `dms/binds.kdl` antigo perderam binds que chamavam `dms` porque o
  `niri-binds-cleanup` só tinha REPL para alguns deles (faltavam Mod+Space, Mod+X, Mod+A,
  Mod+Comma, Mod+Ctrl+N, Mod+Alt+L, Mod+Y). Adicionadas as substituições no cleanup e
  um reparo idempotente no `seed.sh` (marcador `bit-cubo-binds-essentials`) que insere
  os blocos essenciais do `share/niri/bitcubo/binds.kdl` quando a tecla não existe em
  nenhum `.kdl` da árvore niri, preservando binds personalizados. Validado em config
  temporária: binds custom preservados (Mod+Shift+Z), Mod+Space/Mod+A/Mod+Comma/Mod+Alt+L
  restaurados e cleanup convertendo blocos `dms` nesses mesmos atalhos. No niri, `Mod` é
  Super/Windows; se todos os binds pararem, `Mod+Escape` alterna o inibidor de atalhos.
- **Atalhos no laptop não restaurados (02/01/2027):** o reparo procurava a tecla em
  qualquer `.kdl` sob `~/.config/niri`, incluindo a árvore legada `dms/` (que ainda tem
  `Mod+Space` etc.); por isso achava que o bind existia e não inseria no
  `bitcubo/binds.kdl`, deixando o usuário sem atalhos. `niri-binds-repair` agora segue
  apenas os `include` ativos a partir do `config.kdl` (e o `seed.sh` usa o marcador
  `bit-cubo-binds-essentials-v3` para rodar de novo no próximo boot), garantindo a
  inserção no `bitcubo/binds.kdl` ativo. Validado com config temporária contendo também
  uma árvore `dms/` com `Mod+Space`.
- **Inércia no touchpad — frames com pixelDelta zero (02/01/2027):** eventos com fase de
  scroll agora são sempre touchpad (mesmo com `pixelDelta` zero), com fallback
  `angleDelta/12`; log opcional `BITCUBO_KINETIC_DEBUG=1`.
- **Inércia cancelada pelo snap de pixel do Flickable (02/01/2027):** no laptop real o
  fling era calculado e iniciado corretamente, mas morria no primeiro frame. No fim do
  gesto (`ScrollEnd`) o `QQuickFlickable::wheelEvent` chama `returnToBounds()`/`fixup()`,
  que arredonda `contentY`/`contentX` para pixel inteiro; como o touchpad termina em
  posição fracionária (ex.: `131.43 → 131.00`), o `onContentYChanged` disparava com
  `_writing=false` e `_externalMove()` cancelava o momentum/spring. Os testes anteriores
  na VM não pegaram porque o fling terminava em limites/posições inteiras (`0/400` ou
  2 entalhes de 52.5 = 105). Agora `_lastWritten` guarda a última posição escrita e
  ajustes externos de até 1.5 px durante a animação/momentum são absorvidos (mudanças
  reais, como `positionViewAtIndex`/teclado, continuam cancelando); `onContentYChanged`
  só afeta scroll vertical e `onContentXChanged` só o horizontal. Também restaurada a
  classificação do Qt 6.12: a roda de mouse também traz `pixelDelta` (15 px/entalhe),
  mas tem `phase == NoScrollPhase` e volta para a mola (`wheelStep` 60 px), enquanto o
  touchpad tem fase (`ScrollUpdate`); o `settleTimer` de 80 ms agora só vale para gestos
  sem fase (com fase o fim é `ScrollEnd`/`activeChanged`, evitando fling ao pausar os
  dedos apoiados). Validado na VM com touchpad virtual via `uinput` (eventos reais do
  niri/libinput/Qt: `phase=2`, `pixelDelta`, `ScrollEnd`): partindo de `131.43 px` o fling
  seguiu até o fim da lista/página (antes parava em `131.00`), e 1 entalhe de roda animou
  suavemente até 60 px; log opcional `BITCUBO_KINETIC_DEBUG=1`.
- **Ícones de bateria por nível (02/01/2027):** o ícone da bateria era sempre Fluent
  `Battery 6` (~60% de preenchimento), então em 98% parecia descarregada. Adicionados os
  11 ícones Fluent `Battery 0`..`Battery 10` (`battery-0`..`battery-10`, SVG normalizado
  em `#ffffff`) e o ícone genérico `battery` passou a ser o `Battery 10` (cheio).
  `SystemStatus.batteryFillLevel` mapeia `round(percent/10)` para 0..10 e
  `SystemStatus.batteryIcon` devolve `battery-10` em 98% (ou `battery-4` em 42%),
  mantendo `battery-charge` durante carga/carregado; a barra e o card de bateria do
  Control Center usam `SystemStatus.batteryIcon`. Validado na VM com percentual forçado:
  98% exibiu `battery-10` cheio e 42% exibiu `battery-4`.
- **Bit Cubo Greeter próprio (02/01/2027):** `/etc/greetd/config.toml` agora chama
  `/usr/bin/bitcubo-greeter`, que gera `niri-active.kdl` no cache com o layout de
  teclado do último usuário e `spawn-at-startup "/usr/bin/bitcubo-greeter-ui"`; a UI
  (`greeter.qml`) usa **literalmente o mesmo `bitcubo-auth/AuthScreen.qml`** do lock
  (modo `greeter`) e o backend `Quickshell.Services.Greetd` (createSession/respond/launch
  com `niri-session` + env XDG de sessão, `quit=true` para encerrar o runtime e o wrapper
  encerrar o niri do greeter). Recursos: usuário/sessão lembrados em
  `/var/cache/bit-cubo/greeter/state.json` (`lastUser`, `lastSessionId`, `userSessions`),
  seletor de usuário (avatar com chevron quando há >1 usuário humano) e de sessão (pílula
  inferior quando há >1 `.desktop` em `wayland-sessions`), theme dark/light + wallpaper +
  idioma + `reduceMotion` + layout/opções xkb por usuário via snapshots
  `/var/cache/bit-cubo/greeter/users/<user>/theme.json` gerados por
  `greeter_snapshot.py`/`greeter-snapshot --all` (chamado pelo `greeter-seed.sh`) e
  atualizados ao vivo por `bitcubo-shell sync-theme` (inclui troca de idioma/
  reduceMotion via shell.qml) e `keyboard set`; wallpapers personalizados são copiados
  para o snapshot, nunca alterando `settings.json`. `niri-active.kdl` é reescrito sem
  spawn e recarregado por `niri msg action load-config-file --path` ao trocar de usuário
  (validado: não duplica a UI). SELinux: o cache recebe `chcon -R -t cache_home_t` no
  seed (xdm_t só escreve nesse tipo, como no cache do DMS). Rollback: `bitcubo-shell
  greeter-mode dms|bitcubo|status` reescreve a linha `command` de
  `/etc/greetd/config.toml` (backup `.bitcubo-bak`, pkexec liberado pela regra polkit
  `50-bitcubo-greeter.rules` para wheel) mantendo o Dux Greeter e `/etc/greetd/niri.kdl`
  intactos. Validado na VM com greetd real (sem autologin): senha errada → erro/tentativa
  e campo limpo; senha certa → `niri-session` inicia e o Bit Cubo Shell volta ativo;
  logout (`niri msg action quit --skip-confirmation`) → greeter reaparece com último
  usuário/sessão; troca para tema light + pt_BR + wallpaper custom + layout `us` apareceu
  no greeter (cache de wallpaper lido) e `niri msg keyboard-layouts` confirmou o xkb;
  seletor de usuário alternou mauro→teste com snapshot default; lock com o AuthScreen
  atualizado continua igual e desbloqueia (sem mudança visual com 1 usuário/sessão).
  Superfícies em todas as saídas via `Variants(Quickshell.screens)` (VM tem 1 tela).
- **Configurações: Energia, Wi-Fi/MAC e Mouse/Touchpad (02/01/2027):**
  - **Energia:** novo `power` no `settings.json` (AC/bateria com `lockSeconds`,
    `displayOffSeconds`, `displayOffAfterLockSeconds`, `suspendSeconds`,
    `suspendBehavior` e `lockBeforeSuspend`), normalizado tanto em `Config.qml` quanto na
    CLI (preserva `session.idleLockMinutes` legado nos dois perfis quando `power` ainda
    não existe). Página `SettingsPowerPage.qml` (seleção AC/Battery, timeouts 15 s–3 h,
    comportamento de suspensão com detecção `CanHibernate` em `SystemStatus`, bloquear
    antes de suspender). Runtime em `shell.qml`: `IdleMonitor` separados para bloquear,
    desligar telas e suspender, `wakeDisplayMonitor` para religar DPMS com input,
    `postLockDisplayTimer` alimentado por IPC `lock-state` enviado pelo `lock.qml` via
    `Process` (Quickshell.execDetached não disparava dentro do lock), e
    `bitcubo-shell session suspend` agora resolve comportamento/perfil e opcionalmente
    bloqueia antes de suspender. Validado na VM: timeout de 8 s desligou telas e input
    religou; auto-lock de 6 s abriu o Bit Cubo Lock e desbloqueou por PAM; pós-bloqueio
    de 2 s desligou as telas via IPC; UI alterou `displayOffSeconds` (60) e persistiu.
  - **Wi-Fi/MAC:** `bitcubo-shell wifi info --json` (nmcli + D-Bus
    `Device.Wireless.PermHwAddress`/fallback ethtool/sysfs) lista adaptador (MAC
    permanente/atual) e perfis Wi-Fi salvos com modo de MAC clonado, MAC manual,
    efetivo/em uso, autoconnect e powersave; `wifi set-mac|reconnect|set-autoconnect|
    set-powersave` grava no NetworkManager. Singleton `WifiInfo.qml` + componentes
    `SettingsWifiAdapter.qml` (MAC original + botão copiar com `wl-copy`, MAC atual se
    diferir) e `SettingsWifiSaved.qml` (cards expansíveis por rede, editor de MAC
    clonado default/preserve/permanent/random/stable/stable-ssid/manual com validação,
    autoconnect, powersave e reconectar). Validado na VM com perfis de teste
    (HomeNet manual `02:11:22:33:44:55`, CafeFree stable-ssid): página listou os valores
    corretos, expandiu o editor e `wifi set-mac` via sessão local gravou sem prompt
    polkit (regra NetworkManager do wheel).
  - **Mouse/Touchpad:** `bitcubo-shell input get|set` lê/escreve os blocos
    `mouse`/`touchpad` do `input.kdl` do niri preservando `keyboard`/demais blocos e
    recarrega o niri; página `SettingsInputPage.qml` com sliders/switches/seletores
    (velocidade, perfil de aceleração, rolagem natural/velocidade/método, canhoto,
    clique do meio, tap/drag/lock, click method, DWT, desativar com mouse externo,
    pinch) e `BitSlider` ganhou sinal `released()`. Validado na VM: alternar
    natural-scroll do mouse escreveu `natural-scroll` no bloco `mouse` e recarregou.
- **Barra de carregamento nas abas do Bit Cubo Web (02/01/2027):** host CEF passou a
  implementar `OnLoadingStateChange` e `OnDisplayHandler::OnLoadingProgressChange`
  (0.0–1.0), expostos no `LIST`/`windows --json` como `loading` e `progress`; novo
  `bitcubo-web watch [--interval-ms N]` imprime uma linha JSON compacta só quando algo
  muda (janela/URL/título/favicon/loading/progresso), e a Barra trocou o polling de 1 s
  por um único processo de watch por saída enquanto houver abas web. `TabItem` mostra
  uma trilha fina na base preenchida pelo progresso real (mínimo 6%), completa e some em
  ~280 ms ao terminar, escondendo o indicador de foco enquanto carrega. Validado na VM
  com servidor HTTP lento (10 chunks/0,5 s): `windows --json` reportou progresso
  0.1→0.8→1.0 e a barra apareceu parcial na aba e sumiu ao final; watch parou ao fechar.
- **Instalar como app nas abas (01/01/2027):** menu de contexto da aba do Bit Cubo Web
  ganhou "Instalar como app" (`bitcubo-web install-window --name <título> --json`),
  visível apenas para janelas de navegador (`bitcubo-web-browser-*`) com URL http/https
  (não aparece em apps já instalados nem em `chrome://`); cria desktop entry/ícone no
  launcher via daemon e notifica sucesso/erro. Validado na VM (Example Domain instalado
  e notificação exibida).
  `docs/CONCEITO-ABAS-UNIFICADAS.md` arquivado). Abas da barra mostram o favicon PNG do
  site (via `bitcubo-web windows --json`, atualizado ao vivo) e a marca Bit Cubo Web como
  fallback (New Tab), renderizados em resolução proporcional ao DPR da saída. O host CEF é
  instância única: o CLI
  serializa a criação com `flock` (`host.spawn.lock`) e o host segura um lock de vida
  (`host.sock.lock`), então cliques/lançamentos concorrentes abrem janelas no mesmo host
  sem disputar o perfil ("Profile error occurred") nem deixar host órfão; se o IPC não
  subir, o host sai limpo.
- **Clipboard e Color Picker:** histórico `cliphist` (texto/imagem) em overlay modal
  (`Mod+V`) alimentado por `bitcubo-clipboard.service`/`clipboard-watch.sh`; seletor de
  cor (`Mod+Shift+C`) via `slurp -p` + `grim -t ppm` + `wl-copy` com OSD de cor
  (`osd.showColor`). Validado ao vivo na VM de dev e de novo em imagem limpa (qcow2 de
  01/01/2027): `cliphist 0.7.0` incluso, `bitcubo-clipboard.service` ativo já no login,
  binds `Mod+V`/`Mod+Shift+C` no niri, clipboard abrindo pela tecla com copiar/remover,
  color picker copiando `#RRGGBB` e mostrando OSD, Settings com switch do OSD e atalhos,
  e `seed.sh` criando o marcador dos binds novos. O lock (`session lock`) roda em scope
  transitório do `systemd --user` para o `swaylock` sobreviver a restart do shell, com
  `flock` contra locks duplicados e feedback claro no `swaylock` (`-e` ignora Enter vazio,
  `-F` conta tentativas falhas, `-l` destaca Caps Lock em dourado, anel sempre visível;
  testado ao vivo com Enter vazio, Caps Lock e senha errada/certa).
- **Greeter:** Bit Cubo Greeter próprio desde 02/01/2027 (`greeter.qml`, greetd + niri,
  mesmo `AuthScreen.qml` do lock); Dux Greeter segue instalado como rollback
  (`bitcubo-shell greeter-mode status|bitcubo|dms`).
- **Bit Cubo Lock (01/01/2027):** lock próprio em `bitcubo-desktop/lock.qml` usando
  `WlSessionLock`/`WlSessionLockSurface` + `Quickshell.Services.Pam` (`config: "login"`),
  com a tela compartilhada `bitcubo-auth/AuthScreen.qml` (mesmo código que o futuro
  Greeter vai usar). Relógio/data/localização, wallpaper desfocado, cartão de vidro,
  avatar/inicial, Caps Lock dourado via LED sysfs, layout ativo via
  `niri msg --json keyboard-layouts`, tentativas falhas e Enter vazio ignorado. Roda em
  scope transitório `systemd-run --user --scope` com `flock` (`bitcubo-lock.lock`), então
  sobrevive a restart do shell; `swaylock` permanece só como fallback legado. Validado na
  VM em tema dark/light e idioma pt_BR/en_US, senha errada (erro + tentativa), vazio,
  desbloqueio correto, sobrevivência a restart do `bitcubo-shell.service` e saída limpa
  do processo. Próximo passo: aprovação do visual e Greeter próprio reutilizando o mesmo
  AuthScreen, depois aposentar DMS/legado.
- **Ajustes pós-migração no laptop (01/01/2027):** `seed.sh` restaura binds de
  mídia/brilho/touchpad perdidos na migração antiga DMS→bitcubo (marcador
  `bit-cubo-binds-media`), o `niri-binds-cleanup` mapeia esses blocos no REPL, o layout
  de teclado é configurável em Configurações → Teclado (`bitcubo-shell keyboard set`,
  recarrega o niri ao vivo), o Control Center recolhe Wi-Fi/Bluetooth e só escaneia ao
  expandir, há páginas de Wi-Fi/Bluetooth nas Configurações, ícones de sinal Wi-Fi em 4
  níveis (`wifi-1`…`wifi-4`) na barra/lista e a bateria usa `percentage` normalizado do
  Quickshell (corrige 1% fixo). Validado ao vivo na VM (páginas, troca de layout ao vivo,
  OSD por IPC, seed/cleanup com binds DMS legados).
- **Validação na VM (31/12/2026):** runner próprio ativo, migração niri `bitcubo/` com
  backup, `session-mode` dms↔bitcubo testado ida e volta, blur/tema sincronizando em
  `bitcubo/layout.kdl` e `bitcubo/colors.kdl`, screenshot nativo do niri gerando arquivo.
- **Validação em imagem limpa (01/01/2027):** `Containerfile` completo (CEF `custom.3`
  + host/daemon Rust do Bit Cubo Web) e qcow2 novos; boot com Dux Greeter real (login
  por senha), `bitcubo-shell.service` via `niri.service.wants` usando
  `/usr/bin/bitcubo-qt-runtime`, seed niri `bitcubo/`, Dux Search/Calendar/Files ativos
  (Files/Edit/Calendar abrindo), portal `dfiles` + FileManager1, keyring/oo7 destravado
  pelo PAM no login real, `secret-tool` OK, Bit Cubo Web abrindo `chrome://newtab/` e
  criando o perfil CEF, notificação/badge e tray (Bucket Drive) funcionando, bloqueio
  manual via swaylock, reboot com greeter sincronizado no tema claro escolhido, e
  `session-mode dms`↔`bitcubo` ida e volta (ajustado para `start --no-block`, pois o
  DMS 2.2.2 leva >8 s para notificar prontidão). Build local: usar
  `podman build --network=host` e os curls de `repos.sh`/`build.sh` agora têm
  `-4 --connect-timeout` para não travar em container. No VM local o
  `pkexec bootc upgrade --check` falha porque a imagem `localhost/...` só existe no
  storage do host; em imagem publicada no GHCR funciona.

> As seções seguintes preservam notas históricas da fase DMS (plugins, `dms.service`,
> binds DMS); o estado atual do shell é o acima e o `bitcubo-desktop/README.md`.

## Stack (100% Dux + niri — histórico da fase DMS)

- **Compositor:** niri 26.04 (Wayland, KDL) — `niri.service` nativo do systemd.
- **Shell:** Dux Modular Shell (DMS 2.2) — `dms.service`, iniciado por
  `niri.service.wants/dms.service` (symlink global em `/usr/lib/systemd/user`).
- **Suíte Dux:** `dux-greeter` (greetd), `dux-search` (`dsearch.service`),
  `dux-calendar` (`dcal.service`), `dux-files` (`dfiles.service` + portal FileChooser),
  `dux-edit` (`dedit`), `dux-gop` (`dgop`), `dux-icons`.
- **Motor PWA:** Chromium + plugin DMS `bitcuboPwa` (daemon + launcher em QML, baked em
  `/etc/xdg/quickshell/dms-plugins/bitcubo-pwa`). O plugin cuida do registry e do foco
  single-instance via `niri msg action focus-window`.
- **Barra de tarefas:** plugin próprio `bitcuboTasks` (`/etc/xdg/quickshell/dms-plugins/bitcubo-tasks`):
  pins fixos (`barPinnedApps`) + separador + colunas do workspace atual do niri na ordem do
  layout (um ícone por coluna, badge de janelas empilhadas, flutuantes no fim). Arrastar
  coluna reordena no niri (`focus-window` + `move-column-to-index`); arrastar pin reordena
  `barPinnedApps`; botão direito abre menu fixar/desafixar/fechar. Dock desligada.
- **Atualizações:** uupd (bootc + flatpak) + plugin DMS `bitcuboSystem`
  (`/etc/xdg/quickshell/dms-plugins/bitcubo-system`), `pkexec bootc status --json`
  liberado pela regra polkit `49-bitcubo-bootc.rules`. O workflow diário do GHCR tem
  um **preflight** (`scripts/check-build.sh` + `build_files/check-updates.sh`) que só
  rebuilda a imagem se a base `fedora-bootc:45` ou algum pacote gerenciado mudou.
- **Tema:** `/usr/share/bit-cubo/themes/BitCubo.json` (dark + light, formato DMS) +
  matugen gerando templates (niri, GTK, Qt, kitty…). `dms ipc call theme light|dark|toggle`.
  Vidro **Lucid** (blur niri + transparências) no `00-bitcubo.json`.
- **Identidade:** wallpapers oficiais 4K Wave center por modo, greeter com o Wave dark,
  cursores BitCubo, Papirus teal, Plymouth Bit Cubo; branding do sistema em
  `/usr/lib/os-release` (`Bit Cubo OS 45`, `ID=bitcubo-os`, `DEFAULT_HOSTNAME=bit-cubo-os`),
  `/etc/hostname`, issue e ícone `bit-cubo`; `fastfetch`/`neofetch` com o cubo Bit Cubo.
- **Terminal:** kitty com vidro Lucid + tema Bit Cubo dark/light sincronizado pelo plugin
  `bitcuboTerminal`; **Starship** 1.28.1 (binário pinado) com prompt Bit Cubo; extras
  `bash-completion`, `fzf`, `zoxide`, `eza`, `bat`, `ripgrep`, `fd-find` (comandos originais
  intactos).
- **Multimídia:** codecs completos baked do **RPM Fusion** (free + nonfree: `ffmpeg`/`ffmpeg-libs`,
  GStreamer `ugly`/`bad-freeworld`, `gstreamer1-plugin-openh264`) + VA-API Intel oficial
  (`libva-intel-media-driver`, `libva-utils`); repos RPM Fusion desligados na imagem final.
- **Rede/segurança/dev:** `firewalld` habilitado, `just`, `btop`; Flatseal nos Flatpaks
  first-boot.
- **Editor nativo:** VSCodium (`codium`) baked do repo oficial, **não Flatpak**, com a extensão
  de temas **Bit Cubo Dark/Light** embutida em `/usr/share/codium/resources/app/extensions/bit-cubo-theme`
  (fonte em `bit-cubo-kde/vscodium/bit-cubo-theme`); o seed cria
  `~/.config/VSCodium/User/settings.json` com `window.autoDetectColorScheme` e os temas
  preferidos dark/light (acompanha o claro/escuro do DMS). Repo VSCodium desligado na imagem.
- **Maximizar app / coluna:** o duplo clique no título usa o comportamento nativo do niri
  (`maximize-window-to-edges` = ocupa a tela abaixo da barra); o menu do `bitcuboTasks` separa
  **Maximizar app** (`maximize-window-to-edges`) de **Maximizar coluna** (`maximize-column`,
  `Mod+F`, mantém gaps/borda). O antigo plugin `bitcuboWindows` foi removido.

## Ciclo de iteração local (sem sudo)

```
editar repo → podman build -t localhost/bit-cubo-os:dux .
            → scripts/build-vm-image.sh localhost/bit-cubo-os:dux   (qcow2 rootless, ~4min)
            → scripts/vm-up.sh                                        (QEMU container + KVM/virgl)
            → screenshots (scripts/vm-shot.sh) → crítica visual → iterar
```

- `scripts/build-vm-image.sh`: usa **image-builder-cli rootless** (`--in-vm`), com o storage
  rootless do podman montado no container e o blueprint `disk_config/disk.toml` (usuário de
  teste `mauro`/`bitcubo` + chave SSH em `~/.config/bit-cubo-os/vm_key`).
- `scripts/vm-up.sh`: sobe QEMU em container (`localhost/bit-cubo-vm-tools`, `scripts/vm/Containerfile`)
  com `-device virtio-gpu-gl-pci -vga none -display egl-headless -vnc :0`,
  `-device virtio-tablet-pci` (ponteiro absoluto sem o polling do `usb-tablet`, que
  engolia cliques muito rápidos no VNC/QMP), QMP em `output/vm/qmp.sock`, SSH forward 2222,
  serial em `output/vm/serial.log`.
  Console gráfico ao vivo: `vnc://127.0.0.1:5900` (KRDC ou qualquer client VNC).
- `scripts/vm-ssh.sh` / `scripts/vm-shot.sh` / `scripts/vm-type.sh` / `scripts/vm-click.sh` /
  `scripts/vm-down.sh`: automação (SSH, screenshot pelo framebuffer VNC, teclado/mouse via QMP).
- `scripts/vm-autologin.sh`: **só VM** — adiciona `[initial_session]` no greetd e remove
  `/run/greetd.run` (o greetd só executa auto-login uma vez por boot). Use só durante iteração;
  para testar o greeter de verdade, reboote sem auto-login.
- `scripts/vm-plugin-dev.sh`: sincroniza os plugins da casa (`bitcubo-pwa`, `bitcubo-tasks`,
  `bitcubo-terminal`) pro dir de usuário do DMS (`~/.config/dms/plugins/`, precedência sobre o
  baked) + restart do `dms.service`.
- `scripts/vm-test-pwa.sh`: fluxo PWA end-to-end (fixture `.desktop` → busca global no
  spotlight → lança janela → segunda busca foca a mesma janela/single-instance).

### Dicas de iteração sem rebuild

- `~/.config/dms/config.d/00-bitcubo.json` é o drop-in da marca (barra/bitcuboTasks, tema,
  ícones, cursor). Editar na VM + `systemctl --user restart dms.service` recarrega tudo.
- `~/.local/state/dms/session.json` guarda wallpaper por modo, `terminalOverride`,
  `barPinnedApps`/`dockPins` e modo light/dark. `dms ipc call settings dump` mostra os ajustes efetivos;
  `dms ipc call settings get barConfigs` / `dockConfigs` / `session`.
- `dms doctor` (como usuário, não root) diagnostica dependências.
- DMS NÃO tem config system-wide de usuário (diferente de compositores que leem `/etc/xdg`):
  os defaults da marca são semeados por usuário em `bit-cubo-seed.service` (`seed.sh`) só se
  ainda não existirem — personalização do usuário nunca é sobrescrita.
- `/usr` é read-only em bootc: plugin em iteração vai pro dir de usuário do DMS.

## Identidade visual (bit-cubo-kde → stack Dux + niri)

- `color-schemes/*.colors` → `system_files/usr/share/bit-cubo/themes/BitCubo.json`
  (formato de tema custom do DMS com variantes `dark` e `light`; paleta teal/navy da casa).
- `wallpapers/bit-cubo-{dark,light}-wave-center.png` (oficiais do bit-cubo-kde: Wave 4K
  com cubo central) → `wallpapers/{dark,light}/`; o dark também é o wallpaper do greeter;
  `assets/logo-*` → launcher/greeter.
- Vidro **Lucid** (preset do bit-cubo-kde adaptado ao DMS/niri em `00-bitcubo.json`):
  barra 0.22 (dock desligada; mesmo valor se reativada), popups/modais 0.35,
  foreground layers 0.70, blur 56 px +
  borda 0.35/outline 0.12; kitty 15% (`background_opacity 0.85`) + `background-effect`
  `blur true` na window-rule do niri.
- `cursors/BitCubo` → `/usr/share/icons/BitCubo` + `XCURSOR_THEME` em `/etc/environment`
  e `dms/cursor.kdl`.
- `plymouth/bit-cubo` → splash de boot (initramfs regenerado no build).
- `konsole/BitCubo{,Light}.colorscheme` → `/usr/share/bit-cubo/kitty/bit-cubo-{dark,light}.conf`
  (incluídos no kitty via `~/.config/kitty/bit-cubo-theme.conf`, trocado pelo plugin
  `bitcuboTerminal` conforme `SessionData.isLightMode`; `bit-cubo.conf` fica como fallback).
- Prompt Starship: `/usr/share/bit-cubo/starship/starship.toml` (cores ANSI que acompanham o
  kitty dark/light, `⎇`/`❯` do JetBrains Mono, sem Nerd Font); seed copia para
  `~/.config/starship.toml` só se ausente. Binário oficial musl 1.28.1 com sha256 no `build.sh`
  (não existe RPM no Fedora 45).
- Extras do shell: `/etc/profile.d/bit-cubo-shell.sh` (sourced por bloco idempotente no
  `~/.bashrc` via seed) ativa bash-completion, `starship`, `zoxide` (só `z`/`zi`, sem
  sobrescrever `cd`) e `fzf` (keybindings/completion); `ls`, `cat`, `grep`, `find` continuam
  originais — `eza`, `bat`, `rg`, `fd` ficam disponíveis pelos próprios nomes.
- Branding: `system_files/usr/lib/os-release` (com `ID_LIKE="fedora"` e mantendo os campos
  `REDHAT_*`/`SUPPORT_END` do base), `/usr/lib/issue{,.net}`, `/etc/hostname` (`bit-cubo-os`)
  e ícone `bit-cubo` em hicolor (PNG/SVG a partir de `assets/icon-teal.*`, 512px).
- VSCodium: extensão de tema built-in (`/usr/share/codium/resources/app/extensions/bit-cubo-theme`,
  `package.json` + `themes/bit-cubo-{dark,light}.json` copiados de `bit-cubo-kde`) e
  `settings.json` padrão em `/usr/share/bit-cubo/vscodium/settings.json` (seed para
  `~/.config/VSCodium/User/settings.json` só se ausente). O `autoDetectColorScheme` do
  VSCodium segue o `gtk-theme`/modo do DMS no niri (validado na VM: dark ↔ light ao vivo).
- `fastfetch` (RPM) com config de sistema `/etc/xdg/fastfetch/config.jsonc`: logo é o próprio
  PNG do cubo via protocolo **kitty-direct** (`logo 18×18`, padding), chaves em `cyan` (paleta
  ANSI) e lista curada de módulos para caber na coluna do niri; symlink `/usr/bin/neofetch` →
  `fastfetch`. O nome do OS vem do `os-release`.
- Papirus + pastas teal via script vendored (`build_files/papirus-folders`, MIT);
  ícones claro/escuro `Papirus-Light`/`Papirus-Dark` via `iconThemePerMode` do DMS.
- `adw-gtk3-theme` instalado: DMS usa `adw-gtk3`/`adw-gtk3-dark` + `dank-colors.css`
  para apps GTK seguirem o modo.

## Lições aprendidas (não repetir)

1. **GHCR + GITHUB_TOKEN:** pacote criado por push fora do workflow (PAT) fica **sem link
   com o repo** e o `GITHUB_TOKEN` dos Actions recebe `permission_denied: write_package`.
   Solução: LABEL `org.opencontainers.image.source` no Containerfile + criação inicial pelo
   workflow. Se o pacote já existir sem link: deletar e deixar o workflow criar.
2. **Runner do build-disk: ubuntu-24.04.** No ubuntu-26.04 o osbuild dentro do BIB leva
   `mount: permission denied` (AppArmor do runner). 24.04 funciona.
3. **`--rootfs=btrfs` obrigatório** na imagem fedora-bootc (rootfs default não definido).
4. **Build local da VM sem sudo:** BIB legado exige podman rootful; usar
   `ghcr.io/osbuild/image-builder-cli:latest build --in-vm --bootc-ref <img-local>
   --bootc-default-fs btrfs --blueprint disk_config/disk.toml --image-size "20 GiB" qcow2`.
   O novo CLI valida blueprint: `customizations.filesystem` não é suportado em qcow2.
5. **QEMU local precisa de 3D (virgl) pro niri:** container com `qemu-device-display-virtio-gpu-pci-gl`,
   `qemu-ui-egl-headless`, `mesa-libEGL`; rodar com `--device /dev/kvm --device /dev/dri/renderD128`,
   `-device virtio-gpu-gl-pci -vga none -display egl-headless`. **Sem `-vga none`** o QEMU deixa
   um VGA std (1234:1111) como card0 e o niri falha ao criar renderer ("Error::NoDevice").
6. **Screenshot da VM:** com egl-headless o `screendump` do QMP responde "no surface";
   capturar o framebuffer VNC via RFB raw (`scripts/vm/vncsnap.py`) funciona sempre.
7. **greetd `initial_session`:** só roda **uma vez por boot** (runfile `/run/greetd.run`).
   Para auto-login via `systemctl restart greetd` na VM, remover `/run/greetd.run` antes.
8. **Keyring (oo7 + pam_oo7):** o Fedora 45 usa o `oo7-daemon` como Secret Service
   (puxado pelo `niri.service`/`xdg-desktop-portal-gnome`). `pam_oo7` é pacote separado:
   sem ele o oo7 sobe sem a senha do login, mostra o `gcr-prompter` e cria um placeholder
   v1 vazio antes de migrar o `login.keyring` v0 — perdendo os itens antigos. O
   `oo7-keyring-repair` no `seed.sh` detecta esse placeholder (v0 x v1), guarda backup
   do v1 e deixa o v0 migrar de novo com o `pam_oo7` já no próximo login. O segredo do
   PAM chega ao daemon via `oo7-daemon-login`, por isso `seed.service` roda antes do
   `oo7-daemon.service`.
9. **Keyring em VM com autologin:** o `[initial_session]` do greetd (autologin da VM)
   não fornece senha ao PAM, então o `login.keyring` fica trancado e apps que usam Secret
   Service (Bucket Drive, Chromium/PWA) abrem o `gcr-prompter` pedindo "Unlock Login
   Keyring" — a senha do keyring é a senha de login do usuário. Em login normal pelo
   greeter o `pam_oo7` (imagem nova) ou `pam_gnome_keyring` destrava o keyring; a imagem
   da VM pode ser antiga e não ter `pam_oo7`/`oo7-daemon` ativos (conferir
   `rpm -q pam_oo7`). Para destravar a VM de dev sem saber a senha antiga:
   faça backup de `~/.local/share/keyrings/`, pare `gcr-prompter`/`gnome-keyring-daemon`,
   remova `login.keyring` e `user.keystore` e rode
   `printf '\n' | gnome-keyring-daemon --unlock --components=secrets` — isso cria um
   keyring de login com senha vazia que o `bitcubo-shell-session` destrava
   automaticamente quando detecta `[initial_session]` no `/etc/greetd/config.toml`
   (em login normal com senha o PAM continua sendo o caminho). O backup preserva os
   itens antigos (que só abrem com a senha original).
10. **Sync do greeter:** o `greeter-seed.sh` liga `/var/cache/dms-greeter`
    (settings/session/colors) aos arquivos ao vivo do DMS do usuário principal e cria
    slots `users/<nome>/` por usuário, com ACL do usuário `greeter`. Assim tema claro/escuro
    e wallpaper do login acompanham o DMS sem `dms-greeter sync` manual; sem DMS ainda,
    usa o fallback da marca em `/usr/share/bit-cubo/dms-greeter`.
11. **DMS sem config system-wide de usuário:** `~/.config/dms/config.d/*.json` é o caminho
    suportado; semear via `seed.sh` (oneshot em `graphical-session-pre.target`, com
    `Before=graphical-session-pre.target niri.service dms.service oo7-daemon.service` pra
    rodar antes do DMS e da migração do keyring).
12. **Plugins DMS:** sistema em `/etc/xdg/quickshell/dms-plugins/<dir>/plugin.json`
    (QML: `composite` com `components: {daemon, launcher}` etc.); habilitar em
    `~/.config/dms/plugin_settings.json` (`{"id": {"enabled": true}}`). Para busca global no
    launcher sem prefixo, `noTrigger: true`; o `trigger` do manifest deixa de valer nesse modo.
13. **Ícone de PWA no launcher:** o plugin deve entregar caminho absoluto (`"image:" + path`);
    o nome de tema do `.desktop` pode não ser achado pelo cache de ícones do Quickshell.
    `pwa-list.sh` resolve `Icon=` de tema procurando em `~/.local/share/icons/hicolor` etc.
14. **Tema custom do DMS:** `currentThemeName: "custom"`, `currentThemeCategory: "custom"`,
    `customThemeFile` com variantes `dark`/`light` (chaves `primaryText`, `surfaceText`,
    `surfaceContainer*`, `matugen_type`...). O DMS usa matugen pra gerar `niri/dms/colors.kdl`,
    GTK (`dank-colors.css`), Qt (qt5ct/qt6ct), kitty (`dank-theme.conf`), etc.
15. **GTK claro/escuro:** precisa de `adw-gtk3-theme` + `gtk-theme` via gsettings; não deixar
    `gtk-application-prefer-dark-theme=true` fixo em `settings.ini` (prendia apps GTK no dark).
16. **`prefer-no-csd` no niri** + `draw-border-with-background false` deixa uma decoração só
    (sem dupla titlebar) nos apps que negociam CSD; `geometry-corner-radius` + `clip-to-geometry`
    nos fragments do DMS.
17. **Barra de tarefas `bitcuboTasks` (sem dock):** configuração em `barConfigs`/`dockConfigs`
    dentro do config.d (objetos não são setáveis via IPC). A barra usa o plugin
    `/etc/xdg/quickshell/dms-plugins/bitcubo-tasks/` (widget `bitcuboTasks`, habilitado em
    `plugin_settings.json`), que substitui o `appsDock` nativo:
    - **pins** de `barPinnedApps` em `~/.local/state/dms/session.json` (app id **sem `.desktop`**:
      `chromium-browser`, `kitty`, `dev.duxlabs.files`, ...), arrastáveis para reordenar;
    - **separador** e depois as colunas do **workspace atual** do niri em ordem de layout
      (`NiriService.windows`, `layout.pos_in_scrolling_layout`), um ícone por coluna, badge
      quando há janelas empilhadas e flutuantes no fim;
    - **drag** de coluna executa `niri msg action focus-window --id <id> && niri msg action
      move-column-to-index <idx 1-based>` (reordena o layout de verdade);
    - clique foca/cicla a janela da coluna; botão do meio fecha; direito abre menu
      fixar/desafixar/fechar.
    `dockConfigs[0].enabled: false` desliga a dock (os `dockPins` ficam como fallback).
    **Menu de contexto do botão direito** no ícone aberto (além da lista de janelas e
    fixar/desafixar/fechar): Maximizar/Restaurar app (`maximize-window-to-edges`),
    Maximizar/Restaurar coluna (`maximize-column`), Tela cheia,
    Flutuar/Encaixar, Exibir em abas/Voltar a empilhar (`toggle-column-tabbed-display`),
    Separar janela em nova coluna (`consume-or-expel-window-right --id`), mover coluna
    esquerda/direita, centralizar, enviar para outra área de trabalho sem trocar o foco
    (`move-column-to-workspace N --focus false` — o “minimizar” do niri), mover para o próximo
    monitor (com >1 output), capturar janela (`screenshot-window --id`), nova janela, fechar
    janela e fechar todas as janelas da coluna. Ações que dependem de foco fazem
    `focus-window --id` + ação na mesma linha `sh -c`; labels de maximizar/tela cheia/abas
    são detectados pela geometria (`tile_size` vs `logical` do output) e atualizam no menu.
    **Chrome de abas `bitcuboTabs` (padrão atual):** o plugin
    `/etc/xdg/quickshell/dms-plugins/bitcubo-tabs/` substitui `bitcuboTasks` +
    `workspaceSwitcher` + clock central. A barra fica full-width no topo
    (`barLengthPercent: 100`, `attachToScreenEdge: true`), com launcher + workspace dots
    discretos + pinned apps (só ícone) + abas (colunas do workspace atual, sem flutuantes) +
    botão `+` no fim; relógio/calendário e demais widgets vão para a direita. Arrastar abas
    continua usando `move-column-to-index`; `+` abre `chrome://newtab/` e move a coluna para
    o fim; cada aba tem ações inline de maximizar/restaurar e fechar ancoradas à direita
    (sem popup de hover; botão direito mantém o menu completo). A largura da pill é
    calculada explicitamente pelo modelo (dots/pins/abas/`+`), sem depender da largura
    implícita de `Row`s aninhados, e há refresh curto + pulso de largura na inicialização
    para o primeiro frame do boot não ficar sem os pins. A bolinha de app aberto nos pins
    fica dentro da célula (abaixo do ícone) para não ser cortada pelo clip do viewport.
    Abas de apps com notificações ativas no `NotificationService` mostram um badge vermelho
    com contagem no canto do ícone (casando `desktopEntry`/`appName`/ícone com o app ou
    desktop entry); o menu de contexto da aba ganha “Limpar notificações (N)”. O `seed.sh` migra o
    `00-bitcubo.json` uma vez com backup `.pre-bitcubotabs.bak`, preservando widgets extras;
    `bitcuboTasks` fica instalado como rollback.
18. **DMS What's New:** modal de release aparece no primeiro login se não houver
    `~/.config/dms/.changelog-2.2` (conteúdo `2.2\n`) e `.firstlaunch`; o seed cria os dois.
    `[shell]`/FirstLaunch: com settings já existente o DMS marca silenciosamente como não-first.
19. **Hooks de teclado no niri:** atualmente os fragmentos ficam em
    `~/.config/niri/bitcubo/*.kdl` (migrados de `dms/*.kdl`; `dms/` fica para rollback).
    `niri-binds-cleanup` limpa chamadas ao binário `dms`; o DMS regrava
    layout/cores/input/animations na árvore `dms/` quando roda.
20. **OnlyOffice (opcional, CEF/XWayland) no niri:** `xwayland-satellite` vem como
    dependência do niri; a regra de `open-maximized true` (KDL) fica no `config.kdl` para
    quem instalar o Flatpak manualmente (não faz parte dos Flatpaks baked da imagem).
21. **Portal file chooser:** `niri-portals.conf` em `/etc/xdg/xdg-desktop-portal/` aponta
    `FileChooser=dfiles;gtk;` (Dux Files) e mantém GNOME pros demais/screencast.
22. **Vidro Lucid no niri:** niri 26.04 suporta `ext-background-effect-v1`; o Bit Cubo
    Shell aplica `appearance.blurStrength` no bloco `blur { passes offset }` de
    `bitcubo/layout.kdl` (via `bitcubo-shell sync-blur`; `dms/layout.kdl` só em config legada). A barra usa `followInterfaceStyle: false`
    + `transparency` própria (0.22) para não herdar `popupTransparency` (0.35);
    `foregroundLayerTransparency: 0.7` controla os cards internos dos popups.
    No terminal, `background_opacity 0.85` do kitty só ganha blur com a window-rule
    `background-effect { blur true }` no niri.
23. **Tema dark/light do kitty:** `kitty.conf` inclui `~/.config/kitty/bit-cubo-theme.conf`;
    o daemon `bitcuboTerminal` copia `bit-cubo-{dark,light}.conf` conforme
    `SessionData.isLightMode` e manda `SIGUSR1` no kitty (recarrega config). Não incluir o
    `dank-theme.conf` do matugen (paleta gerada difere do Konsole da marca). O Starship usa
    nomes ANSI para seguir essa paleta automaticamente.
24. **Codecs/RPM Fusion no bootc:** não usar `rpm-ostree install` (Howto/OSTree é para camada
    em runtime). No build: baixar `rpmfusion-{free,nonfree}-release-${FEDORA_VER}.noarch.rpm`
    com retry, trocar `metalink` por `baseurl=https://download1.rpmfusion.org/...` (metalink/
    mirrors dão DNS instável em container) e instalar `ffmpeg`/`ffmpeg-libs` +
    GStreamer com `--allowerasing` (substitui `libavcodec-free` etc.). No fim desligar
    `rpmfusion-*.repo` em `/usr/share/dnf5/repos.d` (e `/etc/yum.repos.d` se existir).
    VA-API Intel é Fedora oficial (`libva-intel-media-driver`), não RPM Fusion.
25. **VSCodium nativo + tema da marca:** o RPM `codium` vem do repo oficial
    (`https://repo.vscodium.dev/rpm`, chave GPG importada no build; repo desligado no fim).
    A extensão de tema vira built-in copiando a pasta para
    `/usr/share/codium/resources/app/extensions/bit-cubo-theme` (sobrevive por ser imagem
    imutável; não precisa instalar extensão por usuário). Settings em
    `~/.config/VSCodium/User/settings.json` (não `~/.vscode-oss`, que é só de extensões).
    Com `window.autoDetectColorScheme: true` + `workbench.preferred{Dark,Light}ColorTheme`,
    a janela troca Bit Cubo Dark ↔ Light junto com o tema do DMS.
26. **Clique duplo no título = maximizar app:** desde o niri 25.11 o pedido de maximize
    de apps CSD (clique duplo no título/abas) vira `maximize-window-to-edges` (ocupa a tela
    abaixo da barra, colado nas bordas). É o comportamento desejado (não é fullscreen nem
    `maximize-column`); o antigo plugin `bitcuboWindows` que convertia para `maximize-column`
    foi removido. No menu do `bitcuboTasks`, **Maximizar app** usa `maximize-window-to-edges`
    e **Maximizar coluna** usa `maximize-column` (este mantém gaps/borda).
27. **Menu do bitcuboTasks:** o `DContextMenu` do DMS trunca textos longos se `minMenuWidth`
    ficar no default; o menu da taskbar usa `minMenuWidth: 340` para caber “Mover coluna para
    a esquerda”/“Enviar para área de trabalho N”. Ações niri sem `--id` (maximize-column,
    fullscreen-window, center-column, move-column-*) precisam de `focus-window --id <id>`
    antes; `consume-or-expel-window-right --id` e `screenshot-window --id` aceitam id direto.
    Áreas de trabalho dinâmicas: `move-column-to-workspace <idx> --focus false` envia a coluna
    sem arrastar o foco (o app “some” da área atual e o niri cria a próxima área vazia).
28. **Clique duplo rápido na VM (libinput debounce):** o libinput tem debounce de botão
    “bounce” sempre ligado (janela de 25 ms): uma sequência `press-release-press` muito rápida
    (típica do tablet virtual do QEMU, que gera cliques quase instantâneos) é fundida num
    único clique antes de chegar ao cliente — Chromium/Qt não recebem `double click`.
    Solução: `/etc/libinput/local-overrides.quirks`
    com `MatchName=QEMU *Tablet` + `ModelBouncingKeys=1` (desliga o debounce só no tablet
    virtual; teclado/mouse físico não é afetado). A VM também usa `-device virtio-tablet-pci`
    no lugar do `usb-tablet` (ponteiro absoluto mais direto no VNC/QMP).
29. **Firmware/áudio do hardware real:** o `fedora-bootc` base não traz os subpacotes de
    firmware do laptop — sem `iwlwifi-mvm-firmware` o kernel pede `iwlwifi-ma-b0-gf-a0-89.ucode`
    e não cria a interface Wi-Fi (DMS mostra Wi-Fi sem redes); sem `iwlbluetooth-firmware` o
    Bluetooth falha no `ibt-0180-0041.sfi`; sem `alsa-sof-firmware`/`alsa-ucm` o SOF do
    Meteor Lake não carrega o áudio. A lista `packages.sh` inclui esses pacotes + os demais
    firmware que o Kinoite já tinha (iwlwifi-mld/dvm, iwlegacy, libertas, intel-vsc).
30. **Locale e limpezas do rebase:** o `fedora-bootc` não traz langpacks; sem
    `glibc-langpack-en` (e `pt` por conveniência) qualquer `LANG=en_US.UTF-8` vindo do
    `/etc/locale.conf` persistido do Kinoite gera `setlocale: cannot change locale` em
    todo terminal, DMS/GTK caem para locale C e o portal reclama. `packages.sh` inclui os
    dois langpacks e `system_files/etc/locale.conf` fixa `LANG="en_US.UTF-8"` para
    instalação limpa. Também: `ConditionPathExists` do `bit-cubo-apps.service` tem que
    ficar em `[Unit]` (estava em `[Service]` e era ignorado, rodando o setup a cada login),
    o service D-Bus do `dfiles` precisa se chamar `org.freedesktop.FileManager1.service`
    (o RPM traz `dev.duxlabs.files.FileManager1.service` e o dbus-broker reclama), e o
    `dfiles.portal` precisa de `UseIn=gnome;niri;` para o flatpak-portal não reclamar.
31. **Seed do niri em rebase:** se `~/.config/niri/config.kdl` já existia de outra instalação
    (ex.: Kinoite/niri antigo) sem os includes `dms/*.kdl`, o seed antigo não sobrescrevia e
    as configurações do DMS (touchpad, layout, cores, binds) não tinham efeito. Agora o seed
    detecta a ausência de `dms/colors.kdl`, move o dir antigo para `~/.config/niri.pre-bitcubo`
    e copia a árvore da marca.
32. **Preflight do build diário (GHCR):** o workflow `Build container image` roda um step
    `Check if rebuild is needed` antes do `just build` (para eventos `schedule`; push/PR/
    dispatch buildam direto). O build gera `/usr/share/bit-cubo/build-manifest.json` com
    `base_digest` (ARG `BASE_IMAGE_DIGEST` injetado pelo Justfile) + versões EVR/arch dos
    pacotes de `build_files/packages.sh` (lista única, também usada pelo build). O workflow
    publica esse arquivo numa imagem scratch minúscula na tag `ghcr.io/...:manifest`.
    No schedule, o preflight puxa a `:manifest`, compara o `base_digest` com o digest atual
    de `quay.io/fedora/fedora-bootc:45` e roda `build_files/check-updates.sh` dentro de um
    container `fedora-bootc:45` com os mesmos repos (`build_files/repos.sh`), via
    `dnf5 repoquery --latest-limit 1` para cada pacote gerenciado. Só builda se base ou
    algum pacote mudou; erro no preflight cai para “buildar por segurança”. Dependências
    transitivas fora da lista, Flatpak/fwupd e pins do Starship não disparam rebuild.
    `workflow_dispatch` também roda o preflight por padrão (input `force_build=true` pula).
33. **Chromium nativo como padrão:** `/etc/xdg/mimeapps.list` da imagem aponta
    `http`/`https`/`text/html`/`xhtml`/`about`/`unknown` para `chromium-browser.desktop`. O
    `seed.sh` troca em `~/.config/mimeapps.list` referências antigas a
    `org.chromium.Chromium.desktop` (Flatpak) e `fedora-chromium-browser.desktop` pelo desktop
    file nativo. Na migração da máquina real, o perfil do Chromium Flatpak foi movido para
    `~/.config/chromium`, PWAs `flextop` convertidos para `chrome-<id>-Default.desktop`
    (Exec `chromium-browser --profile-directory=Default --app-id=<id>`) e os segredos do
    KWallet exportados para o `gnome-keyring` via Secret Service.

34. **Concorrência do build:** o grupo de `concurrency` do workflow incluía só
    `workflow` + `ref`; um run agendado de preflight (que só checa atualizações e nem builda)
    podia cancelar um build de push em andamento. Agora builds de `push` usam grupo `-push`
    (cancela pushes antigos), enquanto `schedule`/`workflow_dispatch` usam `github.run_id`
    próprio e não derrubam um build em andamento.
35. **Config do uupd tem que casar com a versão instalada:** `modules.system.notify-staged`
    e `notify-staged-interval-hours` existem no upstream novo, mas o `uupd 1.5.9` do COPR
    instalado usa `UnmarshalExact` e rejeita essas chaves (`failed to init config: invalid
    keys`). O `bitcuboSystem` já faz o badge de update staged via `bootc status --json`;
    não usar essas chaves no `/etc/uupd/config.json` até o pacote suportar.
36. **Atualização automática desligada:** o `fedora-bootc` traz o timer
    `bootc-fetch-apply-updates.timer` (`bootc upgrade --apply --quiet`), que baixa e
    reinicia sozinho; o `uupd.timer` também roda diariamente. Como o contrato da casa é
    atualizar só pelo plugin, ambos os timers/services são mascarados no build e no host.
    O plugin chama `pkexec uupd --json --force --hw-check=false` diretamente, então
    continua funcionando com os services mascarados e permite reaplicar a mesma versão.
37. **Locales de Flatpaks (en + pt):** o Flatpak guarda `languages` no config do repo de
    cada instalação (`/var/lib/flatpak/repo/config` na system, `~/.local/share/flatpak/repo/config`
    na user) — não em `/etc` e, no caso da system, dentro de `/var`, que não propaga em
    rebase bootc. Padrão da casa: `en;pt` (o código de duas letras `pt` cobre `pt_BR` no
    subpath `/pt` da extensão `Locale`, ex.: `org.libreoffice.LibreOffice.Locale`).
    `bit-cubo-flatpak-locale.service` (oneshot root, habilitado no build) aplica o padrão
    na instalação system no boot; `seed.sh` aplica o padrão na `--user` a cada login.
    Ambos só agem quando `flatpak config ... --get languages` retorna `*unset*`/vazio,
    preservando escolha explícita do usuário; em máquinas existentes o locale pt dos
    Flatpaks já instalados chega no próximo `flatpak install/update` manual.

## Contrato bilíngue (en + pt-BR)

O Bit Cubo OS é **bilíngue por desenho**: inglês (`en_US`) e português do Brasil (`pt_BR`)
são cidadãos de primeira classe. O padrão da casa é interface em inglês + teclado `br`,
mas qualquer camada precisa funcionar nos dois idiomas, com fallback seguro para inglês
quando faltar tradução. Não sobrescrever escolha explícita do usuário.

Checklist para toda feature, app, plugin, pacote ou mudança de configuração:

- [ ] **Textos visíveis** (UI, plugins DMS, notificações, erros, tooltips): `en` e `pt-BR`,
      usando o i18n da suíte (DMS/Dux) ou o mecanismo do app; nunca deixar string só em um
      idioma sem fallback.
- [ ] **Locales do sistema:** `glibc-langpack-en` e `glibc-langpack-pt` continuam na imagem;
      `locale -a` deve ter `en_US.utf8` e `pt_BR.utf8`.
- [ ] **Flatpaks:** manter `languages` `en;pt` nas instalações system (oneshot) e user
      (seed); `pt` cobre `pt_BR` nas extensões `Locale`. Se o app tiver recurso de idioma
      separado (ex.: dicionário OXT), documentar a instalação.
- [ ] **Corretores/dicionários:** hunspell `en` + `pt-BR`, Chromium `en-US` + `pt-BR` e
      VSCodium `cSpell` `en, pt, pt_BR` são o padrão; novos apps de texto devem suportar os
      dois idiomas também.
- [ ] **Formatos e dados:** datas, horas, números, moeda e ordenação via locale (não
      hardcodar formato pt ou en em regex/labels).
- [ ] **Defaults e persistência:** scripts de seed só aplicam padrão quando o valor está
      ausente/`*unset*`; preferência explícita do usuário é preservada (system ou user).
- [ ] **Verificação mínima:** testar o fluxo em `LANG=en_US.UTF-8` e `LANG=pt_BR.UTF-8`
      (ou trocando o idioma no app), conferir fallback para inglês e, quando aplicável,
      `flatpak config --system/--user --get languages` e os dicionários disponíveis.
- [ ] **Docs/instalador:** comandos e chaves técnicas em inglês; mensagens de ajuda ao
      usuário final em en + pt-BR quando o componente for exposto a ele.

## Apps e atualizações

- Suíte enxuta (decisão do mauro): RPM `gnome-calculator` + `fwupd` + terminal
  (`kitty`, `starship`, `bash-completion`, `fzf`, `zoxide`, `eza`, `bat`, `ripgrep`, `fd-find`)
  + `fastfetch` (com symlink `neofetch`) + `btop` + `just` + `firewalld` (enabled) +
  codecs RPM Fusion + `libva-intel-media-driver`/`libva-utils`.
  Flatpaks **--user** no first-boot de cada sessão (`bit-cubo-apps.service`, oneshot de usuário
  em `graphical-session-pre`; o flatpak precisa do session bus): **Bazaar**, **Mission Center**,
  **Flatseal**, **bucket-drive**, **Zed**, **Satty** (bundle `.flatpak` pinado do GitHub —
  não está no Flathub). Sai 1 se algo faltou → marker não criado → retry na próxima sessão.
  **OnlyOffice não vem na imagem** (decisão atual); quando necessário, instalar avulso na VM:
  `flatpak install --user -y flathub org.onlyoffice.desktopeditors`.
- Screenshot: `Print` abre a UI nativa de screenshot do niri (região/tela/janela),
  `Ctrl+Print` = tela cheia, `Alt+Print` = janela (gravam em `~/Pictures/Screenshots`);
  `screenshot-annotate.sh` usa `grim`+`slurp`+Satty quando instalado e cai na UI nativa
  do niri caso contrário.
- **Corretor ortográfico:** `hunspell` com dicionários `hunspell-en` (en_US/GB/etc.) e
  `hunspell-pt-BR` (pt_BR) na imagem. O Dux Edit (`dedit`) usa um dicionário por vez
  (seletor em Configurações → Corretor, com Follow System = locale `en_US`); o Chromium
  nativo está com `en-US` + `pt-BR` e o VSCodium com `cSpell.language` `en, pt, pt_BR`.
- **Locales dos Flatpaks:** padrão `en;pt` nas instalações system e user (`pt` cobre
  `pt_BR`), para LibreOffice/OnlyOffice e demais apps já virem com os dois idiomas
  disponíveis sem ajuste manual; detalhes na decisão 36. O pacote de idioma do
  LibreOffice é a extensão `org.libreoffice.LibreOffice.Locale` (subpath `/pt`); o
  dicionário ortográfico pt-BR do LibreOffice é instalado à parte pelo Extension Manager
  (extensão Vero), pois o Flatpak não o embute.
- **uupd** (COPR ublue-os/packages): updates de bootc+flatpak **somente manuais** pelo
  plugin `bitcuboSystem`; os timers `uupd.timer` e `bootc-fetch-apply-updates.timer` (e
  seus services) são mascarados no build e no host para não haver update/reboot automático.
  Override da casa em `/etc/uupd/config.json` (sem as chaves `notify-staged*`, que só
  existem em versões mais novas que a 1.5.9 instalada). O GHCR é atualizado todo dia às
  10:05 UTC (07:05 BRT) + em cada push na `main`, com preflight para pular rebuild quando
  nada mudou.
- **Plugin `bitcuboSystem`**: widget shield (`verified_user`) / `refresh + update` quando
  staged + popout com versão atual, Verificar (`bootc upgrade --check` parseado em cartão
  formatado com versão mais nova/tamanho e aviso "você já está na versão mais nova"),
  Atualizar agora (`pkexec uupd --json --force --hw-check=false`, sempre habilitado fora de
  update em andamento — permite reaplicar a mesma versão e não bloqueia por bateria/CPU) com
  **barra de progresso + etapa atual** (parseia os registros JSON `Updating` com
  `overall`/`title`/`description`), mensagens de erro amigáveis e Reiniciar (habilitado com
  update staged).

## Credenciais

- `.env` (gitignored): `GITHUB_USERNAME`, `GITHUB_TOKEN` (PAT: repo, workflow, write:packages).
- Secrets do repo: `SIGNING_SECRET` (cosign key), `GHCR_TOKEN` (fallback de push, não usado
  pelo workflow atual).
- `cosign.key` gitignored; só `cosign.pub` vai pro git.
- VM local: chave privada em `~/.config/bit-cubo-os/vm_key` (pública em `disk_config/disk.toml`);
  usuário de teste `mauro` / `bitcubo`.
