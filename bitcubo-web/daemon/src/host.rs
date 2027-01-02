use std::env;
use std::fs::{self, File, OpenOptions};
use std::io::{Read, Write};
use std::os::unix::io::AsRawFd;
use std::os::unix::net::UnixStream;
use std::os::unix::process::CommandExt;
use std::process::{Command, Stdio};
use std::thread;
use std::time::{Duration, Instant};

use serde::{Deserialize, Serialize};

use crate::paths::Paths;

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct HostWindow {
    pub id: i64,
    pub app_mode: bool,
    pub app_id: String,
    pub url: String,
    pub title: String,
    pub favicon_path: String,
    #[serde(default)]
    pub loading: bool,
    #[serde(default)]
    pub progress: f64,
}

#[derive(Clone, Debug)]
pub struct HostReply {
    pub window_id: i64,
    pub focused: bool,
}

pub fn percent_encode(input: &str) -> String {
    const HEX: &[u8; 16] = b"0123456789ABCDEF";
    let mut out = String::with_capacity(input.len());
    for byte in input.as_bytes() {
        let b = *byte;
        if b.is_ascii_alphanumeric() || matches!(b, b'-' | b'_' | b'.' | b'~') {
            out.push(b as char);
        } else {
            out.push('%');
            out.push(HEX[(b >> 4) as usize] as char);
            out.push(HEX[(b & 0x0F) as usize] as char);
        }
    }
    out
}

pub fn percent_decode(input: &str) -> String {
    let bytes = input.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%' && i + 2 < bytes.len() {
            let hi = (bytes[i + 1] as char).to_digit(16);
            let lo = (bytes[i + 2] as char).to_digit(16);
            if let (Some(hi), Some(lo)) = (hi, lo) {
                out.push(((hi << 4) | lo) as u8);
                i += 3;
                continue;
            }
        }
        out.push(bytes[i]);
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

pub fn is_socket_active(paths: &Paths) -> bool {
    UnixStream::connect(&paths.socket_path).is_ok()
}

fn ensure_parent(path: &std::path::Path) -> Result<(), String> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)
            .map_err(|e| format!("create dir {}: {}", parent.display(), e))?;
    }
    Ok(())
}

/// Serializa a verificação/criação do host CEF entre processos concorrentes
/// (`bitcubo-web open` chamado duas vezes em rápida sucessão). Sem isso, dois
/// hosts disputam o socket e o perfil CEF, gerando janelas de "Profile error"
/// e um host órfão sem IPC.
struct SpawnLock {
    file: File,
}

impl Drop for SpawnLock {
    fn drop(&mut self) {
        unsafe {
            libc::flock(self.file.as_raw_fd(), libc::LOCK_UN);
        }
    }
}

fn acquire_spawn_lock(paths: &Paths) -> Result<SpawnLock, String> {
    let lock_path = paths.socket_path.with_extension("spawn.lock");
    ensure_parent(&lock_path)?;
    let file = OpenOptions::new()
        .create(true)
        .read(true)
        .write(true)
        .open(&lock_path)
        .map_err(|e| format!("open spawn lock {}: {}", lock_path.display(), e))?;
    let fd = file.as_raw_fd();
    loop {
        if unsafe { libc::flock(fd, libc::LOCK_EX) } == 0 {
            break;
        }
        let err = std::io::Error::last_os_error();
        if err.kind() == std::io::ErrorKind::Interrupted {
            continue;
        }
        return Err(format!("flock {}: {}", lock_path.display(), err));
    }
    Ok(SpawnLock { file })
}

fn spawn_host(paths: &Paths) -> Result<std::process::Child, String> {
    if !paths.host_bin.exists() {
        return Err(format!(
            "CEF host binary not found at {} (set BITCUBO_WEB_HOST)",
            paths.host_bin.display()
        ));
    }
    ensure_parent(&paths.socket_path)?;
    ensure_parent(&paths.host_log)?;
    let _ = fs::remove_file(&paths.socket_path);

    let log = OpenOptions::new()
        .create(true)
        .append(true)
        .open(&paths.host_log)
        .map_err(|e| format!("open host log {}: {}", paths.host_log.display(), e))?;
    let log_stderr = log
        .try_clone()
        .map_err(|e| format!("clone host log handle: {e}"))?;

    let mut command = Command::new(&paths.host_bin);
    command
        .env("BITCUBO_WEB_SOCKET", &paths.socket_path)
        .env("BITCUBO_WEB_PROFILE", &paths.profile_dir)
        .env("BITCUBO_WEB_DATA_DIR", &paths.data_dir)
        .stdin(Stdio::null())
        .stdout(Stdio::from(log))
        .stderr(Stdio::from(log_stderr));

    let no_sandbox_env = env::var("BITCUBO_WEB_NO_SANDBOX").ok();
    if no_sandbox_env.as_deref().is_some_and(|v| !v.is_empty() && v != "0") {
        command.arg("--no-sandbox");
    }
    let ozone = env::var("BITCUBO_WEB_OZONE_PLATFORM").ok();
    match ozone.as_deref() {
        Some(platform) if !platform.is_empty() => {
            command.arg(format!("--ozone-platform={platform}"));
        }
        _ => {
            if env::var_os("WAYLAND_DISPLAY").is_some() {
                command.arg("--ozone-platform=wayland");
            }
        }
    }

    unsafe {
        command.pre_exec(|| {
            if libc::setsid() == -1 {
                Err(std::io::Error::last_os_error())
            } else {
                Ok(())
            }
        });
    }

    command
        .spawn()
        .map_err(|e| format!("spawn {}: {}", paths.host_bin.display(), e))
}

pub fn ensure_host(paths: &Paths) -> Result<(), String> {
    let _lock = acquire_spawn_lock(paths)?;
    if is_socket_active(paths) {
        return Ok(());
    }

    let mut child = spawn_host(paths)?;
    // O primeiro CEF da sessão (perfil frio, cache vazio) pode levar alguns
    // segundos para subir; espera folgada para não deixar host sem janela.
    let deadline = Instant::now() + Duration::from_secs(20);
    while Instant::now() < deadline {
        if is_socket_active(paths) {
            return Ok(());
        }
        if let Ok(Some(status)) = child.try_wait() {
            return Err(format!(
                "CEF host exited early ({status}); see {}",
                paths.host_log.display()
            ));
        }
        thread::sleep(Duration::from_millis(100));
    }
    Err(format!(
        "timed out waiting for CEF host socket {}; see {}",
        paths.socket_path.display(),
        paths.host_log.display()
    ))
}

fn send_command(paths: &Paths, line: &str) -> Result<Vec<String>, String> {
    let mut stream = UnixStream::connect(&paths.socket_path)
        .map_err(|e| format!("connect {}: {}", paths.socket_path.display(), e))?;
    stream
        .set_read_timeout(Some(Duration::from_secs(10)))
        .ok();
    stream
        .set_write_timeout(Some(Duration::from_secs(10)))
        .ok();
    stream
        .write_all(line.as_bytes())
        .and_then(|_| stream.write_all(b"\n"))
        .map_err(|e| format!("write host socket: {e}"))?;
    let mut response = String::new();
    stream
        .read_to_string(&mut response)
        .map_err(|e| format!("read host socket: {e}"))?;
    let lines: Vec<String> = response.lines().map(str::to_string).collect();
    if let Some(first) = lines.first() {
        if let Some(err) = first.strip_prefix("ERR\t") {
            return Err(format!("host error: {err}"));
        }
    }
    Ok(lines)
}

pub fn open_window(
    paths: &Paths,
    app_mode: bool,
    app_id: &str,
    url: &str,
) -> Result<HostReply, String> {
    ensure_host(paths)?;
    let mode = if app_mode { "app" } else { "browser" };
    let request = format!(
        "OPEN\t{mode}\t{}\t{}",
        percent_encode(app_id),
        percent_encode(url)
    );
    let lines = send_command(paths, &request)?;
    let first = lines
        .first()
        .ok_or_else(|| "empty response from host".to_string())?;
    let fields: Vec<&str> = first.split('\t').collect();
    if fields.first().copied() != Some("OK") || fields.len() < 2 {
        return Err(format!("unexpected host reply: {first}"));
    }
    let window_id = fields[1]
        .parse::<i64>()
        .map_err(|e| format!("invalid window id in host reply: {e}"))?;
    let focused = fields.get(2).copied() == Some("focused");
    Ok(HostReply {
        window_id,
        focused,
    })
}

pub fn list_windows(paths: &Paths) -> Result<Vec<HostWindow>, String> {
    if !is_socket_active(paths) {
        return Ok(Vec::new());
    }
    let lines = send_command(paths, "LIST")?;
    let mut windows = Vec::new();
    for line in lines {
        let fields: Vec<&str> = line.split('\t').collect();
        if fields.first().copied() != Some("WINDOW") || fields.len() < 6 {
            continue;
        }
        let id = fields[1]
            .parse::<i64>()
            .map_err(|e| format!("invalid window id: {e}"))?;
        windows.push(HostWindow {
            id,
            app_mode: fields[2] == "app",
            app_id: percent_decode(fields[3]),
            url: percent_decode(fields[4]),
            title: percent_decode(fields[5]),
            favicon_path: fields
                .get(6)
                .map(|value| percent_decode(value))
                .unwrap_or_default(),
            loading: fields.get(7).copied() == Some("1"),
            progress: fields
                .get(8)
                .and_then(|value| value.parse::<f64>().ok())
                .map(|value| value.clamp(0.0, 1.0))
                .unwrap_or(0.0),
        });
    }
    Ok(windows)
}

pub fn ping_host(paths: &Paths) -> Result<(), String> {
    if !is_socket_active(paths) {
        return Err("host is not running".to_string());
    }
    send_command(paths, "PING").map(|_| ())
}
