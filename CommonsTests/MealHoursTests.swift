import XCTest
#if canImport(CommonsCore)
@testable import CommonsCore
#else
@testable import Commons
#endif

final class MealHoursTests: XCTestCase {
    private let json = #"""
    {"schemaVersion":1,"timezone":"America/Chicago","verifiedOn":"2026-10-19","validThrough":"2026-11-18",
     "weekdays":{"2":[{"meal":"Breakfast","start":"07:00","end":"10:00"},{"meal":"Lunch","start":"11:00","end":"14:00"},{"meal":"Dinner","start":"16:00","end":"20:30"}]},
     "overrides":{"2026-11-02":[{"meal":"Brunch","start":"10:00","end":"13:00"}],"2026-11-09":[]}}
    """#

    private func schedule() throws -> MealHoursSchedule {
        try JSONDecoder().decode(MealHoursSchedule.self, from: Data(json.utf8))
    }

    private func chicago(_ day: String, _ hour: Int, _ minute: Int = 0) throws -> Date {
        let start = try XCTUnwrap(DiningDay.date(for: day))
        return try XCTUnwrap(DiningDay.calendar.date(byAdding: .minute, value: hour * 60 + minute, to: start))
    }

    func testDecodesPublishedFileAndFormatsRanges() throws {
        let lunch = try XCTUnwrap(schedule().window(for: "lunch", dateKey: "2026-10-26"))
        XCTAssertEqual(lunch.rangeLabel, "11:00 AM – 2:00 PM")
        XCTAssertEqual(MealWindow.clock(20 * 60 + 30), "8:30 PM")
        XCTAssertEqual(MealWindow.clock(0), "12:00 AM")
        XCTAssertNil(MealWindow.minutes("25:00"))
    }

    func testStatusFollowsMilwaukeeClock() throws {
        let hours = try schedule()
        let day = "2026-10-26" // Monday
        XCTAssertEqual(hours.status(for: "Lunch", dateKey: day, now: try chicago(day, 9)), .opensLater(at: 11 * 60))
        XCTAssertEqual(hours.status(for: "Lunch", dateKey: day, now: try chicago(day, 10, 40)), .opensSoon(inMinutes: 20))
        XCTAssertEqual(hours.status(for: "Lunch", dateKey: day, now: try chicago(day, 12)), .open(closesAt: 14 * 60))
        XCTAssertEqual(hours.status(for: "Lunch", dateKey: day, now: try chicago(day, 13, 45)), .closingSoon(inMinutes: 15))
        XCTAssertEqual(hours.status(for: "Lunch", dateKey: day, now: try chicago(day, 14)), .closed)
        XCTAssertTrue(MealHoursStatus.closingSoon(inMinutes: 5).isServing)
        // Other dates show hours only, never a live status.
        XCTAssertNil(hours.status(for: "Lunch", dateKey: "2026-11-02", now: try chicago(day, 12)))
    }

    func testOverridesClosuresWeekendsAndExpiry() throws {
        let hours = try schedule()
        XCTAssertEqual(hours.windows(for: "2026-11-02")?.map(\.meal), ["Brunch"])
        XCTAssertEqual(hours.windows(for: "2026-11-09")?.count, 0)
        XCTAssertNil(hours.windows(for: "2026-10-25"), "Sunday is not listed")
        XCTAssertNil(hours.windows(for: "2026-11-23"), "Schedule expired after validThrough")
    }

    func testSuggestedMealPrefersServingThenNext() throws {
        let hours = try schedule()
        let day = "2026-10-26"
        XCTAssertEqual(hours.suggestedMeal(dateKey: day, now: try chicago(day, 8)), "Breakfast")
        XCTAssertEqual(hours.suggestedMeal(dateKey: day, now: try chicago(day, 10, 30)), "Lunch")
        XCTAssertEqual(hours.suggestedMeal(dateKey: day, now: try chicago(day, 15)), "Dinner")
        XCTAssertNil(hours.suggestedMeal(dateKey: day, now: try chicago(day, 21)))
    }

    func testStorageRoundTrip() throws {
        let suite = "CommonsMealHoursTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let storage = MealHoursStorage(defaults: defaults)
        XCTAssertNil(storage.load())
        let now = Date()
        storage.save(try schedule(), checkedAt: now)
        XCTAssertEqual(MealHoursStorage(defaults: defaults).load(), try schedule())
        XCTAssertEqual(storage.checkedAt, now)
    }
}
