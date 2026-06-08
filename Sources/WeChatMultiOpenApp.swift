import SwiftUI

@main
struct WeChatMultiOpenApp: App {
    init() {
        NSApplication.shared.setActivationPolicy(.regular)
    }
    var body: some Scene {
        WindowGroup("微信多开") {
            ContentView()
                .background(WindowAccessor())
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
    }
}

/// 让窗口标题栏透明融入背景，并居中
struct WindowAccessor: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        DispatchQueue.main.async {
            guard let w = v.window else { return }
            w.titlebarAppearsTransparent = true
            w.isMovableByWindowBackground = true
            // 跟随明暗外观的窗口底色（缩放时短暂可见）
            w.backgroundColor = NSColor(name: nil) { ap in
                ap.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                    ? NSColor(srgbRed: 0.04, green: 0.05, blue: 0.06, alpha: 1)
                    : NSColor(srgbRed: 0.92, green: 0.94, blue: 0.96, alpha: 1)
            }
            w.center()
        }
        return v
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}
