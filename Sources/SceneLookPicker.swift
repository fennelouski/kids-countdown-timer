import SwiftUI

struct SceneLookPicker: View {
    let chosen: Theme?
    let onPick: (Theme?) -> Void
    let onCancel: () -> Void
    @FocusState private var focus: String?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 20), count: 4)

    private var animatedLandscapes: [Theme] { Theme.allCases.filter { $0.behindClockPlate != nil } }
    private var glowingTrails: [Theme] { Theme.allCases.filter { FuseStyle(theme: $0) != nil } }
    private var worlds: [Theme] {
        Theme.allCases.filter { $0.behindClockPlate == nil && FuseStyle(theme: $0) == nil }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                HStack {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Choose a look")
                            .font(.system(size: 59, weight: .heavy, design: .rounded))
                            .accessibilityAddTraits(.isHeader)
                        Text("Pick the world that goes with your countdown.")
                            .font(.title3).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Cancel", action: onCancel)
                        .buttonStyle(SoftButtonStyle())
                        .focused($focus, equals: "cancel")
                        .accessibilityIdentifier("look-cancel")
                    Button("Use suggestion") { onPick(nil) }
                        .buttonStyle(SoftButtonStyle())
                        .focused($focus, equals: "suggestion")
                        .accessibilityIdentifier("look-suggestion")
                }
                picks("Roller coasters", [.coaster])
                picks("Behind the Clock", animatedLandscapes)
                picks("Glowing trails", glowingTrails)
                picks("More worlds", worlds.filter { $0 != .coaster })
            }
            .padding(.horizontal, 76)
            .padding(.vertical, 55)
        }
        .background(Color(red: 0.025, green: 0.06, blue: 0.12).ignoresSafeArea())
        .onExitCommand(perform: onCancel)
        .defaultFocus($focus, "suggestion")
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
                            HStack(spacing: 14) {
                                Image(systemName: theme.icon)
                                    .foregroundStyle(theme.colors.1)
                                    .frame(width: 33)
                                    .accessibilityHidden(true)
                                Text(theme.title)
                                    .font(.system(size: 26, weight: .semibold, design: .rounded))
                                    .lineLimit(2).minimumScaleFactor(0.78)
                                Spacer(minLength: 5)
                                if chosen == theme {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 17, weight: .bold))
                                        .accessibilityHidden(true)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                        }
                        .buttonStyle(SoftButtonStyle(active: chosen == theme))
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
