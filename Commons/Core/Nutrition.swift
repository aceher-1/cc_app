import Foundation

extension MenuItem {
    /// Dishes with at least this much protein per serving get a "High protein" tag.
    static let highProteinGrams: Double = 20

    /// Sodexo sends nutrition as loose strings ("24", "24g", "24.5 g", "<1g"); read the leading number.
    static func amount(_ value: String?) -> Double? {
        guard var text = value?.trimmingCharacters(in: .whitespaces), !text.isEmpty else { return nil }
        if text.hasPrefix("<") { return 0 }
        text = String(text.prefix { $0.isNumber || $0 == "." || $0 == "," }).replacingOccurrences(of: ",", with: "")
        guard let number = Double(text), number.isFinite, number >= 0 else { return nil }
        return number
    }

    var calorieCount: Int? { Self.amount(calories).map { Int($0.rounded()) } }
    var proteinGrams: Double? { Self.amount(protein) }
    var isHighProtein: Bool { (proteinGrams ?? 0) >= Self.highProteinGrams }

    /// "24g protein", or nil when Sodexo didn't list protein.
    var proteinLabel: String? {
        let raw = protein?.trimmingCharacters(in: .whitespaces) ?? ""
        if raw.hasPrefix("<"), let limit = Self.amount(String(raw.dropFirst())) { return "<\(Self.grams(limit))g protein" }
        guard let grams = proteinGrams else { return nil }
        return "\(Self.grams(grams))g protein"
    }

    private static func grams(_ value: Double) -> String {
        let rounded = value.rounded()
        return abs(value - rounded) < 0.05 ? String(Int(rounded)) : String(format: "%.1f", value)
    }
}
