# Arquitetura — bit-cubo-web

## Visão

O Bit Cubo OS trata a web como parte de primeira classe do sistema, sem
depender de PWA como única forma de "instalar" um site. O objetivo é ter um
**runtime de apps web** que:

- mantém um registro central de apps web (nome, URL inicial, ícone, regras);
- mantém histórico, favoritos, permissões, downloads e sessões;
- abre páginas em janelas nativas do compositor, com identidade por site;
- integra-se ao launcher, taskbar e menu de contexto do shell;
- pode rodar em niri + DMS hoje e em qualquer outro Wayland/compositor amanhã;
- pode trocar o motor web (CEF, Chromium externo, WebKitGTK…) sem perder o
  modelo de dados nem a integração com o desktop.

## Princípios

1. **O compositor/shell é opcional na camada de integração.** Nada no núcleo,
   no motor ou no modelo de dados pode depender de niri, DMS, Quickshell, KDE
   ou GNOME. Integrações específicas vivem em adaptadores plugáveis.
2. **O motor web é substituível.** O núcleo não conhece CEF, Chromium ou
   WebKit; ele fala com um contrato de engine ("abrir janela", "navegar",
   "eventos de título/URL/favicon/…").
3. **Janela web é um conceito lógico, não uma coluna do niri.** O núcleo
   guarda `window_id`, `app_id`, `url`, `title`, flags e estado lógico; o
   compositor decide layout, colunas, workspaces e gestos.
4. **Instalar um site é registrar um app web**, não necessariamente criar um
   PWA do Chromium. O PWA instalado pode ser apenas uma das fontes/importadores.
5. **Fallback genérico sempre existe.** Sem DMS/niri, o sistema continua
   funcionando via D-Bus/CLI + arquivos `.desktop`/ícones XDG padrão.
6. **Segurança e dados do usuário ficam no núcleo**, não espalhados por
   plugins de shell.

## Camadas

```
┌──────────────────────────────────────────────────────────────┐
│ Integrações opcionais (por shell/compositor)                 │
│  DMS/Quickshell (launcher, bitcuboTasks, menu "Instalar app")│
│  adaptador niri (foco/regras; opcional)                      │
│  XDG genérico (desktop entries, ícones, default browser)     │
└──────────────────────────┬───────────────────────────────────┘
                           │ D-Bus / CLI / arquivos XDG
┌──────────────────────────▼───────────────────────────────────┐
│ Núcleo: bitcubo-webd  (agnóstico de shell e compositor)      │
│  SQLite: apps, histórico, favoritos, permissões, downloads,  │
│          sessões, metadados de janelas lógicas               │
│  API D-Bus versionada + CLI bitcubo-web                      │
└──────────────────────────┬───────────────────────────────────┘
                           │ contrato de engine (IPC)
┌──────────────────────────▼───────────────────────────────────┐
│ Motores (adaptadores plugáveis)                              │
│  engine-cef (spike atual)  |  engine-chromium (futuro)       │
│  engine-webkitgtk (futuro)                                   │
│  janela nativa / OSR / chrome própria                         │
└──────────────────────────┬───────────────────────────────────┘
                           │ Wayland XDG (ou X11)
┌──────────────────────────▼───────────────────────────────────┐
│ Compositor (niri, Hyprland, Sway, KWin, Mutter, …)           │
└──────────────────────────────────────────────────────────────┘
```

### 1. Núcleo — `bitcubo-webd`

Processo/serviço dono do estado durável. Não cria janelas nem conhece engine.

- Banco SQLite em `~/.local/share/bit-cubo/web/web.sqlite` (ou equivalente XDG).
- **Fonte de verdade dos dados do navegador:** o perfil Chromium do CEF em
  `~/.local/share/bit-cubo/web/profile/Default` (histórico, favoritos, senhas,
  cookies, autofill, sessões, downloads, extensões). O `bitcubo-webd` **não
  duplica** esses dados.
- Entidades principais no SQLite do núcleo:
  - `web_apps`: id/slug, app_id, nome, start_url, ícone, desktop_file, modo de
    exibição, origem (`manual`, `imported-pwa`, …).
  - metadados próprios do Bit Cubo (pinned, regras de janela, estado lógico
    descartável; sem coordenadas do niri).
- API D-Bus (`org.bitcubo.Web1`, versão no nome) + CLI `bitcubo-web`:
  - `OpenURL(url)` (nova janela navegador) e `LaunchApp(app_id)` (modo app,
    single-instance/focus);
  - `InstallApp(url, name)` / `UninstallApp(app_id)` / `ListApps()`;
  - `ListWindows()` (do host CEF);
  - sinais: `AppInstalled`, `WindowOpened`, `WindowChanged`, `WindowClosed`.
- O histórico/favoritos do launcher, se necessário, é consultado via extensão
  empacotada + APIs do Chrome (`chrome.history`/`chrome.bookmarks`), sem ler o
  SQLite do perfil com o browser aberto.

### 2. Motores — `engine-*`

Contrato independente de toolkit/UI:

- criar/fechar janela lógica (`window_id` ↔ superfície nativa);
- navegar, voltar/avançar/recarregar, parar;
- eventos: título, URL, favicon, estado de carregamento, popup/new-window,
  permissão, download, histórico;
- recursos: modo janela normal vs app-mode, chrome própria (barra de URL) ou
  OSR, suporte a mídia/DRM/extensões (declarados como capacidades).

Implementações:

- **`engine-cef`** (spike atual): CEF com Views e/ou OSR; perfil persistente
  compartilhado; múltiplas janelas; avaliação de Wayland/IME/VA-API.
  **Atenção (22/12/2026):** no modo Chrome runtime o CEF embute o produto
  Chrome completo — `chrome://settings`, histórico, favoritos, senhas,
  downloads, extensões (inclusive Chrome Web Store), DevTools, prompts de
  permissão e perfil Chromium completo em `Default/`. Portanto histórico/
  favoritos/senhas/extensões *podem* ficar canônicos no perfil do engine, com
  o `bitcubo-webd` guardando só o registro de apps web, metadados e
  integrações (via extensão empacotada/APIs ou leitura controlada), em vez de
  reimplementar tudo em SQLite próprio. Limitações da build stock a decidir:
  codecs H.264/AAC, Widevine/EME, sign-in/sync Google e diálogos nativos do
  host. Ver `spike/NOTES.md` §6.
- **`engine-chromium`** (futuro): reaproveita o Chromium instalado via
  extensão + native messaging; útil como fallback/interoperabilidade.
- **`engine-webkitgtk`** (futuro): leve, alinhado ao GNOME/WebKitGTK.

### 3. Shell/janela

- Pode ser parte do processo do motor no spike (janela + barra de URL).
- Em arquitetura final, a UI do shell (barra de URL, menus, "Instalar como
  app", gerenciador de histórico/favoritos) é um cliente do núcleo; pode ser
  nativa (GTK/Qt) ou web (renderizada pelo próprio engine).
- Janela de app web em modo app pode ser chrome-less; modo navegador mantém
  barra de URL/voltar/recarregar.

### 4. Integrações com shell/compositor

- **Genérica (sempre presente):**
  - arquivos `.desktop`/ícones XDG para apps instalados e para o handler
    `http/https` (default browser);
  - janelas XDG com `app_id`/título estáveis;
  - CLI + D-Bus para qualquer shell/script.
- **DMS/Quickshell (`bitcubo-web-dms`):**
  - busca de apps web/histórico/favoritos no launcher;
  - `bitcuboTasks`: ícone do site por `app_id`/janela via consulta ao núcleo;
  - menu de contexto da janela: **"Instalar como app"**, "Abrir em nova
    janela web", "Fixar no launcher".
- **Adaptador niri (opcional):**
  - ações de foco/regras/colunas via `niri msg` quando disponível;
  - se ausente, foco genérico via XDG/D-Bus e layout fica por conta do
    compositor.
- **Outros Compositors/Shells:** usam os arquivos XDG + D-Bus/CLI; nenhuma
  funcionalidade essencial depende de adaptador específico.

## Modelo de dados: regra de ouro

O banco do `bitcubo-webd` guarda apenas o registro de **apps web** e metadados
do Bit Cubo. Histórico, favoritos, senhas, cookies, downloads e extensões têm
fonte única no perfil nativo do CEF/Chromium. O núcleo também não guarda
"coluna 3 do workspace 2" como fonte de verdade; se o shell quiser restaurar
layout, isso é estado opcional do adaptador, descartável se o compositor mudar.

## Código no repositório bit-cubo-os

- `bitcubo-web/host/` — host CEF em C++ (`bitcubo-web-host`): janela nativa
  Wayland, modo navegador (toolbar Chrome sem tab strip) vs modo app, `app_id`
  único por janela (`bitcubo-web-browser-<id>`), favicon via `DownloadImage`
  em cache XDG, estado de carga (`OnLoadingStateChange`/
  `OnLoadingProgressChange`, campos `loading`/`progress` no `LIST`), perfil
  XDG, socket Unix de controle (`OPEN`, `LIST`, etc.).
- `bitcubo-web/daemon/` — `bitcubo-webd` (D-Bus `org.bitcubo.Web1`) e CLI
  `bitcubo-web` em Rust: SQLite de `web_apps`, `.desktop`/ícones XDG,
  `install-window` reaproveitando o favicon da janela, IPC com o host e
  `watch` (stream JSON por linha para a barra de loading das abas).
- `system_files/.../bitcubo-tasks/TasksBar.qml` — mapeia `app_id` das janelas
  do niri para o favicon atual via `bitcubo-web windows --json`; menu de
  contexto da janela com “Instalar como app”.
- `bitcubo-web/scripts/build-artifacts.sh` — build na imagem (CEF pinado +
  host C++ + daemon Rust); estágio `bitcubo-web-builder` no `Containerfile`.
- `system_files/usr/share/applications/bitcubo-web.desktop`,
  `system_files/usr/share/dbus-1/services/org.bitcubo.Web.service`,
  `system_files/usr/libexec/bit-cubo/pwa-list.sh` — entrada XDG, ativação
  D-Bus e launcher (Bit Cubo Web + PWAs legados do Chromium).
- `bitcubo-web/spike/` — notas do spike CEF e host `cef-mini` de referência.

## Spike atual: CEF no Fedora 45 + niri

Objetivo do spike não é entregar o browser final, e sim medir:

1. CEF roda nativo em Wayland/niri (Views e/ou OSR), sem XWayland?
2. Múltiplas janelas com perfil compartilhado, título/URL/ícone e popups/OAuth.
3. Como o niri enxerga `app_id`/título e como o `bitcuboTasks` resolve ícone.
4. Mídia/VA-API, clipboard, IME, input, drag-and-drop e acessibilidade.
5. Custo: RAM, tamanho do bundle, tempo de build e ciclo de atualização.
6. Esforço mínimo para barra de URL + modo app + "Instalar como app".

Resultados e decisões do spike ficam registrados em `spike/NOTES.md`.
