# Bit Cubo OS — Plano de Trabalho

> Documento de handoff para o agente de build. Captura a arquitetura fechada na conversa conceitual
> e o plano de execução faseado. **PWA-first é core, baked na imagem v0.1 — não um add-on pós-instalação.**

---

## 1. Visão & identidade (a alma)

Um OS Linux onde **os apps são o produto e o OS é o encanamento invisível**. A feature definidora:
**PWA de primeira classe** — qualquer site/aba pode virar um app integrado ao sistema (launcher, taskbar,
janela própria, notificações), coexistindo com apps nativos (Flatpak) e um browser normal.

- "Apps abrem de qualquer lugar" (web apps remotos como PWAs) — **não** "o OS abre de qualquer lugar".
- OS robusto, invisível, nativo (arquitetura **B**, não a A "100% web").
- Alma **dev-nativa** (git/GitHub como substrate, explorer+editor fundidos, workspace local/remoto) — **fase posterior, por demanda**.
- Multi-user — posterior. Single-user no MVP.
- Nome: **Bit Cubo OS**. Identidade visual: o cubo branco (já existe no devbox/public).

### O que NÃO é
- Não é ChromiumOS/FydeOS (não suportam o hardware alvo — Meteor Lake; e o shell é deles).
- Não é "100% web" (o shell/compositor são nativos).
- Não é tiling (o usuário não é adepto; usa layout **Stacking/flutuante**).
- Não é Material Design (usuário não é fã; usa a estética **quiet by design** do Noctalia).

---

## 2. Arquitetura (formato final)

```
BASE: Fedora bootc OCI (image-template uBlue) — kernel/Mesa recentes → suporta Arc Meteor Lake
 └─ Umbriel (compositor Wayland, layout STACKING/flutuante, não-tiling)
     └─ Noctalia Shell (bar, launcher, notificações, widgets; tema Bit Cubo; quiet by design)
     └─ Luciole (file manager da família)
     └─ Greeter (login da família)
         └─ Chromium (motor PWA + browser normal)
         │    ├─ PWAs first-class (devbox/PodCubo remotos, outros web apps)
         │    └─ plugin Noctalia bitcubo/pwa (CORE, baked)
         └─ Flatpak nativos (bucket-drive, etc.)
DISTRIBUIÇÃO: OCI no GHCR (bootc) + Flatpak OCI (apps GUI)
ORQUESTRAÇÃO: systemd (user services) + bootc (OTA do OS)
```

Arquitetura **B**: compositor/shell nativos; apps web (PWA) + nativos (Flatpak) como clientes Wayland.
O trabalho autoral = **integração PWA-first** (plugin Noctalia + ponte Chrome) + **plataforma de apps** + **apps**.
O resto (base, compositor, shell, files, login, motor Chromium) é **emprestado**.

---

## 3. Stack concreto (componentes + referências)

| Camada | Componente | Fonte / nota |
|---|---|---|
| Base image | `ublue-os/image-template` | https://github.com/ublue-os/image-template — Containerfile + GitHub Actions → GHCR OCI + cosign |
| Base OS | Fedora bootc (kernel/Mesa recentes) | suporta Intel Arc Meteor Lake (máquina alvo, que já roda Fedora Kinoite) |
| Compositor | **Umbriel** v1.0.0+ | https://github.com/noctalia-dev/umbriel — stacking layout, TOML, IPC, window rules |
| Shell | **Noctalia** (rolling) | https://noctalia.dev — plugins **Luau**, plugin.toml |
| Files | **Luciole** | https://github.com/noctalia-dev/luciole |
| Login | **Greeter** | família Noctalia |
| Motor PWA | **Chromium** | install-as-app, .desktop, app windows, DBus notifications |
| App GUI nativo | **bucket-drive** (Tauri/Flatpak) | https://github.com/mauro-andre/bucket-drive — rclone engine, OCI/GHCR, keyring/portal |
| Web apps remotos | **devbox**, **PodCubo** | ficam remotos, consumidos como PWAs |
| Taskbar (molde) | Unified Taskbar (community) | https://noctalia.dev/plugins/community/unified-taskbar — padrão service+widget |
| Compositor companion | Umbriel Companion | https://noctalia.dev/plugins/official/umbriel-companion |

### Máquinas (REGRA CRÍTICA)
- **Máquina de desenvolvimento (esta, onde o agente roda):** desktop **AMD Ryzen 5 9600X +
  Radeon RX 9070 (Navi 48) + Wi-Fi MT7922**, rodando **Bazzite 45 (Kinoite)**.
  Uso: SOMENTE build/criação do sistema (Containerfile, plugin, Actions, ISO).
  **NUNCA instalar, rebasear ou fazer `bootc switch` aqui.** Ela continua intacta.
- **Máquina alvo (outra máquina, já roda Fedora Kinoite):** laptop **Intel Core Ultra 9 185H +
  Intel Arc (Meteor Lake)** — onde o Bit Cubo OS será instalado (rebase via `bootc switch`,
  preservando dados). Live USB de teste acontece nela.

### Hardware alvo (a instalação)
- **Intel Core Ultra 9 185H + Intel Arc (Meteor Lake, 2024).**
- Requer kernel/Mesa recentes (Fedora base atende).
- **FydeOS/openFyde/ChromiumOS NÃO suportam bem** (reports de black screen/reboot em Core Ultra; amd64 mira Intel HD antigo). Por isso base Fedora normal, não ChromiumOS.
- Wi-Fi 7 (BE200) comum nesses laptops — precisa firmware recente (Fedora atende).

---

## 4. Integração PWA-first (o coração — design concreto)

### 4.1 Princípio
PWA-first = ponte entre o **motor PWA (Chromium)** e o **shell/compositor (Noctalia/Umbriel)**.
Três camadas: motor (pronto), integração padrão (quase grátis), ponte+plugins (trabalho autoral).

### 4.2 APIs reais confirmadas (pesquisa)

**Noctalia plugins (rolling):** diretório + `plugin.toml` + scripts **Luau** (VM isolada, off-thread).
Entries: `[[widget]]`, `[[service]]`, `[[launcher_provider]]`, `[[panel]]`, `[[shortcut]]`, `[[layer]]`.
Funções globais: `update()`, `onClick()`, `onQuery(text)`/`onActivate(id)` (launcher), `onEnable()`/`onExit()`/`onResume()` (service), `onIpc(event,payload)`, `onConfigChanged()`.

`noctalia.*` chave:
- `noctalia.appIconPath(appId, sizePx)` → resolve ícone de desktop-entry/app-id → path. **Resolve ícone PWA.**
- `noctalia.compositor.subscribe({events={"windows","workspaces"}}, cb)` → stream Umbriel (snapshots com `app_id`, title, id, workspace, floating...). `plugin_api 54`.
- `noctalia.compositor.name()` → `"umbriel"`.
- `noctalia.umbriel.action({action="window-focus", window=id}, cb)` → ações Umbriel. `plugin_api 45`.
- `noctalia.runAsync(argv, cb)` / `runStream(cmd, onLine)` → subprocess.
- `noctalia.readFile/readFileAsync/listDir/fileExists/pluginDataDir` → FS + persistência.
- `noctalia.state.get/set` → estado compartilhado entre entries (in-memory).
- `noctalia.http(req, cb)` / `httpStream` → HTTP (ponte local).
- `noctalia.fuzzyScore(pattern, text)` → ranking.
- `noctalia.notify/notifyError`, `noctalia.copyToClipboard`, `noctalia.openPath`.
- `launcher.setResults(query, results)`; results `{id, title, subtitle?, glyph?, icon?, badge?, query?, score?}`.
- `[[launcher_provider]]`: `prefix`, `glyph`, **`include_in_global_search=true`** (responde busca normal!), `debounce_ms`.
- `barWidget.setText/setGlyph/setImage/setTooltip/render(tree)/setVisible`.

**Umbriel IPC:** socket UNIX `UMBRIEL_SOCKET` ou `$XDG_RUNTIME_DIR/umbriel-$WAYLAND_DISPLAY.sock`, JSON-line.
- Queries: `{"cmd":"windows"}`, `{"cmd":"workspaces"}`, `{"cmd":"focused-window"}`, `{"cmd":"outputs"}`.
- Actions: `{"cmd":"action","action":"window-focus","window":"<id>"}`, `window-close`, `window-minimize`, `window-toggle-floating`, `workspace-switch`.
- Event stream: `{"cmd":"subscribe","events":["windows","workspaces"]}` → snapshots completos a cada mudança.
- Window entries: `id`, **`app_id`**, title, pid, geometry, workspace, floating, minimized, visible, focused.
- **Window rules (TOML)** casam `app_id` → placement/appearance/behavior.

**Chromium PWA:**
- Install → `~/.local/share/applications/chrome-<appid>-Default.desktop` + ícones.
- Manifests em `~/.config/chromium/Default/Web Applications/`.
- Janela-app com `app_id` = `chrome-<appid>-Default`; launch `chromium --app-id=<id>`.
- Notificações via DBus `org.freedesktop.Notifications`.
- **Badging NÃO funciona no Linux** (gap → ponte extensão).

### 4.3 O plugin `bitcubo/pwa` (Luau)

```
bitcubo/pwa/
  plugin.toml
  service.luau      # PONTE: registry PWA (FS) + janelas rodando (subscribe Umbriel)
  launcher.luau     # launcher_provider: PWAs na busca global, ícone, launch/focus
  taskbar.luau      # widget: PWAs rodando na bar, ícone/badge, click=focus
  manager.luau      # panel: listar/desinstalar/permissões/offline (fase posterior)
```

**plugin.toml (esboço):**
```toml
id = "bitcubo/pwa"
name = "PWA"
version = "0.1.0"
plugin_api = 54

[[launcher_provider]]
id = "apps"
entry = "launcher.luau"
prefix = "pwa"
glyph = "apps"
include_in_global_search = true

[[service]]
id = "registry"
entry = "service.luau"

[[widget]]
id = "taskbar"
entry = "taskbar.luau"
```

**launcher.luau (esboço):**
```luau
local function registry() return noctalia.state.get("pwa.registry") or {} end

function onQuery(text)
  local results = {}
  for _, app in ipairs(registry()) do
    local score = noctalia.fuzzyScore(text, app.name)
    if text == "" or score then
      table.insert(results, {
        id = app.id, title = app.name, subtitle = app.start_url,
        icon = noctalia.appIconPath(app.desktop_id), score = score or 0,
      })
    end
  end
  launcher.setResults(text, results)
end

function onActivate(id)
  local win = noctalia.state.get("pwa.window." .. id)
  if win then
    noctalia.umbriel.action({ action = "window-focus", window = win })
  else
    noctalia.runAsync({ "chromium", "--app-id=" .. id })
  end
end
```

**service.luau (trecho — track janelas PWA):**
```luau
noctalia.compositor.subscribe({ events = { "windows" } }, function(event, data)
  if event == "windows" then
    for _, w in ipairs(data) do
      local appid = string.match(w.app_id or "", "^chrome%-(.+)%-Default$")
      if appid then noctalia.state.set("pwa.window." .. appid, w.id) end
    end
  elseif event == "reset" then
    -- limpar estado de rodando
  end
end)
-- + no load: ler .desktop + Web Applications manifests → registry → noctalia.state + pluginDataDir
```

**Umbriel window rules (TOML):**
```toml
[[window_rule]]
match_app_id = "chrome-.*-Default"
floating = true
title_bar = true
```

### 4.4 Fluxo de dados
```
Chromium
 ├─ .desktop + manifests ──→ [service: readFile/listDir] ──→ registry (noctalia.state)
 ├─ janela PWA (app_id) ──→ Umbriel ──→ [compositor.subscribe windows] ──→ PWAs rodando
 └─ badge/shortcuts (extensão, fase 2) ──→ [daemon Node/HTTP] ──→ [service] ──→ registry vivo
        ├─→ [launcher_provider] ──→ launcher (busca global, ícone, launch/focus)
        ├─→ [taskbar widget] ──→ bar (ícone/badge, click=focus via umbriel.action)
        └─→ [manager panel] ──→ gerenciar/desinstalar
```

### 4.5 Fases da integração PWA
- **PWA Core (baked na imagem v0.1):** service lê `.desktop`/manifests → registry; launcher_provider (global) + appIconPath; runAsync --app-id launch; compositor.subscribe + umbriel.action taskbar/focus; window rules flutuante; notificações DBus. **Sem extensão.** Já é PWA-first básico.
- **PWA Deep (imagem v0.2+, OTA):** extensão Chrome + native messaging host (**Node/TS**) → badge/shortcuts/file_handlers → service → taskbar badge + launcher shortcuts + manager.
- **PWA Polish (posterior):** permissões UI, link routing (scope→PWA), manager completo.

---

## 5. Plano de execução faseado

> A unidade é a **imagem OCI bootc**. PWA core vai baked na v0.1. "Depois" = nova tag + OTA, não pós-instalação manual.

### Fase 1 — Base image (v0.1)
- Fork `ublue-os/image-template`.
- `Containerfile`: FROM base Fedora bootc recente; bakeia Umbriel + Noctalia + Luciole + Greeter + Chromium + Flatpak + **plugin bitcubo/pwa core** + configs (Umbriel stacking, tema Bit Cubo, window rules PWA).
- GitHub Actions → build → push `ghcr.io/<user>/bitcubo-os:<tag>` + cosign.
- **Entregável:** imagem OCI v0.1 com desktop + PWA core.

### Fase 2 — Desktop config (a cara Bit Cubo)
- Umbriel: layout Stacking em todos os workspaces; window rules PWA; title bars; TOML.
- Noctalia: tema Bit Cubo (cores da casa, cubo), bar com launcher + taskbar PWA + widgets.
- Greeter + Luciole configurados.
- **Entregável:** desktop bonito, simples, flutuante, com a cara Bit Cubo.

### Fase 3 — PWA plugin core (junto com a base, ANTES de instalar)
- Plugin `bitcubo/pwa` (Luau): service registry (FS) + launcher_provider (global) + taskbar widget + window rules.
- Testar: instalar PWA via Chromium → aparece no launcher → lança janela flutuante → taskbar → focus.
- **Entregável:** PWA-first básico funcionando, baked na imagem.

### Fase 4 — Entrega e instalação (na máquina ALVO, nunca nesta)
- Gerar ISO bootável (bootc image builder / osbuild) a partir da imagem — o build acontece aqui ou no Actions.
- **Live USB na máquina alvo (laptop Meteor Lake com Kinoite):** flashar USB, bootar live, testar desktop + PWA **sem tocar no disco**.
- Confirmar: GPU Arc funciona, Wi-Fi funciona, Noctalia/Umbriel bootam, PWA core funciona.
- **Instalar via rebase NA MÁQUINA ALVO** (preserva dados; ela já roda Kinoite):
  `sudo bootc switch ghcr.io/mauro-andre/bit-cubo-os:<tag>` → reboot.
- Alternativa install limpo (na alvo): `sudo bootc install-to-disk /dev/nvme0n1` (wipe).
- **Esta máquina de dev NÃO é tocada** — só builda e publica a imagem/ISO.
- **Entregável:** Bit Cubo OS rodando no laptop alvo, PWA-first de fábrica.

### Fase 5 — PWA deep (v0.2, OTA)
- Extensão Chrome + native messaging host (Node/TS).
- Badge/shortcuts/file_handlers → service → taskbar/launcher/manager.
- Nova tag → `bootc switch` (OTA).
- **Entregável:** PWA-first profundo (badging, shortcuts, file handlers).

### Fase 6 — Apps + plataforma
- devbox/PodCubo como PWAs remotos (já têm HTTPS via PodCubo).
- bucket-drive como Flatpak nativo (já empacotado).
- Plataforma de apps: SDK/manifest/permissões (generalizar padrões do bucket-drive: reconcile, secrets/portal, host-spawn, OCI).
- **Entregável:** conjunto de apps do usuário + plataforma.

### Fase 7 — Alma dev-nativa (por demanda)
- Identidade GitHub central (keyring/Secret Service), por usuário.
- Git-aware FS (repo/branch/status como consciência do sistema).
- Explorer+editor fundidos (Luciole como ponto de partida + devbox).
- Workspace local/remoto seamless (devbox client/server + bucket-drive mount/sync).
- Multi-user.
- **Entregável:** a alma dev-nativa, incremental por demanda real.

---

## 6. Instalação (detalhado)

Modelo **bootc / image-based** (igual filosofia OCI/GHCR do PodCubo/bucket-drive):

> **Separação de máquinas:** esta máquina (desktop Bazzite/Ryzen) é a FÁBRICA — só build/publish.
> A instalação (live USB, rebase, install limpo) acontece **exclusivamente na máquina alvo**
> (laptop Meteor Lake com Fedora Kinoite). Nenhum comando de instalação/rebase roda aqui.

1. **Build (aqui / Actions):** image-template + Actions → `ghcr.io/mauro-andre/bit-cubo-os:<tag>` (OCI, cosign).
2. **Live USB (teste, na alvo):** ISO bootável gerada da imagem → flash USB → boot live no laptop → validar hardware (Arc/Wi-Fi) + desktop + PWA. **Não toca no disco.**
3. **Rebase (recomendado, não-destrutivo, NA ALVO):** a máquina alvo já roda Fedora Kinoite (ostree).
   `sudo bootc switch ghcr.io/mauro-andre/bit-cubo-os:<tag>` → reboot. Transiciona Kinoite → Bit Cubo, **preserva /home e dados**.
4. **Install limpo (alternativa, na alvo):** boot ISO → `sudo bootc install-to-disk /dev/<disk>` (wipe).
5. **Updates (na alvo):** nova tag → `bootc switch` / `bootc upgrade` (OTA). Rollback bootc se falhar.

**Recomendação:** live USB → confirma boot no Meteor Lake → **rebase na máquina alvo** (aproveita Kinoite, preserva dados).

---

## 7. Emprestado vs authorado

**Empresta (pronto):**
- Base Fedora bootc / image-template.
- Umbriel (compositor), Noctalia (shell), Luciole (files), Greeter (login).
- Chromium (motor PWA), Flatpak.
- Framework de plugins Noctalia (Luau), IPC Umbriel, mecanismos padrão (.desktop/app_id/DBus).
- bucket-drive (app GUI), devbox/PodCubo (web apps remotos).

**Authora (o valor):**
- **Plugin Noctalia `bitcubo/pwa`** (Luau): service/launcher/taskbar/manager.
- **Ponte Chrome** (extensão + native messaging Node/TS) — fase 2.
- **Window rules Umbriel** + configs/tema Bit Cubo.
- **Containerfile** da imagem + Actions.
- **Plataforma de apps** (SDK/manifest/permissões).
- **Alma dev-nativa** (git/GitHub substrate, explorer+editor) — posterior.

---

## 8. Decisões pendentes / inputs necessários (do usuário)

1. ~~Usuário GitHub + nome do repo~~ ✅ **Resolvido:** `mauro-andre/bit-cubo-os` → `ghcr.io/mauro-andre/bit-cubo-os`.
2. ~~Rebase vs install limpo~~ ✅ **Resolvido:** **rebase na máquina ALVO** (laptop Meteor Lake com Kinoite).
   **Esta máquina de dev é somente build — nunca instalar/rebasear aqui.**
3. Confirmar **escopo v0.1**: base + desktop Noctalia/Umbriel + PWA core + entrega (imagem/ISO). (Resto incremental.)
4. Nome/identidade visual final (cubo branco, cores da casa — já existem no devbox).
5. Quais PWAs/apps entram já na v0.1 (devbox/PodCubo remotos? bucket-drive Flatpak?).
6. Confirmar hardware exato da máquina alvo (assumido: Core Ultra 9 185H + Arc Meteor Lake, Fedora Kinoite).

---

## 9. Riscos & mitigações

| Risco | Mitigação |
|---|---|
| Meteor Lake não boota (GPU/Wi-Fi) | Base Fedora kernel/Mesa recentes; **live USB antes de instalar**; FydeOS descartado por isso |
| Umbriel jovem (v1.0.0), arestas | Testar live; fallback labwc (Noctalia suporta) se Umbriel instável |
| Badging PWA não funciona no Linux | Ponte extensão Chrome (fase 2); core não depende disso |
| Luau é linguagem nova pro usuário (web dev) | Lua-like, simples; ponte em Node/TS (território dele); começar pelo plugin core pequeno |
| PWA install/launch quirks Chromium | Testar com devbox/PodCubo (HTTPS, manifest próprio); sites estrangeiros têm limites (X-Frame-Options não se aplica a app window) |
| Escopo "fazer tudo" é grande | **MVP-first:** v0.1 = base+desktop+PWA core+install. Resto por demanda/OTA |
| Rebase preserva dados mas pode conflitar | Testar live primeiro; bootc rollback; backup antes do rebase |

---

## 10. Critérios de sucesso do MVP (v0.1)

- [x] Imagem OCI bootc builda via Actions → GHCR (+ cosign; pacote público e linkado ao repo).
- [x] Desktop Noctalia + Umbriel (Stacking/flutuante) com tema Bit Cubo (palette da casa,
      wallpaper 4K com cubo, title bars pastel, GTK/Qt dark via templates).
- [x] PWA aparece no **launcher** (busca global e `/pwa`) com ícone.
      (Validado em VM com janela-app real do Chromium + registry; instalação via UI do
      Chromium na máquina alvo segue como teste de aceitação.)
- [x] PWA lança como **janela flutuante própria** (sem chrome de browser, title bar de app).
- [x] PWA aparece no **taskbar** com ícone; click/Enter foca; notificações chegam (toast dark).
- [x] Greeter Noctalia com sessão Umbriel pinada; login destranca keyring (gnome-keyring-pam).
- [x] Identidade Bit Cubo completa (bit-cubo-kde convertido): greeter da marca (wallpaper
      com cubo no rodapé, palette teal, cursor BitCubo), Plymouth da marca, Papirus teal.
- [x] **Light e dark** de ponta a ponta: palette BitCubo com as duas variantes, wallpapers
      por modo, GTK/Qt/Umbriel seguem via templates + hook; round-trip validado em VM.
- [x] VM de teste no **libvirt/virt-manager** (SPICE + vdagent): console gráfico pro usuário,
      automação via virsh; screenshots + crítica visual nos dois modos.
- [x] Máquina de dev (Bazzite/Ryzen) **intacta** — nenhum rebase/install executado nela.
- [ ] Live USB boota no **laptop alvo** Meteor Lake (GPU Arc + Wi-Fi) — ISO anaconda upstream
      com bug (blob); plano B: live Fedora atomic + `bootc install-to-disk --source-imgref`.
- [ ] Instalação via **rebase na máquina alvo** (Kinoite) preserva dados e boota no Bit Cubo.
- [ ] `bootc upgrade`/rollback funciona (OTA) — mecanismo nativo bootc; validar na alvo.

---

## 11. Referências (pesquisadas)

- image-template: https://github.com/ublue-os/image-template
- Umbriel: https://github.com/noctalia-dev/umbriel · https://noctalia.dev/umbriel · IPC: https://docs.noctalia.dev/umbriel/ipc
- Noctalia: https://noctalia.dev · docs: https://docs.noctalia.dev
  - Plugin dev: https://docs.noctalia.dev/noctalia/plugins/development/
  - Entry scripts: https://docs.noctalia.dev/noctalia/plugins/development/entries/
  - Runtime API: https://docs.noctalia.dev/noctalia/plugins/development/runtime-api/
- Umbriel Companion: https://noctalia.dev/plugins/official/umbriel-companion
- Unified Taskbar (molde): https://noctalia.dev/plugins/community/unified-taskbar
- Luciole: https://github.com/noctalia-dev/luciole
- bucket-drive: https://github.com/mauro-andre/bucket-drive
- ChromiumOS (referência, NÃO base): https://www.chromium.org/chromium-os/
- FydeOS/openFyde (referência, NÃO base — hardware): https://fydeos.io · https://github.com/openFyde
- PWA desktop (Linux caveats, badging): https://progressivewebapps.com/platforms/desktop

---

## 12. Próximo passo imediato (ao trocar pro agente build)

**Fase 1 + 2 + 3 juntas → imagem v0.1:**
1. Fork image-template, criar Containerfile (base Fedora bootc + Umbriel/Noctalia/Luciole/Greeter/Chromium/Flatpak + plugin bitcubo/pwa core + configs).
2. Escrever o plugin `bitcubo/pwa` core (Luau): service + launcher_provider + taskbar + window rules.
3. Configs Umbriel (stacking) + Noctalia (tema Bit Cubo).
4. Actions → GHCR.
5. Gerar ISO → live USB → validar no **laptop alvo** (Meteor Lake).
6. Rebase do Kinoite **na máquina alvo** → Bit Cubo v0.1 rodando, PWA-first de fábrica.
   (Esta máquina de dev: somente build. Nunca instalar aqui.)

**Inputs já resolvidos:** GitHub `mauro-andre/bit-cubo-os`; instalação = rebase na máquina alvo.
**Pendente:** confirmar escopo v0.1 e hardware exato da alvo.

---

*Plano gerado a partir da conversa conceitual. Arquitetura fechada; PWA-first é core baked na v0.1.
Execução requer agente de build (Plan mode não implementa). Contexto da conversa carry-over.*