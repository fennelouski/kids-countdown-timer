import Foundation

/// Only bounded counters cross this boundary. No timer, file, free text,
/// device identifier or sequence of events is part of a report.
struct UsageBatch: Codable, Equatable {
    let nonce: UUID
    let platform: String
    let counts: [String: Int]
}

@MainActor
final class Usage {
    static let shared: Usage = {
        #if DEBUG
        for key in ["KIDS_COUNTDOWN_QA_SUITE", "KIDS_COUNTDOWN_MAC_QA_SUITE"] {
            if let raw = ProcessInfo.processInfo.environment[key], let id = UUID(uuidString: raw),
               let suite = UserDefaults(suiteName: "UsageQA." + id.uuidString) {
                return Usage(defaults: suite)
            }
        }
        #endif
        return Usage(defaults: .standard)
    }()
    enum Action: String, CaseIterable {
        case launch, create, edit, delete, duration, date, finish, restart, pause, resume, adjust
        case photo, video, export, airplay, coaster, fuse, scenery, castle, webSling, hwvh, other
        case short, medium, long
    }

    #if os(tvOS)
    static let platform = "tvOS"
    #elseif os(iOS)
    static let platform = "iOS"
    #else
    static let platform = "macOS"
    #endif

    // Only enable a reviewed, first-party collection host in an approved build.
    static var endpoint: URL? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "CountdownUsageEndpoint") as? String,
              value == "https://countdown.nathanfennel.com/api/usage" else { return nil }
        return URL(string: value)
    }

    private struct State: Codable {
        var counts: [String: Int] = [:]
        var pending: UsageBatch?
        var nextAttempt = Date.distantPast
    }
    private let defaults: UserDefaults
    private let key: String
    private var state: State?
    private var countedLaunch = false
    private var upload: Task<Void, Never>?
    private var session: URLSession?

    init(defaults: UserDefaults) {
        self.defaults = defaults
        // Local-only permission never turns into network consent on upgrade.
        key = Self.endpoint == nil ? "usage.local.v1" : "usage.share.v1"
        if let data = defaults.data(forKey: key) { state = try? JSONDecoder().decode(State.self, from: data) }
    }

    var enabled: Bool { state != nil }
    var summary: String {
        Action.allCases.compactMap {
            let k = $0.rawValue
            let count = (state?.counts[k] ?? 0) + (state?.pending?.counts[k] ?? 0)
            return count == 0 ? nil : "\(k)=\(count)"
        }.joined(separator: " ")
    }

    func enable(_ on: Bool) {
        upload?.cancel()
        session?.invalidateAndCancel()
        session = nil
        upload = nil
        for id in ["usage.local.v1", "usage.share.v1"] { defaults.removeObject(forKey: id) }
        state = on ? State() : nil
        persist()
    }

    private func persist() {
        if let state, let data = try? JSONEncoder().encode(state) { defaults.set(data, forKey: key) }
    }

    func launched() {
        guard !countedLaunch else { return }
        countedLaunch = true
        count(.launch)
    }

    func count(_ actions: Action...) {
        guard var current = state else { return }
        for action in actions {
            let key = action.rawValue
            current.counts[key] = min(9999, (current.counts[key] ?? 0) + 1)
        }
        state = current
        persist()
        flush()
    }

    func opened(_ timer: Countdown) {
        guard enabled else { return }
        let scene: Action
        if let media = timer.backgroundMedia { scene = media.isVideo ? .video : .photo }
        else if timer.theme == .webSling { scene = .webSling }
        else if timer.theme == .hwvh { scene = .hwvh }
        else if timer.theme == .coaster { scene = .coaster }
        else if timer.theme.isCastle { scene = .castle }
        else if timer.burningFuse != nil { scene = .fuse }
        else if timer.theme.rawValue.hasPrefix("clock") { scene = .scenery }
        else { scene = .other }
        if timer.kind == .date { count(.date, scene) }
        else {
            let seconds = timer.durationSeconds
            count(.duration, scene, seconds <= 300 ? .short : seconds <= 1200 ? .medium : .long)
        }
    }

    private func flush() {
        guard let url = Self.endpoint, upload == nil, var current = state,
              Date.now >= current.nextAttempt else { return }
        if current.pending == nil {
            guard current.counts.values.reduce(0, +) >= 10 else { return }
            current.pending = UsageBatch(nonce: UUID(), platform: Self.platform, counts: current.counts)
            current.counts = [:]
        }
        guard let batch = current.pending, let data = try? JSONEncoder().encode(batch) else { return }
        current.nextAttempt = Date.now.addingTimeInterval(86400)
        state = current
        persist()
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.urlCache = nil
        let connection = URLSession(configuration: config)
        session = connection
        var request = URLRequest(url: url, timeoutInterval: 8)
        request.httpMethod = "POST"
        request.httpBody = data
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Countdown", forHTTPHeaderField: "User-Agent")
        request.setValue("*", forHTTPHeaderField: "Accept-Language")
        upload = Task {
            let result = try? await connection.data(for: request)
            connection.finishTasksAndInvalidate()
            guard !Task.isCancelled, state?.pending?.nonce == batch.nonce else { return }
            if (result?.1 as? HTTPURLResponse)?.statusCode == 204 {
                state?.pending = nil
                persist()
            }
            session = nil
            upload = nil
        }
    }
}
