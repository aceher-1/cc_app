import XCTest
#if canImport(CommonsCore)
@testable import CommonsCore
#else
@testable import Commons
#endif

final class DiningNoticeTests: XCTestCase {
    private let now = ISO8601DateFormatter().date(from: "2026-12-07T12:00:00Z")!
    private func notice(enabled: Bool = true, message: String = "Menu update", expiry: String? = nil) -> DiningNotice {
        DiningNotice(schemaVersion: 1, enabled: enabled, title: "Notice", message: message, expiresAt: expiry)
    }
    func testEmptyDisabledAndExpiredMessagesHaveNoVisibleSection() {
        XCTAssertTrue(notice().isVisible(now: now))
        XCTAssertFalse(notice(enabled: false).isVisible(now: now))
        XCTAssertFalse(notice(message: " \n ").isVisible(now: now))
        XCTAssertFalse(notice(expiry: "2026-12-07T12:00:00Z").isVisible(now: now))
        XCTAssertFalse(notice(expiry: "invalid").isVisible(now: now))
        XCTAssertTrue(notice(expiry: "2026-12-08T12:00:00Z").isVisible(now: now))
    }
    func testOldOfflineNoticesDoNotPersistForever() {
        let cached = CachedNotice(notice: notice(), checkedAt: now)
        XCTAssertNotNil(cached.visible(now: now.addingTimeInterval(3600)))
        XCTAssertNil(cached.visible(now: now.addingTimeInterval(86400)))
        XCTAssertNil(cached.visible(now: now.addingTimeInterval(-1)))
    }
    func testPublishedDisabledFileDecodesAndExcessiveTextIsHidden() throws {
        let data = Data(#"{"schemaVersion":1,"enabled":false,"title":"","message":"","expiresAt":null}"#.utf8)
        XCTAssertFalse(try JSONDecoder().decode(DiningNotice.self, from: data).isVisible(now: now))
        XCTAssertFalse(notice(message: String(repeating: "x", count: 3001)).isVisible(now: now))
        XCTAssertFalse(DiningNotice(schemaVersion: 2, enabled: true, title: "", message: "Bad schema", expiresAt: nil).isVisible(now: now))
    }
}
