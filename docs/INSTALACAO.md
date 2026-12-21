# Instalação — Bit Cubo OS na máquina alvo

> **Regra:** a máquina de desenvolvimento (desktop Bazzite/Ryzen) é somente build.
> Tudo abaixo acontece **na máquina alvo** (laptop Intel Core Ultra 9 185H + Arc, Fedora Kinoite).

A imagem é publicada em `ghcr.io/mauro-andre/bit-cubo-os` (OCI bootc, assinada com cosign).

## Caminho recomendado: live USB → rebase (preserva dados)

### 1. Testar live USB (sem tocar no disco)

1. Baixar a ISO mais recente:
   - GitHub → Actions → workflow **"Build disk images"** → artifacts (`anaconda-iso`), ou
   - gerar localmente na máquina de dev: `just build-iso` → `output/bootiso/install.iso`.
2. Flashar num USB (Fedora Media Writer, `dd`, ou Ventoy).
3. Bootar o laptop pelo USB (F12/menu de boot; Secure Boot pode exigir desabilitar
   ou enrolled key — testar).
4. No live: verificar **GPU Arc** (desktop renderiza, sem artifacts), **Wi-Fi**,
   niri + Dux Shell (DMS/suíte Dux), e o fluxo PWA (instalar um site como app → launcher → janela).
5. Se algo falhar no hardware, **não instalar** — reportar e iterar na imagem.

### 2. Rebase do Kinoite (não-destrutivo)

No Fedora Kinoite da alvo, com a imagem já validada:

```bash
# (opcional, recomendado) backup dos dados importantes antes

sudo bootc switch ghcr.io/mauro-andre/bit-cubo-os:latest
systemctl reboot
```

- Transiciona Kinoite → Bit Cubo OS **preservando `/home` e dados**.
- O usuário existente é mantido; a sessão Bit Cubo (niri + Dux Shell) é configurada
  no primeiro login (seed de configs, sem sobrescrever personalizações existentes).
- O deployment anterior (Kinoite) fica no bootloader como rollback.

### 3. Verificação pós-rebase

- [ ] Boot direto na sessão Bit Cubo (Dux Greeter → niri + Dux Shell).
- [ ] GPU/Wi-Fi/som/bluetooth funcionando.
- [ ] Launcher abre (atalho configurado), PWAs aparecem na busca global.
- [ ] Instalar um PWA pelo Chromium → ícone no launcher → janela no niri → taskbar (`bitcuboTasks` na barra) → foco single-instance.
- [ ] Flatpak funcionando (`flatpak remote-add --if-not-exists flathub ...` se necessário).

### 4. Rollback (se algo der errado)

```bash
sudo bootc rollback
systemctl reboot
```

Ou escolher o deployment anterior (Kinoite) no menu do bootloader.

## Updates (OTA)

```bash
sudo bootc upgrade        # puxa a nova imagem publicada
systemctl reboot
```

Tags: `latest` (rolling do canal estável) e `v0.x.y` (versões pinadas).
Cada update mantém o deployment anterior para rollback.

## Instalação limpa (alternativa, wipe)

Só se quiser do zero (apaga o disco):

1. Boot pelo ISO/live USB.
2. Instalador Anaconda guiado, ou via terminal:
   ```bash
   sudo bootc install-to-disk /dev/nvme0n1   # CONFIRMAR o disco antes!
   ```
3. Reboot, criar usuário no primeiro boot.

### Sem ISO própria (plano B)

Qualquer live USB de Fedora atomic (ex.: Kinoite/Silverblue live) serve: bootou o live,
instala direto do registry, sem precisar da nossa ISO:

```bash
sudo bootc install-to-disk --source-imgref ghcr.io/mauro-andre/bit-cubo-os:latest /dev/nvme0n1
```

(O live testa o hardware; a instalação puxa a imagem Bit Cubo do GHCR.)

## Installer próprio da casa (v0.4.0 — em construção)

ISO Anaconda com a marca Bit Cubo (GRUB/Plymouth/produto/sidebar), particionamento
completo (blivet: manual, LVM, btrfs, LUKS), payload opcional embutido (offline).
Caminho novo upstream: osbuild `image-builder` + `generic-iso` (o BIB/anaconda-iso
legado foi deprecado e hit bug de blob no fedora-45).

Peças: `installer/Containerfile`, `installer/iso.yaml`, kickstart pt_BR/br gerado
no build, workflow `build-installer-iso.yml`, receita `just build-installer-iso
[offline]`. Detalhes e checklist de teste: `installer/README.md`.

Quando pronto, o fluxo USB será: gravar o ISO → boot → "Install Bit Cubo OS" →
particionar como quiser → usuário → install → reboot no greeter da marca.

## Assinatura (cosign)

A imagem é assinada. A chave pública está em `cosign.pub` no repo.
Verificação manual (opcional):

```bash
cosign verify --key cosign.pub ghcr.io/mauro-andre/bit-cubo-os:latest
```