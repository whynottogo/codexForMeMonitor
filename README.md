# Codex Monitor

一个原生 macOS 菜单栏应用，用来监控 `https://codex-for.me/web/api/v1/users/summary` 的使用情况。

项目基于 SwiftUI 构建，支持浅色/深色主题、浏览器扩展自动回填授权、应用内查看关键额度和请求数据，并可打包为可直接运行的 `.app`。

## 功能

- 菜单栏常驻显示，随时查看 Codex 使用情况
- 定时轮询 `summary` 接口，轮询间隔可配置
- 展示今日消费、本月消费、今日 Tokens、今日请求数、卡片余额等信息
- `authorization` 保存在 macOS Keychain，不明文落盘
- 支持通过浏览器扩展自动捕获 `authorization`
- 支持手动粘贴 Bearer Token 作为兜底方案
- 支持浅色、深色主题，并可跟随 macOS 外观自动切换
- 鉴权失败时可自动拉起浏览器重新登录

## 运行环境

- macOS 13 及以上
- Xcode Command Line Tools
- Swift 6.2

## 项目结构

```text
Sources/CodexMonitor/     主应用源码
browser-extension/        Chromium 扩展，用于回传 authorization
scripts/build-app.sh      打包 .app 的脚本
dist/                     产出的 app 包，默认保留，可提交
```

## 本地运行

```bash
swift run
```

## 编译

```bash
swift build
```

## 打包 .app

```bash
zsh scripts/build-app.sh
open dist/CodexMonitor.app
```

## 浏览器扩展安装

1. 打开应用。
2. 点击应用内的“扩展”按钮，打开扩展目录。
3. 在 Chrome、Arc 或 Edge 中打开扩展管理页，并开启开发者模式。
4. 点击“加载已解压的扩展程序”，选择 `browser-extension/`。
5. 回到应用，点击“浏览器”，然后在 `codex-for.me` 完成登录。
6. 当浏览器发起 `https://codex-for.me/web/api/v1/users/summary` 请求时，扩展会把请求头里的 `authorization` 回传给应用。

## 数据与缓存说明

- 授权信息保存在 macOS Keychain 中
- 应用配置保存在 `~/Library/Application Support/CodexMonitor/config.json`
- 仓库中的 `.gitignore` 已排除本地构建缓存和系统垃圾文件
- `dist/` 不会被忽略，适合保留已打包产物
