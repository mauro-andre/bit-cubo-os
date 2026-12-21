# Bit Cubo OS — integrações interativas do bash (Starship, zoxide, fzf).
# Não substitui comandos originais (ls, cat, grep, find, cd continuam intactos):
# zoxide fornece apenas z/zi; eza/bat/rg/fd ficam disponíveis pelos próprios nomes.
if [ -n "${BASH_VERSION:-}" ] && [[ $- == *i* ]] && [ -z "${_BITCUBO_SHELL_INIT:-}" ]; then
  _BITCUBO_SHELL_INIT=1

  if [ -f /usr/share/bash-completion/bash_completion ] && ! type _init_completion >/dev/null 2>&1; then
    . /usr/share/bash-completion/bash_completion
  fi

  if command -v starship >/dev/null 2>&1; then
    eval "$(starship init bash)"
  fi

  if command -v zoxide >/dev/null 2>&1; then
    eval "$(zoxide init bash)"
  fi

  if command -v fzf >/dev/null 2>&1; then
    for _bitcubo_f in \
      /usr/share/fzf/shell/key-bindings.bash \
      /usr/share/fzf/key-bindings.bash \
      /usr/share/doc/fzf/examples/key-bindings.bash; do
      if [ -f "$_bitcubo_f" ]; then . "$_bitcubo_f"; break; fi
    done
    for _bitcubo_f in \
      /usr/share/fzf/shell/completion.bash \
      /usr/share/fzf/completion.bash \
      /usr/share/doc/fzf/examples/completion.bash; do
      if [ -f "$_bitcubo_f" ]; then . "$_bitcubo_f"; break; fi
    done
    unset _bitcubo_f
  fi
fi
