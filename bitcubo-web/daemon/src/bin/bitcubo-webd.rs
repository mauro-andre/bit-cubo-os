use bitcubo_web::Paths;
use zbus::fdo;

struct WebService;

#[zbus::interface(name = "org.bitcubo.Web1")]
impl WebService {
    fn open_url(&self, url: String) -> fdo::Result<()> {
        let paths = Paths::from_env();
        bitcubo_web::open_browser(&paths, &url)
            .map(|_| ())
            .map_err(fdo::Error::Failed)
    }

    fn launch_app(&self, app_id: String) -> fdo::Result<()> {
        let paths = Paths::from_env();
        bitcubo_web::launch_app(&paths, &app_id)
            .map(|_| ())
            .map_err(fdo::Error::Failed)
    }

    fn install_app(
        &self,
        url: String,
        name: String,
        icon_path: String,
    ) -> fdo::Result<String> {
        let paths = Paths::from_env();
        let app = bitcubo_web::install_app(
            &paths,
            &url,
            if name.is_empty() {
                None
            } else {
                Some(name.as_str())
            },
            if icon_path.is_empty() {
                None
            } else {
                Some(icon_path.as_str())
            },
        )
        .map_err(fdo::Error::Failed)?;
        serde_json::to_string(&app).map_err(|e| fdo::Error::Failed(e.to_string()))
    }

    fn install_window(&self, app_id: String, name: String) -> fdo::Result<String> {
        let paths = Paths::from_env();
        let app = bitcubo_web::install_window(
            &paths,
            &app_id,
            if name.is_empty() {
                None
            } else {
                Some(name.as_str())
            },
        )
        .map_err(fdo::Error::Failed)?;
        serde_json::to_string(&app).map_err(|e| fdo::Error::Failed(e.to_string()))
    }

    fn uninstall_app(&self, app_id: String) -> fdo::Result<String> {
        let paths = Paths::from_env();
        let app = bitcubo_web::uninstall_app(&paths, &app_id)
            .map_err(fdo::Error::Failed)?;
        serde_json::to_string(&app).map_err(|e| fdo::Error::Failed(e.to_string()))
    }

    fn list_apps(&self) -> fdo::Result<String> {
        let paths = Paths::from_env();
        let apps = bitcubo_web::list_apps(&paths).map_err(fdo::Error::Failed)?;
        serde_json::to_string(&apps).map_err(|e| fdo::Error::Failed(e.to_string()))
    }

    fn list_windows(&self) -> fdo::Result<String> {
        let paths = Paths::from_env();
        let windows = bitcubo_web::list_windows(&paths).map_err(fdo::Error::Failed)?;
        serde_json::to_string(&windows).map_err(|e| fdo::Error::Failed(e.to_string()))
    }
}

async fn run() -> Result<(), Box<dyn std::error::Error>> {
    let _connection = zbus::connection::Builder::session()?
        .name("org.bitcubo.Web")?
        .serve_at("/org/bitcubo/Web", WebService)?
        .build()
        .await?;
    eprintln!("bitcubo-webd: serving org.bitcubo.Web at /org/bitcubo/Web");
    std::future::pending::<()>().await;
    Ok(())
}

#[tokio::main]
async fn main() {
    if let Err(err) = run().await {
        eprintln!("bitcubo-webd: {err}");
        std::process::exit(1);
    }
}
