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
private let kVKANSI9: Int64 = 25 // 숫자 9
/// 탭 콜백이 부른다. 테스트는 만든 이벤트를 넣어 본다 — 탭을 켜지 않는다. 대부분의 키는 번호 비교에서 바로 걸러진다.
func isQuitEvent(_ event: CGEvent, type: CGEventType) -> Bool {
    type == .keyDown && event.getIntegerValueField(.keyboardEventKeycode) == kVKANSI9
        && isQuitShortcut(flags: event.flags, isRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0)
}
func isQuitShortcut(flags: CGEventFlags, isRepeat: Bool) -> Bool {
    !isRepeat && flags.rawValue & checkedModifiers == quitModifiers
}
