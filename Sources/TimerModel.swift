import Foundation
import Observation

enum Theme: String, Codable, CaseIterable, Identifiable {
    case dusk, beams, coaster, blocks, snow, pumpkin, confetti, ocean, launch, candyCane, lantern
    case clockRedwoods, clockNebula, clockTide
    case fusePinball, fuseDragon, fusePinata, fuseRocket, fuseCarnival, fuseDisco
    case fuseMoonflower, fuseFireflyHeart, fuseCampfire, fuseFox, fuseNorthStar, fusePaperBoat
    case fusePopcorn, fuseBubbleBath, fusePancakes, fuseRobotWake, fuseGoose, fuseSockMonster
    case fuseDomino, fuseMarble, fuseBrickTower, fuseJigsaw, fusePaintSpill, fuseSnowHouse
    case fuseGingerbread, fuseSpringEggs, fuseTreasureChest, fuseSantaSleigh, fuseChristmasTree
    var id: Self { self }

    var title: String {
        switch self {
        case .dusk: "Moon Garden"
        case .beams: "Light Show"
        case .coaster: "Coaster Ride"
        case .blocks: "Cleanup Blocks"
        case .snow: "Winter Sky"
        case .pumpkin: "Pumpkin Glow"
        case .confetti: "Birthday Burst"
        case .ocean: "Under the Sea"
        case .launch: "Rocket Trail"
        case .clockRedwoods: "Redwoods"
        case .clockNebula: "Nebula"
        case .clockTide: "Tide"
        case .candyCane: "Candy Cane Snow"
        case .lantern: "Lantern Trail"
        default: FuseStyle(theme: self)?.title ?? "Countdown"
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
        case .clockRedwoods: "tree.fill"
        case .clockNebula: "sparkles"
        case .clockTide: "water.waves"
        case .candyCane: "snowflake.circle.fill"
        case .lantern: "lamp.table.fill"
        default: FuseStyle(theme: self)?.icon ?? "sparkles"
        }
    }

    static func suggest(for title: String, kind: Kind) -> Self {
        let words = Set(title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init))
        if words.contains("sleigh") { return .fuseSantaSleigh }
        if words.contains("christmas") && words.contains("tree") { return .fuseChristmasTree }
        let matches: [(Self, [String])] = [
            (.fusePinball, ["pinball", "arcade"]),
            (.fuseDragon, ["dragon"]), (.fusePinata, ["pinata"]),
            (.fuseCarnival, ["ferris", "carnival"]), (.fuseDisco, ["disco"]),
            (.fuseMoonflower, ["moonflower"]), (.fuseFireflyHeart, ["heart"]),
            (.fuseCampfire, ["campfire", "s'mores"]), (.fuseFox, ["fox", "dandelion"]),
            (.fusePaperBoat, ["origami", "sailing"]), (.fusePopcorn, ["popcorn", "movie"]),
            (.fuseBubbleBath, ["bath", "bubble"]), (.fusePancakes, ["pancake", "pancakes"]),
            (.fuseRobotWake, ["robot"]), (.fuseGoose, ["goose", "gosling"]),
            (.fuseSockMonster, ["sock", "socks", "laundry"]), (.fuseDomino, ["domino", "dominoes"]),
            (.fuseMarble, ["marble", "marbles"]), (.fuseBrickTower, ["brick", "bricks"]),
            (.fuseJigsaw, ["jigsaw"]), (.fusePaintSpill, ["paint", "painting"]),
            (.fuseGingerbread, ["gingerbread"]), (.fuseSpringEggs, ["egg", "eggs", "easter"]),
            (.fuseTreasureChest, ["treasure", "coins"]),
            (.candyCane, ["candy", "peppermint"]),
            (.lantern, ["lantern", "fireflies"]),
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
    var showProgressBarOverride: Bool?
    var landscapeMotionOverride: Bool?

    var animatesLandscape: Bool { landscapeMotionOverride ?? true }

    var showsProgressBar: Bool { showProgressBarOverride ?? true }

    init(id: UUID = UUID(), title: String, theme: Theme, kind: Kind,
         minutes: Int, beganAt: Date, dueAt: Date, targetTimeZone: String? = nil,
         ride: RideAppearance? = nil, showProgressBar: Bool? = nil, landscapeMotion: Bool? = nil) {
        self.id = id
        self.title = title
        self.theme = theme
        self.kind = kind
        self.minutes = max(1, min(1_440, minutes))
        self.beganAt = beganAt
        self.dueAt = dueAt
        self.targetTimeZone = targetTimeZone
        self.showProgressBarOverride = showProgressBar
        self.landscapeMotionOverride = landscapeMotion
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
                     ride: theme == .coaster ? rideLook.rerolled() : ride,
                     showProgressBar: showProgressBarOverride, landscapeMotion: landscapeMotionOverride)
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

    /// The minute zero first appears at 0:59 (or at the beginning of a short timer).
    /// The same logical time as the countdown keeps the fade still during a pause.
    func durationPrefix(at now: Date, reduceMotion: Bool = false) -> DurationPrefix {
        let effectiveNow = pausedAt ?? now
        let zeroSince = max(beganAt, dueAt.addingTimeInterval(-59))
        let age = effectiveNow.timeIntervalSince(zeroSince)
        func visibility(from start: TimeInterval) -> Double {
            if reduceMotion { return age < start ? 1 : 0 }
            return 1 - max(0, min(1, (age - start) / 2))
        }
        return DurationPrefix(zero: visibility(from: 7), colon: visibility(from: 9))
    }

    /// Keep the normal 50% readout through the deadline, then fade to zero in one second.
    func readoutOpacity(at now: Date) -> Double {
        let age = (pausedAt ?? now).timeIntervalSince(dueAt)
        return 0.5 * (1 - min(1, max(0, age)))
    }

    func sample(at now: Date) -> TimerSample {
        let time = max(0, dueAt.timeIntervalSince(pausedAt ?? now))
        let span = max(1, dueAt.timeIntervalSince(beganAt))
        return TimerSample(seconds: Int(ceil(min(time, 3_200_000_000))), elapsed: min(1, max(0, 1 - time / span)))
    }
}

struct DurationPrefix {
    let zero: Double
    let colon: Double
}

struct TimerSample {
    let seconds: Int
    let elapsed: Double
    var done: Bool { seconds == 0 }
    var clock: String {
        let h = seconds / 3_600, m = (seconds / 60) % 60, s = seconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
    var spokenRemaining: String {
        let parts = [(day, "day"), (hour, "hour"), (minute, "minute"), (second, "second")]
        let units = parts.filter { $0.0 > 0 }.map { count, unit in
            "\(count) \(unit)" + (count == 1 ? "" : "s")
        }
        return done ? "0 seconds remaining" : units.joined(separator: ", ") + " remaining"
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
