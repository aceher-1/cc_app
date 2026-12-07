import Foundation

protocol NoticeFetching {
    func fetchNotice() async throws -> DiningNotice
}

struct NoticeService: NoticeFetching {
    func fetchNotice() async throws -> DiningNotice {
        // Read the committed notice directly, so a failed menu scrape cannot block announcements.
        let url = URL(string: "https://raw.githubusercontent.com/aceher-1/cc_app/main/public/motd.json")!
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw SharedFeedError.changedFormat }
        // A removed file means there is no posted message.
        if response.statusCode == 404 {
            return DiningNotice(schemaVersion: 1, enabled: false, title: "", message: "", expiresAt: nil)
        }
        guard response.statusCode == 200, data.count <= 16384 else { throw SharedFeedError.changedFormat }
        let notice = try JSONDecoder().decode(DiningNotice.self, from: data)
        guard notice.schemaVersion == 1 else { throw SharedFeedError.changedFormat }
        return notice
    }
}
