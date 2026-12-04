import Foundation

/// One serving window from `public/meal-hours.json`, in Milwaukee time.
struct MealWindow: Codable, Equatable {
    let meal: String
    let start: String
    let end: String

    var startMinutes: Int? { Self.minutes(start) }
    var endMinutes: Int? { Self.minutes(end) }

    static func minutes(_ value: String) -> Int? {
        let parts = value.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) else { return nil }
        return parts[0] * 60 + parts[1]
    }

    /// "11:00 AM – 2:00 PM"
    var rangeLabel: String? {
        guard let start = startMinutes, let end = endMinutes else { return nil }
        return "\(Self.clock(start)) – \(Self.clock(end))"
    }

    static func clock(_ minutes: Int) -> String {
        let hour = minutes / 60, minute = minutes % 60
        let display = hour % 12 == 0 ? 12 : hour % 12
        return String(format: "%d:%02d %@", display, minute, hour < 12 ? "AM" : "PM")
    }
}

enum MealHoursStatus: Equatable {
    case opensLater(at: Int)
    case opensSoon(inMinutes: Int)
    case open(closesAt: Int)
    case closingSoon(inMinutes: Int)
    case closed

    var label: String {
        switch self {
        case .opensLater(let at): return "Opens at \(MealWindow.clock(at))"
        case .opensSoon(let minutes): return "Opens in \(minutes) min"
        case .open(let closesAt): return "Open now · until \(MealWindow.clock(closesAt))"
        case .closingSoon(let minutes): return "Closing in \(minutes) min"
        case .closed: return "Closed for today"
        }
    }
    var isServing: Bool {
        switch self {
        case .open, .closingSoon: return true
        default: return false
        }
    }
}

/// Published weekday hours. Expired schedules are ignored so stale times are never shown as fact.
struct MealHoursSchedule: Codable, Equatable {
    let schemaVersion: Int
    let verifiedOn: String?
    let validThrough: String?
    let weekdays: [String: [MealWindow]]
    let overrides: [String: [MealWindow]]?

    static let soonThreshold = 30

    /// Windows for a date, or nil when the schedule doesn't cover it. An empty override means closed.
    func windows(for dateKey: String) -> [MealWindow]? {
        guard schemaVersion == 1, let date = DiningDay.date(for: dateKey) else { return nil }
        if let validThrough, dateKey > validThrough { return nil }
        if let override = overrides?[dateKey] { return override }
        let weekday = DiningDay.calendar.component(.weekday, from: date)
        return weekdays[String(weekday)]
    }

    func window(for meal: String, dateKey: String) -> MealWindow? {
        windows(for: dateKey)?.first { $0.meal.localizedCaseInsensitiveCompare(meal) == .orderedSame }
    }

    /// Live status for today's meal. Other dates have no status, only their hours.
    func status(for meal: String, dateKey: String, now: Date) -> MealHoursStatus? {
        guard dateKey == DiningDay.key(for: now), let window = window(for: meal, dateKey: dateKey),
              let start = window.startMinutes, let end = window.endMinutes, start < end else { return nil }
        let parts = DiningDay.calendar.dateComponents([.hour, .minute], from: now)
        let current = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        if current < start {
            return start - current <= Self.soonThreshold ? .opensSoon(inMinutes: start - current) : .opensLater(at: start)
        }
        if current < end {
            return end - current <= Self.soonThreshold ? .closingSoon(inMinutes: end - current) : .open(closesAt: end)
        }
        return .closed
    }

    /// The meal being served now, else the next one today, else nil (fall back to the old heuristic).
    func suggestedMeal(dateKey: String, now: Date) -> String? {
        guard dateKey == DiningDay.key(for: now), let windows = windows(for: dateKey) else { return nil }
        let parts = DiningDay.calendar.dateComponents([.hour, .minute], from: now)
        let current = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        let timed = windows.compactMap { w in w.startMinutes.flatMap { s in w.endMinutes.map { (w.meal, s, $0) } } }
        if let serving = timed.first(where: { $0.1 <= current && current < $0.2 }) { return serving.0 }
        return timed.filter { $0.1 > current }.min { $0.1 < $1.1 }?.0
    }
}

struct MealHoursStorage {
    let defaults: UserDefaults
    private let key = "commons.mealHours.v1"
    private let checkedKey = "commons.mealHours.checkedAt"
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }
    func load() -> MealHoursSchedule? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(MealHoursSchedule.self, from: data)
    }
    func save(_ schedule: MealHoursSchedule, checkedAt: Date) {
        if let data = try? JSONEncoder().encode(schedule) { defaults.set(data, forKey: key) }
        defaults.set(checkedAt, forKey: checkedKey)
    }
    var checkedAt: Date? { defaults.object(forKey: checkedKey) as? Date }
}
