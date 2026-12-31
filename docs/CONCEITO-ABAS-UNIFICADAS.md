# Conceito: Bit Cubo OS como navegador desktop com abas unificadas

> **Status:** arquivado (31/12/2026). **Direção descartada:** não seguiremos com abas
> unificadas nem com o Bit Cubo Web como chrome do desktop. O Bit Cubo Web permanece um
> app/runtime independente sobre CEF `custom.3`, com abas internas na própria janela; o
> shell continua focado em barra/abas de janelas e apps nativos. Documento mantido como
> registro histórico da visão, trade-offs e experimentos.

## 1. A visão

O Bit Cubo OS não é “um Linux com um navegador instalado”. A aposta é que **navegar na
internet é a atividade principal do computador** — então a navegação deve ser cidadã de
primeira classe no próprio sistema operacional.

Na prática:

- a barra superior é o **chrome de um navegador para o desktop inteiro**;
- **abas** alternam entre apps nativos, web apps instalados e páginas/abas do Bit Cubo Web;
- **pins** funcionam como favoritos/atalhos fixos, com indicador de app aberto;
- sites muito usados (e-mail, mensagens, música…) podem ser instalados como **apps do
  sistema**, com identidade e janela própria;
- extensões Chrome instaladas no Bit Cubo Web fazem parte da experiência do desktop,
  não ficam escondidas só dentro de uma janela de navegador;
- no futuro, o shell pode evoluir sobre o DMS e, se o conceito virar identidade do produto,
  virar um fork controlado do DMS como **Bit Cubo Shell** — sem reescrever do zero em
  Quickshell puro.

O que diferencia isso de ChromeOS/ChromiumOS, macOS e Windows:

- **ChromeOS/ChromiumOS** é browser-centric, mas as abas do navegador vivem dentro da
  janela do Chrome; web apps/PWAs são janelas separadas na shelf. Não existe uma faixa de
  abas do sistema misturando terminal, arquivos, web app e aba de navegador.
- **macOS** tem janelas de apps e abas dentro de cada janela; o Dock não unifica abas.
- **Windows Sets** tentou abas universais entre apps e navegador, mas foi abandonado; o
  Windows 11 tem apenas abas de apps no Alt+Tab (parcial).
- A ideia mais parecida já vista é o experimento **Domicile**, em que um Chromium
  modificado é o próprio compositor Wayland e extensões enxergam o desktop todo como abas
  — porém é experimental e exigiria manter um Chromium modificado (custo de build ainda
  maior que o CEF).

## 2. O que já existe hoje (CEF)

Implementação atual em `bitcuboTabs` (`system_files/etc/xdg/quickshell/dms-plugins/bitcubo-tabs/`):

- barra full-width no topo (`barLengthPercent: 100`, `attachToScreenEdge: true`) com:
  launcher + workspace dots + pins + abas + botão `+` à esquerda/centro, e
  relógio/calendário, updates, tray, notificações, bateria e control center à direita;
- **aba = coluna do workspace atual do niri** (janelas flutuantes ficam fora);
- cada aba mostra favicon/título, ações inline de maximizar/restaurar e fechar ancoradas à
  direita (com espaço reservado; aparecem no hover/aba ativa), menu completo no botão direito;
- fechar aba manda `niri close-window --id <janela atual>`; nunca fecha todas as janelas do
  CEF; `Exit`/atalhos de fechar app fecham somente a janela atual;
- arrastar abas usa `focus-window` + `move-column-to-index`; arrastar pins reordena
  `barPinnedApps`;
- `+` abre `chrome://newtab/` via `bitcubo-web open` e move a coluna para o fim;
- pins com bolinha de app aberto (dentro da célula) e workspace dots discretos;
- abas de apps com notificações ativas mostram badge vermelho com contagem no canto do
  ícone (casamento por `desktopEntry`/`appName`/`StartupWMClass`/ícone) e o menu da aba tem
  “Limpar notificações (N)”;
- `bitcuboTasks` continua instalado como rollback.

Motor atual: `bitcubo-web` (`daemon` Rust + `bitcubo-web-host` C++ em CEF Views/Chrome
runtime) com perfil Chromium persistente em
`~/.local/share/bit-cubo/web/profile` (nunca resetar; histórico, favoritos, senhas,
downloads, extensões e cookies vivem lá). O host CEF cria uma janela nativa por aba
(`app_id` único por janela), controla popups (`OnBeforePopup`/`OnOpenURLFromTab`),
toolbar Chrome no modo navegador e modo app sem toolbar.

### CEF customizado e o custo de build

O CEF usado não é o oficial: `cef-150.0.26-custom.3` usa a mesma base/GN args do
`custom.2`, compilado com `proprietary_codecs=true`, `ffmpeg_branding="Chrome"`,
`dcheck_always_on=false` e Widevine, para garantir H.264/AAC/MP3, Google Meet sem crash
de DCHECK do WebRTC e EME/Widevine. O `custom.3` adiciona o fix do popup de extensão
(`#4350`). O archive pronto é baixado no build da imagem (~15 min); o rebuild do CEF em
si só acontece quando o artefato muda.

Problemas conhecidos:

- **build do CEF é caro** (relatos de ~6h de build completo; incremental depende de
  preservar build tree/cache);
- correções e upgrades podem exigir rebuild recorrente;
- exemplo resolvido no `custom.3`: o popup de action de extensão no Chrome runtime esperava
  **2000 ms** por `new browser info` (`kNewBrowserInfoResponseTimeoutMs`, issue CEF `#4350`),
  porque `ExtensionPopup` do Chrome não tem `CefBrowser` dono e não era reconhecido como
  frame excluído. O fix upstream `19deb21` (10/12/2026) adiciona a exclusão para
  `ViewType::kExtensionPopup` sem browser dono em `IsExcludedFrameHost`. No branch 150 foi
  necessário também o backport mínimo do pré-requisito `40ca896ae`: `GetFrameHost` passa a
  chamar `IsExcludedFrameHost` e `CheckExcludedNewBrowserInfoOnUIThread` aceita
  `browser_info == nullptr` quando `is_excluded`, respondendo na hora com
  `browser_id = -1` (o renderer cria `CefExcludedView`). Medição local com Bitwarden
  2026.11.3 em perfil copiado (browser mode): `custom.2` ~2028–2034 ms com
  `Timeout of new browser info response` a cada abertura; `custom.3` ~128–176 ms (3
  execuções), sem nenhum timeout. Archive `cef-150.0.26-custom.3` publicado e
  `CEF_URL`/`CEF_SHA256` atualizados no `Containerfile` e em `build-artifacts.sh`.

## 3. Conceito de extensões na barra (`bitcuboWebExtensions`)

Nome escolhido: **`bitcuboWebExtensions`** (evita o genérico `bitcuboExtensions`; plugin id
`bitcuboWebExtensions`, pasta `bitcubo-web-extensions`).

Ideia:

- uma tray própria do Bit Cubo Web, separada do `bitcuboTray` (que é SNI/system tray);
- lista as extensões Chrome instaladas no perfil compartilhado do Bit Cubo Web
  (Bitwarden, uBlock etc.) como ícones de ação;
- clicar abre o popup da extensão; botão direito: abrir popup, opções,
  `chrome://extensions`;
- funciona em qualquer aba/janela do Bit Cubo Web, inclusive web apps em app mode, que
  hoje não têm toolbar do Chrome;
- content scripts/autofill das extensões devem atuar em todas as páginas do perfil
  compartilhado;
- se o Bitwarden via extensão funcionar bem em browser mode e app mode, o flatpak do
  Bitwarden desktop pode se tornar desnecessário (validar desbloqueio, autofill, passkeys
  etc. antes).

Ponto crítico: não basta abrir `chrome-extension://.../popup/index.html` numa janela
isolada. O Bitwarden precisa saber qual é a aba/janela ativa para preencher o campo certo
(`chrome.tabs.query({active:true,currentWindow:true})`, `activeTab`). É preciso disparar a
ação no contexto da janela/aba correta ou validar um fallback que funcione.

## 4. O trilema do motor

Hoje o produto quer três coisas que puxam em direções diferentes:

1. **Cada aba do shell = uma janela/coluna**, incluindo abas de navegador e web apps.
2. **Zero rebuild de CEF** / usar o Chromium do sistema.
3. **Extensões Chrome e autofill em qualquer app**, com controle fino de abrir/fechar.

| Caminho | Aba = janela (1) | Sem build CEF (2) | Extensões em qualquer app (3) |
|---|---|---|---|
| CEF customizado atual | total | não (rebuilds recorrentes) | sim, com trabalho na tray em app mode |
| Chromium + bridge “tudo app window” | possível com trabalho | sim | popup em app mode limita |
| Chromium “navegador é um app” | abas internas do navegador não viram abas do shell | sim | mais simples |
| Qt WebEngine / WebKitGTK | parcial (sem UI de navegador; `app_id` único por processo) | sim | não (API mínima; Bitwarden falha) |

## 5. Opções de engine em debate

### A. CEF customizado (atual) + disciplina de build

Manter a experiência atual e tratar o CEF como plataforma: preservar build tree em volume
persistente + `ccache`/`sccache`, fazer patches incrementais (como o `custom.3`, que
reaproveitou a build tree e levou minutos no relink após o primeiro build), aceitar
rebuild completo só em upgrades grandes de CEF/Chromium.

- **Prós:** preserva 100% do controle de janela, popup, `app_id` por janela, app mode sem
  toolbar, perfil unificado, abas unificadas.
- **Contras:** continua sendo fork binário do CEF; segurança/upgrades dependem de nós.

### B. Chromium do sistema — “web apps são abas; navegador é um app”

Chromium 159 do Fedora vira o motor. Apps nativos e web apps em `--app=` viram abas/colunas
chromeless no niri. O navegador propriamente dito é uma janela Chromium normal, com as abas
internas dele; a barra do Bit Cubo OS enxerga essa janela como uma aba “Chromium”.
Extensões/Bitwarden ficam no navegador e nos web apps via content scripts + tray
`bitcuboWebExtensions`.

- **Prós:** zero build CEF; mais simples e robusto; web apps continuam chromeless.
- **Contras:** perde a literalidade “toda aba do Chromium é uma aba do shell” (mais próximo
  de ChromeOS/macOS); browser mode duplica tab strip/toolbar do Chromium com a nossa barra;
  abre/fechar aba interna do Chromium não é 1:1 com aba do niri.

### C. Chromium do sistema + bridge pesada para abas unificadas

Extensão-companheira + native messaging host + CDP/daemon espelham as abas internas do
Chromium na barra do topo e sincronizam abrir/fechar/focar. Seria o mais fiel ao conceito
original sem CEF.

- **Prós:** mantém abas unificadas e zero build CEF.
- **Contras:** complexidade alta; brigar com a UI nativa do Chromium (tab strip duplicado);
  mapear janela niri ↔ target do Chromium; interceptar `window.open`, `Ctrl+T`, `Ctrl+W`,
  `Ctrl+Q`/Exit; popup de extensão em app mode continua limitado; `app_id`/favicon/título
  por janela precisam de adaptador.

### D. Outro conceito: Chromium como compositor (Domicile-like)

Experimental (Domicile, 2026): Chromium modificado vira o compositor Wayland; sites são abas
misturadas com apps nativos (janelas nativas viram DOM). Conceitualmente é a visão levada ao
extremo, mas exige manter Chromium modificado — custo de build/manutenção ainda maior que o
CEF e maturidade inexistente. Serve como inspiração/validação de conceito, não como base.

### E. Responsabilidades separadas

Chromium do sistema para navegar/web apps/extensões e Qt WebEngine apenas para widgets web
embutidos no DMS (se necessário). Zero CEF; duas tecnologias web no sistema; o Bit Cubo Web
fica dependente do Chromium do sistema. O spike do Qt WebEngine 6.140.1 (abaixo) mostrou que
ele **não** serve como motor principal hoje.

## 6. Achados do spike com o Chromium do sistema

Spike feito em 30–31/12/2026 com Chromium **159.0.8154.112** (Fedora 45), perfil temporário
isolado; nenhum teste tocou o perfil CEF real nem `~/.config/chromium`.

| Área | Resultado |
|---|---|
| Codecs | H.264 Baseline/High, AAC-LC, MP3, VP9, AV1, Opus, Vorbis: MSE e `canPlayType` OK |
| MP4 real | H.264+AAC tocou: `readyState 4`, `currentTime 1.56s/2s`, `videoWidth 320`, sem erro |
| Widevine | Perfil novo **não** baixou/provisionou CDM (3 min headless, 15 s GUI): `NotSupportedError`. Com CDM 4.10.3112.0 copiado + hint `WidevineCdm/latest-component-updated-widevine-cdm` apontando para o caminho real: `requestMediaKeySystemAccess` + `createMediaKeys = true` |
| WebRTC/Meet | `getUserMedia` fake (áudio+vídeo) OK; oferta SDP com VP8/VP9/H264/AV1 e Opus/G722/PCMU/PCMA. Chamada Meet real não testada |
| Extensões | Extensão de teste injetou content script em app mode e browser mode; Bitwarden 2026.11.3 carregou em perfil temporário (service worker OK) e em cópia do perfil CEF |
| Popup de extensão | Browser mode: CDP `Extensions.triggerAction` OK, target criado em ~2,3 ms, popup nativo como bolha na própria janela (sem timeout de 2 s) |
| Action em app mode | CDP `Extensions.triggerAction` em janela `--app=` retorna `Browser window does not support extension actions.` |
| Perfil CEF → Chromium | Cópia do perfil CEF 150 abriu no Chromium 159; Bitwarden service worker carregou; histórico preservado (276 URLs / 526 visitas); EME funcionou via hint/CDM existente. Login/autofill real com cofre desbloqueado ainda não validado |
| App mode Wayland | `--app=` chromeless OK; `app_id` derivado pelo Chromium (`chrome-127.0.0.1__form.html-Default`), não único por janela; `--class` ignorado; mesma URL = mesmo `app_id` |
| Browser mode Wayland | Janela `chromium-browser`; toolbar + tab strip próprios duplicam a barra de abas do DMS; abas internas do Chromium não aparecem como abas do shell; DMS mostrou título genérico “Chromium Web Browser” e sem favicon por site |
| Ciclo de vida | Fechar janela app não fechou a janela browser no mesmo processo; processo compartilhado; launch a quente de app window ~417 ms (janela + JS) |
| RAM (indicativo) | PSS Chromium de teste ~332 MB (2 janelas, 3 páginas, extensão mínima) vs CEF atual ~879 MB (1 janela, perfil/estado de extensões diferente) — não é comparação perfeita |
| Build | Chromium do sistema: zero rebuild de CEF; atualização via pacote Fedora |

### Perguntas ainda em aberto no Chromium do sistema

- **Nova aba/janela (`window.open`, `target=_blank`, `+`, `Ctrl+T`/`Ctrl+N`)**: no Chromium
  o padrão pode virar aba interna da mesma janela (uma coluna só no niri); recuperar a
  granularidade exige bridge/extensão/CDP ou mudar o modelo de abas. Ainda não testado a
  fundo.
- **Exit/fechar**: fechar janela via niri fecha só aquela janela (testado em app + browser
  window). Mas o Chromium é um processo compartilhado; “Exit” do menu do browser ou atalhos
  globais de saída podem encerrar todas as janelas. App-mode não tem menu Exit, mas atalhos
  precisam ser validados. Browser window com várias abas internas: fechar a “aba do shell”
  fecharia todas as abas internas, a menos que a bridge feche só a aba ativa.
- **Popup de extensão em app mode**: o Chromium nativo também não suporta action popup em
  `--app=`. A tray `bitcuboWebExtensions` precisaria abrir o popup por conta própria
  (`chrome-extension://...`) ou usar outra estratégia; validar com Bitwarden logado se o
  autofill encontra a aba certa.
- **Widevine**: provisioning explícito necessário; avaliar component updater em uso normal
  GUI, origem/licença do CDM e estratégia para instalações novas (o perfil CEF atual já tem
  o CDM 4.10.3112.0).
- **Integração com DMS/niri**: mapear janela Chromium → URL/título/favicon/notificações;
  decidir UX do browser mode (toolbar/tab strip duplicados) e o que fazer com `app_id`
  compartilhado.

### Achados do spike com Qt WebEngine 6.140.1 (31/12/2026)

Spike em container descartável Fedora 45 (`qt6-qtwebengine 6.140.1`, Qt 6.12.1,
Chromium 140.0.0.0), sem instalar nada no Bit Cubo OS e sem tocar no perfil CEF real.

| Área | Resultado |
|---|---|
| Pacote/build | Instala via RPM (~291 MB instalados); host Qt/Widgets compila; janela Wayland/niri funciona |
| Codecs | H.264/AAC/MP3/VP9/AV1/Opus/Vorbis reportados; MP4 H.264+AAC real tocou **com `ffmpeg-libs` do RPM Fusion** (com `ffmpeg-free` falha) |
| Widevine/EME | `com.widevine.alpha` + `createMediaKeys = true` usando CDM 4.10.3112.0 e `--widevine-path`; stream DRM real não testado |
| WebRTC | Câmera/mic fake OK; SDP VP8/VP9/H264/AV1 + Opus/G722/PCMU/PCMA; Meet real/screen share não testados |
| Extensões / Bitwarden | **Falha decisiva**: Bitwarden instala/carrega, mas `chrome.webNavigation`/`action`/`scripting`/`contextMenus`/`notifications` não existem e `chrome.tabs` só tem `update`; service worker falha (`onCommitted`), popup fica em branco (`getBackgroundPage`), content scripts não injetam |
| API de extensões | Sem Chrome Web Store, sem `triggerAction`/ícone/badge; extensões sobem desabilitadas a cada restart; instalação unpacked funciona, `.zip` falhou em 6.140.1 |
| DevTools/DevMode | CDP remoto funciona (páginas + service worker target); DevTools visual via `setDevToolsPage()` é o Chromium DevTools completo. Host precisa fechar/destacar DevTools antes de sair (sair com DevTools aberto deu segfault) |
| Wayland/janelas | Múltiplas `QWebEngineView`, `window.open` via `createWindow`, `window.close` exige `windowCloseRequested`; **`app_id` é único por processo** (`desktopFileName`), sem API por janela |
| UI nativa / perfil | Sem toolbar/endereço/downloads/histórico/configurações; `chrome://version/history/downloads/settings/flags` dão `ERR_INVALID_URL`; `chrome://extensions` em branco. Perfil Qt é plano (sem `Default/`) e cópia do CEF não é drop-in (Cookies copiados ficaram 0 linhas) |
| Custo | ~357 MB PSS para 3 janelas + extensão mínima (offscreen); toda a UI de navegador teria de ser construída do zero |

**Veredito:** Qt WebEngine 6.140.1 **não é viável como motor principal** enquanto
Bitwarden/extensões forem requisito de primeira classe; pode ser reavaliado no futuro ou
usado apenas como componente isolado. O CEF customizado (`custom.3`) segue como motor atual.

## 7. Panorama: alguém já entrega isso pronto?

Não há shell maduro com exatamente esse conceito. O que existe:

- **Domicile** (experimental, 2026): Chromium modificado como compositor; sites e apps
  nativos como elementos DOM/abas; extensões enxergam o desktop todo como abas. Radical e
  não utilizável como base hoje.
- **ChromeOS/ChromiumOS**: browser-centric, sem abas unificadas no nível do SO.
- **Windows Sets**: tentativa abandonada de abas universais; Windows 11 tem só Alt+Tab com
  abas de alguns apps.
- **KDE/KWin**: ideia de *Exposed Tabs* (navegador expõe abas ao shell) e **BackNav**
  (Alt+Tab ciente de abas de Chrome/Firefox/Konsole/Kate/kitty); não é barra unificada.
- **GNOME**: **Tabby Windows** agrupa janelas do mesmo app como abas estilo navegador; não
  unifica apps + navegador.
- **Navegadores “browser OS”**: Arc/Dia, SigmaOS, Wavebox, Station, Shift, Silo Browser,
  Chord, AwesomeB, cmux — abas/workspaces/web apps dentro do navegador, não o shell do SO.
- **Ecossistema DMS/Dux**: peças adjacentes, não a UX completa:
  - `dms-tabs-launcher` + `tabctl`: extensão + native messaging + D-Bus para listar, ativar
    e fechar abas de navegadores no launcher do DMS (boa referência para a bridge do
    Chromium do sistema);
  - `dms-web-popups`: web apps em popups ao lado da barra via Qt WebEngine;
  - `dms-unified-taskbar`: taskbar unificada por workspace.

Conclusão do panorama: o conceito é diferenciado e, se seguirmos com ele, a construção é
nossa de qualquer forma — a escolha é **qual custo de manutenção** queremos carregar.

## 8. Decisões e próximos passos

Decisões já tomadas:

- nome da futura tray de extensões: **`bitcuboWebExtensions`**;
- perfil CEF atual nunca deve ser resetado; migrações exigem backup;
- atualizações do OS continuam manuais via Bit Cubo System;
- `bitcuboTasks` permanece como rollback do `bitcuboTabs`;
- o conceito de abas unificadas é a identidade do produto, mesmo que a implementação mude.

Ainda **não** decidido: motor (CEF vs Chromium do sistema vs híbrido) e modelo de abas
(unificado total vs “navegador é um app”).

Próximo portão de decisão (se explorarmos Chromium do sistema):

1. **Teste de risco com Bitwarden logado** em cópia do perfil: autofill real em browser
   mode e app mode; abrir popup pela estratégia da tray e ver se preenche a janela certa.
2. **Teste de abas/janela/Exit** no Chromium do sistema: `window.open`, `target=_blank`,
   `+`, `Ctrl+T`, `Ctrl+W`, `Ctrl+Shift+W`, `Ctrl+Q`/Exit; medir o que a bridge precisaria
   interceptar.
3. **Bridge mínima** (extensão-companheira + native messaging + daemon) atrás da API
   `bitcubo-web` atual; estudar `tabctl` como referência.
4. **Widevine/Meet**: provisionamento no seed/migração + uma chamada real do Meet.
5. **Spike de integração DMS**: mapear janela Chromium → título/favicon/URL/notificações e
   decidir a UX do browser mode vs abas do shell.

Se a prioridade for preservar 100% do conceito de abas unificadas com menor risco, o
caminho A (CEF com build cacheado/incremental) continua sendo o mais direto. Se a prioridade
for eliminar o custo recorrente do CEF, o caminho B é o mais pragmático e o C é o mais fiel
(porém o mais caro). Este documento deve ser atualizado quando essa decisão for tomada.
