import AppKit
import XCTest
@testable import ddaka

/// v1.6 에서 고친 것들 (2026-12-27, #54).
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
}
