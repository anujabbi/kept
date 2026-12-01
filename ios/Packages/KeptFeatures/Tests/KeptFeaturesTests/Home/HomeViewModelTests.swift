import KeptCore
import KeptData
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// `HomeViewModel` on an in-memory store with a clock the test sets: what the Android app leaves
/// to Hilt and the lifecycle, and what is new on iPhone (permissions that are asked, the banner
/// while a lock holds, the proof photo's stored name). No Kotlin test behind this one.
@MainActor
struct HomeViewModelTests {
    private let day = LocalDate.of(2026, 11, 25)

    /// A store that has been through onboarding, with one habit to do.
    private func onboarded(hour: Int = 9, permissions: any PermissionsSource = FixedPermissions()) async throws -> (store: TestStore, habit: Int) {
        let store = try TestStore(day, hour: hour, permissions: permissions)
        try await store.deps.prefs.updateSettings { settings in
            var done = settings
            done.onboardingDone = true
            return done
        }
        let habit = try await store.deps.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 10, unit: "pages")
        return (store, habit)
    }

    @Test func itShowsTheSeededDay() async throws {
        let store = try TestStore(day, hour: 8)
        try await store.deps.seeder.seedIfNeeded()
        let home = RunningHome(store.deps)
        defer { home.stop() }
        #expect(!home.state.loaded)
        try await home.loaded(on: day)
        let s = home.state
        #expect(s.today.total == 2 && s.today.done == 0)
        #expect(s.sprig.streakDays == 12)
        #expect(s.form == SprigForm.forStreak(12))
        #expect(s.lastSeven.map(\.0) == (0...6).map { day.minusDays(6 - $0) })
        #expect(s.lock != nil)
        #expect(s.missingLockPermissions.isEmpty && s.notificationsGranted)
        #expect(s.unseenUnlock == nil && s.pendingRecapDate == nil && !s.firstLanding)
        #expect(s.headline == "Two to go.")
    }

    @Test func aTickAndAnUndoGoThroughTheStore() async throws {
        let (store, habit) = try await onboarded()
        let home = RunningHome(store.deps)
        defer { home.stop() }
        try await home.loaded(on: day)
        home.vm.complete(habit)
        try await eventually("the tick shows") { home.state.today.done == 1 }
        #expect(try await store.deps.habits.today().done == 1)
        #expect(home.state.headline == "Promise kept.")
        home.vm.undo(habit)
        try await eventually("the undo shows") { home.state.today.done == 0 }
        #expect(try await store.deps.habits.today().done == 0)
    }

    @Test func aPhotoTickStoresTheFilesNameNotItsPath() async throws {
        let store = try TestStore(day)
        let habit = try await store.deps.habits.addHabit(title: "Tidy room", iconKey: "home", proofType: .photo, targetValue: 1, unit: "")
        let home = RunningHome(store.deps)
        defer { home.stop() }
        try await home.loaded(on: day)
        home.vm.completeWithPhoto(habitId: habit, path: "/var/mobile/Containers/Data/Application/1234/Library/Application Support/proof/proof_1795600000000.jpg")
        try await eventually("the tick shows") { home.state.today.done == 1 }
        let entry = try await store.deps.graph.database.habitEntryDao().forHabitOnDate(habitId: habit, date: day.description)
        #expect(entry?.photoPath == "proof_1795600000000.jpg")
    }

    @Test func aPendingRecapIsClaimedOnce() async throws {
        let (store, _) = try await onboarded()
        try await store.deps.prefs.updateSettings { settings in
            var pending = settings
            pending.pendingRecapDate = "2026-11-24"
            return pending
        }
        let home = RunningHome(store.deps)
        defer { home.stop() }
        try await home.loaded(on: day)
        #expect(home.state.pendingRecapDate == "2026-11-24")
        var opened: [String] = []
        home.vm.openPendingRecap { opened.append($0) }
        home.vm.openPendingRecap { opened.append($0) }
        try await eventually("the recap opens and nothing is pending") { opened.count == 1 && home.state.pendingRecapDate == nil }
        #expect(opened == ["2026-11-24"])
        #expect(try await store.settings().pendingRecapDate == nil)
        // A view model that still remembers the date cannot open it again: the store has none.
        home.vm.openPendingRecap { opened.append($0) }
        try await Task.sleep(for: .milliseconds(100))
        #expect(opened == ["2026-11-24"])
    }

    @Test func anUnseenUnlockShowsUntilItIsSeen() async throws {
        let (store, _) = try await onboarded()
        try await store.deps.sprig.insertUnlock(form: .bud, date: day, streak: 3)
        let home = RunningHome(store.deps)
        defer { home.stop() }
        try await home.loaded(on: day)
        let card = try #require(home.state.unseenUnlock)
        #expect(card.form == .bud && card.streakAtUnlock == 3)
        try await store.deps.sprig.markSeen(card.id)
        try await eventually("the unlock is seen") { home.state.unseenUnlock == nil }
    }

    @Test func theFirstLandingCardIsSeenOnce() async throws {
        let (store, _) = try await onboarded()
        try await store.deps.prefs.updateSettings { settings in
            var landed = settings
            landed.firstLandingPending = true
            return landed
        }
        let home = RunningHome(store.deps)
        defer { home.stop() }
        try await home.loaded(on: day)
        #expect(home.state.firstLanding)
        #expect(homeBanners(home.state).contains(.firstLanding(body: firstLandingBody)))
        home.vm.firstLandingSeen()
        try await eventually("the card is gone") { !home.state.firstLanding }
        #expect(try await store.settings().firstLandingPending == false)
    }

    @Test func lockIsOffFollowsScreenTimeAccess() async throws {
        let permissions = ChangingPermissions(granted: [])
        let (store, _) = try await onboarded(permissions: permissions)
        try await store.deps.prefs.updateSettings { settings in
            var landed = settings
            landed.firstLandingPending = true
            return landed
        }
        let home = RunningHome(store.deps)
        defer { home.stop() }
        try await home.loaded(on: day)
        #expect(home.state.missingLockPermissions == [.screenTime])
        #expect(!home.state.notificationsGranted)
        #expect(homeBanners(home.state) == [
            .lockOff(body: "Screen Time access is off. Today won't count until it's back on."),
            .firstLanding(body: firstLandingBodyNoNotifications),
        ])

        // Granted in Settings, and the app comes back to the front.
        permissions.grantedKinds = [.screenTime, .notifications]
        home.vm.refreshPermissions()
        try await eventually("the lock can run again") { home.state.missingLockPermissions.isEmpty && home.state.notificationsGranted }
        #expect(!homeBanners(home.state).contains { if case .lockOff = $0 { true } else { false } })
    }

    @Test func whileALockHoldsHomeOffersTheLockedScreenUnlessTheLockIsOff() async throws {
        // 9:00, inside the 7:00 to 9:00 pm window, one habit to do: the daily lock holds.
        let permissions = ChangingPermissions(granted: [.screenTime, .notifications])
        let (store, habit) = try await onboarded(permissions: permissions)
        let home = RunningHome(store.deps)
        defer { home.stop() }
        try await home.loaded(on: day)
        #expect(home.state.lockActive)
        #expect(homeBanners(home.state) == [.locked])
        #expect(try Tags.home(home.state).top("home_locked") < Tags.home(home.state).top("home_habit_\(habit)"))

        // With Screen Time access gone nothing is locked, so there is no Locked screen to open.
        permissions.grantedKinds = [.notifications]
        home.vm.refreshPermissions()
        try await eventually("the lock is off") { !home.state.missingLockPermissions.isEmpty }
        #expect(homeBanners(home.state) == [.lockOff(body: RequiredPermissions.lockOffBody([.screenTime]))])
        permissions.grantedKinds = [.screenTime, .notifications]
        home.vm.refreshPermissions()
        try await eventually("the lock is on again") { home.state.missingLockPermissions.isEmpty }

        // The last habit is ticked: the lock lifts and the banner goes.
        home.vm.complete(habit)
        try await eventually("the lock lifts") { !home.state.lockActive }
        #expect(homeBanners(home.state).isEmpty)
    }

    /// Home open across the lock window's edges, with nothing ticked and nothing changed in the
    /// store: the minute alone moves it from "not yet locked" to locked to past the give-up time.
    @Test func theMinuteMovesHomeIntoTheLockWindowAndPastTheGiveUpTime() async throws {
        let (store, _) = try await onboarded(hour: 6)
        store.goTo(day, hour: 6, minute: 59)
        let home = RunningHome(store.deps)
        defer { home.stop() }
        try await home.loaded(on: day)
        #expect(!home.state.lockActive && !home.state.pastDue)

        store.goTo(day, hour: 7, minute: 0)
        try await eventually("the lock window opens") { home.state.lockActive }
        #expect(homeBanners(home.state) == [.locked])

        store.goTo(day, hour: 20, minute: 59)
        try await Task.sleep(for: .milliseconds(50))
        #expect(home.state.lockActive && !home.state.pastDue)

        store.goTo(day, hour: 21, minute: 0)
        try await eventually("the give-up time passes") { home.state.pastDue }
        #expect(!home.state.lockActive)
        #expect(homeBanners(home.state) == [.tooLate])
    }

    @Test func afterTheGiveUpTimeTheDayIsPastDue() async throws {
        let (store, _) = try await onboarded(hour: 21)
        let home = RunningHome(store.deps)
        defer { home.stop() }
        try await home.loaded(on: day)
        #expect(home.state.pastDue)
        #expect(home.state.dueMillis == day.atTime(21, 0).toInstant(zone: .gmt).toEpochMilli())
        #expect(!home.state.lockActive, "the window is over")
        #expect(home.state.line == "Apps are open. Today won't count.")
        #expect(homeBanners(home.state) == [.tooLate])
    }
}
