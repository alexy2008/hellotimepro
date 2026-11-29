// ============================================================
// HelloTime Pro · Tauri 壳层（Rust）
//
// Tauri 的壳哲学：**借系统 WebView** 渲染内嵌 Web 前端，
// 壳层用 **Rust** 编写，网页与壳通过 **command（#[tauri::command] + invoke）** 通信。
// 对照 desktop/electron（自带 Chromium + Node 壳 + IPC）。
//
// 薄封装：主窗口原样加载 frontends/react-ts 的 Vite dev server（由 ./run 拉起，端口 7191），
// 不改它一行代码——前端不感知壳的存在。
//
// 壳层功能（契约 spec/desktop/shell.md；壳自有窗口页面用 spec/desktop/windows，注入片段在本目录 inject/）：
//   · 胶囊 → 导出胶囊…（⌘E）：对话框预填码 → 主窗口导航到该胶囊页 → 注入脚本在页面里
//     取数据或把卡片转成 PNG → 原生保存框 → Rust std::fs 写文件
//   · 页面内入口：胶囊详情页「复制胶囊码」旁注入「导出胶囊」按钮（on_page_load 时注入，样式照抄前端按钮）
//   · 关于本壳：只展示壳层技术信息
//
// 与 Electron 的关键差异（教学点）：
//   1. 壳自有窗口的 HTML 不在前端的 dev server 上，用自定义协议 shell:// 从二进制里直接供给
//      （include_bytes!，编译期嵌入）；Electron 直接 loadFile。
//   2. 主窗口 eval 拿不到返回值。注入片段跑完后自己调 invoke("page_result") 把结果送回，
//      Rust 侧用 oneshot 通道按 id 配对等待；Electron 的 executeJavaScript 直接返回 Promise。
// ============================================================
use std::collections::HashMap;
use std::path::PathBuf;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Mutex;
use std::time::Duration;

use base64::Engine;
use serde::Deserialize;
use serde_json::{json, Value};
use tauri::http::{header::CONTENT_TYPE, Response};
use tauri::menu::{Menu, MenuItem, PredefinedMenuItem, Submenu};
use tauri::webview::PageLoadEvent;
use tauri::{AppHandle, Manager, Url, WebviewUrl, WebviewWindow, WebviewWindowBuilder};
use tauri_plugin_clipboard_manager::ClipboardExt;
use tauri_plugin_dialog::DialogExt;
use tokio::sync::oneshot;

const SHELL_WINDOWS: [&str; 2] = ["export", "about"];

// ---- 资源：编译期嵌入（注入片段在本壳 inject/、third_party/；壳窗口页面在 spec/desktop/windows） ------------
const PROBE_JS: &str = include_str!("../../inject/probe.js");
const FETCH_JS: &str = include_str!("../../inject/fetch-capsule.js");
const RENDER_JS: &str = include_str!("../../inject/render-card.js");
const EXPORT_BUTTON_JS: &str = include_str!("../../inject/export-button.js");
const CHECK_ENTRY_JS: &str = include_str!("../../inject/check-entry.js");
const HTML_TO_IMAGE_JS: &str = include_str!("../../third_party/html-to-image.js");
const BRIDGE_JS: &str = include_str!("../../shell-bridge.js");
const FRONTEND_PACKAGE_JSON: &str = include_str!("../../../../frontends/react-ts/package.json");

/// shell:// 协议下可访问的文件（壳自有窗口的界面）。
fn shell_asset(path: &str) -> Option<(&'static [u8], &'static str)> {
    Some(match path {
        "/export.html" => (include_bytes!("../../../../spec/desktop/windows/export.html"), "text/html; charset=utf-8"),
        "/export.js" => (include_bytes!("../../../../spec/desktop/windows/export.js"), "text/javascript; charset=utf-8"),
        "/about.html" => (include_bytes!("../../../../spec/desktop/windows/about.html"), "text/html; charset=utf-8"),
        "/shell-window.css" => (include_bytes!("../../../../spec/desktop/windows/shell-window.css"), "text/css; charset=utf-8"),
        _ => return None,
    })
}

/// 自定义协议在各平台的 URL 形态不同：Windows（WebView2）是 http://<scheme>.localhost/
fn shell_url(file: &str, query: Option<&str>) -> Url {
    let base = if cfg!(windows) { "http://shell.localhost/" } else { "shell://localhost/" };
    let mut url = Url::parse(base).unwrap().join(file).unwrap();
    url.set_query(query);
    url
}

// ---- 主窗口注入：结果经 invoke("page_result") 回传 -----------------
#[derive(Default)]
struct Pending(Mutex<HashMap<u64, oneshot::Sender<Result<Value, String>>>>);
static NEXT_ID: AtomicU64 = AtomicU64::new(1);

/// 页面里的注入片段跑完后调用它，把结果送回等待中的 run_in_page。只接受主窗口。
#[tauri::command]
fn page_result(window: WebviewWindow, pending: tauri::State<Pending>, id: u64, ok: bool, value: Option<Value>) {
    if window.label() != "main" {
        return;
    }
    if let Some(tx) = pending.0.lock().unwrap().remove(&id) {
        let value = value.unwrap_or(Value::Null);
        let _ = tx.send(if ok { Ok(value) } else { Err(value.as_str().unwrap_or("页面脚本出错").to_string()) });
    }
}

fn main_window(app: &AppHandle) -> Result<WebviewWindow, String> {
    app.get_webview_window("main").ok_or_else(|| "主窗口已关闭".to_string())
}

/// 在主窗口页面里执行一个注入片段（函数表达式），等待其结果。
async fn run_in_page(app: &AppHandle, snippet: &str, args: Value, timeout_ms: u64) -> Result<Value, String> {
    let main = main_window(app)?;
    let id = NEXT_ID.fetch_add(1, Ordering::Relaxed);
    let (tx, rx) = oneshot::channel();
    app.state::<Pending>().0.lock().unwrap().insert(id, tx);
    let js = format!(
        "(() => {{ const send = (ok, v) => window.__TAURI__.core.invoke('page_result', {{ id: {id}, ok, value: ok ? v : String((v && v.message) || v) }}); \
         try {{ Promise.resolve(({snippet})({args})).then((v) => send(true, v), (e) => send(false, e)); }} catch (e) {{ send(false, e); }} }})();"
    );
    main.eval(&js).map_err(|e| e.to_string())?;
    match tokio::time::timeout(Duration::from_millis(timeout_ms), rx).await {
        Ok(Ok(result)) => result,
        _ => {
            app.state::<Pending>().0.lock().unwrap().remove(&id);
            Err("timeout".into())
        }
    }
}

async fn probe(app: &AppHandle) -> Option<Value> {
    run_in_page(app, PROBE_JS, json!({}), 2000).await.ok()
}

/// 把主窗口带到 /capsules/<code>，等页面给出结论：ok / notfound / timeout。
async fn navigate_to_capsule(app: &AppHandle, code: &str) -> Result<&'static str, String> {
    let target = format!("/capsules/{code}");
    let first = probe(app).await;
    if first.as_ref().and_then(|p| p["detailCode"].as_str()) != Some(code) {
        let main = main_window(app)?;
        let origin = match first.as_ref().and_then(|p| p["origin"].as_str()) {
            Some(o) => o.to_string(),
            None => main.url().map_err(|e| e.to_string())?.origin().ascii_serialization(),
        };
        // 整页加载：不依赖各前端路由的内部实现；登录态由前端用自己的 refresh token 恢复。
        let url = Url::parse(&format!("{origin}{target}")).map_err(|e| e.to_string())?;
        main.navigate(url).map_err(|e| e.to_string())?;
        tokio::time::sleep(Duration::from_millis(300)).await;
    }
    let deadline = tokio::time::Instant::now() + Duration::from_secs(20);
    while tokio::time::Instant::now() < deadline {
        if let Some(p) = probe(app).await {
            if p["detailCode"].as_str() == Some(code) {
                return Ok("ok");
            }
            if p["notFound"].as_bool() == Some(true) && p["path"].as_str() == Some(target.as_str()) {
                return Ok("notfound");
            }
        }
        tokio::time::sleep(Duration::from_millis(300)).await;
    }
    Ok("timeout")
}

// ---- 壳自有窗口调用的 command -----------------------------------
fn ensure_shell_window(window: &WebviewWindow) -> Result<(), String> {
    if SHELL_WINDOWS.contains(&window.label()) {
        Ok(())
    } else {
        Err("拒绝：非壳自有窗口".into())
    }
}

#[tauri::command]
async fn shell_prefill(app: AppHandle, window: WebviewWindow) -> Result<Value, String> {
    ensure_shell_window(&window)?;
    let p = probe(&app).await;
    let page_code = p.as_ref().and_then(|p| p["detailCode"].as_str().or(p["receiptCode"].as_str())).map(String::from);
    Ok(json!({
        "pageCode": page_code,
        "clipboardText": app.clipboard().read_text().ok(),
        "draft": p.as_ref().and_then(|p| p["draft"].as_bool()).unwrap_or(false),
    }))
}

#[tauri::command]
async fn shell_prepare(app: AppHandle, window: WebviewWindow, code: String, format: String) -> Result<Value, String> {
    ensure_shell_window(&window)?;
    let nav = navigate_to_capsule(&app, &code).await?;
    if nav != "ok" {
        return Ok(json!({ "status": nav }));
    }
    let result = if format == "png" {
        async {
            let has_lib = run_in_page(&app, "() => !!window.htmlToImage", json!({}), 5000).await?;
            if has_lib != Value::Bool(true) {
                main_window(&app)?.eval(HTML_TO_IMAGE_JS).map_err(|e| e.to_string())?;
            }
            let data_url = run_in_page(&app, RENDER_JS, json!({ "code": code }), 30000).await?;
            Ok::<_, String>(json!({ "status": "ok", "dataUrl": data_url }))
        }
        .await
    } else {
        async {
            let res = run_in_page(&app, FETCH_JS, json!({ "code": code }), 15000).await?;
            let status = res["status"].as_u64().unwrap_or(0);
            let body = &res["body"];
            Ok::<_, String>(if status == 404 {
                json!({ "status": "notfound" })
            } else if status == 200 && body["success"] == Value::Bool(true) {
                json!({ "status": "ok", "capsule": body["data"] })
            } else {
                let msg = body["message"].as_str().map(String::from).unwrap_or(format!("HTTP {status}"));
                json!({ "status": "error", "message": msg })
            })
        }
        .await
    };
    Ok(result.unwrap_or_else(|e| json!({ "status": "error", "message": e })))
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct SaveFile {
    file_name: String,
    encoding: String,
    content: String,
}

#[tauri::command]
async fn shell_save(app: AppHandle, window: WebviewWindow, file: SaveFile) -> Result<Value, String> {
    ensure_shell_window(&window)?;
    let bytes = if file.encoding == "base64" {
        base64::engine::general_purpose::STANDARD.decode(&file.content).map_err(|e| e.to_string())?
    } else {
        file.content.into_bytes()
    };
    let path: PathBuf = if let Ok(out) = std::env::var("HELLO_SELFTEST_OUT") {
        PathBuf::from(out).join(&file.file_name)
    } else {
        let ext = file.file_name.rsplit('.').next().unwrap_or("").to_string();
        let mut dialog = app.dialog().file().set_parent(&window).set_title("保存导出的胶囊").set_file_name(&file.file_name).add_filter(ext.to_uppercase(), &[ext.as_str()]);
        if let Ok(dir) = app.path().download_dir() {
            dialog = dialog.set_directory(dir);
        }
        // 异步 command 跑在 tokio 线程上，可以阻塞等待原生保存框
        match dialog.blocking_save_file().map(|p| p.into_path()) {
            Some(Ok(p)) => p,
            Some(Err(e)) => return Ok(json!({ "ok": false, "error": e.to_string() })),
            None => return Ok(json!({ "ok": false, "canceled": true })),
        }
    };
    Ok(match std::fs::write(&path, bytes) {
        Ok(_) => json!({ "ok": true, "path": path.display().to_string() }),
        Err(e) => json!({ "ok": false, "error": e.to_string() }),
    })
}

fn about_info(app: &AppHandle) -> Value {
    let frontend_version = serde_json::from_str::<Value>(FRONTEND_PACKAGE_JSON)
        .ok()
        .and_then(|v| v["version"].as_str().map(String::from))
        .unwrap_or_else(|| "?".into());
    let engine = if cfg!(target_os = "macos") {
        "系统 WebView · WKWebView"
    } else if cfg!(windows) {
        "系统 WebView · WebView2"
    } else {
        "系统 WebView · WebKitGTK"
    };
    let webview = tauri::webview_version().unwrap_or_else(|_| "?".into());
    let current = main_window(app).ok().and_then(|w| w.url().ok()).map(|u| u.to_string()).unwrap_or_else(|| "—".into());
    let rows = [
        ("桌面壳", format!("Tauri {}", tauri::VERSION)),
        ("渲染引擎", format!("{engine} {webview}")),
        ("壳语言", env!("HELLO_RUSTC_VERSION").replace("rustc", "Rust")),
        ("桥接方式", "#[tauri::command] + invoke；主窗口注入用 eval，结果经 invoke 回传".into()),
        ("内嵌前端", format!("frontends/react-ts（{frontend_version}）")),
        ("当前地址", current),
        ("平台", format!("{} {}", std::env::consts::OS, std::env::consts::ARCH)),
    ];
    json!({
        "title": "关于本壳 · Tauri",
        "rows": rows.iter().map(|(l, v)| json!({ "label": l, "value": v })).collect::<Vec<_>>(),
    })
}

#[tauri::command]
fn shell_about_info(app: AppHandle, window: WebviewWindow) -> Result<Value, String> {
    ensure_shell_window(&window)?;
    Ok(about_info(&app))
}

#[tauri::command]
fn shell_close(window: WebviewWindow) -> Result<(), String> {
    ensure_shell_window(&window)?;
    window.close().map_err(|e| e.to_string())
}

// ---- 主窗口通道（契约 5.1）：页面内「导出胶囊」按钮 → 打开导出对话框 -------------
static PAGE_ENTRY_CLICKS: AtomicU64 = AtomicU64::new(0);

/// 页面内按钮点击时调用。只接受主窗口；窗口创建放回主线程。
#[tauri::command]
async fn page_open_export(app: AppHandle, window: WebviewWindow) {
    if window.label() != "main" {
        return;
    }
    PAGE_ENTRY_CLICKS.fetch_add(1, Ordering::Relaxed);
    let h = app.clone();
    let _ = app.run_on_main_thread(move || open_export(&h, None));
}

/// 每次主窗口整页加载完成后：定义通道函数 + 安装页面内入口（契约 3.4；SPA 路由切换由脚本里的 MutationObserver 接管）。
fn install_page_entry(webview: &tauri::Webview) {
    let js = format!(
        "window.__helloShellOpenExport = () => window.__TAURI__.core.invoke('page_open_export'); ({EXPORT_BUTTON_JS})();"
    );
    let _ = webview.eval(&js);
}

#[tauri::command]
async fn shell_selftest_entry(app: AppHandle, window: WebviewWindow) -> Result<Value, String> {
    ensure_shell_window(&window)?;
    let before = PAGE_ENTRY_CLICKS.load(Ordering::Relaxed);
    let mut r = run_in_page(&app, CHECK_ENTRY_JS, json!({}), 5000).await?;
    let deadline = tokio::time::Instant::now() + Duration::from_secs(2);
    while PAGE_ENTRY_CLICKS.load(Ordering::Relaxed) == before && tokio::time::Instant::now() < deadline {
        tokio::time::sleep(Duration::from_millis(100)).await;
    }
    r["clicked"] = Value::Bool(PAGE_ENTRY_CLICKS.load(Ordering::Relaxed) > before);
    Ok(r)
}

#[tauri::command]
fn shell_selftest_done(app: AppHandle, window: WebviewWindow, mut report: Value) -> Result<(), String> {
    ensure_shell_window(&window)?;
    let steps = report["steps"].as_array().cloned().unwrap_or_default();
    let step = |name: &str| steps.iter().find(|s| s["step"] == name).cloned().unwrap_or(Value::Null);
    let ok = report.get("error").is_none()
        && ["export-json", "export-md", "export-png"].iter().all(|n| step(n)["status"] == "saved")
        && step("prefill-after")["pageCode"] == report["code"]
        && ["present", "sameClass", "clicked"].iter().all(|k| step("entry")[*k] == Value::Bool(true))
        && step("export-missing")["status"] == "notfound";
    report["about"] = about_info(&app);
    report["ok"] = Value::Bool(ok);
    let out = PathBuf::from(std::env::var("HELLO_SELFTEST_OUT").unwrap_or_default()).join("report.json");
    std::fs::write(&out, serde_json::to_string_pretty(&report).unwrap()).map_err(|e| e.to_string())?;
    println!("[selftest] {} → {}", if ok { "PASS" } else { "FAIL" }, out.display());
    app.exit(if ok { 0 } else { 1 });
    Ok(())
}

// ---- 壳自有窗口 -------------------------------------------------
fn open_shell_window(app: &AppHandle, label: &str, file: &str, title: &str, size: (f64, f64), query: Option<&str>) {
    if let Some(w) = app.get_webview_window(label) {
        let _ = w.set_focus();
        return;
    }
    let mut builder = WebviewWindowBuilder::new(app, label, WebviewUrl::CustomProtocol(shell_url(file, query)))
        .title(title)
        .inner_size(size.0, size.1)
        .resizable(false)
        .minimizable(false)
        .maximizable(false)
        // 在页面脚本之前注入 shellBridge（Electron 侧对应 preload + contextBridge）
        .initialization_script(BRIDGE_JS);
    if let Some(main) = app.get_webview_window("main") {
        builder = builder.parent(&main).unwrap_or_else(|e| panic!("{e}"));
    }
    if let Err(e) = builder.build() {
        log::error!("打开窗口 {label} 失败：{e}");
    }
}

fn open_export(app: &AppHandle, query: Option<&str>) {
    open_shell_window(app, "export", "export.html", "导出胶囊", (440.0, 360.0), query);
}

fn open_about(app: &AppHandle) {
    open_shell_window(app, "about", "about.html", "关于本壳", (480.0, 380.0), None);
}

// ---- 原生应用菜单 -----------------------------------------------
fn build_menu(app: &tauri::App) -> tauri::Result<Menu<tauri::Wry>> {
    let about = MenuItem::with_id(app, "about_shell", "关于本壳", true, None::<&str>)?;
    let export = MenuItem::with_id(app, "export_capsule", "导出胶囊…", true, Some("CmdOrCtrl+E"))?;
    let sep = || PredefinedMenuItem::separator(app);
    let capsule = Submenu::with_items(app, "胶囊", true, &[&export, &sep()?, &PredefinedMenuItem::close_window(app, Some("关闭窗口"))?])?;
    // 编辑菜单不能省：macOS 上没有它，WebView 输入框里的 ⌘C / ⌘V 不生效
    let edit = Submenu::with_items(
        app,
        "编辑",
        true,
        &[
            &PredefinedMenuItem::undo(app, None)?,
            &PredefinedMenuItem::redo(app, None)?,
            &sep()?,
            &PredefinedMenuItem::cut(app, None)?,
            &PredefinedMenuItem::copy(app, None)?,
            &PredefinedMenuItem::paste(app, None)?,
            &PredefinedMenuItem::select_all(app, None)?,
        ],
    )?;
    if cfg!(target_os = "macos") {
        // macOS：第一个子菜单就是应用菜单
        let app_menu = Submenu::with_items(
            app,
            "HelloTime Pro -- Tauri",
            true,
            &[
                &about,
                &sep()?,
                &PredefinedMenuItem::services(app, None)?,
                &sep()?,
                &PredefinedMenuItem::hide(app, None)?,
                &PredefinedMenuItem::hide_others(app, None)?,
                &PredefinedMenuItem::show_all(app, None)?,
                &sep()?,
                &PredefinedMenuItem::quit(app, None)?,
            ],
        )?;
        Menu::with_items(app, &[&app_menu, &capsule, &edit])
    } else {
        let help = Submenu::with_items(app, "帮助", true, &[&about])?;
        Menu::with_items(app, &[&capsule, &edit, &help])
    }
}

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .plugin(tauri_plugin_dialog::init())
        .plugin(tauri_plugin_clipboard_manager::init())
        .manage(Pending::default())
        .register_uri_scheme_protocol("shell", |_ctx, request| match shell_asset(request.uri().path()) {
            Some((body, mime)) => Response::builder().header(CONTENT_TYPE, mime).body(body.to_vec()).unwrap(),
            None => Response::builder().status(404).body(Vec::new()).unwrap(),
        })
        .invoke_handler(tauri::generate_handler![
            page_result,
            page_open_export,
            shell_selftest_entry,
            shell_prefill,
            shell_prepare,
            shell_save,
            shell_about_info,
            shell_close,
            shell_selftest_done
        ])
        .on_page_load(|webview, payload| {
            if webview.label() == "main" && payload.event() == PageLoadEvent::Finished {
                install_page_entry(webview);
            }
        })
        .setup(|app| {
            if cfg!(debug_assertions) {
                app.handle().plugin(tauri_plugin_log::Builder::default().level(log::LevelFilter::Info).build())?;
            }
            let menu = build_menu(app)?;
            app.set_menu(menu)?;
            // 自测模式（./test 使用）：主页面可探测后，自动打开导出窗口跑完整链路
            if let Ok(code) = std::env::var("HELLO_SELFTEST_CODE") {
                let handle = app.handle().clone();
                tauri::async_runtime::spawn(async move {
                    let deadline = tokio::time::Instant::now() + Duration::from_secs(90);
                    while probe(&handle).await.is_none() {
                        if tokio::time::Instant::now() > deadline {
                            eprintln!("[selftest] 主页面 90s 内不可探测");
                            handle.exit(1);
                            return;
                        }
                        tokio::time::sleep(Duration::from_millis(500)).await;
                    }
                    let query = format!("auto={code}&missing=00000000");
                    let h = handle.clone();
                    let _ = handle.run_on_main_thread(move || open_export(&h, Some(&query)));
                    tokio::time::sleep(Duration::from_secs(120)).await;
                    eprintln!("[selftest] 总超时");
                    handle.exit(1);
                });
            }
            Ok(())
        })
        .on_menu_event(|app, event| match event.id().as_ref() {
            "export_capsule" => open_export(app, None),
            "about_shell" => open_about(app),
            _ => {}
        })
        .run(tauri::generate_context!())
        .expect("error while running tauri application");
}
