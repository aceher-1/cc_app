import Foundation
import Combine

@MainActor
final class NoticeStore: ObservableObject {
    @Published private(set) var cached: CachedNotice?
    @Published private(set) var clock = Date()
    private let defaults: UserDefaults
    private let service: (any NoticeFetching)?
    private var loading = false
    private let cacheKey = "commons.notice.v1"
    private let attemptKey = "commons.notice.lastAttempt"

    init(defaults: UserDefaults = .standard, service: (any NoticeFetching)? = NoticeService()) {
        self.defaults = defaults
        #if DEBUG
        if CommandLine.arguments.contains("--ui-testing") {
            self.service = nil
            return
        }
        #endif
        self.service = service
        if let data = defaults.data(forKey: cacheKey) {
            cached = try? JSONDecoder().decode(CachedNotice.self, from: data)
        }
    }

    var visible: DiningNotice? { cached?.visible(now: clock) }

    func refresh(force: Bool = false, now: Date = Date()) async {
        clock = now
        guard !loading, let service else { return }
        if !force, let attempted = defaults.object(forKey: attemptKey) as? Date,
           now >= attempted, now.timeIntervalSince(attempted) < 900 { return }
        loading = true
        defaults.set(now, forKey: attemptKey)
        defer { loading = false }
        do {
            let notice = try await service.fetchNotice()
            let value = CachedNotice(notice: notice, checkedAt: now)
            cached = value
            if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: cacheKey) }
        } catch {
            // Keep an unexpired, recently checked notice during a temporary outage.
            // Notice failures never prevent menus from loading.
        }
    }
}
