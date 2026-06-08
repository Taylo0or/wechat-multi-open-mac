import SwiftUI
import AppKit

struct ContentView: View {
    @StateObject private var engine = MultiOpenEngine()
    @AppStorage("themeMode") private var themeModeRaw = ThemeMode.system.rawValue
    @State private var hoverID: String? = nil
    @State private var editorPresented = false
    @State private var editingInstance: WeChatInstance? = nil
    @State private var uninstallTarget: WeChatInstance? = nil

    private var themeMode: ThemeMode { ThemeMode(rawValue: themeModeRaw) ?? .system }

    var body: some View {
        ZStack {
            Theme.backgroundGradient.ignoresSafeArea()
            // 背景柔光
            Circle()
                .fill(Theme.accent.opacity(0.18))
                .frame(width: 420, height: 420)
                .blur(radius: 140)
                .offset(x: -200, y: -260)
                .allowsHitTesting(false)

            VStack(spacing: 0) {
                header
                Divider().overlay(Theme.cardStroke)
                quickBar
                instancesList
                footer
            }
        }
        .frame(minWidth: 720, minHeight: 600)
        .preferredColorScheme(themeMode.scheme)
        .onAppear { themeMode.applyToApp() }
        .onChange(of: themeModeRaw) { _ in themeMode.applyToApp() }
        .sheet(isPresented: $editorPresented) {
            EditorSheet(engine: engine, editing: editingInstance, isPresented: $editorPresented)
        }
        .alert("确认卸载「\(uninstallTarget?.displayName ?? "")」？",
               isPresented: Binding(get: { uninstallTarget != nil },
                                    set: { if !$0 { uninstallTarget = nil } })) {
            Button("取消", role: .cancel) { uninstallTarget = nil }
            Button("确认卸载", role: .destructive) {
                if let t = uninstallTarget { engine.uninstall(t) }
                uninstallTarget = nil
            }
        } message: {
            Text("将退出该微信并彻底删除以下内容，包括聊天记录，操作不可恢复：\n\n"
                 + (uninstallTarget.map { engine.dataPaths(for: $0).joined(separator: "\n") } ?? ""))
        }
    }

    // MARK: 顶部标题

    private var header: some View {
        HStack(spacing: 16) {
            AppLogo().frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text("微信多开")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(Theme.textPrimary)
                Text("WeChat Multi-Open · 原版 v\(engine.originalVersion)")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textSecondary)
            }
            Spacer()
            themeToggle
            runningPill
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 22)
    }

    // 浅色 / 深色 / 跟随系统 三段切换
    private var themeToggle: some View {
        HStack(spacing: 2) {
            ForEach(ThemeMode.allCases, id: \.rawValue) { mode in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { themeModeRaw = mode.rawValue }
                } label: {
                    Image(systemName: mode.icon)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(themeMode == mode ? .white : Theme.textSecondary)
                        .frame(width: 30, height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(themeMode == mode ? AnyShapeStyle(Theme.accentGradient)
                                                        : AnyShapeStyle(Color.clear)))
                }
                .buttonStyle(.plain)
                .help(mode.label)
            }
        }
        .padding(3)
        .background(Capsule(style: .continuous).fill(Theme.fill)
            .overlay(Capsule().stroke(Theme.cardStroke, lineWidth: 1)))
    }

    private var runningPill: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(engine.runningCount > 0 ? Theme.accent : Theme.textSecondary)
                .frame(width: 8, height: 8)
                .shadow(color: engine.runningCount > 0 ? Theme.accent : .clear, radius: 5)
            Text("\(engine.runningCount) 个运行中")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(Theme.textPrimary)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(Capsule().fill(Theme.fill)
            .overlay(Capsule().stroke(Theme.cardStroke, lineWidth: 1)))
    }

    // MARK: 一键多开控制条

    private var quickBar: some View {
        HStack(spacing: 14) {
            HStack(spacing: 6) {
                Image(systemName: "person.2.fill").foregroundColor(Theme.accent)
                Text("微信分身").font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Theme.textPrimary)
                Text("· 共 \(engine.instances.count - 1) 个")
                    .font(.system(size: 12)).foregroundColor(Theme.textSecondary)
            }

            Spacer()

            Button {
                editingInstance = nil
                editorPresented = true
            } label: {
                HStack(spacing: 8) {
                    if engine.busy { ProgressView().controlSize(.small).tint(.white) }
                    else { Image(systemName: "plus") }
                    Text(engine.busy ? "处理中…" : "新建分身")
                }
            }
            .buttonStyle(PrimaryButtonStyle(disabled: engine.busy))
            .disabled(engine.busy)

            Button {
                engine.launchAll()
            } label: {
                HStack(spacing: 6) { Image(systemName: "play.fill"); Text("全部启动") }
            }
            .buttonStyle(GhostButtonStyle())
            .disabled(engine.busy)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 16)
    }

    // MARK: 实例列表

    private var instancesList: some View {
        ScrollView {
            VStack(spacing: 12) {
                ForEach(engine.instances) { inst in
                    InstanceCard(
                        inst: inst,
                        running: engine.isRunning(inst),
                        hovered: hoverID == inst.id,
                        onLaunch: { engine.launch(inst) },
                        onStop: { engine.stop(inst) },
                        onEdit: { editingInstance = inst; editorPresented = true },
                        onUninstall: { uninstallTarget = inst })
                    .id("\(inst.id)-\(engine.revision)")
                    .onHover { hoverID = $0 ? inst.id : nil }
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 14)
            .animation(.easeInOut(duration: 0.18), value: engine.instances)
        }
    }

    // MARK: 底部状态栏

    private var footer: some View {
        HStack(spacing: 10) {
            if engine.busy {
                ProgressView().controlSize(.small)
                Text(engine.busyMessage).font(.system(size: 12))
                    .foregroundColor(Theme.textSecondary)
            } else {
                Image(systemName: "info.circle").foregroundColor(Theme.textSecondary)
                    .font(.system(size: 12))
                Text(engine.statusLine).font(.system(size: 12))
                    .foregroundColor(Theme.textSecondary)
            }
            Spacer()
            Button { engine.refresh() } label: {
                Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .semibold))
            }
            .buttonStyle(.plain).foregroundColor(Theme.textSecondary)
            .help("刷新")
        }
        .padding(.horizontal, 28).padding(.vertical, 14)
        .background(Theme.footerBar)
    }
}

// MARK: - 实例卡片

struct InstanceCard: View {
    let inst: WeChatInstance
    let running: Bool
    let hovered: Bool
    let onLaunch: () -> Void
    let onStop: () -> Void
    let onEdit: () -> Void
    let onUninstall: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            AppIconView(path: inst.appPath, fallbackIndex: inst.index, original: inst.isOriginal)
                .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(inst.displayName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Theme.textPrimary)
                    if inst.isOriginal {
                        Text("原版").font(.system(size: 10, weight: .bold))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Capsule().fill(Theme.fillStrong))
                            .foregroundColor(Theme.textSecondary)
                    }
                }
                Text(inst.bundleID)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(Theme.textSecondary)
            }

            Spacer()

            // 状态
            HStack(spacing: 6) {
                Circle().fill(running ? Theme.accent : Theme.textSecondary.opacity(0.45))
                    .frame(width: 7, height: 7)
                    .shadow(color: running ? Theme.accent : .clear, radius: 4)
                Text(running ? "运行中" : "已停止")
                    .font(.system(size: 12)).foregroundColor(Theme.textSecondary)
            }
            .frame(width: 78, alignment: .leading)

            // 操作
            HStack(spacing: 8) {
                if running {
                    Button(action: onStop) {
                        HStack(spacing: 5) { Image(systemName: "stop.fill"); Text("退出") }
                    }.buttonStyle(GhostButtonStyle(tint: Theme.danger))
                } else if inst.existsOnDisk {
                    Button(action: onLaunch) {
                        HStack(spacing: 5) { Image(systemName: "play.fill"); Text("启动") }
                    }.buttonStyle(GhostButtonStyle(tint: Theme.accent))
                }

                if !inst.isOriginal {
                    Button(action: onEdit) {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .buttonStyle(GhostButtonStyle())
                    .help("改名 / 换图标")

                    Button(action: onUninstall) {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(GhostButtonStyle(tint: Theme.danger))
                    .help("卸载该实例")
                }
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(running ? Theme.accent.opacity(0.35) : Theme.cardStroke,
                            lineWidth: 1))
        )
        .shadow(color: .black.opacity(hovered ? 0.25 : 0.12),
                radius: hovered ? 14 : 7, y: 5)
        .scaleEffect(hovered ? 1.008 : 1)
        .animation(.easeOut(duration: 0.15), value: hovered)
    }
}

/// 显示实例的真实图标（自定义图标 / 原版图标），直接读取 bundle 内 AppIcon.icns 以避免缓存
struct AppIconView: View {
    let path: String
    let fallbackIndex: Int
    let original: Bool

    private var iconImage: NSImage? {
        let icns = path + "/Contents/Resources/AppIcon.icns"
        if let img = NSImage(contentsOfFile: icns) { return img }
        if FileManager.default.fileExists(atPath: path) {
            return NSWorkspace.shared.icon(forFile: path)
        }
        return nil
    }

    var body: some View {
        if let img = iconImage {
            Image(nsImage: img)
                .resizable().interpolation(.high)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        } else {
            WeChatIconView(index: fallbackIndex, original: original)
        }
    }
}
