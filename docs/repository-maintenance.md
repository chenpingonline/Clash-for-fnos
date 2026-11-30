# 仓库维护 / Repository maintenance

## 版本与源码

1. 修改公共功能时，在 Clash-Manager 更新 `VERSION` 和 `CHANGELOG.md`，运行 `./scripts/sync-version.sh` 并验证改动，将代码和版本记录一起提交。仅改 fnOS 图标、生命周期或其他打包文件时，可继续使用原有公共提交。
2. 采用新的公共提交时，运行 `./scripts/update-upstream.sh <完整的40位提交SHA>`。该脚本从配置的远端获取提交，读取该提交的 `VERSION`，同时写入锁文件的版本和 SHA。若公共提交仅在本地，可在锁文件中同时填写这两个值，并设置 `CLASH_SHARED_SOURCE` 指向 HEAD 与锁定 SHA 相同的干净仓库。
3. 构建新版 FPK 前，递增 `fpk/manifest` 的补丁版本（指定版本时使用指定值），并更新本仓库的 `CHANGELOG.md`。构建脚本只在临时导出的公共源码中注入 FPK 版本、日志和图标。

## fnOS 图标

`fpk/app/ui/images/icons/manifest.json` 定义可选图标及默认 ID。更新默认「星环猫」的图稿时，按用途同步以下文件。桌面入口使用 `fpk/app/ui/config` 中的图标路径。

| 用途 | 64 px | 256 px |
| --- | --- | --- |
| 应用中心 | — | `fpk/ICON.PNG`、`fpk/ICON_256.PNG` |
| 应用当前图标的初始资源 | `fpk/app/ui/images/icon_64.png` | `fpk/app/ui/images/icon_256.png` |
| 「星环猫」选项和默认桌面入口 | `fpk/app/ui/images/icons/cat-orbit_64.png` | `fpk/app/ui/images/icons/cat-orbit_256.png` |

## 构建、审计与发布

从本仓库根目录依次执行以下命令。

```bash
./scripts/check.sh
./scripts/build-manual.sh x86
./scripts/build-manual.sh arm
./scripts/build-manual.sh all
python3 scripts/audit-fpk.py
```

审计完成后，在 `dist/` 的 `*_build-audit.json` 中核对三种架构的 FPK 版本、公共源码版本和完整 SHA。GitHub Release 仅上传三个 `.fpk`；每包的 `.sha256` 和审计报告保留在本地。Git 推送、FPK 发布和 Docker 镜像发布分别按需执行。

## English

For shared-code changes, update the Clash-Manager version and changelog, run its version sync and checks, and commit them with the code. Pin that commit and its exact version together in `upstream.lock`. Packaging-only changes can reuse the existing pin. Update the FPK manifest version and matching fnOS changelog for a new package. Run the checks, three serial builds and audit shown above. Verify the package version and shared source in the audit report. Upload only the three FPKs to a GitHub Release. Keep the checksum files and audit report in `dist/`.
