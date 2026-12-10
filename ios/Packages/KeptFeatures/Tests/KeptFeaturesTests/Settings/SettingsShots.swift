import KeptAccount
import KeptCore
import KeptData
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

enum SettingsFixtures {
    /// The design's values (`A7-Settings`): 7:00 am to 9:00 pm, 2 exceptions, 30 min; and Your promises' 4 habits and 2 weekly goals (#236).
    static let allSet = SettingsPage(
        habits: 4, weeklyGoals: 2, lockFromMinute: 7 * 60, dueMinute: 21 * 60, exceptions: 2, breakMinutes: 30,
        permissionsOff: 0, reminders: true, analytics: false, bestStreak: 12, form: .bloom
    )

    static func with(_ change: (inout SettingsPage) -> Void, from page: SettingsPage = allSet) -> SettingsPage {
        var changed = page
        change(&changed)
        return changed
    }

    /// Night lockdown switched on with nothing else changed (issue #164): 11:00 pm to 7:00 am.
    static let nightOn = with { $0.night = NightSetting(enabled: true) }

    /// Signed out after a sign-in that failed (#193): the Account group with its error line.
    static let signInFailed = with { $0.signIn = SignInUi.failed(cancelled: false, offline: true) }

    /// Signed in (#194): the planner's mockup account, name over email, then Sign out.
    static let signedIn = with { $0.account = .signedIn(email: "sam.rivera@gmail.com", displayName: "Sam Rivera") }

    /// Signed in with a long name and email (#194), which wrap and are never cut off.
    static let signedInLong = with { $0.account = .signedIn(email: "alexandra.featherstonehaugh@gmail.com", displayName: "Alexandra Featherstonehaugh") }

    /// Just deleted (#195): signed out, with the green line under "Sign in with Google".
    static let deleted = with {
        $0.account = .signedOut
        $0.delete = .deleted
    }

    /// A delete that failed offline (#195): still signed in, the red line under the group.
    static let deleteFailed = with({ $0.delete = DeleteUi.failed(true) }, from: signedIn)

    /// Two permissions off, reminders off, one exception, a 15 minute break.
    static let missing = with {
        $0.permissionsOff = 2
        $0.reminders = false
        $0.analytics = true
        $0.exceptions = 1
        $0.breakMinutes = 15
    }

    /// The design's 14 days (`A15-History` script), newest first: every outcome appears.
    static let history: [DayRecordEntity] = [
        ("2026-09-29", "kept"), ("2026-09-28", "kept"), ("2026-09-27", "kept"), ("2026-09-26", "kept"),
        ("2026-09-25", "shield"), ("2026-09-24", "kept"), ("2026-09-23", "kept"), ("2026-09-22", "off"),
        ("2026-09-21", "kept"), ("2026-09-20", "late"), ("2026-09-19", "missed"), ("2026-09-18", "written"),
        ("2026-09-17", "kept"), ("2026-09-16", "kept"),
    ].map { record($0.0, $0.1) }

    /// Days a weekly goal's must-do session decided (story #176), newest first: missed for one
    /// goal, saved by the shield with two goals of the longest names (28 characters), a must-do
    /// day that was kept, and an ordinary kept day.
    static let historyWeekly: [DayRecordEntity] = [
        record("2026-11-25", "late") {
            $0.weeklyDue = 1
            $0.weeklyMissed = "Exercise"
        },
        record("2026-11-24", "late") {
            $0.shieldConsumed = true
            $0.weeklyDue = 2
            $0.weeklyMissed = "Practice guitar with friends\nRead one chapter of my novel"
        },
        record("2026-11-23", "kept") {
            $0.weeklyDue = 1
            $0.weeklyDone = 1
        },
        record("2026-11-22", "kept"),
    ]

    static func record(_ date: String, _ kind: String, _ change: (inout DayRecordEntity) -> Void = { _ in }) -> DayRecordEntity {
        var r = DayRecordEntity(date: date, habitsDone: 2, habitsTotal: 2, finalized: true)
        switch kind {
        case "kept": r.countedForStreak = true
        case "shield":
            r.habitsDone = 1
            r.shieldConsumed = true
        case "off": r.unprotected = true
        case "late": break
        case "missed": r.habitsDone = 0
        case "written":
            r.habitsDone = 1
            r.writtenOff = true
            r.breaksUsed = 4
        default: fatalError(kind)
        }
        change(&r)
        return r
    }

    /// The first two apps of the Android fixture, the two that stay open: what Apple's picker
    /// would hand back, drawn the way the app target is asked to draw them.
    static let exceptions = ["Spotify", "Google Classroom"]

    /// Notifications off, the rest on: a recommended permission missing.
    static let oneMissing: @Sendable (PermissionKind) -> Bool = { $0 != .notifications }
    /// Screen Time off: the required one missing, which rings its card amber.
    static let requiredMissing: @Sendable (PermissionKind) -> Bool = { $0 != .screenTime }
    static let allGranted: @Sendable (PermissionKind) -> Bool = { _ in true }
}

/// An exception as the app target would draw one: Apple's icon and name stand in as a tile with
/// the initial and the name, in the Android row's type.
struct SampleExceptions: View {
    let names: [String]

    var body: some View {
        ForEach(Array(names.enumerated()), id: \.offset) { index, name in
            ExceptionRow(first: index == 0, last: index == names.count - 1) {
                HStack(alignment: .center, spacing: 12) {
                    KeptText(String(name.prefix(1)).uppercased(), style: DaybreakType.bodySmall.copy(fontSize: 14, lineHeight: 16), color: DaybreakColors.white, fontWeight: .extraBold, maxLines: 1)
                        .frame(width: 32, height: 32)
                        .background(DaybreakColors.purple, in: RoundedRectangle(cornerRadius: 10, style: .circular))
                    KeptText(name, style: DaybreakType.rowTitle, color: DaybreakColors.ink)
                }
            }
        }
    }
}

/// The Settings tab as the app shows it: the page, then the fixed tab bar.
struct SettingsFrame: View {
    let page: SettingsPage
    var actions = SettingsActions()

    init(_ page: SettingsPage, _ actions: SettingsActions = SettingsActions()) {
        self.page = page
        self.actions = actions
    }

    var body: some View {
        VStack(spacing: 0) {
            SettingsContent(page: page, actions: actions).frame(maxHeight: .infinity)
            KeptTabBar(selected: .settings, onSelect: { _ in })
        }
    }
}

/// Every page the issue lists, by golden name.
@MainActor let settingsScreens: [(String, AnyView)] = [
    ("settings", AnyView(SettingsFrame(SettingsFixtures.allSet))),
    ("settings_missing", AnyView(SettingsFrame(SettingsFixtures.missing))),
    ("settings_night", AnyView(SettingsFrame(SettingsFixtures.nightOn))),
    ("settings_sign_in_error", AnyView(SettingsFrame(SettingsFixtures.signInFailed))),
    ("settings_account_signed_in", AnyView(SettingsFrame(SettingsFixtures.signedInLong))),
    ("settings_delete_failed", AnyView(SettingsFrame(SettingsFixtures.deleteFailed))),
    ("settings_deleted", AnyView(SettingsFrame(SettingsFixtures.deleted))),
    ("history", AnyView(HistoryContent(records: SettingsFixtures.history, bestStreak: 12, onBack: {}, onOpenDay: { _ in }))),
    ("history_empty", AnyView(HistoryContent(records: [], bestStreak: 0, onBack: {}, onOpenDay: { _ in }))),
    ("history_weekly", AnyView(HistoryContent(records: SettingsFixtures.historyWeekly, bestStreak: 12, onBack: {}, onOpenDay: { _ in }))),
    ("exceptions", AnyView(ExceptionsContent(mode: .settings, count: 2, rows: SampleExceptions(names: SettingsFixtures.exceptions), onChoose: {}, onBack: {}, onContinue: {}))),
    ("permissions_all", AnyView(PermissionsContent(mode: .settings, kinds: PermissionKind.allCases, granted: SettingsFixtures.allGranted, onGrant: { _ in }, onBack: {}, onContinue: {}))),
    ("permissions_missing", AnyView(PermissionsContent(mode: .settings, kinds: PermissionKind.allCases, granted: SettingsFixtures.requiredMissing, onGrant: { _ in }, onBack: {}, onContinue: {}))),
]

/// The two rows the Night lockdown group shows only while its switch is on (issue #164).
let nightRows = ["settings_night_start", "settings_night_end"]

/// Every row tag on the Settings tab, top to bottom.
let settingsRows = [
    "settings_promises", "settings_lock_from", "settings_give_up", "settings_exceptions_row",
    "settings_break", "settings_permissions_row", "settings_history", "settings_rate",
]

/// Rows with a title and a chevron but no value (#270).
let valuelessRows: Set<String> = ["settings_rate"]

/// Renders and fit checks of Settings and its pages for one screen size; `prefix` names it.
@MainActor
struct SettingsShots {
    let prefix: String
    let width: Double
    let height: Double

    static let wide = SettingsShots(prefix: "", width: 412, height: 915)
    static let narrow = SettingsShots(prefix: "_360", width: 360, height: 640)

    /// The tab bar, which stays put under the scrolling tab: 74pt under its 1.5pt rule.
    private static let tabBar = 75.5

    private func golden(_ name: String, _ fontScale: Double) -> String { "settings\(prefix)_\(name)_font\(fontScale)" }

    func shot(_ name: String, _ fontScale: Double) throws {
        guard let screen = settingsScreens.first(where: { $0.0 == name }) else { fatalError(name) }
        try SettingsCompare.page(golden(name, fontScale), fontScale: fontScale, width: width, height: height) { screen.1 }
    }

    private func scrolledFrame(_ name: String, _ page: SettingsPage, _ fontScale: Double, toEnd: Bool = false) throws {
        try SettingsCompare.page(
            golden(name, fontScale), fontScale: fontScale, width: width, height: height, scrolledFrom: golden("settings", fontScale), toEnd: toEnd,
            bottom: Self.tabBar, tail: 28
        ) {
            SettingsFrame(page)
        }
    }

    /// The tab scrolled to its end: the privacy line sits above the tab bar.
    func scrolledShot(_ fontScale: Double) throws {
        try scrolledFrame("settings_end", SettingsFixtures.allSet, fontScale, toEnd: true)
    }

    /// The Night lockdown group (issue #164), scrolled into view: `on` false is the switch alone,
    /// true is the switch with "Starts at" and "Ends at" under it.
    func nightShot(on: Bool, _ fontScale: Double) throws {
        try scrolledFrame("night_\(on ? "on" : "off")", on ? SettingsFixtures.nightOn : SettingsFixtures.allSet, fontScale)
    }

    /// The Account group (#193) scrolled into view, signed out, after a failed sign-in.
    func signInShot(_ fontScale: Double) throws {
        try scrolledFrame("sign_in_error", SettingsFixtures.signInFailed, fontScale)
    }

    /// The Account group signed in (#194), scrolled into view: the mockup's account at font 1.0,
    /// the long name and email at 2.0, as in the planner's two mockups. Since #195 the group ends
    /// with Delete account.
    func accountShot(_ fontScale: Double) throws {
        try scrolledFrame("account_signed_in", fontScale > 1 ? SettingsFixtures.signedInLong : SettingsFixtures.signedIn, fontScale)
    }

    /// The Account group after a delete (#195), scrolled into view: `failed` is still signed in
    /// with the red line, else signed out with the green one.
    func deleteLineShot(failed: Bool, _ fontScale: Double) throws {
        try scrolledFrame(failed ? "delete_failed" : "deleted", failed ? SettingsFixtures.deleteFailed : SettingsFixtures.deleted, fontScale)
    }

    /// "Sign out?" (owner decision 2026-11-27) over the signed-in tab. The Android golden is
    /// Robolectric's dialog window, full width with no scrim or rounded card, so the two are not
    /// alike; the phone capture `docs/ios/phase0/shots/settings_lock_change_confirm.png` shows the real look.
    func signOutConfirmShot(_ fontScale: Double) throws {
        try SettingsCompare.page(golden("sign_out_confirm", fontScale), fontScale: fontScale, width: width, height: height) {
            ZStack {
                SettingsFrame(SettingsFixtures.signedIn)
                SignOutConfirm(onConfirm: {}, onCancel: {})
            }
        }
    }

    /// "Delete your account?" (#195) over the signed-in tab, as `signOutConfirmShot`.
    func deleteConfirmShot(_ fontScale: Double) throws {
        try SettingsCompare.page(golden("delete_confirm", fontScale), fontScale: fontScale, width: width, height: height) {
            ZStack {
                SettingsFrame(SettingsFixtures.signedIn)
                DeleteAccountConfirm(onConfirm: {}, onCancel: {})
            }
        }
    }

    /// History scrolled to its last day.
    func historyEndShot(_ fontScale: Double) throws {
        try SettingsCompare.page(golden("history_end", fontScale), fontScale: fontScale, width: width, height: height, scrolledFrom: golden("history", fontScale), tail: 16) {
            HistoryContent(records: SettingsFixtures.history, bestStreak: 12, onBack: {}, onOpenDay: { _ in })
        }
    }

    /// At font 1.0, 1.3 and 2.0 on the tab: the title does not split inside a word, Sprig touches
    /// no text, its lower body is behind the hill and its top above the crest, and the title ends
    /// above the crest.
    ///
    /// The Android check also measures the drawn rows (every value on one line and on screen, the
    /// privacy line above the tab bar, History's dates and labels on one line). Those need the
    /// laid-out nodes of a running screen; here the rows guarantee them by construction (a value
    /// and a history date never wrap: `softWrap` off, one line) and the renders show them.
    func everyStateFits() {
        let screen = Int(width)
        for fontScale in [1.0, 1.3, 2.0] {
            let at = "settings\(prefix) at font \(fontScale)"
            let titleWidth = Double(SettingsSky.titleWidthDp(screen))
            let style = fitLongestWord(text: SettingsCopy.title, style: DaybreakType.headline, width: titleWidth, fontScale: fontScale)
            #expect(style.width(text: SettingsCopy.title, fontScale: fontScale) <= titleWidth, "\(at): the title splits inside a word")
            let titleBottom = SettingsSky.textTopDp + Int(SettingsContent.oneLineHeight(style, fontScale: fontScale).rounded(.up))
            let crest = SettingsSky.crestDp(titleBottom)
            let sprigTop = Double(SettingsSky.sprigTopDp(crestDp: crest, screenDp: screen))
            let sprigRight = width - Double(SettingsSky.sprigEndDp)
            let sprigLeft = sprigRight - Double(SettingsSky.sprigDp)
            let sprigBottom = sprigTop + Double(SettingsSky.sprigDp)
            let titleRight = Double(SettingsSky.textSideDp) + titleWidth
            #expect(titleRight <= sprigLeft, "\(at): Sprig overlaps the title")
            for x in [sprigLeft, sprigRight] {
                let hill = HillEdge.topDp(crestDp: Double(crest), screenDp: width, x: x)
                #expect(sprigBottom >= hill + 1, "\(at): Sprig's bottom \(sprigBottom) is not behind the hill (\(hill)) at x=\(x)")
            }
            #expect(sprigTop < Double(crest), "\(at): Sprig's top is under the crest")
            #expect(titleBottom <= crest, "\(at): the title runs into the hill")
        }
    }
}
