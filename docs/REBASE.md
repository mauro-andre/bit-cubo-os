# Handoff — rebase da máquina real para Bit Cubo OS

> Estado congelado em 22/12/2026, antes do `bootc switch`. A imagem `latest` no GHCR é
> construída/assinada pelo workflow `Build container image` a partir do `main`.
> Este arquivo serve de ponto de retomada depois do reboot (inclusive para o opencode).

## O que já está pronto

- Imagem OCI `ghcr.io/mauro-andre/bit-cubo-os:latest` publicada pelo GitHub Actions:
  Fedora bootc 45 + niri 26.04 + DMS 2.2.1 + suíte Dux, identidade Bit Cubo (Wave center,
  Lucid glass), `bitcuboTasks` (pins + colunas do niri + menu de contexto com ações niri),
  `bitcuboPwa`, `bitcuboSystem`, `bitcuboTerminal` (kitty dark/light). Duplo clique no
  título = maximizar app nativo (`maximize-window-to-edges`); o menu do `bitcuboTasks` separa
  Maximizar app de Maximizar coluna.
- Terminal: kitty + Starship 1.28.1 + `bash-completion`, `fzf`, `zoxide`, `eza`, `bat`,
  `ripgrep`, `fd-find` (sem alterar comandos originais).
- Editor: VSCodium nativo (RPM `codium`, não Flatpak) com temas **Bit Cubo Dark/Light**
  embutidos e seguindo o claro/escuro do DMS via `~/.config/VSCodium/User/settings.json`.
- Codecs completos RPM Fusion (FFmpeg/GStreamer/openh264) + VA-API Intel
  (`libva-intel-media-driver`, `libva-utils`), `firewalld` habilitado, `just`, `btop`.
- Branding do sistema: `Bit Cubo OS 45` (`ID=bitcubo-os`), hostname `bit-cubo-os`,
  issue da marca, fastfetch/neofetch com o cubo, ícones `bit-cubo`.
- Flatpaks de first-boot (`bit-cubo-apps.service`, `--user`): Bazaar, Mission Center,
  Flatseal, bucket-drive, Zed, Satty. OnlyOffice **não** vem na imagem.
- VM de teste validada com imagem final (`5f033ac`): duplo clique rápido, menu, VSCodium,
  temas, codecs, Firewalld, login pelo Dux Greeter.

## Antes do switch (nesta máquina, ainda Kinoite)

```bash
cd ~/dev-projects/bit-cubo-os
git status && git log --oneline -5          # deve estar limpo, no commit publicado
sudo bootc status                            # guardar o deployment atual (rollback)
flatpak list --app --columns=application     # opcional: revisar apps que ficam
```

- Backup do que importa em `~/` e dados pessoais (o rebase preserva `/home` e `/var`,
  mas backup nunca é demais).
- Lembretes do que muda:
  - `/home` e `/var` (Flatpaks, configs de apps) são preservados.
  - RPMs do KDE/Kinoite somem (Dolphin, Konsole, etc.); Flatpaks KDE continuam.
  - Camadas RPM extras do host (ex.: `kvantum`) não são preservadas.
  - O seed do Bit Cubo OS roda no primeiro login e **não sobrescreve** configs existentes
    (`~/.config/niri`, kitty, starship, VSCodium settings, `barPinnedApps` etc.).
  - OnlyOffice só continua se já for Flatpak na máquina (não é bakeado na imagem).

## Rebase

```bash
sudo bootc switch ghcr.io/mauro-andre/bit-cubo-os:latest
systemctl reboot
```

No boot: Dux Greeter (tema Bit Cubo) → login do usuário `mauro`.
Se algo falhar: no bootloader escolher o deployment anterior, ou:
`sudo bootc rollback && systemctl reboot`.

## Checklist pós-rebase

- [ ] `hostnamectl` mostra `Bit Cubo OS 45` e hostname `bit-cubo-os`. Em rebase o
      `/etc/hostname` do Kinoite pode ser preservado (`kinoite`); corrigir com
      `sudo hostnamectl set-hostname bit-cubo-os`.
- [ ] niri + DMS sobem; barra `bitcuboTasks` com pins e colunas; clique direito no ícone
      aberto abre o menu niri.
- [ ] Duplo clique no vazio da faixa de abas do Chromium (janela focada) maximiza a coluna
      com gaps/borda; duplo clique de novo restaura. Em janela desfocada o primeiro duplo
      clique só foca (comportamento do niri/Chromium).
- [ ] Terminal kitty: Starship, cores dark/light, `fzf`/`zoxide`/`eza`/`bat`/`rg`/`fd`;
      `ls`, `cat`, `grep`, `find` continuam originais.
- [ ] VSCodium nativo (`codium`) com tema Bit Cubo Dark/Light acompanhando o modo do DMS.
- [ ] Wi-Fi/rede, som (`pipewire`), bluetooth, GPU/VA-API (`vainfo`), vídeo em sites
      (codecs FFmpeg/GStreamer), `firewalld` ativo.
- [ ] Flatpaks preservados abrem; `bit-cubo-apps.service` instala o que faltar (Bazaar,
      Mission Center, Flatseal, bucket-drive, Zed, Satty).
- [ ] PWA: instalar um site no Chromium → aparece na busca global → abre janela própria.
- [ ] `fastfetch`/`neofetch` com o cubo Bit Cubo.

## Retomada no opencode (pós-rebase)

1. Abrir este repo em `~/dev-projects/bit-cubo-os` (`git status` deve estar limpo).
2. Conferir o checklist acima; se algo falhar, guardar logs (`journalctl -b -u niri`,
   `journalctl --user -u dms`, `bootc status`).
3. Próximos passos possíveis (decidir):
   - remover Zed do first-boot (já temos VSCodium nativo);
   - revisar/limpar Flatpaks antigos do dia a dia;
   - gerar/validar o installer ISO próprio (workflow `build-installer-iso.yml`) se for útil
     para reinstalação/outra máquina;
   - evoluir melhorias de UX (ex.: mais ações niri no menu, layout, boot).
