import Cocoa

extension NSAlert {
    /// 2026-12-27 (#54): 취소·닫기 버튼에 Esc 를 직접 건다. macOS 는 버튼 글자가 시스템의 "취소"와 같을 때만 Esc 를 이어 줘서,
    /// "아니요"(한국어 확인창)와 "닫기"에서는 Esc 가 안 먹었다. 첫 버튼의 Return 은 그대로다.
    func addCancelButton(_ title: String) {
        addButton(withTitle: title).keyEquivalent = "\u{1b}"
    }
}

/// 열릴 때까지 묻는다. `ask` 는 "직전에 열기에 실패했는지"를 받아 안내를 띄우고, 사용자가 다시 열기를 눌렀으면 true 를 돌려준다.
/// 닫기(Esc)를 누르면 거기서 끝난다 — 사용자를 가두지 않는다. (2026-12-27, #54)
func askUntilOpened(ask: (_ openFailed: Bool) -> Bool, open: () -> Bool) {
    var openFailed = false
    while ask(openFailed) {
        if open() { return }
        openFailed = true
    }
}
