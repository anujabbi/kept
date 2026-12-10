// Port of the navigation half of feature/app/KeptApp.kt: the routes, their analytics screen names,
// and the back-stack rules. Android has one back stack whose bottom is always Home; the three
// tabs are destinations on it, each remembering what was pushed above it. Here each tab has its own
// path, which is the same thing said the SwiftUI way.

import KeptAnalytics
import KeptCore
import KeptUI
import Observation

/// Every destination by its route pattern, as `Routes` names them on Android, plus the iPhone's
/// in-app Locked screen. Matched for analytics, so a screen view never carries a date or a row id.
public enum RoutePattern: CaseIterable, Sendable {
    case onboarding, home, gallery, settings, recap, exceptions, promises
    case habitAdd, habitEdit, weeklyGoalAdd, weeklyGoalEdit, permissions, history, reveal
    /// "Welcome back." after a backup brought KEPT's data back (#319). No tab bar, before any
    /// other screen.
    case restore
    /// iPhone only: Android's lock is a separate activity that reports its own screen view.
    case locked
}

/// A destination pushed above a tab.
public enum Route: Hashable, Sendable {
    case recap(date: String)
    case exceptions
    /// Your promises (#236): every daily habit and weekly goal.
    case promises
    case habitAdd
    case habitEdit(habitId: Int)
    case weeklyGoalAdd
    case weeklyGoalEdit(goalId: Int)
    case permissions
    case history
    case reveal(galleryId: Int)

    public var pattern: RoutePattern {
        switch self {
        case .recap: .recap
        case .exceptions: .exceptions
        case .promises: .promises
        case .habitAdd: .habitAdd
        case .habitEdit: .habitEdit
        case .weeklyGoalAdd: .weeklyGoalAdd
        case .weeklyGoalEdit: .weeklyGoalEdit
        case .permissions: .permissions
        case .history: .history
        case .reveal: .reveal
        }
    }
}

extension KeptTab {
    /// The route each tab opens.
    public var pattern: RoutePattern {
        switch self {
        case .today: .home
        case .sprig: .gallery
        case .settings: .settings
        }
    }
}

/// The `$screen_name` for a destination (issue #10).
///
/// Onboarding is deliberately absent: it reports one screen view per step, with the step on it, from
/// inside the onboarding screen. Reporting it here as well would double every first-run screen view.
public func screenNameFor(_ route: RoutePattern?) -> String? {
    switch route {
    case .home: Screens.home
    case .gallery: Screens.gallery
    case .settings: Screens.settings
    case .recap: Screens.recap
    case .exceptions: Screens.exceptions
    case .promises: Screens.promises
    case .habitAdd: Screens.addHabit
    case .habitEdit: Screens.editHabit
    case .weeklyGoalAdd: Screens.addWeeklyGoal
    case .weeklyGoalEdit: Screens.editWeeklyGoal
    case .permissions: Screens.permissions
    case .history: Screens.history
    case .reveal: Screens.reveal
    case .restore: Screens.restore
    case .locked: Screens.lock
    case .onboarding, nil: nil
    }
}

/// The route for a `StartScreen`.
public func routeFor(_ screen: StartScreen) -> RoutePattern {
    switch screen {
    case .restore: .restore
    case .home: .home
    case .onboarding: .onboarding
    }
}

/// Where the app is: the selected tab, what is pushed above each tab, and whether the Locked
/// screen covers it all.
@MainActor @Observable
public final class AppNavigator {
    public var tab: KeptTab = .today
    public var todayPath: [Route] = []
    public var sprigPath: [Route] = []
    public var settingsPath: [Route] = []
    public var lockedShown = false
    /// Counts each request for the Locked screen. One arriving while it is already up starts it
    /// over on its lock face, as Android does when its lock activity is raised again.
    public private(set) var lockedRaised = 0

    public init() {}

    public func path(_ tab: KeptTab) -> [Route] {
        switch tab {
        case .today: todayPath
        case .sprig: sprigPath
        case .settings: settingsPath
        }
    }

    private func setPath(_ tab: KeptTab, _ path: [Route]) {
        switch tab {
        case .today: todayPath = path
        case .sprig: sprigPath = path
        case .settings: settingsPath = path
        }
    }

    /// What is on top right now.
    public var current: RoutePattern { path(tab).last?.pattern ?? tab.pattern }

    /// The tab bar shows only on the three tab routes.
    public var showBar: Bool { path(tab).isEmpty }

    /// Android's one back stack, bottom first, for tests written against it: Home, then the open
    /// tab if it is not Today, then what is pushed above it.
    public var stack: [RoutePattern] {
        (tab == .today ? [.home] : [.home, tab.pattern]) + path(tab).map(\.pattern)
    }

    public func navigate(_ route: Route) { setPath(tab, path(tab) + [route]) }

    public func popBackStack() {
        if !path(tab).isEmpty {
            setPath(tab, Array(path(tab).dropLast()))
        } else if tab != .today {
            tab = .today  // Back from another tab goes Home.
        }
    }

    /// Opens a tab as the tab bar does: each tab keeps its own back stack.
    public func openTab(_ tab: KeptTab) { self.tab = tab }

    /// Navigates to `to` only while `from` is on top, so a double tap opens one page, not two
    /// (review on #149: two Add pages at 9 habits could save an 11th).
    public func navigateFrom(from: RoutePattern, to: Route) {
        if current == from { navigate(to) }
    }

    /// Pops only while `route` is on top, so a second close cannot pop the page under it.
    public func popFrom(_ route: RoutePattern) {
        if current == route { popBackStack() }
    }

    /// "See my Sprigs" on the recap: the recap is popped first, so it is not kept in the tab it
    /// was opened from and brought back by the next visit (QA on #129), then the Sprig tab opens.
    public func leaveRecapForSprigs() {
        popBackStack()
        openTab(.sprig)
    }

    /// Raises the in-app Locked screen (the shield's "Open KEPT", or Home's banner).
    public func openLocked() {
        lockedRaised += 1
        lockedShown = true
    }

    /// A notification or link asked for a place. "recap" goes to a bare Home, which then opens the
    /// pending recap itself; "settings" to the Settings tab; "locked" raises the Locked screen;
    /// anything else goes Home.
    public func open(pendingRoute: String) {
        switch pendingRoute {
        case "recap":
            todayPath = []
            tab = .today
        case "settings":
            tab = .settings
        case "locked":
            openLocked()
        default:
            tab = .today
        }
    }
}
