import SwiftUI

/// App 顶部 Logo：绿色渐变圆角方，叠加双气泡
struct AppLogo: View {
    var body: some View {
        GeometryReader { geo in
            let s = geo.size.width
            ZStack {
                RoundedRectangle(cornerRadius: s * 0.26, style: .continuous)
                    .fill(Theme.accentGradient)
                    .shadow(color: Theme.accent.opacity(0.45), radius: s * 0.18, y: s * 0.06)
                ChatBubbles(scale: s)
            }
        }
    }
}

/// 实例卡片图标：原版纯绿，克隆体带编号角标
struct WeChatIconView: View {
    let index: Int
    let original: Bool
    var body: some View {
        GeometryReader { geo in
            let s = geo.size.width
            ZStack {
                RoundedRectangle(cornerRadius: s * 0.26, style: .continuous)
                    .fill(original ? AnyShapeStyle(Theme.accentGradient)
                                   : AnyShapeStyle(LinearGradient(
                                        colors: [Theme.accent.opacity(0.85), Theme.accentDim.opacity(0.7)],
                                        startPoint: .top, endPoint: .bottom)))
                ChatBubbles(scale: s)
                if !original {
                    Text("\(index)")
                        .font(.system(size: s * 0.34, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)
                        .frame(width: s * 0.46, height: s * 0.46)
                        .background(Circle().fill(Color.black.opacity(0.55)))
                        .overlay(Circle().stroke(Color.white.opacity(0.85), lineWidth: s * 0.03))
                        .position(x: s * 0.78, y: s * 0.78)
                }
            }
        }
    }
}

/// 微信式双气泡
private struct ChatBubbles: View {
    let scale: CGFloat
    var body: some View {
        ZStack {
            bubble(d: scale * 0.42, dots: 2)
                .offset(x: -scale * 0.10, y: -scale * 0.08)
            bubble(d: scale * 0.30, dots: 2)
                .offset(x: scale * 0.16, y: scale * 0.14)
        }
    }
    private func bubble(d: CGFloat, dots: Int) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: d * 0.42, style: .continuous)
                .fill(Color.white)
                .frame(width: d, height: d * 0.82)
            HStack(spacing: d * 0.14) {
                ForEach(0..<dots, id: \.self) { _ in
                    Circle().fill(Theme.accent).frame(width: d * 0.13, height: d * 0.13)
                }
            }
        }
    }
}
