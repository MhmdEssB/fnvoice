import AppKit
import SwiftUI

/// Bubble at the bottom of the screen during live dictation. It never takes the focus.
@MainActor
final class LiveBubble {
    static let shared = LiveBubble()
    private var panel: NSPanel?

    private init() {}

    func show() {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        if let area = screen?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: area.midX - panel.frame.width / 2, y: area.minY + 24))
        }
        panel.orderFrontRegardless()
    }

    func hide() { panel?.orderOut(nil) }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 700, height: 240),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.contentView = NSHostingView(rootView: LiveBubbleView(dictation: .shared))
        return panel
    }
}

struct LiveBubbleView: View {
    @ObservedObject var dictation: LiveDictation
    /// Beyond this length, only the latest part is shown.
    private let limit = 300

    var body: some View {
        HStack(spacing: 14) {
            LevelWave(level: dictation.level)
            content
                .font(.system(size: 17))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 15)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.primary.opacity(0.1)))
        .shadow(color: .black.opacity(0.22), radius: 16, y: 6)
        .padding(28)
        .frame(width: 700, height: 240, alignment: .bottom)
    }

    /// Settled text is solid, text that may still change is paler.
    private var content: Text {
        let text = dictation.text
        guard !text.isEmpty else {
            return Text(dictation.isHearing ? tr("Go ahead, listening", "Parle, je t'écoute") : tr("Starting the microphone…", "Le micro s'allume…")).foregroundStyle(.secondary)
        }
        let room = max(0, limit - text.pending.count)
        let settled = text.settled.count > room ? "… " + text.settled.suffix(room) : text.settled
        let space = settled.isEmpty || text.pending.isEmpty || settled.last?.isWhitespace == true ? "" : " "
        return Text(settled) + Text(space + text.pending.suffix(limit)).foregroundStyle(.primary.opacity(0.62))
    }
}

private struct LevelWave: View {
    let level: Float
    private let shape: [CGFloat] = [0.45, 0.8, 1, 0.7, 0.4]

    var body: some View {
        let strength = CGFloat(min(1, sqrt(max(0, level)) * 2.6))
        HStack(spacing: 3) {
            ForEach(shape.indices, id: \.self) { index in
                Capsule().frame(width: 3.5, height: 5 + 20 * shape[index] * strength)
            }
        }
        .frame(width: 32, height: 26)
        .foregroundStyle(Color.accentColor)
        .animation(.easeOut(duration: 0.12), value: level)
        .accessibilityHidden(true)
    }
}
