# CEF customizado — codecs proprietários + Widevine + fix popup de extensões

O runtime padrão do Bit Cubo Web é um CEF 150.0.26 (branch 7871, Chromium
150.0.7871.323) compilado do source com:

```
GN_DEFINES='use_sysroot=true symbol_level=1 is_cfi=false use_thin_lto=false \
  proprietary_codecs=true ffmpeg_branding="Chrome" \
  disable_fieldtrial_testing_config=true dcheck_always_on=false'
```

O CEF já exige `enable_widevine=true` via `//cef/tools/gn_args.py`. O script
`cef_create_projects.sh` gera `out/Release_GN_x64`; o alvo usado é
`libcef.so chrome_sandbox`.

**Importante:** builds não-oficiais do CEF precisam de
`disable_fieldtrial_testing_config=true` (o CEF oficial ativa isso via
`is_official_build=true`). Sem isso o Chromium carrega
`fieldtrial_testing_config.json` e habilita features experimentais de WebUI
toolbar que causam crash no Chrome runtime do CEF. Adicione explicitamente ao
`GN_DEFINES` (ou mantenha `is_official_build=true`, que é mais demorado).

**Importante (WebRTC/Meet):** builds não-oficiais também ligam
`dcheck_always_on=true` por padrão (`DCHECK_ALWAYS_ON=1`), que transforma
DCHECKs do WebRTC em crash fatal. No Google Meet, uma colisão de payload type
(`audio/opus`, 111) em BUNDLE dispara `RTC_DCHECK(present_codec == codec)` em
`third_party/webrtc/media/base/codec_list.cc` e derruba o host inteiro. Use
explicitamente `dcheck_always_on=false` no `GN_DEFINES`/`args.gn` para que o
comportamento fique igual ao de builds oficiais e as chamadas WebRTC funcionem.

## Versões publicadas

### `cef-150.0.26-custom.3` (atual)

Mesma base, mesmos GN args, codecs proprietários e Widevine do `custom.2`;
`chrome-sandbox` inalterado. A única alteração de código está em
`libcef/browser/browser_info_manager.cc` (rebuild incremental).

- **`19deb21` (CEF `#4350`)**: exclui frames `ViewType::kExtensionPopup` sem
  `CefBrowser` dono em `IsExcludedFrameHost`. Sem isso, o popup de action de
  extensão no Chrome runtime esperava os 2000 ms de
  `kNewBrowserInfoResponseTimeoutMs` por um `new browser info` que nunca chega.
- **Pré-requisito `40ca896ae` (backport mínimo da parte de
  `browser_info_manager.cc`)**: o branch 150 ainda não chamava
  `IsExcludedFrameHost` em `GetFrameHost` e `CheckExcludedNewBrowserInfoOnUIThread`
  exigia `browser_info && is_excluded`; conteúdos Chrome-owned (popup de
  extensão) não têm `CefBrowser` dono, então `browser_info` é `nullptr` e o
  timeout continuava. Agora `GetFrameHost` usa `IsExcludedFrameHost` e a
  resposta excluída é enviada imediatamente com `browser_id = -1` (o renderer
  do branch 150 já cria `CefExcludedView`). O restante do `40ca896ae` (WebUI
  preload) não foi trazido.
- `libcef.so` stripado com `llvm-strip --strip-debug` (2.0 GB → ~501 MB).
- archive publicado: release `cef-150.0.26-custom.3`, asset
  `cef_150_custom_linux64.tar.xz` (156.676.220 bytes, ~150 MB);
- SHA256: `c962fb510dd6dd049595171eee57e313a8781443cae15144d16b31d40bcae5b6`.
- teste ao vivo com Bitwarden 2026.11.3 em perfil copiado (3 execuções, browser
  mode, atalho `_execute_action` Ctrl+Shift+U): `custom.2` abria o popup em
  ~2028–2034 ms com `Timeout of new browser info response` a cada abertura;
  `custom.3` abriu em ~128–176 ms, sem nenhum timeout no log.

### `cef-150.0.26-custom.2`

- archive: release `cef-150.0.26-custom.2`, asset
  `cef_150_custom_linux64.tar.xz` (~147 MB);
- SHA256: `e0613b6b87fac98f93392c0c73b69809884a52bd8c556f611daa4ba9d99f9dc5`.

Testes realizados com o runtime `custom.2` (a base de codecs/DRM/Meet não mudou
no `custom.3`):
- MSE: H.264, H.264 High, AAC, VP9, AV1 e Opus suportados;
- EME/Widevine (`com.widevine.alpha`) com VP9 e com H.264+AAC: OK;
- arquivo MP4 H.264+AAC real (gerado com ffmpeg) tocou no host CEF;
- host recompilado contra o archive customizado e sem ruído de
  `stack smashing` em subprocessos (main marcado com `NO_STACK_PROTECTOR`);
- Google Meet (`cef-150.0.26-custom.2`): chamada de teste com câmera,
  microfone e áudio funcionando; a colisão de codec do WebRTC continua sendo
  reportada como erro de SDP, mas não é mais fatal.

O build completo do CEF leva horas e só precisa ser refeito quando atualizarmos
a versão do CEF/Chromium ou os GN args. Depois de gerar o archive novo, basta
trocar `CEF_URL`/`CEF_SHA256` no `Containerfile` e em
`scripts/build-artifacts.sh`.
