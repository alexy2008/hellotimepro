# HelloTime Pro Admin · WinUI 3（待建）

管理控制台的 Windows 原生客户端，P3 阶段开发，设计见 [`docs/06-admin-console.md`](../../docs/06-admin-console.md)。

本目录目前只有从已废弃的 `desktop/winui3`（M5 用户端复刻，2026-11-28 删除，代码见 git 历史）迁来的**远程构建脚本**：

- `build`：tar-over-ssh 同步源码到远端 Windows 主机，远端 `dotnet build`（`-p:RuntimeIdentifier=win-x64` + `WindowsAppSDKSelfContained=true`）。
- `run`：反向 SSH 隧道 + `schtasks` 在远端交互桌面拉起 exe，前台保持，退出时清理。
- `remote.env.example`：远端主机配置模板；实际的 `remote.env` 已 gitignore。

脚本里的工程名（`HelloTimePro.exe`）和远端目录沿用旧工程，P3 建新工程时一并调整。远程构建的坑（pin `WindowsSdkPackageVersion`、macOS tar 的 `._*` 文件等）见脚本注释和 git 历史里的 `desktop/winui3/TECHNICAL_GUIDE.md`。
