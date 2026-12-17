fn main() {
    let cmds = &["navigate", "nav_action", "set_left", "bm_list", "bm_toggle", "hist_list",
        "hist_clear", "cred_list", "cred_delete", "save_cred", "get_creds", "visit",
        "tab_new", "tab_switch", "tab_close", "dl_list", "focus_ui"];
    tauri_build::try_build(
        tauri_build::Attributes::new()
            .app_manifest(tauri_build::AppManifest::new().commands(cmds)),
    )
    .unwrap();
}
