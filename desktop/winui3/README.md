# HelloTime Pro · WinUI 3 原生桌面端（待建）

时间胶囊应用的 Windows 原生客户端，设计见 [`docs/06-desktop-native.md`](../../docs/06-desktop-native.md)（原生组最后实现）。

本目录目前只有从旧版保留的**远程构建脚本**（WinUI 3 只能在 Windows 上编译，代码留在 Mac 仓库，经 SSH 驱动远端 Windows 主机）：

- `build`：tar-over-ssh 同步源码到远端，远端 `dotnet build`（`-p:RuntimeIdentifier=win-x64` + `WindowsAppSDKSelfContained=true`）。
- `run`：反向 SSH 隧道（远端 `127.0.0.1:9080` ⇄ 本机 `:9080`）+ `schtasks` 在远端交互桌面拉起 exe，前台保持，退出时清理。
- `remote.env.example`：远端主机配置模板；实际的 `remote.env` 已 gitignore。

脚本里的工程名（`HelloTimePro.exe`）沿用 M5 旧工程，新工程建好时一并调整。远程构建的坑（pin `WindowsSdkPackageVersion`、macOS tar 的 `._*` 文件、C# 编译错误伪装成 XAML 错误等）见脚本注释与 git 历史里的旧版 `TECHNICAL_GUIDE.md`。
