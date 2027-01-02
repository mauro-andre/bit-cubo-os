use std::env;
use std::io::Write;
use std::process::ExitCode;
use std::thread;
use std::time::Duration;

use bitcubo_web::{open_browser, Paths};

fn print_usage() {
    eprintln!(
        "bitcubo-web — integração do CEF com o Bit Cubo OS\n\
         \n\
         Uso:\n\
           bitcubo-web open <url>\n\
           bitcubo-web app <slug|app_id>\n\
           bitcubo-web install <url> [--name <nome>] [--icon <arquivo>] [--json]\n\
           bitcubo-web install-window <app_id> [--name <nome>] [--json]\n\
           bitcubo-web uninstall <slug|app_id>\n\
           bitcubo-web apps [--json]\n\
           bitcubo-web windows [--json]\n\
           bitcubo-web watch [--interval-ms N]\n"
    );
}

fn watch_windows(paths: &Paths, interval: Duration) -> Result<(), String> {
    let mut last = String::new();
    let stdout = std::io::stdout();
    loop {
        let windows = match bitcubo_web::list_windows(paths) {
            Ok(windows) => windows,
            Err(_) => {
                thread::sleep(Duration::from_millis(250));
                continue;
            }
        };
        let line = serde_json::to_string(&windows).map_err(|err| err.to_string())?;
        if line != last {
            let mut out = stdout.lock();
            if writeln!(out, "{line}").is_err() || out.flush().is_err() {
                break;
            }
            drop(out);
            last = line;
        }
        let sleep_ms = if windows.is_empty() {
            (interval.as_millis() as u64).max(250)
        } else {
            interval.as_millis() as u64
        };
        thread::sleep(Duration::from_millis(sleep_ms));
    }
    Ok(())
}

fn main() -> ExitCode {
    let args: Vec<String> = env::args().skip(1).collect();
    if !args.is_empty()
        && (args[0] == "--help" || args[0] == "-h" || args[0] == "help")
    {
        print_usage();
        return ExitCode::SUCCESS;
    }

    let paths = Paths::from_env();
    if args.is_empty() {
        return match open_browser(&paths, "chrome://newtab/") {
            Ok(reply) => {
                println!("Opened window {}", reply.window_id);
                ExitCode::SUCCESS
            }
            Err(err) => {
                eprintln!("bitcubo-web: {err}");
                ExitCode::from(1)
            }
        };
    }

    let result: Result<(), String> = match args[0].as_str() {
        "open" => {
            let url = args
                .get(1)
                .map(String::as_str)
                .unwrap_or("chrome://newtab/");
            open_browser(&paths, url).map(|reply| {
                if reply.focused {
                    println!("Opened (focused) window {}", reply.window_id);
                } else {
                    println!("Opened window {}", reply.window_id);
                }
            })
        }
        "app" => {
            let Some(key) = args.get(1) else {
                print_usage();
                return ExitCode::from(2);
            };
            bitcubo_web::launch_app(&paths, key).map(|(app, reply)| {
                if reply.focused {
                    println!("Focused app {} ({})", app.name, app.slug);
                } else {
                    println!("Launched app {} ({})", app.name, app.slug);
                }
            })
        }
        "install" => {
            let Some(url) = args.get(1) else {
                print_usage();
                return ExitCode::from(2);
            };
            let mut name: Option<String> = None;
            let mut icon: Option<String> = None;
            let mut json = false;
            let mut i = 2;
            while i < args.len() {
                match args[i].as_str() {
                    "--name" => {
                        i += 1;
                        if i >= args.len() {
                            return ExitCode::from(2);
                        }
                        name = Some(args[i].clone());
                    }
                    "--icon" => {
                        i += 1;
                        if i >= args.len() {
                            return ExitCode::from(2);
                        }
                        icon = Some(args[i].clone());
                    }
                    "--json" => json = true,
                    _ => {
                        eprintln!("argumento desconhecido: {}", args[i]);
                        return ExitCode::from(2);
                    }
                }
                i += 1;
            }
            bitcubo_web::install_app(
                &paths,
                url,
                name.as_deref(),
                icon.as_deref(),
            )
            .map(|app| {
                if json {
                    println!(
                        "{}",
                        serde_json::to_string(&app).unwrap_or_else(|_| "{}".to_string())
                    );
                } else {
                    println!(
                        "Installed \"{}\" (slug={}, app_id={}, icon={}, desktop={})",
                        app.name, app.slug, app.app_id, app.icon_path, app.desktop_file
                    );
                }
            })
        }
        "install-window" => {
            let Some(window_app_id) = args.get(1) else {
                print_usage();
                return ExitCode::from(2);
            };
            let mut name: Option<String> = None;
            let mut json = false;
            let mut i = 2;
            while i < args.len() {
                match args[i].as_str() {
                    "--name" => {
                        i += 1;
                        if i >= args.len() {
                            return ExitCode::from(2);
                        }
                        name = Some(args[i].clone());
                    }
                    "--json" => json = true,
                    _ => {
                        eprintln!("argumento desconhecido: {}", args[i]);
                        return ExitCode::from(2);
                    }
                }
                i += 1;
            }
            bitcubo_web::install_window(&paths, window_app_id, name.as_deref()).map(
                |app| {
                    if json {
                        println!(
                            "{}",
                            serde_json::to_string(&app).unwrap_or_else(|_| "{}".to_string())
                        );
                    } else {
                        println!(
                            "Installed \"{}\" from window (slug={}, app_id={}, icon={})",
                            app.name, app.slug, app.app_id, app.icon_path
                        );
                    }
                },
            )
        }
        "uninstall" => {
            let Some(key) = args.get(1) else {
                print_usage();
                return ExitCode::from(2);
            };
            bitcubo_web::uninstall_app(&paths, key).map(|app| {
                println!("Uninstalled {} ({})", app.name, app.slug);
            })
        }
        "apps" | "list" => {
            let json = args.get(1).map(|s| s.as_str()) == Some("--json");
            bitcubo_web::list_apps(&paths).map(|apps| {
                if json {
                    println!(
                        "{}",
                        serde_json::to_string_pretty(&apps).unwrap_or_else(|_| "[]".to_string())
                    );
                } else if apps.is_empty() {
                    println!("(no web apps installed)");
                } else {
                    for app in apps {
                        println!(
                            "{}\t{}\t{}\t{}",
                            app.slug, app.app_id, app.name, app.start_url
                        );
                    }
                }
            })
        }
        "windows" => {
            let json = args.get(1).map(|s| s.as_str()) == Some("--json");
            bitcubo_web::list_windows(&paths).map(|windows| {
                if json {
                    println!(
                        "{}",
                        serde_json::to_string_pretty(&windows)
                            .unwrap_or_else(|_| "[]".to_string())
                    );
                } else if windows.is_empty() {
                    println!("(no windows)");
                } else {
                    for window in windows {
                        println!(
                            "{}\t{}\t{}\t{}\t{}\t{}",
                            window.id,
                            if window.app_mode { "app" } else { "browser" },
                            window.app_id,
                            window.title,
                            window.url,
                            window.favicon_path
                        );
                    }
                }
            })
        }
        "watch" => {
            let mut interval_ms: u64 = 120;
            let mut i = 1;
            while i < args.len() {
                match args[i].as_str() {
                    "--interval-ms" => {
                        i += 1;
                        if i >= args.len() {
                            return ExitCode::from(2);
                        }
                        interval_ms = args[i]
                            .parse::<u64>()
                            .unwrap_or(120)
                            .clamp(30, 2000);
                    }
                    _ => {
                        eprintln!("argumento desconhecido: {}", args[i]);
                        return ExitCode::from(2);
                    }
                }
                i += 1;
            }
            watch_windows(&paths, Duration::from_millis(interval_ms))
        }
        other => {
            eprintln!("comando desconhecido: {other}");
            print_usage();
            return ExitCode::from(2);
        }
    };

    match result {
        Ok(()) => ExitCode::SUCCESS,
        Err(err) => {
            eprintln!("bitcubo-web: {err}");
            ExitCode::from(1)
        }
    }
}
