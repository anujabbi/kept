// Port of feature/celebration/CelebrationOverlay.kt.

import KeptUI
import SwiftUI

/// The full-screen "Promise kept." moment in KEPT (issue #9, #130, `A16-Celebrate`). Hosted above
/// the whole app rather than inside Home, so it can also cover the Sprig or Settings tab when a
/// day is finished from a notification while one of those is open. A tap anywhere carries on; it
/// does not leave on its own (DECISIONS.md, #130).
///
/// The app shell places it over everything except onboarding. It takes no touches and draws
/// nothing while the moment is not up.
public struct CelebrationHost: View {
    @State private var vm: CelebrationViewModel
    @Environment(\.localReduceMotion) private var reduceMotion

    public init(deps: Dependencies) {
        _vm = State(initialValue: CelebrationViewModel(deps: deps))
    }

    public var body: some View {
        let showing = vm.showing
        ZStack {
            if showing {
                PromiseKeptMoment(
                    form: vm.state.form,
                    streakDays: vm.state.streakDays,
                    onCarryOn: { vm.dismiss() },
                    playIntro: vm.introPending,
                    onIntroStarted: { vm.introStarted() }
                )
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // It fades in over 220ms and out over 260ms.
        .animation(keptTween(reduceMotion: reduceMotion, durationMillis: showing ? Self.fadeInMs : Self.fadeOutMs), value: showing)
        .allowsHitTesting(showing)
        .task { await vm.run() }
        .onChange(of: vm.state.due, initial: true) { _, due in
            if due { vm.begin() }
        }
    }

    static let fadeInMs = 220
    static let fadeOutMs = 260
}
