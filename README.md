# Codex Monitor

一个原生 macOS 菜单栏应用，用来监控 `https://codex-for.me/web/api/v1/users/summary` 的使用情况。

项目基于 SwiftUI 构建，支持浅色/深色主题、浏览器扩展自动回填授权、应用内查看关键额度和请求数据，并可打包为可直接运行的 `.app`。

我已经打包好了，你可以直接运行 dist 文件夹下CodexMonitor即可。你也可以自己编译打包。

顶部状态栏，图标旁边可以展示今日剩余余额，也可以隐藏

<img src="https://raw.githubusercontent.com/whynottogo/picgoRe/dev/20260313205115558.png" width="30%" height="30%">


## 功能

- 菜单栏常驻显示，随时查看 Codex 使用情况
- 定时轮询 `summary` 接口，轮询间隔可配置
- 展示今日消费、本月消费、今日 Tokens、今日请求数、卡片余额等信息
- `authorization` 保存在 macOS Keychain，不明文落盘
- 支持通过浏览器扩展自动捕获 `authorization`
- 支持手动粘贴 Bearer Token 作为兜底方案
- 支持浅色、深色主题，并可跟随 macOS 外观自动切换
- 鉴权失败时可自动拉起浏览器重新登录

注意：轮询间隔一定要设置为 120s 以上，否则会频繁请求导致被封 ip<br>
注意：轮询间隔一定要设置为 120s 以上，否则会频繁请求导致被封 ip<br>
注意：轮询间隔一定要设置为 120s 以上，否则会频繁请求导致被封 ip

## 最简单使用方式

1. 打开https://codex-for.me/dashboard.html，然后登录
2. 按 F12，打开监听器，或者右键，选择<检查>
3. 找到summary 请求，复制Authorization的值，Bearer 开头的，全部复制

<img src="https://raw.githubusercontent.com/whynottogo/picgoRe/dev/20260313210028686.png" width="30%" height="30%">

4. 把 Bearer 开头的字符串复制到授权令牌下面的输入框中，再点击下面的保存

<img src="https://raw.githubusercontent.com/whynottogo/picgoRe/dev/20260313210205828.png" width="30%" height="30%"/>

5. 滚动回到头部，点击刷新就行了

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

1. 打开应用，双击 dist 文件夹下CodexMonitor即可。

<img src="https://raw.githubusercontent.com/whynottogo/picgoRe/dev/20260313205011918.png" width="30%" height="30%">

2. 点击应用内的“扩展”按钮，打开扩展文件夹目录。

<img src="https://raw.githubusercontent.com/whynottogo/picgoRe/dev/20260313204850660.png" width="30%" height="30%">

3. 在 Chrome、Arc 或 Edge 中打开扩展管理页，并开启开发者模式。也可以输入 url，例如 edge 的扩展管理页地址：edge://extensions/

<img src="https://raw.githubusercontent.com/whynottogo/picgoRe/dev/20260313204809129.png" width="30%" height="30%">

4. 打开开发者模式

<img src="https://raw.githubusercontent.com/whynottogo/picgoRe/dev/20260313204646586.png" width="50%" height="50%">

5. 点击“加载已解压的扩展程序”，选择 `browser-extension/`文件夹。

<img src="https://raw.githubusercontent.com/whynottogo/picgoRe/dev/20260313204921319.png" width="50%" height="50%">

6. 回到应用，点击“浏览器”，然后在 `codex-for.me` 完成登录。
7. 当浏览器发起 `https://codex-for.me/web/api/v1/users/summary` 请求时，扩展会把请求头里的 `authorization` 回传给应用。

## 数据与缓存说明

- 授权信息保存在 macOS Keychain 中
- 应用配置保存在 `~/Library/Application Support/CodexMonitor/config.json`
- 仓库中的 `.gitignore` 已排除本地构建缓存和系统垃圾文件
- `dist/` 不会被忽略，适合保留已打包产物
