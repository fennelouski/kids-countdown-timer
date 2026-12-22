import Foundation
import Security
import TVServices

struct RecentTimer: Codable, Equatable {
    let id: UUID
    let title: String
    let detail: String
    let symbol: String
    let theme: String
    var artwork: String?

    var url: URL { URL(string: "kidscountdowntimer://timer/\(id.uuidString)")! }

    static func destination(_ url: URL) -> UUID? {
        guard url.scheme == "kidscountdowntimer", ["timer", "details"].contains(url.host ?? ""),
              url.pathComponents.count == 2, url.query == nil, url.fragment == nil else { return nil }
        return UUID(uuidString: url.lastPathComponent)
    }

    static func latest(_ library: [Self], previous: [UUID], opening: UUID?) -> [Self] {
        let byID = Dictionary(uniqueKeysWithValues: library.map { ($0.id, $0) })
        var seen = Set<UUID>()
        let order = [opening].compactMap { $0 } + previous + library.map(\.id)
        return Array(order.compactMap { seen.insert($0).inserted ? byID[$0] : nil }.prefix(5))
    }
}

// A local, device-only snapshot. The extension never receives library write access.
enum ShelfStore {
    private static var query: [String: Any]? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "ShelfAccessGroup") as? String,
              !group.isEmpty else { return nil }
        return [kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: "KidsCountdown.TopShelf",
                kSecAttrAccount as String: "Recent",
                kSecAttrAccessGroup as String: group]
    }

    static func read() -> [RecentTimer] {
        guard var q = query else { return [] }
        q[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return [] }
        return (try? JSONDecoder().decode([RecentTimer].self, from: data)) ?? []
    }

    static func write(_ items: [RecentTimer]) -> OSStatus {
        guard var q = query, let data = try? JSONEncoder().encode(items) else { return errSecParam }
        if items.isEmpty { return SecItemDelete(q as CFDictionary) }
        let update = [kSecValueData as String: data]
        let result = SecItemUpdate(q as CFDictionary, update as CFDictionary)
        guard result == errSecItemNotFound else { return result }
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(q as CFDictionary, nil)
    }
}

extension RecentTimer {
    var detailsURL: URL { URL(string: "kidscountdowntimer://details/\(id.uuidString)")! }

    // The Home Screen reads these URLs after the extension exits. Use shipped
    // resources that survive cache eviction and require no network or rendering.
    @MainActor static func carousel(_ timers: [Self], in bundle: Bundle) -> TVTopShelfCarouselContent? {
        let heading = bundle.localizedString(forKey: "Recent timers", value: nil, table: nil)
        let items = timers.compactMap { timer -> TVTopShelfCarouselItem? in
            let name = timer.artwork ?? "shelf-clockBalloonValley"
            guard let image = bundle.url(forResource: name, withExtension: "jpg", subdirectory: "Artwork") ??
                    bundle.url(forResource: "shelf-clockBalloonValley", withExtension: "jpg", subdirectory: "Artwork") else { return nil }
            let item = TVTopShelfCarouselItem(identifier: "scene-v1-\(timer.id.uuidString)-\(name)")
            item.title = timer.title
            item.contextTitle = heading + " · " + timer.detail
            item.summary = timer.theme
            item.setImageURL(image, for: [])
            item.setImageURL(image, for: .screenScale1x)
            item.setImageURL(image, for: .screenScale2x)
            item.playAction = TVTopShelfAction(url: timer.url)
            item.displayAction = TVTopShelfAction(url: timer.detailsURL)
            return item
        }
        return items.isEmpty ? nil : TVTopShelfCarouselContent(style: .details, items: items)
    }
}
