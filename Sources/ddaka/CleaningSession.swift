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
