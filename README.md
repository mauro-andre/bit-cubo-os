# Bit Cubo OS 🧊

Um OS Linux onde **os apps são o produto e o OS é o encanamento invisível**.
A feature definidora: **PWA de primeira classe** — qualquer site vira um app integrado
(busca global no launcher, janela própria, notificações), coexistindo com apps nativos
(Flatpak) e um browser normal.

**Stack 100% Dux:** [Dux Modular Shell (DMS)](https://duxlabs.dev/docs/) + suíte completa
Dux (Greeter, Search, Calendar, Files, Edit, GOP, Icons) sobre o compositor
[niri](https://github.com/niri-wm/niri) (Wayland, scrollable-tiling).

- **Base:** Fedora bootc 45 (OCI, imutável, updates OTA + rollback)
- **Compositor:** niri (Wayland, KDL) — integração nativa com systemd (`niri.service`)
- **Shell:** Dux Modular Shell (DMS) — tema Bit Cubo (dark + light) com vidro Lucid (blur/transparências), matugen, plugins QML
- **Suíte Dux:** `dux-greeter` (greetd), `dux-search` (`dsearch`), `dux-calendar` (`dcal`),
  `dux-files` (`dfiles`), `dux-edit` (`dedit`), `dux-gop` (`dgop`), `dux-icons`
- **Motor PWA:** Chromium + plugin DMS **`bitcuboPwa`** (daemon + launcher, baked na imagem)
- **Atualizações:** uupd (bootc + flatpak) + plugin DMS **`bitcuboSystem`**
- **Distribuição:** `ghcr.io/mauro-andre/bit-cubo-os` (assinada com cosign)

> Plano mestre: [`docs/PLANO.md`](docs/PLANO.md) · Desenvolvimento/VM: [`docs/DEV.md`](docs/DEV.md) · Conceito de navegador desktop com abas unificadas: [`docs/CONCEITO-ABAS-UNIFICADAS.md`](docs/CONCEITO-ABAS-UNIFICADAS.md) · Arquitetura do Bit Cubo Shell: [`docs/BITCUBO-SHELL.md`](docs/BITCUBO-SHELL.md) · Identidade visual e design system: [`docs/BITCUBO-DESIGN.md`](docs/BITCUBO-DESIGN.md) · MVP e critérios de migração: [`docs/BITCUBO-MVP.md`](docs/BITCUBO-MVP.md)

## Estrutura (segue [ublue-os/image-template](https://github.com/ublue-os/image-template))

```
Containerfile            # imagem: FROM fedora-bootc:45 + build.sh
build_files/build.sh     # COPRs Dux/niri + pacotes/customizações
system_files/            # arquivos copiados pra / na imagem (configs, plugins DMS, units)
disk_config/             # config do bootc-image-builder (qcow2/ISO)
image-template.env       # nome/org/tags da imagem
Justfile                 # receitas de build/rechunk/ISO
.github/workflows/       # build.yml (OCI → GHCR + cosign), build-disk.yml (ISO/qcow2)
docs/                    # plano, instalação, desenvolvimento
scripts/                 # VM local rootless (QEMU container) + automação
```

## Build & VM local (máquina de dev — nunca instalar aqui)

A VM roda **local e sem sudo**: QEMU em container rootless com KVM + virgl (`output/vm`),
console VNC em `127.0.0.1:5900` e SSH em `127.0.0.1:2222`.

```bash
# 1) imagem OCI local
podman build --pull=newer -t localhost/bit-cubo-os:dux .

# 2) qcow2 local (bootc-image-builder rootless --in-vm, sem sudo)
scripts/build-vm-image.sh localhost/bit-cubo-os:dux

# 3) VM
scripts/vm-up.sh          # sobe a VM (container bit-cubo-vm) e espera o SSH
scripts/vm-ssh.sh         # shell na VM (login: mauro / bitcubo)
scripts/vm-shot.sh nome   # screenshot do console → output/shots/nome.png
scripts/vm-type.sh "texto"  # teclas via QMP (scripts/vm-type.sh --key ret)
scripts/vm-down.sh        # desliga
scripts/vm-autologin.sh   # só VM: pula o greeter (initial_session → niri-session)
scripts/vm-test-pwa.sh    # fluxo PWA end-to-end (launcher → janela → foco single-instance)
scripts/vm-plugin-dev.sh  # sincroniza o plugin PWA pro dir de usuário do DMS + restart
```

Alternar light/dark dentro da VM: `dms ipc call theme toggle` (ou `light` / `dark`).

Ao abrir o console no **VNC** (`vnc://127.0.0.1:5900`, ex.: KRDC) dá pra acompanhar
o boot e o desktop em tempo real; os screenshots ficam em `output/shots/`.

Usuário de teste da VM: `mauro` / `bitcubo` (definido em `disk_config/disk.toml`,
que também embute a chave SSH de teste). **Não existe na instalação real**
(ISO cria usuário via Anaconda; rebase preserva o usuário do Kinoite).

## Instalação (na máquina alvo, que roda Fedora Kinoite)

```bash
sudo bootc switch ghcr.io/mauro-andre/bit-cubo-os:latest
systemctl reboot
```

Preserva `/home` e dados. Rollback: `sudo bootc rollback`.
Detalhes e live USB: `docs/INSTALACAO.md`.

## Licença

Apache-2.0 (herdada do image-template).
