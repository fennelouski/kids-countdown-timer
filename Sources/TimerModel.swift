import Foundation
import Observation

enum Theme: String, Codable, CaseIterable, Identifiable {
    case dusk, beams, coaster, blocks, snow, pumpkin, confetti, ocean, launch
    var id: Self { self }

    var title: String {
        switch self {
        case .dusk: "Moon Garden"
        case .beams: "Light Show"
        case .coaster: "Coaster Ride"
        case .blocks: "Cleanup Blocks"
        case .snow: "Snow Globe"
        case .pumpkin: "Pumpkin Glow"
        case .confetti: "Birthday Burst"
        case .ocean: "Under the Sea"
        case .launch: "Rocket Trail"
        }
    }

    var icon: String {
        switch self {
        case .dusk: "moon.stars.fill"
        case .beams: "sparkles"
        case .coaster: "point.topleft.down.to.point.bottomright.curvepath"
        case .blocks: "square.stack.3d.up.fill"
        case .snow: "snowflake"
        case .pumpkin: "flame.fill"
        case .confetti: "party.popper.fill"
        case .ocean: "water.waves"
        case .launch: "paperplane.fill"
        }
    }

    static func suggest(for title: String, kind: Kind) -> Self {
        let words = Set(title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init))
        let matches: [(Self, [String])] = [
            (.snow, ["christmas", "snow", "winter", "santa", "sinterklaas"]),
            (.pumpkin, ["halloween", "pumpkin", "spooky"]),
            (.confetti, ["birthday", "party", "celebration"]),
            (.ocean, ["ocean", "beach", "swim", "pool", "sea"]),
            (.coaster, ["coaster", "rollercoaster", "rides", "park", "vacation"]),
            (.dusk, ["bed", "bedtime", "sleep", "pajamas", "pyjamas", "nap"]),
            (.blocks, ["clean", "cleanup", "tidy", "chores", "toys", "cleaning"]),
            (.launch, ["shoes", "leave", "rocket", "space", "launch"])
        ]
        return matches.first(where: { !words.isDisjoint(with: $0.1) })?.0 ?? (kind == .date ? .confetti : .beams)
    }
}

enum Kind: String, Codable, CaseIterable, Identifiable {
    case duration, date
    var id: Self { self }
    var title: String { self == .duration ? "Minutes" : "Date" }
}

struct Countdown: Codable, Identifiable, Equatable {
    let id: UUID
    var title: String
    var theme: Theme
    var kind: Kind
    var minutes: Int
    var beganAt: Date
    var dueAt: Date
    var pausedAt: Date?
    var targetTimeZone: String?
    var ride: RideAppearance?

    init(id: UUID = UUID(), title: String, theme: Theme, kind: Kind,
         minutes: Int, beganAt: Date, dueAt: Date, targetTimeZone: String? = nil, ride: RideAppearance? = nil) {
        self.id = id
        self.title = title
        self.theme = theme
        self.kind = kind
        self.minutes = max(1, min(1_440, minutes))
        self.beganAt = beganAt
        self.dueAt = dueAt
        self.targetTimeZone = targetTimeZone
        self.ride = ride
    }

    static func duration(title: String, minutes: Int, theme: Theme, now: Date) -> Self {
        let minutes = max(1, min(1_440, minutes))
        return .init(title: title, theme: theme, kind: .duration, minutes: minutes,
                     beganAt: now, dueAt: now.addingTimeInterval(TimeInterval(minutes) * 60))
    }

    func restarted(at now: Date) -> Self {
        guard kind == .duration else { return self }
        return .init(id: id, title: title, theme: theme, kind: .duration, minutes: minutes,
                     beganAt: now, dueAt: now.addingTimeInterval(TimeInterval(minutes) * 60),
                     ride: theme == .coaster ? rideLook.rerolled() : ride)
    }

    var rideLook: RideAppearance { ride ?? .legacy(id: id) }

    var isPaused: Bool { pausedAt != nil }

    func toggledPause(at now: Date) -> Self {
        guard kind == .duration else { return self }
        var next = self
        if let pausedAt {
            let offset = max(0, now.timeIntervalSince(pausedAt))
            next.beganAt = beganAt.addingTimeInterval(offset)
            next.dueAt = dueAt.addingTimeInterval(offset)
            next.pausedAt = nil
        } else if now < dueAt {
            next.pausedAt = now
        }
        return next
    }

    func targetLabel(compact: Bool = false) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = compact ? .medium : .full
        formatter.timeZone = targetTimeZone.flatMap(TimeZone.init(identifier:)) ?? .current
        return formatter.string(from: dueAt)
    }

    func targetClock() -> String {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.timeZone = targetTimeZone.flatMap(TimeZone.init(identifier:)) ?? .current
        let zone = formatter.timeZone?.abbreviation(for: dueAt) ?? ""
        return formatter.string(from: dueAt) + " " + zone
    }

    func sample(at now: Date) -> TimerSample {
        let time = max(0, dueAt.timeIntervalSince(pausedAt ?? now))
        let span = max(1, dueAt.timeIntervalSince(beganAt))
        return TimerSample(seconds: Int(ceil(min(time, 3_200_000_000))), elapsed: min(1, max(0, 1 - time / span)))
    }
}

struct TimerSample {
    let seconds: Int
    let elapsed: Double
    var done: Bool { seconds == 0 }
    var clock: String {
        let h = seconds / 3_600, m = (seconds / 60) % 60, s = seconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
    var day: Int { seconds / 86_400 }
    var hour: Int { (seconds / 3_600) % 24 }
    var minute: Int { (seconds / 60) % 60 }
    var second: Int { seconds % 60 }
}

enum EventPreset: String, CaseIterable, Identifiable {
    case halloween = "Halloween", christmas = "Christmas", vacation = "Vacation", birthday = "Birthday", custom = "My own event"
    var id: Self { self }

    func date(after now: Date, calendar: Calendar = .current) -> Date {
        let monthDay: (Int, Int)
        switch self {
        case .halloween: monthDay = (10, 31)
        case .christmas: monthDay = (12, 25)
        case .vacation: return calendar.date(byAdding: .day, value: 14, to: now) ?? now.addingTimeInterval(1_209_600)
        case .birthday, .custom: return calendar.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(86_400)
        }
        let midnight = calendar.startOfDay(for: now)
        return calendar.nextDate(after: midnight, matching: DateComponents(month: monthDay.0, day: monthDay.1, hour: 0, minute: 0),
                                 matchingPolicy: .nextTime) ?? now.addingTimeInterval(86_400)
    }
}

@Observable
final class Library {
    private(set) var timers: [Countdown] = []
    private let defaults: UserDefaults
    static let key = "countdown-library-v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key), let decoded = try? JSONDecoder().decode([Countdown].self, from: data) {
            timers = decoded
        }
    }

    func save(_ timer: Countdown) {
        if let index = timers.firstIndex(where: { $0.id == timer.id }) {
            timers[index] = timer
        } else {
            timers.insert(timer, at: 0)
        }
        if let encoded = try? JSONEncoder().encode(timers) { defaults.set(encoded, forKey: Self.key) }
    }

    func remove(_ id: UUID) {
        timers.removeAll { $0.id == id }
        if let encoded = try? JSONEncoder().encode(timers) { defaults.set(encoded, forKey: Self.key) }
    }
}
