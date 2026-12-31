# Bit Cubo Desktop — PoC Fase 0

PoC do Bit Cubo Shell próprio (Quickshell/Qt Quick sobre niri), sem substituir o DMS.
Documentos de referência: [`../docs/BITCUBO-SHELL.md`](../docs/BITCUBO-SHELL.md) e
[`../docs/BITCUBO-DESIGN.md`](../docs/BITCUBO-DESIGN.md).

## Estrutura

- `bitcubo-ui/tokens/bitcubo.tokens.json` — tokens iniciais do design system.
- `bitcubo-ui/icons/` — subconjunto Fluent UI System Icons (MIT) usado no PoC.
- `bitcubo-shell/` — shell QML mínimo (`shell.qml`, `Bar.qml`, `Niri.qml`, `Theme.qml`,
  `BitIcon.qml`): barra de vidro, workspace dots, pins, abas = colunas do niri, hora/data,
  tema BitCubo dark/light e ações básicas (focar, maximizar, coluna 65%, fechar, nova aba).

## Rodar na VM de desenvolvimento

```bash
# com a VM ligada (scripts/vm-up.sh):
scp -r bitcubo-desktop mauro@127.0.0.1:/home/mauro/   # via ssh com a chave da VM
# dentro da VM, após parar o DMS (ou em sessão separada):
systemctl --user stop dms.service
BITCUBO_SHELL_LIGHT=0 dms qs -c /home/mauro/bitcubo-desktop/bitcubo-shell
```

Para ver o tema claro: `BITCUBO_SHELL_LIGHT=1`. O DMS continua instalado e voltar é só
reiniciar `dms.service`.

## Limitações conscientes do PoC

- Polling de `niri msg --json` a cada 700 ms (depois vira event-stream + serviço).
- Sem blur real ainda (barra usa tinta translúcida; blur do niri vem na próxima iteração).
- Ícones de UI: subconjunto mínimo Fluent; ícones de app/favicon via tema XDG/fallback letra.
- Sem settings/plugins/lock/greeter/Files ainda; são as próximas fases.
