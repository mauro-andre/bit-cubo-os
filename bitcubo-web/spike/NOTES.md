# Spike CEF — notas da máquina real

Ambiente: Fedora 45, niri 26.04, eDP-1 2880×1800 @ scale 1.75,
CEF **150.0.26+g3457369+chromium-150.0.7871.323** (distribuição standard Linux x64,
22/12/2026), build dos samples dentro de container `fedora:45` (gcc 16, cmake 4.3).

## Resultados até agora

### 1. Wayland nativo: OK

- `cefsimple`/`cefclient` rodaram com `--ozone-platform=wayland` e `--no-sandbox`
  (sandbox SUID não configurado no cache do spike).
- Nenhum XWayland novo foi criado; o niri listou a janela como toplevel normal.
- `cefsimple`: `app_id=""`, título `Example Domain`.
- `cefclient`: `app_id="cef"`, título `Example Domain`.
- GPU process usou `/dev/dri/renderD128` (aceleração ativa).

### 2. Chrome style já dá URL bar sem tab strip (janela única)

`cefclient` no estilo padrão (Chrome runtime / Views) mostrou uma janela com
barra de navegação estilo Chrome: voltar/avançar/recarregar, omnibox com URL,
estrela, perfil e menu — **sem tab strip** na janela única. O menu `File/Tests`
no topo era do sample `cefclient`, não do Chrome runtime.

Isso é o mais próximo até agora do objetivo “manter barra de URL, sem abas”.
Falta validar o que é customizável (tema/identidade Bit Cubo, remover menu do
sample, comportamento com múltiplas janelas/popups) e se o Chrome style é
adequado para o produto ou se vale fazer Views/OSR próprio.

### 3. app_id por janela no Wayland: OK

`CefWindowDelegate::GetLinuxWindowProperties` expõe `cef_linux_window_properties_t`
com `wayland_app_id`, `wm_class_class`, `wm_class_name`, `wm_role_name`.
Patcheando o `cefclient` para retornar `wayland_app_id="bitcubo-test"`, o niri
mostrou:

```
83 'bitcubo-test' 'Example Domain' True
```

O Chromium normal continuou `'chromium-browser'`. Portanto dá para dar
identidade por site/janela no niri e mapear ícone no `bitcuboTasks`/shells
genéricos via `.desktop`/icon theme ou pelo núcleo (`bitcubo-webd`).

### 4. OSR no `cefclient` ainda precisa de investigação

Tentativa com `--use-alloy-style --off-screen-rendering-enabled` logou
`Native-hosted window; Windowless rendering`, mas não apareceu toplevel no
niri com o sample GTK do `cefclient`. Para o produto, OSR deve ser testado
com um host próprio (GTK4/Wayland ou outro) antes de considerar essa via;
Views/Chrome style já funciona nativo.

### 5. Host mínimo (`spike/cef-mini`): browser mode x app mode

Compilado `bitcubo-cef-spike` (C++/Views/Chrome runtime, CEF 150) com dois modos
por janela, no mesmo processo e perfil:

- **Browser mode** (`GetChromeToolbarType = CEF_CTT_NORMAL` + adicionar
  `browser_view->GetChromeToolbar()` ao `CefWindow` depois do browser view
  entrar na janela): janela com toolbar Chrome completa (voltar/avançar/
  recarregar, omnibox, estrela, perfil, menu), **sem tab strip**.
- **App mode** (`GetChromeToolbarType = CEF_CTT_NONE`, sem toolbar): janela
  limpa, só conteúdo, **sem barra de URL e sem abas** — o comportamento de
  “instalar como app” que queremos.
- O detalhe que explica o “primeira vez não apareceu barra de URL”: toolbar
  Chrome só existe se `GetChromeToolbarType` retornar diferente de `NONE` **e**
  o host anexar o `CefView` retornado por `GetChromeToolbar()` manualmente após
  o `OnWindowChanged` (não basta só declarar o tipo).
- `--demo-multi` abriu duas janelas no mesmo processo: niri listou
  `bitcubo-web-browser` (com toolbar) e `bitcubo-web-app` (sem toolbar), cada
  uma com `wayland_app_id` distinto.
- Memória bruta no teste de 2 janelas `example.com`: ~1,07 GB de RSS somado
  em 9 processos do CEF (medir PSS/por janela depois; ainda é bem mais pesado
  que um app nativo).
- O `cef-mini` não tem menu bar; a toolbar é a do Chrome runtime do CEF.

### 6. Descoberta importante (22/12/2026): Chrome runtime ≈ Chrome/Chromium completo

Correção das suposições anteriores: o `bitcubo-cef-spike` está no **Chrome
runtime / Chrome style**, e esse runtime embute o **produto Chrome** (UI
Views + WebUI + serviços `chrome/browser`), não apenas o motor `content/`.
Quase tudo que existe no Chromium está disponível nativamente, sem
reimplementar UI. Testado na máquina real (perfil de probe + CDP
`--remote-debugging-port=9333`):

- **Páginas WebUI completas**: `chrome://settings` (todas as seções: Você e o
  Google, Preenchimento automático e senhas, Privacidade e segurança,
  Desempenho, Inovações de IA, Aparência, Mecanismo de pesquisa, Navegador
  padrão, Inicialização, Idiomas, Downloads, Acessibilidade, Sistema,
  Redefinir configurações, Extensões, Sobre o Chromium), `chrome://history`,
  `chrome://bookmarks`, `chrome://downloads`, `chrome://extensions`,
  `chrome://password-manager/passwords`, `chrome://components`,
  `chrome://gpu`, `chrome://flags`, `chrome://inspect`, `chrome://newtab`,
  `chrome://policy`, `chrome://accessibility`, `chrome://print`,
  `chrome://signin-internals`, `chrome://sync-internals`,
  `chrome://media-internals`, `chrome://device-log`. (`chrome://web-apps` dá
  `ERR_INVALID_URL`; `chrome://apps` ainda existe.)
- **Configurações e preferências**: `window.chrome.settingsPrivate`
  (`getAllPrefs`/`getPref`/`setPref`) e `languageSettingsPrivate` funcionam.
  Teste: `setPref("spellcheck.dictionaries", ["en-US","pt-BR"])` retornou true
  e o CEF baixou sozinho `Dictionaries/pt-BR-3-0.bdic` (3,9 MB) além de
  `en-US-10-1.bdic`. O tema/aparência, busca, downloads, etc. são as próprias
  telas do Chrome.
- **Bilíngue**: com `LANGUAGE=pt_BR LANG=pt_BR.UTF-8`, o `chrome://settings`
  abriu como “Configurações” com todo o menu em português,
  `navigator.language=pt-BR`, `locales/pt-BR.pak` presente; perfil novo já
  selecionou dicionário `pt-BR`.
- **Histórico/favoritos**: `chrome://history` renderiza as visitas;
  `Default/History` grava normalmente. `chrome://bookmarks` renderiza;
  `chrome.bookmarks.create` (via extensão) criou favorito visível na UI e
  persistiu em `Default/Bookmarks` depois de reiniciar.
- **Perfil completo do Chromium** em `root_cache_path/Default/`: `History`,
  `Bookmarks`, `Cookies` (encriptado com `v10`/OS crypt via portal; aqui
  `os_crypt.portal.prev_init_success=true`), `Login Data`, `Web Data`,
  `Local Storage`, `Session Storage`, `IndexedDB`, `Service Worker`,
  `Sessions`, `Favicons`, `Preferences`, `Secure Preferences`, `Extensions`,
  `Dictionaries`, etc. Cookies (`document.cookie`), `localStorage`, favoritos
  e extensões persistiram após encerrar e reabrir o processo.
- **Gerenciador de senhas**: página completa (senhas, Checkup, configurações
  de “oferecer salvar senhas/passkeys”, etc.) e `Login Data` presente. Fluxo
  real de salvar senha/autofill ainda não exercitado.
- **Downloads**: baixou um blob automaticamente para `~/Downloads`, apareceu
  em `chrome://downloads` e em `chrome.downloads.search`; UI nativa funciona.
  Caminho/nome personalizado depois via `CefDownloadHandler`/prefs.
- **Extensões**: `--load-extension=/dir` carrega extensão unpacked (content
  script injetado, service worker rodando; APIs `chrome.storage`, `tabs`,
  `history`, `bookmarks`, `cookies`, `downloads`, `management`, `sessions`
  funcionam). A **Chrome Web Store funciona apesar do banner “Switch to
  Chrome”**: clicar em “Add to Chrome” abriu o diálogo nativo “Add uBlock
  Origin Lite?”; ao aceitar, o uBOL foi instalado em
  `Default/Extensions/ddkjia...`, service worker rodou e persistiu após
  reiniciar. Developer mode do `chrome://extensions` aparece como “managed by
  your administrator” (desligado), mas o install via Web Store e
  `--load-extension` funcionam. `navigator.userAgentData.brands` traz só
  `Chromium 150` (sem marca Google Chrome).
- **DevTools/CDP**: o usuário abriu o DevTools visual na janela de exploração
  (prefs `devtools.last_open_timestamp`, frontend `devtools://devtools/bundled`);
  `--remote-debugging-port` expõe `/json/list` e CDP completo (usamos para
  navegar/avaliar JS, settingsPrivate, service workers, cookies etc.).
- **Permissões**: prompt nativo do Chrome apareceu para notificações
  (“example.com wants to Show notifications / Block / Allow”); geolocalização
  ficou aguardando o prompt. A UI de permissões do Chrome runtime funciona.
- **Component updater**: baixou 21 componentes, incluindo **Widevine CDM
  4.10.3112.0** (`WidevineCdm/4.10.3112.0/_platform_specific/linux_x64/libwidevinecdm.so`,
  ~22 MB) e dicionários. `chrome://components` lista todos.

**Limitações reais encontradas (stock CEF 150 Linux x64):**

- **Codecs proprietários ausentes**: `MediaSource.isTypeSupported` deu
  `H.264 = false`, `AAC = false`; `VP9 = true`, `AV1 = true`, `Opus = true`.
  Vídeo/áudio H.264/AAC (comum em muitos sites) não toca; precisa de build
  customizado do CEF com `proprietary_codecs`/`ffmpeg_branding` ou outra
  estratégia.
  - **Comparação com o Chromium nativo (22/12/2026)**: Fedora Chromium
    159.0.8154.107 tem `H.264 = true` (inclui High), `AAC = true`,
    `VP9/AV1/Opus/Vorbis = true`; um MP4 H.264+AAC gerado com ffmpeg tocou de
    verdade (readyState 4, currentTime avançando, sem erro). Portanto o
    problema de H.264/AAC é específico da build stock do CEF, não do
    Chromium do sistema. Widevine/EME também deu `NotSupportedError` no teste
    rápido com perfil temporário do Chromium, mas esse perfil não tinha CDM
    baixado — precisa de teste limpo antes de concluir.
- **Widevine/EME não registrado**: apesar do componente baixado,
  `requestMediaKeySystemAccess("com.widevine.alpha", ...)` retorna
  `NotSupportedError` em todas as configurações e `chrome://media-internals`
  mostra lista de CDMs registrados vazia. Investigar build/flags do CEF.
- **Sign-in/Sync do Chrome desabilitado**: `signin.allowed=false`; Settings
  mostra “Sync is disabled by your administrator”; sync-internals “Not signed
  in”. Sem sync de conta Google no CEF; login Google em sites web ainda não
  testado.
- **Diálogos nativos do host**: `<input type=file>` no `cef-mini` não abriu
  seletor de arquivo (mini não implementa `CefDialogHandler`). File
  picker/imprimir podem precisar de handlers do host; log teve erros de CUPS
  em `chrome://print` e linhas `stack smashing detected` de subprocessos a
  investigar.
- **Janelas internas do Chrome runtime**: o diálogo de instalação de extensão
  e a janela “New Tab - Chromium” que ele abriu foram criados fora do nosso
  `MiniWindowDelegate` (app_id vazio / `chromium-browser`). Nosso `app_id` por
  site vale para as janelas que criamos; integração de produto precisa lidar
  com janelas internas/popups do Chrome runtime.
- **Dados compartilhados com o Chromium do sistema**: o perfil CEF tem layout
  Chromium completo, mas continua valendo o alerta de não compartilhar o mesmo
  diretório ao vivo entre CEF 150 e Chromium 159 (locks, versão/schema). A
  diferença é que agora o CEF já tem histórico/favoritos/senhas/extensões
  próprios prontos, sem precisar recriar essa camada.

## Pontos a validar no restante do spike

- [ ] Tema/branding Bit Cubo na toolbar Chrome style; atalhos e menus;
      validar se o Chrome toolbar é suficiente ou se vale Views próprio.
- [x] Múltiplas janelas no mesmo processo com `wayland_app_id` distinto e
      modo browser/app independentes.
- [ ] Ícone/título por site no `bitcuboTasks` (mapear app_id → favicon/cache
      ou `.desktop` gerado) e popups/OAuth (`window.open`); tratar janelas
      internas do Chrome runtime.
- [x] Perfil persistente (cookies/localStorage/favoritos/extensões). Sessão/
      restauração e downloads: downloads OK; sessão/restauração a validar.
- [ ] Mídia: VP9/AV1/Opus OK; H.264/AAC ausentes e Widevine não registrado na
      build stock — avaliar build CEF custom ou fallback; VA-API, áudio,
      clipboard, drag-and-drop, IME/Fcitx5, acessibilidade.
- [ ] Diálogos/arquivos, impressão, permissões de câmera/mic, passkeys e
      fluxo completo de salvar senha/autofill.
- [ ] Integração com `bitcubo-webd`: extensão empacotada + native messaging
      (ou APIs) para histórico/favoritos/cookies/apps; fallback XDG/DMS/niri.
- [ ] Custo: RAM por janela/PSS, tamanho do bundle (`libcef.so` Release ~1,4 GB
      no standard; medir minimal/strip/compressão para Flatpak/bootc),
      tempo de build e atualização de CVE.
- [ ] Sandbox (`chrome-sandbox` SUID vs user namespaces), D-Bus/portais.
- [ ] Núcleo `bitcubo-webd`/D-Bus + adaptadores DMS/niri; CLI e fallback XDG.
