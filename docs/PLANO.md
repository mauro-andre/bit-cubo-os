# Bit Cubo OS — Plano de Trabalho

> Documento de handoff: arquitetura fechada e plano de execução faseado.
> **PWA-first é core, baked na imagem — não um add-on pós-instalação.**

---

## 1. Visão & identidade (a alma)

Um OS Linux onde **os apps são o produto e o OS é o encanamento invisível**. A feature definidora:
**PWA de primeira classe** — qualquer site/aba pode virar um app integrado ao sistema
(launcher/busca global, janela própria, notificações, taskbar), coexistindo com apps nativos
(Flatpak) e um browser normal.

- "Apps abrem de qualquer lugar" (web apps remotos como PWAs) — **não** "o OS abre de qualquer lugar".
- OS robusto, invisível, nativo (arquitetura **B**, não a A "100% web").
- Alma **dev-nativa** (git/GitHub como substrate, explorer+editor fundidos, workspace
  local/remoto) — **fase posterior, por demanda**.
- Multi-user — posterior. Single-user no MVP.
- Nome: **Bit Cubo OS**. Identidade visual: o cubo (white/teal/navy) da marca.

### Stack escolhido (100% Dux + niri)
- **Compositor:** niri — scrollable-tiling Wayland, KDL, integração systemd nativa.
- **Shell/desktop:** Dux Modular Shell (DMS) — barra com pins + colunas do niri (`bitcuboTasks`)
  com menu de contexto de ações niri (maximizar/restaurar coluna, tela cheia, flutuar, abas,
  enviar para área de trabalho etc.), launcher/spotlight, control center,
  notificações, lock screen, OSDs, temas (matugen), plugins QML.
- **Suíte Dux:** Dux Greeter (greetd), Dux Search (`dsearch`), Dux Calendar (`dcal`),
  Dux Files (`dfiles`), Dux Edit (`dedit`), Dux GOP (`dgop`), Dux Icons (`dux-icons`).
- **Motor PWA:** Chromium + plugin DMS `bitcuboPwa` (QML composite: daemon + launcher).

---

## 2. Arquitetura

```
BASE: Fedora bootc OCI (image-template uBlue) — kernel/Mesa recentes (Arc Meteor Lake)
 └─ niri (Wayland, scrollable-tiling, niri.service)
     └─ Dux Modular Shell (dms.service via niri.service.wants)
     ├─ Dux Greeter (greetd, sessão niri pinada)
     ├─ Dux Files / Calendar / Edit / Search / GOP / Icons
     ├─ plugin DMS bitcuboPwa (baked) — PWAs na busca global + foco single-instance
     ├─ plugin DMS bitcuboSystem (baked) — updates bootc/flatpak via uupd
     └─ Chromium (motor PWA + browser) + Flatpaks nativos
DISTRIBUIÇÃO: OCI no GHCR (bootc) + Flatpak OCI (apps GUI)
ORQUESTRAÇÃO: systemd (user services) + bootc (OTA do OS)
```

Arquitetura **B**: compositor/shell nativos; apps web (PWA) + nativos (Flatpak) como clientes Wayland.
O trabalho autoral = **integração PWA-first** (plugin DMS + helpers + tema da marca) +
**plataforma de apps** + **apps**. O resto (base, compositor, shell, suíte, motor Chromium) é **emprestado**.

---

## 3. Stack concreto (componentes + referências)

| Camada | Componente | Fonte / nota |
|---|---|---|
| Base image | `ublue-os/image-template` | https://github.com/ublue-os/image-template — Containerfile + Actions → GHCR OCI + cosign |
| Base OS | Fedora bootc 45 | kernel/Mesa recentes; suporta Intel Arc Meteor Lake |
| Compositor | **niri 26.04** | COPR `yalter/niri` — KDL, IPC (`niri msg --json`), xwayland-satellite automático |
| Shell | **Dux Modular Shell (DMS 2.2)** | COPR `duxlabs/dms` + `duxlabs/dux-repo` — plugins QML, tema custom JSON, matugen |
| Suíte Dux | `dux-greeter`, `dux-search`, `dux-calendar`, `dux-files`, `dux-edit`, `dux-gop`, `dux-icons` | COPR `duxlabs/dux-repo`; `dux-qt-runtime` como runtime |
| Login | **Dux Greeter** | greetd + niri; tema/wallpaper da marca semeados em `/var/cache/dms-greeter` |
| Motor PWA | **Chromium** | install-as-app, `.desktop` em `~/.local/share/applications/chrome-*.desktop`, app_id `chrome-*-*` |
| Plugin PWA | **`bitcuboPwa`** (DMS, QML) | `/etc/xdg/quickshell/dms-plugins/bitcubo-pwa/` — daemon + launcher; `pwa-list.sh`, `pwa-open.sh` |
| Atualizações | **uupd** + plugin **`bitcuboSystem`** | COPR ublue-os; polkit rule para `bootc status`/`upgrade --check` |
| App GUI nativo | **bucket-drive** (Tauri/Flatpak) | https://github.com/mauro-andre/bucket-drive |
| Web apps remotos | **devbox**, **PodCubo** | ficam remotos, consumidos como PWAs |
| Portal arquivos | **dfiles.portal** + `niri-portals.conf` | Dux Files como FileChooser; GNOME pros demais/screencast |

### Máquinas (REGRA CRÍTICA)
- **Máquina de desenvolvimento (esta, onde o agente roda):** desktop/laptop de dev rodando
  Fedora atomic. Uso: SOMENTE build/criação do sistema e **VM local** (QEMU em container
  rootless). **NUNCA instalar, rebasear ou fazer `bootc switch` aqui.**
- **Máquina alvo (outra máquina, já roda Fedora Kinoite):** laptop **Intel Core Ultra 9 185H +
  Intel Arc (Meteor Lake)** — onde o Bit Cubo OS será instalado (rebase via `bootc switch`,
  preservando dados). Live USB de teste acontece nela.

---

## 4. Integração PWA-first (o coração)

### 4.1 Princípio
PWA-first = ponte entre o **motor PWA (Chromium)** e o **shell/compositor (DMS/niri)**.
Três camadas: motor (pronto), integração nativa do DMS (apps `.desktop`, barra/`bitcuboTasks`),
e nossa ponte (plugin `bitcuboPwa` + helpers shell).

### 4.2 APIs reais (DMS 2.2 + niri)
- **Plugin DMS:** `plugin.json` + componentes **QML** (`PluginComponent`, `QtObject` launcher);
  surfaces `widget`, `launcher`, `daemon`, `desktop`, `dash`, `dashCard`; composto via
  `type: "composite"` + `components: {daemon, launcher}`.
- **Launcher plugin:** `getItems(query)` → itens `{id, name, comment, icon, action, ...}`;
  `executeItem(item)`; trigger no manifest ou `noTrigger: true` no `plugin_settings.json`
  (aparece na busca global sem prefixo).
- **Daemon plugin:** `Process` (Quickshell.Io) + `StdioCollector`; estado compartilhado via
  `pluginService.setGlobalVar/getGlobalVar` + `requestLauncherUpdate(pluginId)`.
- **niri IPC:** `niri msg --json windows` (array com `id`, `app_id`, `title`, `workspace_id`,
  `is_focused`, `is_floating`...); ações `niri msg action focus-window --id <id>`, `close-window`.
- **Chromium PWA:** `.desktop` em `~/.local/share/applications/chrome-<appid>-<perfil>.desktop`
  com `StartupWMClass=chrome-<appid>-<perfil>`; janela com `app_id` igual; ícone em
  `~/.local/share/icons/hicolor/...`; notificações DBus.
- **DMS barra/pins:** plugin próprio `bitcuboTasks` na barra: pins fixos em `barPinnedApps`
  (arrastáveis) + separador + colunas abertas do niri na ordem do layout (arrastar reordena
  via `move-column-to-index`); dock desligada (`dockPins` fica como fallback).

### 4.3 Arquivos autorais
```
/etc/xdg/quickshell/dms-plugins/bitcubo-pwa/
  plugin.json
  PwaService.qml    # daemon: pwa-list.sh a cada 5s → registry em pluginService global var
  PwaLauncher.qml   # launcher: busca global + executeItem → pwa-open.sh
/usr/libexec/bit-cubo/pwa-list.sh   # lista chrome-*.desktop → JSON (resolve ícone p/ caminho)
/usr/libexec/bit-cubo/pwa-open.sh   # foca janela existente no niri ou lança via gtk-launch
/etc/xdg/quickshell/dms-plugins/bitcubo-system/
  plugin.json
  SystemUpdates.qml # widget de updates (bootc status / upgrade --check / pkexec uupd / reboot)
/etc/xdg/quickshell/dms-plugins/bitcubo-tasks/
  plugin.json
  TasksBar.qml      # barra de tarefas: pins + colunas do niri em ordem, drag reordena no niri
/etc/xdg/quickshell/dms-plugins/bitcubo-terminal/
  plugin.json
  TerminalTheme.qml # daemon: sincroniza ~/.config/kitty/bit-cubo-theme.conf (dark/light)
/usr/share/bit-cubo/kitty/bit-cubo-{dark,light}.conf  # tema kitty da marca
/usr/share/bit-cubo/starship/starship.toml           # prompt Starship Bit Cubo (seed)
/etc/profile.d/bit-cubo-shell.sh                     # Starship/zoxide/fzf/bash-completion
/etc/xdg/fastfetch/config.jsonc                      # fastfetch/neofetch com logo cubo Bit Cubo
/usr/lib/os-release, /etc/hostname, /usr/lib/issue*  # branding Bit Cubo OS 45
/etc/xdg/xdg-desktop-portal/niri-portals.conf  # FileChooser=dfiles
/usr/share/bit-cubo/themes/BitCubo.json        # tema DMS dark+light da marca
/usr/share/bit-cubo/niri/{config.kdl,dms/*.kdl} # defaults niri + fragmentos DMS
/usr/share/bit-cubo/dms/...                    # config.d, session.json, plugin defaults (seed)
/usr/share/bit-cubo/dms-greeter/...            # settings/session do greeter (seed em /var)
```

### 4.4 Fluxo de dados
```
Chromium instala PWA → .desktop + ícone
  → bitcubo-pwa daemon (pwa-list.sh) → registry (global var)
  → launcher plugin (getItems) → spotlight busca global → Enter (pwa-open.sh)
      → janela já existe? niri msg action focus-window --id <id>
      → senão gtk-launch <desktop_id> (chromium --app=...)
  → janela no niri → bitcuboTasks mostra a coluna do app na barra (ordem do niri)
  → notificações via DBus → DMS notification daemon
```

### 4.5 Fases
- **PWA Core (baked):** plugin `bitcuboPwa` (daemon + launcher global) + taskbar nativa DMS +
  window rules niri + tema/identidade. **Sem extensão.** Validado em VM (launch + foco
  single-instance).
- **PWA Deep (v0.2+, OTA):** extensão Chrome + native messaging host para badge/shortcuts/
  file_handlers → registry vivo no plugin/daemon.
- **PWA Polish:** permissões UI, link routing (scope→PWA), manager completo.

---

## 5. Plano de execução faseado

### Fase 1 — Base image + suíte Dux (feito)
- Containerfile Fedora bootc 45 + build.sh com COPRs `duxlabs/dux-repo`, `duxlabs/dms`,
  `yalter/niri` (habilitados só no build, desligados na imagem final).
- Pacotes: niri, DMS, suíte Dux completa, matugen, material-symbols-fonts, greetd, Chromium,
  Flatpak, kitty, Starship (binário pinado), bash-completion/fzf/zoxide/eza/bat/ripgrep/fd-find,
  fastfetch (symlink neofetch), btop, just, firewalld, codecs RPM Fusion (FFmpeg/GStreamer),
  libva-intel-media-driver/libva-utils, VSCodium nativo (repo oficial) com temas Bit Cubo
  dark/light baked, portal GNOME/GTK, fontes Noto, identidade (Papirus teal,
  Plymouth, cursores).
- GitHub Actions → `ghcr.io/mauro-andre/bit-cubo-os` + cosign.

### Fase 2 — Desktop config + identidade (feito)
- niri default `config.kdl` + fragmentos DMS (`dms/*.kdl`: binds, layout, colors, animations,
  input, cursor, alttab) + regra OnlyOffice maximizado.
- Tema DMS custom BitCubo dark/light (paleta KDE + `success`); wallpapers oficiais Wave
  center por modo; vidro Lucid (blur niri + transparências 0.22/0.35/0.70 + kitty 0.85);
  GTK via adw-gtk3/matugen; ícones Papirus light/dark por modo; cursor BitCubo.
- Terminal: kitty com paleta Bit Cubo dark/light (segue o DMS), abas powerline da marca,
  Starship Bit Cubo + extras (fzf/zoxide/eza/bat/rg/fd) sem alterar comandos originais.
- Branding do sistema: os-release/hostname/issue Bit Cubo OS 45, ícone `bit-cubo` no
  hicolor e `fastfetch`/`neofetch` com o cubo Bit Cubo (protocolo kitty).
- Codecs completos via RPM Fusion baked (FFmpeg/GStreamer/openh264; repos desligados),
  VA-API Intel, firewalld habilitado e Flatseal no first-boot.
- Barra flutuante da marca (launcher, workspaces, bitcuboTasks com pins + colunas abertas
  do niri, clock, updates, tray, notif, battery, control center), sem dock; pins Chromium,
  kitty, Dux Files/Calendar/Edit em `barPinnedApps`.
- Dux Greeter com tema/wallpaper da marca (seed em `/var/cache/dms-greeter`).

### Fase 3 — Plugins da casa (feito)
- `bitcuboPwa`: registry + busca global + foco single-instance; helpers `pwa-list.sh`/`pwa-open.sh`.
- `bitcuboSystem`: widget/popout de updates (bootc + uupd) + polkit rule.
- `bitcuboTasks`: pins fixos + colunas do niri na ordem do layout; drag reordena o niri; menu de
  contexto com ações niri (maximizar/restaurar app e coluna, tela cheia, flutuar, abas, separar
  janela, mover coluna, enviar para área de trabalho sem trocar foco, capturar, fechar etc.).
- `bitcuboTerminal`: sincroniza o tema dark/light do kitty com o DMS (SIGUSR1).
- Menu `bitcuboTasks`: Maximizar/Restaurar app (`maximize-window-to-edges`, mesmo do duplo
  clique) separado de Maximizar/Restaurar coluna (`maximize-column`, com gaps/borda).
- Validado em VM local: PWA end-to-end, painel de updates, light/dark, terminal/Starship.

### Fase 4 — Instalador próprio (próxima etapa, após aprovação)
- ISO Anaconda com marca Bit Cubo (Plymouth/GRUB/produto/sidebar), payload bootc opcional
  offline (osbuild `generic-iso` + `image-builder`), workflow `build-installer-iso.yml`.
- Fluxo USB: gravar ISO → boot → instalar → usuário → reboot no Dux Greeter da marca.
- Validar também rebase na máquina alvo (Kinoite): `sudo bootc switch ghcr.io/mauro-andre/bit-cubo-os:latest`.

### Fase 5 — PWA deep / plataforma de apps / alma dev-nativa (por demanda)
- Extensão Chrome + bridge; devbox/PodCubo PWAs; bucket-drive; SDK de apps; identidade
  GitHub/keyring; explorer+editor (Dux Files/Edit) integrados; multi-user.

---

## 6. Instalação (resumo)

Modelo **bootc / image-based** (igual filosofia OCI/GHCR do PodCubo/bucket-drive):

> **Separação de máquinas:** a máquina de dev é a FÁBRICA — só build/VM local.
> A instalação real acontece **exclusivamente na máquina alvo** (laptop Meteor Lake com Kinoite).

1. **Build:** GitHub Actions → `ghcr.io/mauro-andre/bit-cubo-os:<tag>` (OCI, cosign).
2. **Teste local:** VM qcow2 gerada por `scripts/build-vm-image.sh` + `scripts/vm-up.sh`.
3. **Live USB (na alvo):** ISO gerada da imagem → boot live → validar hardware + desktop + PWA.
4. **Rebase (recomendado, não-destrutivo, NA ALVO):**
   `sudo bootc switch ghcr.io/mauro-andre/bit-cubo-os:<tag>` → reboot; preserva `/home`.
5. **Install limpo (alternativa):** boot ISO → instalador Anaconda da casa → wipe.
6. **Updates:** `bootc upgrade`/uupd + rollback bootc se falhar.

---

## 7. Riscos & mitigações

| Risco | Mitigação |
|---|---|
| niri em VM sem 3D | QEMU com virtio-gpu-gl + egl-headless (virgl/KVM) — validado |
| DMS/dux-qt-runtime acompanham Qt do Fedora (rolling COPR) | rebuild da imagem em CI; `dms doctor`; pinar se quebrar |
| Plugins QML com API DMS 2.2 | `requires_dms`, testar em VM; fallback nativo (DMS já lista PWAs como apps) |
| Badging PWA não funciona no Linux | ponte extensão Chrome (fase posterior); core não depende |
| Apps XWayland (OnlyOffice) | xwayland-satellite via niri; regra `open-maximized` validada na VM |
| VSCodium nativo | RPM `codium` + tema Bit Cubo built-in; dark/light segue o DMS na VM |
| Maximize por clique duplo | comportamento nativo do niri (`maximize-window-to-edges`) |
| Codecs RPM Fusion no bootc | baked no build; repos desligados após instalar; validar vídeo/VA-API em hardware real |
| Escopo grande | MVP-first: base+desktop+identidade+PWA core+updates validados em VM; instalador depois |

---

## 8. Critérios de sucesso do MVP

- [x] Imagem OCI bootc builda via Actions → GHCR (+ cosign; pacote público e linkado ao repo).
- [x] Desktop 100% Dux + niri: DMS tema Bit Cubo dark/light, wallpapers Wave center, vidro
      Lucid (blur/transparências), Papirus teal, cursor.
- [x] Terminal: kitty dark/light da marca + Starship Bit Cubo + extras (fzf/zoxide/eza/bat/rg/fd)
      sem alterar os comandos originais.
- [x] Branding do sistema: `Bit Cubo OS 45` no os-release/hostname/issue, ícone da marca e
      fastfetch/neofetch com o cubo Bit Cubo.
- [x] Dux Greeter com marca; sessão niri pinada; DMS sobe via niri.service.
- [x] PWA aparece na **busca global** do spotlight com ícone; lança janela no niri; segunda
      ativação foca a janela existente (single-instance); aparece na taskbar (`bitcuboTasks` na barra).
- [x] Painel de atualizações `bitcuboSystem` funcional (bootc status; Verificar; uupd; reboot staged).
- [x] Dux Files/Calendar/Edit/Search ativos e com tema coerente; portal FileChooser dfiles.
- [x] VM local rootless (QEMU container + KVM/virgl + VNC + QMP) com screenshots.
- [x] Máquina de dev intacta — nenhum rebase/install executado nela.
- [ ] Instalador ISO próprio (próxima etapa, após aprovação).
- [ ] Live USB + rebase na máquina alvo (Meteor Lake) — validar hardware e OTA.

---

## 9. Referências

- Dux (docs): https://duxlabs.dev/docs/ · repo: https://github.com/duxlabs-dev/dux-shell
- niri: https://github.com/niri-wm/niri · wiki: https://yalter.github.io/niri/
- image-template: https://github.com/ublue-os/image-template
- bucket-drive: https://github.com/mauro-andre/bucket-drive
- Chromium PWA (Linux): https://progressivewebapps.com/platforms/desktop
