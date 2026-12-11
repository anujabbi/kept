// Port of feature/settings/SettingsScreen.kt.

import CoreText
import KeptAccount
import KeptCore
import KeptData
import KeptUI
import SwiftUI

private typealias D = DaybreakColors

/// Everything the Settings tab shows, read from the real stores (`A7-Settings`).
public struct SettingsPage: Equatable, Sendable {
    public var habits: Int
    /// Active weekly goals (issue #165).
    public var weeklyGoals: Int
    public var lockFromMinute: Int
    public var dueMinute: Int
    public var exceptions: Int
    public var breakMinutes: Int
    /// Permissions on the Permissions page that are not granted.
    public var permissionsOff: Int
    public var reminders: Bool
    public var analytics: Bool
    public var bestStreak: Int
    public var form: SprigForm
    public var wilted: Bool
    /// Night lockdown (issue #164): off, 11:00 pm to 7:00 am, until changed.
    public var night: NightSetting
    /// Signed out shows the sign-in rows (#193); signed in, the account, Sign out (#194) and Delete
    /// account (#195); while a stored session loads (`AccountState.restoring`), neither.
    public var account: AccountState
    /// The sign-in rows' state and their error line.
    public var signIn: SignInUi
    /// True while a sign out runs: the row reads "Signing out…" and ignores taps (#194).
    public var signingOut: Bool
    /// Delete account (#195): busy, or the red or green line under the Account group.
    public var delete: DeleteUi
    /// iPhone only: the busy sign-in is Apple's, so "Signing in…" shows on its row, not Google's.
    public var signingInWithApple: Bool

    public init(
        habits: Int = 0,
        weeklyGoals: Int = 0,
        lockFromMinute: Int = 7 * 60,
        dueMinute: Int = 21 * 60,
        exceptions: Int = 0,
        breakMinutes: Int = 30,
        permissionsOff: Int = 0,
        reminders: Bool = true,
        analytics: Bool = true,
        bestStreak: Int = 0,
        form: SprigForm = .sprig,
        wilted: Bool = false,
        night: NightSetting = NightSetting(),
        account: AccountState = .signedOut,
        signIn: SignInUi = .idle,
        signingOut: Bool = false,
        delete: DeleteUi = .idle,
        signingInWithApple: Bool = false
    ) {
        self.habits = habits
        self.weeklyGoals = weeklyGoals
        self.lockFromMinute = lockFromMinute
        self.dueMinute = dueMinute
        self.exceptions = exceptions
        self.breakMinutes = breakMinutes
        self.permissionsOff = permissionsOff
        self.reminders = reminders
        self.analytics = analytics
        self.bestStreak = bestStreak
        self.form = form
        self.wilted = wilted
        self.night = night
        self.account = account
        self.signIn = signIn
        self.signingOut = signingOut
        self.delete = delete
        self.signingInWithApple = signingInWithApple
    }

    public static func of(
        s: SettingsUi,
        permissionsOff: Int,
        weeklyGoals: Int = 0,
        account: AccountState = .signedOut,
        signIn: SignInUi = .idle,
        signingOut: Bool = false,
        delete: DeleteUi = .idle,
        signingInWithApple: Bool = false
    ) -> SettingsPage {
        SettingsPage(
            habits: s.habits.count,
            weeklyGoals: weeklyGoals,
            lockFromMinute: s.settings.lockFromMinute,
            dueMinute: s.settings.dueMinute,
            exceptions: s.exceptions.count,
            breakMinutes: s.settings.breakDurationMin,
            permissionsOff: permissionsOff,
            reminders: s.settings.remindersEnabled,
            analytics: s.settings.analyticsEnabled,
            bestStreak: s.sprig.bestStreak,
            form: s.sprig.form,
            wilted: s.sprig.wilted,
            night: NightSetting(enabled: s.settings.nightLockEnabled, fromMinute: s.settings.nightFromMinute, untilMinute: s.settings.nightUntilMinute),
            account: account,
            signIn: signIn,
            signingOut: signingOut,
            delete: delete,
            signingInWithApple: signingInWithApple
        )
    }
}

/// What a row on the Settings tab does when tapped or switched.
public struct SettingsActions {
    /// Your promises (#236): every daily habit and weekly goal.
    public var onOpenPromises: () -> Void
    public var onEditLockFrom: () -> Void
    public var onEditGiveUp: () -> Void
    public var onOpenExceptions: () -> Void
    public var onEditBreak: () -> Void
    public var onOpenPermissions: () -> Void
    public var onNightLock: (Bool) -> Void
    public var onEditNightStart: () -> Void
    public var onEditNightEnd: () -> Void
    public var onReminders: (Bool) -> Void
    public var onAnalytics: (Bool) -> Void
    public var onOpenHistory: () -> Void
    /// "Rate KEPT" (#270): KEPT's App Store listing.
    public var onRate: () -> Void
    public var onSignIn: () -> Void
    /// Runs the sign out, once the user has confirmed it (#194).
    public var onSignOut: () -> Void
    /// Runs the account delete, once the user has confirmed it (#195).
    public var onDeleteAccount: () -> Void
    /// iPhone only: runs Sign in with Apple.
    public var onSignInWithApple: () -> Void

    public init(
        onOpenPromises: @escaping () -> Void = {},
        onEditLockFrom: @escaping () -> Void = {},
        onEditGiveUp: @escaping () -> Void = {},
        onOpenExceptions: @escaping () -> Void = {},
        onEditBreak: @escaping () -> Void = {},
        onOpenPermissions: @escaping () -> Void = {},
        onNightLock: @escaping (Bool) -> Void = { _ in },
        onEditNightStart: @escaping () -> Void = {},
        onEditNightEnd: @escaping () -> Void = {},
        onReminders: @escaping (Bool) -> Void = { _ in },
        onAnalytics: @escaping (Bool) -> Void = { _ in },
        onOpenHistory: @escaping () -> Void = {},
        onRate: @escaping () -> Void = {},
        onSignIn: @escaping () -> Void = {},
        onSignOut: @escaping () -> Void = {},
        onDeleteAccount: @escaping () -> Void = {},
        onSignInWithApple: @escaping () -> Void = {}
    ) {
        self.onOpenPromises = onOpenPromises
        self.onEditLockFrom = onEditLockFrom
        self.onEditGiveUp = onEditGiveUp
        self.onOpenExceptions = onOpenExceptions
        self.onEditBreak = onEditBreak
        self.onOpenPermissions = onOpenPermissions
        self.onNightLock = onNightLock
        self.onEditNightStart = onEditNightStart
        self.onEditNightEnd = onEditNightEnd
        self.onReminders = onReminders
        self.onAnalytics = onAnalytics
        self.onOpenHistory = onOpenHistory
        self.onRate = onRate
        self.onSignIn = onSignIn
        self.onSignOut = onSignOut
        self.onDeleteAccount = onDeleteAccount
        self.onSignInWithApple = onSignInWithApple
    }
}

private enum Editor {
    case lockFrom, giveUp, `break`, nightStart, nightStartCustom, nightEnd
}

/// The Settings tab. The tab bar is the shell's; this fills the space above it.
public struct SettingsScreen: View {
    private let onOpenExceptions: () -> Void
    private let onOpenPromises: () -> Void
    private let onOpenPermissions: () -> Void
    private let onOpenHistory: () -> Void
    private let appStoreId: String?
    @State private var vm: SettingsViewModel
    @State private var goalsVm: WeeklyGoalsViewModel
    @State private var perms = PermissionStates()
    @State private var editor: Editor?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    public init(
        deps: Dependencies,
        onOpenExceptions: @escaping () -> Void,
        onOpenPromises: @escaping () -> Void,
        onOpenPermissions: @escaping () -> Void,
        onOpenHistory: @escaping () -> Void
    ) {
        self.onOpenExceptions = onOpenExceptions
        self.onOpenPromises = onOpenPromises
        self.onOpenPermissions = onOpenPermissions
        self.onOpenHistory = onOpenHistory
        appStoreId = deps.appStoreId
        _vm = State(initialValue: SettingsViewModel(deps: deps))
        _goalsVm = State(initialValue: WeeklyGoalsViewModel(deps: deps))
    }

    public var body: some View {
        let page = SettingsPage.of(
            s: vm.state, permissionsOff: perms.off, weeklyGoals: goalsVm.state.goals.count, account: vm.account, signIn: vm.signInState,
            signingOut: vm.signingOut, delete: vm.delete, signingInWithApple: vm.signingInWithApple
        )
        SettingsContent(
            page: page,
            actions: SettingsActions(
                onOpenPromises: onOpenPromises,
                onEditLockFrom: { editor = .lockFrom },
                onEditGiveUp: { editor = .giveUp },
                onOpenExceptions: onOpenExceptions,
                onEditBreak: { editor = .break },
                onOpenPermissions: onOpenPermissions,
                onNightLock: { vm.requestNightEdit(NightEdit.switch(current: page.night, on: $0)) },
                onEditNightStart: { editor = .nightStart },
                onEditNightEnd: { editor = .nightEnd },
                onReminders: { vm.setReminders($0) },
                onAnalytics: { vm.setAnalyticsEnabled($0) },
                onOpenHistory: onOpenHistory,
                onRate: { openAppStoreListing() },
                onSignIn: { vm.signIn() },
                onSignOut: { vm.signOut() },
                onDeleteAccount: { vm.deleteAccount() },
                onSignInWithApple: { vm.signInWithApple() }
            )
        )
        .task { await vm.run() }
        .task { await goalsVm.run() }
        // Re-read when the tab appears and whenever the app returns to the front.
        .task(id: scenePhase) {
            if scenePhase == .active { await perms.refresh(perms: vm.permissions, kinds: PermissionKind.allCases) }
        }
        // "Your account was deleted." stays only until the user leaves the Settings tab (#195, item 4).
        .onDisappear { vm.clearDeleted() }
        // One dialog at a time: Set in an editor closes it and may raise the lock-change confirm in
        // the same step, so both are shown from here.
        .keptDialog(isPresented: vm.pendingLockChange != nil || editor != nil) {
            if let pending = vm.pendingLockChange {
                LockChangeConfirm(message: pending.message, onConfirm: vm.confirmPendingLockChange, onCancel: vm.cancelPendingLockChange)
            } else {
                editorDialog(page)
            }
        }
    }

    /// "Rate KEPT" (#270): KEPT's listing in the App Store app, on the page that writes a review.
    /// A build with no App Store id does nothing; never a crash.
    private func openAppStoreListing() {
        guard let url = AppStoreListing.reviewUri(appStoreId).flatMap(URL.init(string:)) else { return }
        openURL(url)
    }

    @ViewBuilder
    private func editorDialog(_ page: SettingsPage) -> some View {
        let dismiss = { editor = nil }
        switch editor {
        case .lockFrom:
            TimeEditor(title: SettingsCopy.lockFrom, minute: page.lockFromMinute, onDismiss: dismiss) {
                vm.requestSetLockWindow(field: .lockFrom, picked: $0, from: page.lockFromMinute, due: page.dueMinute)
            }
        case .giveUp:
            TimeEditor(title: SettingsCopy.giveUp, minute: page.dueMinute, onDismiss: dismiss) {
                vm.requestSetLockWindow(field: .giveUp, picked: $0, from: page.lockFromMinute, due: page.dueMinute)
            }
        case .break:
            BreakLengthEditor(current: page.breakMinutes, onDismiss: dismiss) { vm.setBreakDuration($0) }
        case .nightStart:
            NightStartEditor(current: page.night, onDismiss: dismiss, onCustom: { editor = .nightStartCustom }) {
                vm.requestNightEdit(NightEdit.start(current: page.night, picked: $0))
            }
        case .nightStartCustom:
            TimeEditor(
                title: SettingsCopy.nightStart, minute: page.night.fromMinute, onDismiss: dismiss,
                error: { NightWindow.error(from: $0, until: page.night.untilMinute) }
            ) { vm.requestNightEdit(NightEdit.start(current: page.night, picked: $0)) }
        case .nightEnd:
            TimeEditor(
                title: SettingsCopy.nightEnd, minute: page.night.untilMinute, onDismiss: dismiss,
                error: { NightWindow.error(from: page.night.fromMinute, until: $0) }
            ) { vm.requestNightEdit(NightEdit.end(current: page.night, picked: $0)) }
        case nil:
            EmptyView()
        }
    }
}

// MARK: - What the tab shows, as data

/// One row of the Settings tab: what it shows and what a tap does. The tab is drawn from these,
/// so what a row reads can be checked without drawing it.
enum SettingsRow {
    /// A nil `value` is a title, a hint and a chevron ("Rate KEPT", #270).
    case value(tag: String, title: String, value: RowValue?, hint: String? = nil, onClick: () -> Void)
    case toggle(tag: String, title: String, hint: String, checked: Bool, onCheckedChange: (Bool) -> Void)
    /// iPhone only: "Sign in with Apple", above Google's row.
    case appleSignIn(title: String, enabled: Bool, onClick: () -> Void)
    /// "Sign in with Google" (#193).
    case signIn(title: String, hint: String, busy: Bool, enabled: Bool, onClick: () -> Void)
    /// The signed-in account (#194): not a button.
    case account(title: String, line: String?)
    case signOut(title: String, hint: String, busy: Bool, enabled: Bool)
    case deleteAccount(title: String, hint: String, busy: Bool, enabled: Bool)

    var tag: String {
        switch self {
        case .value(let tag, _, _, _, _), .toggle(let tag, _, _, _, _): tag
        case .appleSignIn: "settings_sign_in_apple"
        case .signIn: "settings_sign_in"
        case .account: "settings_account"
        case .signOut: "settings_sign_out"
        case .deleteAccount: "settings_delete"
        }
    }
}

/// A piece of the Settings tab between the sky and the privacy line: a group of rows under its
/// title, or the one short line an account action leaves under the Account group.
enum SettingsBlock {
    case group(title: String?, rows: [SettingsRow])
    /// The Account group signed in (#194): its Sign out and Delete account rows ask before they act.
    case signedIn(title: String, rows: [SettingsRow], busy: Bool)
    case note(message: String, color: Color, tag: String)

    var rows: [SettingsRow] {
        switch self {
        case .group(_, let rows), .signedIn(_, let rows, _): rows
        case .note: []
        }
    }
}

/// The tab's groups, top to bottom (`A7`): "Your promise", "Lock", "Night lockdown", "Reminders
/// and privacy", "Account", History and "Rate KEPT".
func settingsBlocks(page: SettingsPage, a: SettingsActions) -> [SettingsBlock] {
    var blocks: [SettingsBlock] = [
        .group(title: SettingsCopy.groupPromise, rows: [
            .value(
                tag: "settings_promises", title: PromiseListCopy.title,
                value: RowValue(text: PromiseListCopy.rowValue(daily: page.habits, weekly: page.weeklyGoals)),
                hint: PromiseListCopy.rowHint(daily: page.habits, weekly: page.weeklyGoals), onClick: a.onOpenPromises
            ),
            .value(tag: "settings_lock_from", title: SettingsCopy.lockFrom, value: RowValue(text: SettingsCopy.time(page.lockFromMinute)), onClick: a.onEditLockFrom),
            .value(tag: "settings_give_up", title: SettingsCopy.giveUp, value: RowValue(text: SettingsCopy.time(page.dueMinute)), hint: SettingsCopy.giveUpHint, onClick: a.onEditGiveUp),
        ]),
    ]
    let ok = page.permissionsOff == 0
    blocks.append(.group(title: SettingsCopy.groupLock, rows: [
        .value(
            tag: "settings_exceptions_row", title: SettingsCopy.exceptions, value: RowValue(text: SettingsCopy.exceptions(page.exceptions)),
            hint: SettingsCopy.exceptionsHint, onClick: a.onOpenExceptions
        ),
        .value(tag: "settings_break", title: SettingsCopy.breakLength, value: RowValue(text: SettingsCopy.minutes(page.breakMinutes)), onClick: a.onEditBreak),
        .value(
            tag: "settings_permissions_row", title: SettingsCopy.permissions,
            value: RowValue(text: SettingsCopy.permissions(page.permissionsOff), color: ok ? D.green : D.danger, dot: ok ? D.greenBright : D.danger),
            onClick: a.onOpenPermissions
        ),
    ]))
    var night: [SettingsRow] = [
        .toggle(tag: "night_toggle", title: SettingsCopy.night, hint: SettingsCopy.nightHint, checked: page.night.enabled, onCheckedChange: a.onNightLock),
    ]
    // The two ends of the window only mean something while night lockdown is on.
    if page.night.enabled {
        night.append(.value(tag: "settings_night_start", title: SettingsCopy.nightStart, value: RowValue(text: SettingsCopy.nightTime(page.night.fromMinute)), onClick: a.onEditNightStart))
        night.append(.value(tag: "settings_night_end", title: SettingsCopy.nightEnd, value: RowValue(text: SettingsCopy.nightTime(page.night.untilMinute)), onClick: a.onEditNightEnd))
    }
    blocks.append(.group(title: SettingsCopy.groupNight, rows: night))
    blocks.append(.group(title: SettingsCopy.groupReminders, rows: [
        .toggle(tag: "reminders_toggle", title: SettingsCopy.reminders, hint: SettingsCopy.remindersHint, checked: page.reminders, onCheckedChange: a.onReminders),
        .toggle(tag: "analytics_toggle", title: SettingsCopy.analytics, hint: SettingsCopy.analyticsHint, checked: page.analytics, onCheckedChange: a.onAnalytics),
    ]))
    switch page.account {
    case .signedIn(let email, let displayName):
        let deleting = page.delete == .busy
        let busy = page.signingOut || deleting
        blocks.append(.signedIn(title: AccountCopy.group, rows: [
            .account(title: AccountCopy.accountTitle(name: displayName, email: email), line: AccountCopy.accountLine(name: displayName, email: email)),
            .signOut(title: page.signingOut ? AccountCopy.signingOut : AccountCopy.signOut, hint: AccountCopy.signOutHint, busy: page.signingOut, enabled: !busy),
            .deleteAccount(title: deleting ? AccountCopy.deleting : AccountCopy.delete, hint: AccountCopy.deleteHint, busy: deleting, enabled: !busy),
        ], busy: busy))
        if case .error(let message) = page.delete { blocks.append(.note(message: message, color: D.danger, tag: "settings_delete_error")) }
    case .signedOut:
        // While either sheet is open both rows ignore taps; the one that was tapped says so.
        let busy = page.signIn == .busy
        let apple = busy && page.signingInWithApple
        let google = busy && !page.signingInWithApple
        blocks.append(.group(title: AccountCopy.group, rows: [
            .appleSignIn(title: apple ? AccountCopy.signingIn : IPhoneCopy.signInWithApple, enabled: !busy, onClick: a.onSignInWithApple),
            .signIn(title: google ? AccountCopy.signingIn : AccountCopy.signIn, hint: AccountCopy.rowHint, busy: google, enabled: !busy, onClick: a.onSignIn),
        ]))
        if case .error(let message) = page.signIn {
            blocks.append(.note(message: message, color: D.danger, tag: "settings_sign_in_error"))
        } else if page.delete == .deleted {
            blocks.append(.note(message: AccountCopy.deleted, color: D.green, tag: "settings_deleted"))
        }
    case .restoring:
        break
    }
    blocks.append(.group(title: nil, rows: [
        .value(tag: "settings_history", title: SettingsCopy.history, value: RowValue(text: SettingsCopy.bestStreak(page.bestStreak)), onClick: a.onOpenHistory),
    ]))
    blocks.append(.group(title: nil, rows: [
        .value(tag: "settings_rate", title: SettingsCopy.rate, value: nil, hint: SettingsCopy.rateHint, onClick: a.onRate),
    ]))
    return blocks
}

// MARK: - The tab

/// The Settings tab in Daybreak (`A7-Settings`), without the view model so tests can render it:
/// a lilac sky with "Settings" and a small Sprig over the hill, then "Your promise", "Lock" and
/// "Reminders and privacy", the History row, "Rate KEPT" and the privacy line. The whole page scrolls; the
/// tab bar is outside it.
///
/// On iPhone the page stays clear of the status bar: a band of the sky's colour sits behind the
/// clock and the page scrolls under its lower edge, not under the clock (DECISIONS-IOS.md).
struct SettingsContent: View {
    let page: SettingsPage
    let actions: SettingsActions
    @Environment(\.windowInsets) private var insets
    @Environment(\.keptFontScale) private var fontScale

    var body: some View {
        GeometryReader { geometry in
            let width = Double(geometry.size.width)
            let screen = Int(width)
            let titleWidth = Double(SettingsSky.titleWidthDp(screen))
            let style = fitLongestWord(text: SettingsCopy.title, style: DaybreakType.headline, width: titleWidth, fontScale: fontScale)
            // The title's height; a taller title (large font) moves the hill down.
            let textBottom = SettingsSky.textTopDp + Int(Self.oneLineHeight(style, fontScale: fontScale).rounded(.up))
            let crest = SettingsSky.crestDp(textBottom)
            let skyHeight = Double(crest) + Hill.rise
            VStack(alignment: .leading, spacing: 0) {
                Sky.lilac.frame(height: insets.statusBars)
                KeptScroll {
                    VStack(alignment: .leading, spacing: 0) {
                        SkyScaffold(sky: Sky.lilac, skyHeight: skyHeight, skyContent: {
                            SprigView(form: page.form, pose: .idle, wilted: page.wilted)
                                .frame(width: Double(SettingsSky.sprigDp), height: Double(SettingsSky.sprigDp))
                                .accessibilityIdentifier("settings_sprig")
                                .frame(maxWidth: .infinity, alignment: .topTrailing)
                                .padding(.trailing, Double(SettingsSky.sprigEndDp))
                                .offset(y: Double(SettingsSky.sprigTopDp(crestDp: crest, screenDp: screen)))
                            KeptText(SettingsCopy.title, style: style, color: D.ink)
                                .accessibilityAddTraits(.isHeader)
                                .accessibilityIdentifier("settings_title")
                                .frame(width: titleWidth, alignment: .leading)
                                .padding(.top, Double(SettingsSky.textTopDp))
                                .padding(.leading, Double(SettingsSky.textSideDp))
                        })
                        .frame(height: skyHeight)
                        Groups(page: page, a: actions, width: width - 40)
                    }
                }
                .accessibilityIdentifier("settings_page")
            }
            .background(D.cream)
        }
        .accessibilityIdentifier("settings_screen")
    }

    /// How tall a one-line text in `style` is: the font's ascent, descent and leading, which is
    /// the box `KeptText` gives one line. "Settings" is one word, so it never wraps.
    static func oneLineHeight(_ style: KeptTextStyle, fontScale: Double) -> Double {
        let font = style.ctFont(fontScale: fontScale)
        return Double(CTFontGetAscent(font) + CTFontGetDescent(font) + CTFontGetLeading(font))
    }
}

/// `A7`: groups 22pt apart, 20pt sides; the first group starts 6pt under the sky's edge.
private struct Groups: View {
    let page: SettingsPage
    let a: SettingsActions
    /// The width of a group's card.
    let width: Double

    var body: some View {
        // The scaffold's sky ends 4pt under the design's (the hill's seam overlap), so 2pt are
        // left of the design's 6.
        VStack(alignment: .leading, spacing: 22) {
            let blocks = settingsBlocks(page: page, a: a)
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case .group(let title, let rows):
                    RowGroup(title: title) { RowsView(rows: rows, width: width) }
                case .signedIn(let title, let rows, let busy):
                    SignedInGroup(title: title, rows: rows, busy: busy, width: width, onSignOut: a.onSignOut, onDelete: a.onDeleteAccount)
                case .note(let message, let color, let tag):
                    GroupNote(message: message, color: color, tag: tag)
                }
            }
            KeptText(SettingsCopy.privacy, style: DaybreakType.caption.copy(lineHeight: 13 * 1.4), color: D.muted)
                .padding(.horizontal, 4)
                .accessibilityIdentifier("settings_privacy")
        }
        .padding(EdgeInsets(top: 2, leading: 20, bottom: 28, trailing: 20))
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A group's rows, each drawn from its `SettingsRow`. `onAsk` is what Sign out and Delete account
/// do when tapped: they ask first.
private struct RowsView: View {
    let rows: [SettingsRow]
    let width: Double
    var onAsk: (AccountAsk) -> Void = { _ in }

    var body: some View {
        ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
            let first = index == 0
            switch row {
            case .value(let tag, let title, let value, let hint, let onClick):
                ValueRow(title: title, value: value, onClick: onClick, hint: hint, first: first, tag: tag)
            case .toggle(let tag, let title, let hint, let checked, let onCheckedChange):
                SwitchRow(title: title, hint: hint, checked: checked, onCheckedChange: onCheckedChange, first: first, tag: tag)
            case .appleSignIn(let title, let enabled, let onClick):
                AppleSignInRow(title: title, enabled: enabled, onSignIn: onClick)
            case .signIn(let title, let hint, let busy, let enabled, let onClick):
                SignInRow(title: title, hint: hint, busy: busy, enabled: enabled, first: first, onSignIn: onClick)
            case .account(let title, let line):
                AccountRow(title: title, line: line, width: width)
            case .signOut(let title, let hint, let busy, let enabled):
                ActionRow(title: title, hint: hint, color: busy ? D.muted : D.purple, enabled: enabled, tag: "settings_sign_out") { onAsk(.signOut) }
            case .deleteAccount(let title, let hint, let busy, let enabled):
                ActionRow(title: title, hint: hint, color: busy ? D.muted : D.danger, enabled: enabled, tag: "settings_delete") { onAsk(.delete) }
            }
        }
    }
}

/// One short line under the Account group (#193, #195): an error in red, or "deleted" in green.
private struct GroupNote: View {
    let message: String
    let color: Color
    let tag: String

    var body: some View {
        KeptText(message, style: DaybreakType.bodySmall, color: color)
            .padding(.horizontal, 4)
            .offset(y: -12)
            .accessibilityIdentifier(tag)
    }
}

/// "Sign in with Google" (#193): the row's shape (`A7`, 56pt, 16pt sides) with Google's G in
/// front, the title, the hint under it and the chevron. While its sheet is open the title reads
/// "Signing in…"; while either sheet is open a tap does nothing.
private struct SignInRow: View {
    let title: String
    let hint: String
    let busy: Bool
    let enabled: Bool
    let first: Bool
    let onSignIn: () -> Void

    var body: some View {
        Button(action: onSignIn) {
            HStack(alignment: .center, spacing: 12) {
                Icon(GoogleMark).frame(width: 20, height: 20)
                VStack(alignment: .leading, spacing: 0) {
                    KeptText(title, style: DaybreakType.rowTitle, color: busy ? D.muted : D.ink).accessibilityIdentifier("settings_sign_in_title")
                    KeptText(hint, style: DaybreakType.caption, color: D.muted).accessibilityIdentifier("settings_sign_in_hint")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Icon(DaybreakIcons.Chevron, tint: D.faint).frame(width: 18, height: 18)
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .ruleAbove(!first)
        }
        .buttonStyle(PressTint(shape: Rectangle()))
        .disabled(!enabled)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("settings_sign_in")
    }
}

/// iPhone only. "Sign in with Apple", in Apple's black style: the sign-in row's shape on black,
/// Apple's mark and the title in white, above Google's row. Its title reads "Signing in…" while
/// its sheet is open.
private struct AppleSignInRow: View {
    let title: String
    let enabled: Bool
    let onSignIn: () -> Void

    var body: some View {
        Button(action: onSignIn) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "apple.logo")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(Color.white)
                    .frame(width: 20, height: 20)
                    .accessibilityHidden(true)
                KeptText(title, style: DaybreakType.rowTitle, color: .white)
                    .accessibilityIdentifier("settings_sign_in_apple_title")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Icon(DaybreakIcons.Chevron, tint: Color.white.opacity(0.6)).frame(width: 18, height: 18)
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .background(Color.black)
        }
        .buttonStyle(PressTint(shape: Rectangle(), color: .white))
        .disabled(!enabled)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("settings_sign_in_apple")
    }
}

/// The Account group signed in (#194): who is signed in, then Sign out and Delete account (#195),
/// each of which asks first. While either runs, both rows ignore taps.
private struct SignedInGroup: View {
    let title: String
    let rows: [SettingsRow]
    /// A sign out or a delete is running.
    let busy: Bool
    let width: Double
    let onSignOut: () -> Void
    let onDelete: () -> Void
    @State private var asking = AccountAsking()

    var body: some View {
        RowGroup(title: title) {
            RowsView(rows: rows, width: width) { asking.ask($0, busy: busy) }
        }
        .keptDialog(isPresented: asking.shown(busy: busy) != nil) {
            switch asking.shown(busy: busy) {
            case .signOut:
                SignOutConfirm(onConfirm: { asking.confirm(onSignOut: onSignOut, onDelete: onDelete) }, onCancel: { asking.cancel() })
            case .delete:
                DeleteAccountConfirm(onConfirm: { asking.confirm(onSignOut: onSignOut, onDelete: onDelete) }, onCancel: { asking.cancel() })
            case nil:
                EmptyView()
            }
        }
    }
}

enum AccountAsk {
    case signOut, delete
}

/// Which of the Account group's two questions is open, if either.
struct AccountAsking {
    private(set) var asking: AccountAsk?

    /// A tap on Sign out or Delete account: it asks, unless one of the two is already running.
    mutating func ask(_ what: AccountAsk, busy: Bool) {
        if !busy { asking = what }
    }

    /// The question on screen: none while a sign out or a delete runs.
    func shown(busy: Bool) -> AccountAsk? { busy ? nil : asking }

    /// The red or purple button: the question goes, then the action runs.
    mutating func confirm(onSignOut: () -> Void, onDelete: () -> Void) {
        guard let what = asking else { return }
        asking = nil
        switch what {
        case .signOut: onSignOut()
        case .delete: onDelete()
        }
    }

    /// Cancel, or a tap outside: nothing happens.
    mutating func cancel() { asking = nil }
}

/// The signed-in account (#194): Google's G, the name with the email under it (or the email alone,
/// or "Signed in"). Not a button. Both lines wrap rather than cut off; when they do, the G stays
/// level with the first line instead of the row's middle.
private struct AccountRow: View {
    let title: String
    let line: String?
    /// The row's width, from which the room for its text follows.
    let width: Double
    @Environment(\.keptFontScale) private var fontScale

    var body: some View {
        // 16pt sides, the 20pt mark and 12pt between it and the text.
        let room = width - 32 - 20 - 12
        let wraps = DaybreakType.rowTitle.width(text: title, fontScale: fontScale) > room
            || (line.map { DaybreakType.caption.width(text: $0, fontScale: fontScale) > room } ?? false)
        let markTop = max((DaybreakType.rowTitle.scaledLineHeight(fontScale: fontScale) - 20) / 2, 0)
        HStack(alignment: wraps ? .top : .center, spacing: 12) {
            Icon(GoogleMark).frame(width: 20, height: 20).padding(.top, wraps ? markTop : 0)
            VStack(alignment: .leading, spacing: 0) {
                KeptText(title, style: DaybreakType.rowTitle, color: D.ink).accessibilityIdentifier("settings_account_title")
                if let line {
                    KeptText(line, style: DaybreakType.caption, color: D.muted).accessibilityIdentifier("settings_account_email")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("settings_account")
    }
}

/// "Sign out" (#194) and "Delete account" (#195): an action title in `color` (purple, red, or
/// muted while it runs), the hint under it, no chevron. A row that is not `enabled` ignores taps.
private struct ActionRow: View {
    let title: String
    let hint: String
    let color: Color
    let enabled: Bool
    let tag: String
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            VStack(alignment: .leading, spacing: 0) {
                KeptText(title, style: DaybreakType.rowTitle, color: color).accessibilityIdentifier("\(tag)_title")
                KeptText(hint, style: DaybreakType.caption, color: D.muted).accessibilityIdentifier("\(tag)_hint")
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .ruleAbove(true)
        }
        .buttonStyle(PressTint(shape: Rectangle()))
        .disabled(!enabled)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(tag)
    }
}

// MARK: - Dialogs

/// "Delete your account?" (#195): the settings confirm's cream card, like `SignOutConfirm` and
/// `DeleteGoalConfirm`. What goes, then what stays, its first sentence in bold so it is not
/// missed. The delete is red; Cancel or a tap outside does nothing.
struct DeleteAccountConfirm: View {
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        KeptAlertDialog(onDismissRequest: onCancel, title: AccountCopy.deleteTitle, text: {
            VStack(alignment: .leading, spacing: 12) {
                KeptText(AccountCopy.deleteBody, style: DaybreakType.body, color: D.muted).accessibilityIdentifier("delete_account_body")
                KeptText(
                    AnnotatedString([
                        AnnotatedString.Span(AccountCopy.deleteKeepBold, fontWeight: .bold, color: D.ink),
                        AnnotatedString.Span(AccountCopy.deleteKeep),
                    ]),
                    style: DaybreakType.body, color: D.muted
                )
                .accessibilityIdentifier("delete_account_keep")
            }
        }, buttons: {
            DialogButton(text: AccountCopy.cancel, color: D.ink, tag: "delete_account_cancel", onClick: onCancel)
            DialogButton(text: AccountCopy.delete, color: D.danger, tag: "delete_account_confirm", onClick: onConfirm)
        })
    }
}

/// "Sign out?" (owner decision 2026-11-27): the settings confirm's cream card. Nothing is lost, so
/// "Sign out" is purple, not the red of a costly change; Cancel keeps the user signed in.
struct SignOutConfirm: View {
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        KeptAlertDialog(onDismissRequest: onCancel, title: AccountCopy.signOutTitle, text: {
            KeptText(AccountCopy.signOutBody, style: DaybreakType.body, color: D.muted)
        }, buttons: {
            DialogButton(text: AccountCopy.cancel, color: D.ink, tag: "sign_out_cancel", onClick: onCancel)
            DialogButton(text: AccountCopy.signOut, color: D.purple, tag: "sign_out_confirm", onClick: onConfirm)
        })
    }
}

/// What a time editor holds: the time picked so far and what is wrong with it, if anything.
struct TimePick {
    var minute: Int
    let error: (Int) -> String?

    var problem: String? { error(minute) }

    /// "Set" is off until the pick may be saved.
    var canSet: Bool { problem == nil }

    /// "Set": saves the time and closes, unless the pick may not be saved.
    func set(onSet: (Int) -> Void, onDismiss: () -> Void) {
        guard canSet else { return }
        onSet(minute)
        onDismiss()
    }
}

/// The time picker for a lock window row, in the KEPT dialog card. "Set" saves. `error` is what is
/// wrong with the time picked so far, if anything: it shows under the picker and "Set" stays
/// disabled until the pick may be saved (night lockdown must be 1 to 12 hours long).
///
/// On iPhone the picker is the wheel, hours and minutes on a 12-hour clock, where Android shows
/// its clock dial (owner decision, DECISIONS-IOS.md).
struct TimeEditor: View {
    private let title: String
    private let onDismiss: () -> Void
    private let onSet: (Int) -> Void
    @State private var pick: TimePick

    init(title: String, minute: Int, onDismiss: @escaping () -> Void, error: @escaping (Int) -> String? = { _ in nil }, onSet: @escaping (Int) -> Void) {
        self.title = title
        self.onDismiss = onDismiss
        self.onSet = onSet
        _pick = State(initialValue: TimePick(minute: minute, error: error))
    }

    var body: some View {
        let problem = pick.problem
        KeptAlertDialog(onDismissRequest: onDismiss, title: title, text: {
            VStack(alignment: .leading, spacing: 8) {
                TimeWheel(minute: $pick.minute)
                if let problem {
                    KeptText(problem, style: DaybreakType.bodySmall, color: D.danger).accessibilityIdentifier("time_error")
                }
            }
            .frame(idealWidth: dialogContentWidth)
        }, buttons: {
            DialogButton(text: "Cancel", color: D.muted, onClick: onDismiss)
            DialogButton(text: "Set", color: problem == nil ? D.purple : D.faint, enabled: problem == nil, tag: "time_set") {
                pick.set(onSet: onSet, onDismiss: onDismiss)
            }
        })
    }
}

/// The room inside a dialog card at its widest: 320pt less the 24pt padding each side.
private let dialogContentWidth = 272.0

/// The iPhone wheel picker for a time of day, as minutes since midnight, on a 12-hour clock.
private struct TimeWheel: View {
    @Binding var minute: Int

    var body: some View {
        #if os(iOS)
        DatePicker("", selection: date, displayedComponents: .hourAndMinute)
            .datePickerStyle(.wheel)
            .labelsHidden()
            .environment(\.locale, Self.twelveHour)
            .environment(\.calendar, Self.calendar)
            .environment(\.timeZone, .gmt)
            // The system wheel insists on being 320 points wide, more than the card has inside
            // its padding. Its columns sit in the middle, so it is centred and its empty sides cut.
            .frame(minWidth: 0, maxWidth: .infinity)
            .clipped()
            .accessibilityIdentifier("time_wheel")
        #else
        // A Mac has no wheel picker, and only tests and previews draw this there: the time,
        // in the wheel's place.
        KeptText(SettingsCopy.time(minute), style: BigTimeStyle, color: D.ink)
            .frame(maxWidth: .infinity, minHeight: 216)
            .background(D.purplePale, in: RoundedRectangle(cornerRadius: 14, style: .circular))
        #endif
    }

    #if os(iOS)
    /// English, as all of KEPT's copy is, and always am/pm, whatever the phone's own clock shows.
    private static let twelveHour: Locale = {
        var components = Locale.Components(identifier: "en_US")
        components.hourCycle = .oneToTwelve
        return Locale(components: components)
    }()

    /// A calendar with no daylight saving, so a minute of the day is the same minute every day.
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    private var date: Binding<Date> {
        Binding(
            get: { Date(timeIntervalSinceReferenceDate: Double(minute * 60)) },
            set: { picked in
                let parts = Self.calendar.dateComponents([.hour, .minute], from: picked)
                minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            }
        )
    }
    #endif
}

/// "Unlock length after a break": the existing three lengths, as chips. Picking one saves it.
struct BreakLengthEditor: View {
    let current: Int
    let onDismiss: () -> Void
    let onPick: (Int) -> Void

    var body: some View {
        KeptAlertDialog(onDismissRequest: onDismiss, title: SettingsCopy.breakLength, text: {
            HStack(alignment: .center, spacing: 4) {
                ForEach(SettingsCopy.breakLengths, id: \.self) { m in
                    KeptChip(label: SettingsCopy.minutes(m), selected: m == current, onClick: { Self.pick(m, onPick: onPick, onDismiss: onDismiss) }, role: .radioButton)
                        .accessibilityIdentifier("break_\(m)")
                }
            }
        }, buttons: {
            DialogButton(text: "Cancel", color: D.muted, onClick: onDismiss)
        })
    }

    /// A chip: saves its length and closes.
    static func pick(_ minutes: Int, onPick: (Int) -> Void, onDismiss: () -> Void) {
        onPick(minutes)
        onDismiss()
    }
}

/// What the "Starts at" editor holds: the slider's position, from the saved start, and what it
/// makes with the saved end.
struct NightStartPick {
    let current: NightSetting
    var index: Int

    init(current: NightSetting) {
        self.current = current
        index = NightSliders.fromIndex(current.fromMinute)
    }

    var from: Int { NightSliders.fromAt(index) }
    var problem: String? { NightWindow.error(from: from, until: current.untilMinute) }
    var canSet: Bool { problem == nil }
    /// The time shown large, and what VoiceOver reads on the slider.
    var time: String { NightCopy.big(from) }
    var sentence: [(String, Bool)] { NightCopy.startSentence(from: from, until: current.untilMinute) }

    /// "Set": saves the slider's time and closes, unless the night would be over 12 hours.
    func set(onPick: (Int) -> Void, onDismiss: () -> Void) {
        guard canSet else { return }
        onPick(from)
        onDismiss()
    }
}

/// "Starts at" (issues #164, #218): the time large, the shutdown slider (8 pm to 2 am in 15 minute
/// steps, from the saved start), the sentence it makes with the saved end, then "Custom…" under
/// it, which opens the time picker for a time outside the slider. "Set" saves the slider's time;
/// it is disabled, with the reason, where the night would be over 12 hours with the saved end.
struct NightStartEditor: View {
    private let onDismiss: () -> Void
    private let onCustom: () -> Void
    private let onPick: (Int) -> Void
    @State private var pick: NightStartPick

    init(current: NightSetting, onDismiss: @escaping () -> Void, onCustom: @escaping () -> Void, onPick: @escaping (Int) -> Void) {
        self.onDismiss = onDismiss
        self.onCustom = onCustom
        self.onPick = onPick
        _pick = State(initialValue: NightStartPick(current: current))
    }

    var body: some View {
        let problem = pick.problem
        KeptAlertDialog(onDismissRequest: onDismiss, title: SettingsCopy.nightStart, text: {
            VStack(alignment: .leading, spacing: 6) {
                KeptText(pick.time, style: BigTimeStyle, color: D.ink).accessibilityIdentifier("night_start_time")
                TimeSlider(
                    index: pick.index, steps: NightSliders.fromSteps, label: SettingsCopy.nightStart, valueText: pick.time,
                    labels: NightSliders.fromLabels, onChange: { pick.index = $0 }, tag: "night_start_slider"
                )
                KeptText(boldParts(pick.sentence), style: DaybreakType.bodySmall, color: D.inkSoft)
                    .padding(.top, 4)
                    .accessibilityIdentifier("night_start_sentence")
                if let problem {
                    KeptText(problem, style: DaybreakType.bodySmall, color: D.danger).accessibilityIdentifier("night_start_error")
                }
                QuietButton(text: SettingsCopy.nightCustom, onClick: onCustom).accessibilityIdentifier("night_start_custom")
            }
            .frame(idealWidth: dialogContentWidth)
            .accessibilityIdentifier("night_start_editor")
        }, buttons: {
            DialogButton(text: "Cancel", color: D.muted, onClick: onDismiss)
            DialogButton(text: "Set", color: problem == nil ? D.purple : D.faint, enabled: problem == nil, tag: "night_start_set") {
                pick.set(onPick: onPick, onDismiss: onDismiss)
            }
        })
    }
}

/// Shown on any settings page that guards a change with `SettingsViewModel.pendingLockChange`
/// (issue #1): the lock-change confirm, over the whole screen while a change is waiting. It draws
/// nothing itself; put it in the page's background.
public struct LockChangeConfirmDialog: View {
    private let vm: SettingsViewModel

    public init(vm: SettingsViewModel) {
        self.vm = vm
    }

    public var body: some View {
        Color.clear.frame(width: 0, height: 0).keptDialog(isPresented: vm.pendingLockChange != nil) {
            if let current = vm.pendingLockChange {
                LockChangeConfirm(message: current.message, onConfirm: vm.confirmPendingLockChange, onCancel: vm.cancelPendingLockChange)
            }
        }
    }
}

/// "Apps are locked right now" in Daybreak: a cream card, ink title, a red "Change it anyway".
struct LockChangeConfirm: View {
    let message: String
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        KeptAlertDialog(onDismissRequest: onCancel, title: lockedNow, text: {
            KeptText(message, style: DaybreakType.body, color: D.muted)
        }, buttons: {
            DialogButton(text: "Cancel", color: D.ink, tag: "change_cancel", onClick: onCancel)
            DialogButton(text: changeAnyway, color: D.danger, tag: "change_anyway", onClick: onConfirm)
        })
    }
}

let lockedNow = "Apps are locked right now"
let changeAnyway = "Change it anyway"
