use std::fs;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::{SystemTime, UNIX_EPOCH};

use rusqlite::{params, Connection, OptionalExtension};
use serde::{Deserialize, Serialize};

use crate::paths::Paths;

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct AppInfo {
    pub slug: String,
    pub app_id: String,
    pub name: String,
    pub start_url: String,
    pub icon: String,
    pub icon_path: String,
    pub desktop_file: String,
}

fn open_db(paths: &Paths) -> Result<Connection, String> {
    if let Some(parent) = paths.db_path.parent() {
        fs::create_dir_all(parent)
            .map_err(|e| format!("create data dir {}: {}", parent.display(), e))?;
    }
    let conn = Connection::open(&paths.db_path)
        .map_err(|e| format!("open database {}: {}", paths.db_path.display(), e))?;
    conn.busy_timeout(std::time::Duration::from_secs(3))
        .map_err(|e| format!("busy_timeout: {e}"))?;
    conn.execute_batch(
        "PRAGMA journal_mode=WAL;
         CREATE TABLE IF NOT EXISTS web_apps (
           id INTEGER PRIMARY KEY AUTOINCREMENT,
           slug TEXT NOT NULL UNIQUE,
           app_id TEXT NOT NULL UNIQUE,
           name TEXT NOT NULL,
           start_url TEXT NOT NULL,
           icon TEXT NOT NULL,
           icon_path TEXT NOT NULL,
           desktop_file TEXT NOT NULL,
           created_at INTEGER NOT NULL
         );",
    )
    .map_err(|e| format!("init database: {e}"))?;
    Ok(conn)
}

fn row_to_app(row: &rusqlite::Row<'_>) -> rusqlite::Result<AppInfo> {
    Ok(AppInfo {
        slug: row.get(0)?,
        app_id: row.get(1)?,
        name: row.get(2)?,
        start_url: row.get(3)?,
        icon: row.get(4)?,
        icon_path: row.get(5)?,
        desktop_file: row.get(6)?,
    })
}

pub fn list_apps(paths: &Paths) -> Result<Vec<AppInfo>, String> {
    let conn = open_db(paths)?;
    let mut stmt = conn
        .prepare(
            "SELECT slug, app_id, name, start_url, icon, icon_path, desktop_file
             FROM web_apps ORDER BY name COLLATE NOCASE, slug",
        )
        .map_err(|e| format!("query apps: {e}"))?;
    let rows = stmt
        .query_map([], row_to_app)
        .map_err(|e| format!("query apps: {e}"))?;
    let mut apps = Vec::new();
    for row in rows {
        apps.push(row.map_err(|e| format!("read app: {e}"))?);
    }
    Ok(apps)
}

pub fn find_app(paths: &Paths, key: &str) -> Result<Option<AppInfo>, String> {
    let conn = open_db(paths)?;
    conn.query_row(
        "SELECT slug, app_id, name, start_url, icon, icon_path, desktop_file
         FROM web_apps WHERE slug = ?1 OR app_id = ?2",
        params![key, key],
        row_to_app,
    )
    .optional()
    .map_err(|e| format!("find app: {e}"))
}

fn slugify(input: &str) -> String {
    let mut out = String::new();
    let mut last_dash = false;
    for c in input.chars() {
        if c.is_ascii_alphanumeric() {
            out.push(c.to_ascii_lowercase());
            last_dash = false;
        } else if !last_dash && !out.is_empty() {
            out.push('-');
            last_dash = true;
        }
        if out.len() >= 40 {
            break;
        }
    }
    let trimmed = out.trim_matches('-').to_string();
    if trimmed.is_empty() {
        "app".to_string()
    } else {
        trimmed
    }
}

fn host_from_url(url: &str) -> String {
    let without_scheme = url.split_once("://").map(|(_, rest)| rest).unwrap_or(url);
    let host = without_scheme
        .split(['/', '?', '#'])
        .next()
        .unwrap_or("")
        .split('@')
        .last()
        .unwrap_or("")
        .split(':')
        .next()
        .unwrap_or("");
    host.trim_start_matches("www.").to_string()
}

fn unique_slug(conn: &Connection, base: &str) -> Result<String, String> {
    let mut candidate = base.to_string();
    let mut suffix = 2;
    loop {
        let exists: Option<i64> = conn
            .query_row(
                "SELECT id FROM web_apps WHERE slug = ?1",
                params![candidate],
                |row| row.get(0),
            )
            .optional()
            .map_err(|e| format!("check slug: {e}"))?;
        if exists.is_none() {
            return Ok(candidate);
        }
        let suffix_text = format!("-{suffix}");
        let max_base = 40usize.saturating_sub(suffix_text.len());
        let prefix = if base.len() > max_base {
            base[..max_base].trim_end_matches('-')
        } else {
            base
        };
        candidate = format!("{prefix}{suffix_text}");
        suffix += 1;
    }
}

fn xml_escape(input: &str) -> String {
    input
        .replace('&', "&amp;")
        .replace('<', "&lt;")
        .replace('>', "&gt;")
        .replace('"', "&quot;")
        .replace('\'', "&apos;")
}

fn spawn_icon_refresh(slug: &str) {
    if slug.is_empty() {
        return;
    }
    let helper = std::env::var("BITCUBO_WEB_ICON_HELPER")
        .unwrap_or_else(|_| "/usr/libexec/bit-cubo/web-icons-refresh".to_string());
    if !Path::new(&helper).is_file() {
        return;
    }
    let unit = format!("bit-cubo-web-icons-{slug}");
    let mut run = Command::new("systemd-run");
    run.arg("--user")
        .arg("--quiet")
        .arg("--collect")
        .arg(format!("--unit={unit}"));
    for key in ["HOME", "XDG_DATA_HOME", "BITCUBO_WEB_DATA_DIR"] {
        if let Ok(value) = std::env::var(key) {
            run.arg(format!("--setenv={key}={value}"));
        }
    }
    run.arg(&helper).arg("--slug").arg(slug);
    if let Ok(status) = run
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
    {
        if status.success() {
            return;
        }
    }
    let _ = Command::new(&helper)
        .arg("--slug")
        .arg(slug)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn();
}

fn write_icon(paths: &Paths, icon_name: &str, name: &str, url: &str) -> Result<PathBuf, String> {
    fs::create_dir_all(&paths.icons_dir)
        .map_err(|e| format!("create icons dir {}: {}", paths.icons_dir.display(), e))?;
    let path = paths.icons_dir.join(format!("{icon_name}.svg"));
    let initial = name
        .chars()
        .find(|c| c.is_alphanumeric())
        .or_else(|| host_from_url(url).chars().find(|c| c.is_alphanumeric()))
        .map(|c| c.to_uppercase().collect::<String>())
        .unwrap_or_else(|| "W".to_string());
    let svg = format!(
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"128\" height=\"128\" viewBox=\"0 0 128 128\">\
         <rect width=\"128\" height=\"128\" rx=\"28\" fill=\"#0b4d5c\"/>\
         <path d=\"M16 96 L112 32 L112 96 Z\" fill=\"#0f766e\" opacity=\"0.55\"/>\
         <text x=\"64\" y=\"84\" text-anchor=\"middle\" font-family=\"sans-serif\" font-size=\"64\" font-weight=\"700\" fill=\"#f0fdfa\">{}</text>\
         </svg>",
        xml_escape(&initial)
    );
    fs::write(&path, svg).map_err(|e| format!("write icon {}: {}", path.display(), e))?;
    Ok(path)
}

fn normalize_url(url: &str) -> &str {
    url.trim().trim_end_matches('/')
}

fn favicon_from_open_window(paths: &Paths, url: &str) -> Option<String> {
    let windows = crate::host::list_windows(paths).ok()?;
    let want = normalize_url(url);
    windows
        .into_iter()
        .find(|window| {
            normalize_url(&window.url) == want
                && !window.favicon_path.is_empty()
                && Path::new(&window.favicon_path).is_file()
        })
        .map(|window| window.favicon_path)
}

fn copy_icon(paths: &Paths, icon_name: &str, source: &str) -> Option<PathBuf> {
    let bytes = fs::read(source).ok()?;
    if bytes.is_empty() || bytes.len() > 4 * 1024 * 1024 {
        return None;
    }
    let is_png = bytes.starts_with(&[0x89, b'P', b'N', b'G', 0x0D, 0x0A, 0x1A, 0x0A]);
    let lower = source.to_ascii_lowercase();
    let is_svg = lower.ends_with(".svg")
        && std::str::from_utf8(&bytes)
            .map(|text| text.contains("<svg"))
            .unwrap_or(false);
    if !is_png && !is_svg {
        return None;
    }
    let dir = if is_png {
        &paths.icons_png_dir
    } else {
        &paths.icons_dir
    };
    fs::create_dir_all(dir).ok()?;
    let extension = if is_png { "png" } else { "svg" };
    let dest = dir.join(format!("{icon_name}.{extension}"));
    fs::write(&dest, bytes).ok()?;
    Some(dest)
}

fn write_desktop(
    paths: &Paths,
    slug: &str,
    app_id: &str,
    name: &str,
    start_url: &str,
    icon: &str,
) -> Result<PathBuf, String> {
    fs::create_dir_all(&paths.apps_dir)
        .map_err(|e| format!("create apps dir {}: {}", paths.apps_dir.display(), e))?;
    let path = paths.apps_dir.join(format!("{app_id}.desktop"));
    let content = format!(
        "[Desktop Entry]\n\
         Type=Application\n\
         Version=1.0\n\
         Name={name}\n\
         Comment=Bit Cubo Web app: {url}\n\
         Exec=bitcubo-web app {slug}\n\
         Icon={icon}\n\
         StartupWMClass={app_id}\n\
         StartupNotify=true\n\
         Terminal=false\n\
         Categories=Network;WebBrowser;\n",
        name = name.replace('\n', " "),
        url = start_url.replace('\n', " "),
        slug = slug,
        icon = icon,
        app_id = app_id,
    );
    fs::write(&path, content)
        .map_err(|e| format!("write desktop {}: {}", path.display(), e))?;
    Ok(path)
}

pub fn install_app(
    paths: &Paths,
    url: &str,
    name: Option<&str>,
    icon_path: Option<&str>,
) -> Result<AppInfo, String> {
    let start_url = url.trim();
    if !(start_url.starts_with("http://") || start_url.starts_with("https://")) {
        return Err(format!("unsupported URL (use http/https): {start_url}"));
    }
    if start_url.contains(['\n', '\r', '\t']) {
        return Err("URL contains control characters".to_string());
    }

    let conn = open_db(paths)?;
    let existing: Option<AppInfo> = conn
        .query_row(
            "SELECT slug, app_id, name, start_url, icon, icon_path, desktop_file
             FROM web_apps WHERE start_url = ?1 LIMIT 1",
            params![start_url],
            row_to_app,
        )
        .optional()
        .map_err(|e| format!("find existing app: {e}"))?;
    if let Some(app) = existing {
        spawn_icon_refresh(&app.slug);
        return Ok(app);
    }

    let host = host_from_url(start_url);
    let display_name = name
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_string)
        .unwrap_or_else(|| {
            if host.is_empty() {
                "Web App".to_string()
            } else {
                host.clone()
            }
        });

    let base_slug = slugify(&display_name);
    let slug = unique_slug(&conn, &base_slug)?;
    let app_id = format!("bitcubo-web-app-{slug}");
    let icon = format!("bitcubo-web-{slug}");

    let source_icon = icon_path
        .map(str::trim)
        .filter(|value| !value.is_empty())
        .map(str::to_string)
        .or_else(|| favicon_from_open_window(paths, start_url));
    let icon_path = match source_icon.and_then(|source| copy_icon(paths, &icon, &source)) {
        Some(path) => path,
        None => write_icon(paths, &icon, &display_name, start_url)?,
    };
    let desktop_path =
        match write_desktop(paths, &slug, &app_id, &display_name, start_url, &icon) {
            Ok(path) => path,
            Err(err) => {
                let _ = fs::remove_file(&icon_path);
                return Err(err);
            }
        };

    let created_at = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs() as i64)
        .unwrap_or(0);
    let insert = conn.execute(
        "INSERT INTO web_apps (slug, app_id, name, start_url, icon, icon_path, desktop_file, created_at)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8)",
        params![
            slug,
            app_id,
            display_name,
            start_url,
            icon,
            icon_path.to_string_lossy(),
            desktop_path.to_string_lossy(),
            created_at
        ],
    );
    if let Err(err) = insert {
        let _ = fs::remove_file(&icon_path);
        let _ = fs::remove_file(&desktop_path);
        return Err(format!("insert app: {err}"));
    }

    spawn_icon_refresh(&slug);
    Ok(AppInfo {
        slug,
        app_id,
        name: display_name,
        start_url: start_url.to_string(),
        icon,
        icon_path: icon_path.to_string_lossy().into_owned(),
        desktop_file: desktop_path.to_string_lossy().into_owned(),
    })
}

pub fn install_window(
    paths: &Paths,
    app_id: &str,
    name: Option<&str>,
) -> Result<AppInfo, String> {
    let windows = crate::host::list_windows(paths)?;
    let window = windows
        .into_iter()
        .find(|window| window.app_id == app_id)
        .ok_or_else(|| format!("browser window not found: {app_id}"))?;
    let icon = if window.favicon_path.is_empty() {
        None
    } else {
        Some(window.favicon_path.as_str())
    };
    install_app(paths, &window.url, name, icon)
}

fn key_lookup_sql() -> &'static str {
    "SELECT slug, app_id, name, start_url, icon, icon_path, desktop_file
     FROM web_apps WHERE slug = ?1 OR app_id = ?2"
}

pub fn uninstall_app(paths: &Paths, key: &str) -> Result<AppInfo, String> {
    let conn = open_db(paths)?;
    let app: Option<AppInfo> = conn
        .query_row(key_lookup_sql(), params![key, key], row_to_app)
        .optional()
        .map_err(|e| format!("find app: {e}"))?;
    let app = app.ok_or_else(|| format!("app not found: {key}"))?;

    conn.execute(
        "DELETE FROM web_apps WHERE slug = ?1 OR app_id = ?2",
        params![key, key],
    )
    .map_err(|e| format!("delete app: {e}"))?;

    for file in [&app.desktop_file, &app.icon_path] {
        if Path::new(file).exists() {
            if let Err(err) = fs::remove_file(file) {
                return Err(format!("remove {}: {}", file, err));
            }
        }
    }
    Ok(app)
}
