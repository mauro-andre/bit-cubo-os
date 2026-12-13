# Desenvolvimento & iteração (máquina de dev)

> Esta máquina é a FÁBRICA. Nada de instalar/rebasear aqui.
> Instalação real: `docs/INSTALACAO.md` (máquina alvo com Kinoite).

## Ciclo de iteração

```
editar repo → git push → Actions build.yml (OCI → GHCR + cosign)
           → build-disk.yml (qcow2/iso) → download do artifact → VM libvirt → screenshots → crítica
```

- `just build` — build local rápido (podman, cache quente) pra validar o Containerfile/build.sh.
- `scripts/vm-up.sh` — VM no libvirt (console gráfico no **virt-manager**, SPICE + vdagent).
- `scripts/vm-ssh.sh` / `vm-shot.sh` / `vm-type.sh` / `vm-down.sh` — automação via virsh.
- `scripts/vm-autologin.sh` — **só VM**: initial_session do greetd pra subir sessão sem GUI.
  (Alternativa: digitar a senha no greeter via `scripts/vm-type.sh`.)
- `scripts/vm-plugin-dev.sh` — sincroniza o plugin pro local dev dir do Noctalia na VM
  (`~/.local/share/noctalia/plugins`, precedência máxima) + restart do shell.
  **`/usr` é read-only em bootc** — iteração de plugin sem rebuild é por aí.
- `scripts/vm-test-pwa.sh` — fluxo PWA end-to-end (janela-app Chromium → registry →
  launcher `/pwa` → Enter foca instância existente; taskbar nativo mostra o app).
- Light/dark: `noctalia msg theme-mode-set light|dark` (palette BitCubo tem as duas variantes;
  wallpapers, GTK e decorações do Umbriel seguem o modo).

## Identidade visual (bit-cubo-kde → stack Noctalia/Umbriel)

Os temas oficiais KDE (`~/dev-projects/bit-cubo-kde`) são convertidos e baked:
- `color-schemes/*.colors` → `palettes/BitCubo.json` (Noctalia v2, dark+light, terminal incluso)
- `wallpapers/*` → wallpapers 4K por modo (`wallpapers/{dark,light}/`); variante
  `wallpapers/greeter/` com o cubo no rodapé (o painel de login cobre o centro);
  `assets/logo-*` → launcher/greeter; `icon-teal.png` = cubo teal pro modo light
- `cursors/BitCubo` → `/usr/share/icons/BitCubo` + `XCURSOR_THEME` em `/etc/environment`
- `plymouth/bit-cubo` → splash de boot (initramfs regenerado no build)
- `konsole/BitCubo.colorscheme` → tema do kitty
- Papirus + pastas teal via script vendored (`build_files/papirus-folders`, MIT)
- Kvantum/Aurorae/Plasma/SDDM são KDE-específicos: não se aplicam ao stack; as cores
  equivalentes vêm da palette + templates (gtk3/gtk4/qt/umbriel) + hook de modo.

## Lições aprendidas (não repetir)

1. **GHCR + GITHUB_TOKEN:** pacote criado por push fora do workflow (PAT) fica **sem link
   com o repo** e o `GITHUB_TOKEN` dos Actions recebe `permission_denied: write_package`.
   O link nasce na **criação pelo workflow** (ou via label `org.opencontainers.image.source`
   na criação). Solução aplicada: LABEL estático no Containerfile + criação inicial pelo
   Actions. Se o pacote já existir sem link: deletar e deixar o workflow criar.
2. **Runner do build-disk: ubuntu-24.04.** No ubuntu-26.04 o osbuild dentro do BIB leva
   `mount: permission denied` (AppArmor do runner). 24.04 funciona.
3. **`--rootfs=btrfs` obrigatório no build-disk:** imagem fedora-bootc não tem rootfs
   default; o Justfile do template já passava, o workflow upstream não.
4. **`[[customizations.user]]`** é array de tables no schema do bootc-image-builder.
5. **Artifacts da matrix:** nome por tipo (`disk-qcow2`, `disk-anaconda-iso`), senão
   `overwrite: true` faz um job sobrescrever o artifact do outro.
6. **`gnome-keyring-pam`** é pacote separado no Fedora; sem ele o PAM do greetd pula
   (`-auth optional`) e o usuário ganha o dialog "choose password for new keyring".
7. **Download de artifact lento?** Ranges paralelos: URL via
   `GET /repos/{o}/{r}/actions/artifacts/{id}/zip` (302 → blob Azure, `Accept-Ranges: bytes`),
   16 conexões `curl -r`.
8. **Noctalia rolling vs tag Fedora:** o repo `main` pode estar à frente do pacote
   (ex.: `shell.app_icon_source` existe no main, não no 5.7.0). Config system-wide deve
   usar só campos presentes na versão empacotada.
9. **app_id de janelas Chromium:** PWA instalado = `chrome-<hex>-Default`; janela
   `--app=URL` = id derivado da URL (`chrome-example.com__-Default`). O plugin casa
   ambos com `^chrome%-(.-)%-(%w+)$`.
10. **PAM do greetd limpa o environment:** drop-ins `Environment=` no greetd.service
    NÃO chegam ao greeter. Env que o greeter precisa (state dir, software rendering)
    vai inline no `command = "env ... /usr/bin/noctalia-greeter-session ..."` do
    `/etc/greetd/config.toml`.
11. **Template oficial umbriel do Noctalia gerencia o include:** o `apply.sh` dele
    insere/remove `"noctalia.toml"` (relativo) em `[include.optional]` do config do
    usuário. O seed deve usar a MESMA forma (relativa), senão sobra entrada absoluta
    duplicata → warning "include cycle or duplicate skipped" no Umbriel.
12. **Wallpaper por modo não é automático:** `directory_light/dark` só são usados pela
    automation (shuffle). Com wallpaper fixo, o hook `theme_mode_changed` faz
    `noctalia msg wallpaper-set` (só se o atual ainda é wallpaper da marca), e um
    `ExecStartPost` no noctalia.service sincroniza no boot com modo light salvo.
13. **`noctalia.appIconPath` com Icon inexistente devolve ícone genérico de exec**
    (Papirus), não nil — fallback da marca só entra quando não há .desktop/Icon.
    PWA real do Chromium sempre escreve favicon válido; fixture de teste precisa
    apontar Icon pra arquivo que existe na imagem.
14. **libvirt session não tem rede `default`:** usar `<interface type='user'>` com
    backend passt + `<portForward>` 2222→22 (sem root). O domain XML precisa de UUID
    fixo, senão `virsh define` repetido gera UUID novo e conflita com o existente.
15. **Recolor de ícone monocromático com alpha:** `-colorize` preenche o alpha inteiro
    (vira bloco sólido). Certo: extrair alpha como máscara e compor cor sólida com
    `-compose CopyOpacity`.
16. **example.com é teste real de cobertura de fontes:** a página injeta traduções
    via `/s.js` (árabe RTL, chinês, francês, russo, espanhol). Tofu nela = script
    sem fonte (árabe foi o caso); CJK+árabe+índicos/SEA agora baked.
17. **Não reinventar a roda, de novo:** o plugin oficial `noctalia/umbriel-companion`
    (vendored v1.4.1, MIT) já faz widget de layout/submap na bar + panel com picker
    de layouts, steppers de master, presets de largura e switcher de workspaces.
    Nosso widget `layout.luau` nasceu e foi removido em favor dele; o service do
    `bitcubo/pwa` mantém só o OSD do shell na mudança de modo (complementar).
    Vendored em `/usr/share/bit-cubo/plugins/umbriel-companion` (fonte path,
    read-only, sobrevive a rebase) + `plugins.enabled`.
18. **Wizard de first-run do Noctalia:** em usuário novo ele abre "Welcome to
    Noctalia" (owl de terceiros) com defaults Built-In/Noctalia — concluir
    sobrescreveria a palette da marca. `[shell] setup_wizard_enabled = false`
    no system config: o first-run da casa já vem todo baked.
19. **Double titlebar:** `forced` em tudo = SSD + headerbar CSD dos apps GTK
    (duas barras). Certo: `mode = "negotiated"` (CSD de quem tem decoração
    própria é a única barra). Regra da casa: **sem exceções de decoração** —
    Chromium e PWAs seguem negotiated e usam o CSD deles (sem minimize nativo;
    minimize por `Super+Shift+M`/taskbar). Única rule de title bar: kitty `on`
    (não tem CSD). E **Umbriel não watchea os arquivos incluídos** do system
    config: editar `/etc/xdg/umbriel/…` exige `umbriel config-replace
    <user config>` pra reload ao vivo.
20. **Tray de plugin:** a API não registra itens SNI; o lugar do widget é a zona
    da tray da bar (seção `end`). Widget de updates sempre visível com glyph de
    estado (shield-check / refresh+label), click abre o panel.
21. **Flatpak --user no first-boot:** install system-wide no boot falha sem
    session bus ("Cannot autolaunch D-Bus"); oneshot de USUÁRIO em
    graphical-session-pre com `--user` + remote flathub --user explícito.
    Ids Flathub são case-sensitive (`org.onlyoffice.desktopeditors`); Satty não
    está no Flathub → bundle `.flatpak` pinado do GitHub release (`org.satty.Satty`).
22. **OnlyOffice (CEF/XWayland) e o band preto:** o CEF desenha moldura/sombra
    própria sem alpha no primeiro map → faixa preta nas bordas em modo janela.
    Rule `default_maximize = true` pro `^ONLYOFFICE$`: abre maximizado e
    renderiza limpo; desmaximizar (configure roundtrip) repinta certo.

## Apps e atualizações (v0.3.0)

- Suíte enxuta por decisão do mauro: RPM `gnome-calculator` (+ `fwupd` como
  encanamento do uupd). Flatpaks **--user** no first-boot de cada sessão
  (`bit-cubo-apps.service` de usuário, graphical-session-pre; o flatpak precisa
  do session bus, que não existe no boot system-wide): **Bazaar**, **Mission
  Center**, **OnlyOffice** (`org.onlyoffice.desktopeditors`, minúsculo!),
  **bucket-drive** (remote OCI próprio), **Zed**, **Satty** (bundle `.flatpak`
  pinado do GitHub release — não está no Flathub). Sai 1 se algo faltou →
  marker não criado → retry na próxima sessão. Rebase-safe.
- Screenshot: `Super+Shift+S` = `screenshot-annotate.sh` → `grim -g "$(slurp)" - |
  flatpak run com.gabm.satty -f -` (sem Satty instalado cai no screenshot-region
  do Noctalia). Tela cheia segue `Super+Shift+F` do Noctalia.
- **uupd** (COPR ublue-os/packages, repo fedora-45 baked no build): timer de
  update automático bootc+flatpak, checks de hardware, notify de staged,
  polkit wheel. Override da casa em `/etc/uupd/config.json`.
- **Plugin `bitcubo/system`**: widget badge (só com staged) + panel de gestão
  (verificar/atualizar/reiniciar). Motor é o uupd; o plugin é só a cara da casa.
  Plugins da comunidade (system-updater/dnf-updater) não suportam bootc — por
  isso a integração própria, sem reinventar o motor.

## Credenciais

- `.env` (gitignored): `GITHUB_USERNAME`, `GITHUB_TOKEN` (PAT: repo, workflow, write:packages).
- Secrets do repo: `SIGNING_SECRET` (cosign key), `GHCR_TOKEN` (fallback de push, não usado
  pelo workflow atual).
- `cosign.key` gitignored; só `cosign.pub` vai pro git.