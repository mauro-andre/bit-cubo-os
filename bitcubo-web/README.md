# bitcubo-web

Integração do **CEF (Chrome runtime)** com o **Bit Cubo OS**.

O navegador em si — motor, histórico, favoritos, senhas, cookies, downloads,
extensões, configurações, DevTools, permissões e o perfil Chromium nativo — é
todo do CEF. Aqui vive só o que é específico do Bit Cubo OS:

- `host/` — host CEF mínimo em C++ (`bitcubo-web-host`): janelas Wayland nativas,
  barra de URL do Chrome sem abas (modo navegador), janela sem barra (modo app),
  `wayland_app_id` por janela, socket Unix de controle e perfil persistente em
  `~/.local/share/bit-cubo/web/profile`.
- `daemon/` — `bitcubo-webd` (D-Bus `org.bitcubo.Web1`) e CLI `bitcubo-web` em
  Rust: registro próprio de apps web em SQLite, `.desktop`/ícones XDG e
  lançamento/foco de janelas. Histórico/favoritos/senhas continuam no perfil do
  CEF, sem duplicação.
- `docs/` — visão de arquitetura e contrato bilíngue.
- `spike/` — notas e host de exploração que validou o CEF 150 no niri.

## Desenvolvimento local (sem instalar no sistema)

Variáveis de ambiente úteis para testes isolados:

```sh
export XDG_DATA_HOME=/tmp/bitcubo-web-test/data
export XDG_RUNTIME_DIR=/tmp/bitcubo-web-test/run
export BITCUBO_WEB_HOST=/caminho/para/bitcubo-web-host
export BITCUBO_WEB_NO_SANDBOX=1   # apenas em dev/spike
```

Comandos da CLI:

```sh
bitcubo-web open https://example.com
bitcubo-web install https://example.org --name "Example" [--icon arquivo.png]
bitcubo-web install-window bitcubo-web-browser-1 --name "Example"
bitcubo-web apps
bitcubo-web app example
bitcubo-web windows
bitcubo-web watch [--interval-ms 120]   # stream JSON por linha a cada mudança
bitcubo-web uninstall example
```

Cada janela de navegador recebe um `app_id` único (`bitcubo-web-browser-<id>`)
e o host baixa/atualiza o favicon do site via `CefBrowserHost::DownloadImage`
para `$XDG_CACHE_HOME/bit-cubo/web/favicons/` (ou
`BITCUBO_WEB_FAVICON_DIR`). O `bitcuboTasks` usa esse caminho para mostrar o
ícone do site na barra; `install-window` transforma a janela atual em app
instalado reaproveitando o favicon como ícone XDG. `windows --json`/`watch`
incluem `loading` e `progress` (0.0–1.0) vindos de `OnLoadingStateChange` e
`OnLoadingProgressChange` do CEF; o shell usa isso na barra de carregamento
das abas do Bit Cubo Web.

Daemon D-Bus:

```sh
bitcubo-webd
gdbus call --session --dest org.bitcubo.Web --object-path /org/bitcubo/Web \
  --method org.bitcubo.Web1.OpenUrl https://example.com
```

O host CEF precisa ser compilado dentro da árvore do CEF (veja
`host/CMakeLists.txt`); o binário final e os arquivos do CEF (`libcef.so`,
`*.pak`, locales, etc.) ficam juntos no mesmo diretório/`$ORIGIN`.

## Empacotamento no Bit Cubo OS

O `Containerfile` da raiz tem um estágio `bitcubo-web-builder` (Fedora 45) que
baixa o CEF pinado, compila `host/` e `daemon/` e instala na imagem final:

```
/usr/bin/bitcubo-web, /usr/bin/bitcubo-webd
/usr/libexec/bitcubo-web/{bitcubo-web-host,libcef.so,*.pak,locales,...}
```

O `build.sh` ajusta o `chrome-sandbox` como setuid root. Arquivos de integração
em `system_files/`: `bitcubo-web.desktop`, ícone `bitcubo-web.svg`, D-Bus
`org.bitcubo.Web.service`, plugin `bitcuboTasks` (favicon/“Instalar como app”) e
`pwa-list.sh`/`bitcuboPwa` (launcher).

Por padrão o build usa o archive customizado do CEF 150 com codecs
proprietários (H.264/AAC/MP3) e Widevine, publicado no GitHub Releases
(`cef-150.0.26-custom.3`). Para atualizar o motor, gere um novo archive no
mesmo layout de distribuição do CEF e atualize `CEF_URL`/`CEF_SHA256` nos
defaults do `Containerfile`/`build-artifacts.sh`. Detalhes do build e dos
testes em [`docs/CEF_CUSTOM.md`](docs/CEF_CUSTOM.md).
