fn main() {
    // 关于窗显示壳语言版本：编译期取 rustc 版本，注入为环境变量
    let rustc = std::env::var("RUSTC").unwrap_or_else(|_| "rustc".into());
    let version = std::process::Command::new(rustc)
        .arg("--version")
        .output()
        .ok()
        .and_then(|o| String::from_utf8(o.stdout).ok())
        .unwrap_or_default();
    println!("cargo:rustc-env=HELLO_RUSTC_VERSION={}", version.trim());
    tauri_build::build()
}
