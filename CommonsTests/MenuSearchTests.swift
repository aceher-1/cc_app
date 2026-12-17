import XCTest
#if SWIFT_PACKAGE
@testable import CommonsCore
#else
@testable import Commons
#endif

final class MenuSearchTests: XCTestCase {
    private func item(_ name: String, description: String = "", ingredients: String? = "Potatoes, salt",
                      diets: Set<Diet> = [.vegan], knownAllergens: Bool = true,
                      allergens: Set<Allergen> = [], unknownAllergens: [String] = []) -> MenuItem {
        MenuItem(id: name, name: name, description: description, ingredients: ingredients, allergens: allergens,
                 unknownAllergens: unknownAllergens, hasAllergenData: knownAllergens, diets: diets,
                 calories: nil, portion: nil, protein: nil, carbohydrates: nil, fat: nil)
    }

    private var grill: MenuStation {
        MenuStation(id: "grill", name: "Sizzle", items: [
            item("Fries"), item("Beef hot dog", ingredients: "Beef", diets: []),
            item("Cheeseburger", ingredients: "Beef, cheese", diets: [])
        ])
    }

    func testMixedStationPartitionsEverySearchMatchOnce() throws {
        let results = MenuSearchResults(stations: [grill], searchText: "", preferences: .init(halalPotentiallySuitable: true))
        let station = try XCTUnwrap(results.stations.first)
        XCTAssertEqual(station.id, grill.id)
        XCTAssertEqual(station.visibleItems.map(\.name), ["Fries"])
        XCTAssertEqual(station.hiddenItems.map(\.name), ["Beef hot dog", "Cheeseburger"])
        XCTAssertEqual(results.visibleCount, 1)
        XCTAssertEqual(results.hiddenCount, 2)
        XCTAssertEqual(Set((station.visibleItems + station.hiddenItems).map(\.id)).count, 3)
    }

    func testHiddenOnlySearchKeepsStationAndExcludesUnrelatedFoods() throws {
        let results = MenuSearchResults(stations: [grill], searchText: "  HOT DOG\n", preferences: .init(halalPotentiallySuitable: true))
        let station = try XCTUnwrap(results.stations.first)
        XCTAssertEqual(results.visibleCount, 0)
        XCTAssertEqual(results.hiddenCount, 1)
        XCTAssertEqual(station.hiddenItems.map(\.name), ["Beef hot dog"])
    }

    func testVisibleOnlySearchDoesNotExposeUnrelatedHiddenFoods() {
        let results = MenuSearchResults(stations: [grill], searchText: "fries", preferences: .init(halalPotentiallySuitable: true))
        XCTAssertEqual(results.visibleCount, 1)
        XCTAssertEqual(results.hiddenCount, 0)
    }

    func testStationNameSearchAndWhitespaceReturnAllDishesInTheirPartition() {
        for query in ["siZZle", " \n\t"] {
            let results = MenuSearchResults(stations: [grill], searchText: query, preferences: .init(halalPotentiallySuitable: true))
            XCTAssertEqual(results.visibleCount, 1, query)
            XCTAssertEqual(results.hiddenCount, 2, query)
        }
    }

    func testDescriptionSearchMatchesBothVisibleAndHiddenFoods() {
        let station = MenuStation(id: "specials", name: "Specials", items: [
            item("Potatoes", description: "Crispy side"),
            item("Sandwich", description: "CRISPY bacon", ingredients: "Bacon", diets: []),
            item("Rice")
        ])
        let results = MenuSearchResults(stations: [station], searchText: "crispy", preferences: .init(halalPotentiallySuitable: true))
        XCTAssertEqual(results.stations.first?.visibleItems.map(\.name), ["Potatoes"])
        XCTAssertEqual(results.stations.first?.hiddenItems.map(\.name), ["Sandwich"])
    }

    func testNoMatchesAndEmptyStationsProduceNoResults() {
        let empty = MenuStation(id: "empty", name: "Empty", items: [])
        XCTAssertTrue(MenuSearchResults(stations: [grill, empty], searchText: "soup", preferences: .init()).stations.isEmpty)
        XCTAssertTrue(MenuSearchResults(stations: [empty], searchText: "Empty", preferences: .init()).stations.isEmpty)
        XCTAssertTrue(MenuSearchResults(stations: [], searchText: "", preferences: .init()).stations.isEmpty)
    }

    func testMissingAllergenDataAndCombinedFiltersStayHidden() {
        let station = MenuStation(id: "salad", name: "Salad", items: [
            item("Known salad"), item("Unknown salad", knownAllergens: false),
            item("Unrecognized salad", unknownAllergens: ["Unmapped source code"]),
            item("Milk salad", allergens: [.milk]), item("Unlabeled salad", diets: [])
        ])
        let preferences = DietaryPreferences(excludedAllergens: [.milk], requiredDiets: [.vegan], halalPotentiallySuitable: true)
        let results = MenuSearchResults(stations: [station], searchText: "salad", preferences: preferences)
        XCTAssertEqual(results.stations.first?.visibleItems.map(\.name), ["Known salad"])
        XCTAssertEqual(results.hiddenCount, 4)
    }

    func testNoFiltersAndSavedOrderPreserveStationAndItemOrder() {
        let salad = MenuStation(id: "salad", name: "Salad", items: [item("Greens"), item("Rice")])
        let layout = MenuLayoutPreferences(sectionOrder: ["salad", "sizzle"])
        let results = MenuSearchResults(stations: layout.ordered([grill, salad]), searchText: "", preferences: .init())
        XCTAssertEqual(results.stations.map(\.id), ["salad", "grill"])
        XCTAssertEqual(results.stations.first?.visibleItems.map(\.name), ["Greens", "Rice"])
        XCTAssertEqual(results.stations.last?.visibleItems, grill.items)
        XCTAssertEqual(results.visibleCount, 5)
        XCTAssertEqual(results.hiddenCount, 0)
    }
}
