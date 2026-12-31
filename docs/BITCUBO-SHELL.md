# Bit Cubo Shell + Suíte Bit Cubo — arquitetura e roadmap

> **Status:** rascunho de arquitetura e roadmap (31/12/2026).
> Ainda **não** define a implementação nem substitui o DMS na imagem. Serve para alinhar
> escopo, camadas, contratos e fases antes de escrever código do shell próprio.

## 1. Visão

Criar o **Bit Cubo Shell** e a **Suíte Bit Cubo** como produto próprio do Bit Cubo OS,
usando Quickshell/Qt Quick como base gráfica, sem fork do Dux Modular Shell (DMS).

O objetivo não é só trocar a barra: é ter um ambiente em que shell, lock/greeter, arquivos,
calendário, edição, busca e os demais apps pareçam **um único sistema**, com:

- identidade visual Bit Cubo (tema dark/light, vidro Lucid, wallpapers, cursores, motion);
- serviços e contratos compartilhados (tema, settings, i18n, sessão, D-Bus/IPC);
- apps que resolvem problemas nossos — por exemplo, o **Bit Cubo Files** já nascer com
  integração de primeira classe ao **Bucket Drive**, portal FileChooser e `FileManager1`;
- independência de decisões e APIs do DMS, mantendo o DMS atual como referência,
  laboratório e rollback durante a transição.

O Bit Cubo OS hoje usa DMS + suíte Dux porque entregam uma experiência integrada e madura.
O DMS continua sendo a base enquanto o Bit Cubo Shell não tiver paridade suficiente; a
migração será incremental e reversível.

## 2. Princípios

1. **Nosso código, nossos contratos.** Não fazer fork do DMS. Podemos nos inspirar em
   padrões e usar bibliotecas de base (Quickshell, Qt Quick, Rust, GLib/GIO quando fizer
   sentido), mas o shell, o design system e os apps são do Bit Cubo.
2. **Ambiente único = design system + serviços compartilhados.** A sensação de unidade
   vem de tema, motion, componentes, diálogos, menus, i18n e serviços comuns — mesmo com
   apps em processos separados.
3. **Quickshell é fundação, não produto.** Ele dá janelas/layer-shell, serviços Wayland e
   Qt Quick (animações, transparência, shaders). O design system, o shell, o sistema de
   plugins, settings, launcher, lock/greeter e apps são nossos.
4. **Compositor atrás de adaptador.** Niri é o alvo principal, mas o núcleo e os apps não
   devem depender diretamente de `niri msg`; integrações específicas ficam em adaptadores
   (NiriService no shell, D-Bus/CLI no backend).
5. **Apps são cidadãos separados.** Bit Cubo Files, Calendar, Edit etc. podem ser
   processos próprios (janelas Wayland normais) usando o mesmo design system e os mesmos
   serviços; não precisam viver dentro do processo do shell.
6. **Transparência e blur são opcionais e degradam bem.** O visual “Vidro Lucid” usa
   `ext-background-effect-v1` no niri; sem o protocolo, o sistema continua bonito com
   transparência/alfa e efeitos Qt Quick, sem quebrar.
7. **Bilíngue em tudo.** Fonte em inglês, `en_US` + `pt_BR`, fallback inglês; escolha
   explícita do usuário nunca é sobrescrita.
8. **Atualizações e dados do usuário são sagrados.** Seed só cria defaults ausentes;
   migrações fazem backup antes; atualização do OS continua manual via Bit Cubo System.
9. **Sem big bang.** O Bit Cubo Shell entra em paralelo ao DMS, com critérios de saída e
   rollback claros.

### Não-objetivos deste documento

- Forkar o DMS ou manter compatibilidade binária com plugins DMS desde o dia 1.
- Reescrever o compositor, o motor web CEF ou o kernel.
- Suportar todos os compositores Wayland no MVP (niri primeiro).
- Paridade imediata com todos os módulos do DMS (~836 módulos QML) ou com todos os apps
  Dux.
- Reimplementar do zero o que já é padrão aberto e bem resolvido (PipeWire, UPower,
  NetworkManager, BlueZ, portals etc.).

## 3. Estado atual e transição

Ativos atuais que servem de base/referência:

| Ativo atual | Papel hoje | Papel no Bit Cubo Shell |
|---|---|---|
| `bitcuboTabs` | Barra/abas/pins/workspace dots/menu de abas | Embrião direto da barra do Bit Cubo Shell; portar/evoluir com API própria |
| `bitcuboTasks` | Barra alternativa | Rollback/legado durante a transição |
| `bitcuboLauncher` / `bitcuboPwa` | Launcher e registry de web apps | Launcher do shell + provider de apps web; PWA vira integração do launcher/serviços |
| `bitcuboSystem` | Atualizações bootc/uupd | Continuar como widget/serviço de atualização (no shell ou plugin) |
| `bitcuboTerminal` | Tema kitty dark/light | Integrar ao pipeline de tema (shell → arquivos de tema/terminal) |
| `bitcubo-tray` | Tray SNI | Tray própria do shell usando `Quickshell.Services.SystemTray` ou equivalente |
| `bitcuboTabs Settings` | Configuração via plugin settings DMS | Migrar para settings schema próprio do shell |
| `bitcubo-web` (CEF host + daemon) | Web apps e aba de navegador | Continua independente; integra via D-Bus/CLI/launcher |
| Tema BitCubo.json, wallpapers, cursor, Plymouth, polkit | Identidade visual/sistema | Base do design system e do Bit Cubo Greeter |
| DMS atual | Shell em produção | Referência/laboratório até o Bit Cubo Shell assumir; manter pacote disponível para rollback |

Transição:

- O DMS **não** será removido da imagem até o Bit Cubo Shell + Greeter + Files passarem
  nos critérios de aceitação e o usuário validar em uso real.
- Configurações do usuário (DMS, niri, Bit Cubo) nunca são apagadas; migração/importação
  é opt-in e faz backup.
- O Bit Cubo Shell pode ser testado em paralelo (sessão/entrada alternativa, config
  separada) antes de virar padrão.

## 4. Arquitetura em camadas

```
┌──────────────────────────────────────────────────────────────────────┐
│ Suíte Bit Cubo (processos próprios, janelas Wayland)                │
│  Greeter · Files · Calendar · Edit · Search · Icons · Monitor · …   │
├──────────────────────────────────────────────────────────────────────┤
│ Bit Cubo Shell (Quickshell/Qt Quick)                                │
│  Barra/abas · Launcher · Notificações · Tray · Control Center       │
│  Lock screen · OSD · Power menu · Settings · Wallpaper              │
├──────────────────────────────────────────────────────────────────────┤
│ Bit Cubo UI (QML design system)                                     │
│  Theme/tokens · motion · widgets · menus · popovers · efeitos       │
├──────────────────────────────────────────────────────────────────────┤
│ Runtime gráfico                                                     │
│  Qt Quick + Quickshell (layer-shell, popups, serviços Wayland)      │
│  decisão em aberto: upstream vs fork mínimo do runtime             │
├──────────────────────────────────────────────────────────────────────┤
│ Backend Bit Cubo (D-Bus/IPC/CLI)                                    │
│  bitcubo-shelld · bitcubo-filesd · bitcubo-calendard · …            │
│  settings/config · sessão · tema · i18n · plugins · providers       │
├──────────────────────────────────────────────────────────────────────┤
│ Sistema / Wayland / Fedora bootc                                    │
│  niri · xdg-desktop-portal · PipeWire · NetworkManager · BlueZ ·    │
│  UPower · greetd/PAM · systemd · bootc/uupd                         │
└──────────────────────────────────────────────────────────────────────┘
```

Fluxo de uma ação típica:

- clique em aba → QML chama NiriService (adaptador) → `niri msg`/event-stream;
- clique em arquivo no launcher → Files via D-Bus/CLI abre pasta/janela;
- mudança de tema → `bitcubo-shelld`/tema grava config e notifica shell/apps;
- app Files envia notificação/progresso → serviço de notificações do shell;
- portal FileChooser → backend Bit Cubo Files escolhe arquivo (podendo mostrar Bucket Drive).

## 5. Componentes

### 5.1 Runtime gráfico e decisão Quickshell

Requisitos do runtime:

- superfícies layer-shell (barra, painéis, overlays, lock), janelas flutuantes e popups;
- múltiplos monitores (`Variants`);
- transparência ARGB e **blur atrás da superfície** via `ext-background-effect-v1`
  (suportado pelo niri 26.04; hoje o DMS usa `dux-qt-runtime`, fork do Quickshell);
- sessão lock (`ext-session-lock-v1`), greetd/PAM para o greeter;
- system tray/SNI, notificações, MPRIS, UPower, PipeWire, Polkit, Bluetooth, rede via
  serviços Quickshell ou D-Bus próprio;
- `Process`/`Io`/timers para integrações (niri, scripts, pkexec/uupd, CLI).

Decisão em aberto: **usar Quickshell upstream + plugins/patches mínimos** ou **manter um
fork mínimo do runtime** (ex.: para background effect/session lock/PAM). O runtime deve
ser tratado como infraestrutura versionada, com atualização acompanhando Qt/Fedora.

### 5.2 Bit Cubo UI (design system QML)

Tokens, paleta, tipografia, movement, vidro e specs de componentes estão detalhados em
[`BITCUBO-DESIGN.md`](BITCUBO-DESIGN.md).

Pacote QML compartilhado (`bitcubo-ui` ou equivalente), usado pelo shell e pelos apps:

- **Tokens:** cores Material 3 (dark/light), tipografia, spacing, raios, elevação,
  densidades; tema BitCubo como fonte de verdade.
- **Motion:** durações e curvas expressivas (equivalente ao que `TabsBar` já usa via
  `Theme.expressiveDurations`/`expressiveCurves`), animações de entrada/saída, hover,
  drag, popups; respeito a `reduceMotion`.
- **Widgets:** botões, chips (ex.: chips de ação pós-atualização), ícones, sliders,
  listas, campos, tabs, menus de contexto, popovers, tooltips, diálogos, toasts,
  empty states.
- **Efeitos:** transparência, bordas, sombras, blur via `MultiEffect`/`ShaderEffect` e
  integração com background effect do compositor; presets de vidro (Lucid) configuráveis.
- **Tema e i18n:** tema único exportado para Qt/GTK/terminais/ícones; catálogos de
  tradução compartilhados (`en` fonte + `pt_BR`), com fallback e pluralização.
- **Acessibilidade:** foco visível, nomes acessíveis, navegação por teclado, contraste.

Sem o design system, cada app vira uma ilha visual; por isso ele é **pré-requisito** dos
apps da suíte.

### 5.3 Bit Cubo Shell

Módulos do shell (prioridade decrescente):

1. **Barra superior e abas** — portar `bitcuboTabs`:
   launcher, workspace dots, pins, abas = colunas do niri, favicon/título, notificações
   por app, menu de contexto, drag reorder, ações inline (incluindo o ciclo
   normal/coluna configurável/maximizado), relógio e widgets à direita.
2. **Launcher** — apps nativos/Flatpak, web apps (`bitcubo-web`), arquivos/recentes,
   busca (provider do Bit Cubo Search quando existir), ações contextuais (fixar, abrir,
   instalar como app).
3. **Notificações e tray** — servidor `org.freedesktop.Notifications`, DND, histórico,
   badges por app/janela, tray SNI com menu.
4. **Control Center** — áudio (PipeWire), rede, Bluetooth, bateria, brilho, aparência,
   perfis de energia, atualização (`bitcuboSystem`), toggles de sessão.
5. **Lock screen** — bloqueio Wayland (`ext-session-lock-v1`), autenticação PAM, widgets
   de lock (relógio, mídia, status), continuidade visual com o greeter.
6. **OSD / Power menu / overlays** — volume/brilho, diálogos de energia, screenshot UI
   (ou integração com `dms screenshot`/portal), OSDs de teclado.
7. **Settings** — schema próprio versionado: barra, tema, wallpapers, movimento,
   efeitos, dispositivos, notificações, launcher, privacidade; settings por plugin/app.
8. **Wallpaper e transições** — wallpaper dark/light, transições, opcionalmente
   integração com o criador de wallpapers.
9. **Sistema de plugins do shell** — contribuições para barra, launcher, settings,
   menu de contexto, providers; manifesto, permissões, i18n e dados persistentes.
   O modelo será próprio; nossos plugins atuais serão portados (não há compromisso de
   carregar `PluginComponent` do DMS).

### 5.4 Backend `bitcubo-shelld` e serviços

Processo(s) em Rust (aproveitando experiência do `bitcubo-webd`) expostos por D-Bus e CLI
(`bitcubo-shell` / `bitcubo-shelld`), com bibliotecas comuns:

- **Settings/config:** schema versionado, defaults de sistema + override do usuário,
  seed idempotente, migrações com backup, validação, reset por seção.
- **Sessão/estado:** tema atual, wallpaper, perfis, locks, dados de plugins/apps.
- **Serviços:** notificações, tray (via runtime), tema, i18n, launch, registro de plugins,
  providers (ex.: Bucket Drive), integração niri.
- **D-Bus/CLI:** interfaces estáveis documentadas (`org.bitcubo.Shell1`, etc.), comandos
  para scripts e atalhos.
- **Integrações de sistema:** chamadas a `pkexec`/polkit (uupd/bootc), systemd, portals,
  gerenciamento de saves/backups.

Não é necessário um único daemon monolítico: serviços por domínio (`bitcubo-filesd`,
`bitcubo-calendard`, `bitcubo-searchd`) podem compartilhar crates de config/i18n/D-Bus.

### 5.5 Suíte Bit Cubo (apps)

Todos usam `bitcubo-ui` + tema/serviços compartilhados; processos separados, janelas
Wayland normais, integração por D-Bus/CLI/portais.

#### Bit Cubo Greeter (prioridade alta)

- Tela de login greetd + PAM, seleção de usuário/sessão, idioma/teclado, acessibilidade.
- Mesma identidade visual do boot (Plymouth) e do lock screen: wallpaper, tema, motion.
- Processo separado rodando antes da sessão do usuário; usa o runtime gráfico escolhido.
- Configuração restrita (root/system) + preferências de último usuário sem sobrescrever
  escolhas; integração com multi-monitor e tema dark/light.

#### Bit Cubo Files (prioridade alta — diferencial estratégico)

- File manager completo (navegação, sidebar, abas/janelas, busca, recentes, lixeira,
  renomear/copiar/mover/colar, conflitos, progresso, thumbnails, preview, favoritos,
  rede/montagens).
- **Portal FileChooser:** backend do `xdg-desktop-portal` (`niri-portals.conf`), com
  diálogos de abrir/salvar, filtros, múltipla seleção e sandbox-friendly.
- **`org.freedesktop.FileManager1`:** mostrar pasta/arquivo, lixeira, URI list.
- **Bucket Drive como cidadão de primeira classe:** local virtual/provider na sidebar,
  upload/download com fila e progresso, cache/offline, links de compartilhamento e
  estado de sincronização; o portal também pode navegar no Bucket Drive.
- Backend `bitcubo-filesd` (operações de arquivo, watch/inotify, trash spec, providers);
  UI em Qt/QML; decisão sobre GIO/GLib para VFS/montagens a validar no PoC.

#### Bit Cubo Calendar (prioridade média)

- Visão mês/semana/dia/agenda, eventos/tarefas, notificações/lembretes, widget no shell.
- Sincronização local + CalDAV/Google/Microsoft (OAuth); decisão em aberto: usar
  Evolution Data Server como backend de sync ou serviço Rust próprio (custo alto).
- Fuso horário, convidados/ICS, busca; integração com launcher (criar evento/abrir data) e
  com o relógio da barra.

#### Bit Cubo Edit (prioridade média/baixa)

- Editor de texto/documentos com syntax highlighting, Markdown preview, abas, recentes,
  busca/substituição, tema BitCubo; pode reutilizar bibliotecas de highlight (ex.:
  tree-sitter/KSyntaxHighlighting) em vez de escrever parser.

#### Bit Cubo Search (prioridade média/baixa)

- Indexador rápido (`bitcubo-searchd`) com CLI e provider no launcher: arquivos,
  conteúdo, apps, cálculos/comandos; regras de ignore, prioridades, atualização em tempo
  real; índice local (SQLite FTS/Tantivy).
- Pode começar simples e evoluir; não é bloqueante para o shell MVP.

#### Bit Cubo Icons (prioridade baixa)

- Tema de ícones gerado (estilo Material), badges e ícones de pasta/tipo de arquivo
  desenhados pelo próprio tema; fallback Papirus/ícones XDG.

#### Bit Cubo Monitor / `gop` equivalente (prioridade baixa)

- API/CLI de processos e sistema (CPU, memória, rede, disco, energia) para widgets do
  control center/dash; pode ser crate Rust + CLI + D-Bus.

#### Bit Cubo Wallpaper (prioridade baixa)

- Criador de wallpapers Material (dark/light) integrado ao tema/wallpaper do shell;
  exporta wallpaper atual e variantes.

## 6. Contratos e dados

### 6.1 Caminhos XDG e configuração

- Configuração do shell: `~/.config/bit-cubo/shell/` (ou `~/.config/bitcubo/` a definir),
  separada de `~/.config/dms/`.
- Dados/estado: `~/.local/share/bit-cubo/` (web já usa `~/.local/share/bit-cubo/web`),
  estado/cache em `~/.local/state/bit-cubo/` e `~/.cache/bit-cubo/`.
- Defaults do sistema na imagem (`/usr/share/bit-cubo/...`), copiados por seed apenas se
  ausentes; nunca sobrescrever escolha do usuário.
- Schema versionado (`configVersion`) com migrações explícitas e backup antes de migrar.
- Tema BitCubo como fonte única; exportar para Qt/GTK/terminal/ícones; modo claro/escuro e
  wallpapers sincronizados.

### 6.2 D-Bus, CLI e nomenclatura

- Serviços `org.bitcubo.*` (ex.: `org.bitcubo.Shell1`, `org.bitcubo.Files1`,
  `org.bitcubo.Calendar1`) e CLIs `bitcubo-shell`, `bitcubo-files`, `bitcubo-calendar`,
  `bitcubo-greeter`, etc.
- Interfaces documentadas antes de estabilizar (versionamento por sufixo `1`, `2`).
- IPC interno e D-Bus devem ser utilizáveis por scripts e por outros apps sem depender do
  shell estar focado.

### 6.3 Tema, motion e vidro

- Presets de vidro configuráveis (opacidade da barra, popups, foreground layers, blur
  strength, borda) equivalentes ao Lucid, mas com schema próprio.
- `bitcubo-shelld`/tema gera/atualiza arquivos consumidos pelo niri (blur/gaps/cores),
  apps e terminais; mudanças ao vivo via D-Bus.
- Sem `ext-background-effect-v1`, cair para transparência simples/fallback visual sem
  erro.

### 6.4 Contrato de providers (Bucket Drive etc.)

- Interface genérica de provider de arquivos/serviços (listar, abrir, upload/download,
  progresso, estado online/offline, capacidades) usada pelo Bit Cubo Files e portal.
- Bucket Drive é o primeiro provider real; detalhes de protocolo/autenticação ficam num
  adaptador isolado, sem acoplar o Files a detalhes de rede/API.

### 6.5 Plugins do shell

- Manifesto com id, versão, tipo/contribuições (barra, launcher, settings, menu, provider),
  permissões e i18n.
- Dados persistentes por plugin; API própria e documentada; portar nossos plugins atuais
  (`bitcuboSystem`, `bitcuboTerminal`, `bitcuboPwa`, `bitcuboTabs` etc.) conforme o shell
  evoluir.

## 7. Roadmap por fases

### Fase 0 — Fundação e provas de conceito

- Este documento + decisões de runtime (upstream vs fork mínimo), linguagem/serviços e
  layout de repositórios.
- PoC visual: barra mínima em Quickshell com tema BitCubo, vidro/blur via niri
  `ext-background-effect-v1`, animações/motion e integração niri (abas/workspaces).
- Definir schema inicial de tema/motion e esqueleto de `bitcubo-ui` + `bitcubo-shelld`.

**Saída:** PoC rodando em sessão de teste sem substituir o DMS; decisão de runtime
registrada; riscos técnicos (blur, lock, tray, notificações) validados.

### Fase 1 — Bit Cubo Shell MVP (dogfooding)

- Barra/abas migrando `bitcuboTabs` (pins, dots, abas, notificações, ações, settings).
- Launcher básico (apps/Flatpak/web apps), tray, notificações, control center essencial,
  OSD/power menu, settings schema próprio, tema/motion/vidro.
- Adaptador niri completo para o shell; serviços/CLI básicos; plugins essenciais portados
  (`bitcuboSystem`, tema do terminal, PWA).
- Execução em paralelo ao DMS, com entrada/sessão de teste.

**Saída:** uso diário possível no Bit Cubo Shell mantendo DMS como fallback; checklist de
paridade mínima para barra/launcher/notificações/tema/updates.

### Fase 2 — Bit Cubo Greeter + Bit Cubo Files

- Greeter próprio (greetd/PAM) com identidade visual completa.
- Files MVP: navegação/operações/trash/recentes/thumbnails, portal FileChooser,
  `FileManager1`, backend `bitcubo-filesd`.
- Bucket Drive provider MVP integrado ao Files e ao portal.
- Critérios de aceitação visual/acessibilidade/estabilidade; possibilidade de tornar Bit
  Cubo Shell + Greeter padrão com rollback para DMS documentado.

### Fase 3 — Calendar, Edit, Search

- Calendar com sync local/CalDAV (e Google/Microsoft conforme decisão de backend),
  lembretes e widget no shell.
- Edit com highlight/Markdown usando `bitcubo-ui`.
- Search daemon + provider no launcher.

### Fase 4 — Ícones, Monitor, Wallpaper e polimento

- Bit Cubo Icons, Monitor/CLI, Wallpaper creator; polimento de motion/vidro/transições;
  remoção gradual de dependências Dux/DMS da imagem quando a suíte cobrir o uso real.

## 8. Riscos e mitigação

| Risco | Mitigação |
|---|---|
| Escopo gigante (DMS tem ~836 módulos QML) | Fases com MVP; não reescrever tudo; reutilizar Qt/Quickshell/bibliotecas; apps separados só quando priorizados |
| Runtime Quickshell/dux divergir ou faltar recurso (blur, lock, PAM) | PoC na Fase 0; decidir upstream vs fork mínimo; isolar dependências atrás de interfaces |
| Blur/transparência dependerem do compositor/protocolo | Fallback visual; testar niri 26.04 + `ext-background-effect-v1`; degradar sem erro |
| Migração de configs/usuários DMS | Schema próprio; importador opcional; backup; nunca apagar dados; DMS preservado como rollback |
| Portal FileChooser/FileManager1 inconsistentes | Testar com apps Flatpak/GTK/Qt/CEF; implementar contrato portal completo; fallback para outro backend se necessário |
| Sync de calendário (OAuth/CalDAV) complexo | Adiar para Fase 3; avaliar Evolution Data Server vs serviço próprio; entregar local + CalDAV primeiro |
| Bucket Drive acoplar o Files a um só serviço | Interface de provider isolada; Files funciona sem nenhum provider |
| Segurança de lock/greeter/PAM e sessão | Reutilizar greetd/PAM/ext-session-lock; revisão dedicada; testes de bloqueio/entrada; não reinventar autenticação |
| Performance/memória do shell + QML | Perfis de memória/CPU; evitar animações custosas; lazy loading; medir como fizemos no CEF/Qt WebEngine |
| Atualização bootc/imagem imutável | Empacotar tudo na imagem; seed idempotente; atualização manual via Bit Cubo System; testes em VM antes do hardware |

## 9. Decisões em aberto

1. **Runtime:** Quickshell upstream + patches próprios vs fork mínimo do runtime
   (ex.: `dux-qt-runtime` ou fork Bit Cubo) para background effect/lock/PAM.
2. **Apps da suíte:** janelas Qt/QML próprias com `bitcubo-ui` vs superfícies
   Quickshell; recomendação inicial: apps independentes (Files/Calendar/Edit) para
   comportamento de janela normal e vida própria, usando o mesmo design system.
3. **Backend:** um `bitcubo-shelld` + serviços por domínio vs processos separados desde o
   início; linguagem Rust (aproveitando `bitcubo-webd`).
4. **Configuração/tema:** formato do schema próprio e caminho XDG definitivo; importador
   de tema/config DMS.
5. **Plugin API:** contribuições suportadas, permissões e se haverá algum modo de
   compatibilidade temporária com plugins DMS.
6. **Calendar:** EDS como backend vs sync próprio; provedores iniciais (local + CalDAV?).
7. **Bucket Drive:** contrato do provider e modelo de autenticação/montagem/cache.
8. **Greeter/lock:** quanto de UI/componentes será compartilhado entre greeter e lock.
9. **Search/Icons/Monitor/Wallpaper:** escopo mínimo e se entram só depois do shell
   estável.

## 10. Próximos passos imediatos

1. Revisar e fechar as decisões da Fase 0 (runtime, layout de repos, schema inicial).
2. Criar o PoC de barra em Quickshell com tema BitCubo + vidro/blur + motion + niri.
3. Especificar `bitcubo-ui` (tokens, motion, componentes mínimos) e o contrato inicial de
   settings/serviços (`org.bitcubo.Shell1`).
4. Definir o MVP do Bit Cubo Files/portal/Bucket Drive em paralelo ao shell, começando
   pelo contrato de provider e pelo FileChooser.
