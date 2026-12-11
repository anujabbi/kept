// Port of feature/celebration/CelebrationOverlay.kt.

import KeptUI
import SwiftUI

/// The full-screen "Promise kept." moment in KEPT (issue #9, #130, `A16-Celebrate`). Hosted above
/// the whole app rather than inside Home, so it can also cover the Sprig or Settings tab when a
/// day is finished from a notification while one of those is open. A tap anywhere carries on; it
/// does not leave on its own (DECISIONS.md, #130). `onCarriedOn` hears each carry on, once the
/// moment is down (the review ask, #270).
///
/// The app shell places it over everything except onboarding and the restore question, and owns
/// its view model, so the rest of the shell can tell whether the moment is up. It takes no
/// touches and draws nothing while the moment is not up.
public struct CelebrationHost: View {
    private let vm: CelebrationViewModel
    private let onCarriedOn: () -> Void
    @Environment(\.localReduceMotion) private var reduceMotion

    public init(vm: CelebrationViewModel, onCarriedOn: @escaping () -> Void = {}) {
        self.vm = vm
        self.onCarriedOn = onCarriedOn
    }

    public var body: some View {
        let showing = vm.showing
        ZStack {
            if showing {
                PromiseKeptMoment(
                    form: vm.state.form,
                    streakDays: vm.state.streakDays,
                    onCarryOn: {
                        vm.dismiss()
                        onCarriedOn()
                    },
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
