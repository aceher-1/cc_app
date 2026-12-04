import Foundation

protocol MealHoursFetching {
    func fetchHours() async throws -> MealHoursSchedule
}

struct MealHoursService: MealHoursFetching {
    // Published next to the menu feed by the Pages workflow (public/meal-hours.json).
    static let defaultURL = URL(string: "https://aceher-1.github.io/cc_app/meal-hours.json")!
    let session: URLSession
    let url: URL
    init(session: URLSession = .shared, url: URL = MealHoursService.defaultURL) {
        self.session = session
        self.url = url
    }
    func fetchHours() async throws -> MealHoursSchedule {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw SharedFeedError.changedFormat }
        guard (200..<300).contains(response.statusCode) else { throw SharedFeedError.unavailable(response.statusCode) }
        let schedule = try JSONDecoder().decode(MealHoursSchedule.self, from: data)
        guard schedule.schemaVersion == 1 else { throw SharedFeedError.changedFormat }
        return schedule
    }
}
