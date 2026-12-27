import AppKit
import XCTest
@testable import ddaka

/// v1.6 · v1.7 에서 고친 것들 (2026-12-27, #54 · #57).
final class ReviewFixTests: XCTestCase {
    // MARK: ⌘⇧9

    func testQuitShortcutNeedsExactlyCommandAndShift() {
        let quit: CGEventFlags = [.maskCommand, .maskShift]
        XCTAssertTrue(isQuitShortcut(flags: quit, isRepeat: false))
        XCTAssertTrue(isQuitShortcut(flags: quit.union([.maskAlphaShift, .maskSecondaryFn, .maskNumericPad, .maskNonCoalesced]), isRepeat: false))
        XCTAssertFalse(isQuitShortcut(flags: quit, isRepeat: true))
        XCTAssertFalse(isQuitShortcut(flags: quit.union(.maskAlternate), isRepeat: false))
        XCTAssertFalse(isQuitShortcut(flags: quit.union(.maskControl), isRepeat: false))
        XCTAssertFalse(isQuitShortcut(flags: .maskCommand, isRepeat: false))
        XCTAssertFalse(isQuitShortcut(flags: .maskShift, isRepeat: false))
        XCTAssertFalse(isQuitShortcut(flags: [], isRepeat: false))
    }

    /// 탭 콜백이 부르는 판정을 만든 이벤트로 본다. 탭은 켜지 않는다.
    func testOnlyTheRightKeyDownQuits() throws {
        func quits(_ key: CGKeyCode = 25, _ flags: CGEventFlags = [.maskCommand, .maskShift], type: CGEventType = .keyDown, repeats: Bool = false) throws -> Bool {
            let event = try XCTUnwrap(CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: type == .keyDown))
            event.flags = flags
            event.setIntegerValueField(.keyboardEventAutorepeat, value: repeats ? 1 : 0)
            return isQuitEvent(event, type: type)
        }
        XCTAssertTrue(try quits())
        XCTAssertTrue(try quits(25, [.maskCommand, .maskShift, .maskAlphaShift]), "Caps Lock 이 켜져 있어도 끝낸다")
        XCTAssertFalse(try quits(28), "8")
        XCTAssertFalse(try quits(25, .maskCommand))
        XCTAssertFalse(try quits(25, [.maskCommand, .maskShift, .maskAlternate]))
        XCTAssertFalse(try quits(type: .keyUp))
        XCTAssertFalse(try quits(repeats: true))
    }

    // MARK: 안내창

    /// 언어 값은 main.swift 의 전역이라 테스트 안에서는 비어 있다 → 옆에 빌드된 앱의 진단 모드(--strings · --preview)를 언어마다 불러 본다.
    private let languages = ["en", "ko", "ja", "zh-hans", "zh-hant", "zh-hant-hk"]

    private var builtApp: URL { Bundle(for: Self.self).bundleURL.deletingLastPathComponent().appendingPathComponent("ddaka") }

    private func ddaka(_ arguments: [String], language: String? = nil, executable: URL? = nil, assets: URL? = nil, macOS12: Bool = false) throws -> (status: Int32, out: String, err: String) {
        let process = Process(), out = Pipe(), err = Pipe()
        process.executableURL = executable ?? builtApp
        process.arguments = arguments
        var environment = ProcessInfo.processInfo.environment
        environment["DDAKA_LANG"] = language
        environment["DDAKA_ASSETS"] = assets?.path
        environment["DDAKA_MACOS12"] = macOS12 ? "1" : nil
        process.environment = environment
        process.standardOutput = out
        process.standardError = err
        try process.run()
        // 진단 모드로 끝나지 않고 앱이 켜져 버리면 여기서 끈다.
        DispatchQueue.global().asyncAfter(deadline: .now() + 60) { if process.isRunning { process.terminate() } }
        let outText = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        let errText = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        return (process.terminationStatus, outText, errText)
    }

    func testCancelButtonsAnswerToEscapeWhateverTheirTitle() {
        for title in ["Cancel", "아니요", "キャンセル", "取消", "Close", "닫기", "閉じる", "关闭", "關閉"] {
            let alert = NSAlert()
            alert.addButton(withTitle: "OK")
            alert.addCancelButton(title)
            alert.layout()
            XCTAssertEqual(alert.buttons.map(\.keyEquivalent), ["\r", "\u{1b}"], title)
        }
    }

    func testDialogsInEveryLanguage() throws {
        for language in languages {
            let sections = try ddaka(["--strings"], language: language).out.components(separatedBy: "---").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            let alerts = sections.filter { $0.hasPrefix("alert ") }
            XCTAssertEqual(alerts.count, 5, language)
            for alert in alerts {
                let keys = alert.prefix(while: { $0 != "\n" })
                XCTAssertTrue(keys.contains("[Return]") && keys.hasSuffix("[Esc]"), "\(language): \(keys)")
            }
            guard alerts.count == 5 else { continue }
            // 시작 안내는 막지 않는 키를 README 와 같은 이름으로 알린다.
            XCTAssertTrue(alerts[0].contains("🌐") && alerts[0].contains(language == "zh-hans" ? "触控 ID" : "Touch ID"), language)
            XCTAssertTrue(alerts[0].contains("⌘ "), "\(language): 보조 키도 막지 않는다고 알린다")
            // 설정을 못 열었을 때도 경로와 빠진 항목(본문)은 처음 안내와 같고 제목만 다르다.
            let guide = alerts[1].components(separatedBy: "\n"), failed = alerts[2].components(separatedBy: "\n")
            XCTAssertEqual(guide.dropFirst(2), failed.dropFirst(2), language)
            XCTAssertNotEqual(guide[1], failed[1], language)
            XCTAssertTrue(alerts[3].contains("https://github.com/Hyunjin-Cho/ddaka"), language)
            // 키 차단 실패 안내는 권한이 켜져 있을 때와 빠졌을 때가 다르다.
            let tapFailures = sections.filter { !$0.hasPrefix("alert ") }.suffix(2)
            XCTAssertEqual(Set(tapFailures).count, 2, language)
        }
    }

    /// macOS 12 의 설정 이름은 애플 Mac 사용 설명서 12.0 판 그대로다. 옛 이름과 새 이름이 섞이지 않아야 한다. (2026-12-27, #57)
    func testSettingsNamesMatchTheMacOSVersion() throws {
        let names: [String: (old: [String], new: [String])] = [
            "en": (["System Preferences › Security & Privacy › Privacy"], ["System Settings › Privacy & Security"]),
            "ko": (["시스템 환경설정 > 보안 및 개인 정보 보호 > 개인 정보 보호"], ["시스템 설정 > 개인정보 보호 및 보안"]),
            "ja": (["システム環境設定 › セキュリティとプライバシー › プライバシー"], ["システム設定 › プライバシーとセキュリティ"]),
            "zh-hans": (["系统偏好设置 › 安全性与隐私 › 隐私", "输入监视"], ["系统设置 › 隐私与安全"]),
            "zh-hant": (["系統偏好設定 › 安全性與隱私權 › 隱私權"], ["系統設定 › 隱私權與安全性"]),
            "zh-hant-hk": (["系統偏好設定 › 保安與私隱 › 私隱"], ["系統設定 › 私隱與保安"]),
        ]
        for (language, name) in names {
            let old = try ddaka(["--strings"], language: language, macOS12: true).out
            let new = try ddaka(["--strings"], language: language).out
            for text in name.old { XCTAssertTrue(old.contains(text) && !new.contains(text), "\(language): \(text)") }
            for text in name.new { XCTAssertTrue(new.contains(text) && !old.contains(text), "\(language): \(text)") }
        }
    }

    // MARK: 끝내는 키 · 보안 입력 · 남은 시간 (2026-12-27, #57)

    func testBlockingLastsUntilTheQuitKeyIsUp() {
        let t = DispatchTime(uptimeNanoseconds: 1_000_000_000)
        var key = QuitKeyHold()
        XCTAssertTrue(key.isSafeToRelease(at: t), "누른 적이 없다")
        key.note(isDown: true, at: t)
        XCTAssertFalse(key.isSafeToRelease(at: t + 0.1))
        key.note(isDown: false, at: t + 0.1)
        XCTAssertTrue(key.isSafeToRelease(at: t + 0.1), "떼면 바로 푼다")

        // 꾹 누르고 있으면 반복 입력이 오는 동안 계속 막되, 한계를 넘기지 않는다.
        key.note(isDown: true, at: t)
        for i in 1...99 {
            key.note(isDown: true, at: t + Double(i) / 10)
            XCTAssertFalse(key.isSafeToRelease(at: t + Double(i) / 10))
        }
        XCTAssertTrue(key.isSafeToRelease(at: t + QuitKeyHold.limit))

        // 반복이 꺼진 맥이나 뗀 신호를 놓친 경우에도 갇히지 않는다.
        var silent = QuitKeyHold()
        silent.note(isDown: true, at: t)
        XCTAssertFalse(silent.isSafeToRelease(at: t + 1.9))
        XCTAssertTrue(silent.isSafeToRelease(at: t + QuitKeyHold.silence))
    }

    func testSecureInputEndsTheSessionOnlyWhenItStaysOnWhileUnlocked() {
        var watch = SecureInputWatch()
        XCTAssertEqual([true, true, false, true, true, true].map { watch.shouldEnd(isOn: $0, isLocked: false) },
                       [false, false, false, false, false, true])
        watch = SecureInputWatch()
        for _ in 0..<60 { XCTAssertFalse(watch.shouldEnd(isOn: true, isLocked: true), "잠금 화면") }
        XCTAssertFalse(watch.shouldEnd(isOn: true, isLocked: false), "잠금을 푼 직후")
    }

    func testVoiceOverGetsTheRemainingTime() throws {
        let view = CountdownView(font: .systemFont(ofSize: 20), color: .black)
        view.text = "02:57"
        view.seconds = 177
        XCTAssertTrue(view.isAccessibilityElement())
        XCTAssertEqual(view.accessibilityRole(), .staticText)
        let value = try XCTUnwrap(view.accessibilityValue() as? String)
        XCTAssertTrue(value.contains("2") && value.contains("57") && !value.contains(":"), value)
    }

    /// 그림 맨 위 줄의 평균색 — 8줄을 직접 더해 잰 값과 비교한다.
    func testTopColorIsTheAverageOfTheTopRows() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        setenv("DDAKA_ASSETS", root.appendingPathComponent("assets").path, 1)
        defer { unsetenv("DDAKA_ASSETS") }
        for theme in allThemes {
            let art = try XCTUnwrap(ThemeArt.load(theme), theme.id)
            let width = art.cgImage.width
            let context = try XCTUnwrap(CGContext(data: nil, width: width, height: 8, bitsPerComponent: 8, bytesPerRow: width * 4,
                                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(try XCTUnwrap(art.cgImage.cropping(to: CGRect(x: 0, y: 0, width: width, height: 8))), in: CGRect(x: 0, y: 0, width: width, height: 8))
            let bytes = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
            for (channel, value) in [art.topColor.redComponent, art.topColor.greenComponent, art.topColor.blueComponent].enumerated() {
                let mean = (0..<width * 8).reduce(0.0) { $0 + Double(bytes[$1 * 4 + channel]) } / Double(width * 8) / 255
                XCTAssertEqual(Double(value), mean, accuracy: 0.05, "\(theme.id) \(channel)")
            }
        }
    }

    func testAskUntilOpenedRetriesAndAlwaysLetsTheUserLeave() {
        var asked: [Bool] = [], opens = 0
        askUntilOpened(ask: { asked.append($0); return true }, open: { opens += 1; return opens == 3 })
        XCTAssertEqual(asked, [false, true, true])

        asked = []
        askUntilOpened(ask: { asked.append($0); return !$0 }, open: { false })
        XCTAssertEqual(asked, [false, true])

        askUntilOpened(ask: { _ in false }, open: { XCTFail("닫기를 눌렀는데 열었다"); return true })
    }

    func testLinkButtonReportsOnlyAFailedOpen() {
        let url = URL(string: "https://example.com")!
        for opens in [true, false] {
            var failed: [URL] = []
            let button = LinkButton(title: "x", url: url, font: .systemFont(ofSize: 12), open: { _ in opens }, onFailure: { failed.append($0) })
            button.performClick(nil)
            XCTAssertEqual(failed, opens ? [] : [url])
        }
    }

    // MARK: 장면 고르기 · 와이드 크롭

    func testPickingASceneDoesNotRecordIt() throws {
        let suite = "ddaka-tests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let shown = pickTheme(defaults: defaults)
        XCTAssertNil(defaults.string(forKey: lastThemeKey))
        rememberTheme(shown, defaults: defaults)
        XCTAssertEqual(defaults.string(forKey: lastThemeKey), shown.id)
        for _ in 0..<200 { XCTAssertNotEqual(pickTheme(defaults: defaults).id, shown.id) }
    }

    /// 원본 그림에서 잰 두 동물의 얼굴 세로 범위(v, 위가 0 · 귀 끝부터 턱까지).
    private let faces: [String: ClosedRange<CGFloat>] = [
        "sunset": 0.30...0.51, "beach": 0.51...0.61, "busstop": 0.43...0.59, "rain": 0.45...0.61, "walk": 0.57...0.71,
        "autumn": 0.45...0.63, "night": 0.46...0.56, "nap": 0.32...0.53, "lookup": 0...0.48, "snow": 0.58...0.66,
    ]

    func testUltrawideScreensKeepEveryFaceInView() throws {
        for theme in allThemes {
            let face = try XCTUnwrap(faces[theme.id], theme.id)
            for size in [NSSize(width: 2560, height: 1080), NSSize(width: 3440, height: 1440), NSSize(width: 3840, height: 1200),
                         NSSize(width: 3840, height: 1080), NSSize(width: 5120, height: 1440)] {
                let art = filledArt(size: size, aspect: 16.0 / 9, cropTop: theme.cropTop)
                XCTAssertEqual(art.width / art.height, 16.0 / 9, accuracy: 0.0001)   // 늘리지 않는다
                XCTAssertGreaterThanOrEqual(art.maxY, size.height - 0.001)           // 빈틈이 없다
                XCTAssertLessThanOrEqual(art.minY, 0)
                XCTAssertEqual(art.minY, art.minY.rounded(), "\(theme.id) \(size) 정수 픽셀")
                let top = (art.maxY - size.height) / art.height, bottom = art.maxY / art.height
                XCTAssertLessThanOrEqual(top, face.lowerBound, "\(theme.id) \(size) 위가 잘림")
                XCTAssertGreaterThanOrEqual(bottom, face.upperBound, "\(theme.id) \(size) 아래가 잘림")
            }
        }
    }

    func testScreensUpToSixteenByNineAreNotMoved() {
        for theme in allThemes {
            for size in [NSSize(width: 1920, height: 1080), NSSize(width: 1440, height: 900), NSSize(width: 1500, height: 1000)] {
                XCTAssertEqual(filledArt(size: size, aspect: 16.0 / 9, cropTop: theme.cropTop).minY, 0, accuracy: 0.001)
            }
        }
    }

    func testSuperwideScreensUseTheirOwnSignPlace() {
        let moved = allThemes.filter { $0.signAnchor(visible: 0.63) != $0.sign }.map(\.id)
        XCTAssertEqual(moved, ["night", "nap"])
        for theme in allThemes { XCTAssertEqual(theme.signAnchor(visible: 0.74), theme.sign, theme.id) }   // 21:9
    }

    // MARK: 미리보기

    /// 여백 이탈이나 제목·알약 겹침이 있으면 --preview 가 0 이 아닌 코드로 끝난다. 32:9 에서 제목이 알약까지 내려오는 장면으로 본다.
    func testPreviewOfTheTightestSceneHasNoWarnings() throws {
        let folder = temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let result = try ddaka(["--preview", folder.path, "lookup"], language: "ja", assets: root.appendingPathComponent("assets"))
        XCTAssertEqual(result.status, 0, result.err)
    }

    private func temporaryFolder() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("ddaka-tests-\(UUID().uuidString)")
    }

    func testPreviewFailsWithAReasonInsteadOfPretending() throws {
        let folder = temporaryFolder()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("file")
        try Data().write(to: file)
        let readOnly = folder.appendingPathComponent("read-only")
        try FileManager.default.createDirectory(at: readOnly, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o555])

        for (arguments, status, reason) in [(["--preview"], Int32(2), "--preview <폴더>"),
                                            (["--preview", folder.path, "no-such-scene"], 1, "no-such-scene"),
                                            (["--preview", file.path, "plain"], 1, file.path),
                                            (["--preview", readOnly.path, "plain"], 1, "plain-"),
                                            (["--preview", folder.path, "sunset"], 1, "sunset")] {   // DDAKA_ASSETS 없이 = 그림을 못 읽는다
            let result = try ddaka(arguments)
            XCTAssertEqual(result.status, status, "\(arguments)")
            XCTAssertTrue(result.err.contains(reason), "\(arguments): \(result.err)")
        }
    }

    func testPreviewNamesFilesAfterTheLanguageOnScreen() throws {
        func names(_ arguments: [String], language: String?, executable: URL? = nil) throws -> Set<String> {
            let folder = temporaryFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let result = try ddaka(arguments + ["--preview", folder.path, "plain"], language: language, executable: executable)
            XCTAssertEqual(result.status, 0, result.err)
            // plain-zh-hant-hk-1440x900.png → zh-hant-hk
            return Set(try FileManager.default.contentsOfDirectory(atPath: folder.path).map { $0.split(separator: "-").dropFirst().dropLast().joined(separator: "-") })
        }
        for language in languages { XCTAssertEqual(try names([], language: language), [language]) }
        XCTAssertEqual(try names([], language: "fr"), ["en"])   // 지원하지 않는 언어는 영어로 그린다

        // DDAKA_LANG 이 없으면 macOS 언어 설정을 따른다. 지원 언어 목록이 Info.plist 에 있어서 번들 안에서만 볼 수 있다.
        let app = temporaryFolder().appendingPathExtension("app"), contents = app.appendingPathComponent("Contents")
        defer { try? FileManager.default.removeItem(at: app) }
        let executable = contents.appendingPathComponent("MacOS/ddaka")
        try FileManager.default.createDirectory(at: executable.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: builtApp, to: executable)
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        try FileManager.default.copyItem(at: root.appendingPathComponent("Info.plist"), to: contents.appendingPathComponent("Info.plist"))
        XCTAssertEqual(try names(["-AppleLanguages", "(ko)"], language: nil, executable: executable), ["ko"])
        XCTAssertEqual(try names(["-AppleLanguages", "(zh-Hant-HK)"], language: nil, executable: executable), ["zh-hant-hk"])
    }
}
