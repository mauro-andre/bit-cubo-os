# Desenvolvimento & iteração (máquina de dev)

> Esta máquina é a FÁBRICA. Nada de instalar/rebasear aqui.
> Instalação real: `docs/INSTALACAO.md` (máquina alvo com Kinoite).

## Ciclo de iteração

```
editar repo → git push → Actions build.yml (OCI → GHCR + cosign)
           → build-disk.yml (qcow2/iso) → download do artifact → VM local → screenshots → crítica
```

- `just build` — build local rápido (podman, cache quente) pra validar o Containerfile/build.sh.
- `scripts/run-vm.sh` — VM rootless (KVM, sem sudo), SSH em 127.0.0.1:2222.
- `scripts/vm-software-render.sh` — **só VM**: `WLR_RENDERER_ALLOW_SOFTWARE=1` (VM não tem GPU
  acelerada; wlroots recusa software sem isso). Hardware real não precisa.
- `scripts/vm-autologin.sh` — **só VM**: initial_session do greetd pra subir sessão sem GUI.
  (Alternativa: digitar a senha no greeter via `scripts/vm-type.sh`.)
- `scripts/vm-shot.sh nome` — screenshot da sessão (grim) → `output/shots/nome.png`.
- `scripts/vm-type.sh "texto"` / `--key ret` — teclas via QMP (automação de GUI).
- `scripts/vm-plugin-dev.sh` — sincroniza o plugin pro local dev dir do Noctalia na VM
  (`~/.local/share/noctalia/plugins`, precedência máxima) + restart do shell.
  **`/usr` é read-only em bootc** — iteração de plugin sem rebuild é por aí.
- `scripts/vm-test-pwa.sh` — fluxo PWA end-to-end (janela-app Chromium → registry →
  launcher `/pwa` → taskbar → focus).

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

## Credenciais

- `.env` (gitignored): `GITHUB_USERNAME`, `GITHUB_TOKEN` (PAT: repo, workflow, write:packages).
- Secrets do repo: `SIGNING_SECRET` (cosign key), `GHCR_TOKEN` (fallback de push, não usado
  pelo workflow atual).
- `cosign.key` gitignored; só `cosign.pub` vai pro git.