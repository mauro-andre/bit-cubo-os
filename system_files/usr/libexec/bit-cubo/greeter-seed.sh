#!/bin/bash
# Bit Cubo OS — seed da marca + sincronização do Bit Cubo Greeter e do Dux Greeter (fallback).
# /var não propaga em rebase bootc; roda como oneshot de sistema antes do greetd.
# O Bit Cubo Greeter lê snapshots por usuário em /var/cache/bit-cubo/greeter/users/<user>/
# (tema, wallpaper, idioma e layout de teclado); o DMS Greeter de rollback continua
# recebendo /var/cache/dms-greeter como antes.
set -euo pipefail
cache="/var/cache/dms-greeter"
share="/usr/share/bit-cubo/dms-greeter"
libexec="/usr/libexec/bit-cubo"
greeter_user="greeter"
greeter_group="greeter"

# A conta greeter vem de /usr/lib/sysusers.d/dms-greeter.conf (systemd-sysusers).
install -d -m 0750 -o "$greeter_user" -g "$greeter_group" "$cache" "$cache/users"

# O greeter roda como usuário de sistema: adiciona ACL de leitura (sem mexer
# em dono/grupo nem permissões do usuário) nos arquivos do DMS e dos assets
# referenciados por eles. ACL default garante que reescritas atômicas do DMS
# continuem legíveis pelo greeter.
grant_dms_access() {
  local home="$1" dir path
  for path in \
    "$home" \
    "$home/.config" "$home/.config/dms" \
    "$home/.local" "$home/.local/state" "$home/.local/state/dms" \
    "$home/.cache" "$home/.cache/dms"; do
    [ -d "$path" ] || continue
    setfacl -m "u:${greeter_user}:x" "$path" 2>/dev/null || true
  done
  for dir in "$home/.config/dms" "$home/.local/state/dms" "$home/.cache/dms"; do
    [ -d "$dir" ] || continue
    setfacl -R -m "u:${greeter_user}:rX" "$dir" 2>/dev/null || true
    setfacl -d -m "u:${greeter_user}:rX" "$dir" 2>/dev/null || true
  done
}

grant_file_access() {
  local home="$1" file="$2" dir
  [ -f "$file" ] || return 0
  case "$file" in
    "$home"/*) ;;
    *) return 0 ;;
  esac
  dir="$(dirname "$file")"
  while [ "$dir" != "/" ] && [ "$dir" != "$home" ]; do
    if [ -d "$dir" ]; then
      setfacl -m "u:${greeter_user}:x" "$dir" 2>/dev/null || true
    fi
    dir="$(dirname "$dir")"
  done
  setfacl -m "u:${greeter_user}:r" "$file" 2>/dev/null || true
}

grant_session_assets() {
  local home="$1" session="$2" settings="$3" value
  if [ -f "$session" ] && command -v jq >/dev/null 2>&1; then
    for key in wallpaperPath wallpaperPathLight wallpaperPathDark; do
      value="$(jq -r --arg k "$key" '.[$k] // empty' "$session" 2>/dev/null || true)"
      if [ -n "$value" ]; then
        grant_file_access "$home" "$value"
      fi
    done
  fi
  if [ -f "$settings" ] && command -v jq >/dev/null 2>&1; then
    value="$(jq -r '.customThemeFile // empty' "$settings" 2>/dev/null || true)"
    if [ -n "$value" ]; then
      grant_file_access "$home" "$value"
    fi
  fi
}

link_live() {
  local src="$1" dst="$2"
  [ -f "$src" ] || return 1
  ln -sfn "$src" "$dst"
  chown -h "$greeter_user:$greeter_group" "$dst" 2>/dev/null || true
}

copy_fallback() {
  local name="$1" dst="$2"
  install -m 0644 -o "$greeter_user" -g "$greeter_group" "$share/$name" "$dst"
}

sync_slot() {
  local dir="$1" home="$2"
  install -d -m 0750 -o "$greeter_user" -g "$greeter_group" "$dir"
  link_live "$home/.config/dms/settings.json" "$dir/settings.json" || true
  link_live "$home/.local/state/dms/session.json" "$dir/session.json" || true
  if [ -f "$home/.cache/dms/dms-colors.json" ]; then
    link_live "$home/.cache/dms/dms-colors.json" "$dir/colors.json" || true
  elif [ -f "$home/.local/state/dms/dms-colors.json" ]; then
    link_live "$home/.local/state/dms/dms-colors.json" "$dir/colors.json" || true
  fi
  if [ -d "$home/.cache/dms/video-wallpaper" ]; then
    ln -sfn "$home/.cache/dms/video-wallpaper" "$dir/video-wallpaper"
    chown -h "$greeter_user:$greeter_group" "$dir/video-wallpaper" 2>/dev/null || true
  fi
}

# Fallback da marca (usado quando ainda não há DMS do usuário).
if [ -d "$share" ]; then
  for f in settings.json session.json; do
    dst="$cache/$f"
    if [ -L "$dst" ] && [ ! -e "$dst" ]; then
      rm -f "$dst"
    fi
    if [ ! -e "$dst" ]; then
      copy_fallback "$f" "$dst"
    fi
  done
fi

primary_home=""
while IFS=: read -r name _ uid _ _ home shell; do
  [ "$uid" -ge 1000 ] && [ "$uid" -lt 60000 ] || continue
  [ "$name" != "nobody" ] || continue
  case "$shell" in
    */nologin | */false) continue ;;
  esac
  [ "$home" != "/var/empty" ] || continue
  [ -d "$home" ] || continue
  [ -f "$home/.local/state/dms/session.json" ] || continue

  grant_dms_access "$home"
  grant_session_assets \
    "$home" \
    "$home/.local/state/dms/session.json" \
    "$home/.config/dms/settings.json"
  sync_slot "$cache/users/$name" "$home"

  if [ -z "$primary_home" ]; then
    primary_home="$home"
  fi
done < <(getent passwd | sort -t: -k3,3n)

# Raiz do cache = tema do usuário principal (fallback do picker); cada usuário
# com DMS também tem seu slot em users/<nome>/ para o login escolher o tema.
if [ -n "$primary_home" ]; then
  link_live "$primary_home/.config/dms/settings.json" "$cache/settings.json" \
    || copy_fallback settings.json "$cache/settings.json"
  link_live "$primary_home/.local/state/dms/session.json" "$cache/session.json" \
    || copy_fallback session.json "$cache/session.json"
  if [ -f "$primary_home/.cache/dms/dms-colors.json" ]; then
    link_live "$primary_home/.cache/dms/dms-colors.json" "$cache/colors.json" || true
  elif [ -f "$primary_home/.local/state/dms/dms-colors.json" ]; then
    link_live "$primary_home/.local/state/dms/dms-colors.json" "$cache/colors.json" || true
  fi
  if [ -d "$primary_home/.cache/dms/video-wallpaper" ]; then
    ln -sfn "$primary_home/.cache/dms/video-wallpaper" "$cache/video-wallpaper"
    chown -h "$greeter_user:$greeter_group" "$cache/video-wallpaper" 2>/dev/null || true
  fi
fi

# Não usar chown -R: os symlinks acima apontam para arquivos do usuário real.
chown "$greeter_user:$greeter_group" "$cache" "$cache/users" 2>/dev/null || true
chmod 0750 "$cache" "$cache/users" 2>/dev/null || true

# Bit Cubo Greeter: base própria em /var/cache/bit-cubo/greeter e snapshots por
# usuário (o state.json do greeter é preservado; nunca sobrescrevemos settings).
bitcubo_cache="/var/cache/bit-cubo/greeter"
install -d -m 0755 -o "$greeter_user" -g "$greeter_group" "$bitcubo_cache" "$bitcubo_cache/users"
if [ -x "$libexec/greeter-snapshot" ]; then
  "$libexec/greeter-snapshot" --all || true
fi
# O greeter roda no domínio SELinux xdm_t, que só escreve no tipo cache_home_t
# (como /var/cache/dms-greeter). Garante o tipo no cache do Bit Cubo Greeter.
if command -v chcon >/dev/null 2>&1; then
  chcon -R -t cache_home_t "$bitcubo_cache" 2>/dev/null || true
fi
