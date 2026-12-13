# Bit Cubo OS 🧊

Um OS Linux onde **os apps são o produto e o OS é o encanamento invisível**.
A feature definidora: **PWA de primeira classe** — qualquer site vira um app integrado
(launcher, taskbar, janela própria, notificações), coexistindo com apps nativos (Flatpak)
e um browser normal.

- **Base:** Fedora bootc 45 (OCI, imutável, updates OTA + rollback)
- **Compositor:** [Umbriel](https://github.com/noctalia-dev/umbriel) — layout **Stacking** (flutuante, não-tiling)
- **Shell:** [Noctalia](https://noctalia.dev) — quiet by design, tema Bit Cubo
- **Motor PWA:** Chromium + plugin Noctalia **`bitcubo/pwa`** (core, baked na imagem)
- **Distribuição:** `ghcr.io/mauro-andre/bit-cubo-os` (assinada com cosign)

> Plano mestre: [`docs/PLANO.md`](docs/PLANO.md)

## Estrutura (segue [ublue-os/image-template](https://github.com/ublue-os/image-template))

```
Containerfile            # imagem: FROM fedora-bootc:45 + build.sh
build_files/build.sh     # instalação de pacotes/customizações
system_files/            # arquivos copiados pra / na imagem (configs, plugin, units)
disk_config/             # config do bootc-image-builder (qcow2/ISO)
image-template.env       # nome/org/tags da imagem
Justfile                 # receitas: build, rechunk, build-qcow2, run-vm, build-iso...
.github/workflows/       # build.yml (OCI → GHCR + cosign), build-disk.yml (ISO/qcow2)
docs/                    # plano, instalação
```

## Build & teste (máquina de dev — nunca instalar aqui)

```bash
just build            # imagem OCI local (podman)
just build-qcow2      # imagem de VM (bootc-image-builder)
just run-vm-qcow2     # sobe a VM (QEMU, browser em localhost:8006)
just build-iso        # ISO bootável (live USB / install)
just lint             # shellcheck
```

## Instalação (na máquina alvo, que roda Fedora Kinoite)

```bash
sudo bootc switch ghcr.io/mauro-andre/bit-cubo-os:latest
systemctl reboot
```

Preserva `/home` e dados. Rollback: `sudo bootc rollback`.
Detalhes e live USB: `docs/INSTALACAO.md` (em construção).

## Licença

Apache-2.0 (herdada do image-template).