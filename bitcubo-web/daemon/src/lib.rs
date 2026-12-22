pub mod apps;
pub mod host;
pub mod paths;

pub use apps::{find_app, install_app, list_apps, uninstall_app, AppInfo};
pub use host::{list_windows, open_window, HostReply, HostWindow};
pub use paths::Paths;

pub const DEFAULT_BROWSER_APP_ID: &str = "bitcubo-web-browser";

pub fn open_browser(paths: &Paths, url: &str) -> Result<HostReply, String> {
    let url = url.trim();
    if url.is_empty() {
        return Err("empty URL".to_string());
    }
    open_window(paths, false, DEFAULT_BROWSER_APP_ID, url)
}

pub fn launch_app(paths: &Paths, key: &str) -> Result<(AppInfo, HostReply), String> {
    let app = find_app(paths, key)?.ok_or_else(|| format!("app not found: {key}"))?;
    let reply = open_window(paths, true, &app.app_id, &app.start_url)?;
    Ok((app, reply))
}
