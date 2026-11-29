## About this copy

This repository is a copy of [Canary233/PVE_Manager](https://github.com/Canary233/PVE_Manager) by Canary233, released under the MIT licence. The `LICENSE` file is kept unchanged. Credit for all application code goes to the original author.

- Upstream version: v1.0.2, commit `6b4dde7`.
- What changed: only `REVIEW.md` (a security review), this section, and the release workflow in `.github/workflows/` (the old build-on-push workflow was removed; the release workflow now runs only on `v*` tags and no longer builds Windows). No application code was changed.

### CI and releases

Builds run only on `v*` tags (or a manual run) and need these repository secrets: `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`.

To make a release: `git tag v1.0.2-r1 && git push origin v1.0.2-r1`, or GitHub > Releases > Draft new release with a new `v...` tag. The signed APKs and `SHA256SUMS.txt` then appear on that Release page.

### Rebuilding locally

Use the `ghcr.io/cirruslabs/flutter:stable` image (Flutter 3.44, linux/amd64), with your own keystore described in `android/key.properties` (not in this repo, mounted at `/secrets`):

```
docker run --rm --platform linux/amd64 -v "$PWD":/src -v ~/secrets:/secrets:ro \
  -e GRADLE_OPTS="-Xmx3g" -w /src ghcr.io/cirruslabs/flutter:stable bash -c '
git config --global --add safe.directory "*"
flutter pub get
flutter build apk --release --split-per-abi --target-platform android-arm64'
```

The APK is at `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`.

---

# PVE Manager

PVE Manager 是一款基于 Flutter 的 Proxmox VE 管理客户端，支持 Android 和
Windows。提供节点、虚拟机、容器和存储的集中管理，并内置适合日常运维的终端。

## 截图

| 服务器列表 | 添加服务器 |
| --- | --- |
| ![服务器列表](docs/screenshots/home.png) | ![添加服务器](docs/screenshots/add-server.png) |

| 服务器概览 | 节点详情 |
| --- | --- |
| ![服务器概览](docs/screenshots/dashboard.png) | ![节点详情](docs/screenshots/node.png) |

| 虚拟机详情 | 节点终端 |
| --- | --- |
| ![虚拟机详情](docs/screenshots/guest.png) | ![节点终端](docs/screenshots/terminal.png) |

## 功能

- 支持管理多个 Proxmox VE 服务器配置。
- 支持账号密码登录、PVE 二步验证和 API 令牌登录。
- 查看集群资源、节点、虚拟机、容器和存储。连接服务器后即可进入对应管理页面。
- 查看节点 CPU、内存、交换分区、根分区、系统负载、CPU 频率、CPU 温度和硬盘温度。
- 查看 CPU、内存、网络和磁盘使用情况历史图表。
- 启动、停止、关机和重启虚拟机、容器及节点。
- 查看虚拟机和容器硬件配置，并编辑受支持的配置项。
- 分页查看节点任务和系统日志，并支持刷新。
- 提供节点、虚拟机和容器终端，支持本地字符渲染、文本选择、复制、粘贴、系统键盘控制及
  JuiceSSH 风格快捷键。
- 支持自签名 Proxmox 证书和可配置的自动刷新间隔。
- 可从 GitHub Releases 检查 Android 和 Windows 的最新版本并下载更新。
- 使用 Material 3 设计，并在支持的平台使用动态取色。

## 许可证

本项目采用 [MIT License](LICENSE) 开源。
