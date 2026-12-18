#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]
use aes_gcm::{aead::{Aead, AeadCore, KeyInit, OsRng}, Aes256Gcm, Nonce};
use serde::{Deserialize, Serialize};
use std::{collections::HashMap, fs, path::PathBuf, sync::Mutex, time::{SystemTime, UNIX_EPOCH}};
use tauri::{webview::{DownloadEvent, NewWindowResponse, WebviewBuilder}, window::WindowBuilder, AppHandle, Emitter, LogicalPosition,
    LogicalSize, Manager, State, Webview, WebviewUrl, WindowEvent};

const TOP: f64 = 92.0;
struct Left(Mutex<f64>);
struct Tabs { active: Mutex<String>, n: Mutex<u32> }
struct Pending(Mutex<HashMap<String, (String, String, String, u64)>>);
#[derive(Serialize, Deserialize, Clone)]
struct Dl { name: String, path: String, ok: bool }

#[derive(Serialize, Deserialize, Clone)]
struct Item { url: String, title: String, #[serde(default)] ts: u64 }
#[derive(Serialize, Deserialize, Clone)]
struct Cred { host: String, user: String, pw: Vec<u8> }

fn dir(a: &AppHandle) -> PathBuf {
    let d = a.path().app_data_dir().unwrap();
    fs::create_dir_all(&d).ok();
    d
}
fn load<T: for<'a> Deserialize<'a> + Default>(a: &AppHandle, n: &str) -> T {
    fs::read(dir(a).join(n)).ok().and_then(|b| serde_json::from_slice(&b).ok()).unwrap_or_default()
}
fn save<T: Serialize>(a: &AppHandle, n: &str, v: &T) {
    fs::write(dir(a).join(n), serde_json::to_vec(v).unwrap()).ok();
}
fn host(w: &Webview) -> String {
    w.url().ok().and_then(|u| u.host_str().map(String::from)).unwrap_or_default()
}
fn cipher() -> Option<Aes256Gcm> {
    let e = keyring::Entry::new("glassbrowser", "master").ok()?;
    let key: Vec<u8> = match e.get_password() {
        Ok(h) => (0..h.len() / 2).map(|i| u8::from_str_radix(&h[2 * i..2 * i + 2], 16).ok()).collect::<Option<Vec<u8>>>()?,
        Err(_) => {
            let k = Aes256Gcm::generate_key(OsRng);
            e.set_password(&k.iter().map(|b| format!("{b:02x}")).collect::<String>()).ok()?;
            k.to_vec()
        }
    };
    Aes256Gcm::new_from_slice(&key).ok()
}
fn now() -> u64 { SystemTime::now().duration_since(UNIX_EPOCH).map(|d| d.as_secs()).unwrap_or(0) }
fn lang(a: &AppHandle) -> String { fs::read_to_string(dir(a).join("lang.txt")).unwrap_or_default().trim().to_string() }
fn relayout(a: &AppHandle) -> Option<()> {
    let w = a.get_window("main")?;
    let s = w.inner_size().ok()?.to_logical::<f64>(w.scale_factor().ok()?);
    let l = *a.state::<Left>().0.lock().unwrap();
    a.get_webview("ui")?.set_size(LogicalSize::new(s.width, if l > 0.0 { s.height } else { TOP })).ok()?;
    for (k, c) in a.webviews() {
        if k.starts_with("tab-") {
            c.set_position(LogicalPosition::new(l, TOP)).ok();
            c.set_size(LogicalSize::new((s.width - l).max(1.0), (s.height - TOP).max(1.0))).ok();
        }
    }
    Some(())
}
fn active(a: &AppHandle) -> Option<Webview> {
    let id = a.state::<Tabs>().active.lock().unwrap().clone();
    a.get_webview(&id)
}

#[tauri::command]
fn navigate(app: AppHandle, url: String) -> Result<(), String> {
    let u = url.parse().map_err(|e| format!("{e}"))?;
    active(&app).ok_or("no view")?.navigate(u).map_err(|e| e.to_string())
}
#[tauri::command]
fn nav_action(app: AppHandle, action: String) {
    let js = match action.as_str() { "back" => "history.back()", "forward" => "history.forward()", _ => "location.reload()" };
    if let Some(c) = active(&app) { c.eval(js).ok(); }
}
#[tauri::command]
fn set_left(app: AppHandle, left: f64, st: State<Left>) { *st.0.lock().unwrap() = left; relayout(&app); }

#[tauri::command]
fn bm_list(app: AppHandle) -> Vec<Item> { load(&app, "bookmarks.json") }
#[tauri::command]
fn bm_toggle(app: AppHandle, url: String, title: String) -> bool {
    let mut v: Vec<Item> = load(&app, "bookmarks.json");
    let had = v.len();
    v.retain(|i| i.url != url);
    let added = v.len() == had;
    if added { v.insert(0, Item { url, title, ts: 0 }); }
    save(&app, "bookmarks.json", &v);
    added
}
#[tauri::command]
fn hist_list(app: AppHandle) -> Vec<Item> { load(&app, "history.json") }
#[tauri::command]
fn hist_clear(app: AppHandle) { save(&app, "history.json", &Vec::<Item>::new()); }

#[tauri::command]
fn visit(app: AppHandle, webview: Webview, title: String) {
    if !webview.label().starts_with("tab-") { return; }
    let url = match webview.url() { Ok(u) => u.to_string(), Err(_) => return };
    let ts = SystemTime::now().duration_since(UNIX_EPOCH).map(|d| d.as_secs()).unwrap_or(0);
    let mut v: Vec<Item> = load(&app, "history.json");
    if v.first().map(|i| i.url != url).unwrap_or(true) {
        v.insert(0, Item { url: url.clone(), title: title.clone(), ts });
        v.truncate(2000);
        save(&app, "history.json", &v);
    }
    app.emit_to("ui", "nav", serde_json::json!({ "id": webview.label(), "url": url, "title": title })).ok();
}

fn store_cred(a: &AppHandle, h: &str, user: &str, pw: &str) -> bool {
    let Some(c) = cipher() else { return false };
    let n = Aes256Gcm::generate_nonce(&mut OsRng);
    let Ok(ct) = c.encrypt(&n, pw.as_bytes()) else { return false };
    let mut blob = n.to_vec();
    blob.extend(ct);
    let mut v: Vec<Cred> = load(a, "creds.json");
    v.retain(|x| !(x.host == h && x.user == user));
    v.push(Cred { host: h.into(), user: user.into(), pw: blob });
    save(a, "creds.json", &v);
    true
}
fn known(a: &AppHandle, h: &str, u: &str, p: &str) -> bool {
    let Some(c) = cipher() else { return false };
    load::<Vec<Cred>>(a, "creds.json").iter().any(|x| x.host == h && x.user == u && x.pw.len() > 12 && {
        let (n, ct) = x.pw.split_at(12);
        c.decrypt(Nonce::from_slice(n), ct).ok().map(|d| d == p.as_bytes()).unwrap_or(false)
    })
}
#[tauri::command]
fn pend_cred(app: AppHandle, webview: Webview, st: State<Pending>, user: String, pw: String) {
    if !webview.label().starts_with("tab-") || pw.is_empty() { return; }
    st.0.lock().unwrap().remove(webview.label());
    let h = host(&webview);
    if h.is_empty() || known(&app, &h, &user, &pw) { return; }
    st.0.lock().unwrap().insert(webview.label().to_string(), (h, user, pw, now()));
}
#[tauri::command]
fn pending_user(webview: Webview, st: State<Pending>) -> Option<String> {
    st.0.lock().unwrap().get(webview.label()).filter(|p| now().saturating_sub(p.3) < 60).map(|p| p.1.clone())
}
#[tauri::command]
fn commit_pending(app: AppHandle, webview: Webview, st: State<Pending>) -> bool {
    let p = st.0.lock().unwrap().remove(webview.label());
    match p { Some((h, u, pw, _)) => store_cred(&app, &h, &u, &pw), None => false }
}
#[tauri::command]
fn drop_pending(webview: Webview, st: State<Pending>) { st.0.lock().unwrap().remove(webview.label()); }
#[tauri::command]
fn get_creds(app: AppHandle, webview: Webview) -> Vec<(String, String)> {
    if !webview.label().starts_with("tab-") { return vec![]; }
    let h = host(&webview);
    let Some(c) = cipher() else { return vec![] };
    load::<Vec<Cred>>(&app, "creds.json").into_iter().filter(|x| x.host == h && x.pw.len() > 12)
        .filter_map(|x| {
            let (n, ct) = x.pw.split_at(12);
            let p = String::from_utf8(c.decrypt(Nonce::from_slice(n), ct).ok()?).ok()?;
            Some((x.user, p))
        }).collect()
}
#[tauri::command]
fn hist_delete(app: AppHandle, url: String, ts: u64) {
    let mut v: Vec<Item> = load(&app, "history.json");
    v.retain(|i| !(i.url == url && i.ts == ts));
    save(&app, "history.json", &v);
}
#[tauri::command]
fn get_lang(app: AppHandle) -> String { lang(&app) }
#[tauri::command]
fn set_lang(app: AppHandle, lang: String) { fs::write(dir(&app).join("lang.txt"), lang).ok(); }
#[tauri::command]
fn cred_list(app: AppHandle) -> Vec<(String, String)> {
    load::<Vec<Cred>>(&app, "creds.json").into_iter().map(|c| (c.host, c.user)).collect()
}
#[tauri::command]
fn cred_delete(app: AppHandle, host: String, user: String) {
    let mut v: Vec<Cred> = load(&app, "creds.json");
    v.retain(|x| !(x.host == host && x.user == user));
    save(&app, "creds.json", &v);
}

fn dl(a: &AppHandle, ev: DownloadEvent) {
    match ev {
        DownloadEvent::Requested { url, destination } => {
            let name = destination.file_name().map(|s| s.to_string_lossy().to_string()).filter(|s| !s.is_empty())
                .unwrap_or_else(|| url.path_segments().and_then(|s| s.last()).unwrap_or("download").to_string());
            let d = a.path().download_dir().unwrap_or_else(|_| dir(a));
            let mut p = d.join(&name);
            let mut i = 1;
            while p.exists() { p = d.join(format!("({i}) {name}")); i += 1; }
            *destination = p.clone();
            let mut v: Vec<Dl> = load(a, "downloads.json");
            v.insert(0, Dl { name, path: p.to_string_lossy().into(), ok: false });
            v.truncate(200);
            save(a, "downloads.json", &v);
        }
        DownloadEvent::Finished { path, success, .. } => {
            let mut v: Vec<Dl> = load(a, "downloads.json");
            if let Some(p) = path {
                let p = p.to_string_lossy().to_string();
                for x in v.iter_mut().filter(|x| x.path == p) { x.ok = success; }
                save(a, "downloads.json", &v);
            }
        }
        _ => {}
    }
    a.emit_to("ui", "dl", ()).ok();
}
fn new_tab(a: &AppHandle, url: &str, activate: bool) -> Result<String, String> {
    let w = a.get_window("main").ok_or("no window")?;
    let tabs = a.state::<Tabs>();
    let id = { let mut n = tabs.n.lock().unwrap(); *n += 1; format!("tab-{n}") };
    let s = w.inner_size().map_err(|e| e.to_string())?.to_logical::<f64>(w.scale_factor().map_err(|e| e.to_string())?);
    let l = *a.state::<Left>().0.lock().unwrap();
    let u = url.parse().map_err(|e| format!("{e}"))?;
    let init = format!("window.__GB_LANG={:?};{}", lang(a), include_str!("inject.js"));
    let h = a.clone();
    let h2 = a.clone();
    let wv = w.add_child(
        WebviewBuilder::new(&id, WebviewUrl::External(u))
            .initialization_script(&init)
            .on_download(move |_, ev| { dl(&h, ev); true })
            .on_new_window(move |nu, _| {
                let (hh, s) = (h2.clone(), nu.to_string());
                tauri::async_runtime::spawn(async move { let _ = new_tab(&hh, &s, false); });
                NewWindowResponse::Deny
            }),
        LogicalPosition::new(l, TOP),
        LogicalSize::new((s.width - l).max(1.0), (s.height - TOP).max(1.0)),
    ).map_err(|e| e.to_string())?;
    if activate { tab_switch(a.clone(), id.clone()); } else { wv.hide().ok(); }
    a.emit_to("ui", "tab", serde_json::json!({ "id": id, "activate": activate, "url": url })).ok();
    Ok(id)
}
#[tauri::command]
async fn tab_new(app: AppHandle, url: Option<String>) -> Result<String, String> {
    new_tab(&app, &url.unwrap_or_else(|| "https://www.google.com".into()), true)
}
#[tauri::command]
fn tab_switch(app: AppHandle, id: String) {
    *app.state::<Tabs>().active.lock().unwrap() = id.clone();
    for (k, w) in app.webviews() {
        if k.starts_with("tab-") { if k == id { w.show().ok(); } else { w.hide().ok(); } }
    }
}
#[tauri::command]
fn tab_close(app: AppHandle, id: String) {
    if id.starts_with("tab-") { if let Some(w) = app.get_webview(&id) { w.close().ok(); } }
}
#[tauri::command]
fn focus_ui(app: AppHandle) { if let Some(w) = app.get_webview("ui") { w.set_focus().ok(); } }
#[tauri::command]
fn dl_list(app: AppHandle) -> Vec<Dl> { load(&app, "downloads.json") }

fn main() {
    tauri::Builder::default()
        .manage(Left(Mutex::new(0.0)))
        .manage(Tabs { active: Mutex::new(String::new()), n: Mutex::new(0) })
        .manage(Pending(Mutex::new(HashMap::new())))
        .invoke_handler(tauri::generate_handler![navigate, nav_action, set_left, bm_list, bm_toggle,
            hist_list, hist_clear, cred_list, cred_delete, get_creds, visit, hist_delete, pend_cred, pending_user, commit_pending, drop_pending, get_lang, set_lang,
            tab_new, tab_switch, tab_close, dl_list, focus_ui])
        .setup(|app| {
            let w = WindowBuilder::new(app, "main").title("Glass Browser").inner_size(1200., 800.).build()?;
            w.add_child(WebviewBuilder::new("ui", WebviewUrl::App("index.html".into())),
                LogicalPosition::new(0., 0.), LogicalSize::new(1200., 800.))?;
            new_tab(app.handle(), "https://www.google.com", true)?;
            let _ = relayout(app.handle());
            let h = app.handle().clone();
            w.on_window_event(move |e| if let WindowEvent::Resized(_) = e { relayout(&h); });
            Ok(())
        })
        .run(tauri::generate_context!())
        .expect("error");
}
