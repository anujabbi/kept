// Port of feature/settings/ExceptionsScreen.kt.

import KeptCore
import KeptData
import KeptUI
import SwiftUI

private typealias D = DaybreakColors

/// Which page a shared body is drawn for: an onboarding step, or its Settings page.
public enum BodyMode: CaseIterable, Sendable {
    case onboarding, settings
}

extension BodyMode {
    /// What sits at the top of a shared body: in onboarding the back arrow and the progress bar at
    /// `step`, on a Settings page the back arrow alone.
    func header(step: Int, onBack: @escaping () -> Void) -> PageHeader {
        switch self {
        case .onboarding: .progress(step: step, total: OnboardingCopy.steps, onBack: onBack)
        case .settings: .back(onBack: onBack)
        }
    }

    /// Only an onboarding step has the fixed footer with Continue.
    var hasFooter: Bool { self == .onboarding }
}

/// "What stays open?" is onboarding step 5.
public let exceptionsStep = 5

/// Settings → What stays open (`A12-Exceptions-settings`): the shared body in settings mode.
public struct ExceptionsScreen: View {
    private let deps: Dependencies
    private let onBack: () -> Void

    public init(deps: Dependencies, onBack: @escaping () -> Void) {
        self.deps = deps
        self.onBack = onBack
    }

    public var body: some View {
        ExceptionsBody(deps: deps, mode: .settings, onBack: onBack)
    }
}

/// "What stays open?" (`A12-Exceptions`, prop `mode`). On Android this is the device's always-open
/// apps as chips, then a search field and every app the person may except, each with a switch.
/// An iPhone cannot list its apps, so here it is the one-line note, then a button that opens
/// Apple's picker and, under it, what was picked (`Dependencies.exceptionsUI`), with the count from
/// the stored settings. Opening the picker during an active lock still asks first
/// (`LockChangeConfirmDialog`).
public struct ExceptionsBody: View {
    private let deps: Dependencies
    private let mode: BodyMode
    private let onBack: () -> Void
    private let onContinue: () -> Void
    @State private var vm: SettingsViewModel
    @State private var picking = false

    public init(deps: Dependencies, mode: BodyMode, onBack: @escaping () -> Void, onContinue: @escaping () -> Void = {}) {
        self.deps = deps
        self.mode = mode
        self.onBack = onBack
        self.onContinue = onContinue
        _vm = State(initialValue: SettingsViewModel(deps: deps))
    }

    public var body: some View {
        ExceptionsContent(
            mode: mode,
            count: vm.state.exceptions.count,
            rows: deps.exceptionsUI.rows(),
            onChoose: { vm.requestChangeExceptions { Task { picking = await Self.screenTimeReady(deps.permissions) } } },
            onBack: onBack,
            onContinue: onContinue
        )
        .background { deps.exceptionsUI.picker($picking) }
        .background { LockChangeConfirmDialog(vm: vm) }
        .task {
            vm.reportsExceptions = true
            await vm.run()
        }
    }

    /// Whether Apple's picker can be opened. It hands back nothing without Screen Time access, so
    /// what the person picks would not be kept; and onboarding reaches this page a step before
    /// the permissions page. Without access, this asks for it first.
    static func screenTimeReady(_ perms: any PermissionsSource) async -> Bool {
        if await perms.granted(.screenTime) { return true }
        return await perms.request(.screenTime)
    }
}

/// What the page says for a number of exceptions.
enum ExceptionsLines {
    /// The line beside "Your exceptions": "Everything locks", "1 app stays open", "2 apps stay open".
    static func count(_ count: Int) -> String { count == 0 ? IPhoneCopy.noExceptions : OnboardingCopy.appsOpen(count) }

    /// The button under it: "Choose apps" with nothing picked yet, "Change apps" after.
    static func choose(_ count: Int) -> String { count == 0 ? IPhoneCopy.chooseApps : IPhoneCopy.changeApps }
}

/// `ExceptionsBody` without the view model, so tests can render it. `count` is how many apps,
/// categories and sites stay open; `rows` are what the picker returned, one row each.
struct ExceptionsContent<Rows: View>: View {
    let mode: BodyMode
    let count: Int
    let rows: Rows
    let onChoose: () -> Void
    let onBack: () -> Void
    let onContinue: () -> Void

    var body: some View {
        if mode.hasFooter {
            StepPage(
                header: mode.header(step: exceptionsStep, onBack: onBack),
                title: OnboardingCopy.exceptionsTitle,
                line: IPhoneCopy.exceptionsLine,
                footer: { PrimaryButton(text: OnboardingCopy.continue, onClick: onContinue).accessibilityIdentifier("onboarding_next") },
                bodySpacing: 0,
                body: { list }
            )
            .containerIdentifier("onboarding_exceptions")
        } else {
            StepPage(header: mode.header(step: exceptionsStep, onBack: onBack), title: OnboardingCopy.exceptionsTitle, line: IPhoneCopy.exceptionsLine, bodySpacing: 0) { list }
                .containerIdentifier("settings_exceptions")
        }
    }

    @ViewBuilder private var list: some View {
        VStack(alignment: .leading, spacing: 8) {
            KeptText(OnboardingCopy.alwaysOpen, style: DaybreakType.body, color: D.muted, fontWeight: .bold).padding(.horizontal, 4)
            AlwaysOpenNote()
        }
        .padding(.bottom, 18)
        VStack(alignment: .leading, spacing: 8) {
            SettingsFlowRow(arrangement: .spaceBetween, lineSpacing: 2) {
                KeptText(OnboardingCopy.yourExceptions, style: DaybreakType.body, color: D.muted, fontWeight: .bold)
                KeptText(ExceptionsLines.count(count), style: DaybreakType.caption, color: D.muted, fontWeight: .semiBold)
                    .accessibilityIdentifier("exceptions_count")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
            ChooseAppsButton(label: ExceptionsLines.choose(count), onClick: onChoose)
        }
        .padding(.bottom, 8)
        rows
    }
}

/// Where Android shows the always-open apps as chips: one chip's shape (radius 16, green tint,
/// `#1F6B3F` 13/700) holding the note that nothing has to be picked for calls to work.
private struct AlwaysOpenNote: View {
    var body: some View {
        KeptText(IPhoneCopy.alwaysOpenNote, style: DaybreakType.caption, color: D.openInk, fontWeight: .bold)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .frame(minHeight: 32)
            .background(D.openTint, in: RoundedRectangle(cornerRadius: 16, style: .circular))
            .accessibilityIdentifier("exceptions_always_open")
    }
}

/// Where Android has its search field, and in its shape (48pt, radius 16, white with a 1.5pt
/// `#E6DCCE` border): the button that opens Apple's picker.
private struct ChooseAppsButton: View {
    let label: String
    let onClick: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .circular)
        Button(action: onClick) {
            HStack(alignment: .center, spacing: 10) {
                Icon(DaybreakIcons.Plus, tint: D.purple).frame(width: 18, height: 18)
                KeptText(label, style: DaybreakType.body, color: D.ink, fontWeight: .bold).frame(maxWidth: .infinity, alignment: .leading)
                Icon(DaybreakIcons.Chevron, tint: D.faint).frame(width: 18, height: 18)
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background(D.white, in: shape)
            .overlay { shape.strokeBorder(D.field, lineWidth: 1.5).allowsHitTesting(false) }
            .clipShape(shape)
        }
        .buttonStyle(PressTint(shape: shape))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("exceptions_choose")
    }
}

/// One exception in the page's row style (`A12`), for whoever draws `ExceptionsUI.rows`: 56pt,
/// `label` (Apple's own icon and name for the app, category or site), then "Stays open" in green.
/// Rows share one white radius-22 card with 1.5pt rules between them; `first` and `last` say
/// which part of the card this row draws.
public struct ExceptionRow<Label: View>: View {
    private let first: Bool
    private let last: Bool
    private let label: Label

    public init(first: Bool, last: Bool, @ViewBuilder label: () -> Label) {
        self.first = first
        self.last = last
        self.label = label()
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 12) {
            label.frame(maxWidth: .infinity, alignment: .leading)
            KeptText(OnboardingCopy.staysOpen, style: DaybreakType.smallLabel, color: D.openInk, fontWeight: .semiBold, maxLines: 1).fixedSize()
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .cardSegment(first: first, last: last)
    }
}
