# CEF customizado — codecs proprietários + Widevine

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

Depois do build:
- `libcef.so` foi stripado com `strip --strip-debug` (2.0 GB → ~501 MB);
- o archive mantém o layout da distribuição CEF (headers/CMake + `Release/` e
  `Resources/`), sem `Debug/`;
- archive publicado: release `cef-150.0.26-custom.2`, asset
  `cef_150_custom_linux64.tar.xz` (~147 MB);
- SHA256: `e0613b6b87fac98f93392c0c73b69809884a52bd8c556f611daa4ba9d99f9dc5`.

Testes realizados com o runtime customizado:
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
