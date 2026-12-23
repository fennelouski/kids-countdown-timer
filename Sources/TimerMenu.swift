import SwiftUI

/// Shared focus treatment for the app's controls. Keep the underlying artwork visible.
struct TimerOutline<S: InsettableShape>: View {
    let shape: S
    @Environment(\.isFocused) private var focused

    var body: some View {
        shape.strokeBorder(focused ? .white : .white.opacity(0.16), lineWidth: focused ? 3 : 1)
            .allowsHitTesting(false)
    }
}

struct TimerMenu: Identifiable {
    let id = UUID()
    let title: String
    let choices: [String]
    var destructive: Int? = nil
    var initial = 0
    var previews: [WebChoice]? = nil
    let choose: (Int) -> Void
}

extension View {
    func timerMenu(_ menu: Binding<TimerMenu?>) -> some View {
        disabled(menu.wrappedValue != nil)
            .accessibilityHidden(menu.wrappedValue != nil)
            .overlay {
                if let options = menu.wrappedValue {
                    TimerMenuPanel(options: options) { menu.wrappedValue = nil }
                        .id(options.id)
                }
            }
    }
}

private struct TimerMenuPanel: View {
    let options: TimerMenu
    let close: () -> Void
    @FocusState private var focus: Int?

    var body: some View {
        ZStack {
            Color.black.opacity(0.58).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 22) {
                Text(options.title)
                    .font(.system(size: 37, weight: .heavy, design: .rounded))
                    .lineLimit(2).minimumScaleFactor(0.75)
                    .accessibilityAddTraits(.isHeader)
                ScrollView {
                    VStack(spacing: 14) {
                        ForEach(options.choices.indices, id: \.self) { index in
                            Button {
                                close()
                                options.choose(index)
                            } label: {
                                HStack {
                                    if let previews = options.previews {
                                        previews[index].preview.frame(width: 144, height: 81)
                                            .clipShape(.rect(cornerRadius: 9))
                                            .padding(.vertical, 7)
                                    }
                                    Text(options.choices[index])
                                        .foregroundStyle(index == options.destructive ? Color(red: 1, green: 0.51, blue: 0.49) : .white)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .buttonStyle(SoftButtonStyle())
                            .focused($focus, equals: index)
                        }
                    }.padding(3)
                }.frame(height: CGFloat(min(7, options.choices.count)) * (options.previews == nil ? 75 : 110))
            }
            .padding(40)
            .frame(width: 610)
            .background(Color(red: 0.055, green: 0.09, blue: 0.17), in: RoundedRectangle(cornerRadius: 38))
            .overlay { RoundedRectangle(cornerRadius: 38).strokeBorder(.white.opacity(0.14)) }
        }
        .defaultFocus($focus, options.initial)
        .onAppear { focus = options.initial }
        .onExitCommand(perform: close)
    }
}

struct CardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay { TimerOutline(shape: RoundedRectangle(cornerRadius: 30)) }
            .opacity(configuration.isPressed ? 0.85 : 1)
            .focusEffectDisabled()

    }
}

struct TimerToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack {
                configuration.label
                Spacer()
                Text(configuration.isOn ? tr("On") : tr("Off")).foregroundStyle(.mint)
            }
            .font(.system(size: 22, weight: .semibold))
        }
        .buttonStyle(SoftButtonStyle())
        .accessibilityValue(configuration.isOn ? tr("On") : tr("Off"))
    }
}

/// Observe only Select holds while a saved timer has focus. The normal button
/// still owns short taps, VoiceOver activation and directional navigation.
struct LibrarySelectHold: UIViewRepresentable {
    var action: (() -> Void)?

    func makeUIView(context: Context) -> Listener { Listener() }
    func updateUIView(_ view: Listener, context: Context) { view.action = action }

    final class Listener: UIView, UIGestureRecognizerDelegate {
        var action: (() -> Void)?
        private lazy var hold: UILongPressGestureRecognizer = {
            let gesture = UILongPressGestureRecognizer(target: self, action: #selector(recognized(_:)))
            gesture.minimumPressDuration = 0.55
            gesture.allowedPressTypes = [NSNumber(value: UIPress.PressType.select.rawValue)]
            gesture.allowedTouchTypes = []
            gesture.delegate = self
            return gesture
        }()

        override func willMove(toWindow newWindow: UIWindow?) {
            window?.removeGestureRecognizer(hold)
            super.willMove(toWindow: newWindow)
            newWindow?.addGestureRecognizer(hold)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive press: UIPress) -> Bool {
            action != nil && press.type == .select
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        @objc private func recognized(_ sender: UILongPressGestureRecognizer) {
            if sender.state == .began { action?() }
        }
    }
}
