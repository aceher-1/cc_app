import Foundation

struct DiningNotice: Codable, Equatable {
    let schemaVersion: Int
    let enabled: Bool
    let title: String
    let message: String
    let expiresAt: String?

    func isVisible(now: Date) -> Bool {
        guard schemaVersion == 1, enabled,
              !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              title.count <= 120, message.count <= 3000 else { return false }
        if let expiresAt, !expiresAt.isEmpty {
            guard let expiry = ISO8601DateFormatter().date(from: expiresAt), now < expiry else { return false }
        }
        return true
    }
}

struct CachedNotice: Codable {
    let notice: DiningNotice
    let checkedAt: Date

    func visible(now: Date) -> DiningNotice? {
        guard now >= checkedAt, now.timeIntervalSince(checkedAt) < 86400,
              notice.isVisible(now: now) else { return nil }
        return notice
    }
}
