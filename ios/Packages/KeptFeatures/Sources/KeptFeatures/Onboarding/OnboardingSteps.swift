// Port of feature/onboarding/OnboardingSteps.kt.

import KeptCore
import KeptUI
import SwiftUI

private typealias D = DaybreakColors

// MARK: - Welcome (A1)

/// The first screen (`A1-Welcome`): dawn sky, "KEPT", the headline and its line; Sprig (Bud, in
/// its scarf, waving) rising over the cream hill; "Pick my habits" and the caption at the bottom.
/// Sizes come from the real screen (`WelcomeLayout`); on a small screen at a large font the page
/// grows and scrolls rather than letting Sprig overlap the text.
struct WelcomeStep: View {
    let onStart: () -> Void
    @Environment(\.windowInsets) private var insets
    @Environment(\.keptFontScale) private var fontScale
    @Environment(\.displayScale) private var displayScale

    private enum Part: Hashable, Sendable {
        case brand, headline, line, buttonLabel, caption
    }

    static let brandStyle = DaybreakType.rowTitle.copy(fontWeight: .extraBold, letterSpacing: .em(0.04))
    static let lineStyle = DaybreakType.body.copy(fontSize: 17, lineHeight: 17 * 1.4)
    static let buttonStyle = DaybreakType.button.copy(fontSize: 18, lineHeight: 23)
    static let captionStyle = DaybreakType.bodySmall.copy(fontWeight: .semiBold)
    static let textGap = 16.0
    static let lineMaxWidth = 310.0
    static let buttonMinHeight = 60.0
    static let buttonsGap = 12.0

    /// The headline (52/0.96), stepped down until no word of it is split.
    static func headlineStyle(width: Double, fontScale: Double) -> KeptTextStyle {
        fitLongestWord(text: OnboardingCopy.welcomeHeadline, style: DaybreakType.display.copy(letterSpacing: .em(-0.025)), width: width, fontScale: fontScale)
    }

    /// Where everything goes, from the measured heights of the texts. The text block and the button
    /// block are counted in whole pixels and taken up to whole points, as Android measures them.
    private func spec(_ heights: [Part: Double], headlineStyle: KeptTextStyle, screenW: Double, screenH: Double) -> WelcomeLayout.Spec {
        let grid = PixelGrid(displayScale)
        func px(_ part: Part, _ style: KeptTextStyle) -> Int { grid.textPx(height: heights[part] ?? 0, style: style, fontScale: fontScale) }
        let textPx = px(.brand, Self.brandStyle) + grid.px(Self.textGap) + px(.headline, headlineStyle) + grid.px(Self.textGap) + px(.line, Self.lineStyle)
        let buttonPx = max(
            grid.px(Self.buttonMinHeight),
            px(.buttonLabel, Self.buttonStyle) + grid.px(ButtonDefaults.ContentPadding.top) + grid.px(ButtonDefaults.ContentPadding.bottom)
        )
        let buttonsPx = buttonPx + grid.px(Self.buttonsGap) + px(.caption, Self.captionStyle)
        return WelcomeLayout.spec(
            screenW: screenW, screenH: screenH,
            textBottomDp: Double(WelcomeLayout.textTopDp + grid.dp(textPx)), buttonsDp: Double(grid.dp(buttonsPx))
        )
    }

    var body: some View {
        let top = insets.statusBars
        let bottom = insets.navigationBars
        GeometryReader { geometry in
            let screenW = Double(geometry.size.width)
            let screenH = Double(geometry.size.height) - top - bottom
            let textWidth = screenW - 2 * Double(WelcomeLayout.textSideDp)
            let lineWidth = min(textWidth, Self.lineMaxWidth)
            let headlineStyle = Self.headlineStyle(width: textWidth, fontScale: fontScale)
            MeasuringHeights {
                KeptText(OnboardingCopy.brand, style: Self.brandStyle).frame(width: textWidth, alignment: .leading).measuredHeight(Part.brand)
                KeptText(OnboardingCopy.welcomeHeadline, style: headlineStyle).frame(width: textWidth, alignment: .leading).measuredHeight(Part.headline)
                KeptText(OnboardingCopy.welcomeLine, style: Self.lineStyle).frame(width: lineWidth, alignment: .leading).measuredHeight(Part.line)
                KeptText(OnboardingCopy.welcomeButton, style: Self.buttonStyle, textAlign: .center)
                    .frame(width: max(textWidth - ButtonDefaults.ContentPadding.leading - ButtonDefaults.ContentPadding.trailing, 0))
                    .measuredHeight(Part.buttonLabel)
                KeptText(OnboardingCopy.welcomeCaption, style: Self.captionStyle, textAlign: .center).frame(width: textWidth).measuredHeight(Part.caption)
            } content: { (heights: [Part: Double]) in
                let spec = spec(heights, headlineStyle: headlineStyle, screenW: screenW, screenH: screenH)
                let page = top + spec.pageDp + bottom
                let skyHeight = top + spec.crestDp + Hill.rise
                KeptScroll {
                    SkyScaffold(
                        sky: Sky.dawn,
                        skyHeight: skyHeight,
                        skyContent: {
                            // Where the hill's crest is, for tests; takes no space and draws nothing.
                            Color.clear.frame(width: 0, height: 0).testTag("welcome_crest").offset(y: top + spec.crestDp)
                            SprigView(form: .bud, pose: .wave)
                                .frame(width: spec.sprigDp, height: spec.sprigDp)
                                .testTag("welcome_sprig")
                                .offset(x: spec.sprigLeftDp, y: top + spec.sprigTopDp)
                            WelcomeText(width: textWidth, headlineStyle: headlineStyle)
                                .padding(EdgeInsets(top: top + Double(WelcomeLayout.textTopDp), leading: Double(WelcomeLayout.textSideDp), bottom: 0, trailing: Double(WelcomeLayout.textSideDp)))
                        },
                        content: {
                            Spacer(minLength: 0)
                            VStack(alignment: .center, spacing: Self.buttonsGap) {
                                FilledButton(text: OnboardingCopy.welcomeButton, textStyle: Self.buttonStyle, fill: D.ink, ink: D.cream, minHeight: Self.buttonMinHeight, onClick: onStart)
                                    .testTag("welcome_start")
                                KeptText(OnboardingCopy.welcomeCaption, style: Self.captionStyle, color: D.ink, textAlign: .center)
                                    .testTag("welcome_caption")
                            }
                            .frame(maxWidth: .infinity)
                            .padding(EdgeInsets(top: 0, leading: Double(WelcomeLayout.textSideDp), bottom: bottom + Double(WelcomeLayout.bottomDp), trailing: Double(WelcomeLayout.textSideDp)))
                            .containerIdentifier("welcome_buttons")
                        }
                    )
                    .frame(height: page)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
            }
        }
        .background(Sky.dawn)
        .containerIdentifier("onboarding_welcome")
    }
}

/// "KEPT" (16/800, +0.04em), the headline (52/0.96, never split inside a word) and the line.
private struct WelcomeText: View {
    let width: Double
    let headlineStyle: KeptTextStyle

    var body: some View {
        VStack(alignment: .leading, spacing: WelcomeStep.textGap) {
            KeptText(OnboardingCopy.brand, style: WelcomeStep.brandStyle, color: D.ink)
            KeptText(OnboardingCopy.welcomeHeadline, style: headlineStyle, color: D.ink)
                .accessibilityAddTraits(.isHeader)
                .testTag("welcome_headline")
            KeptText(OnboardingCopy.welcomeLine, style: WelcomeStep.lineStyle, color: D.ink)
                .frame(maxWidth: WelcomeStep.lineMaxWidth, alignment: .leading)
                .testTag("welcome_line")
        }
        .frame(width: width, alignment: .leading)
    }
}

/// A fully round filled button: Daybreak's primary button where a design asks for another height
/// (the welcome screen's is 60pt) or another fill, with an optional mark before its words.
private struct FilledButton<Mark: View>: View {
    let text: String
    let textStyle: KeptTextStyle
    let fill: Color
    let ink: Color
    let minHeight: Double
    let onClick: () -> Void
    let mark: Mark

    init(
        text: String, textStyle: KeptTextStyle = DaybreakType.button, fill: Color, ink: Color, minHeight: Double = 56,
        onClick: @escaping () -> Void, @ViewBuilder mark: () -> Mark
    ) {
        self.text = text
        self.textStyle = textStyle
        self.fill = fill
        self.ink = ink
        self.minHeight = minHeight
        self.onClick = onClick
        self.mark = mark()
    }

    var body: some View {
        let shape = Capsule(style: .circular)
        Button(action: onClick) {
            HStack(alignment: .center, spacing: 10) {
                mark
                KeptText(text, style: textStyle, color: ink, textAlign: .center)
            }
            .padding(ButtonDefaults.ContentPadding)
            .frame(maxWidth: .infinity, minHeight: minHeight)
            .background(fill, in: shape)
        }
        .buttonStyle(PressTint(shape: shape, color: ink))
    }
}

extension FilledButton where Mark == EmptyView {
    init(text: String, textStyle: KeptTextStyle = DaybreakType.button, fill: Color, ink: Color, minHeight: Double = 56, onClick: @escaping () -> Void) {
        self.init(text: text, textStyle: textStyle, fill: fill, ink: ink, minHeight: minHeight, onClick: onClick) { EmptyView() }
    }
}

// MARK: - Step 1: sign in (#193; no mockup, built on the step page like the shutdown step)

/// One of the sign-in step's footer buttons, top to bottom.
enum AccountButton: Equatable {
    /// iPhone only: "Sign in with Apple", black, above Google's.
    case apple(title: String, enabled: Bool)
    case google(busy: Bool, enabled: Bool)
    case skip
    /// Signed in already: Continue alone.
    case `continue`

    var tag: String {
        switch self {
        case .apple: "account_sign_in_apple"
        case .google: "account_sign_in"
        case .skip: "onboarding_skip"
        case .continue: "onboarding_next"
        }
    }
}

/// "Sign in with Google", optional: what an account is and what stays on the phone, then the
/// sign-in buttons and Skip in the footer. On iPhone "Sign in with Apple" sits above Google's;
/// while either sheet is open its button reads "Signing in…" and neither takes a tap. A failed or
/// cancelled attempt leaves one short line in the body (read out by VoiceOver) and every button
/// usable. Already signed in (`signedInAs`), the step says who and offers Continue instead. First
/// of the steps, after the welcome screen (owner decision 2026-11-25).
struct AccountStep: View {
    let signIn: SignInUi
    let signedInAs: String?
    let onSignIn: () -> Void
    let onBack: () -> Void
    let onContinue: () -> Void
    let onSkip: () -> Void
    /// iPhone only: the busy sign-in is Apple's.
    var signingInWithApple = false
    /// iPhone only: runs Sign in with Apple.
    var onSignInWithApple: () -> Void = {}

    /// The step the progress bar shows.
    static let step = OnboardingStep.account

    /// The footer, top to bottom.
    var buttons: [AccountButton] {
        if signedInAs != nil { return [.continue] }
        let busy = signIn == .busy
        return [
            .apple(title: busy && signingInWithApple ? AccountCopy.signingIn : IPhoneCopy.signInWithApple, enabled: !busy),
            .google(busy: busy && !signingInWithApple, enabled: !busy),
            .skip,
        ]
    }

    /// The green line that says who is signed in.
    var signedInLine: String? { signedInAs.map { AccountCopy.signedInAs($0) } }

    /// The red line a failed or cancelled attempt leaves.
    var errorLine: String? {
        if case .error(let message) = signIn { message } else { nil }
    }

    var body: some View {
        StepPage(
            header: .progress(step: Self.step, total: OnboardingCopy.steps, onBack: onBack),
            title: AccountCopy.stepTitle,
            line: AccountCopy.stepLine,
            footer: {
                ForEach(Array(buttons.enumerated()), id: \.offset) { _, button in
                    switch button {
                    case .continue:
                        PrimaryButton(text: OnboardingCopy.continue, onClick: onContinue).testTag(button.tag)
                    case .apple(let title, let enabled):
                        FilledButton(text: title, fill: .black, ink: .white, onClick: onSignInWithApple) {
                            Image(systemName: "apple.logo")
                                .font(.system(size: 19, weight: .medium))
                                .foregroundStyle(Color.white)
                                .frame(width: 20, height: 20)
                                .accessibilityHidden(true)
                        }
                        .disabled(!enabled)
                        .testTag(button.tag)
                    case .google(let busy, let enabled):
                        GoogleSignInButton(busy: busy, onClick: onSignIn).disabled(!enabled).testTag(button.tag)
                    case .skip:
                        QuietButton(text: OnboardingCopy.skip, onClick: onSkip).frame(maxWidth: .infinity).testTag(button.tag)
                    }
                }
            },
            bodySpacing: 18,
            body: {
                RuleLine(icon: GoogleMark, tile: D.white, bold: AccountCopy.factAccountBold, rest: AccountCopy.factAccount, iconSize: 20)
                RuleLine(icon: DaybreakIcons.Phone, tile: D.greenTint, bold: AccountCopy.factPhoneBold, rest: AccountCopy.factPhone, tint: D.green, iconSize: 20)
                if let signedInLine {
                    KeptText(signedInLine, style: DaybreakType.body, color: D.green, fontWeight: .bold).testTag("account_signed_in")
                }
                if let errorLine {
                    KeptText(errorLine, style: DaybreakType.body, color: D.danger)
                        .testTag("account_error")
                        // Android marks the line a polite live region; VoiceOver is told once, when it shows.
                        .onAppear { AccessibilityNotification.Announcement(errorLine).post() }
                }
            }
        )
        .containerIdentifier("onboarding_account")
    }
}

// MARK: - Step 2: habits (A10)

/// One row of the habits step: a preset, or a habit added with "Add your own".
struct HabitsRow: Equatable {
    /// The preset or added habit the row toggles.
    var template: HabitTemplate
    /// What the row shows: the habit as ticked (a promise may have changed its amount), else `template`.
    var shown: HabitTemplate
    var picked: Bool
    var days: Int?

    var tag: String { "onboarding_habit_\(template.title)" }
    var detail: String { OnboardingCopy.habitDetail(proof: shown.proofType, target: shown.targetValue, unit: shown.unit) }
    /// The how-often chip under a ticked row's detail; none on a row that is not ticked.
    var chip: String? { picked ? OnboardingCopy.cadence(days) : nil }
    var chipTag: String { "onboarding_cadence_\(template.title)" }
    /// What VoiceOver reads on the chip: "Exercise, 4 days a week. Change how often".
    var chipDescription: String { OnboardingCopy.cadenceDescription(title: shown.title, days: days) }
}

/// "What habits will you keep?" (`A10-Onb-Habits`, #205): the presets and any habit added with
/// "Add your own", each toggled by a tap (purple ring and check when picked). A ticked row shows
/// its how-often chip, which opens its promise (#218). Continue needs one every-day habit, and the
/// footer counts daily habits and weekly goals apart. At `HabitLimits.maxHabits` every-day habits
/// the "Add your own" row gives way to `HabitLimits.limitReached`.
struct HabitsStep: View {
    let s: OnboardingState
    let onToggle: (HabitTemplate) -> Void
    let onCadence: (String) -> Void
    let onAddOwn: () -> Void
    let onBack: () -> Void
    let onContinue: () -> Void

    /// The step the progress bar shows.
    static let step = OnboardingStep.habits

    /// The presets, then the habits of the person's own, top to bottom.
    var rows: [HabitsRow] {
        let custom = s.chosen.filter { t in !HabitTemplates.list.contains { $0.title == t.title } }
        return (HabitTemplates.list + custom).map { t in
            let chosen = s.chosen.first { $0.title == t.title }
            return HabitsRow(template: t, shown: chosen ?? t, picked: chosen != nil, days: s.daysOf(t.title))
        }
    }

    /// The line under Continue.
    var count: String { OnboardingCopy.habitsFooter(daily: s.daily.count, weekly: s.weekly.count) }

    /// At ten every-day habits, the line that takes the place of "Add your own".
    var limitLine: String? { s.atLimit ? HabitLimits.limitReached : nil }

    var body: some View {
        StepPage(
            header: .progress(step: Self.step, total: OnboardingCopy.steps, onBack: onBack),
            title: OnboardingCopy.habitsTitle,
            line: OnboardingCopy.habitsLine,
            footer: {
                PrimaryButton(text: OnboardingCopy.continue, onClick: onContinue, enabled: s.canContinue).testTag("onboarding_next")
                KeptText(count, style: DaybreakType.caption, color: D.muted, fontWeight: .semiBold, textAlign: .center)
                    .testTag("onboarding_habit_count")
            },
            body: {
                ForEach(rows, id: \.template.title) { row in
                    PresetRow(row: row, onToggle: { onToggle(row.template) }, onCadence: { onCadence(row.template.title) })
                }
                if let limitLine {
                    KeptText(limitLine, style: DaybreakType.caption, color: D.muted, fontWeight: .semiBold)
                        .testTag("onboarding_habit_limit")
                        .padding(.horizontal, 4).padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    AddOwnRow(onClick: onAddOwn)
                }
            }
        )
        .containerIdentifier("onboarding_habits")
    }
}

/// A preset row (`PromiseCard`): picked is purple pale with a purple ring and check, and the
/// how-often chip under the habit's detail. VoiceOver reads the chip as "Exercise, 4 days a week.
/// Change how often", a button of its own.
private struct PresetRow: View {
    let row: HabitsRow
    let onToggle: () -> Void
    let onCadence: () -> Void

    var body: some View {
        PromiseCard(
            icon: DaybreakIcons.habit(row.shown.iconKey) ?? HabitIcons.of(row.shown.iconKey),
            title: row.shown.title,
            detail: row.detail,
            action: .toggleable(value: row.picked, onValueChange: { _ in onToggle() }),
            tag: row.tag,
            picked: row.picked,
            chip: {
                if let chip = row.chip {
                    CadenceChip(label: chip, tag: row.chipTag, onClick: onCadence, description: row.chipDescription)
                }
            },
            trailing: {
                Circle().fill(row.picked ? D.purple : Color.clear)
                    .overlay { Circle().strokeBorder(row.picked ? D.purple : D.ring, lineWidth: 2) }
                    .overlay { if row.picked { Icon(DaybreakIcons.Check, tint: D.white).frame(width: 15, height: 15) } }
                    .frame(width: 28, height: 28)
            }
        )
    }
}

/// "Add your own" (`DashedAddRow`).
private struct AddOwnRow: View {
    let onClick: () -> Void

    var body: some View {
        DashedAddRow(label: OnboardingCopy.addYourOwn, tag: "onboarding_add_own", onClick: onClick)
    }
}

/// The promise (#218) for a ticked habit's chip or for "Add your own": the same full-screen page as
/// Settings. Done changes the habit (or adds it, ticked) at once; the page closes after Sprig's cheer.
struct OnboardingPromisePage: View {
    let s: OnboardingState
    let onDone: (PromiseDraft) -> Void
    let onClose: () -> Void

    var body: some View {
        if let promise = s.promise {
            PromisePage(
                initial: promise.draft,
                limits: s.promiseLimits,
                onDone: { d, saved in
                    onDone(d)
                    saved()
                },
                onClose: onClose,
                taken: s.promiseTaken
            )
            .containerIdentifier("onboarding_promise")
        }
    }
}

// MARK: - Step 3: lock window (A11)

/// One of the lock window step's two rows: its words, the time it shows, and where − and + take
/// the window (nil where the rule stops it, and the button is off).
struct WindowStepper: Equatable {
    var label: String
    var hint: String
    var value: String
    var tag: String
    var earlier: LockWindowRules.Window?
    var later: LockWindowRules.Window?

    static func from(_ window: LockWindowRules.Window) -> WindowStepper {
        WindowStepper(
            label: OnboardingCopy.lockFrom, hint: OnboardingCopy.lockFromHint, value: OnboardingCopy.time(window.fromMinute), tag: "lock_from",
            earlier: LockWindowRules.canFromEarlier(window) ? LockWindowRules.fromEarlier(window) : nil,
            later: LockWindowRules.canFromLater(window) ? LockWindowRules.fromLater(window) : nil
        )
    }

    static func due(_ window: LockWindowRules.Window) -> WindowStepper {
        WindowStepper(
            label: OnboardingCopy.giveUp, hint: OnboardingCopy.giveUpHint, value: OnboardingCopy.time(window.dueMinute), tag: "give_up",
            earlier: LockWindowRules.canDueEarlier(window) ? LockWindowRules.dueEarlier(window) : nil,
            later: LockWindowRules.canDueLater(window) ? LockWindowRules.dueLater(window) : nil
        )
    }
}

/// "When does the lock run?" (`A11-Onb-Rule`): the 6 am to midnight bar with the locked band, the
/// sentence under it, and two rows with − / + in 30 minute steps (`LockWindowRules`). A button is
/// disabled where its rule stops it.
struct LockWindowStep: View {
    let window: LockWindowRules.Window
    let onChange: (LockWindowRules.Window) -> Void
    let onBack: () -> Void
    let onContinue: () -> Void

    /// The step the progress bar shows.
    static let step = OnboardingStep.lockWindow

    var from: WindowStepper { .from(window) }
    var due: WindowStepper { .due(window) }

    /// The sentence under the bar, with its two times in bold.
    static func sentence(_ window: LockWindowRules.Window) -> AnnotatedString {
        AnnotatedString(OnboardingCopy.ruleSentence(fromMinute: window.fromMinute, dueMinute: window.dueMinute).map { text, bold in
            AnnotatedString.Span(text, fontWeight: bold ? .bold : nil)
        })
    }

    /// Where the locked band starts and how long it is, as shares of the bar.
    static func band(_ window: LockWindowRules.Window) -> (start: Double, length: Double) {
        let l = LockWindowRules.barFraction(window.fromMinute)
        let r = LockWindowRules.barFraction(window.dueMinute)
        return (l, max(r - l, 0))
    }

    var body: some View {
        GeometryReader { geometry in
            // A body row is the page's width less the list's 20pt sides.
            let row = Double(geometry.size.width) - 40
            StepPage(
                header: .progress(step: Self.step, total: OnboardingCopy.steps, onBack: onBack),
                title: OnboardingCopy.ruleTitle,
                line: OnboardingCopy.ruleLine,
                footer: { PrimaryButton(text: OnboardingCopy.continue, onClick: onContinue).testTag("onboarding_next") },
                bodySpacing: 14,
                body: {
                    WindowBar(window: window, width: row)
                    StepperRow(stepper: from, width: row, onChange: onChange)
                    StepperRow(stepper: due, width: row, onChange: onChange)
                }
            )
        }
        .containerIdentifier("onboarding_lock_window")
    }
}

/// The card: a 28pt bar with the night-coloured band, its four labels, and the sentence.
private struct WindowBar: View {
    let window: LockWindowRules.Window
    /// The card's width.
    let width: Double
    @Environment(\.keptFontScale) private var fontScale
    @Environment(\.displayScale) private var displayScale

    static let sidePadding = 16.0
    static let labelBase = DaybreakType.smallLabel.copy(fontWeight: .semiBold)

    /// The four labels keep at least 8pt between them: at a large font on a narrow screen they
    /// step down in size together rather than run into each other. `room` is the row's width.
    /// Widths are counted in whole pixels, as Android measures them.
    static func labelStyle(room: Double, fontScale: Double, displayScale: Double) -> KeptTextStyle {
        let scale = displayScale > 0 ? displayScale : 1
        let base = labelBase
        let roomPx = (room - 8 * Double(OnboardingCopy.barLabels.count - 1)) * scale
        func scaled(_ k: Float) -> KeptTextStyle { base.copy(fontSize: base.fontSize * Double(k), lineHeight: base.lineHeight * Double(k)) }
        func total(_ style: KeptTextStyle) -> Double {
            OnboardingCopy.barLabels.reduce(0) { $0 + (style.width(text: $1, fontScale: fontScale) * scale - 0.001).rounded(.up) }
        }
        // Single precision, as Android steps it.
        var k: Float = 1
        while k > 0.3, total(scaled(k)) > roomPx { k -= 0.05 }
        return scaled(k)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .circular)
        let bar = RoundedRectangle(cornerRadius: 14, style: .circular)
        let inner = max(width - 2 * Self.sidePadding, 0)
        let band = LockWindowStep.band(window)
        let labelStyle = Self.labelStyle(room: inner, fontScale: fontScale, displayScale: displayScale)
        VStack(alignment: .leading, spacing: 10) {
            bar.fill(D.purplePale)
                .frame(height: 28)
                .overlay(alignment: .leading) {
                    bar.fill(Sky.night)
                        .frame(width: inner * band.length, height: 28)
                        .testTag("lock_band")
                        .offset(x: inner * band.start)
                }
                .clipShape(bar)
                .testTag("lock_bar")
            HStack(alignment: .top, spacing: 0) {
                ForEach(Array(OnboardingCopy.barLabels.enumerated()), id: \.offset) { index, label in
                    if index > 0 { Spacer(minLength: 0) }
                    KeptText(label, style: labelStyle, color: D.muted, softWrap: false, maxLines: 1).fixedSize()
                        .testTag("lock_bar_label_\(index)")
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
            KeptText(LockWindowStep.sentence(window), style: DaybreakType.bodySmall.copy(lineHeight: 14 * 1.45), color: D.inkSoft)
                .testTag("lock_sentence")
                .padding(.top, 4)
        }
        .padding(.horizontal, Self.sidePadding).padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(D.white, in: shape)
        .overlay { shape.strokeBorder(D.lineSoft, lineWidth: 1.5).allowsHitTesting(false) }
        .clipShape(shape)
    }
}

/// A row (`A11`): label 16/700 and hint 13/500 on the left, the stepper on the right (48pt tall,
/// purple pale, − and + 48pt wide, the time 16/800 with tabular figures, at least 76pt). When the
/// label's or hint's longest word would not fit beside the stepper (a narrow screen at a large
/// font), the stepper goes under the text instead, so no word is split.
private struct StepperRow: View {
    let stepper: WindowStepper
    /// The row's width.
    let width: Double
    let onChange: (LockWindowRules.Window) -> Void
    @Environment(\.keptFontScale) private var fontScale
    @Environment(\.displayScale) private var displayScale

    static let valueStyle = DaybreakType.rowTitle.copy(fontWeight: .extraBold, fontFeatureSettings: "tnum")
    static let signStyle = KeptTextStyle(fontFamily: DaybreakType.rowTitle.fontFamily, fontSize: 22, lineHeight: 26, fontWeight: .bold)
    static let padding = EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 12)

    /// Side by side only when the whole label fits on one line beside the stepper (and no word
    /// of the hint is wider than that room); otherwise the stepper goes under the text (QA on
    /// PR #147: at 412pt and font 2.0 the label wrapped a word per line beside it). `width` is
    /// the row's; widths are counted in whole pixels, as Android measures them.
    static func sideBySide(_ stepper: WindowStepper, width: Double, fontScale: Double, displayScale: Double) -> Bool {
        let scale = displayScale > 0 ? displayScale : 1
        func measured(_ text: String, _ style: KeptTextStyle) -> Double { (style.width(text: text, fontScale: fontScale) * scale - 0.001).rounded(.up) / scale }
        func widest(_ text: String, _ style: KeptTextStyle) -> Double { text.split(separator: " ", omittingEmptySubsequences: false).map { measured(String($0), style) }.max() ?? 0 }
        let inner = width - padding.leading - padding.trailing
        let stepperW = 48.0 * 2 + max(76, measured(stepper.value, valueStyle) + 8)
        let textW = max(measured(stepper.label, DaybreakType.rowTitle), widest(stepper.hint, DaybreakType.caption))
        return textW + 12 + stepperW <= inner
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .circular)
        Group {
            if Self.sideBySide(stepper, width: width, fontScale: fontScale, displayScale: displayScale) {
                HStack(alignment: .center, spacing: 12) {
                    words.frame(maxWidth: .infinity, alignment: .leading)
                    buttons
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    words
                    buttons
                }
            }
        }
        .padding(Self.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(D.white, in: shape)
        .overlay { shape.strokeBorder(D.lineSoft, lineWidth: 1.5).allowsHitTesting(false) }
        .clipShape(shape)
        .containerIdentifier("stepper_\(stepper.tag)")
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            KeptText(stepper.label, style: DaybreakType.rowTitle, color: D.ink).testTag("\(stepper.tag)_label")
            KeptText(stepper.hint, style: DaybreakType.caption, color: D.muted)
        }
    }

    private var buttons: some View {
        let pill = RoundedRectangle(cornerRadius: 24, style: .circular)
        return HStack(alignment: .center, spacing: 0) {
            StepButton(sign: "\u{2212}", description: "\(stepper.label), earlier", to: stepper.earlier, onChange: onChange, tag: "\(stepper.tag)_earlier")
            KeptText(stepper.value, style: Self.valueStyle, color: D.ink, textAlign: .center, softWrap: false, maxLines: 1)
                .fixedSize()
                .frame(minWidth: 68)
                .testTag("\(stepper.tag)_value")
                .padding(.horizontal, 4)
            StepButton(sign: "+", description: "\(stepper.label), later", to: stepper.later, onChange: onChange, tag: "\(stepper.tag)_later")
        }
        .frame(minHeight: 48)
        .background(D.purplePale, in: pill)
        .clipShape(pill)
        // Never squeezed: beside the words the stepper takes the room it needs first, as on Android.
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityValue(stepper.value)
    }
}

/// − or +: 48pt round, purple, grey and off where its rule stops the window (`to` nil).
private struct StepButton: View {
    let sign: String
    let description: String
    let to: LockWindowRules.Window?
    let onChange: (LockWindowRules.Window) -> Void
    let tag: String

    var body: some View {
        Button(action: { if let to { onChange(to) } }) {
            KeptText(sign, style: StepperRow.signStyle, color: to != nil ? D.purple : D.disabled)
                .frame(minWidth: 48, minHeight: 48)
                .contentShape(Circle())
        }
        .buttonStyle(PressTint(shape: Circle()))
        .disabled(to == nil)
        .accessibilityLabel(description)
        .testTag(tag)
    }
}

// MARK: - Step 4: shutdown time (#164, #218)

/// One of the shutdown step's two sliders: its label, the time shown large over it, where its
/// thumb is, and the time each position stands for.
struct ShutdownSlider {
    var label: String
    var minute: Int
    var index: Int
    var steps: Int
    var labels: [(Double, String)]
    var tag: String
    /// The time at a slider position.
    var at: (Int) -> Int

    /// The large time, which VoiceOver reads as the slider's value: "11:00 pm", "Midnight".
    var time: String { NightCopy.big(minute) }

    static func from(_ night: NightSetting) -> ShutdownSlider {
        ShutdownSlider(
            label: NightCopy.shutdownAt, minute: night.fromMinute, index: NightSliders.fromIndex(night.fromMinute), steps: NightSliders.fromSteps,
            labels: NightSliders.fromLabels, tag: "shutdown_from", at: NightSliders.fromAt
        )
    }

    static func until(_ night: NightSetting) -> ShutdownSlider {
        ShutdownSlider(
            label: NightCopy.phoneBackAt, minute: night.untilMinute, index: NightSliders.untilIndex(night.untilMinute), steps: NightSliders.untilSteps,
            labels: NightSliders.untilLabels, tag: "shutdown_until", at: NightSliders.untilAt
        )
    }
}

/// "Pick a shutdown time" (#218, after the lock window): Sprig's note, then a card with two
/// sliders in 15 minute steps, "Shutdown at" (8 pm to 2 am) and "Phone back at" (5 am to 10 am),
/// each time shown large, and the sentence under them that follows both. Continue turns night
/// lockdown on at those times; "Skip" goes on without it.
struct ShutdownStep: View {
    let night: NightSetting
    let onFrom: (Int) -> Void
    let onUntil: (Int) -> Void
    let onBack: () -> Void
    let onContinue: () -> Void
    let onSkip: () -> Void

    /// The step the progress bar shows.
    static let step = OnboardingStep.shutdown

    var from: ShutdownSlider { .from(night) }
    var until: ShutdownSlider { .until(night) }

    /// The sentence under the sliders, split around the bold times. Android's ends "Phone,
    /// messages and maps still work."; an iPhone keeps only calls open, so the end is its own.
    static func sentence(_ night: NightSetting) -> [(String, Bool)] {
        NightCopy.shutdownSentence(from: night.fromMinute, until: night.untilMinute).dropLast() + [(IPhoneCopy.nightSentenceEnd, false)]
    }

    var body: some View {
        StepPage(
            header: .progress(step: Self.step, total: OnboardingCopy.steps, onBack: onBack),
            title: OnboardingCopy.shutdownTitle,
            line: nil,
            footer: {
                PrimaryButton(text: OnboardingCopy.continue, onClick: onContinue).testTag("onboarding_next")
                QuietButton(text: OnboardingCopy.skip, onClick: onSkip).frame(maxWidth: .infinity).testTag("onboarding_skip")
            },
            bodySpacing: 14,
            body: {
                SprigNote(text: OnboardingCopy.shutdownLine)
                let shape = RoundedRectangle(cornerRadius: 22, style: .circular)
                VStack(alignment: .leading, spacing: 4) {
                    SliderTime(slider: from)
                    slider(from, onFrom)
                    Rectangle().fill(D.line).frame(height: 1.5).frame(maxWidth: .infinity).padding(.vertical, 12)
                    SliderTime(slider: until)
                    slider(until, onUntil)
                    KeptText(boldParts(Self.sentence(night)), style: DaybreakType.bodySmall.copy(lineHeight: 14 * 1.45), color: D.inkSoft)
                        .testTag("shutdown_sentence")
                        .padding(.top, 10)
                }
                .padding(EdgeInsets(top: 18, leading: 18, bottom: 16, trailing: 18))
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(D.white, in: shape)
                .overlay { shape.strokeBorder(D.lineSoft, lineWidth: 1.5).allowsHitTesting(false) }
                .clipShape(shape)
            }
        )
        .containerIdentifier("onboarding_shutdown")
    }

    private func slider(_ slider: ShutdownSlider, _ onPick: @escaping (Int) -> Void) -> some View {
        TimeSlider(
            index: slider.index, steps: slider.steps, label: slider.label, valueText: slider.time, labels: slider.labels,
            onChange: { onPick(slider.at($0)) }, tag: "\(slider.tag)_slider"
        )
    }
}

/// Sprig's note at the top of a step: a small Sprig beside the line, on purple tint.
private struct SprigNote: View {
    let text: String

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .circular)
        HStack(alignment: .center, spacing: 14) {
            Circle().fill(D.purplePale).frame(width: 52, height: 52)
                .overlay { SprigView(form: .sprig, pose: .idle).frame(width: 44, height: 44) }
            KeptText(text, style: DaybreakType.body, color: D.inkSoft)
                .frame(maxWidth: .infinity, alignment: .leading)
                .testTag("shutdown_line")
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(D.purpleTint, in: shape)
        .clipShape(shape)
        .containerIdentifier("shutdown_note")
    }
}

/// A slider's label (13/600 muted) over its time, large (44/800, tabular).
private struct SliderTime: View {
    let slider: ShutdownSlider

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            KeptText(slider.label, style: DaybreakType.caption, color: D.muted, fontWeight: .semiBold)
            KeptText(slider.time, style: BigTimeStyle, color: D.ink).testTag("\(slider.tag)_time")
        }
    }
}

// MARK: - Step 7: how Sprig works (A14)

/// One of "How Sprig works"' rules, or of the sign-in step's facts.
struct Rule {
    var icon: ImageVector
    var tile: Color
    var bold: String
    var rest: String
    /// Nil draws a duotone icon in its own colours.
    var tint: Color?
    var tag: String?

    /// The rule as it reads.
    var text: String { bold + rest }
}

/// "How Sprig works" (`A14-Onb-Ready`): a dawn sky with the header, the title and Sprig (stage 0)
/// waving on the right over the hill; three rules with duotone icons; "Start today", which
/// finishes onboarding. Widths and the crest come from the real screen (`ReadySprig`).
struct ReadyStep: View {
    let saving: Bool
    let hasWeeklyGoal: Bool
    let onBack: () -> Void
    let onStart: () -> Void
    @Environment(\.windowInsets) private var insets
    @Environment(\.keptFontScale) private var fontScale
    @Environment(\.displayScale) private var displayScale

    private enum Part: Hashable, Sendable {
        case title
    }

    /// The step the progress bar shows.
    static let step = OnboardingStep.ready

    /// The rules, top to bottom: the weekly one only with a weekly goal chosen (#205); otherwise
    /// the page is as before.
    static func rules(hasWeeklyGoal: Bool) -> [Rule] {
        var rules = [
            Rule(icon: DaybreakIcons.Growth, tile: D.greenTint, bold: OnboardingCopy.ruleGrowsBold, rest: OnboardingCopy.ruleGrows),
            Rule(icon: DaybreakIcons.Padlock, tile: D.purpleTint, bold: OnboardingCopy.ruleBreaksBold, rest: OnboardingCopy.ruleBreaks),
            Rule(icon: DaybreakIcons.ShieldDuo, tile: D.shieldTile, bold: OnboardingCopy.ruleShieldBold, rest: OnboardingCopy.ruleShield),
        ]
        if hasWeeklyGoal {
            rules.append(Rule(icon: DaybreakIcons.Clock, tile: D.purpleTint, bold: OnboardingCopy.ruleWeeklyBold, rest: OnboardingCopy.ruleWeekly, tint: D.purple, tag: "ready_weekly"))
        }
        return rules
    }

    /// "Start today", or "Starting…" while it saves.
    var buttonText: String { saving ? OnboardingCopy.starting : OnboardingCopy.startToday }

    /// The title's style in a column `width` wide: 34/800, stepped down until no word is split.
    static func titleStyle(width: Double, fontScale: Double) -> KeptTextStyle {
        fitLongestWord(text: OnboardingCopy.readyTitle, style: DaybreakType.pageTitle, width: width, fontScale: fontScale)
    }

    var body: some View {
        let inset = insets.statusBars
        GeometryReader { geometry in
            let screen = Int((Double(geometry.size.width) + 0.001).rounded(.down))
            let widths = ReadySprig.widths(screen)
            let textWidth = Double(widths.textDp)
            let sprig = Double(widths.sprigDp)
            let title = OnboardingCopy.readyTitle
            let titleStyle = Self.titleStyle(width: textWidth, fontScale: fontScale)
            MeasuringHeights {
                KeptText(title, style: titleStyle).frame(width: textWidth, alignment: .leading).measuredHeight(Part.title)
            } content: { (heights: [Part: Double]) in
                // The title's height, measured; a taller title (large font) moves the hill down.
                let grid = PixelGrid(displayScale)
                let titlePx = grid.textPx(height: heights[.title] ?? 0, style: titleStyle, fontScale: fontScale)
                let crest = ReadySprig.crestDp(ReadySprig.textTopDp + grid.dp(titlePx))
                let skyHeight = inset + Double(crest) + Hill.rise
                VStack(alignment: .leading, spacing: 0) {
                    SkyScaffold(
                        sky: Sky.dawn,
                        skyHeight: skyHeight,
                        skyContent: {
                            // Where the hill's crest is, for tests; takes no space and draws nothing.
                            Color.clear.frame(width: 0, height: 0).testTag("ready_crest").offset(y: inset + Double(crest))
                            SprigView(form: .sprig, pose: .wave)
                                .frame(width: sprig, height: sprig)
                                .testTag("ready_sprig")
                                .offset(y: inset + Double(ReadySprig.sprigTopDp(crestDp: crest, sprigDp: widths.sprigDp, screenDp: screen)))
                                .padding(.trailing, Double(ReadySprig.sprigEndDp))
                                .frame(maxWidth: .infinity, alignment: .topTrailing)
                            PageHeaderRow(header: .progress(step: Self.step, total: OnboardingCopy.steps, onBack: onBack))
                                // Bounds only: an identifier here would replace the arrow's and the bar's own.
                                .testBounds("ready_header")
                                .padding(.top, inset)
                            KeptText(title, style: titleStyle, color: D.ink)
                                .frame(width: textWidth, alignment: .leading)
                                .accessibilityAddTraits(.isHeader)
                                .testTag("ready_title")
                                .padding(.top, inset + Double(ReadySprig.textTopDp))
                                .padding(.leading, Double(ReadySprig.textSideDp))
                        }
                    )
                    .frame(height: skyHeight)
                    KeptScroll {
                        VStack(alignment: .leading, spacing: 18) {
                            ForEach(Array(Self.rules(hasWeeklyGoal: hasWeeklyGoal).enumerated()), id: \.offset) { _, rule in
                                RuleLine(rule: rule)
                            }
                        }
                        .padding(EdgeInsets(top: 2, leading: 24, bottom: 16, trailing: 24))
                        .containerIdentifier("ready_rules")
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    StepFooter {
                        PrimaryButton(text: buttonText, onClick: onStart, enabled: !saving).testTag("onboarding_finish")
                    }
                }
            }
        }
        .background(D.cream)
        .containerIdentifier("onboarding_sprig")
    }
}

/// A rule: a 40pt round tile with the duotone icon, then 15/1.4 text with its bold opening in ink.
private struct RuleLine: View {
    let rule: Rule
    var iconSize = 24.0

    init(rule: Rule, iconSize: Double = 24) {
        self.rule = rule
        self.iconSize = iconSize
    }

    init(icon: ImageVector, tile: Color, bold: String, rest: String, tint: Color? = nil, tag: String? = nil, iconSize: Double = 24) {
        self.init(rule: Rule(icon: icon, tile: tile, bold: bold, rest: rest, tint: tint, tag: tag), iconSize: iconSize)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Circle().fill(rule.tile).frame(width: 40, height: 40)
                .overlay { Icon(rule.icon, tint: rule.tint).frame(width: iconSize, height: iconSize) }
            let words = KeptText(
                AnnotatedString([AnnotatedString.Span(rule.bold, fontWeight: .bold, color: D.ink), AnnotatedString.Span(rule.rest)]),
                style: DaybreakType.body, color: D.inkSoft
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            if let tag = rule.tag { words.testTag(tag) } else { words }
        }
    }
}
