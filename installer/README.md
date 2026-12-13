# Installer da casa (v0.4.0) — ISO Anaconda com a marca Bit Cubo

Caminho novo upstream: **osbuild `image-builder`** (sucessor do bootc-image-builder,
deprecado) com tipo **`generic-iso`** + Containerfile de installer Anaconda GTK.
Receita base: docs osbuild → Developer Guide → image-builder → Advanced bootc → ISOs.

## Peças

- `Containerfile` — ambiente do installer: Anaconda + deps de ISO, Plymouth da
  casa, produto "Bit Cubo OS" no Anaconda, logo na sidebar, kickstart pt_BR/br
  apontando pro payload bootc (`ARG CONTAINER_NAME` / `SOURCE_PREFIX`).
- `iso.yaml` — label do ISO + entradas GRUB ("Install Bit Cubo OS", fallback
  basic graphics).
- Kickstart gerado no build: `lang pt_BR.UTF-8`, `keyboard br`,
  `timezone America/Sao_Paulo`, `bootc --source-imgref … --target-imgref …`.

## Build local (precisa sudo: image-builder monta filesystems)

```bash
sudo just build-installer-iso            # netinst (payload do GHCR)
sudo just build-installer-iso offline    # payload embutido no ISO
```

## CI

`.github/workflows/build-installer-iso.yml` (ubuntu-24.04, podman privilegiado,
container `ghcr.io/osbuild/image-builder-cli:latest`), artifact `installer-iso`.

## Particionamento

Anaconda GTK = blivet-gui completo: automático (EFI+boot+root btrfs) ou manual
(partições, LVM, btrfs subvolumes, LUKS). `--bootc-default-fs btrfs` casa com o
layout do nosso qcow2.

## Checklist de teste (VM) antes de release

- [ ] ISO boota em VM (UEFI), GRUB da marca, Plymouth Bit Cubo
- [ ] Anaconda sobe graphical com produto "Bit Cubo OS" + sidebar logo
- [ ] Particionamento manual e automático funcionam
- [ ] Install completa (payload registry e containers-storage) e reboot cai no
      greeter da marca
- [ ] Bug conhecido upstream: `systemd-remount-fs.service` em bootc via Anaconda
      (forge atomic-desktops tracker #72 / RHBZ 2332319) — verificar/workaround
- [ ] Secure Boot (shim/kernel Fedora assinados) — validar em hardware real

## Por que não BIB/anaconda-iso

Deprecado upstream; nosso job legado hit bug de blob no fedora-45
(`error reading from file sha256:ca45de…` no org.osbuild.rpm). O qcow2 segue no
BIB até migrarmos tudo pro image-builder.