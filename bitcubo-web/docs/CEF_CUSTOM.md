# CEF customizado — codecs proprietários + Widevine

O runtime padrão do Bit Cubo Web é um CEF 150.0.26 (branch 7871, Chromium
150.0.7871.323) compilado do source com:

```
GN_DEFINES='use_sysroot=true symbol_level=1 is_cfi=false use_thin_lto=false \
  proprietary_codecs=true ffmpeg_branding="Chrome"'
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

Depois do build:
- `libcef.so` foi stripado com `strip --strip-debug` (2.5 GB → ~649 MB);
- o archive mantém o layout da distribuição CEF (headers/CMake + `Release/` e
  `Resources/`), sem `Debug/`;
- archive publicado: release `cef-150.0.26-custom.1`, asset
  `cef_150_custom_linux64.tar.xz` (~189 MB);
- SHA256: `0525d70a9c2c9dbbe6e86f9cbc40f2e88e48f3b817ce1bad12158031ec5b3f81`.

Testes realizados com o runtime customizado:
- MSE: H.264, H.264 High, AAC, VP9, AV1 e Opus suportados;
- EME/Widevine (`com.widevine.alpha`) com VP9 e com H.264+AAC: OK;
- arquivo MP4 H.264+AAC real (gerado com ffmpeg) tocou no host CEF;
- host recompilado contra o archive customizado e sem ruído de
  `stack smashing` em subprocessos (main marcado com `NO_STACK_PROTECTOR`).

O build completo do CEF leva horas e só precisa ser refeito quando atualizarmos
a versão do CEF/Chromium ou os GN args. Depois de gerar o archive novo, basta
trocar `CEF_URL`/`CEF_SHA256` no `Containerfile` e em
`scripts/build-artifacts.sh`.
