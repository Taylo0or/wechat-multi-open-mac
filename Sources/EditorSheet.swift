import SwiftUI
import AppKit

// MARK: - 图标库

struct IconOption: Identifiable, Hashable {
    let id: String          // "default" 或文件名（不含扩展名）
    let label: String
    let pngPath: String?    // nil = 使用原版微信图标
}

enum IconLibrary {
    private static let labels: [String: String] = [
        "fox": "狐狸", "dog": "小狗", "cat": "猫咪", "panda": "熊猫", "penguin": "企鹅",
        "lion": "狮子", "tiger": "老虎", "koala": "考拉", "unicorn": "独角兽", "robot": "机器人",
        "rocket": "火箭", "fire": "火焰", "crown": "皇冠", "star": "星星", "heart": "爱心",
        "ghost": "幽灵", "alien": "外星人", "rainbow": "彩虹", "butterfly": "蝴蝶", "apple": "苹果",
        "soccer": "足球", "diamond": "钻石", "bear": "小熊", "frog": "青蛙", "owl": "猫头鹰",
    ]

    static let options: [IconOption] = {
        var opts: [IconOption] = [IconOption(id: "default", label: "默认", pngPath: nil)]
        if let dir = Bundle.main.resourceURL?.appendingPathComponent("Icons"),
           let files = try? FileManager.default.contentsOfDirectory(
                at: dir, includingPropertiesForKeys: nil) {
            for f in files.filter({ $0.pathExtension == "png" })
                          .sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                let key = f.deletingPathExtension().lastPathComponent
                opts.append(IconOption(id: key, label: labels[key] ?? key, pngPath: f.path))
            }
        }
        return opts
    }()
}

// MARK: - 自定义编辑弹窗（新建 / 编辑共用）

struct EditorSheet: View {
    @ObservedObject var engine: MultiOpenEngine
    /// nil 表示新建实例
    let editing: WeChatInstance?
    @Binding var isPresented: Bool

    @State private var name: String
    @State private var selected: String = "default"

    init(engine: MultiOpenEngine, editing: WeChatInstance?, isPresented: Binding<Bool>) {
        self.engine = engine
        self.editing = editing
        self._isPresented = isPresented
        let initial = editing?.displayName
            ?? "微信 \(engine.nextIndex())"
        self._name = State(initialValue: initial)
        // 编辑时预选中实例当前图标，避免「只改名却把图标重置成默认」
        self._selected = State(initialValue: editing?.iconKey ?? "default")
    }

    private let cols = [GridItem(.adaptive(minimum: 62), spacing: 12)]

    var body: some View {
        VStack(spacing: 0) {
            // 标题
            HStack {
                Image(systemName: editing == nil ? "plus.app.fill" : "slider.horizontal.3")
                    .foregroundColor(Theme.accent)
                Text(editing == nil ? "新建实例" : "自定义实例")
                    .font(.system(size: 16, weight: .bold)).foregroundColor(Theme.textPrimary)
                Spacer()
            }
            .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 16)

            // 名称
            VStack(alignment: .leading, spacing: 8) {
                Text("名称").font(.system(size: 12, weight: .medium)).foregroundColor(Theme.textSecondary)
                TextField("输入实例名称", text: $name)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .foregroundColor(Theme.textPrimary)
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Theme.fill)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.cardStroke, lineWidth: 1)))
            }
            .padding(.horizontal, 24)

            // 图标网格
            VStack(alignment: .leading, spacing: 8) {
                Text("图标").font(.system(size: 12, weight: .medium)).foregroundColor(Theme.textSecondary)
                    .padding(.top, 18)
                ScrollView {
                    LazyVGrid(columns: cols, spacing: 12) {
                        ForEach(IconLibrary.options) { opt in
                            IconCell(opt: opt, selected: selected == opt.id)
                                .onTapGesture { selected = opt.id }
                        }
                    }
                    .padding(.vertical, 4)
                }
                .frame(height: 240)
            }
            .padding(.horizontal, 24)

            Divider().overlay(Theme.cardStroke).padding(.top, 12)

            // 按钮
            HStack(spacing: 12) {
                Spacer()
                Button("取消") { isPresented = false }
                    .buttonStyle(GhostButtonStyle())
                Button {
                    let png = IconLibrary.options.first { $0.id == selected }?.pngPath
                    let iconID = selected
                    let n = name
                    isPresented = false
                    Task {
                        if let inst = editing {
                            await engine.customize(inst, name: n, iconID: iconID, iconPNGPath: png)
                        } else {
                            await engine.createCustom(name: n, iconID: iconID, iconPNGPath: png)
                            engine.launchAll()
                        }
                    }
                } label: {
                    Text(editing == nil ? "创建并启动" : "保存")
                }
                .buttonStyle(PrimaryButtonStyle())
            }
            .padding(.horizontal, 24).padding(.vertical, 16)
        }
        .frame(width: 420)
        .background(Theme.backgroundGradient)
    }
}

private struct IconCell: View {
    let opt: IconOption
    let selected: Bool
    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Theme.fill)
                    .frame(width: 56, height: 56)
                if let path = opt.pngPath, let img = NSImage(contentsOfFile: path) {
                    Image(nsImage: img).resizable().interpolation(.high)
                        .frame(width: 42, height: 42)
                } else {
                    // 默认：原版微信图标
                    Image(nsImage: NSWorkspace.shared.icon(forFile: "/Applications/WeChat.app"))
                        .resizable().frame(width: 42, height: 42)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(selected ? Theme.accent : Color.clear, lineWidth: 2.5))
            .shadow(color: selected ? Theme.accent.opacity(0.5) : .clear, radius: 6)
            Text(opt.label).font(.system(size: 10))
                .foregroundColor(selected ? Theme.accent : Theme.textSecondary)
                .lineLimit(1)
        }
    }
}
