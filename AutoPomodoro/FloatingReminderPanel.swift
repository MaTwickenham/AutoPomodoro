import SwiftUI
import AppKit

struct FloatingReminderPanel: View {
    let onConfirmRest: () -> Void

    var body: some View {
        ZStack {
            VisualEffectBackground(material: .hudWindow, blendingMode: .withinWindow)

            VStack(spacing: 18) {
                Image(systemName: "timer")
                    .font(.system(size: 42, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.95))

                Text("专注时间到了")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(.white)

                Text("站起来走动一下，喝口水再继续。")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.white.opacity(0.82))

                Button(action: onConfirmRest) {
                    Text("开始休息 (Space)")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.blue.opacity(0.92))
                        )
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.space, modifiers: [])
                .padding(.top, 6)
            }
            .padding(30)
        }
        .frame(width: 460, height: 250)
        .background(Color.black.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.2), lineWidth: 1)
        )
    }
}

private struct VisualEffectBackground: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
    }
}

