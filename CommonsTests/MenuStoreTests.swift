import XCTest
@testable import Commons

private actor StubNoticeService: NoticeFetching {
    var value = DiningNotice(schemaVersion: 1, enabled: true, title: "Dining update", message: "Source menu unavailable", expiresAt: nil)
    private(set) var calls = 0
    func disable() { value = DiningNotice(schemaVersion: 1, enabled: false, title: "", message: "", expiresAt: nil) }
    func fetchNotice() async throws -> DiningNotice { calls += 1; return value }
}

private actor StubMenuService: MenuFetching {
    private(set) var calls = 0
    var fail = false
    private var publicationTime: Date?
    private var meals: [MenuMeal] = []
    func setFail(_ value: Bool) { fail = value }
    func setPublicationTime(_ value: Date) { publicationTime = value }
    func setMeals(_ value: [MenuMeal]) { meals = value }
    func fetch(dateKey: String, now: Date) async throws -> DayMenu {
        calls += 1
        if fail { throw URLError(.notConnectedToInternet) }
        return DayMenu(dateKey: dateKey, fetchedAt: publicationTime ?? now, meals: meals, checkedAt: now)
    }
}

@MainActor
final class MenuStoreTests: XCTestCase {
    func testRemoteNoticeRefreshThrottleAndDisableSurviveRelaunch() async throws {
        let suite = "CommonsNoticeTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let service = StubNoticeService()
        let store = NoticeStore(defaults: defaults, service: service)
        let now = Date().addingTimeInterval(-120)
        await store.refresh(now: now)
        XCTAssertEqual(store.visible?.message, "Source menu unavailable")
        await store.refresh(now: now.addingTimeInterval(60))
        let calls = await service.calls
        XCTAssertEqual(calls, 1)
        await service.disable()
        await store.refresh(force: true, now: now.addingTimeInterval(61))
        XCTAssertNil(store.visible)
        let restarted = NoticeStore(defaults: defaults, service: service)
        XCTAssertNil(restarted.visible)
    }
    func testEmptyPublicationIsRetriedInsteadOfPinnedForTheDay() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite = "CommonsEmptyRetryTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { try? FileManager.default.removeItem(at: directory); defaults.removePersistentDomain(forName: suite) }
        let service = StubMenuService()
        let store = MenuStore(service: service, cache: DailyCache(directory: directory), defaults: defaults)
        let now = Date()
        await store.load(now: now)
        await store.load(now: now.addingTimeInterval(60))
        let initialCalls = await service.calls
        XCTAssertEqual(initialCalls, 1)
        let mealData = Data(#"[{"name":"Lunch","groups":[{"name":"Grill","items":[{"name":"Newly posted dish"}]}]}]"#.utf8)
        await service.setMeals(try MenuParser.parse(mealData, dateKey: store.selectedDateKey, fetchedAt: now).meals)
        await store.load(now: now.addingTimeInterval(901))
        let retriedCalls = await service.calls
        XCTAssertEqual(retriedCalls, 2)
        XCTAssertEqual(store.currentMenu?.itemCount, 1)
    }
    func testEntirelyFilteredStationRemainsAvailableAndSearchLimitsHiddenItems() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite = "CommonsHiddenTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { try? FileManager.default.removeItem(at: directory); defaults.removePersistentDomain(forName: suite) }
        let data = Data(#"[{"name":"Lunch","groups":[{"name":"Grill","items":[{"name":"Beef hot dog"},{"name":"Cheeseburger"}]}]}]"#.utf8)
        let service = StubMenuService()
        await service.setMeals(try MenuParser.parse(data, dateKey: DiningDay.key(for: Date()), fetchedAt: Date()).meals)
        let store = MenuStore(service: service, cache: DailyCache(directory: directory), defaults: defaults)
        await store.load()
        store.preferences.halalPotentiallySuitable = true
        XCTAssertEqual(store.searchResults.visibleCount, 0)
        XCTAssertEqual(store.searchResults.hiddenCount, 2)
        store.searchText = "hot dog"
        XCTAssertEqual(store.searchResults.stations.first?.hiddenItems.map(\.name), ["Beef hot dog"])
        let item = try XCTUnwrap(store.searchResults.stations.first?.hiddenItems.first)
        XCTAssertFalse(store.preferences.exclusionReasons(for: item).isEmpty)
        store.searchText = "Grill"
        XCTAssertEqual(store.searchResults.hiddenCount, 2)
        store.layout.setCollapsed(true, for: "Grill")
        XCTAssertEqual(store.searchResults.hiddenCount, 2, "Collapsing does not change search results.")
        store.preferences.halalPotentiallySuitable = false
        XCTAssertEqual(store.searchResults.visibleCount, 2)
        XCTAssertEqual(store.searchResults.hiddenCount, 0)
        store.searchText = "not on this menu"
        XCTAssertTrue(store.searchResults.stations.isEmpty)
        let calls = await service.calls
        XCTAssertEqual(calls, 1)
    }
    func testMealNavigationAndSavedSectionLayoutDoNotFetchAgain() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite = "CommonsNavigationTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { try? FileManager.default.removeItem(at: directory); defaults.removePersistentDomain(forName: suite) }
        let day = DiningDay.key(for: Date())
        let mealData = Data(#"[{"name":"Breakfast","groups":[]},{"name":"Lunch","groups":[{"name":"Grill","items":[{"name":"Sample rice"}]},{"name":"Salad","items":[{"name":"Sample greens"}]}]},{"name":"Dinner","groups":[]}]"#.utf8)
        let meals = try MenuParser.parse(mealData, dateKey: day, fetchedAt: Date()).meals
        let service = StubMenuService()
        await service.setMeals(meals)
        let cache = DailyCache(directory: directory)
        let store = MenuStore(service: service, cache: cache, defaults: defaults)
        await store.load()
        XCTAssertTrue(store.selectMeal(named: "Breakfast"))
        XCTAssertFalse(store.selectAdjacentMeal(-1))
        XCTAssertTrue(store.selectAdjacentMeal(1))
        XCTAssertEqual(store.currentMeal?.name, "Lunch")
        store.moveSections(from: IndexSet(integer: 1), to: 0)
        store.layout.setCollapsed(true, for: "Grill")
        XCTAssertEqual(store.searchResults.stations.map(\.name), ["Salad", "Grill"])
        XCTAssertEqual(store.searchResults.visibleCount, 2, "Collapsing changes presentation, not dietary filtering.")
        XCTAssertTrue(store.selectAdjacentMeal(1))
        XCTAssertFalse(store.selectAdjacentMeal(1))
        XCTAssertFalse(store.selectMeal(named: "Unavailable meal"))
        let restarted = MenuStore(service: service, cache: cache, defaults: defaults)
        XCTAssertTrue(restarted.selectMeal(named: "Lunch"))
        XCTAssertEqual(restarted.searchResults.stations.map(\.name), ["Salad", "Grill"])
        XCTAssertTrue(restarted.layout.isCollapsed("Grill"))
        let calls = await service.calls
        XCTAssertEqual(calls, 1)
    }

    func testEarlyOpeningRetriesStalePublicationHourlyThenReusesFreshData() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite = "CommonsPublicationTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { try? FileManager.default.removeItem(at: directory); defaults.removePersistentDomain(forName: suite) }
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-11T15:00:00Z"))
        let service = StubMenuService()
        // Nonempty stale menus retry hourly; empty menus have a separate 15-minute retry test.
        let fixture = Data(#"[{"name":"Lunch","groups":[{"name":"Grill","items":[{"name":"Sample rice"}]}]}]"#.utf8)
        await service.setMeals(try MenuParser.parse(fixture, dateKey: "2026-10-11", fetchedAt: now).meals)
        await service.setPublicationTime(now.addingTimeInterval(-86400))
        let store = MenuStore(service: service, cache: DailyCache(directory: directory), defaults: defaults)
        store.selectedDateKey = "2026-10-11"
        await store.load(now: now)
        await store.load(now: now.addingTimeInterval(1800))
        var calls = await service.calls
        XCTAssertEqual(calls, 1)
        XCTAssertNotNil(store.message)
        await store.load(now: now.addingTimeInterval(3601))
        calls = await service.calls
        XCTAssertEqual(calls, 2)
        await service.setPublicationTime(now.addingTimeInterval(7200))
        await store.load(now: now.addingTimeInterval(7202))
        await store.load(now: now.addingTimeInterval(10800))
        calls = await service.calls
        XCTAssertEqual(calls, 3)
        XCTAssertNil(store.message)
    }

    func testChangingFilterFieldsPersistsAcrossStoreInstances() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite = "CommonsPreferenceTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { try? FileManager.default.removeItem(at: directory); defaults.removePersistentDomain(forName: suite) }
        let service = StubMenuService()
        let cache = DailyCache(directory: directory)
        let store = MenuStore(service: service, cache: cache, defaults: defaults)
        store.preferences.excludedAllergens.insert(.milk)
        store.preferences.requiredDiets.insert(.vegan)
        store.preferences.halalPotentiallySuitable = true
        let restarted = MenuStore(service: service, cache: cache, defaults: defaults)
        XCTAssertEqual(restarted.preferences, store.preferences)
        XCTAssertEqual(restarted.preferences.count, 3)
    }

    func testDailyReuseRestartRolloverAndManualRefresh() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite = "CommonsStoreTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { try? FileManager.default.removeItem(at: directory); defaults.removePersistentDomain(forName: suite) }
        let cache = DailyCache(directory: directory)
        let service = StubMenuService()
        let store = MenuStore(service: service, cache: cache, defaults: defaults)
        let now = Date()
        await store.load(now: now)
        await store.load(now: now.addingTimeInterval(60))
        var calls = await service.calls
        XCTAssertEqual(calls, 1)
        let restarted = MenuStore(service: service, cache: cache, defaults: defaults)
        await restarted.load(now: now.addingTimeInterval(120))
        calls = await service.calls
        XCTAssertEqual(calls, 1)
        await restarted.load(force: true, now: now.addingTimeInterval(180))
        calls = await service.calls
        XCTAssertEqual(calls, 2)
        let nextDay = try XCTUnwrap(DiningDay.calendar.date(byAdding: .day, value: 1, to: now))
        await restarted.foreground(now: nextDay)
        calls = await service.calls
        XCTAssertEqual(calls, 3)
        XCTAssertEqual(restarted.selectedDateKey, DiningDay.key(for: nextDay))
    }
    func testOfflineFailurePreservesCacheAndThrottlesAutomaticRetries() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite = "CommonsOfflineTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { try? FileManager.default.removeItem(at: directory); defaults.removePersistentDomain(forName: suite) }
        let now = Date()
        let yesterday = try XCTUnwrap(DiningDay.calendar.date(byAdding: .day, value: -1, to: now))
        let cache = DailyCache(directory: directory)
        let saved = DayMenu(dateKey: DiningDay.key(for: now), fetchedAt: yesterday, meals: [])
        try cache.write(saved)
        let service = StubMenuService()
        await service.setFail(true)
        let store = MenuStore(service: service, cache: cache, defaults: defaults)
        await store.load(now: now)
        await store.load(now: now.addingTimeInterval(60))
        let restarted = MenuStore(service: service, cache: cache, defaults: defaults)
        await restarted.load(now: now.addingTimeInterval(120))
        var calls = await service.calls
        XCTAssertEqual(calls, 1)
        XCTAssertEqual(store.currentMenu, saved)
        XCTAssertNotNil(store.message)
        await restarted.load(force: true, now: now.addingTimeInterval(180))
        calls = await service.calls
        XCTAssertEqual(calls, 2)
    }
    func testSharedFeedPreservesSourceTimestampAndRejectsWrongDate() throws {
        let data = Data(#"{"schemaVersion":1,"date":"2026-10-11","updatedAt":"2026-10-11T09:23:00Z","meals":[]}"#.utf8)
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-12T15:00:00Z"))
        let menu = try SharedMenuService.decode(data, dateKey: "2026-10-11", checkedAt: now)
        XCTAssertEqual(menu.checkedAt, now)
        XCTAssertTrue(DiningDay.isFresh(menu, now: now))
        XCTAssertFalse(DiningDay.isSourceFresh(menu, now: now))
        XCTAssertThrowsError(try SharedMenuService.decode(data, dateKey: "2026-10-12", checkedAt: now))
        XCTAssertThrowsError(try SharedMenuService.decode(Data("[]".utf8), dateKey: "2026-10-11", checkedAt: now))
    }
}
