import Foundation
import AppKit
import SwiftUI

// MARK: - Model

/// 一个微信实例：原版 (index = 1) 或克隆体 (index >= 2)
struct WeChatInstance: Identifiable, Hashable {
    var index: Int          // 1 = 原版，2/3/... = 克隆
    var displayName: String
    var bundleID: String
    var appPath: String
    var isOriginal: Bool
    var iconKey: String = "default"   // 当前所用图标（IconLibrary 的 id）

    var id: String { bundleID }
    var existsOnDisk: Bool { FileManager.default.fileExists(atPath: appPath) }
}

// MARK: - Engine

/// 微信多开核心引擎。
///
/// 原理（参考 nullbyte-lab/wechat-multi-open）：
/// 微信 4.x 在「应用内部」按 Bundle ID 做单实例锁，`open -n` / 直接 exec 都会被
/// 第二个进程检测到既有实例后自杀。解决办法是为每个实例制作一份独立副本：
///   1. APFS 写时复制克隆 WeChat.app（秒级，几乎不占磁盘）
///   2. 改写 Info.plist 的 CFBundleIdentifier → com.tencent.xinWeChat{n}
///   3. xattr -cr 清除扩展属性（去除隔离/签名残留）
///   4. codesign --force --deep --sign - 进行 ad-hoc 重签名
/// 不同 Bundle ID 对应不同沙盒数据目录，单实例锁互不冲突，于是可以共存。
/// 所有操作都在用户家目录 (~/Applications) 内完成，无需 sudo。
@MainActor
final class MultiOpenEngine: ObservableObject {

    static let originalBundleID = "com.tencent.xinWeChat"
    static let bundlePrefix = "com.tencent.xinWeChat"

    @Published var originalPath = "/Applications/WeChat.app"
    @Published var originalVersion = "—"
    @Published var instances: [WeChatInstance] = []
    @Published var runningBundleIDs: Set<String> = []
    @Published var busy = false
    @Published var busyMessage = ""
    @Published var statusLine = "就绪"
    @Published var revision = 0   // 每次 refresh 自增，用于强制刷新图标缓存

    /// 克隆体存放目录：~/Applications/WeChatMultiOpen
    var cloneDir: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications/WeChatMultiOpen", isDirectory: true)
    }

    private var pollTimer: Timer?

    init() {
        try? FileManager.default.createDirectory(at: cloneDir, withIntermediateDirectories: true)
        refresh()
        startPolling()
        // 启动时一次性修复早期版本遗留的、缺失通知/角标权限的分身
        Task { await repairEntitlementsIfNeeded() }
    }

    deinit { pollTimer?.invalidate() }

    // MARK: 运行状态轮询

    private func startPolling() {
        pollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshRunning() }
        }
    }

    func refreshRunning() {
        let apps = NSWorkspace.shared.runningApplications
        runningBundleIDs = Set(apps.compactMap { $0.bundleIdentifier }
            .filter { $0.hasPrefix(Self.bundlePrefix) })
    }

    func isRunning(_ inst: WeChatInstance) -> Bool { runningBundleIDs.contains(inst.bundleID) }

    var runningCount: Int { runningBundleIDs.count }

    // MARK: 扫描磁盘构建实例列表

    func refresh() {
        var list: [WeChatInstance] = []

        // 原版
        let origExists = FileManager.default.fileExists(atPath: originalPath)
        originalVersion = origExists ? readVersion(appPath: originalPath) : "未安装"
        list.append(WeChatInstance(
            index: 1,
            displayName: "微信（原版）",
            bundleID: Self.originalBundleID,
            appPath: originalPath,
            isOriginal: true))

        // 克隆体
        let fm = FileManager.default
        if let entries = try? fm.contentsOfDirectory(at: cloneDir,
                                                     includingPropertiesForKeys: nil) {
            let clones = entries
                .filter { $0.pathExtension == "app" && $0.lastPathComponent.hasPrefix("WeChat-") }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            for url in clones {
                let plist = url.appendingPathComponent("Contents/Info.plist").path
                let idx = Int(extractIndex(url.lastPathComponent)) ?? 0
                let bid = readPlist(plist, key: "CFBundleIdentifier")
                    ?? Self.bundlePrefix + extractIndex(url.lastPathComponent)
                let name = readPlist(plist, key: "CFBundleDisplayName") ?? "微信 \(idx)"
                let iconKey = readPlist(plist, key: "MOIconKey") ?? "default"
                list.append(WeChatInstance(
                    index: idx,
                    displayName: name,
                    bundleID: bid,
                    appPath: url.path,
                    isOriginal: false,
                    iconKey: iconKey))
            }
        }

        instances = list.sorted { $0.index < $1.index }
        revision += 1
        refreshRunning()
    }

    private func extractIndex(_ name: String) -> String {
        // WeChat-3.app -> "3"
        name.replacingOccurrences(of: "WeChat-", with: "")
            .replacingOccurrences(of: ".app", with: "")
    }

    /// 下一个可用编号（>=2）
    func nextIndex() -> Int {
        let used = Set(instances.map { $0.index })
        var n = 2
        while used.contains(n) { n += 1 }
        return n
    }

    // MARK: 创建克隆实例

    /// 创建 count 个新实例（不启动）
    func createInstances(count: Int) async {
        guard FileManager.default.fileExists(atPath: originalPath) else {
            statusLine = "未找到原版微信：\(originalPath)"
            return
        }
        busy = true
        defer { busy = false; busyMessage = "" }

        for i in 0..<count {
            let idx = nextIndex()
            busyMessage = "正在创建 微信 \(idx)（\(i + 1)/\(count)）…"
            let ok = await createClone(index: idx)
            if !ok {
                statusLine = "创建 微信 \(idx) 失败，请查看日志"
                refresh()
                return
            }
            refresh()
        }
        statusLine = "已创建 \(count) 个实例"
    }

    /// 创建一个新实例并立即应用自定义名称与图标
    func createCustom(name: String, iconID: String, iconPNGPath: String?) async {
        guard FileManager.default.fileExists(atPath: originalPath) else {
            statusLine = "未找到原版微信：\(originalPath)"; return
        }
        busy = true
        defer { busy = false; busyMessage = "" }
        let idx = nextIndex()
        busyMessage = "正在创建 \(name)…"
        guard await createClone(index: idx) else {
            statusLine = "创建失败，请查看日志"; refresh(); return
        }
        refresh()
        if let inst = instances.first(where: { $0.index == idx }) {
            busyMessage = "正在应用名称与图标…"
            await applyCustomization(inst, name: name, iconID: iconID, iconPNGPath: iconPNGPath)
        }
        statusLine = "已创建 \(name)"
    }

    /// 修改已有实例的名称与图标。不会重启正在运行的实例，改动在下次启动时生效。
    func customize(_ inst: WeChatInstance, name: String, iconID: String, iconPNGPath: String?) async {
        guard !inst.isOriginal else { return }
        busy = true
        defer { busy = false; busyMessage = "" }
        busyMessage = "正在应用名称与图标…"
        let wasRunning = isRunning(inst)
        await applyCustomization(inst, name: name, iconID: iconID, iconPNGPath: iconPNGPath)
        let safe = sanitizeName(name)
        statusLine = wasRunning
            ? "已更新「\(safe)」，重启该实例后名称/图标生效"
            : "已更新「\(safe)」"
    }

    /// 应用名称 + 图标并重新签名。iconPNGPath 为 nil 表示恢复原版图标。
    /// 仅写盘 + 重签名，不杀进程、不重启；运行中的实例改动在下次启动时生效。
    private func applyCustomization(_ inst: WeChatInstance, name: String,
                                    iconID: String, iconPNGPath: String?) async {
        let app = inst.appPath
        let safeName = sanitizeName(name).isEmpty ? "微信 \(inst.index)" : sanitizeName(name)

        var script = """
        set -e
        APP=\(shellQuote(app))
        if /usr/libexec/PlistBuddy -c "Print :CFBundleDisplayName" "$APP/Contents/Info.plist" >/dev/null 2>&1; then
          /usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName \(safeName)" "$APP/Contents/Info.plist"
        else
          /usr/libexec/PlistBuddy -c "Add :CFBundleDisplayName string \(safeName)" "$APP/Contents/Info.plist"
        fi
        if /usr/libexec/PlistBuddy -c "Print :MOIconKey" "$APP/Contents/Info.plist" >/dev/null 2>&1; then
          /usr/libexec/PlistBuddy -c "Set :MOIconKey \(iconID)" "$APP/Contents/Info.plist"
        else
          /usr/libexec/PlistBuddy -c "Add :MOIconKey string \(iconID)" "$APP/Contents/Info.plist"
        fi
        /usr/libexec/PlistBuddy -c "Set :CFBundleIconFile AppIcon" "$APP/Contents/Info.plist" 2>/dev/null || true

        """
        if let png = iconPNGPath {
            script += """
            ICONSET="$(mktemp -d)/AppIcon.iconset"
            mkdir -p "$ICONSET"
            for sz in 16 32 128 256 512; do
              sips -z $sz $sz \(shellQuote(png)) --out "$ICONSET/icon_${sz}x${sz}.png" >/dev/null
              d=$((sz * 2))
              sips -z $d $d \(shellQuote(png)) --out "$ICONSET/icon_${sz}x${sz}@2x.png" >/dev/null
            done
            iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
            rm -rf "$(dirname "$ICONSET")"

            """
        } else {
            script += """
            cp -f \(shellQuote(originalPath + "/Contents/Resources/AppIcon.icns")) "$APP/Contents/Resources/AppIcon.icns"

            """
        }
        script += signScript(appRef: "\"$APP\"", index: inst.index)
        _ = await runShell(script)

        // 刷新 Finder/Dock 图标缓存
        if let png = iconPNGPath, let img = NSImage(contentsOfFile: png) {
            NSWorkspace.shared.setIcon(img, forFile: app, options: [])
        } else {
            NSWorkspace.shared.setIcon(nil, forFile: app, options: [])
        }
        refresh()
    }

    /// 创建单个克隆并返回是否成功
    @discardableResult
    private func createClone(index: Int) async -> Bool {
        let dst = cloneDir.appendingPathComponent("WeChat-\(index).app").path
        let bid = "\(Self.bundlePrefix)\(index)"
        let src = originalPath

        let script = """
        set -e
        SRC=\(shellQuote(src))
        DST=\(shellQuote(dst))
        BID=\(shellQuote(bid))
        rm -rf "$DST"
        # APFS 写时复制；非 APFS 自动回退到普通复制
        cp -Rc "$SRC" "$DST" 2>/dev/null || cp -R "$SRC" "$DST"
        /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $BID" "$DST/Contents/Info.plist"
        /usr/libexec/PlistBuddy -c "Set :CFBundleName WeChat\(index)" "$DST/Contents/Info.plist" 2>/dev/null || true
        if /usr/libexec/PlistBuddy -c "Print :CFBundleDisplayName" "$DST/Contents/Info.plist" >/dev/null 2>&1; then
          /usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName 微信 \(index)" "$DST/Contents/Info.plist"
        else
          /usr/libexec/PlistBuddy -c "Add :CFBundleDisplayName string 微信 \(index)" "$DST/Contents/Info.plist"
        fi
        \(signScript(appRef: "\"$DST\"", index: index))
        """

        let result = await runShell(script)
        return result.exitCode == 0
    }

    /// 生成「清扩展属性 + 重签名」脚本片段。
    ///
    /// 关键：保留原版微信的完整 entitlements（沙盒 / App Group / 通知相关 mach 服务），
    /// 同时把其中的 bundle id 改写为分身专属 id（com.tencent.xinWeChat{N}），
    /// 使分身既拥有与原版一致的权限（通知、未读角标才能正常清除），
    /// 又使用各自独立的 App Group 容器，互不串数据。
    /// 若提取 entitlements 失败则回退到普通 ad-hoc 签名。
    private func signScript(appRef: String, index: Int) -> String {
        """
        ENT="$(mktemp).plist"
        codesign -d --entitlements - --xml \(shellQuote(originalPath)) 2>/dev/null > "$ENT" || true
        xattr -cr \(appRef)
        if [ -s "$ENT" ]; then
          sed -i '' 's/com\\.tencent\\.xinWeChat/com.tencent.xinWeChat\(index)/g' "$ENT"
          codesign --force --deep --sign - --entitlements "$ENT" \(appRef)
        else
          codesign --force --deep --sign - \(appRef)
        fi
        rm -f "$ENT"
        """
    }

    /// 检查并修复缺失 entitlements 的旧分身（早期版本签名时剥掉了通知/角标权限）。
    /// 重签名不影响登录态（登录数据存于按 bundle id 隔离的沙盒容器，签名不改动它）。
    func repairEntitlementsIfNeeded() async {
        let clones = instances.filter { !$0.isOriginal && $0.existsOnDisk }
        var repaired = 0
        for inst in clones {
            let check = await runShell(
                "codesign -d --entitlements - --xml \(shellQuote(inst.appPath)) 2>/dev/null "
                + "| grep -c application-groups || true")
            let hasGroups = (Int(check.output.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0) > 0
            if hasGroups { continue }
            busy = true
            busyMessage = "正在修复「\(inst.displayName)」的通知/角标权限…"
            _ = await runShell(signScript(appRef: shellQuote(inst.appPath), index: inst.index))
            repaired += 1
        }
        busy = false
        busyMessage = ""
        if repaired > 0 {
            statusLine = "已修复 \(repaired) 个分身的通知/角标权限，重启这些分身后生效"
        }
    }

    // MARK: 启动 / 停止 / 删除

    func launch(_ inst: WeChatInstance) {
        guard inst.existsOnDisk else { statusLine = "实例不存在"; return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        p.arguments = ["-n", inst.appPath]
        try? p.run()
        statusLine = "已启动 \(inst.displayName)"
        Task { try? await Task.sleep(nanoseconds: 1_500_000_000); refreshRunning() }
    }

    func stop(_ inst: WeChatInstance) {
        let apps = NSWorkspace.shared.runningApplications
            .filter { $0.bundleIdentifier == inst.bundleID }
        apps.forEach { $0.terminate() }
        statusLine = "已退出 \(inst.displayName)"
        Task { try? await Task.sleep(nanoseconds: 800_000_000); refreshRunning() }
    }

    /// 卸载实例：退出进程，删除 App 副本及其所有本地数据（聊天记录/缓存/偏好设置）
    func uninstall(_ inst: WeChatInstance) {
        guard !inst.isOriginal else { return }
        stop(inst)
        let bid = inst.bundleID
        let home = FileManager.default.homeDirectoryForCurrentUser
        let targets = [
            inst.appPath,
            home.appendingPathComponent("Library/Containers/\(bid)").path,
            home.appendingPathComponent("Library/Preferences/\(bid).plist").path,
            home.appendingPathComponent("Library/Saved Application State/\(bid).savedState").path,
            home.appendingPathComponent("Library/Caches/\(bid)").path,
            home.appendingPathComponent("Library/HTTPStorages/\(bid)").path,
            home.appendingPathComponent("Library/WebKit/\(bid)").path,
            home.appendingPathComponent("Library/Application Scripts/\(bid)").path,
        ]
        for t in targets { try? FileManager.default.removeItem(atPath: t) }
        statusLine = "已卸载 \(inst.displayName)"
        refresh()
    }

    /// 卸载时将清理的本地数据路径（用于在确认弹窗中展示）
    func dataPaths(for inst: WeChatInstance) -> [String] {
        let bid = inst.bundleID
        return [
            "副本 App：\(inst.appPath)",
            "数据沙盒：~/Library/Containers/\(bid)",
            "偏好设置：~/Library/Preferences/\(bid).plist",
        ]
    }

    /// 一键启动全部已存在的实例（含原版）
    func launchAll() {
        for inst in instances where inst.existsOnDisk && !isRunning(inst) {
            launch(inst)
        }
    }

    // MARK: 工具

    private func readVersion(appPath: String) -> String {
        let plist = appPath + "/Contents/Info.plist"
        return readPlist(plist, key: "CFBundleShortVersionString") ?? "—"
    }

    private func readPlist(_ path: String, key: String) -> String? {
        guard let data = FileManager.default.contents(atPath: path),
              let obj = try? PropertyListSerialization.propertyList(from: data, format: nil),
              let dict = obj as? [String: Any] else { return nil }
        return dict[key] as? String
    }

    private func shellQuote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// 过滤名称中会破坏 shell/PlistBuddy 的字符
    private func sanitizeName(_ s: String) -> String {
        s.replacingOccurrences(of: "\"", with: "")
            .replacingOccurrences(of: "\\", with: "")
            .replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: "`", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    struct ShellResult { let exitCode: Int32; let output: String }

    private func runShell(_ script: String) async -> ShellResult {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/bin/zsh")
                p.arguments = ["-c", script]
                let pipe = Pipe()
                p.standardOutput = pipe
                p.standardError = pipe
                do {
                    try p.run()
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    p.waitUntilExit()
                    let out = String(data: data, encoding: .utf8) ?? ""
                    cont.resume(returning: ShellResult(exitCode: p.terminationStatus, output: out))
                } catch {
                    cont.resume(returning: ShellResult(exitCode: -1, output: error.localizedDescription))
                }
            }
        }
    }
}
