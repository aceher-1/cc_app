import XCTest
#if canImport(CommonsCore)
@testable import CommonsCore
#else
@testable import Commons
#endif

final class NutritionTests: XCTestCase {
    private func item(calories: String? = nil, protein: String?) -> MenuItem {
        MenuItem(id: "1", name: "Dish", description: "", ingredients: nil, allergens: [], unknownAllergens: [],
                 hasAllergenData: true, diets: [], calories: calories, portion: nil, protein: protein,
                 carbohydrates: nil, fat: nil)
    }

    func testReadsLooseSourceFormats() {
        XCTAssertEqual(MenuItem.amount("24"), 24)
        XCTAssertEqual(MenuItem.amount("24g"), 24)
        XCTAssertEqual(MenuItem.amount(" 24.5 g "), 24.5)
        XCTAssertEqual(MenuItem.amount("1,200 kcal"), 1200)
        XCTAssertEqual(MenuItem.amount("<1g"), 0)
        XCTAssertNil(MenuItem.amount("N/A"))
        XCTAssertNil(MenuItem.amount(""))
        XCTAssertNil(MenuItem.amount(nil))
    }

    func testLabelsAndCalories() {
        XCTAssertEqual(item(protein: "24").proteinLabel, "24g protein")
        XCTAssertEqual(item(protein: "7.5 g").proteinLabel, "7.5g protein")
        XCTAssertEqual(item(protein: "<1g").proteinLabel, "<1g protein")
        XCTAssertNil(item(protein: nil).proteinLabel)
        XCTAssertEqual(item(calories: "199.6", protein: nil).calorieCount, 200)
        XCTAssertEqual(item(calories: "200 kcal", protein: nil).calorieCount, 200)
    }

    func testHighProteinThreshold() {
        XCTAssertTrue(item(protein: "20g").isHighProtein)
        XCTAssertTrue(item(protein: "32").isHighProtein)
        XCTAssertFalse(item(protein: "19.9").isHighProtein)
        XCTAssertFalse(item(protein: nil).isHighProtein, "Missing data never earns the tag")
    }

    func testParserFeedsNutritionHelpers() throws {
        let data = Data(#"[{"name":"Lunch","groups":[{"name":"Grill","items":[{"formalName":"Chicken","calories":310,"protein":"28g"}]}]}]"#.utf8)
        let dish = try XCTUnwrap(MenuParser.parse(data, dateKey: "2026-10-26", fetchedAt: Date()).meals.first?.stations.first?.items.first)
        XCTAssertEqual(dish.calorieCount, 310)
        XCTAssertEqual(dish.proteinLabel, "28g protein")
        XCTAssertTrue(dish.isHighProtein)
    }
}
