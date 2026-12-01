// Port of feature/lock/LockActivity.kt.

import KeptCore
import KeptUI
import SwiftUI

/// The Locked screen: what Android shows over a locked app, as a page of KEPT. Apple's shield
/// covers the app itself; its "Open KEPT" button and the "Apps are locked" banner on Home lead
/// here. The shell shows it full screen, over the tab bar.
///
/// It is three surfaces in one: the lock faces (`LockScreen`); the break page over them
/// (`BreakLockScreen`), opened by "Break the lock" and left by "Never mind, go back" or by the
/// unlock, which closes the screen; and the "Promise kept" moment, which stands in for the last
/// tick of a day finished here in time and gives way to the gold open face.
///
/// `onClose` is called once when the screen has nothing left to show: "Done" on the open face,
/// the lock lifting while it is up (a break, the window ending), a session marked done that opens
/// the apps, or the person swiping back from the left edge. Android goes to the launcher or opens
/// the covered app instead.
///
/// `showing` is Android's "raised again": the shell adds one each time the screen is asked for
/// while it is already up, and the screen then starts over on its lock face, as a new one would.
public struct LockedScreen: View {
    private let deps: Dependencies
    private let showing: Int
    private let onClose: () -> Void

    @State private var model = Model()
    @State private var closed = false

    public init(deps: Dependencies, showing: Int = 0, onClose: @escaping () -> Void) {
        self.deps = deps
        self.showing = showing
        self.onClose = onClose
    }

    /// Holds the view model, made the first time the screen is drawn: restoring an open break
    /// reads what was saved and starts its clock, which must happen once, not each time the shell
    /// describes this screen again.
    @MainActor
    private final class Model {
        private var made: LockViewModel?

        func viewModel(_ deps: Dependencies) -> LockViewModel {
            if let made { return made }
            let new = LockViewModel(deps: deps)
            made = new
            return new
        }
    }

    public var body: some View {
        let vm = model.viewModel(deps)
        let s = vm.shown(vm.state)
        // The break page's state lives in the view model, so it and its countdown outlast the view.
        let surface = vm.surface
        ZStack {
            switch surface {
            case .breakPage:
                BreakLockScreen(
                    state: s,
                    secondsLeft: vm.breakTimer.secondsLeft,
                    onCancel: { vm.cancelBreak() },
                    onConfirm: { vm.breakLock { close(vm) } },
                    playIntro: !vm.breakTimer.introPlayed,
                    onIntroStarted: { vm.breakTimer.markIntroPlayed() }
                )
            // A day finished here in time plays "Promise kept" first; carrying on shows the open state.
            case .moment:
                PromiseKeptMoment(
                    form: s.sprig.form,
                    streakDays: s.sprig.streakDays,
                    onCarryOn: { vm.carryOn() },
                    playIntro: vm.momentIntroPending,
                    onIntroStarted: { vm.momentIntroStarted() }
                )
            case .lock:
                LockScreen(state: s, actions: actions(vm))
            }
        }
        .task { await vm.run() }
        // The Locked screen is its own surface, so the screens it shows report themselves. The
        // break page reports itself once, when it opens (`LockViewModel.startBreak`).
        .onChange(of: surface == .breakPage, initial: true) { _, breaking in
            if !breaking { vm.reportLockScreenViewed() }
        }
        // Lock lifted by a break or the window ending: get out of the way. Finishing the day in
        // time does not close: the screen turns into its open state and "Done" leaves (issue #127).
        .onChange(of: s.shouldDismiss, initial: true) { _, gone in
            if gone { close(vm) }
        }
        .onChange(of: showing) {
            closed = false
            vm.onShown()
        }
        // Android's Back: out of the break page, past the moment, else away from the lock screen.
        .simultaneousGesture(backSwipe { back(vm, surface) })
        .accessibilityAction(.escape) { back(vm, surface) }
    }

    private func actions(_ vm: LockViewModel) -> LockActions {
        LockActions(
            onComplete: { vm.complete($0) },
            onUndo: { vm.undo($0) },
            onPhoto: { id, path in vm.completeWithPhoto(habitId: id, path: path) },
            onBreak: { vm.startBreak() },
            onOpenApp: { close(vm) },
            onWeeklyDone: { id in vm.markWeeklyDone(goalId: id) { close(vm) } },
            onWeeklyLog: { vm.logWeekly($0) },
            onWeeklyUndo: { vm.undoWeekly($0) }
        )
    }

    private func back(_ vm: LockViewModel, _ surface: LockedSurface) {
        switch surface {
        case .breakPage: vm.cancelBreak()
        case .moment: vm.carryOn()
        case .lock: close(vm)
        }
    }

    /// Leaves once, however many things ask at the same moment (the unlock and the lock it lifted).
    private func close(_ vm: LockViewModel) {
        if closed { return }
        closed = true
        vm.onClosed()
        onClose()
    }

    /// A drag that starts at the left edge and goes right: the iPhone's way of saying Back.
    private func backSwipe(_ back: @escaping () -> Void) -> some Gesture {
        DragGesture(minimumDistance: 24, coordinateSpace: .global).onEnded { drag in
            if BackSwipe.isBack(startX: drag.startLocation.x, dx: drag.translation.width, dy: drag.translation.height) { back() }
        }
    }
}

/// What counts as the swipe back: begun within `edge` of the left side, at least `reach` to the
/// right, and more sideways than up or down.
enum BackSwipe {
    static let edge = 28.0
    static let reach = 72.0

    static func isBack(startX: Double, dx: Double, dy: Double) -> Bool {
        startX <= edge && dx >= reach && abs(dy) < dx
    }
}
