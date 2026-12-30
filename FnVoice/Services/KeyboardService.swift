import AppKit
import Carbon.HIToolbox
import Foundation

final class KeyboardService: ObservableObject {
    @Published private(set) var isMonitoring = false

    private var monitors: [Any] = []
    private var fnIsPressed = false
    private var watchdog: Timer?

    /// Called when Fn is pressed (recording starts)
    var onFnPressed: (() -> Void)?
    /// Called when Fn is released (recording ends)
    var onFnReleased: (() -> Void)?
    /// Called when Fn was part of a shortcut (Fn + arrow, Fn + F5…), not a dictation
    var onFnShortcut: (() -> Void)?

    func startMonitoring() {
        guard !isMonitoring else { return }
        let events: NSEvent.EventTypeMask = [.flagsChanged, .keyDown]

        // Global monitor (when the app is not in the foreground)
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { [weak self] event in
            self?.handle(event)
        }) { monitors.append(monitor) }

        // Local monitor (when the app is in the foreground)
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: events, handler: { [weak self] event in
            self?.handle(event)
            return event
        }) { monitors.append(monitor) }

        isMonitoring = true
    }

    func stopMonitoring() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        watchdog?.invalidate()
        watchdog = nil
        isMonitoring = false
    }

    private func handle(_ event: NSEvent) {
        if event.type == .keyDown {
            // The Cmd+V that pastes the previous dictation can arrive during the next one: ignore it
            let isPaste = event.modifierFlags.contains(.command) && Int(event.keyCode) == kVK_ANSI_V
            if fnIsPressed, !isPaste { onFnShortcut?() }
            return
        }
        let fnKeyPressed = event.modifierFlags.contains(.function)
        if fnKeyPressed && !fnIsPressed {
            fnIsPressed = true
            watchRelease()
            onFnPressed?()
        } else if !fnKeyPressed {
            release()
        }
    }

    private func release() {
        watchdog?.invalidate()
        watchdog = nil
        guard fnIsPressed else { return }
        fnIsPressed = false
        onFnReleased?()
    }

    /// An open menu or a window being moved can hide the release: also poll the keyboard state.
    /// Only trusted once Fn was seen there, since some keyboards do not report it this way.
    private func watchRelease() {
        watchdog?.invalidate()
        var seen = false
        var misses = 0
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            if CGEventSource.flagsState(.combinedSessionState).contains(.maskSecondaryFn) {
                seen = true
                misses = 0
            } else if seen {
                misses += 1
                if misses >= 2 { self?.release() }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        watchdog = timer
    }

    deinit {
        stopMonitoring()
    }
}
