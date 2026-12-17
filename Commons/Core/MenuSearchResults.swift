import Foundation

struct MenuStationResult: Identifiable {
    let id: String
    let name: String
    let visibleItems: [MenuItem]
    let hiddenItems: [MenuItem]
}

struct MenuSearchResults {
    let stations: [MenuStationResult]
    var visibleCount: Int { stations.reduce(0) { $0 + $1.visibleItems.count } }
    var hiddenCount: Int { stations.reduce(0) { $0 + $1.hiddenItems.count } }

    init(stations: [MenuStation], searchText: String, preferences: DietaryPreferences) {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        self.stations = stations.compactMap { station in
            let matchesStation = query.isEmpty || station.name.localizedCaseInsensitiveContains(query)
            var visible: [MenuItem] = []
            var hidden: [MenuItem] = []
            for item in station.items {
                // Search first: unrelated dishes must never appear in the hidden dropdown.
                guard matchesStation || item.name.localizedCaseInsensitiveContains(query)
                    || item.description.localizedCaseInsensitiveContains(query) else { continue }
                if preferences.includes(item) { visible.append(item) }
                else { hidden.append(item) }
            }
            // A station with only hidden search matches must still be available to expand.
            guard !visible.isEmpty || !hidden.isEmpty else { return nil }
            return MenuStationResult(id: station.id, name: station.name, visibleItems: visible, hiddenItems: hidden)
        }
    }
}
