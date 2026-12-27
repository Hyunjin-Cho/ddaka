import CoreGraphics
import Dispatch

struct CleaningSession {
    let duration: Int
    let startedAt: DispatchTime
    private(set) var recoveries = 0

    init(duration: Int, startedAt: DispatchTime = .now()) {
        self.duration = duration
        self.startedAt = startedAt
    }

    private func elapsedNanoseconds(at now: DispatchTime) -> UInt64 {
        let start = startedAt.uptimeNanoseconds
        return now.uptimeNanoseconds > start ? now.uptimeNanoseconds - start : 0
    }

    func elapsedSeconds(at now: DispatchTime) -> Double {
        Double(elapsedNanoseconds(at: now)) / 1_000_000_000
    }

    func remainingSeconds(at now: DispatchTime) -> Int {
        // 경과 시간의 소수점 아래를 버리면 남은 시간은 초 단위로 올림된다.
        max(0, duration - Int(elapsedNanoseconds(at: now) / 1_000_000_000))
    }

    mutating func recoverTap(enable: () -> Void, isEnabled: () -> Bool) -> Bool {
        enable()
        guard isEnabled() else { return false }
        recoveries += 1
        return true
    }
}

// 2026-12-27 (#54): ⌘⇧ 말고 ⌥·⌃ 가 같이 눌려 있거나 9 를 꾹 눌러 반복되는 입력이면 끝내지 않는다 — 걸레로 여러 키를 한꺼번에
//   누르거나, 앱을 켠 ⌘⇧9 를 떼지 않고 있을 때 청소가 바로 끝났다. Caps Lock·fn 같은 나머지 표시는 보지 않는다.
private let quitModifiers = CGEventFlags.maskCommand.rawValue | CGEventFlags.maskShift.rawValue
private let checkedModifiers = quitModifiers | CGEventFlags.maskAlternate.rawValue | CGEventFlags.maskControl.rawValue
let kVKANSI9: Int64 = 25 // 숫자 9
/// 탭 콜백이 부른다. 테스트는 만든 이벤트를 넣어 본다 — 탭을 켜지 않는다. 대부분의 키는 번호 비교에서 바로 걸러진다.
func isQuitEvent(_ event: CGEvent, type: CGEventType) -> Bool {
    type == .keyDown && event.getIntegerValueField(.keyboardEventKeycode) == kVKANSI9
        && isQuitShortcut(flags: event.flags, isRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0)
}
func isQuitShortcut(flags: CGEventFlags, isRepeat: Bool) -> Bool {
    !isRepeat && flags.rawValue & checkedModifiers == quitModifiers
}

/// 끝내는 키(9)가 아직 눌려 있는지. ⌘⇧9 로 끝낼 때 언제 차단을 풀어도 되는지 정한다. (2026-12-27, #57)
struct QuitKeyHold {
    /// 키 반복은 가장 느린 설정에서도 1.8초 안에 시작한다 → 이만큼 조용하면 반복이 꺼져 있거나 뗀 신호를 놓친 것이다.
    static let silence = 2.0
    /// 무엇이 눌려 있든 화면 없이 막아 두는 시간의 한계(초).
    static let limit = 10.0
    private var firstDown: DispatchTime?
    private var lastDown = DispatchTime.now()

    mutating func note(isDown: Bool, at now: DispatchTime) {
        guard isDown else { firstDown = nil; return }
        if firstDown == nil { firstDown = now }
        lastDown = now
    }

    func isSafeToRelease(at now: DispatchTime) -> Bool {
        guard let firstDown else { return true }
        return now >= lastDown + Self.silence || now >= firstDown + Self.limit
    }
}

/// 청소 중에 다른 앱이 보안 입력을 켰는지 1초마다 본다. (2026-12-27, #57)
/// 잠금 화면도 보안 입력을 켜는데, 잠금을 풀면 청소가 이어져야 하므로 잠긴 동안은 세지 않는다. 잠깐 켜졌다 꺼지는 것도 넘긴다.
struct SecureInputWatch {
    private var seconds = 0
    mutating func shouldEnd(isOn: Bool, isLocked: @autoclosure () -> Bool) -> Bool {
        seconds = isOn && !isLocked() ? seconds + 1 : 0
        return seconds >= 3
    }
}

func screenIsLocked() -> Bool {
    (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
}
