# Desenvolvimento & iteração (máquina de dev)

> Esta máquina é a FÁBRICA. Nada de instalar/rebasear aqui.
> Toda validação é feita em **VM local** (QEMU em container rootless, sem sudo).
> Instalação real: `docs/INSTALACAO.md` (máquina alvo com Kinoite).

## Stack (100% Dux + niri)

- **Compositor:** niri 26.04 (Wayland, KDL) — `niri.service` nativo do systemd.
- **Shell:** Dux Modular Shell (DMS 2.2) — `dms.service`, iniciado por
  `niri.service.wants/dms.service` (symlink global em `/usr/lib/systemd/user`).
- **Suíte Dux:** `dux-greeter` (greetd), `dux-search` (`dsearch.service`),
  `dux-calendar` (`dcal.service`), `dux-files` (`dfiles.service` + portal FileChooser),
  `dux-edit` (`dedit`), `dux-gop` (`dgop`), `dux-icons`.
- **Motor PWA:** Chromium + plugin DMS `bitcuboPwa` (daemon + launcher em QML, baked em
  `/etc/xdg/quickshell/dms-plugins/bitcubo-pwa`). A taskbar é nativa do DMS (RunningApps
  na barra + dock); o plugin cuida do registry e do foco single-instance via
  `niri msg action focus-window`.
- **Atualizações:** uupd (bootc + flatpak) + plugin DMS `bitcuboSystem`
  (`/etc/xdg/quickshell/dms-plugins/bitcubo-system`), `pkexec bootc status --json`
  liberado pela regra polkit `49-bitcubo-bootc.rules`.
- **Tema:** `/usr/share/bit-cubo/themes/BitCubo.json` (dark + light, formato DMS) +
  matugen gerando templates (niri, GTK, Qt, kitty…). `dms ipc call theme light|dark|toggle`.
- **Identidade:** wallpapers 4K por modo, greeter com cubo no rodapé, cursores BitCubo,
  Papirus teal, kitty tema da casa, Plymouth Bit Cubo.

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
  com `-device virtio-gpu-gl-pci -vga none -display egl-headless -vnc :0`, QMP em
  `output/vm/qmp.sock`, SSH forward 2222, serial em `output/vm/serial.log`.
  Console gráfico ao vivo: `vnc://127.0.0.1:5900` (KRDC ou qualquer client VNC).
- `scripts/vm-ssh.sh` / `scripts/vm-shot.sh` / `scripts/vm-type.sh` / `scripts/vm-click.sh` /
  `scripts/vm-down.sh`: automação (SSH, screenshot pelo framebuffer VNC, teclado/mouse via QMP).
- `scripts/vm-autologin.sh`: **só VM** — adiciona `[initial_session]` no greetd e remove
  `/run/greetd.run` (o greetd só executa auto-login uma vez por boot). Use só durante iteração;
  para testar o greeter de verdade, reboote sem auto-login.
- `scripts/vm-plugin-dev.sh`: sincroniza o plugin PWA pro dir de usuário do DMS
  (`~/.config/dms/plugins/bitcubo-pwa`, precedência sobre o baked) + restart do `dms.service`.
- `scripts/vm-test-pwa.sh`: fluxo PWA end-to-end (fixture `.desktop` → busca global no
  spotlight → lança janela → segunda busca foca a mesma janela/single-instance).

### Dicas de iteração sem rebuild

- `~/.config/dms/config.d/00-bitcubo.json` é o drop-in da marca (barra, dock, tema, ícones,
  cursor). Editar na VM + `systemctl --user restart dms.service` recarrega tudo.
- `~/.local/state/dms/session.json` guarda wallpaper por modo, `terminalOverride`, `dockPins`
  e modo light/dark. `dms ipc call settings dump` mostra os ajustes efetivos;
  `dms ipc call settings get barConfigs` / `dockConfigs` / `session`.
- `dms doctor` (como usuário, não root) diagnostica dependências.
- DMS NÃO tem config system-wide de usuário (diferente de compositores que leem `/etc/xdg`):
  os defaults da marca são semeados por usuário em `bit-cubo-seed.service` (`seed.sh`) só se
  ainda não existirem — personalização do usuário nunca é sobrescrita.
- `/usr` é read-only em bootc: plugin em iteração vai pro dir de usuário do DMS.

## Identidade visual (bit-cubo-kde → stack Dux + niri)

- `color-schemes/*.colors` → `system_files/usr/share/bit-cubo/themes/BitCubo.json`
  (formato de tema custom do DMS com variantes `dark` e `light`; paleta teal/navy da casa).
- `wallpapers/*` → wallpapers 4K por modo (`wallpapers/{dark,light}/`) + variante
  `wallpapers/greeter/` com o cubo no rodapé; `assets/logo-*` → launcher/dock/greeter.
- `cursors/BitCubo` → `/usr/share/icons/BitCubo` + `XCURSOR_THEME` em `/etc/environment`
  e `dms/cursor.kdl`.
- `plymouth/bit-cubo` → splash de boot (initramfs regenerado no build).
- `konsole/BitCubo.colorscheme` → `/usr/share/bit-cubo/kitty/bit-cubo.conf`.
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
8. **Keyring em VM com autologin:** sem senha no PAM o Chromium abre `gcr-prompter`
   ("Choose password for new keyring"). Em login normal pelo greeter o `pam_gnome_keyring`
   cria/destrava o keyring; no teste PWA em VM autologin matamos o prompter.
9. **`gnome-keyring-pam`** é pacote separado no Fedora; sem ele o PAM do greetd pula
   (`-auth optional`) e o usuário ganha o dialog de keyring.
10. **DMS sem config system-wide de usuário:** `~/.config/dms/config.d/*.json` é o caminho
    suportado; semear via `seed.sh` (oneshot em `graphical-session-pre.target`, com
    `Before=graphical-session-pre.target niri.service dms.service` pra rodar antes do DMS).
11. **Plugins DMS:** sistema em `/etc/xdg/quickshell/dms-plugins/<dir>/plugin.json`
    (QML: `composite` com `components: {daemon, launcher}` etc.); habilitar em
    `~/.config/dms/plugin_settings.json` (`{"id": {"enabled": true}}`). Para busca global no
    launcher sem prefixo, `noTrigger: true`; o `trigger` do manifest deixa de valer nesse modo.
12. **Ícone de PWA no launcher:** o plugin deve entregar caminho absoluto (`"image:" + path`);
    o nome de tema do `.desktop` pode não ser achado pelo cache de ícones do Quickshell.
    `pwa-list.sh` resolve `Icon=` de tema procurando em `~/.local/share/icons/hicolor` etc.
13. **Tema custom do DMS:** `currentThemeName: "custom"`, `currentThemeCategory: "custom"`,
    `customThemeFile` com variantes `dark`/`light` (chaves `primaryText`, `surfaceText`,
    `surfaceContainer*`, `matugen_type`...). O DMS usa matugen pra gerar `niri/dms/colors.kdl`,
    GTK (`dank-colors.css`), Qt (qt5ct/qt6ct), kitty (`dank-theme.conf`), etc.
14. **GTK claro/escuro:** precisa de `adw-gtk3-theme` + `gtk-theme` via gsettings; não deixar
    `gtk-application-prefer-dark-theme=true` fixo em `settings.ini` (prendia apps GTK no dark).
15. **`prefer-no-csd` no niri** + `draw-border-with-background false` deixa uma decoração só
    (sem dupla titlebar) nos apps que negociam CSD; `geometry-corner-radius` + `clip-to-geometry`
    nos fragments do DMS.
16. **Barra/dock do DMS:** configuração completa em `barConfigs`/`dockConfigs` dentro do
    config.d (objetos não são setáveis via IPC). `dockPins` usa o **app id sem `.desktop`**
    (`chromium-browser`, `kitty`, `dev.duxlabs.files`, ...). `smartAutoHide: false` mantém o
    dock visível com janelas tileadas (niri reserva a área via strut).
17. **DMS What's New:** modal de release aparece no primeiro login se não houver
    `~/.config/dms/.changelog-2.2` (conteúdo `2.2\n`) e `.firstlaunch`; o seed cria os dois.
    `[shell]`/FirstLaunch: com settings já existente o DMS marca silenciosamente como não-first.
18. **Hooks de teclado no niri:** binds do DMS em `~/.config/niri/dms/binds.kdl`; incluir os
    fragmentos `dms/*.kdl` no `config.kdl` (o DMS regrava layout/cores/binds/input/animations).
19. **OnlyOffice (CEF/XWayland) no niri:** `xwayland-satellite` vem como dependência do niri;
    a regra virou `open-maximized true` (KDL) no `config.kdl`.
20. **Portal file chooser:** `niri-portals.conf` em `/etc/xdg/xdg-desktop-portal/` aponta
    `FileChooser=dfiles;gtk;` (Dux Files) e mantém GNOME pros demais/screencast.

## Apps e atualizações

- Suíte enxuta (decisão do mauro): RPM `gnome-calculator` + `fwupd`.
  Flatpaks **--user** no first-boot de cada sessão (`bit-cubo-apps.service`, oneshot de usuário
  em `graphical-session-pre`; o flatpak precisa do session bus): **Bazaar**, **Mission Center**,
  **OnlyOffice**, **bucket-drive**, **Zed**, **Satty** (bundle `.flatpak` pinado do GitHub —
  não está no Flathub). Sai 1 se algo faltou → marker não criado → retry na próxima sessão.
- Screenshot: `Super+Shift+S` no niri é scratchpad do DMS; `Print` = `dms screenshot` (região),
  `Ctrl+Print` = tela cheia, `Alt+Print` = janela; `screenshot-annotate.sh` (`dms screenshot
  region --stdout | satty`) fica disponível pra bind custom.
- **uupd** (COPR ublue-os/packages): timer de update automático bootc+flatpak, checks de
  hardware, notify de staged, polkit wheel. Override da casa em `/etc/uupd/config.json`.
- **Plugin `bitcuboSystem`**: widget shield (`verified_user`) / `refresh + update` quando
  staged + popout com versão bootada, Verificar (`bootc upgrade --check`), Atualizar agora
  (`pkexec uupd`) e Reiniciar (habilitado com update staged).

## Credenciais

- `.env` (gitignored): `GITHUB_USERNAME`, `GITHUB_TOKEN` (PAT: repo, workflow, write:packages).
- Secrets do repo: `SIGNING_SECRET` (cosign key), `GHCR_TOKEN` (fallback de push, não usado
  pelo workflow atual).
- `cosign.key` gitignored; só `cosign.pub` vai pro git.
- VM local: chave privada em `~/.config/bit-cubo-os/vm_key` (pública em `disk_config/disk.toml`);
  usuário de teste `mauro` / `bitcubo`.
