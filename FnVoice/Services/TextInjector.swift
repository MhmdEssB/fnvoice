import AppKit
import Carbon.HIToolbox

final class TextInjector {
    static let shared = TextInjector()
    private init() {}

    /// Pastes the text into `target` at the cursor, and returns once the clipboard is restored.
    /// Without the Accessibility permission, the text stays on the clipboard and the function returns false.
    @MainActor
    func inject(text: String, into target: NSRunningApplication?) async -> Bool {
        let pasteboard = NSPasteboard.general
        guard Self.hasAccessibilityPermission() else {
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            Self.requestAccessibilityPermission()
            return false
        }

        // Save the current clipboard content
        let previousContents = pasteboard.string(forType: .string)

        // Put the transcribed text on the clipboard
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        let ours = pasteboard.changeCount

        // Make sure the target app has focus, and give it time to become active
        target?.activate()
        try? await Task.sleep(for: .milliseconds(250))
        paste(into: target)
        try? await Task.sleep(for: .milliseconds(400))

        // If something else was copied in the meantime, leave it alone
        if let previousContents, pasteboard.changeCount == ours {
            pasteboard.clearContents()
            pasteboard.setString(previousContents, forType: .string)
        }
        return true
    }

    private func paste(into target: NSRunningApplication?) {
        // CGEvent does not work well on recent macOS, use AppleScript
        let script = """
        tell application "System Events"
            keystroke "v" using command down
        end tell
        """

        var error: NSDictionary?
        if let appleScript = NSAppleScript(source: script) {
            appleScript.executeAndReturnError(&error)
        }

        if error != nil {
            // Fallback: direct key strokes (does not depend on the Automation permission)
            pasteViaKeyEvents(into: target)
        }
    }

    private func pasteViaKeyEvents(into target: NSRunningApplication?) {
        let source = CGEventSource(stateID: .combinedSessionState)
        let keyV = CGKeyCode(kVK_ANSI_V)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: keyV, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: keyV, keyDown: false) else {
            pasteViaMenuClick(into: target)
            return
        }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    private func pasteViaMenuClick(into target: NSRunningApplication?) {
        guard let appName = target?.localizedName else { return }

        let script = """
        tell application "\(appName)"
            activate
        end tell
        delay 0.1
        tell application "System Events"
            tell process "\(appName)"
                click menu item "Paste" of menu "Edit" of menu bar 1
            end tell
        end tell
        """

        var error: NSDictionary?
        if let appleScript = NSAppleScript(source: script) {
            appleScript.executeAndReturnError(&error)
        }
    }

    /// Checks whether the app has the accessibility permissions
    static func hasAccessibilityPermission() -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: false]
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    /// Opens the macOS Accessibility settings
    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Asks for the accessibility permissions
    static func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
    }
}
