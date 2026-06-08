# 微信多开 · WeChat Multi-Open (macOS)

一个 **macOS 原生客户端**，一键实现微信多开（同时登录多个微信账号），UI 大气、深色质感。
思路参考 [nullbyte-lab/wechat-multi-open](https://github.com/nullbyte-lab/wechat-multi-open)。

![截图](docs/screenshot.png)

## 下载安装

直接下载 DMG → 打开 → 把「微信多开」拖到「应用程序」即可：

### 👉 [前往 Releases 下载最新版](https://github.com/Taylo0or/wechat-multi-open-mac/releases/latest)

> 适用于 Apple Silicon（arm64）、macOS 13+，需已从微信官网安装原版微信。

**首次打开（重要）**：本 App 未做 Apple 付费公证，从网上下载后系统会拦截。
请在「应用程序」里 **右键点击「微信多开」→ 打开**，弹窗里再点「打开」即可。
若提示「已损坏 / 无法验证」，在「终端」执行下面一行后再打开：

```bash
xattr -dr com.apple.quarantine "/Applications/微信多开.app"
```

## 原理

微信 4.x 在**应用内部**按 Bundle ID 实现了单实例锁 —— `open -n` 或直接 exec 都会被
第二个进程检测到既有实例后自杀，所以传统方法在新版微信上失效。

本工具的做法是为每个实例制作一份**独立副本**（均在用户家目录内完成，**无需 sudo / 管理员密码**）：

1. **APFS 写时复制**克隆 `WeChat.app`（`cp -Rc`，秒级，几乎不额外占磁盘）
2. 改写 `Info.plist` 的 `CFBundleIdentifier` → `com.tencent.xinWeChat2` / `3` / …
3. `xattr -cr` 清除扩展属性（去隔离/签名残留）
4. **保留原版 entitlements 并改写其中的 bundle id**，再 `codesign --force --deep --sign - --entitlements`
   重新签名（详见下文「为什么要保留 entitlements」）

不同 Bundle ID 对应不同的沙盒数据目录，单实例锁互不冲突，于是多个微信得以共存。
克隆体存放在 `~/Applications/WeChatMultiOpen/WeChat-N.app`。

### 为什么要保留 entitlements（关键）

原版微信带有一整套 entitlements：`app-sandbox`、`application-groups`
（`5A4RE8SF68.com.tencent.xinWeChat`）、`application-identifier`、通知相关 mach 服务等。
微信的**未读消息 / Dock 角标状态**依赖 App Group 共享容器与通知权限来维护。

若用最朴素的 `codesign --sign -` 重签名，会把这些 entitlements **全部剥掉**，
导致分身「消息已读、Dock 小红点却清不掉」。

正确做法是：**提取原版 entitlements → 把其中的 `com.tencent.xinWeChat` 改写为
分身专属 id（`com.tencent.xinWeChatN`）→ 带着这份 entitlements 重新签名**。
这样分身既拥有与原版一致的通知/角标权限（角标能正常清除），
又使用各自独立的 App Group 容器（`5A4RE8SF68.com.tencent.xinWeChatN`），互不串数据。

> 早期版本创建的、缺失 entitlements 的旧分身，App 启动时会**自动检测并重新签名修复**
> （不影响登录态，登录数据在按 bundle id 隔离的沙盒容器里，签名不改动它）；
> 修复后需**重启该分身**才生效。

## 功能

- 🟢 **新建分身**：点「新建分身」即弹出设置框，**创建前先选好名称和头像**，确认即创建并启动
- 🌗 **浅色 / 深色 / 跟随系统**：右上角一键切换主题，偏好自动记忆
- 🎨 **自定义图标**：内置 25 个高清图标（微软 Fluent Emoji，构建时从 CDN 拉取），可视化网格任选
- ✏️ **自定义名称**：每个实例可起任意名字（如「工作微信」「私人号」），显示在 Dock 与界面
- 🗑️ **彻底卸载**：退出进程 + 删除 App 副本 + 清理沙盒数据/偏好设置/缓存，**操作前弹窗确认**
- 📋 **实例管理**：列出原版 + 所有克隆体，单独启动 / 退出 / 改名换图标 / 卸载
- 🔴🟢 **实时状态**：每 2 秒检测各实例运行状态与总运行数，卡片显示真实图标
- 🖼️ **大气 UI**：深色渐变 + 微信绿、毛玻璃卡片、透明标题栏、悬停动效

![自定义弹窗](docs/editor.png)

浅色 / 深色主题：

| 浅色 | 深色 |
|---|---|
| ![浅色](docs/theme-light.png) | ![深色](docs/theme-dark.png) |

## 自定义图标 / 改名原理

- **改名**：改写副本 `Info.plist` 的 `CFBundleDisplayName` / `CFBundleName`，重新签名
- **换图标**：`sips` 将所选 PNG 缩放为多尺寸 → `iconutil` 生成 `AppIcon.icns` 覆盖副本图标 →
  重新签名 → `NSWorkspace.setIcon` 刷新 Finder 缓存。选「默认」则拷回原版微信图标
- **图标素材**：构建时由 `build.sh`/预置脚本从 jsdelivr CDN 拉取微软 Fluent Emoji 3D PNG，
  打包进 App 的 `Contents/Resources/Icons`，运行时供选择器展示

## 卸载会清理什么

点击实例的 🗑️ 后弹出确认框，确认后删除（**含聊天记录，不可恢复**）：

```
~/Applications/WeChatMultiOpen/WeChat-N.app     # App 副本
~/Library/Containers/com.tencent.xinWeChatN     # 数据沙盒（聊天记录等）
~/Library/Preferences/com.tencent.xinWeChatN.plist
~/Library/Saved Application State / Caches / HTTPStorages 下对应项
```

## 构建

仅需 **Command Line Tools**（无需完整 Xcode）。Apple Silicon / macOS 13+。

```bash
./build.sh
```

`build.sh` 用 `swiftc` 编译 SwiftUI 源码并手动组装 `.app` Bundle，
图标由 `Tools/make_icon.swift`（CoreGraphics 绘制）+ `iconutil` 生成；
构建完成后会**自动安装到 `/Applications/微信多开.app`**（无写入权限时退回 `~/Applications`），
并注册到 LaunchServices —— 之后即可在**启动台 / 聚焦(⌘空格) / 访达**里搜索「微信多开」打开。

> 构建只清理项目内的 `build/` 目录，**从不**触碰已创建的分身实例
> （实例存放在 `~/Applications/WeChatMultiOpen/`）。

## 使用

1. 打开「微信多开」
2. **新建分身**：点 **新建分身** → 在弹窗里**填名称、选头像** → 创建并启动
3. **改名/换图标**：实例卡片点 ✎（滑杆）按钮，随时修改名称与图标
4. **卸载**：实例卡片点 🗑️ → 弹窗确认后彻底删除该实例及其数据
5. **切换主题**：右上角三段控件，浅色 / 深色 / 跟随系统
6. 每个实例都是独立微信，可分别扫码登录不同账号

> 首次启动某个克隆体时，微信会以全新身份初始化（需重新登录）。
> 改名/换图标只写入磁盘并重新签名，**不会动正在运行的实例**；
> 若该实例正在运行，改动会在下次启动时生效（界面卡片图标会立即刷新）。
> 编辑弹窗会自动选中该实例当前的图标，所以「只改名字」不会动到图标。

## 项目结构

```
Sources/
  WeChatMultiOpenApp.swift   # @main 入口、窗口外观
  MultiOpenEngine.swift      # 多开核心引擎（克隆/改名/换图标/签名/启动/停止/卸载/检测）
  ContentView.swift          # 主界面 + 实例卡片 + 卸载确认弹窗
  EditorSheet.swift          # 自定义弹窗（名称输入 + 图标网格选择）+ 图标库
  IconViews.swift            # 矢量绘制的 Logo / 兜底图标
  Theme.swift                # 配色与按钮样式
Tools/
  make_icon.swift            # 生成 App 自身图标 AppIcon.icns
Resources/Icons/             # 25 个内置可选图标（Fluent Emoji，从 CDN 拉取）
build.sh                     # 编译 + 打包（含拷贝图标库进 bundle）
```

## 说明

- 本工具仅复制本机已安装的微信、修改副本的 Bundle ID 并本地签名，**不修改原版微信、不触碰网络协议**，纯属本地多开便利工具。
- 所有操作均在 `~/Applications` 与用户沙盒目录内进行，可随时删除克隆体彻底还原。
