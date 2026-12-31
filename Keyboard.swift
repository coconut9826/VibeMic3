@preconcurrency import ApplicationServices
import AppKit
import Carbon.HIToolbox

extension Shortcut {
    var keycaps: [String] {
        if standalone != nil {
            return [
                [
                    54: localized("右 ⌘"), 55: localized("左 ⌘"), 56: localized("左 ⇧"),
                    58: localized("左 ⌥"), 59: localized("左 ⌃"),
                    60: localized("右 ⇧"), 61: localized("右 ⌥"), 62: localized("右 ⌃"),
                    63: "fn",
                ][key] ?? "fn"
            ]
        }
        var caps: [String] = []
        if flags.contains(.maskControl) { caps.append("⌃") }
        if flags.contains(.maskAlternate) { caps.append("⌥") }
        if flags.contains(.maskShift) { caps.append("⇧") }
        if flags.contains(.maskCommand) { caps.append("⌘") }
        let symbols: [UInt16: String] = [
            36: "↩", 48: "⇥", 49: localized("空格"), 51: "⌫", 53: "Esc", 64: "F17", 71: "Clear", 76: "⌤",
            79: "F18", 80: "F19",
            90: "F20",
            96: "F5", 97: "F6", 98: "F7", 99: "F3", 100: "F8", 101: "F9", 103: "F11", 105: "F13", 106: "F16",
            107: "F14", 109: "F10", 111: "F12", 113: "F15", 114: "Help", 115: "↖", 116: "⇞", 117: "⌦",
            118: "F4", 119: "↘", 120: "F2", 121: "⇟", 122: "F1", 123: "←", 124: "→", 125: "↓", 126: "↑",
        ]
        return caps + [symbols[key] ?? translatedKey()]
    }

    /// VoiceOver should pronounce a shortcut even when its punctuation
    /// setting skips the modifier glyphs or the Return arrow.
    var spoken: String {
        let names: [Character: String] = [
            "⌃": "Control", "⌥": "Option", "⇧": "Shift", "⌘": "Command", "↩": "Return", "⌤": "Enter",
            "⇥": "Tab", "⌫": "Delete", "⌦": localized("向前删除"), "↖": "Home", "↘": "End",
            "⇞": localized("上一页"), "⇟": localized("下一页"),
            "←": localized("向左"), "→": localized("向右"), "↓": localized("向下"),
            "↑": localized("向上"),
        ]
        return keycaps.map { cap in
            cap.map { names[$0] ?? String($0) }.joined()
        }.joined(separator: localized("，", comment: "Separator between spoken shortcut keys"))
    }

    private func translatedKey() -> String {
        let fallback = localized("键 \(String(key))")
        guard let input = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
            let raw = TISGetInputSourceProperty(input, kTISPropertyUnicodeKeyLayoutData)
        else { return fallback }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue()
        guard let bytes = CFDataGetBytePtr(data) else { return fallback }
        let layout = UnsafeRawPointer(bytes).assumingMemoryBound(to: UCKeyboardLayout.self)
        var state: UInt32 = 0
        var length = 0
        var result = [UniChar](repeating: 0, count: 8)
        let status = UCKeyTranslate(
            layout, key, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
            OptionBits(kUCKeyTranslateNoDeadKeysMask), &state, result.count, &length, &result)
        guard status == noErr, length > 0 else { return fallback }
        return String(utf16CodeUnits: result, count: length).uppercased()
    }
}

/// This only holds object identities for one gesture. No value, selected text,
/// screen contents or clipboard is requested from any application.
struct Focus {
    let pid: pid_t
    let window: CGWindowID

    // Counts and elapsed time only. No key codes or mouse coordinates.
    let inputStamp: [UInt32]
    private static let interactions: [CGEventType] = [
        .leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown, .keyUp, .flagsChanged, .scrollWheel,
    ]
    static func activity() -> [UInt32] {
        interactions.map {
            CGEventSource.counterForEventType(.combinedSessionState, eventType: $0)
        }
    }

    // A button report may have been waiting behind a user interaction on
    // the main queue. Reject it even if both focus snapshots would match.
    static func quiet(since arrival: Int, now: Int, age: (CGEventType) -> TimeInterval) -> Bool {
        guard arrival >= 0, arrival <= now + 1, now - arrival < 170 else { return false }
        let elapsed = Double(max(0, now - arrival) + 1) / 1000
        return interactions.allSatisfy { age($0) > elapsed }
    }

    // Check permission at delivery as well as at the initial press.
    enum Access: Equatable {
        case denied, waitingForPost, allowed
    }

    static var access: Access {
        guard AXIsProcessTrusted() else { return .denied }
        return CGPreflightPostEventAccess() ? .allowed : .waitingForPost
    }

    static var authorized: Bool { access == .allowed }

    // Like a physical keyboard, leave field selection to the foreground app.
    // Only compare process and normal window IDs, ignoring floating overlays.
    static func foregroundWindow(pid: pid_t, windows: [[String: Any]]) -> CGWindowID? {
        let front = windows.first {
            $0[kCGWindowOwnerPID as String] as? pid_t == pid &&
            $0[kCGWindowLayer as String] as? Int == 0
        }
        return front?[kCGWindowNumber as String] as? CGWindowID
    }

    static func current(since arrival: Int? = nil,
                        blocked: (DeliveryStatus) -> Void) -> Focus? {
        let started = uptimeMS()
        guard authorized else { blocked(.denied); return nil }
        guard !IsSecureEventInputEnabled() else { blocked(.secure); return nil }
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != getpid(), !app.isTerminated else { blocked(.window); return nil }
        guard CGEventSource.flagsState(.combinedSessionState)
            .intersection(Shortcut.mask.union(.maskSecondaryFn)).isEmpty else { blocked(.activity); return nil }
        let stamp = activity()
        if let arrival {
            guard started - arrival < 170 else { blocked(.expired); return nil }
            guard quiet(since: arrival, now: started, age: {
                CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0)
            }) else { blocked(.activity); return nil }
        }
        let pid = app.processIdentifier
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        let window = foregroundWindow(pid: pid, windows: list as? [[String: Any]] ?? [])
        guard stamp == activity() else { blocked(.activity); return nil }
        guard uptimeMS() - started < 100 else { blocked(.expired); return nil }
        guard let window, window != kCGNullWindowID,
              NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { blocked(.window); return nil }
        return Focus(pid: pid, window: window, inputStamp: stamp)
    }

    /// Construct the entire chord before posting anything, including releases.
    static func events(for shortcut: Shortcut) -> [CGEvent] {
        guard let source = CGEventSource(stateID: .privateState) else { return [] }
        var sequence: [CGEvent] = []
        for step in shortcut.strokes {
            guard
                let event = CGEvent(
                    keyboardEventSource: source, virtualKey: step.key,
                    keyDown: step.pressed)
            else { return [] }
            if step.modifier { event.type = .flagsChanged }
            event.flags = step.flags
            sequence.append(event)
        }
        return sequence
    }

    func blockedReason(at end: Focus) -> DeliveryStatus? {
        guard pid == end.pid, window == end.window else { return .window }
        return inputStamp == end.inputStamp ? nil : .activity
    }

    func send(_ shortcut: Shortcut) -> DeliveryStatus {
        let started = uptimeMS()
        var failure = DeliveryStatus.window
        guard let end = Self.current(blocked: { failure = $0 }) else { return failure }
        if let reason = blockedReason(at: end) { return reason }
        let sequence = Self.events(for: shortcut)
        guard !sequence.isEmpty, Self.authorized else { return .denied }
        guard !IsSecureEventInputEnabled() else { return .secure }
        guard Self.activity() == inputStamp else { return .activity }
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return .window }
        guard uptimeMS() - started < 100 else { return .expired }
        for event in sequence { event.post(tap: .cghidEventTap) }
        return .posted
    }
}
