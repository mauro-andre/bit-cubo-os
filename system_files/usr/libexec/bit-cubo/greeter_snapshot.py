"""Snapshots do tema/wallpaper/idioma/teclado do usuário para o Bit Cubo Greeter.

O greeter roda como o usuário de sistema `greeter` e não pode ler as homes dos
usuários. Este módulo lê o `settings.json` do Bit Cubo e o `input.kdl` do niri
(sem escrever neles) e grava um snapshot legível em
`/var/cache/bit-cubo/greeter/users/<usuario>/theme.json`, copiando wallpapers
personalizados para o mesmo diretório. O `state.json` (último usuário/sessão)
é mantido pelo próprio greeter e nunca é sobrescrito aqui.
"""
from __future__ import annotations

import json
import os
import pwd
import re
import shutil
import time
from pathlib import Path

CACHE_BASE = Path(os.environ.get("BITCUBO_GREETER_CACHE", "/var/cache/bit-cubo/greeter"))
USERS_DIR = CACHE_BASE / "users"
DEFAULTS_PATH = Path("/usr/share/bit-cubo/shell/defaults.json")
DEFAULT_WALLPAPER_DARK = "/usr/share/bit-cubo/wallpapers/dark/bit-cubo-dark-wave-center.png"
DEFAULT_WALLPAPER_LIGHT = "/usr/share/bit-cubo/wallpapers/light/bit-cubo-light-wave-center.png"
GREETER_USER = "greeter"
ALLOWED_WALLPAPER_SUFFIXES = (".png", ".jpg", ".jpeg", ".webp", ".bmp", ".svg")
LAYOUT_RE = re.compile(r"^[a-z0-9_*-]+(?:,[a-z0-9_*-]+)*$")


def _greeter_ids() -> tuple[int, int]:
    try:
        entry = pwd.getpwnam(GREETER_USER)
        return entry.pw_uid, entry.pw_gid
    except KeyError:
        return -1, -1


def _load_json(path: Path) -> dict:
    try:
        doc = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}
    return doc if isinstance(doc, dict) else {}


def _system_locale() -> str:
    raw = os.environ.get("LC_ALL") or os.environ.get("LC_MESSAGES") or ""
    if not raw:
        try:
            for line in Path("/etc/locale.conf").read_text(encoding="utf-8").splitlines():
                line = line.strip()
                if line.startswith("LC_ALL="):
                    raw = line.split("=", 1)[1].strip('"')
                    break
                if line.startswith("LANG=") and not raw:
                    raw = line.split("=", 1)[1].strip('"')
        except OSError:
            pass
    if not raw:
        raw = os.environ.get("LANG") or ""
    return "pt_BR" if raw.lower().startswith("pt") else "en_US"


def _resolve_language(value: object) -> str:
    lang = str(value or "").strip()
    if lang in ("en_US", "pt_BR"):
        return lang
    return _system_locale()


def _parse_keyboard(home: Path) -> tuple[str, str]:
    for rel in ("bitcubo/input.kdl", "dms/input.kdl"):
        path = home / ".config" / "niri" / rel
        try:
            text = path.read_text(encoding="utf-8")
        except OSError:
            continue
        layout = ""
        options = ""
        # Pega o primeiro bloco xkb dentro de input/keyboard (ou qualquer xkb).
        xkb_match = re.search(r"(?ms)^\s*xkb\s*\{(.*?)^\s*\}", text)
        body = xkb_match.group(1) if xkb_match else text
        m_layout = re.search(r'(?m)^\s*layout\s+"([^"]+)"', body)
        m_opts = re.search(r'(?m)^\s*options\s+"([^"]*)"', body)
        if m_layout:
            layout = m_layout.group(1).strip()
        if m_opts:
            options = m_opts.group(1).strip()
        if layout and LAYOUT_RE.fullmatch(layout):
            return layout, options
    return "", ""


def _resolve_wallpaper(
    candidate: object,
    default: str,
    dest_dir: Path,
    key: str,
    owner: tuple[int, int] | None = None,
) -> str:
    raw = str(candidate or "").strip()
    if not raw or not os.path.isabs(raw):
        raw = default
    if not os.path.isfile(raw):
        raw = default
    if not os.path.isfile(raw):
        return ""
    # Assets do sistema são legíveis pelo usuário greeter; referência direta.
    if raw.startswith("/usr/share/") or raw.startswith("/usr/local/share/"):
        return raw
    dest_dir.mkdir(parents=True, exist_ok=True)
    suffix = Path(raw).suffix.lower()
    if suffix not in ALLOWED_WALLPAPER_SUFFIXES:
        suffix = ".img"
    dest = dest_dir / f"wallpaper-{key}{suffix}"
    try:
        src_stat = os.stat(raw)
        need_copy = True
        if dest.is_file():
            dst_stat = os.stat(dest)
            need_copy = (
                dst_stat.st_size != src_stat.st_size
                or int(dst_stat.st_mtime) < int(src_stat.st_mtime)
            )
        if need_copy:
            tmp = dest.with_name(dest.name + ".tmp")
            shutil.copyfile(raw, tmp)
            os.chmod(tmp, 0o644)
            os.replace(tmp, dest)
        if owner and os.geteuid() == 0:
            try:
                os.chown(dest, owner[0], owner[1])
            except OSError:
                pass
        return str(dest)
    except OSError:
        return default if os.path.isfile(default) else ""


def _build_snapshot(
    username: str,
    home: Path,
    settings: dict,
    dest_dir: Path,
    owner: tuple[int, int] | None = None,
) -> dict:
    defaults = _load_json(DEFAULTS_PATH)
    def_theme = defaults.get("theme") if defaults.get("theme") in ("dark", "light") else "dark"
    def_appearance = defaults.get("appearance") if isinstance(defaults.get("appearance"), dict) else {}
    def_wall_dark = str(def_appearance.get("wallpaperDark") or DEFAULT_WALLPAPER_DARK)
    def_wall_light = str(def_appearance.get("wallpaperLight") or DEFAULT_WALLPAPER_LIGHT)

    theme = settings.get("theme")
    if theme not in ("dark", "light"):
        theme = def_theme
    appearance = settings.get("appearance") if isinstance(settings.get("appearance"), dict) else {}
    wallpaper_dark = _resolve_wallpaper(
        appearance.get("wallpaperDark") or def_wall_dark,
        def_wall_dark,
        dest_dir,
        "dark",
        owner,
    )
    wallpaper_light = _resolve_wallpaper(
        appearance.get("wallpaperLight") or def_wall_light,
        def_wall_light,
        dest_dir,
        "light",
        owner,
    )
    layout, options = _parse_keyboard(home)
    return {
        "username": username,
        "theme": theme,
        "language": _resolve_language(settings.get("language")),
        "reduceMotion": settings.get("reduceMotion") is True,
        "wallpaperDark": wallpaper_dark,
        "wallpaperLight": wallpaper_light,
        "keyboardLayout": layout,
        "keyboardOptions": options,
        "updatedAt": int(time.time()),
    }


def _write_snapshot(
    username: str,
    home: Path,
    settings: dict,
    *,
    uid: int | None = None,
    gid: int | None = None,
    create_dir: bool = False,
) -> bool:
    greeter_uid, greeter_gid = _greeter_ids()
    dest_dir = USERS_DIR / username
    try:
        if not dest_dir.is_dir():
            if not create_dir:
                return False
            USERS_DIR.mkdir(parents=True, exist_ok=True)
            dest_dir.mkdir(mode=0o750, exist_ok=True)
            if os.geteuid() == 0 and uid is not None:
                os.chown(dest_dir, uid, greeter_gid if greeter_gid >= 0 else gid or -1)
            os.chmod(dest_dir, 0o750)
    except OSError:
        return False

    # Só grava se o diretório pertence ao usuário (ou somos root).
    try:
        st = dest_dir.stat()
    except OSError:
        return False
    if os.geteuid() != 0 and st.st_uid != os.geteuid():
        return False

    owner = (uid if uid is not None else st.st_uid,
             greeter_gid if greeter_gid >= 0 else st.st_gid)
    snapshot = _build_snapshot(username, home, settings, dest_dir, owner)
    text = json.dumps(snapshot, indent=2, ensure_ascii=False) + "\n"
    path = dest_dir / "theme.json"
    try:
        old = path.read_text(encoding="utf-8") if path.is_file() else None
        if old is not None:
            try:
                old_doc = json.loads(old)
                if isinstance(old_doc, dict):
                    old_doc.pop("updatedAt", None)
                    probe = dict(snapshot)
                    probe.pop("updatedAt", None)
                    if old_doc == probe:
                        return True
            except ValueError:
                pass
        tmp = path.with_name("theme.json.tmp")
        tmp.write_text(text, encoding="utf-8")
        os.chmod(tmp, 0o644)
        if os.geteuid() == 0 and uid is not None:
            try:
                os.chown(tmp, uid, greeter_gid if greeter_gid >= 0 else owner[1])
            except OSError:
                pass
        os.replace(tmp, path)
        return True
    except OSError:
        return False


def _human_users() -> list[pwd.struct_passwd]:
    out: list[pwd.struct_passwd] = []
    for entry in pwd.getpwall():
        if not (1000 <= entry.pw_uid < 60000):
            continue
        if entry.pw_name == "nobody":
            continue
        if entry.pw_shell.endswith(("nologin", "false")):
            continue
        if entry.pw_dir in ("", "/var/empty") or not os.path.isdir(entry.pw_dir):
            continue
        out.append(entry)
    out.sort(key=lambda e: e.pw_uid)
    return out


def ensure_base_dirs() -> None:
    greeter_uid, greeter_gid = _greeter_ids()
    if os.geteuid() != 0:
        return
    try:
        CACHE_BASE.parent.mkdir(parents=True, exist_ok=True)
    except OSError:
        pass
    for path, mode in ((CACHE_BASE, 0o755), (USERS_DIR, 0o755)):
        try:
            path.mkdir(parents=True, exist_ok=True)
            os.chmod(path, mode)
            if greeter_uid >= 0:
                os.chown(path, greeter_uid, greeter_gid)
        except OSError:
            pass
    state = CACHE_BASE / "state.json"
    if not state.exists():
        try:
            state.write_text("{}\n", encoding="utf-8")
            os.chmod(state, 0o600)
            if greeter_uid >= 0:
                os.chown(state, greeter_uid, greeter_gid)
        except OSError:
            pass


def sync_all() -> int:
    ensure_base_dirs()
    count = 0
    for entry in _human_users():
        settings_path = Path(entry.pw_dir) / ".config" / "bit-cubo" / "shell" / "settings.json"
        settings = _load_json(settings_path)
        if _write_snapshot(
            entry.pw_name,
            Path(entry.pw_dir),
            settings,
            uid=entry.pw_uid,
            gid=entry.pw_gid,
            create_dir=True,
        ):
            count += 1
    return count


def sync_current(data: dict | None = None) -> bool:
    """Atualiza o snapshot do usuário atual (chamado por sync-theme/keyboard set)."""
    uid = os.getuid()
    try:
        entry = pwd.getpwuid(uid)
    except KeyError:
        return False
    if uid < 1000 and data is None:
        return False
    if data is None:
        settings_path = Path(entry.pw_dir) / ".config" / "bit-cubo" / "shell" / "settings.json"
        data = _load_json(settings_path)
    return _write_snapshot(
        entry.pw_name,
        Path(entry.pw_dir),
        data if isinstance(data, dict) else {},
        uid=entry.pw_uid,
        gid=entry.pw_gid,
        create_dir=False,
    )


def main(argv: list[str] | None = None) -> int:
    import argparse

    parser = argparse.ArgumentParser(description="Snapshot de tema do Bit Cubo Greeter")
    parser.add_argument("--all", action="store_true", help="sincroniza todos os usuários humanos (root)")
    parser.add_argument("--current", action="store_true", help="sincroniza o usuário atual")
    args = parser.parse_args(argv)
    if args.all:
        sync_all()
        return 0
    sync_current()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
