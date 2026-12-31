# Bit Cubo Shell — MVP e critérios de migração

> **Status:** escopo fechado em 31/12/2026.
> Complementa [`BITCUBO-SHELL.md`](BITCUBO-SHELL.md) e
> [`BITCUBO-DESIGN.md`](BITCUBO-DESIGN.md). Define o que precisa existir para
> migrar do DMS para o Bit Cubo Shell no uso diário e o que fica de fora.

## 1. Definição do MVP

O MVP é o **Bit Cubo Shell completo**: barra, launcher, notificações, tray, control
center, painel de configurações, atalhos de teclado, tema/wallpaper/vidro/motion e
os nossos recursos atuais trazidos como módulos nativos do shell.

**Não fazem parte do MVP os apps próprios da suíte** (Files, Calendar, Edit, Search,
Icons, Monitor, Wallpaper). Durante o MVP podemos continuar usando apps de terceiros
ou do próprio DMS (`dfiles`, `dcal`, `dedit` etc.), desde que funcionem sem o DMS
rodando.

O objetivo é um shell bonito, polido, com animações fluidas, que substitua o DMS no
dia a dia com **rollback simples** para o DMS enquanto a migração não estiver validada.

## 2. Escopo

### 2.1 Dentro do MVP

- **Barra superior e abas** (`bitcuboTabs` portado/evoluído):
  - launcher button, workspace dots, pins, abas = colunas do workspace do niri;
  - favicon/ícone + título, contagem de janelas na coluna, badge de notificações;
  - ações inline: ciclo de 3 modos (normal → coluna configurável, padrão 65% →
    maximizado → normal) e fechar;
  - botão `+` (nova aba do Bit Cubo Web), drag reorder de abas/pins;
  - menu de contexto no botão direito (fixar/desafixar, mover coluna, fullscreen,
    float, fechar, etc.);
  - relógio/data e widgets à direita (status de rede/áudio/bateria/notificações).
- **Nossos plugins atuais como módulos nativos**:
  - `bitcuboTabs` → barra/abas do shell;
  - `bitcuboLauncher` + `bitcuboPwa` → launcher e provider de web apps;
  - `bitcuboSystem` → atualizações bootc/uupd + opções pós-atualização (Reiniciar/
    Desligar com countdown cancelável);
  - `bitcuboTerminal` → tema do terminal integrado ao pipeline de tema;
  - `bitcuboTray` → tray SNI nativo;
  - `bitcubo-tabs Settings` (percentual da coluna, etc.) → settings do shell.
- **Launcher**: apps nativos/Flatpak e web apps, fixar/desafixar, ações contextuais;
  teclado como caminho principal. Providers de arquivos/busca ficam para depois.
- **Notificações**: servidor `org.freedesktop.Notifications`, DND, histórico,
  agrupamento, banners, ações e badges na barra/abas.
- **Tray SNI**: ícones, clique, menu e casos de borda via
  `Quickshell.Services.SystemTray` (ou equivalente).
- **Control center**: painel compacto com Wi-Fi/rede, Bluetooth, áudio/PipeWire,
  brilho, bateria/UPower, perfil de energia, tema dark/light, DND e atualizações.
- **Energia/sessão**: menu de energia (bloquear, suspender, sair, reiniciar,
  desligar com confirmação) e `bitcubo-shell session ...`; lock próprio fica fora do
  MVP (swaylock como lock atual).
- **OSD**: pill de vidro no centro inferior para volume (com mudo), microfone,
  brilho da tela e brilho do teclado retroiluminado (quando o hardware expõe LED
  `kbd_backlight`), acionado pelas teclas de função via binds do niri.
- **Painel de configurações** (duas colunas, cartões/linhas):
  - Aparência (tema, wallpaper, vidro, motion/reduce motion), Tela e monitores
    (resolução, escala, orientação, VRR), Barra/abas (pins, percentual da coluna),
    Launcher, Notificações, Atalhos, Web apps/PWA, Atualizações, Terminal e
    configurações dos nossos módulos;
  - Rede/Wi-Fi, Bluetooth, Áudio, Tela/brilho, Energia/bateria, Data/hora/idioma
    (com detalhes sob demanda; subpágina na mesma janela).
- **Atalhos de teclado**:
  - atalhos do shell (launcher, control center, notificações, DND, tema);
  - cheatsheet de atalhos e visualização/edição dos layouts de teclado;
  - editor completo de binds do niri fica para a fase seguinte.
- **Tema, wallpaper, vidro e motion**:
  - `bitcubo.tokens.json` como fonte de verdade + tema QML gerado;
  - dark/light com troca ao vivo e crossfade; wallpaper dark/light;
  - vidro Lucid real via `ext-background-effect-v1` do niri (blur) com fallback
    sem blur;
  - motion tokens com `reduceMotion`, durações e curvas do design system.
- **Base de serviços**:
  - config/settings persistente em `~/.config/bit-cubo/shell/` com schema versionado,
    defaults do sistema (`/usr/share/bit-cubo/...`) e seed idempotente;
  - i18n `en_US` (fonte) + `pt_BR`, fallback inglês, sem sobrescrever escolha do
    usuário;
  - adaptador niri com event-stream (sem polling contínuo) e ações;
  - IPC/CLI básico (`bitcubo-shell ipc ...`) e integração de tema;
  - sessão própria na VM e na imagem, com runner sem `dms qs`, niri próprio
    (`~/.config/niri/bitcubo/`) e DMS instalado como rollback (`bitcubo-shell session-mode`).

### 2.2 Fora do MVP (fases seguintes)

- **Lock screen e greeter próprios**: continuamos com `dux-greeter`/lock atual (ou
  solução externa) até validar PAM, `ext-session-lock-v1` e bloqueio em separado.
- **Apps próprios da suíte**: Bit Cubo Files (Bucket Drive/portal), Calendar, Edit,
  Search, Icons, Monitor, Wallpaper.
- **API pública de plugins de terceiros**: no MVP nossos plugins viram módulos
  nativos; o sistema público de plugins vem depois.
- **Paridade página a página com Settings do DMS**: dock, widgets de desktop, lock
  widgets, plugins de terceiros etc. só se fizerem falta no uso real.
- **Editor completo de binds do niri**: no MVP, cheatsheet + atalhos do shell +
  layouts de teclado.
- **Fork do DMS ou do compositor**: niri continua; o runtime do shell é o
  `bitcubo-qt-runtime` sobre `libdux-qt-runtime` (Quickshell upstream embutido), sem
  fork do DMS.

## 3. Decisões registradas

1. **Shell sem apps**: o MVP é o shell; apps externos (inclusive Dux/DMS) podem ser
   usados temporariamente, desde que não dependam do DMS rodando.
2. **Plugins atuais viram nativos**: `bitcuboTabs`, `bitcuboLauncher`, `bitcuboPwa`,
   `bitcuboSystem`, `bitcuboTerminal`, `bitcuboTray` são portados como módulos do
   Bit Cubo Shell, sem compatibilidade binária com plugins DMS.
3. **Config própria**: `~/.config/bit-cubo/shell/` (schema versionado, backup antes
   de migrar). Nada de reutilizar configs internas do DMS nem sobrescrever escolhas
   do usuário.
4. **Bilíngue desde o início**: `en_US` fonte + `pt_BR`, fallback inglês.
5. **Migração gradual**: o Bit Cubo Shell é o shell padrão da imagem (serviço de usuário
   próprio, runner sobre `libdux-qt-runtime`, fragmentos niri `bitcubo/`); o DMS permanece
   instalado e funcional como rollback (`bitcubo-shell session-mode dms`).
6. **Imagem e atualizações**: tudo empacotado na imagem bootc; atualização manual via
   Bit Cubo System continua sendo o caminho.
7. **Web**: Bit Cubo Web é um app/runtime independente com motor CEF `custom.3`
   (sem abas unificadas no shell); `bitcuboWebExtensions` segue estacionado.
8. **Runtime do shell**: `bitcubo-qt-runtime` chama `dqr_main()` direto da
   `libdux-qt-runtime`, sem depender do binário `dms`; o pacote DMS fica só como rollback
   e o Dux Greeter continua até o greeter próprio (pós-MVP).
9. **Tema e greeter**: `bitcubo-shell sync-theme` sincroniza apps do sistema, cores do niri
   e o cache legado do Dux Greeter/DMS (`session.json`, `dms-colors.json`).

## 4. Fases

| Fase | Entrega | Estado |
|---|---|---|
| 0 | PoC da barra em Quickshell/niri + tokens/ícones iniciais | concluído (`e22ec91`) |
| 1 | **Barra v0.2 + `bitcubo-ui` real**: tokens gerados, componentes base, blur real, tipografia/motion, event-stream niri, ciclo 3 modos, drag/menu | concluído (`8ade3b7`, motion em `da3eb50`) |
| 2 | Núcleo do shell: settings/config/i18n/CLI, sessão de preview, integração de tema | concluído (`08664d4`, `19aa28d`; sessão preview testada na VM) |
| 3 | Launcher + tray/notificações + badges | concluído (launcher com apps + web apps/PWA + ações de contexto/desktop Actions + notificações com toasts/central agrupada/DND/badges + tray SNI com submenus navegáveis) |
| 4 | Control center + painel de configurações + atalhos de teclado | em andamento (control center com Wi-Fi+senha, Bluetooth/pareamento, perfis de energia e cartão de updates + Settings agrupado com Aparência/Display/Barra/Launcher/Notificações/Atalhos/Atualizações/Terminal/Sobre + menu de energia/sessão + aplicar updates via uupd + OSD de volume/microfone/brilho/luz do teclado; falta Wallpaper, editor de binds e enterprise/EAP) |
| 5 | Polimento: motion, multi-monitor/escala, acessibilidade, testes, dogfooding na VM e na máquina real | em andamento (multi-monitor real, wallpaper/OSD configurável, acessibilidade e dogfooding) |
| 6 | Troca do padrão para o Bit Cubo Shell com rollback documentado para DMS | em andamento (runner próprio sem `dms qs`, fragmentos niri `bitcubo/` com migração+backup, binds DMS limpos, sessão padrão na imagem e `session-mode`, tema niri/greeter sem DMS rodando; falta validar em imagem nova/hardware real e aposentar o pacote DMS) |

## 5. Critérios de aceitação para migrar (sair do DMS no uso diário)

- Uso diário no Bit Cubo Shell por pelo menos 1–2 semanas sem regressões críticas.
- Paridade funcional com o que usamos hoje:
  - barra/abas/pins/workspace dots, ciclo de 3 modos, drag reorder, menu de
    contexto e botão `+` com Bit Cubo Web;
  - launcher encontra e abre apps nativos, Flatpak e web apps;
  - notificações com histórico/DND/ações e tray funcional;
  - control center controla Wi-Fi, Bluetooth, áudio, brilho, bateria e tema;
  - settings persistem em `~/.config/bit-cubo/shell/` e sobrevivem a reload/reboot;
  - `bitcuboSystem` (updates + Reiniciar/Desligar pós-update) e tema do terminal
    funcionam como hoje;
  - apps externos usados no dia a dia (`dfiles`, `dcal`, `dedit`, Flatpaks, CEF)
    abrem e funcionam sem DMS rodando (incluindo portais e diálogos de arquivo).
- Visual e movimento:
  - dark/light, wallpaper e vidro Lucid (blur real com fallback) corretos em 1×,
    1.75× e 2×; sem jank perceptível; `reduceMotion` respeitado;
  - textos em `en_US` e `pt_BR` sem cortes nas larguras testadas.
- Estabilidade e recuperação:
  - shell reinicia sozinho após crash/falha de config sem travar a sessão;
  - rollback para DMS documentado e testado (script/entrada de sessão);
  - nenhum dado do usuário apagado; migrações fazem backup.
- Empacotamento:
  - tudo na imagem bootc com defaults em `/usr/share/bit-cubo/...`;
  - atualização via Bit Cubo System validada na VM antes do hardware real.

## 6. Critérios de saída por fase

- **Fase 1 (Barra v0.2)**: barra com blur real, tokens gerados sem duplicação,
  event-stream do niri, tema dark/light, ciclo 3 modos e ações inline funcionando na
  VM; screenshots dark/light revisados.
- **Fase 2 (Núcleo)**: settings versionado com defaults + seed + backup; i18n;
  CLI/IPC; sessão preview no greetd/niri; tema ao vivo.
- **Fase 3 (Launcher/tray/notificações)**: abrir apps/web apps pelo launcher; notificação
  de teste recebida, agrupada e descartada; tray com ícone/menu.
- **Fase 4 (Control center/settings)**: Wi-Fi, Bluetooth, áudio, brilho, bateria e
  tema operáveis; settings das nossas features editáveis e persistidos.
- **Fase 5 (Polimento)**: critérios da seção 5 verificados na VM e na máquina real
  em sessão alternativa.
