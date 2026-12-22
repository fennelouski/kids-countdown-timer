import TVServices

final class ContentProvider: TVTopShelfContentProvider {
    override func loadTopShelfContent() async -> (any TVTopShelfContent)? {
        let recent = ShelfStore.read()
        return await MainActor.run {
            RecentTimer.carousel(recent, in: .main)
        }
    }
}
