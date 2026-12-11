import KeptAccount
import KeptCore
import KeptData
import KeptUI
import SwiftUI
import Testing
@testable import KeptFeatures

/// What Settings and its pages do when touched, and what VoiceOver hears (issue #133).
///
/// The Android tests tap the drawn screen. Here the same checks read what the screen is drawn
/// from: `settingsBlocks` (every row of the tab, with what a tap does), `AccountAsking` (the two
/// account questions), `HistoryDay`, `PermissionCardInfo`, and the editors' own state.
@MainActor
struct SettingsBehaviourTests {
    private func rows(_ page: SettingsPage, _ actions: SettingsActions = SettingsActions()) -> [SettingsRow] {
        settingsBlocks(page: page, a: actions).flatMap(\.rows)
    }

    private func row(_ tag: String, _ page: SettingsPage, _ actions: SettingsActions = SettingsActions()) -> SettingsRow? {
        rows(page, actions).first { $0.tag == tag }
    }

    /// A value row's title, value and hint, with no-break spaces as ordinary ones.
    private func value(_ tag: String, _ page: SettingsPage) -> (title: String, value: String, hint: String?)? {
        guard case .value(_, let title, let value?, let hint, _) = row(tag, page) else { return nil }
        return (title, plain(value.text), hint)
    }

    private func notes(_ page: SettingsPage) -> [String: String] {
        var out: [String: String] = [:]
        for block in settingsBlocks(page: page, a: SettingsActions()) {
            if case .note(let message, _, let tag) = block { out[tag] = message }
        }
        return out
    }

    private func tap(_ tag: String, _ page: SettingsPage, _ actions: SettingsActions) {
        switch row(tag, page, actions) {
        case .value(_, _, _, _, let onClick): onClick()
        case .toggle(_, _, _, let checked, let onCheckedChange): onCheckedChange(!checked)
        // A row that is not enabled takes no tap.
        case .signIn(_, _, _, let enabled, let onClick): if enabled { onClick() }
        case .appleSignIn(_, let enabled, let onClick): if enabled { onClick() }
        default: break
        }
    }

    @Test func everyRowOpensItsEditorOrPage() {
        var opened: [String] = []
        let actions = SettingsActions(
            onOpenPromises: { opened.append("promises") },
            onEditLockFrom: { opened.append("lock_from") },
            onEditGiveUp: { opened.append("give_up") },
            onOpenExceptions: { opened.append("exceptions") },
            onEditBreak: { opened.append("break") },
            onOpenPermissions: { opened.append("permissions") },
            onOpenHistory: { opened.append("history") },
            onRate: { opened.append("rate") }
        )
        for tag in settingsRows { tap(tag, SettingsFixtures.allSet, actions) }
        #expect(opened == ["promises", "lock_from", "give_up", "exceptions", "break", "permissions", "history", "rate"])
    }

    @Test func rateKeptIsItsOwnCardUnderHistoryAndTalkbackReadsAButton() throws {
        var rated = 0
        let actions = SettingsActions(onRate: { rated += 1 })
        let blocks = settingsBlocks(page: SettingsFixtures.allSet, a: actions)
        // Below History, last before the privacy line, and not in History's card.
        let cards = blocks.map { $0.rows.map(\.tag) }
        #expect(Array(cards.suffix(2)) == [["settings_history"], ["settings_rate"]])
        guard case .group(let title, _) = try #require(blocks.last) else {
            Issue.record("Rate KEPT is not a plain group")
            return
        }
        #expect(title == nil, "a card with no heading, as History's")
        guard case .value(_, let rowTitle, let value, let hint, _) = row("settings_rate", SettingsFixtures.allSet) else {
            Issue.record("Rate KEPT is not a row that opens something")
            return
        }
        // `ValueRow` is a button that reads its title and hint; there is no value to read.
        #expect([rowTitle, hint] == ["Rate KEPT", "Tell others if KEPT helps"])
        #expect(value == nil)
        #expect(valuelessRows.contains("settings_rate"))
        tap("settings_rate", SettingsFixtures.allSet, actions)
        #expect(rated == 1)

        // Drawn: a card gap between History and Rate KEPT, and the row no shorter than any other.
        let rate = settingsDrawnSize(ValueRow(title: SettingsCopy.rate, value: nil, onClick: {}, hint: SettingsCopy.rateHint, first: true, tag: "settings_rate"), width: 372)
        #expect(rate.height >= 56)
        let history = settingsDrawnSize(ValueRow(title: SettingsCopy.history, value: RowValue(text: SettingsCopy.bestStreak(12)), onClick: {}, first: true), width: 372)
        #expect(rate.height >= history.height, "two lines of text are no shorter than one")
    }

    @Test func everyValueIsLive() {
        var page = SettingsFixtures.allSet
        #expect(value("settings_promises", page)?.title == "Your promises")
        #expect(value("settings_promises", page)?.value == "6")
        #expect(value("settings_promises", page)?.hint == "4 every day, 2 weekly")
        #expect(!rows(page).contains { if case .value(_, let title, _, _, _) = $0 { title == "Habits" || title == "Weekly goals" } else { false } })
        #expect(value("settings_lock_from", page)?.value == "7:00 am")
        #expect(value("settings_give_up", page)?.value == "9:00 pm")
        #expect(value("settings_exceptions_row", page)?.value == "2 apps")
        #expect(value("settings_break", page)?.value == "30 min")
        #expect(value("settings_permissions_row", page)?.value == "All set")
        #expect(value("settings_history", page)?.value == "Best streak 12")

        page.habits = 1
        page.weeklyGoals = 3
        page.lockFromMinute = 6 * 60 + 30
        page.dueMinute = 23 * 60 + 30
        page.exceptions = 1
        page.breakMinutes = 60
        page.permissionsOff = 3
        page.bestStreak = 40
        #expect(value("settings_promises", page)?.value == "4")
        #expect(value("settings_promises", page)?.hint == "1 every day, 3 weekly")
        #expect(value("settings_lock_from", page)?.value == "6:30 am")
        #expect(value("settings_give_up", page)?.value == "11:30 pm")
        #expect(value("settings_exceptions_row", page)?.value == "1 app")
        #expect(value("settings_break", page)?.value == "60 min")
        #expect(value("settings_permissions_row", page)?.value == "3 off")
        #expect(value("settings_history", page)?.value == "Best streak 40")
    }

    @Test func switchesToggleAndTellTalkbackOnOrOff() {
        final class Holder {
            var page = SettingsFixtures.allSet
        }
        let holder = Holder()
        let actions = SettingsActions(onReminders: { holder.page.reminders = $0 }, onAnalytics: { holder.page.analytics = $0 })
        func check(_ tag: String, _ on: Bool) {
            guard case .toggle(_, _, _, let checked, _) = row(tag, holder.page) else {
                Issue.record("\(tag) is not a switch")
                return
            }
            #expect(checked == on, "\(tag) toggle")
            // `SwitchRow` reads this as its VoiceOver value.
            #expect(switchState(checked) == (on ? "On" : "Off"), "\(tag) state")
        }
        check("reminders_toggle", true)
        check("analytics_toggle", false)
        tap("reminders_toggle", holder.page, actions)
        tap("analytics_toggle", holder.page, actions)
        #expect(holder.page.reminders == false)
        #expect(holder.page.analytics == true)
        check("reminders_toggle", false)
        check("analytics_toggle", true)
    }

    @Test func theSwitchesReadTheirTitleAndHint() {
        guard case .toggle(_, let title, let hint, _, _) = row("reminders_toggle", SettingsFixtures.allSet) else {
            Issue.record("no reminders switch")
            return
        }
        #expect([title, hint] == ["Reminders", "Three nudges a day"])
    }

    @Test func settingsPagesHaveABackArrowAndNoStepBarOrContinue() {
        var backs = 0
        for step in [exceptionsStep, permissionsStep] {
            let header = BodyMode.settings.header(step: step) { backs += 1 }
            guard case .back = header else {
                Issue.record("a Settings page shows the step bar")
                continue
            }
            header.onBack()
            #expect(!BodyMode.settings.hasFooter)
        }
        // History is a Settings page only: `HistoryContent` always takes the back arrow alone.
        #expect(backs == 2)
        // In onboarding the same bodies carry the progress bar and Continue.
        guard case .progress(let step, let total, _) = BodyMode.onboarding.header(step: permissionsStep, onBack: {}) else {
            Issue.record("an onboarding step shows no step bar")
            return
        }
        #expect(step == 6)
        #expect(total == OnboardingCopy.steps)
        #expect(BodyMode.onboarding.hasFooter)
    }

    /// The iPhone's note names Screen Time where Android's names usage access (`IPhoneCopy`).
    @Test func permissionsInSettingsShowTheHollowDayNote() {
        #expect(IPhoneCopy.permissionsHollow == "If Screen Time access goes off during a lock window, that day shows as hollow: it does not count, and it does not break your streak.")
        let cards = PermissionsContent.cards(kinds: PermissionKind.allCases, granted: SettingsFixtures.oneMissing)
        #expect(cards.map(\.kind) == [.screenTime, .notifications, .camera])
        // A card that is not granted shows Grant; a granted one shows its check instead.
        #expect(cards.filter { !$0.granted }.map(\.kind) == [.notifications])
        #expect(cards.first { $0.kind == .notifications }?.tag == "Recommended")
        #expect(cards.first { $0.kind == .screenTime }?.tag == "On")
    }

    @Test func historyShowsEachDayAndOpensItsRecap() {
        let days = HistoryContent.days(SettingsFixtures.history)
        #expect(SettingsCopy.historyLine(12) == "Your last 14 days. Best streak: 12 days.")
        let expected = [
            "2026-09-29": "Kept", "2026-09-25": "Shield used", "2026-09-22": "Lock was off",
            "2026-09-20": "Too late", "2026-09-19": "Missed", "2026-09-18": "Written off",
        ]
        for (date, label) in expected {
            #expect(days.first { $0.date == date }.map { plain($0.label) } == label)
        }
        #expect(days.first.map { plain($0.day) } == "Tue 29 Sep")
        let shield = days.first { $0.date == "2026-09-25" }
        #expect(shield?.read.map(plain) == ["Fri 25 Sep", "1 of 2", "Shield used"])
        // A tap opens the day by its date.
        #expect(shield?.date == "2026-09-25")
    }

    @Test func historyNamesTheWeeklyGoalADayWasMissedFor() {
        let days = HistoryContent.days([
            // Both habits done in time, the must-do session not: missed, and it says why.
            SettingsFixtures.record("2026-11-25", "late") {
                $0.weeklyDue = 1
                $0.weeklyMissed = "Exercise"
            },
            // The same, saved by the shield, with two goals due.
            SettingsFixtures.record("2026-11-24", "late") {
                $0.shieldConsumed = true
                $0.weeklyDue = 2
                $0.weeklyMissed = "Exercise\nRead Dune"
            },
            // A kept must-do day and an ordinary late day name nothing.
            SettingsFixtures.record("2026-11-23", "kept") {
                $0.weeklyDue = 1
                $0.weeklyDone = 1
            },
            SettingsFixtures.record("2026-11-22", "late"),
        ])
        #expect(plain(days[0].label) == "Missed")
        #expect(days[0].weeklyLine == "Weekly goal missed: Exercise")
        #expect(plain(days[1].label) == "Shield used")
        #expect(days[1].weeklyLine == "Weekly goals missed: Exercise, Read Dune")
        #expect(plain(days[2].label) == "Kept")
        #expect(days[2].weeklyLine == nil)
        #expect(plain(days[3].label) == "Too late")
        #expect(days[3].weeklyLine == nil)
        // VoiceOver reads the row as one button, the reason included.
        #expect(days[0].read.map(plain) == ["Wed 25 Nov", "2 of 2", "Missed", "Weekly goal missed: Exercise"])
    }

    @Test func historyShowsAtMostFourteenDays() {
        let many = (1...20).map { SettingsFixtures.record("2026-10-\($0 > 11 ? "0" : "")\(21 - $0)", "kept") }
        let days = HistoryContent.days(many)
        #expect(days.count == 14)
        #expect(days.last?.date == "2026-10-07")
        #expect(!days.contains { $0.date == "2026-10-06" })
    }

    @Test func emptyHistorySaysWhenTheFirstRecapLands() {
        #expect(HistoryContent.days([]).isEmpty)
        #expect(SettingsCopy.historyEmpty == "Your first recap lands after tonight.")
    }

    @Test func pickingABreakLengthSavesItAndCloses() {
        var picked: [Int] = []
        var open = true
        // The chip for the saved length is the selected one: `BreakLengthEditor` marks `m == current`.
        #expect(SettingsCopy.breakLengths.contains(30))
        BreakLengthEditor.pick(60, onPick: { picked.append($0) }, onDismiss: { open = false })
        #expect(picked == [60])
        #expect(!open)
    }

    /// The confirm's words, and what its two buttons do to a change that is waiting: with the real
    /// view model, during the daily lock.
    @Test func changingTheWindowWhileLockedAsksChangeItAnyway() async throws {
        #expect(lockedNow == "Apps are locked right now")
        #expect(changeAnyway == "Change it anyway")
        let world = try SettingsWorld("2026-11-25", "09:00")
        try await world.deps.prefs.updateSettings { s in
            var changed = s
            changed.onboardingDone = true
            return changed
        }
        _ = try await world.deps.habits.addHabit(title: "Read", iconKey: "book", proofType: .manual, targetValue: 10, unit: "pages")
        let vm = world.settings()
        await world.await("the lock hold") { vm.lockHold.daily }
        vm.requestSetLockWindow(field: .lockFrom, picked: 10 * 60, from: 7 * 60, due: 21 * 60)
        #expect(vm.pendingLockChange?.message == SettingsCopy.lockFromWhileLocked)
        vm.cancelPendingLockChange()
        #expect(vm.pendingLockChange == nil)
        #expect(try await world.deps.prefs.currentSettings().lockFromMinute == 7 * 60)
        #expect(world.analytics.lockEvents.isEmpty)
        vm.requestSetLockWindow(field: .lockFrom, picked: 10 * 60, from: 7 * 60, due: 21 * 60)
        vm.confirmPendingLockChange()
        try await world.await("the save") { try await world.deps.prefs.currentSettings().lockFromMinute == 10 * 60 }
        #expect(world.analytics.lockEvents == [.string("lock_window")])
    }

    // Sign in with Google (#193) ---------------------------------------------------------------

    @Test func signedOutSettingsOffersSignInWithGoogleAndTappingItSignsIn() {
        var asked = 0
        let actions = SettingsActions(onSignIn: { asked += 1 })
        guard case .signIn(let title, let hint, _, let enabled, _) = row("settings_sign_in", SettingsFixtures.allSet) else {
            Issue.record("no sign-in row")
            return
        }
        #expect(enabled)
        #expect(title == "Sign in with Google")
        #expect(hint == "Optional. Your habits stay on this phone.")
        tap("settings_sign_in", SettingsFixtures.allSet, actions)
        #expect(asked == 1)
        #expect(notes(SettingsFixtures.allSet)["settings_sign_in_error"] == nil)
    }

    @Test func signedInOrStillRestoringTheRowIsGone() {
        var page = SettingsFixtures.signedIn
        #expect(row("settings_sign_in", page) == nil)
        #expect(row("settings_history", page) != nil)
        page.account = .restoring
        for tag in ["settings_sign_in", "settings_sign_in_apple", "settings_account", "settings_sign_out", "settings_delete"] {
            #expect(row(tag, page) == nil)
        }
        page.account = .signedOut
        #expect(row("settings_sign_in", page) != nil)
        for tag in ["settings_account", "settings_sign_out", "settings_delete"] { #expect(row(tag, page) == nil) }
    }

    @Test func aFailedSignInLeavesOneLineAndTheRowUsable() {
        var asked = 0
        let actions = SettingsActions(onSignIn: { asked += 1 })
        var page = SettingsFixtures.with { $0.signIn = .busy }
        guard case .signIn(let title, _, _, _, _) = row("settings_sign_in", page) else {
            Issue.record("no sign-in row")
            return
        }
        #expect(title == "Signing in…")
        tap("settings_sign_in", page, actions)
        // A second tap while the sheet is open does nothing.
        #expect(asked == 0)

        page.signIn = SignInUi.failed(cancelled: true)
        #expect(notes(page)["settings_sign_in_error"] == "Sign-in cancelled.")
        page.signIn = SignInUi.failed(cancelled: false, offline: true)
        #expect(notes(page)["settings_sign_in_error"] == "Couldn't sign in. Check your connection and try again.")
        page.signIn = SignInUi.failed(cancelled: false)
        #expect(notes(page)["settings_sign_in_error"] == "Couldn't sign in. Try again in a moment.")
        tap("settings_sign_in", page, actions)
        #expect(asked == 1)
    }

    @Test func theSettingsPageReadsTheAccountState() {
        let ui = SettingsUi()
        #expect(SettingsPage.of(s: ui, permissionsOff: 0, account: .signedOut).account == .signedOut)
        #expect(SettingsPage.of(s: ui, permissionsOff: 0, account: .signedIn(email: "a@b.c", displayName: nil)).account == .signedIn(email: "a@b.c", displayName: nil))
        #expect(SettingsPage.of(s: ui, permissionsOff: 0, account: .restoring).account == .restoring)
        #expect(SettingsPage.of(s: ui, permissionsOff: 0, account: .signedIn(email: "a@b.c", displayName: nil), signingOut: true).signingOut)
    }

    // Signed in, and sign out (#194) -----------------------------------------------------------

    /// Item 1: the account row shows the name with the email under it, and is not a button.
    @Test func signedInSettingsShowsTheAccountAndSignOut() {
        let page = SettingsFixtures.signedIn
        // The account row carries a title and a line and nothing to tap.
        guard case .account(let title, let line) = row("settings_account", page) else {
            Issue.record("no account row")
            return
        }
        #expect(title == "Sam Rivera")
        #expect(line == "sam.rivera@gmail.com")
        guard case .signOut(let signOut, let hint, _, let enabled) = row("settings_sign_out", page) else {
            Issue.record("no sign-out row")
            return
        }
        #expect(enabled)
        #expect(signOut == "Sign out")
        #expect(hint == "Your habits stay on this phone.")
        #expect(row("settings_sign_in", page) == nil)
    }

    /// Item 1: no display name shows the email alone; neither shows "Signed in".
    @Test func theAccountRowFallsBackToTheEmailThenSignedIn() {
        func account(_ email: String?, _ name: String?) -> (String, String?)? {
            guard case .account(let title, let line) = row("settings_account", SettingsFixtures.with { $0.account = .signedIn(email: email, displayName: name) }) else { return nil }
            return (title, line)
        }
        #expect(account("sam.rivera@gmail.com", nil)?.0 == "sam.rivera@gmail.com")
        #expect(account("sam.rivera@gmail.com", nil)?.1 == nil)
        #expect(account(nil, nil)?.0 == "Signed in")
        #expect(account(nil, nil)?.1 == nil)
        #expect(account(nil, "Sam Rivera")?.0 == "Sam Rivera")
        #expect(account(nil, "Sam Rivera")?.1 == nil)
    }

    /// Owner decision 2026-11-27: Sign out asks first; Cancel keeps the session, confirming signs out.
    @Test func signOutAsksFirstAndCancelKeepsTheUserSignedIn() {
        var signedOut = 0
        var asking = AccountAsking()
        asking.ask(.signOut, busy: false)
        #expect(asking.shown(busy: false) == .signOut)
        #expect(AccountCopy.signOutTitle == "Sign out?")
        #expect(AccountCopy.signOutBody == "Your habits, check-ins and progress stay on this phone.")
        asking.cancel()
        #expect(asking.shown(busy: false) == nil)
        // Cancel signs nothing out.
        #expect(signedOut == 0)

        asking.ask(.signOut, busy: false)
        asking.confirm(onSignOut: { signedOut += 1 }, onDelete: {})
        #expect(asking.shown(busy: false) == nil)
        #expect(signedOut == 1)
    }

    /// Item 2: while signing out the title reads "Signing out…" and a second tap does nothing.
    @Test func whileSigningOutASecondTapDoesNothing() {
        var signedOut = 0
        let page = SettingsFixtures.with({ $0.signingOut = true }, from: SettingsFixtures.signedIn)
        guard case .signOut(let title, _, let busy, let enabled) = row("settings_sign_out", page) else {
            Issue.record("no sign-out row")
            return
        }
        #expect(title == "Signing out…")
        #expect(busy)
        #expect(!enabled)
        var asking = AccountAsking()
        asking.ask(.signOut, busy: true)
        #expect(asking.shown(busy: true) == nil)
        asking.confirm(onSignOut: { signedOut += 1 }, onDelete: {})
        #expect(signedOut == 0)
    }

    @Test func theSignOutConfirmButtonsAreFullSize() {
        for (text, color) in [(AccountCopy.cancel, DaybreakColors.ink), (AccountCopy.signOut, DaybreakColors.purple)] {
            let size = settingsDrawnSize(DialogButton(text: text, color: color, onClick: {}))
            #expect(size.height >= 48, "\(text) is \(size.height)pt tall")
            #expect(size.width >= 48, "\(text) is \(size.width)pt wide")
        }
    }

    // Delete account (#195) --------------------------------------------------------------------

    /// Item 1: signed in, a third row "Delete account" with its hint, under Sign out.
    @Test func signedInSettingsOffersDeleteAccount() {
        let page = SettingsFixtures.signedIn
        guard case .deleteAccount(let title, let hint, _, let enabled) = row("settings_delete", page) else {
            Issue.record("no delete row")
            return
        }
        #expect(enabled)
        #expect(title == "Delete account")
        #expect(hint == "Erases your name and email from our server.")
        let tags = rows(page).map(\.tag)
        // Delete account sits under Sign out.
        #expect(tags.firstIndex(of: "settings_delete") == tags.firstIndex(of: "settings_sign_out").map { $0 + 1 })
        #expect(notes(page)["settings_delete_error"] == nil)
    }

    /// Item 2: the row asks first; Cancel does nothing, confirming deletes.
    @Test func deleteAccountAsksFirstAndCancelDoesNothing() {
        var deleted = 0
        var asking = AccountAsking()
        asking.ask(.delete, busy: false)
        #expect(asking.shown(busy: false) == .delete)
        #expect(AccountCopy.deleteTitle == "Delete your account?")
        #expect(AccountCopy.deleteBody == "This permanently deletes your KEPT account, your Google name and email, from our server. It can't be undone.")
        #expect(AccountCopy.deleteKeepBold + AccountCopy.deleteKeep == "Your habits, check-ins and progress stay on this phone. You can keep using KEPT signed out.")
        asking.cancel()
        #expect(asking.shown(busy: false) == nil)
        // Cancel deletes nothing.
        #expect(deleted == 0)

        asking.ask(.delete, busy: false)
        asking.confirm(onSignOut: {}, onDelete: { deleted += 1 })
        #expect(asking.shown(busy: false) == nil)
        #expect(deleted == 1)
    }

    /// Item 3: while the delete runs the row reads "Deleting account…", and it and Sign out ignore taps.
    @Test func whileDeletingNeitherRowTakesATap() {
        var deleted = 0
        var signedOut = 0
        let page = SettingsFixtures.with({ $0.delete = .busy }, from: SettingsFixtures.signedIn)
        guard case .deleteAccount(let title, _, _, let deleteEnabled) = row("settings_delete", page),
              case .signOut(_, _, _, let signOutEnabled) = row("settings_sign_out", page),
              case .signedIn(_, _, let busy)? = settingsBlocks(page: page, a: SettingsActions()).first(where: { if case .signedIn = $0 { true } else { false } }) else {
            Issue.record("no account group")
            return
        }
        #expect(title == "Deleting account…")
        #expect(!deleteEnabled)
        #expect(!signOutEnabled)
        #expect(busy)
        var asking = AccountAsking()
        asking.ask(.delete, busy: busy)
        #expect(asking.shown(busy: busy) == nil)
        asking.ask(.signOut, busy: busy)
        #expect(asking.shown(busy: busy) == nil)
        asking.confirm(onSignOut: { signedOut += 1 }, onDelete: { deleted += 1 })
        #expect(deleted == 0)
        #expect(signedOut == 0)
    }

    /// While signing out, Delete account ignores taps too.
    @Test func whileSigningOutDeleteDoesNothing() {
        let page = SettingsFixtures.with({ $0.signingOut = true }, from: SettingsFixtures.signedIn)
        guard case .deleteAccount(_, _, _, let enabled) = row("settings_delete", page) else {
            Issue.record("no delete row")
            return
        }
        #expect(!enabled)
        var asking = AccountAsking()
        asking.ask(.delete, busy: true)
        #expect(asking.shown(busy: true) == nil)
    }

    /// Item 5: a failed delete leaves one red line, still signed in, and the row can be tapped again.
    @Test func aFailedDeleteLeavesOneLineAndTheRowUsable() {
        var deleted = 0
        var page = SettingsFixtures.with({ $0.delete = DeleteUi.failed(true) }, from: SettingsFixtures.signedIn)
        #expect(notes(page)["settings_delete_error"] == "Couldn't delete your account. Check your connection and try again.")
        #expect(row("settings_account", page) != nil)
        guard case .deleteAccount(let title, _, _, let enabled) = row("settings_delete", page) else {
            Issue.record("no delete row")
            return
        }
        #expect(title == "Delete account")
        page.delete = DeleteUi.failed(false)
        #expect(notes(page)["settings_delete_error"] == "Couldn't delete your account. Try again in a moment.")
        #expect(enabled)
        var asking = AccountAsking()
        asking.ask(.delete, busy: false)
        asking.confirm(onSignOut: {}, onDelete: { deleted += 1 })
        #expect(deleted == 1)
    }

    /// Item 4: after a delete, Settings is signed out with the green line under the group.
    @Test func afterADeleteSettingsIsSignedOutWithTheDeletedLine() {
        let page = SettingsFixtures.deleted
        #expect(notes(page)["settings_deleted"] == "Your account was deleted. Your habits are still here.")
        #expect(row("settings_sign_in", page) != nil)
        #expect(row("settings_account", page) == nil)
        #expect(row("settings_delete", page) == nil)
    }

    @Test func theSettingsPageCarriesTheDeleteState() {
        let ui = SettingsUi()
        #expect(SettingsPage.of(s: ui, permissionsOff: 0).delete == .idle)
        #expect(SettingsPage.of(s: ui, permissionsOff: 0, account: .signedIn(email: "a@b.c", displayName: nil), delete: .busy).delete == .busy)
    }

    @Test func theDeleteConfirmButtonsAreFullSize() {
        for (text, color) in [(AccountCopy.cancel, DaybreakColors.ink), (AccountCopy.delete, DaybreakColors.danger)] {
            let size = settingsDrawnSize(DialogButton(text: text, color: color, onClick: {}))
            #expect(size.height >= 48, "\(text) is \(size.height)pt tall")
            #expect(size.width >= 48, "\(text) is \(size.width)pt wide")
        }
    }

    // Sign in with Apple (iPhone only) ---------------------------------------------------------

    /// Signed out, Apple's row sits above Google's and runs its own sign-in.
    @Test func signedOutSettingsOffersSignInWithAppleAboveGoogle() {
        var apple = 0
        var google = 0
        let actions = SettingsActions(onSignIn: { google += 1 }, onSignInWithApple: { apple += 1 })
        let page = SettingsFixtures.allSet
        let tags = rows(page).map(\.tag)
        #expect(tags.firstIndex(of: "settings_sign_in_apple").map { $0 + 1 } == tags.firstIndex(of: "settings_sign_in"))
        guard case .appleSignIn(let title, let enabled, _) = row("settings_sign_in_apple", page) else {
            Issue.record("no Apple row")
            return
        }
        #expect(title == "Sign in with Apple")
        #expect(enabled)
        tap("settings_sign_in_apple", page, actions)
        #expect(apple == 1)
        #expect(google == 0)
    }

    /// While either sheet is open neither row takes a tap, and only the tapped one reads "Signing in…".
    @Test func whileASignInRunsBothRowsWaitAndTheTappedOneSaysSo() {
        var taps = 0
        let actions = SettingsActions(onSignIn: { taps += 1 }, onSignInWithApple: { taps += 1 })
        func titles(_ page: SettingsPage) -> [String] {
            rows(page).compactMap { row in
                switch row {
                case .appleSignIn(let title, _, _), .signIn(let title, _, _, _, _): title
                default: nil
                }
            }
        }
        let appleBusy = SettingsFixtures.with {
            $0.signIn = .busy
            $0.signingInWithApple = true
        }
        #expect(titles(appleBusy) == ["Signing in…", "Sign in with Google"])
        let googleBusy = SettingsFixtures.with { $0.signIn = .busy }
        #expect(titles(googleBusy) == ["Sign in with Apple", "Signing in…"])
        for page in [appleBusy, googleBusy] {
            tap("settings_sign_in_apple", page, actions)
            tap("settings_sign_in", page, actions)
        }
        #expect(taps == 0)
    }
}
