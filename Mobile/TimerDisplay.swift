import Combine
import SwiftUI
import UIKit

/// A session belongs to one player. Only the phone writes timer state or plays audio.
@Observable @MainActor
final class TimerDisplaySession {
    var timer: Countdown?
    var spectacle = DateSpectacle()
    var presenting = false

    // Before iOS 27 UIKit connects the display independently of the player.
    static let legacy = CurrentValueSubject<TimerDisplaySession?, Never>(nil)
}

struct TimerDisplayConnection: ViewModifier {
    let session: TimerDisplaySession
    let timer: Countdown

    func body(content: Content) -> some View {
        connected(content)
            .onChange(of: timer, initial: true) { _, value in
                if session.timer?.id != value.id || session.timer?.dueAt != value.dueAt || session.timer?.kind != value.kind {
                    session.spectacle = DateSpectacle()
                }
                session.timer = value
                if #unavailable(iOS 27) {
                    if TimerDisplaySession.legacy.value !== session {
                        TimerDisplaySession.legacy.send(session)
                    }
                }
            }
            .onDisappear {
                if TimerDisplaySession.legacy.value === session {
                    TimerDisplaySession.legacy.send(nil)
                }
                session.timer = nil
                session.spectacle = DateSpectacle()
            }
    }

    @ViewBuilder private func connected(_ content: Content) -> some View {
        if #available(iOS 27, *) {
            content.sceneAccessory {
                ExternalNonInteractiveAccessory {
                    TimerDisplay(session: session)
                }
            }
        } else {
            content
        }
    }
}

/// Only the external role in Mobile.plist uses this delegate. Never take key
/// status away from the phone, and return to normal mirroring outside playback.
@MainActor
final class CountdownDisplayDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var subscription: AnyCancellable?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene,
              session.role == .windowExternalDisplayNonInteractive else { return }
        let window = UIWindow(windowScene: scene)
        self.window = window
        subscription = TimerDisplaySession.legacy.sink { [weak window] playback in
            guard let window else { return }
            if let playback {
                window.rootViewController = UIHostingController(rootView: TimerDisplay(session: playback))
                window.isHidden = false
            } else {
                window.isHidden = true
                window.rootViewController = nil
            }
        }
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        subscription = nil
        window?.isHidden = true
        window = nil
    }
}

struct TimerDisplay: View {
    let session: TimerDisplaySession
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color.black
            if let timer = session.timer {
                let deadline = timer.kind == .date ? "\(timer.targetLabel()), \(timer.targetClock())" : ""
                let title = timer.playbackEventName
                TimelineView(.periodic(from: .now, by: 0.2)) { tick in
                    let sample = timer.sample(at: tick.date)
                    ZStack {
                        MobileWorld(timer: timer, sample: sample, date: tick.date)
                            .accessibilityHidden(true)
                        DateSpectacleLayer(show: session.spectacle, timer: timer, now: tick.date)
                        // tvOS uses a 1920 × 1080 design space. Keep the scenery
                        // native-resolution and scale only the typography.
                        GeometryReader { screen in
                            let scale = max(0.001, min(screen.size.width / 1920, screen.size.height / 1080))
                            TVCountdownFace(timer: timer, now: tick.date, reduceMotion: reduceMotion,
                                            deadline: deadline, eventName: title)
                                .frame(width: screen.size.width / scale, height: screen.size.height / scale)
                                .scaleEffect(scale, anchor: .topLeading)
                        }
                    }
                }
            }
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .allowsHitTesting(false)
        .onAppear { session.presenting = true }
        .onDisappear { session.presenting = false }
    }
}

#if DEBUG
/// Isolate the same output that an external window hosts, with no phone view behind it.
struct DisplayPreview: View {
    @State private var session = TimerDisplaySession()

    var body: some View {
        ZStack {
            Color.black
            TimerDisplay(session: session).aspectRatio(16/9, contentMode: .fit)
        }
        .ignoresSafeArea()
        .onAppear {
            session.timer = Countdown(title: "First Day of Spring", theme: .clockValley, kind: .date,
                                      minutes: 1, beganAt: .now, dueAt: Date.now.addingTimeInterval(300000))
        }
    }
}
#endif
