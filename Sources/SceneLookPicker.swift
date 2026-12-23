import SwiftUI

enum LookCategory: String, CaseIterable, Identifiable {
    case worlds = "Animated worlds"
    case webSling = "WebSling Autoplay"
    case coasters = "Roller coasters"
    case landscapes = "Scenery"
    case trails = "Fuses"
    case random = "Random each start"
    var id: Self { self }

    func title(for kind: Kind) -> String {
        self == .trails && kind == .date ? tr("Illustrations") : tr(rawValue)
    }

    static func category(for theme: Theme) -> Self {
        if theme == .webSling { return .webSling }
        if theme == .coaster { return .coasters }
        if theme.behindClockPlate != nil { return .landscapes }
        if FuseStyle(theme: theme) != nil { return .trails }
        return .worlds
    }

    var first: Theme {
        switch self {
        case .webSling: .webSling
        case .coasters: .coaster
        case .landscapes: .clockRedwoods
        case .trails: .pumpkin
        case .worlds, .random: .beams
        }
    }
}

struct SceneLookPicker: View {
    let category: LookCategory
    let kind: Kind
    let chosen: Theme?
    let material: FuseMaterial?
    let onPick: (Theme) -> Void
    let onCancel: () -> Void
    @FocusState private var focus: String?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 20), count: 4)

    private var scenery: [Theme] { Theme.allCases.filter { $0.behindClockPlate != nil } }
    private var fuses: [Theme] { Theme.allCases.filter { FuseStyle(theme: $0) != nil } }
    private var worlds: [Theme] {
        Theme.allCases.filter { $0.behindClockPlate == nil && FuseStyle(theme: $0) == nil }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                HStack {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(category.title(for: kind))
                            .font(.system(size: 59, weight: .heavy, design: .rounded))
                            .lineLimit(2).minimumScaleFactor(0.65)
                            .accessibilityAddTraits(.isHeader)
                        Text(tr("Choose a theme for your countdown."))
                            .font(.title3).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(tr("Cancel"), action: onCancel)
                        .buttonStyle(SoftButtonStyle())
                        .focused($focus, equals: "cancel")
                        .accessibilityIdentifier("look-cancel")
                }
                switch category {
                case .landscapes:
                    picks(tr("Animated"), scenery.filter { $0.behindClockPlate?.supportsMotion == true })
                    picks(tr("Animated illustrations"), scenery.filter { $0.behindClockPlate?.supportsMotion == false })
                case .trails: picks(kind == .date ? tr("Illustrations") : tr("Fuses"), fuses)
                case .worlds: picks(tr("Themes"), worlds.filter { $0 != .coaster && $0 != .webSling })
                case .webSling, .coasters, .random: EmptyView()
                }
            }
            .padding(.horizontal, 76)
            .padding(.vertical, 55)
        }
        .background(Color(red: 0.025, green: 0.06, blue: 0.12).ignoresSafeArea())
        .onExitCommand(perform: onCancel)
        .defaultFocus($focus, chosen?.rawValue ?? category.first.rawValue)
    }

    private func examples(_ theme: Theme) -> [VisualExample] {
        if kind == .duration, FuseStyle(theme: theme) != nil {
            return [.theme(theme, kind, material ?? .honey), .theme(theme, kind, material ?? .glacier, seed: 43)]
        }
        return [.theme(theme, kind)]
    }

    @ViewBuilder private func picks(_ title: String, _ themes: [Theme]) -> some View {
        if !themes.isEmpty {
            VStack(alignment: .leading, spacing: 13) {
                Text(title)
                    .font(.system(size: 29, weight: .heavy, design: .rounded))
                    .accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
                    ForEach(themes) { theme in
                        Button { onPick(theme) } label: {
                            VisualCard(title: theme.title, examples: examples(theme), selected: chosen == theme, liveTheme: theme)
                                .frame(height: 231)
                        }
                        .buttonStyle(CardStyle())
                        .accessibilityLabel(theme.title)
                        .focused($focus, equals: theme.rawValue)
                        .accessibilityAddTraits(chosen == theme ? .isSelected : [])
                        .accessibilityIdentifier("look-\(theme.rawValue)")
                    }
                }
            }
            .focusSection()
        }
    }
}

struct BackgroundPicker: View {
    let kind: Kind
    let selected: LookCategory
    let choose: (LookCategory) -> Void
    let cancel: () -> Void
    @FocusState private var focus: LookCategory?

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            HStack {
                Text(tr("Background"))
                    .font(.system(size: 56, weight: .heavy, design: .rounded))
                    .lineLimit(2).minimumScaleFactor(0.65)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button(tr("Cancel"), action: cancel)
                    .buttonStyle(SoftButtonStyle())
                    .accessibilityIdentifier("background-cancel")
            }
            if kind == .duration {
                row([.worlds, .coasters, .landscapes])
                row([.trails, .webSling, .random])
            } else {
                row([.worlds, .coasters, .webSling])
                row([.landscapes, .trails])
            }
        }
        .padding(32)
        .background(LinearGradient(colors: [Color(red: 0.055, green: 0.11, blue: 0.21),
                                             Color(red: 0.016, green: 0.027, blue: 0.085)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea())
        .defaultFocus($focus, selected)
        .onAppear { focus = selected }
        .onExitCommand(perform: cancel)
    }

    private func row(_ categories: [LookCategory]) -> some View {
        HStack(spacing: 28) {
            ForEach(categories) { category in
                Button { choose(category) } label: {
                    if category == .webSling {
                        ZStack(alignment: .bottomLeading) {
                            WebSlingAutoplayView(seed: 172, look: .init(world: .meadow, activity: .explore), animate: false)
                            LinearGradient(colors: [.clear, .black.opacity(0.88)], startPoint: .center, endPoint: .bottom)
                            Label(Theme.webSling.title, systemImage: Theme.webSling.icon)
                                .font(.system(size: 27, weight: .heavy, design: .rounded))
                                .lineLimit(2).minimumScaleFactor(0.65).multilineTextAlignment(.leading)
                                .padding(20)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipShape(.rect(cornerRadius: 30))
                        .overlay(alignment: .topTrailing) {
                            if selected == category {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.mint).padding(16)
                            }
                        }
                    } else {
                        VisualCard(title: category.title(for: kind), examples: category.examples(for: kind),
                                   selected: selected == category, slot: LookCategory.allCases.firstIndex(of: category), size: 36)
                    }
                }
                .buttonStyle(CardStyle())
                .focused($focus, equals: category)
                .accessibilityLabel(category.title(for: kind))
                .accessibilityAddTraits(selected == category ? .isSelected : [])
                .accessibilityIdentifier("background-\(String(describing: category))")
            }
        }
        .focusSection()
    }
}

private extension LookCategory {
    func examples(for kind: Kind) -> [VisualExample] {
        switch self {
        case .webSling: []
        case .worlds: [.theme(.goodnight), .theme(.ocean), .theme(.beams)]
        case .coasters: [.asset("ride-scenery-sandstone-0"), .asset("ride-scenery-alpine-1"), .asset("ride-scenery-crystal-0")]
        case .landscapes: [.theme(.clockValley), .theme(.clockCoralGarden), .theme(.clockNebula)]
        case .trails: [.theme(.fuseDragon, kind), .theme(.fusePinata, kind, .rose), .theme(.fuseRocket, kind, .glacier)]
        case .random: [.theme(.clockBalloonValley), .theme(.fuseChristmasTree, .duration, .jade),
                       .asset("ride-scenery-candy-1"), .theme(.clockSkyLanterns)]
        }
    }
}

enum VisualExample {
    case asset(String)
    case still(StillKey)

    static func theme(_ theme: Theme, _ kind: Kind = .duration, _ material: FuseMaterial = .honey,
                      seed: UInt32 = 172) -> Self {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        var sample = Countdown(title: "", theme: theme, kind: kind, minutes: 5,
                               beganAt: start, dueAt: start.addingTimeInterval(300))
        sample.fuseSeed = seed
        sample.fuseMaterial = material
        return .still(StillKey(sample))
    }
}

/// Only category cards cycle together. In a larger collection, only the
/// focused example advances. StillStore serializes the Metal work.
struct VisualCard: View {
    let title: String
    let examples: [VisualExample]
    let selected: Bool
    var slot: Int? = nil
    var size: CGFloat = 27
    var swatch: Color? = nil
    var liveTheme: Theme?
    @State private var playing = false
    @Environment(\.isFocused) private var focused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase

    private struct Frame {
        let index: Int
        let picture: Image?
        let illustration: FuseStyle?
    }
    @State private var current: Frame?
    @State private var previous: Frame?

    var body: some View {
        let active = !reduceMotion && phase == .active
        let cycling = active && examples.count > 1 && (slot != nil || focused)
        let play = active && focused && liveTheme != nil && examples.count == 1
        Color.black.opacity(0.35)
            .overlay {
                if let previous { picture(previous) }
                if let current {
                    picture(current)
                        .id(current.index)
                        .transition(.asymmetric(insertion: .opacity, removal: .identity))
                } else if case .still(let key) = examples.first, let style = FuseStyle(theme: key.theme) {
                    // A recognizable silhouette is available even during a cold shader build.
                    style.colors.0
                    Image(style.artworkName).resizable().scaledToFit().padding(.vertical, 28)
                } else {
                    ProgressView().tint(.white)
                }
                if playing, let theme = liveTheme, current?.illustration == nil {
                    LiveLook(theme: theme).allowsHitTesting(false)
                }
            }
            .task(id: play) {
                playing = false
                guard play else { return }
                do { try await Task.sleep(for: .milliseconds(700)) } catch { return }
                if !Task.isCancelled { playing = true }
            }
            .overlay {
                LinearGradient(colors: [.clear, .black.opacity(0.88)],
                               startPoint: UnitPoint(x: 0.5, y: 0.48), endPoint: .bottom)
            }
            .overlay(alignment: .bottomLeading) {
                HStack(spacing: 12) {
                    if let swatch {
                        Circle().fill(swatch).frame(width: 23, height: 23)
                            .overlay(Circle().stroke(.white, lineWidth: 1))
                    }
                    Text(title)
                        .font(.system(size: size, weight: .heavy, design: .rounded))
                        .lineLimit(2).minimumScaleFactor(0.72).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    if cycling && slot != nil {
                        HStack(spacing: 7) {
                            ForEach(examples.indices, id: \.self) { index in
                                Circle().fill(.white.opacity(index == current?.index ? 1 : 0.42))
                                    .frame(width: 9, height: 9)
                            }
                        }
                    }
                }
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.7), radius: 6, y: 2)
                .padding(.horizontal, size * 0.8).padding(.bottom, size * 0.64)
            }
            .overlay(alignment: .topLeading) {
                if let liveTheme { WorldBadge(theme: liveTheme) }
            }
            .overlay(alignment: .topTrailing) {
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: size, weight: .bold))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.black, .mint)
                        .shadow(radius: 5).padding(size * 0.6)
                }
            }
            .clipShape(.rect(cornerRadius: 30))
            .contentShape(.rect(cornerRadius: 30))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .task(id: cycling) {
                if current == nil { await show(0) }
                guard cycling else { return }
                try? await Task.sleep(for: .milliseconds((slot ?? 0) * 850))
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(slot == nil ? 3 : 5)) } catch { return }
                    await show(((current?.index ?? 0) + 1) % examples.count)
                }
            }
    }

    private func show(_ index: Int) async {
        let frame: Frame
        switch examples[index] {
        case .asset(let name):
            frame = Frame(index: index, picture: Image(name), illustration: nil)
        case .still(let key):
            if let style = key.dateIllustration {
                frame = Frame(index: index, picture: nil, illustration: style)
            } else if let image = await StillStore.shared.image(for: key) {
                frame = Frame(index: index, picture: Image(decorative: image, scale: 1), illustration: nil)
            } else { return }
        }
        guard !Task.isCancelled else { return }
        previous = current
        withAnimation(current == nil || reduceMotion ? nil : .easeInOut(duration: 0.85)) {
            current = frame
        }
    }

    @ViewBuilder private func picture(_ frame: Frame) -> some View {
        if let image = frame.picture {
            image.resizable().scaledToFill()
        } else if let style = frame.illustration {
            CalendarScene(style: style, animate: playing, thumbnail: true)
        }
    }
}

/// Only mount one player after focus settles. Scrolling through the catalog
/// never starts a timer, triggers a finish, or plays audio.
private struct LiveLook: View {
    let theme: Theme
    @State private var start = Date.now

    var body: some View {
        if theme.isCastle {
            TimelineView(.animation(minimumInterval: 1/15)) { tick in
                BedtimeScene(progress: 0.18, seconds: 29 + tick.date.timeIntervalSince(start))
            }
        } else if let plate = theme.behindClockPlate {
            ZStack {
                if plate.supportsMotion {
                    BehindClockBackdrop(plate: plate, animate: true)
                }
                TimelineView(.animation(minimumInterval: 1/15)) { tick in
                    SceneryVignette(plate: plate, seconds: max(0, tick.date.timeIntervalSince(start)))
                }
            }
        } else {
            MetalWorld(theme: theme, progress: 0.24, animate: true, completeAge: nil, calm: false)
        }
    }
}

struct FuseMaterialPicker: View {
    let selected: FuseMaterial?
    let theme: Theme
    let choose: (FuseMaterial?) -> Void
    let cancel: () -> Void
    @FocusState private var focus: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            HStack {
                Text(tr("Fuse type")).font(.system(size: 56, weight: .heavy, design: .rounded))
                    .lineLimit(2).minimumScaleFactor(0.65)
                Spacer()
                Button(tr("Cancel"), action: cancel).buttonStyle(SoftButtonStyle())
            }
            HStack(spacing: 28) { option(nil); option(.honey); option(.glacier) }
            HStack(spacing: 28) { option(.rose); option(.jade) }
        }
        .padding(32)
        .background(Color(red: 0.03, green: 0.06, blue: 0.14).ignoresSafeArea())
        .defaultFocus($focus, selected?.rawValue ?? -1)
        .onAppear { focus = selected?.rawValue ?? -1 }
        .onExitCommand(perform: cancel)
    }

    private func option(_ material: FuseMaterial?) -> some View {
        let title = material?.title ?? tr("Random")
        let materials = material.map { [$0, $0] } ?? FuseMaterial.allCases
        let examples = materials.enumerated().map { i, value in
            VisualExample.theme(theme, .duration, value, seed: i == 0 ? 172 : 43)
        }
        return Button { choose(material) } label: {
            VisualCard(title: title, examples: examples, selected: selected == material,
                       slot: material == nil ? 0 : nil, size: 36)
        }
        .buttonStyle(CardStyle())
        .accessibilityLabel(title)
        .accessibilityIdentifier("material-\(material?.rawValue ?? -1)")
        .accessibilityAddTraits(selected == material ? .isSelected : [])
        .focused($focus, equals: material?.rawValue ?? -1)
    }
}
