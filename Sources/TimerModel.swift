import Foundation
import Observation

func tr(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}

enum TimerName {
    private static let minor: Set<String> = [
        "a", "an", "and", "as", "at", "by", "for", "from", "in", "of", "on", "or", "the", "to", "with"
    ]

    // Keep punctuation, possessives and intentional casing such as LEGO or iPad.
    static func titleCase(_ input: String, locale: Locale = .current) -> String {
        let words = input.matches(of: #/[\p{L}\p{M}\p{N}]+(?:['’][\p{L}\p{M}\p{N}]+)*/#)
        var result = input
        for (index, match) in words.enumerated().reversed() {
            let word = String(match.output)
            guard let first = word.first, first.isLowercase, !word.contains(where: \.isUppercase) else { continue }
            if locale.language.languageCode?.identifier == "en", index > 0, index < words.count - 1,
               minor.contains(word) { continue }
            result.replaceSubrange(match.range, with: String(first).capitalized(with: locale) + word.dropFirst())
        }
        return result
    }
}

/// Relative to the timer deadline, never to a view's appearance. The first
/// beats belong to the existing celebration, star flight or camera pullback.
enum SceneryFall {
    static let start = 3.4
    static let stagger = 1.15
    static let travel = 0.95
    static let end = start + stagger + travel

    static func fraction(age: Double?, item: Int) -> Double {
        guard let age, age > start else { return 0 }
        let phase = Double((item &* 613 &+ 151) % 997) / 997
        let t = min(1, max(0, (age - start - phase * stagger) / travel))
        return t*t
    }
}

enum Local {
    static let english = Bundle.main.preferredLocalizations.first?.hasPrefix("en") ?? true

    static func digits(_ number: Int, _ width: Int = 1) -> String {
        number.formatted(.number.grouping(.never).precision(.integerLength(width...)))
    }

    // A colon between Arabic-Indic numbers can reorder the fields even in
    // a left-to-right view. Mark the separators without changing the digits.
    static let clockSeparator = Locale.current.language.characterDirection == .rightToLeft
        ? "\u{200e}:\u{200e}" : ":"

    static func minutes(_ count: Int, full: Bool = false) -> String {
        unit(count, .minute, full: full)
    }

    static func duration(_ seconds: Int, full: Bool = false) -> String {
        if seconds.isMultiple(of: 60) { return minutes(seconds / 60, full: full) }
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.minute, .second]
        formatter.unitsStyle = full ? .full : .short
        formatter.zeroFormattingBehavior = .dropAll
        return formatter.string(from: TimeInterval(seconds)) ?? digits(seconds)
    }

    static func unit(_ count: Int, _ unit: NSCalendar.Unit, full: Bool = true) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = unit
        formatter.unitsStyle = full ? .full : .short
        var parts = DateComponents()
        switch unit {
        case .year: parts.year = count
        case .month: parts.month = count
        case .weekOfMonth: parts.weekOfMonth = count
        case .day: parts.day = count
        case .hour: parts.hour = count
        default: parts.minute = count
        }
        return formatter.string(from: parts) ?? digits(count)
    }
}


enum Theme: String, Codable, CaseIterable, Identifiable {
    var isCastle: Bool { self == .goodnight || self == .clockMoonCastle }
    var isAutoplay: Bool { self == .webSling || self == .hwvh }
    case goodnight, webSling, hwvh
    case dusk, beams, coaster, blocks, snow, pumpkin, confetti, ocean, launch, candyCane, lantern
    case clockRedwoods, clockNebula, clockTide, clockSolstice
    case clockValley, clockAtolls, clockGlacier
    case clockBalloonValley, clockWindmillHills, clockFireflyMeadow
    case clockMoonCastle, clockBeaconBay, clockPaperFleet
    case clockLotusPond, clockCoralGarden, clockJellyfishDrift
    case clockStarObservatory, clockMidnightExpress, clockSkyLanterns
    case fusePinball, fuseDragon, fusePinata, fuseRocket, fuseCarnival, fuseDisco
    case fuseMoonflower, fuseFireflyHeart, fuseCampfire, fuseFox, fuseNorthStar, fusePaperBoat
    case fusePopcorn, fuseBubbleBath, fusePancakes, fuseRobotWake, fuseGoose, fuseSockMonster
    case fuseDomino, fuseMarble, fuseBrickTower, fuseJigsaw, fusePaintSpill, fuseSnowHouse
    case fuseGingerbread, fuseSpringEggs, fuseTreasureChest, fuseSantaSleigh, fuseChristmasTree
    var id: Self { self }

    var title: String {
        switch self {
        case .goodnight: tr("Goodnight Castle")
        case .webSling: tr("WebSling Autoplay")
        case .hwvh: tr("Racetrack")
        case .dusk: tr("Moon Garden")
        case .beams: tr("Light Show")
        case .coaster: tr("Coaster Ride")
        case .blocks: tr("Cleanup Blocks")
        case .snow: tr("Winter Sky")
        case .pumpkin: tr("Pumpkin Glow")
        case .confetti: tr("Birthday Burst")
        case .ocean: tr("Under the Sea")
        case .launch: tr("Rocket Trail")
        case .clockRedwoods: tr("Redwoods")
        case .clockNebula: tr("Nebula")
        case .clockTide: tr("Tide")
        case .clockSolstice: tr("Solstice")
        case .clockGlacier: tr("Glacier")
        case .clockAtolls: tr("Atolls")
        case .clockValley: tr("Valley")
        case .clockBalloonValley: tr("Balloon Valley")
        case .clockWindmillHills: tr("Windmill Hills")
        case .clockFireflyMeadow: tr("Firefly Meadow")
        case .clockMoonCastle: tr("Moon Castle")
        case .clockBeaconBay: tr("Beacon Bay")
        case .clockPaperFleet: tr("Paper Fleet")
        case .clockLotusPond: tr("Lotus Pond")
        case .clockCoralGarden: tr("Coral Garden")
        case .clockJellyfishDrift: tr("Jellyfish Drift")
        case .clockStarObservatory: tr("Star Observatory")
        case .clockMidnightExpress: tr("Midnight Express")
        case .clockSkyLanterns: tr("Sky Lanterns")
        case .candyCane: tr("Candy Cane Snow")
        case .lantern: tr("Lantern Trail")
        default: FuseStyle(theme: self)?.title ?? tr("Timer")
        }
    }

    var icon: String {
        switch self {
        case .goodnight, .dusk: "moon.stars.fill"
        case .webSling: "cube.transparent"
        case .hwvh: "flag.checkered"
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
        case .clockSolstice: "moon.haze.fill"
        case .clockGlacier: "mountain.2.fill"
        case .clockAtolls: "water.waves"
        case .clockValley: "sun.horizon.fill"
        case .clockBalloonValley: "balloon.fill"
        case .clockWindmillHills: "wind"
        case .clockFireflyMeadow: "sparkles"
        case .clockMoonCastle: "moon.stars.fill"
        case .clockBeaconBay: "light.beacon.max.fill"
        case .clockPaperFleet: "sailboat.fill"
        case .clockLotusPond: "leaf.fill"
        case .clockCoralGarden: "fish.fill"
        case .clockJellyfishDrift: "water.waves"
        case .clockStarObservatory: "telescope"
        case .clockMidnightExpress: "tram.fill"
        case .clockSkyLanterns: "flame.fill"
        case .candyCane: "snowflake.circle.fill"
        case .lantern: "lamp.table.fill"
        default: FuseStyle(theme: self)?.icon ?? "sparkles"
        }
    }

    // Older Christmas timers used Winter Sky before the illustrated tree existed.
    var calendarArt: FuseStyle? { self == .snow ? .christmasTree : FuseStyle(theme: self) }

    static func suggest(for title: String, kind: Kind) -> Self {
        if !Local.english {
            let activities: [(String, Theme)] = [("Bedtime", .dusk), ("Get Ready for Bed", .goodnight),
                ("Cleanup", .blocks), ("Coaster Ride", .coaster), ("Birthday", .confetti),
                ("Christmas", .fuseChristmasTree), ("Halloween", .pumpkin), ("Easter", .fuseSpringEggs)]
            if let match = activities.first(where: { title.localizedCaseInsensitiveContains(tr($0.0)) }) {
                return match.1
            }
            if let match = allCases.first(where: { !$0.isAutoplay && title.localizedCaseInsensitiveCompare($0.title) == .orderedSame }) {
                return match
            }
        }
        let words = Set(title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init))
        if kind == .date {
            if words.contains("christmas") && !words.contains("sleigh") { return .fuseChristmasTree }
            if words.contains("valentine") || words.contains("valentines") { return .fuseFireflyHeart }
            if words.contains("new") && !words.isDisjoint(with: ["year", "years"]) { return .fuseDisco }
        }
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
    var title: String { self == .duration ? tr("Minutes") : tr("Date") }
}

enum HWvHTrack: Int, CaseIterable, Codable, Identifiable, Sendable {
    // IDs also identify saved courses and bundled preview images.
    case wiggleWorm = 0, mountKaboom = 1, loopyLouie = 2, jumpyJunction = 3
    case loopDeLeap = 4, thunderMountain = 5, megaMega = 6
    var id: Int { rawValue }

    var title: String {
        switch self {
        case .wiggleWorm: "Wiggle Worm"
        case .mountKaboom: "Mount Kaboom"
        case .loopyLouie: "Loopy Louie"
        case .jumpyJunction: "Jumpy Junction"
        case .loopDeLeap: "Loop-de-Leap"
        case .thunderMountain: "Thunder Mountain"
        case .megaMega: "The Mega Mega Track"
        }
    }
}

struct WebSlingLook: Codable, Equatable, Hashable {
    enum World: String, Codable, CaseIterable {
        case surprise, meadow, snowfield, desert
        var title: String {
            switch self {
            case .surprise: tr("Surprise Me")
            case .meadow: tr("Meadow")
            case .snowfield: tr("Snowfield")
            case .desert: tr("Desert")
            }
        }
    }

    enum Activity: String, Codable, CaseIterable {
        case surprise, explore, cabin, tower, barter
        var title: String {
            switch self {
            case .surprise: tr("Surprise Me")
            case .explore: tr("Explore")
            case .cabin: tr("Build a Cabin")
            case .tower: tr("Build a Tower")
            case .barter: tr("Barter")
            }
        }
    }

    var world: World = .surprise
    var activity: Activity = .surprise
}

enum CountdownTextSize: Int, Codable, CaseIterable {
    case small = 50, standard = 100, large = 200, extraLarge = 400, huge = 800

    var scale: Double { Double(rawValue) / 100 }
    var label: String { scale.formatted(.number.precision(.fractionLength(0...1))) + "×" }

    // The optional suggestion service still speaks the old size vocabulary.
    var suggestionSize: Int {
        switch self {
        case .small: 75
        case .standard: 100
        case .large: 125
        case .extraLarge, .huge: 150
        }
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.singleValueContainer()
        let stored = try values.decode(Int.self)
        switch stored {
        case 75: self = .small
        case 125: self = .large
        case 150: self = .extraLarge
        default:
            guard let size = Self(rawValue: stored) else {
                throw DecodingError.dataCorruptedError(in: values, debugDescription: "Unknown countdown size")
            }
            self = size
        }
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.singleValueContainer()
        try values.encode(rawValue)
    }
}

enum CountdownReadoutFit {
    static func scale(requested: CGFloat, content: CGSize, available: CGSize) -> CGFloat {
        guard content.width > 0, content.height > 0 else { return 1 }
        return max(0, min(requested, available.width / content.width, available.height / content.height))
    }
}

struct Countdown: Codable, Identifiable, Equatable {
    static let maximumMinutes = 999_999
    let id: UUID
    var title: String
    var theme: Theme
    var kind: Kind
    var minutes: Int
    // Existing saved timers have only whole minutes. Keep the configured
    // remainder independent of changes to the live deadline.
    private(set) var extraSeconds: Int?
    var durationSeconds: Int { minutes * 60 + (extraSeconds ?? 0) }
    var beganAt: Date
    var dueAt: Date
    var pausedAt: Date?
    var targetTimeZone: String?
    var ride: RideAppearance?
    var webSlingLook: WebSlingLook?
    var webSlingSeed: UInt32?
    var hwvhTrack: HWvHTrack?
    var hwvhSeed: UInt32?
    // Persist the generated ID, format and loop duration. The source URL,
    // album, file name and any access grants stay out of the timer.
    var backgroundMedia: BackgroundMedia?
    var activeWebSlingSeed: UInt32 { webSlingSeed ?? stableSeed }
    var activeHWvHSeed: UInt32 { hwvhSeed ?? stableSeed }
    var textSizeOverride: CountdownTextSize?
    var textSize: CountdownTextSize { textSizeOverride ?? .standard }
    var showProgressBarOverride: Bool?
    var landscapeMotionOverride: Bool?
    var fuseSound: Bool?
    var storySeed: UInt32?
    var fuseSeed: UInt32?
    var fuseMaterial: FuseMaterial?
    var activeFuseMaterial: FuseMaterial { fuseMaterial ?? .shuffled(seed: fuseRun) }

    // The UUID supplies stable randomness for previously saved timers.
    private var stableSeed: UInt32 { withUnsafeBytes(of: id.uuid) { $0.loadUnaligned(as: UInt32.self) } }
    var fuseRun: UInt32 { fuseSeed ?? stableSeed }
    var fuseSoundName: String { ["FuseHiss", "FuseCrackle", "FuseFizz"][Int(fuseRun % 3)] }
    // Optional fields keep libraries written by earlier builds readable.
    var starterKey: String?
    var randomLook: Bool?
    var automaticTitle: Bool?
    var ready: Bool?
    var eventPreset: EventPreset?

    var displayTitle: String {
        if isNewYear { return newYearName(year: newYearCalendar.component(.year, from: dueAt)) }
        if starterKey != nil { return tr(title) }
        if backgroundMedia != nil && title.isEmpty {
            return kind == .duration ? tr("Timer") : targetLabel(compact: true)
        }
        guard automaticTitle == true else { return title }
        let look = randomLook == true ? tr("Random") : theme == .coaster ? rideLook.layout.title : theme.title
        if kind == .duration { return Local.duration(durationSeconds) + " · " + look }
        return [eventPreset.map { tr($0.rawValue) }, targetLabel(), targetClock(), look]
            .compactMap { $0 }.joined(separator: " · ")
    }

    // Library titles can include the target time and look. Playback needs only the event.
    var playbackEventName: String? {
        guard kind == .date else { return nil }
        if isNewYear { return displayTitle }
        if let starterKey {
            return starterKey.hasPrefix("christmas-") ? tr("Christmas Day") : tr(title)
        }
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if automaticTitle != true && !name.isEmpty { return name }
        if let eventPreset, eventPreset != .custom {
            return eventPreset == .christmas ? tr("Christmas Day") : tr(eventPreset.rawValue)
        }
        return targetLabel(compact: true)
    }

    var animatesLandscape: Bool { landscapeMotionOverride ?? true }

    var showsProgressBar: Bool { kind == .duration && (showProgressBarOverride ?? true) }

    // Special annual date world; the backing disco theme stays compatible with older saved timers.
    var isNewYear: Bool {
        kind == .date && (eventPreset == .newYear || starterKey?.hasPrefix("eve-") == true)
    }

    // Resolve the year from the saved midnight, even when viewed after the
    // ball drops or in a different time zone. Preserve personal event names.
    func newYearName(year: Int) -> String {
        guard starterKey != nil || automaticTitle == true || title.isEmpty ||
                title == EventPreset.newYear.rawValue || title == tr(EventPreset.newYear.rawValue) else { return title }
        return Local.digits(year, 4)
    }
    mutating func recognizeNewYearPreset() {
        guard kind == .date, theme == .fuseDisco, backgroundMedia == nil else { return }
        let c = newYearCalendar.dateComponents([.month,.day,.hour,.minute,.second], from: dueAt)
        guard c.month == 1, c.day == 1, c.hour == 0, c.minute == 0, c.second == 0 else { return }
        let words = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if Theme.suggest(for: words, kind: .date) == .fuseDisco ||
            words.localizedCaseInsensitiveContains(tr("New Year’s Eve")) {
            eventPreset = .newYear
        }
    }

    var dateIllustration: FuseStyle? { kind == .date && !isNewYear ? theme.calendarArt : nil }
    var newYearCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = targetTimeZone.flatMap(TimeZone.init(identifier:)) ?? .current
        return calendar
    }
    var burningFuse: FuseStyle? { kind == .duration ? FuseStyle(theme: theme) : nil }

    init(id: UUID = UUID(), title: String, theme: Theme, kind: Kind,
         minutes: Int, extraSeconds: Int = 0, beganAt: Date, dueAt: Date, targetTimeZone: String? = nil,
         ride: RideAppearance? = nil, showProgressBar: Bool? = nil, landscapeMotion: Bool? = nil) {
        self.id = id
        self.title = title
        self.theme = theme
        self.kind = kind
        let half = kind == .duration && extraSeconds == 30 && minutes < Self.maximumMinutes
        self.minutes = max(half ? 0 : 1, min(Self.maximumMinutes, minutes))
        self.extraSeconds = half ? 30 : nil
        self.beganAt = beganAt
        self.dueAt = kind == .duration ? min(dueAt, beganAt.addingTimeInterval(Double(Self.maximumMinutes) * 60)) : dueAt
        self.targetTimeZone = targetTimeZone
        self.showProgressBarOverride = showProgressBar
        self.landscapeMotionOverride = landscapeMotion
        self.ride = ride
    }

    static func duration(title: String, minutes: Int, theme: Theme, now: Date) -> Self {
        let minutes = max(1, min(Self.maximumMinutes, minutes))
        return .init(title: title, theme: theme, kind: .duration, minutes: minutes,
                     beganAt: now, dueAt: now.addingTimeInterval(TimeInterval(minutes) * 60))
    }

    func restarted(at now: Date) -> Self {
        guard kind == .duration else { return self }
        var next = self
        next.beganAt = now
        next.dueAt = now.addingTimeInterval(TimeInterval(durationSeconds))
        next.pausedAt = nil
        next.ready = nil
        if randomLook == true {
            next.theme = Theme.allCases.filter { $0 != theme && !$0.isAutoplay }.randomElement() ?? .beams
        }
        if next.theme == .webSling { next.webSlingSeed = .random(in: .min ... .max) }
        if next.theme == .hwvh { next.hwvhSeed = .random(in: .min ... .max) }
        if next.theme.isCastle { next.storySeed = .random(in: .min ... .max) }
        if FuseStyle(theme: next.theme) != nil { next.fuseSeed = UInt32.random(in: .min ... .max) }
        if next.theme == .coaster { next.ride = rideLook.rerolled() }
        return next
    }

    func adjustingRemaining(by seconds: TimeInterval, at now: Date) -> Self {
        let clock = pausedAt ?? now
        guard kind == .duration, dueAt > clock else { return self }
        // A shortcut can skip to the finale, but subtracting time during it
        // must never make the clock count back up to ten.
        let minimum = min(dueAt, clock.addingTimeInterval(10))
        var next = self
        next.dueAt = min(clock.addingTimeInterval(Double(Self.maximumMinutes) * 60),
                         max(minimum, dueAt.addingTimeInterval(seconds)))
        return next
    }

    func finalBeat(at now: Date) -> (intensity: Double, pulse: Double) {
        let remaining = dueAt.timeIntervalSince(pausedAt ?? now)
        guard theme != .goodnight, remaining > 0 && remaining <= 10 else { return (0, 0) }
        let beat = ceil(remaining) - remaining
        return ((11 - ceil(remaining)) / 10, pow(max(0, 1 - beat * 2.4), 3))
    }

    var rideLook: RideAppearance { ride ?? .legacy(id: id) }

    var isPaused: Bool { pausedAt != nil }

    func toggledPause(at now: Date) -> Self {
        guard kind == .duration else { return self }
        var next = self
        if let pausedAt {
            // Shift both ends even if the device clock moved back while paused.
            let offset = now.timeIntervalSince(pausedAt)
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

    /// Fade from the appropriate contrast for each clock over the same one-second interval.
    func readoutOpacity(at now: Date) -> Double {
        let age = (pausedAt ?? now).timeIntervalSince(dueAt)
        return (kind == .date ? 0.85 : 0.5) * (1 - min(1, max(0, age)))
    }

    func sample(at now: Date) -> TimerSample {
        let time = max(0, dueAt.timeIntervalSince(pausedAt ?? now))
        let span = max(1, dueAt.timeIntervalSince(beganAt))
        return TimerSample(seconds: Int(ceil(min(time, 3_200_000_000))), elapsed: min(1, max(0, 1 - time / span)))
    }
}

struct BackgroundMedia: Codable, Equatable, Sendable {
    enum Format: String, Codable, Sendable { case photo, mov, mp4, m4v }
    let id: UUID
    let format: Format
    let loopSeconds: Double
    var isVideo: Bool { format != .photo }
}

struct DurationPrefix {
    let zero: Double
    let colon: Double
}

/// One second per number, including one second for zero after the deadline.
struct FinaleDigit: Equatable {
    static let start = 10
    let number: Int
    let phase: Double
    let intensity: Double
    let height: Double
    let opacity: Double
    let burst: Double

    init?(remaining: TimeInterval, reduceMotion: Bool, steadyFinalDigit: Bool = false) {
        guard remaining <= Double(Self.start), remaining > -1 else { return nil }
        let digit = Int(ceil(remaining))
        let t = Double(digit) - remaining
        number = digit
        phase = t
        let power = Double(Self.start - digit) / Double(Self.start)
        intensity = power
        if reduceMotion {
            height = 0.32
            opacity = digit == 0 ? 1 - t : 1
            burst = 0
            return
        }
        func ease(_ start: Double, _ end: Double) -> Double {
            let x = min(1, max(0, (t - start) / (end - start)))
            return x * x * (3 - 2 * x)
        }
        // Strike, recoil, second pulse, then pull back into the center.
        let rise = ease(0, 0.24 - 0.08 * power)
        let recoil = ease(0.24, 0.41) - ease(0.41, 0.59)
        let exit = ease(digit == 0 ? 0.29 : 0.63, digit == 0 ? 0.77 : 1)
        let peak = 0.29 + 0.25 * power
        let animatedHeight = peak * (0.54 + 0.46 * rise - (0.09 + 0.09 * power) * recoil - 0.73 * exit)
        let animatedOpacity = (0.52 + 0.48 * ease(0, 0.09)) * (1 - ease(digit == 0 ? 0.24 : 0.76, digit == 0 ? 0.78 : 1))
        // New Year numerals remain readable for every instant of the beat;
        // the existing countdowns keep their original strike/recoil language.
        height = steadyFinalDigit ? max(0.30 + 0.13 * power,animatedHeight) : animatedHeight
        opacity = steadyFinalDigit ? max(0.86,animatedOpacity) : animatedOpacity
        burst = ease(0.04, 0.19) * (1 - ease(0.29, 0.88))
    }
}

struct TimerSample {
    let seconds: Int
    let elapsed: Double
    var done: Bool { seconds == 0 }
    var clock: String {
        let h = seconds / 3_600, m = (seconds / 60) % 60, s = seconds % 60
        let fields = h > 0 ? [Local.digits(h), Local.digits(m, 2)] : [Local.digits(m)]
        return (fields + [Local.digits(s, 2)]).joined(separator: Local.clockSeparator)
    }
    private static let remainingFormatter: DateComponentsFormatter = {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.day, .hour, .minute, .second]
        formatter.unitsStyle = .full
        formatter.includesTimeRemainingPhrase = true
        formatter.zeroFormattingBehavior = .dropAll
        // Some OS versions localize the units but append an English phrase.
        // Probe once so we can use the native sentence whenever it is available.
        if !Local.english, formatter.string(from: 61)?.contains("remaining") == true {
            formatter.includesTimeRemainingPhrase = false
        }
        return formatter
    }()

    var spokenRemaining: String {
        if !Local.english {
            let value = Self.remainingFormatter.string(from: TimeInterval(seconds)) ?? ""
            if value.isEmpty { return Local.digits(seconds) + " " + tr("SECONDS") }
            return Self.remainingFormatter.includesTimeRemainingPhrase ? value
                : tr("Time remaining") + " · \u{2068}" + value + "\u{2069}"
        }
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

enum EventPreset: String, Codable, CaseIterable, Identifiable {
    // Raw values are part of the saved library format.
    case halloween = "Halloween", christmas = "Christmas", newYear = "New Year’s Eve", vacation = "Vacation", birthday = "Birthday", custom = "My own event"
    var id: Self { self }

    func name(for target: Date, zone: TimeZone) -> String {
        guard self == .newYear else { return tr(rawValue) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return Local.digits(calendar.component(.year, from: target), 4)
    }

    func date(after now: Date, calendar: Calendar = .current) -> Date {
        let monthDay: (Int, Int)
        switch self {
        case .halloween: monthDay = (10, 31)
        case .christmas: monthDay = (12, 25)
        case .newYear: return NewYearState.nextMidnight(after: now, zone: calendar.timeZone)
        case .vacation: return calendar.date(byAdding: .day, value: 14, to: now) ?? now.addingTimeInterval(1_209_600)
        case .birthday, .custom: return calendar.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(86_400)
        }
        let zone = calendar.timeZone
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let midnight = calendar.startOfDay(for: now)
        return calendar.nextDate(after: midnight, matching: DateComponents(month: monthDay.0, day: monthDay.1, hour: 0, minute: 0),
                                 matchingPolicy: .nextTime) ?? now.addingTimeInterval(86_400)
    }
}

@Observable
final class Library {
    private(set) var timers: [Countdown] = []
    private let defaults: UserDefaults
    @ObservationIgnored private var unreadable: [(index: Int, record: Any)] = []
    static let key = "countdown-library-v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        guard let data = defaults.data(forKey: Self.key) else { return }
        let decoder = JSONDecoder()
        if let decoded = try? decoder.decode([Countdown].self, from: data) {
            timers = decoded
            return
        }
        // A scene from a newer build should neither hide the rest of the
        // library nor disappear when the user saves another timer.
        guard let records = try? JSONSerialization.jsonObject(with: data) as? [Any] else { return }
        for (index, record) in records.enumerated() {
            if let entry = try? JSONSerialization.data(withJSONObject: record, options: .fragmentsAllowed),
               let timer = try? decoder.decode(Countdown.self, from: entry) {
                timers.append(timer)
            } else {
                unreadable.append((index, record))
            }
        }
    }

    private func persist() {
        guard var encoded = try? JSONEncoder().encode(timers) else { return }
        if !unreadable.isEmpty {
            guard var records = try? JSONSerialization.jsonObject(with: encoded) as? [Any] else { return }
            for (index, record) in unreadable {
                records.insert(record, at: min(index, records.count))
            }
            guard let merged = try? JSONSerialization.data(withJSONObject: records) else { return }
            encoded = merged
        }
        defaults.set(encoded, forKey: Self.key)
    }

    func save(_ timer: Countdown) {
        if let index = timers.firstIndex(where: { $0.id == timer.id }) {
            timers[index] = timer
        } else {
            timers.insert(timer, at: 0)
        }
        persist()
    }

    func remove(_ id: UUID) {
        timers.removeAll { $0.id == id }
        persist()
    }

    func move(_ id: UUID, to destination: Int) {
        guard let index = timers.firstIndex(where: { $0.id == id }),
              timers.indices.contains(destination), destination != index else { return }
        let timer = timers.remove(at: index)
        timers.insert(timer, at: destination)
        persist()
    }

    func refreshStarters(at now: Date, zone: TimeZone = .current) {
        let options = StarterTimers.make(at: now, zone: zone)
        let eligible = Set(options.compactMap(\.starterKey))
        var offered = Set(defaults.stringArray(forKey: "offered-starters") ?? [])
        let annual = options.first(where: { $0.eventPreset == .newYear })
        let existing = timers.map { timer -> Countdown in
            guard let annual, timer.starterKey?.hasPrefix("eve-") == true else { return timer }
            var migrated = timer
            if timer.starterKey != annual.starterKey {
                // Keep the card, its order and Top Shelf link when rolling to
                // a new year. Older releases targeted the start of Dec 31.
                guard let key = annual.starterKey, !offered.contains(key) else { return timer }
                let legacy = timer.newYearCalendar.date(byAdding: .day, value: 1, to: timer.dueAt) == annual.dueAt
                if !legacy { migrated.beganAt = now }
                migrated.dueAt = annual.dueAt
                migrated.targetTimeZone = annual.targetTimeZone
                migrated.starterKey = key
            }
            migrated.title = String(migrated.newYearCalendar.component(.year, from: migrated.dueAt))
            migrated.eventPreset = .newYear
            return migrated
        }
        var next = existing.filter { timer in
            guard let key = timer.starterKey else { return true }
            offered.insert(key)
            return eligible.contains(key)
        }
        // Edited timers lose their starter key. Preserve their chosen artwork,
        // along with the original starter's ID, ordering and running deadline.
        for i in next.indices where next[i].starterKey == "bedtime" && next[i].theme == .dusk {
            next[i].theme = .goodnight
        }
        for timer in options {
            guard let key = timer.starterKey, offered.insert(key).inserted else { continue }
            // A matching timer created before the upgrade already serves this purpose.
            guard !next.contains(where: { $0.title == timer.title && $0.kind == timer.kind &&
                (timer.kind == .duration ? $0.durationSeconds == timer.durationSeconds : $0.dueAt == timer.dueAt) }) else { continue }
            next.append(timer)
        }
        if next != timers { timers = next; persist() }
        defaults.set(offered.sorted(), forKey: "offered-starters")
    }

    func remember(_ id: UUID, at now: Date) {
        defaults.set(id.uuidString, forKey: "last-played")
        defaults.set(now, forKey: "last-active")
    }

    var lastPlayedID: UUID? {
        defaults.string(forKey: "last-played").flatMap(UUID.init(uuidString:))
    }

    func lastActiveAge(at now: Date) -> TimeInterval? {
        (defaults.object(forKey: "last-active") as? Date).map { now.timeIntervalSince($0) }
    }

    func canResume(_ item: Countdown, at now: Date) -> Bool {
        guard item.kind == .duration, item.ready != true, !item.sample(at: now).done,
              lastPlayedID == item.id, let age = lastActiveAge(at: now) else { return false }
        // A clock correction cannot change a paused timer's frozen remainder.
        return age <= 1200 && (age >= 0 || item.isPaused)
    }

    func open(_ item: Countdown, at now: Date) -> Countdown {
        let result = item.kind == .duration && !canResume(item, at: now) ? item.restarted(at: now) : item
        if result != item { save(result) }
        remember(item.id, at: now)
        return result
    }
}

enum StarterTimers {
    static let resetHour = 6

    static func nextRefresh(after now: Date, zone: TimeZone) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar.nextDate(after: now, matching: DateComponents(hour: resetHour, minute: 0, second: 0),
                                 matchingPolicy: .nextTime)!
    }

    static func make(at now: Date, zone: TimeZone) -> [Countdown] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let year = calendar.component(.year, from: now)
        let day = calendar.startOfDay(for: now)
        // A finished card belongs to the previous evening until 06:00.
        // Use civil days so a daylight-saving change never shifts the cutoff.
        let eventDay = calendar.component(.hour, from: now) < resetHour
            ? calendar.date(byAdding: .day, value: -1, to: day)! : day
        func date(_ month: Int, _ day: Int, nextYear: Bool = false) -> Date {
            calendar.date(from: DateComponents(year: year + (nextYear ? 1 : 0), month: month, day: day))!
        }
        var items: [Countdown] = []
        func quick(_ key: String, _ title: String, _ minutes: Int, _ theme: Theme, extraSeconds: Int = 0) {
            var item = Countdown(title: title, theme: theme, kind: .duration, minutes: minutes,
                                 extraSeconds: extraSeconds, beganAt: now,
                                 dueAt: now.addingTimeInterval(Double(minutes * 60 + extraSeconds)))
            item.starterKey = key
            item.ready = true
            if key == "random" { item.randomLook = true }
            items.append(item)
        }
        #if os(iOS)
        quick("balloon", "Balloon Valley", 0, .clockBalloonValley, extraSeconds: 30)
        #endif
        quick("cleanup", "Cleanup", 5, .blocks)
        quick("ride", "Coaster Ride", 15, .coaster)
        quick("bedtime", "Get Ready for Bed", 20, .goodnight)
        quick("random", "Random", 30, .beams)

        func event(_ key: String, _ name: String, _ theme: Theme, _ target: Date) {
            var item = Countdown(title: name, theme: theme, kind: .date, minutes: 1,
                                 beganAt: now, dueAt: target, targetTimeZone: zone.identifier)
            item.starterKey = "\(key)-\(calendar.component(.year, from: target))"
            items.append(item)
        }
        if day >= date(9, 1) && eventDay <= date(12, 25) {
            event("christmas", "Christmas", .fuseChristmasTree, date(12, 25))
        }
        let newYear = NewYearState.nextMidnight(after: eventDay, zone: zone)
        event("eve", String(calendar.component(.year, from: newYear)), .fuseDisco, newYear)
        items[items.count - 1].eventPreset = .newYear
        if eventDay <= date(2, 14) { event("valentine", "Valentine’s Day", .fuseFireflyHeart, date(2, 14)) }
        let easter = easterSunday(year: year, calendar: calendar)
        if day >= date(2, 10) && eventDay <= easter { event("easter", "Easter", .fuseSpringEggs, easter) }
        if day >= date(10, 1) && eventDay <= date(10, 31) { event("halloween", "Halloween", .pumpkin, date(10, 31)) }

        let seasons: [(Int, String, Theme)] = [(3, "Spring", .clockValley), (6, "Summer", .clockAtolls),
                                                (9, "Fall", .clockRedwoods), (12, "Winter", .clockGlacier)]
        let season = seasons.first { date($0.0, 1) >= eventDay } ?? seasons[0]
        event("season-\(season.0)", "First Day of \(season.1)", season.2,
              date(season.0, 1, nextYear: eventDay > date(12, 1)))
        return items
    }

    // Gregorian computus (Meeus/Jones/Butcher).
    private static func easterSunday(year: Int, calendar: Calendar) -> Date {
        let a = year % 19, b = year / 100, c = year % 100
        let d = b / 4, e = b % 4, f = (b + 8) / 25, g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30
        let i = c / 4, k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let n = h + l - 7 * m + 114
        return calendar.date(from: DateComponents(year: year, month: n / 31, day: n % 31 + 1))!
    }
}

struct StillKey: Hashable {
    let theme: Theme
    let ride: RideAppearance?
    let seed: UInt32
    let material: FuseMaterial
    let dateIllustration: FuseStyle?
    let fuseSpan: TimeInterval

    init(_ timer: Countdown, previewTheme: Theme? = nil) {
        theme = previewTheme ?? (timer.theme == .goodnight ? .clockMoonCastle : timer.theme)
        ride = theme == .coaster ? timer.rideLook : nil
        dateIllustration = timer.dateIllustration
        let fuse = timer.kind == .duration && FuseStyle(theme: theme) != nil
        fuseSpan = fuse ? Double(timer.durationSeconds) : 0
        seed = fuse ? timer.fuseRun : 0
        material = fuse ? timer.activeFuseMaterial : .honey
    }
}

/// Calendar requests stay on device, including personal names and dates.
struct EventRequest {
    let name: String
    let target: Date
    let preset: EventPreset

    private static let months: [String: Int] = {
        var calendar = Calendar(identifier: .gregorian)
        var names = ["sept": 9]
        for locale in [Locale(identifier: "en_US_POSIX"), .current] {
            calendar.locale = locale
            // Languages such as Polish use a different form inside a date.
            for symbols in [calendar.monthSymbols, calendar.shortMonthSymbols,
                            calendar.standaloneMonthSymbols, calendar.shortStandaloneMonthSymbols] {
                for (index, symbol) in symbols.enumerated() where symbol.contains(where: \.isLetter) {
                    let key = symbol.lowercased().trimmingCharacters(in: .punctuationCharacters)
                    names[key] = index + 1
                    if locale.language.languageCode?.identifier == "he" { names["ב" + key] = index + 1 }
                }
            }
        }
        return names
    }()
    private static let ordinals = """
        first second third fourth fifth sixth seventh eighth ninth tenth eleventh twelfth thirteenth
        fourteenth fifteenth sixteenth seventeenth eighteenth nineteenth twentieth twenty-first
        twenty-second twenty-third twenty-fourth twenty-fifth twenty-sixth twenty-seventh
        twenty-eighth twenty-ninth thirtieth thirty-first
        """.split(whereSeparator: \.isWhitespace).map(String.init)

    private static let pattern: NSRegularExpression = {
        let names = months.keys.sorted().map(NSRegularExpression.escapedPattern(for:))
        let month = "(?:" + names.joined(separator: "|") + ")\\.?"
        let day = #"(?:\p{Nd}{1,2}(?:st|nd|rd|th|日|일)?|"# + ordinals.joined(separator: "|").replacingOccurrences(of: "-", with: "[- ]") + ")"
        let date = "(?:(" + month + #")(?:\s+|(?<=[月월]))(?:the\s+)?("# + day
            + ")|(" + day + #")\.?\s+(?:(?:of|de)\s+)?("# + month + "))"
        let time = #"(?:,?\s+(\p{Nd}{4}))?(?:,?\s+(?:at\s+)?(\p{Nd}{1,2})(?::(\p{Nd}{2}))?\s*(am|pm)?)?"#
        return try! NSRegularExpression(pattern: #"(?:\b|(?<=[\p{Han}\p{Hangul}\p{Hiragana}\p{Katakana}])(?=\d{1,2}[月월]))"# + date + time + #"[.!?。]?$"#, options: .caseInsensitive)
    }()

    init?(_ input: String, now: Date = .now, calendar: Calendar = .current) {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count <= 240,
              let match = Self.pattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range, in: text) else { return nil }
        func part(_ index: Int) -> String? {
            guard let range = Range(match.range(at: index), in: text) else { return nil }
            let value = text[range].lowercased()
            if index == 1 || index == 4 { return value }
            return value.map { $0.wholeNumberValue.map(String.init) ?? String($0) }.joined()
        }
        guard let monthName = part(1) ?? part(4),
              let month = Self.months[monthName.trimmingCharacters(in: .punctuationCharacters)],
              let token = part(2) ?? part(3),
              let day = Int(token.prefix(while: \.isNumber)) ??
                Self.ordinals.firstIndex(of: token.replacingOccurrences(of: " ", with: "-")).map({ $0 + 1 }) else { return nil }
        let year = part(5).flatMap(Int.init)
        var hour = Int(part(6) ?? "0") ?? 0
        let minute = Int(part(7) ?? "0") ?? 0
        if let period = part(8) {
            guard (1...12).contains(hour) else { return nil }
            hour = hour % 12 + (period == "pm" ? 12 : 0)
        } else if part(6) != nil && part(7) == nil { return nil }

        var civil = Calendar(identifier: .gregorian)
        civil.timeZone = calendar.timeZone
        let first = year ?? civil.component(.year, from: now)
        // Round-trip to reject normalized dates such as February 30 and skipped hours.
        // Eight years covers a leap day across a non-leap century.
        let candidates = first...(year ?? (first + 8))
        guard let date = candidates.lazy.compactMap({ y -> Date? in
            let parts = DateComponents(year: y, month: month, day: day, hour: hour, minute: minute)
            guard let date = civil.date(from: parts), date > now, civil.date(date, matchesComponents: parts) else { return nil }
            return date
        }).first else { return nil }
        target = date
        let eventName = String(text[..<range.lowerBound])
            .replacingOccurrences(of: #"(?i)^(?:(?:please )?(?:make|create|set|start|build) (?:me )?)?(?:a )?count\s*down(?: timer)? (?:to|until|for)\s+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\b(?:on|for|by|until)\s+(?:the\s+)?$"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ",:–-")))
        name = TimerName.titleCase(eventName)
        let birthday = name.lowercased().split(whereSeparator: { !$0.isLetter }).contains("birthday")
            || (!Local.english && name.localizedCaseInsensitiveContains(tr("Birthday")))
        preset = birthday ? .birthday : .custom
    }
}

/// Interpret the text returned by the system keyboard, whether typed or dictated.
struct TimerRequest: Equatable {
    let minutes: Int
    let name: String
    let random: Bool
    var theme: Theme { Theme.suggest(for: name, kind: .duration) }

    private static let numbers: [String: Int] = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.numberStyle = .spellOut
        var values = ["a": 1, "an": 1]
        for n in 0...99 {
            if let text = formatter.string(from: NSNumber(value: n)) {
                values[text.replacingOccurrences(of: "-", with: " ")] = n
            }
        }
        return values
    }()

    // Normalize complete duration phrases before passing them to the bounded
    // parser. Keep the activity in its original language, including diacritics.
    static func normalize(_ phrase: String, locale: Locale, minutes: String, hours: String) -> String {
        var source = phrase.lowercased(with: locale)
        switch locale.language.languageCode?.identifier {
        case "ar":
            for (term, equivalent) in [("دقيقتان", "2 دقيقة"), ("دقيقتين", "2 دقيقة"),
                                       ("ساعتان", "2 ساعة"), ("ساعتين", "2 ساعة")] {
                source = source.replacingOccurrences(of: term, with: equivalent)
            }
            if source == "دقيقة" || source == "ساعة" { source = "1 " + source }
        case "he":
            source = source.replacingOccurrences(of: "שתי דקות", with: "2 דקות")
                .replacingOccurrences(of: "שעתיים", with: "2 שעות")
            if source == "דקה" || source == "שעה" { source = "1 " + source }
        default: break
        }
        let text = source.map { char in
            char.isNumber && char.unicodeScalars.allSatisfy(CharacterSet.decimalDigits.contains)
                ? String(char.wholeNumberValue ?? 0) : String(char)
        }.joined()
        let minuteWords = minutes.components(separatedBy: " ")
        let units = (minuteWords + hours.components(separatedBy: " ")).sorted { $0.count > $1.count }
        let choices = units.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|")
        let compact = ["ja", "ko", "zh", "th"].contains(locale.language.languageCode?.identifier ?? "")
        let end = compact ? "" : #"(?![\p{L}\p{M}])"#
        guard let expression = try? NSRegularExpression(pattern:
            #"([0-9]+|[\p{L}\p{M}]+)\s*-?\s*("# + choices + ")" + end) else { return text }
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .spellOut
        var result = text
        for match in expression.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            let amount = (text as NSString).substring(with: match.range(at: 1))
            let unit = (text as NSString).substring(with: match.range(at: 2))
            guard let n = Int(amount) ?? formatter.number(from: amount)?.intValue, (0...Countdown.maximumMinutes).contains(n),
                  let range = Range(match.range, in: result) else { continue }
            result.replaceSubrange(range, with: " \(n) " + (minuteWords.contains(unit) ? "minutes " : "hours "))
        }
        return result
    }

    init?(_ phrase: String) {
        let input = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard input.count <= 240,
              input.range(of: #"\d[.:,/٫]\d"#, options: .regularExpression) == nil else { return nil }
        let text = Local.english ? input.lowercased() : Self.normalize(input, locale: .current,
            minutes: tr("minute minutes"), hours: tr("hour hours"))
        guard !text.isEmpty, text.count <= 240,
              text.range(of: #"(?:^|\s)[−-]\s*\d|\d[.:,/]\d"#, options: .regularExpression) == nil else { return nil }
        let words = text.replacingOccurrences(of: #"([0-9])([a-z])"#, with: "$1 $2", options: .regularExpression)
            .split { !$0.isLetter && !$0.isNumber }.map(String.init)
        let hours = ["hour", "hours", "hr", "hrs", "h"]
        let mins = ["minute", "minutes", "min", "mins", "m"]
        var used = Set<Int>()
        var hour: Int?
        var minute: Int?
        for i in words.indices where hours.contains(words[i]) || mins.contains(words[i]) {
            guard i > 0 else { return nil }
            let pair = i >= 2 ? Self.numbers[words[i-2] + " " + words[i-1]] : nil
            guard let amount = pair ?? Int(words[i-1]) ?? Self.numbers[words[i-1]],
                  (0...Countdown.maximumMinutes).contains(amount) else { return nil }
            used.formUnion((i - (pair == nil ? 1 : 2))...i)
            if hours.contains(words[i]) {
                guard hour == nil else { return nil }
                hour = amount
            } else {
                guard minute == nil else { return nil }
                minute = amount
            }
        }
        minutes = (hour ?? 0) * 60 + (minute ?? 0)
        guard (1...Countdown.maximumMinutes).contains(minutes) else { return nil }
        var rest = words.indices.filter { !used.contains($0) }.map { words[$0] }
        let unsupported = ["second", "seconds", "sec", "secs", "half", "quarter", "minus", "negative", "point", "or"]
        guard !rest.contains(where: { word in
            unsupported.contains(word) || word.contains(where: \.isNumber)
                || (Self.numbers[word] != nil && word != "a" && word != "an")
        }) else { return nil }
        let filler = [tr("Timer").lowercased(), "a", "an", "the", "for", "of", "to", "and", "timer", "countdown", "please"]
        let commands = ["set", "start", "make", "create", "me", "called", "named"]
        while let first = rest.first, filler.contains(first) || commands.contains(first) { rest.removeFirst() }
        while let last = rest.last, filler.contains(last) { rest.removeLast() }
        random = rest == ["random"] || rest.joined(separator: " ") == tr("Random").lowercased()
        // Parse normalized words, but keep the original spelling of the name.
        let tokens = input.matches(of: #/[\p{L}\p{M}]+|\p{N}+/#)
        if random || rest.isEmpty {
            name = ""
        } else if tokens.count == words.count,
                  let start = words.indices.first(where: { !used.contains($0) && words[$0...].starts(with: rest) }) {
            let end = start + rest.count - 1
            name = TimerName.titleCase(String(input[tokens[start].range.lowerBound..<tokens[end].range.upperBound]))
        } else {
            name = TimerName.titleCase(rest.joined(separator: " "))
        }
    }
}

struct BedtimeLights {
    static let count = 20
    let rooms: [Int]
    let slot: Int
    let phase: Double
    var chapter: Int { slot }
    let progress: Double

    init(progress: Double, seed: UInt32) {
        var order = Array(0..<Self.count)
        var state = UInt64(seed)
        for i in stride(from: Self.count-1, through: 1, by: -1) {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            order.swapAt(i, Int((state >> 32) % UInt64(i + 1)))
        }
        rooms = order
        self.progress = min(1, max(0, progress))
        // TimerSample computes 1 - remaining/span. Snap round-off at each
        // twentieth so the chapter change and the light going out agree.
        let chapters = self.progress * Double(Self.count)
        let time = abs(chapters-chapters.rounded()) < 1e-12 ? chapters.rounded() : chapters
        slot = min(Self.count-1, Int(time))
        phase = time - Double(slot)
    }

    func light(at rank: Int) -> Double {
        if rank != slot { return rank < slot ? 0 : 1 }
        let remaining = min(1, (1-phase)/0.18)
        return remaining*remaining*(3-2*remaining)
    }
}

/// Local civil daylight, not elapsed countdown percentage. The app knows the
/// event's time zone, not a geographic coordinate: these are intentionally
/// illustrative temperate-city solar hours, not a claim of measured sunrise.
/// The transition is continuous across civil midnight and the full date range.
struct NewYearSkyState: Equatable {
    enum Activity: Int, Hashable { case birds, aircraft, meteor }
    struct SkyEvent: Equatable {
        let type: Activity
        let progress: Double
        let direction: Double
        let altitude: Double
    }
    let civilHour: Double
    let daylight: Double
    let warmth: Double
    let twilight: Double
    let cloudTime: Double
    let event: SkyEvent?

    private static func smooth(_ x: Double) -> Double {
        let t = min(1, max(0, x)); return t*t*(3-2*t)
    }
    private static func unit(_ seed: UInt64) -> Double {
        var z = seed &+ 0x9E3779B97F4A7C15
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return Double((z ^ (z >> 31)) >> 11) / 9_007_199_254_740_992.0
    }
    init(date: Date, calendar: Calendar, seed: UInt32 = 0) {
        let parts = calendar.dateComponents([.hour,.minute,.second,.nanosecond,.year,.month,.day], from: date)
        civilHour = Double(parts.hour ?? 0) + Double(parts.minute ?? 0)/60 + (Double(parts.second ?? 0) + Double(parts.nanosecond ?? 0)/1e9)/3600
        // A neutral temperate city model, seasonal in calendar date. DST and
        // local civil hour come from Calendar; no coordinates or permissions.
        let day = Double(calendar.ordinality(of: .day, in: .year, for: date) ?? 365)
        let seasonal = cos((day-172) * 2 * .pi/365.2422)
        let daylightHalf = 6 + 1.50*seasonal
        let sunrise = 12-daylightHalf, sunset = 12+daylightHalf
        daylight = Self.smooth((civilHour-(sunrise-0.72))/1.42) * (1-Self.smooth((civilHour-(sunset-0.55))/1.45))
        let showWarm = max(0,1-abs(civilHour-sunrise)/1.42,1-abs(civilHour-sunset)/1.42)
        warmth = Self.smooth(showWarm)
        twilight = Self.smooth(max(0,1-abs(civilHour-(sunrise-0.60))/0.90,1-abs(civilHour-(sunset+0.52))/0.90))
        cloudTime = date.timeIntervalSinceReferenceDate
        // Seeded windows are stable after suspension, seek or relaunch, and
        // separated by minutes rather than flickering with every rendered frame.
        let block = Int64(floor(cloudTime/420))
        let phase = cloudTime - Double(block)*420
        let daySeed = UInt64((parts.year ?? 0)*10000 + (parts.month ?? 0)*100 + (parts.day ?? 0))
        let key = UInt64(bitPattern:block) &* 11 &+ UInt64(seed) &* 53 &+ daySeed &* 313
        let kind: Activity = daylight > 0.35 ? (Self.unit(key+1) < 0.63 ? .birds : .aircraft) : (daylight < 0.05 && twilight < 0.25 && Self.unit(key+1) >= 0.74 ? .meteor : .aircraft)
        let duration: Double = kind == .aircraft ? 28 : kind == .birds ? 14 : 2.4
        let start = 35 + Self.unit(key+2)*265
        if Self.unit(key) < 0.63, phase >= start, phase < start+duration {
            event = SkyEvent(type:kind,progress:(phase-start)/duration,direction:Self.unit(key+3)<0.5 ? -1 : 1,altitude:Self.unit(key+4))
        } else { event = nil }
    }
    func cloudOffset(layer: Int, motion: Bool) -> Double {
        // A seamless tiled texture moves by absolute elapsed wall time. No
        // day-boundary reset, no accumulating timer, no device-specific hash.
        let period = layer == 0 ? 5860.0 : 3020.0
        let t = motion ? cloudTime : 0
        return (t/period).truncatingRemainder(dividingBy:1) + Double(layer)*0.37
    }
}

/// Absolute deadline, not a local view clock or a frame count. Calendar arithmetic
/// defines the annual boundary; seconds remain monotonic through the last minute.
struct NewYearState: Equatable {
    static let celebrationDuration: TimeInterval = 120
    static let reducedCelebrationDuration: TimeInterval = 12
    let remaining: TimeInterval
    let finalDay: Bool
    let dayProgress: Double
    let ballProgress: Double
    let celebrationAge: Double?
    let year: Int
    let sky: NewYearSkyState

    static func nextMidnight(after now: Date, zone: TimeZone) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let year = calendar.component(.year, from: now)
        return calendar.date(from: DateComponents(year: year + 1, month: 1, day: 1, hour: 0))!
    }

    init(deadline: Date, now: Date, pausedAt: Date? = nil, calendar: Calendar, seed: UInt32 = 0) {
        let effective = pausedAt ?? now
        remaining = deadline.timeIntervalSince(effective)
        let dayStart = calendar.date(byAdding: .day, value: -1, to: deadline) ?? deadline.addingTimeInterval(-86_400)
        finalDay = effective >= dayStart
        dayProgress = min(1, max(0, effective.timeIntervalSince(dayStart) / max(1, deadline.timeIntervalSince(dayStart))))
        ballProgress = min(1, max(0, 1 - remaining / 60))
        let age = -remaining
        celebrationAge = age >= 0 && age < Self.celebrationDuration ? age : nil
        year = calendar.component(.year, from: deadline)
        sky = NewYearSkyState(date: effective, calendar: calendar, seed: seed)
    }

    init(timer: Countdown, now: Date) {
        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        if env["KIDS_METAL_PREVIEW"] == "new-year", env["KIDS_NEWYEAR_QA_CIVIL"] == "1",
           let deadline = timer.newYearCalendar.date(from:DateComponents(year:2027,month:1,day:1)),
           let initial = Double(env["KIDS_NEWYEAR_QA_SECONDS"] ?? "60") {
            let speed = max(1,Double(env["KIDS_NEWYEAR_QA_SPEED"] ?? "1") ?? 1)
            let elapsed = initial - timer.dueAt.timeIntervalSince(now)
            self.init(deadline:deadline,now:deadline-initial+elapsed*speed,calendar:timer.newYearCalendar,seed:42)
            return
        }
        #endif
        self.init(deadline: timer.dueAt, now: now, pausedAt: timer.pausedAt, calendar: timer.newYearCalendar, seed: timer.fuseRun)
    }

    var seconds: Int { max(0, Int(ceil(remaining))) }
    var clock: String { NewYearClockFrame(seconds: seconds).display }
}

/// Original two-minute show, clocked from the deadline (not animations or
/// accumulated particle lifetimes). Every cue can be reconstructed at a seek.
struct NewYearFireworkShow {
    enum Style: Int, CaseIterable, Equatable { case chrysanthemum, ring, willow, palm, peony, finale }
    struct Cue: Equatable {
        let launch: Double
        let flight: Double
        let life: Double
        let x: Double
        let y: Double
        let z: Double
        let palette: Int
        let style: Style
        let seed: Int
        var burst: Double { launch + flight }
        var end: Double { burst + life }
    }
    static let cues: [Cue] = {
        var list:[Cue]=[]
        func add(_ t:Double,_ x:Double,_ y:Double,_ style:Style,_ palette:Int,_ depth:Double = -12) {
            let seed=list.count*79+431
            let flight=0.95+Double(seed%7)*0.095
            let life=min(style == .willow ? 5.0 : style == .finale ? 3.3 : 3.8,NewYearState.celebrationDuration-t-flight-0.25)
            list.append(Cue(launch:t,flight:flight,life:max(0.8,life),x:x,y:y,z:depth,palette:palette,style:style,seed:seed))
        }
        // Opening salvos, followed by unhurried individual bouquets.
        for i in 0..<8 { add(1.2+Double(i)*3.5,(i%2==0 ? -1:1)*Double(31+(i*13)%22),Double(51+(i*11)%27),Style.allCases[i%5],i%6) }
        // A deliberately paced changing palette: rings, palms and gold willow pairs.
        for i in 0..<8 {
            let t=30+Double(i)*4.2
            add(t,-Double(33+(i*7)%20),Double(54+(i*13)%26),Style.allCases[(i+1)%5],(i+2)%6,-14)
            add(t+0.65,Double(34+(i*9)%19),Double(62+(i*7)%24),Style.allCases[(i+3)%5],(i+4)%6,-10)
        }
        // Build from crossed high and low blooms into increasingly broad volleys.
        for i in 0..<9 {
            let t=65+Double(i)*3.35
            add(t,-Double(28+(i*9)%25),Double(64+(i*7)%26),i%3==0 ? .willow : .peony,(i+1)%6,-13)
            add(t+0.30,Double(29+(i*11)%24),Double(58+(i*5)%29),i%3==1 ? .ring : .chrysanthemum,(i+3)%6,-9)
        }
        // Grand finale: layered symmetrical fans, never all-white flashing.
        for i in 0..<8 {
            let t=96+Double(i)*2.7
            add(t,-Double(26+(i*13)%34),Double(56+(i*7)%39),.finale,(i+2)%6,-16)
            add(t+0.18,Double(27+(i*7)%34),Double(58+(i*11)%36),.finale,(i+4)%6,-11)
            if i>2 { add(t+0.72,Double((i%3)-1)*12,Double(88+(i*3)%13),.willow,0,-18) }
        }
        // One unmistakably larger final fan of low and high gold/silver blooms.
        add(115.0,-15,70,.finale,0,-8)
        add(115.24,15,88,.finale,2,-13)
        return list.sorted{$0.launch<$1.launch}
    }()
    static func active(at age:Double)->[Cue] {
        guard age>=0,age<NewYearState.celebrationDuration else{return []}
        return cues.filter{$0.launch<=age && age<$0.end}
    }
    static func fountains(at age:Double)->Double {
        func wave(_ a:Double,_ b:Double)->Double { max(0,min(1,(age-a)/2.4,(b-age)/3.2)) }
        return max(wave(0,12)*0.72,wave(25,45)*0.63,wave(67,84)*0.7,wave(96,119.8))
    }
    static func pullback(at age:Double)->Double {
        let t=max(0,min(1,(age-5)/8));return t*t*(3-2*t)
    }
}

/// A wall-clock derived presentation. Only the first visible unit is
/// unpadded; lower units remain two digits. Stable keys make the disappearing
/// leading digits and separators independently animatable.
struct NewYearClockFrame: Equatable {
    struct Glyph: Equatable, Identifiable {
        let id: String
        let text: String
        let separator: Bool
    }
    let seconds: Int
    var glyphs: [Glyph] {
        let s = max(0, seconds)
        let hours = s / 3600, minutes = s / 60 % 60, seconds = s % 60
        func unit(_ n: Int, key: String, padded: Bool) -> [Glyph] {
            let digits = Array(Local.digits(n, padded ? 2 : 1)).map(String.init)
            return digits.enumerated().map { i, digit in
                Glyph(id: key + String(digits.count - i - 1), text: digit, separator: false)
            }
        }
        var result: [Glyph] = []
        if hours > 0 {
            result += unit(hours, key: "h", padded: false)
            result.append(Glyph(id: "hm", text: Local.clockSeparator, separator: true))
        }
        if hours > 0 || minutes > 0 {
            result += unit(minutes, key: "m", padded: hours > 0)
            result.append(Glyph(id: "ms", text: Local.clockSeparator, separator: true))
        }
        result += unit(seconds, key: "s", padded: hours > 0 || minutes > 0)
        return result
    }
    var display: String { glyphs.map(\.text).joined() }

    /// Transition progress is independent of frame rate. On seeks, pauses or
    /// inverse clock changes the current value is always authoritative.
    static func rolloverFraction(remaining: Double, reducedMotion: Bool, paused: Bool) -> Double {
        guard !reducedMotion, !paused, remaining > 0, remaining.isFinite else { return 1 }
        let t = min(1, max(0, (ceil(remaining) - remaining) / 0.34))
        return t * t * (3 - 2 * t)
    }
}
