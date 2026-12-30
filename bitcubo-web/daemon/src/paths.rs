use std::env;
use std::path::PathBuf;

#[derive(Clone, Debug)]
pub struct Paths {
    pub xdg_data_home: PathBuf,
    pub xdg_runtime_dir: PathBuf,
    pub data_dir: PathBuf,
    pub db_path: PathBuf,
    pub profile_dir: PathBuf,
    pub socket_path: PathBuf,
    pub host_log: PathBuf,
    pub apps_dir: PathBuf,
    pub icons_dir: PathBuf,
    pub icons_png_dir: PathBuf,
    pub host_bin: PathBuf,
}

impl Paths {
    pub fn from_env() -> Self {
        let home = env::var_os("HOME")
            .filter(|v| !v.is_empty())
            .map(PathBuf::from)
            .unwrap_or_else(|| PathBuf::from("/tmp"));

        let xdg_data_home = env::var_os("XDG_DATA_HOME")
            .filter(|v| !v.is_empty())
            .map(PathBuf::from)
            .unwrap_or_else(|| home.join(".local/share"));

        let xdg_runtime_dir = env::var_os("XDG_RUNTIME_DIR")
            .filter(|v| !v.is_empty())
            .map(PathBuf::from)
            .unwrap_or_else(|| {
                PathBuf::from(format!("/tmp/bitcubo-web-{}", unsafe { libc::getuid() }))
            });

        let data_dir = env::var_os("BITCUBO_WEB_DATA_DIR")
            .filter(|v| !v.is_empty())
            .map(PathBuf::from)
            .unwrap_or_else(|| xdg_data_home.join("bit-cubo/web"));

        let profile_dir = env::var_os("BITCUBO_WEB_PROFILE")
            .filter(|v| !v.is_empty())
            .map(PathBuf::from)
            .unwrap_or_else(|| data_dir.join("profile"));

        let socket_path = env::var_os("BITCUBO_WEB_SOCKET")
            .filter(|v| !v.is_empty())
            .map(PathBuf::from)
            .unwrap_or_else(|| xdg_runtime_dir.join("bitcubo-web/host.sock"));

        let host_log = env::var_os("BITCUBO_WEB_LOG")
            .filter(|v| !v.is_empty())
            .map(PathBuf::from)
            .unwrap_or_else(|| xdg_runtime_dir.join("bitcubo-web/host.log"));

        let host_bin = env::var_os("BITCUBO_WEB_HOST")
            .filter(|v| !v.is_empty())
            .map(PathBuf::from)
            .unwrap_or_else(|| {
                PathBuf::from("/usr/libexec/bitcubo-web/bitcubo-web-host")
            });

        let apps_dir = xdg_data_home.join("applications");
        let icons_dir = xdg_data_home.join("icons/hicolor/scalable/apps");
        let icons_png_dir = xdg_data_home.join("icons/hicolor/256x256/apps");
        let db_path = data_dir.join("web.sqlite");

        Self {
            xdg_data_home,
            xdg_runtime_dir,
            data_dir,
            db_path,
            profile_dir,
            socket_path,
            host_log,
            apps_dir,
            icons_dir,
            icons_png_dir,
            host_bin,
        }
    }
}
