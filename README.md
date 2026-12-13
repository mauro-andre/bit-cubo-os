# Bit Cubo OS 🧊

Um OS Linux onde **os apps são o produto e o OS é o encanamento invisível**.
A feature definidora: **PWA de primeira classe** — qualquer site vira um app integrado
(launcher, taskbar, janela própria, notificações), coexistindo com apps nativos (Flatpak)
e um browser normal.

**v0.2.1** — identidade Bit Cubo completa (light **e** dark, greeter/Plymouth/cursores
da marca), modos de layout do Umbriel com o companion oficial + OSD, minimize com
rastro em todos os apps, plugin **`bitcubo/pwa`** baked: PWAs na busca global e no
provider `/pwa`, taskbar nativo com pins/minimizados, janelas de app com foco
single-instance. **v0.3.0** — apps da casa (Bazaar, Mission Center, OnlyOffice,
bucket-drive, Zed, Satty, calculadora) + **uupd** com panel de atualizações.
Validado em VM (screenshots em `output/shots/`, fluxo em `docs/DEV.md`).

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
just build-qcow2      # imagem de VM (bootc-image-builder; requer sudo)
just run-vm-qcow2     # sobe a VM (QEMU, browser em localhost:8006)
just build-iso        # ISO bootável (live USB / install)
just lint             # shellcheck
```

### VM de teste com console gráfico (virt-manager) — sem sudo

O qcow2 é gerado pelo workflow **build-disk.yml** (Actions); baixe o artifact
`disk-qcow2` pra `output/qcow2/disk.qcow2`. A VM roda no **libvirt** com SPICE:

```bash
scripts/vm-up.sh      # define + sobe a VM; abra o console no virt-manager
                      # (login: mauro / bitcubo — usuário só de VM)
scripts/vm-ssh.sh     # shell na VM
scripts/vm-shot.sh nome   # screenshot do console → output/shots/nome.png
scripts/vm-type.sh "texto"  # teclas via QMP (automação de GUI)
scripts/vm-down.sh    # desliga
```

No **virt-manager**: conexão QEMU/KVM → domínio `bit-cubo-os` → abrir console.
Clipboard e resolução dinâmica funcionam (spice-vdagent baked).
Trocar light/dark dentro da VM: `noctalia msg theme-mode-set light` (ou dark).

Usuário de teste da VM: `mauro` / `bitcubo` (definido em `disk_config/disk.toml`,
que também embute a chave SSH de teste). **Não existe na instalação real**
(ISO cria usuário via Anaconda; rebase preserva o usuário do Kinoite).

## Instalação (na máquina alvo, que roda Fedora Kinoite)

```bash
sudo bootc switch ghcr.io/mauro-andre/bit-cubo-os:latest
systemctl reboot
```

Preserva `/home` e dados. Rollback: `sudo bootc rollback`.
Detalhes e live USB: `docs/INSTALACAO.md` (em construção).

## Licença

Apache-2.0 (herdada do image-template).