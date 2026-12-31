# Bit Cubo — identidade visual e design system

> **Status:** em implementação (PoC/Barra v0.2, 31/12/2026); `bitcubo-ui` já tem tokens
> gerados e primeiros componentes. Decisões validadas no PoC estão marcadas na seção 10.
> Documento de referência para o Bit Cubo Shell, Bit Cubo Greeter, Bit Cubo Files,
> Bit Cubo Calendar, Bit Cubo Edit e demais apps da suíte. Complementa
> [`BITCUBO-SHELL.md`](BITCUBO-SHELL.md).

## 1. Direção

O Bit Cubo deve ter identidade própria: **calmo, preciso e luminoso**.

- **Calmo** — superfícies limpas, pouca decoração, conteúdo em primeiro lugar, uma ação
  primária clara por tela.
- **Preciso** — grid de pixels, raios e insets consistentes, tipografia firme, alinhamento
  correto em escala fracionária (1×, 1.75×, 2×).
- **Luminoso** — vidro Lucid com propósito (profundidade em camadas flutuantes), paleta
  teal/navy/dourado da marca e o motivo do cubo/onda como assinatura discreta.

Referências de inspiração — **não de cópia**:

- **Cutefish:** contenção, design rules rígidas, grid de pixels, papéis de cor, métricas
  únicas de menus/linhas/cartões, cartões e listas calmos.
- **LordOS:** clareza, tema como contrato de tokens com os apps, controles simples e
  legíveis, continuidade visual entre desktop, apps e greeter.
- **DMS:** qualidade e ritmo das animações (nosso padrão de motion), sem o visual
  “Material do Google” como identidade final.

O que **não** queremos:

- apenas re-skinar o DMS Material 3;
- copiar o macOS/Cutefish ou o humor/mascote do LordOS;
- vidro em excesso ou animação em tudo;
- misturar famílias de ícones, tamanhos e cores hardcoded por app.

## 2. Fundamentos

### 2.1 Paleta e papéis de cor

A paleta base vem do tema BitCubo atual (`system_files/usr/share/bit-cubo/themes/BitCubo.json`).
Apps e componentes usam **papéis**, nunca RGB/hex direto.

| Papel | Dark | Light | Uso |
|---|---|---|---|
| `bg.base` | `#060c11` | `#ffffff` | Fundo raiz |
| `bg.low` | `#0d1620` | `#f5f8fa` | Áreas rebaixadas / sidebar |
| `bg.surface` | `#14212e` | `#eef3f7` | Superfície padrão |
| `bg.high` | `#1a2b3d` | `#e4ebf1` | Cartões/hover forte |
| `bg.highest` | `#24384c` | `#d8e3ec` | Estados pressionados/seleção neutra |
| `text.primary` | `#d7e3ec` | `#1b3a57` | Texto principal |
| `text.secondary` | `#8fa6b8` | `#5b7285` | Texto de apoio/legendas |
| `accent` | `#1ecdbc` | `#23bdbc` | Acento principal (teal), foco, seleção |
| `accent.on` | `#060c11` | `#060c11` | Texto/ícone sobre acento |
| `accent.container` | `#12413d` | `#b9f1ec` | Fundo suave de seleção/realce |
| `gold` | `#e0a82e` | `#8a6d1f` | Destaque pontual (alertas de atenção, badges, detalhes) |
| `error` | `#d64545` | `#b91c1c` | Erro/destrutivo |
| `warning` | `#e0a82e` | `#8a6d1f` | Aviso |
| `success` | `#21db97` | `#178055` | Sucesso |
| `info` | `#1ecdbc` | `#168f86` | Informação |
| `outline` | `#263646` | `#ccd6e0` | Bordas de controles/cartões |
| `separator` | `#1b2937` | `#dfe7ee` | Divisores/hairstlines |
| `focusRing` | `accent` | `accent` | Foco de teclado (sempre visível) |
| `scrim` | `rgba(0,0,0,0.55)` | `rgba(6,12,17,0.35)` | Fundo de diálogos/modais |

Regras:

- **Um acento principal** (teal); dourado é secundário e pontual, nunca compete com o teal
  em botões primários.
- Ações destrutivas usam `error`; não usar vermelho decorativo.
- Texto sobre superfícies de vidro deve manter contraste AA; legibilidade vence estética.
- Wallpaper pode gerar variações de tema (matugen-like) no futuro, mas o tema Bit Cubo
  padrão é a identidade canônica.

### 2.2 Tipografia

Proposta:

- **UI:** `Inter` (com fallback `Noto Sans` / `Cantarell`). Validar empacotamento e licença
  (OFL) na imagem; hoje o OS já tem Noto Sans e Cantarell.
- **Mono:** `JetBrains Mono` (já presente) para terminal, código, logs e caminhos.

Escala (px lógicos / line-height / peso):

| Token | Tamanho / linha | Peso | Uso |
|---|---|---|---|
| `display` | 28 / 34 | 600 | Título de greeter/lock, telas vazias |
| `title` | 20 / 26 | 600 | Título de página/janela |
| `subtitle` | 16 / 22 | 500 | Seções, cabeçalhos de cartão |
| `body` | 14 / 20 | 400 | Texto padrão |
| `bodyStrong` | 14 / 20 | 500–600 | Botões, labels, itens ativos |
| `compact` | 13 / 18 | 400 | Listas densas, abas, metadados |
| `caption` | 11 / 14 | 500 | Legendas, badges, ajuda |
| `mono` | 13 / 20 | 400 | Código/terminal |

Regras: no máximo dois pesos por bloco; elipse nunca altera altura da linha; títulos longos
quebram linha em cartões/diálogos (não em abas).

### 2.3 Grid, espaçamento e raios

- **Grid base:** 4 px. Espaçamentos: `2, 4, 8, 12, 16, 20, 24, 32, 40, 48`.
- **Raios:**
  - janelas e menus/flutuantes: `14`;
  - cartões: `12`;
  - botões/controles: `10`;
  - campos/inputs: `8`;
  - pills/chips arredondados: `altura/2`.
- **Curvas:** usar arcos circulares em controles pequenos; para cartões grandes/janelas,
  avaliar curvas contínuas (superellipse/squircle) via `Shape`/shader — não obrigatório no
  MVP, avaliar custo visual/performance no PoC.
- **Pixels:** bordas, separadores e hairlines em pixels físicos inteiros, inclusive em
  escala fracionária; texto alinhado em pixel físico; ícones com tamanho inteiro.
- **Concentricidade:** elemento interno a um cartão mantém o mesmo inset em todos os lados
  e raio `raio_externo − inset`.

### 2.4 Alturas e métricas padrão

| Elemento | Métrica |
|---|---|
| Linha de lista/configuração | 44 (52 com slider/controle alto, 56 com duas linhas) |
| Botão / campo | 36–40 de altura |
| Ícone | 16 / 20 / 24 (contextual) |
| Cartão | padding horizontal 16, vertical 12; cartões separados por 12 |
| Seção | label a 8 do cartão, alinhada ao padding horizontal |
| Diálogo | padding 16; blocos separados por 16; botões do rodapé com gap 8; primário à direita, destrutivo/extra à esquerda |
| Menu | linha 26, separador 12, margem 5 em todos os lados, texto a 17, largura mínima 168 |
| Popup/painel | margem 6 da barra e da borda da tela; raio concêntrico ao elemento que o abriu |
| Barra superior | 40 lógicos (proposta; ajustar no PoC com a barra atual) |
| Aba/célula | 30–34 de altura; ícone 16–18; título compacto |

Menus, popups e painéis compartilham as mesmas métricas; não criar variações por tela.

## 3. Movimento

O DMS é a régua de qualidade: animações rápidas, fluidas, com origem/destino claros e sem
“firula”. No Bit Cubo, movimento é **token do design system**, não código ad hoc.

### 3.1 Durações

| Token | Duração | Uso |
|---|---|---|
| `instant` | 0 ms | Reduzir movimento / estados imediatos |
| `fast` | 100 ms | Hover, foco, press |
| `base` | 160 ms | Chips, toggles, seleção de aba |
| `medium` | 220 ms | Popovers, menus, tooltips, OSD |
| `slow` | 300 ms | Painéis, sheets, transição de layout/aba |
| `emphasized` | 420 ms | Transições de tela, crossfade de tema/wallpaper |

### 3.2 Curvas

- `standard`: entrada/saída equilibrada (para a maioria dos estados);
- `decelerate`: entrada de painéis/popovers (chega rápido, assenta devagar);
- `accelerate`: saída (sai rápido, sem chamar atenção);
- `emphasized`: transições maiores (painéis/abas) com leve overshoot apenas se físico
  (drag/reorder); sem bounce decorativo;
- usar curvas em Bézier equivalentes às do DMS; evitar linear em movimento visível.

### 3.3 Coreografia

- Popover/menu cresce/desliza **do elemento que o abriu**; fechar é mais rápido que abrir.
- Reordenar abas/pins: o item segue o ponteiro, os demais deslizam para abrir espaço;
  soltar anima para o slot final.
- Troca de aba/workspace: crossfade/slide curto; nunca animar conteúdo dentro da aba além
  do necessário.
- Tema claro/escuro e wallpaper: crossfade (`emphasized`) sem piscar.
- `reduceMotion`: durações `instant`/fade curto; nenhuma animação essencial para entender
  estado.
- Animações não podem bloquear clique/teclado nem causar jank; medir em 60/120 Hz.

## 4. Vidro, profundidade e superfícies

Vidro é **profundidade**, não decoração. Só camadas flutuantes usam blur de fundo:

| Nível | Uso | Opacidade base | Blur |
|---|---|---|---|
| `solid` | Apps, conteúdo, cartões internos | 100% | não |
| `tinted` | Painéis encaixados, sidebar | 85–95% | não |
| `glass` | Barra, dock, popovers, menus, notificações, OSD | barra ~0.22; popups ~0.35 | sim |
| `glassForeground` | Cards internos sobre vidro (popups/diálogos) | ~0.70 | herdado do pai |
| `glassStrong` | Cartão do greeter/lock | ~0.55–0.70 | sim |

- Blur real via `ext-background-effect-v1` do niri (Lucid: blur ~56 px, borda ~0.35,
  outline ~0.12); tokens próprios no shell, não valores soltos por widget. A intensidade
  é um ajuste do usuário em Configurações > Aparência (16–160 px; padrão 56 px), gravada
  em `appearance.blurStrength` e traduzida para o bloco global `blur { passes 3; offset }`
  do niri (mesma conversão do DMS), aplicada ao vivo.
- Superfícies de vidro sempre têm desfoque leve correspondente à sua transparência: a
  barra e seus popups usam layer-rule do niri; painéis/cartões em overlay (control center,
  settings, launcher, central de notificações e toasts) declaram a região de blur
  arredondada no próprio cartão via `BackgroundEffect.blurRegion`, então só o cartão
  desfoca o fundo (o resto do overlay fica nítido/escurecido conforme o caso).
- Sem suporte ao protocolo: cair para superfície tingida/translúcida sem blur; layout e
  contraste continuam corretos.
- Nunca colocar texto pequeno sobre vidro sem contraste suficiente; apps não aplicam blur
  atrás do próprio conteúdo.
- Sombras discretas e consistentes (elevação baixa); evitar “glow” decorativo.
- **Scrim só em modais**: o escurecimento de fundo (`scrim`) é reservado para modais
  como o launcher/diálogos. Painéis passivos/glanceáveis (central de notificações, toasts,
  menus de contexto, popovers) não escurecem a tela; apenas fecham com Esc/clique fora.

## 5. Ícones

### 5.1 Decisão de base

- **Base do MVP: Fluent UI System Icons (MIT)** para todo o conjunto de UI do Bit Cubo
  Shell (barra, launcher, control center, settings, notificações, lock/greeter). Tem
  catálogo completo de sistema/status, pares **Regular** e **Filled** (estado normal ×
  ativo/selecionado) e combina com o visual calmo de Cutefish/LordOS sem a cara de
  Material/Google.
- **Não misturar** Lucide, Material Symbols, Papirus e Fluent na mesma interface. O DMS
  atual continua com Material Symbols nos plugins legados; o Bit Cubo Shell usa apenas
  Fluent/Bit Cubo Icons.
- **Bit Cubo Icons** (evolução própria): símbolos da marca e do produto (cubo, workspace,
  Bucket Drive/sync/offline, tipos de arquivo/pasta, badges do Files) em `bitcubo-ui/icons/`,
  versionados e themeáveis pelos mesmos tokens. Pode substituir/complementar Fluent onde
  houver identidade nossa; não precisa reimplementar todo o catálogo de sistema.
- **Continuidade com o DMS:** onde o DMS usa um símbolo consagrado, escolher o glifo
  Fluent de **silhueta mais próxima** (sem misturar bibliotecas) para o usuário reconhecer
  a ação. Mapeamentos iniciais: `apps` (grade 3×3 de pontos) → Fluent **Grid Dots**;
  `view_column`/`width_normal` (janela com 3 colunas) → **Layout Column Three** /
  **Column Triple**; `open_in_full` (seta diagonal com cantos) → **Arrow Maximize**;
  `fullscreen` → **Full Screen Maximize**; `close` → **Dismiss**; `push_pin` → **Pin**.
  Novos ícones devem seguir essa régua (comparar com o equivalente do DMS antes de adotar).
- Licença/atribuição: incluir o texto MIT do Fluent no pacote de ícones; manter catálogo
  de nomes/procedência e permitir gerar apenas o subconjunto usado.

### 5.2 Nomes semânticos e escopo

O QML usa nomes **semânticos do Bit Cubo** (não nomes da biblioteca); `BitIcon` resolve
para o SVG Regular/Filled do catálogo:

```
net.wifi / net.wifi.off / net.wifi.low|medium|high
net.ethernet / net.vpn / net.hotspot / net.airplane
net.bluetooth / net.bluetooth.off / net.bluetooth.searching / net.bluetooth.connected
audio.output / audio.input / audio.mute / audio.volume.low|high
display.brightness.low|high / display.monitor
input.keyboard / input.mouse / input.touchpad
power.battery.0…100 / power.battery.charging
power.reboot / power.shutdown / power.lock
system.settings / system.update / system.about
theme.dark / theme.light
notify.bell / notify.dnd
privacy.shield / accessibility / locale / clock / calendar / files / search / apps
bucket_drive / bucket_drive.syncing / bucket_drive.offline
```

Catálogo inicial curado (~80–120 ícones realmente usados pelo shell/Settings); expandir
sob demanda. Categorias de Settings cobertas: Rede, Bluetooth, Aparência, Áudio,
Teclado/Mouse, Energia, Notificações, Privacidade, Atualizações, Sistema,
Acessibilidade, Idioma/Região, Apps, Arquivos/Bucket Drive.

### 5.3 Construção, estados e uso

- Grade 24 px; traço arredondado 1.5–2 px lógicos no Regular; Filled para ativo/
  selecionado; alinhamento óptico e pixel-snapped em 1×/1.75×/2×.
- Tamanhos: `16` (barra/status compacto), `20` (listas/configurações), `24`
  (cabeçalhos/ações); 32/48 apenas em contextos maiores.
- Cor sempre por papel do tema (`text.primary`, `text.secondary`, `accent`, `error`,
  `gold`); estado nunca só por cor: usar variante (`off`, `searching`, `charging`…),
  preenchido, badge ou indicador adicional.
- Status na barra/control center: ícones monocromáticos compactos com variantes de estado
  (Wi-Fi força, bateria/carregamento, Bluetooth buscando/conectado, DND, atualização);
  tooltip/accessibleName obrigatórios quando não houver label.
- Settings: sempre ícone + título textual (nunca só ícone em listas); subpáginas com
  ícone de categoria.
- Apps de terceiros/Flatpak: ícone do `.desktop`/tema XDG (Papirus fallback); não
  recolorir nem substituir.
- Web apps/abas/pins: favicon do site, cacheado por escala; fallback por letra.
- Tray SNI: ícone enviado pelo próprio app, sem alteração.
- Files/tipos de arquivo: Bit Cubo Icons (pastas, documentos, imagem, áudio, vídeo,
  código, PDF, compactado, Bucket Drive) com badges discretos.
- Componente `bitcubo-ui`: `BitIcon { name, size, variant: "regular"|"filled", color }`
  com cache por escala; assets em `bitcubo-ui/icons/`.

## 6. Componentes (`bitcubo-ui`)

Todos os componentes devem nascer com estados `default`, `hover`, `pressed`, `focused`,
`disabled`, `selected` (quando aplicável), e variantes de densidade/tamanho quando fizer
sentido. Todos leem tokens; nenhum define RGB/duração/raio hardcoded.

### 6.1 Primitivos

- **Text / StyledText:** escala tipográfica; suporte a elipse, wrap, seleção?
- **Icon / DIcon:** tamanho, cor por papel, preenchido/outline.
- **Button:** variantes `primary` (acento), `tonal` (acento suave), `outline`, `ghost`,
  `destructive`; ícone líder/opcional; altura 36–40; raio 10.
- **IconButton:** 36×36 (hit area mínima 40), tooltip/accessibleName obrigatório.
- **Chip:** selecionável/alternável (usado nas ações pós-atualização), raio pill; estado
  selecionado = acento; clicar de novo desmarca.
- **SegmentedControl:** seleção única entre 2–5 opções; indicador deslizante.
- **Switch / Checkbox / Radio:** estados claros; foco visível; animação `fast/base`.
- **Slider:** trilho fino, handle com área de toque generosa; valor opcional com unidade.
- **TextField / SearchField:** raio 8, foco em ring/acento, placeholder discreto, erro
  com mensagem abaixo; suporte a limpar/busca.
- **Card:** superfície + raio 12 + padding 16×12; título/subtítulo/ações; sem sombra
  pesada.
- **ListRow:** 44/52/56; leading icon, título, descrição, trailing (switch, chevron,
  ação); hover/seleção com raio concêntrico.
- **Menu / ContextMenu:** métricas únicas; itens com ícone/título/atalho/check; submenu;
  foco por teclado; abre ancorado ao botão/ponteiro.
- **Popover / Popout:** glass; seta/âncora opcional; fecha com Escape/clique fora; tamanho
  máximo com scroll interno.
- **Dialog / Sheet:** modal com scrim; título 20/26; corpo com scroll; rodapé com ações
  (primária à direita); sheet desliza de baixo em telas estreitas.
- **Toast / Banner:** sucesso/erro/aviso/info; ação opcional; some sozinho quando não é
  erro crítico.
- **Tooltip:** atraso curto, texto curto, sem roubar foco.
- **Progress / CircularProgress:** linear e indeterminado; barra de atualização do
  Bit Cubo System.
- **Badge / StatusDot:** contagem e presença; vermelho para notificações, acento para
  seleção.
- **ScrollBar:** fina, aparece no hover/scroll, respeita cantos arredondados.
- **EmptyState:** ícone, título, descrição e ação opcional.

### 6.2 Específicos do shell

- **Barra/abas (`BitCuboTabs`):** full-width em vidro; launcher, workspace dots, pins
  (só ícone, dot de aberto), abas (favicon/título, badge de notificações, ações inline
  maximizar/coluna/maximizar, fechar), botão `+`, widgets à direita. Aba ativa com
  container suave + indicador inferior; sem preview hover; menu completo no botão direito.
- **Launcher/Spotlight:** campo de busca central, lista de resultados calma com categorias
  (apps, web apps, arquivos, ações), teclado como caminho principal; sem modal Material.
- **Control Center:** grid/lista de cartões (áudio, rede, Bluetooth, brilho, bateria,
  tema, atualizações) com ações rápidas e detalhes sob demanda.
- **Notifications:** agrupadas por app, ações inline, histórico; badge na barra/abas.
- **OSD:** pill de vidro no centro inferior/topo para volume/brilho/teclado.

### 6.3 Padrões de apps da suíte

- **Settings:** duas colunas (sidebar + conteúdo), cartões/linhas; subpágina substitui o
  conteúdo na mesma janela, com botão voltar; nunca abre segunda janela para IP/Wi-Fi etc.
- **Files:** sidebar + breadcrumb + lista/grid; Bucket Drive na sidebar com estado de
  sincronização; seleção múltipla, drag/drop, menu de contexto consistente; operações em
  segundo plano com progresso/toast.
- **Calendar:** grid calmo, hoje/destaque em acento, eventos como blocos discretos;
  detalhes em popover/side panel.
- **Edit:** toolbar mínima, área de texto com margem generosa, preview Markdown no mesmo
  tema, abas de arquivos no topo (sem duplicar abas do shell).
- **Greeter/Lock:** wallpaper full-bleed, cartão de vidro central com relógio, avatar,
  campo de senha e ações de sessão; mesma tipografia e vidro do shell; continuidade com
  Plymouth/boot.

## 7. Escrita e i18n

- Todo texto visível é bilíngue: fonte em inglês (`en_US`), catálogo `pt_BR`, fallback
  inglês. Escolha explícita do usuário nunca é sobrescrita.
- Títulos curtos, voz direta, sem jargão técnico em UI comum; erros dizem o que aconteceu
  e o próximo passo.
- Layout deve prever strings em português ~30% mais longas (elipse/quebra, não corte).
- Datas, horas, números e unidades seguem locale.

## 8. Acessibilidade e qualidade

- Contraste AA (texto e controles); foco de teclado sempre visível e navegável.
- Área de toque/alvo mínima ~40–44 px para controles de barra/painéis.
- `reduceMotion` respeitado; animações não são a única forma de indicar estado.
- Testes visuais obrigatórios: dark/light, escalas 1×, 1.75× e 2×, larguras estreitas,
  teclado, alto contraste, textos longos em pt-BR.
- Performance: sem blur em excesso, sem animações em listas longas, lazy loading em
  imagens/listas; medir frame time e memória como no PoC do shell.

## 9. Governança do design system

- `docs/BITCUBO-DESIGN.md` (este documento) define princípios e regras.
- `bitcubo.tokens.json` (a criar) será a **fonte de verdade** legível por máquina; gera o
  singleton `Theme` do QML, templates GTK/Qt/kitty e snapping de escala.
- `bitcubo-ui` (QML) implementa tokens e componentes; shell e apps da suíte importam apenas
  `bitcubo-ui`.
- Toda mudança visual relevante deve passar pela galeria de componentes (dark/light,
  escalas, foco, reduced motion) antes de chegar aos apps.
- Tokens e componentes versionados; mudanças incompatíveis documentadas e migradas (com
  backup quando envolver config do usuário).

## 10. Decisões em aberto (para validar no PoC)

1. ~~Fonte UI final~~ — **decidido no PoC:** Inter (OFL), empacotada em
   `system_files/usr/share/fonts/bitcubo/Inter/`, com fallback para Noto Sans.
2. **Altura/densidade da barra:** em validação na Barra v0.2 com barra de 40 lógicos,
   conteúdo de 30, abas de 30 e abas inativas compactas (a aba focada expande para
   mostrar as ações). Ajustar conforme feedback de uso.
3. Curvas contínuas (squircle) em cartões/janelas via Shape/Shader valem o custo?
4. **Vidro:** preset inicial em `bitcubo.tokens.json` (barTint 0.56 dark/0.58 light,
   popup 0.80/0.84, blur 56; barra/popups via layer-rule `bitcubo-shell-bar` do niri e
   cartões overlay via `BackgroundEffect.blurRegion`/`ext-background-effect-v1`).
   Intensidade configurável no shell (16–160 px) ajusta o blur global do niri.
   Validar contraste/opacidades em wallpapers claros e escuros.
5. Se/quando wallpaper gera paleta derivada (matugen-like) sem descaracterizar o tema
   Bit Cubo padrão.
6. Tipografia do greeter/lock (display maior, mesmo Inter) e presença de animação sutil
   no login.
