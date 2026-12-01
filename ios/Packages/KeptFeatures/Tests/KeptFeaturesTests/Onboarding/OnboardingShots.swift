// Port of feature/onboarding/OnboardingShots.kt.

import CoreGraphics
import KeptCore
import KeptData
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

enum OnboardingFixtures {
    /// Step 2 as it opens: Exercise and Read picked.
    static let habits = OnboardingState(step: OnboardingStep.habits)

    /// Ten every-day habits: every preset but Exercise (4 days a week) and six of their own.
    static let habitsAtLimit = OnboardingState(
        step: OnboardingStep.habits,
        chosen: HabitTemplates.list + (1...6).map { HabitTemplate(title: "Own habit \($0)", iconKey: "star", proofType: .manual, targetValue: 5, unit: "min") }
    )

    static let window = LockWindowRules.Window(fromMinute: 7 * 60, dueMinute: 21 * 60)

    /// Exercise's promise as its chip opens it: "I will exercise for 30 minutes, 4 days a week."
    static let promise = OnboardingFlow.openPromise(s: habits, title: "Exercise")

    /// The iPhone's permissions state with the required one missing: Screen Time off, notifications on.
    static let oneRequiredMissing: @Sendable (PermissionKind) -> Bool = { $0 == .notifications }
    static let allGranted: @Sendable (PermissionKind) -> Bool = { _ in true }
    /// Every card, the camera's included, as with a photo habit picked.
    static let onboardingKinds: [PermissionKind] = [.screenTime, .notifications, .camera]

    /// The first two apps of the Android fixture, the two that stay open.
    static let exceptions = ["Spotify", "Google Classroom"]
}

/// Every screen the issue lists, by golden name. The Android list ends with the exceptions and
/// permissions bodies in settings mode; here those two are drawn with Settings (`settingsScreens`).
/// The exceptions and permissions steps are the iPhone's pages: two picked apps as the app would
/// list them, and the iPhone's three cards.
@MainActor let onboardingScreens: [(String, AnyView)] = [
    ("welcome", AnyView(WelcomeStep(onStart: {}))),
    ("habits", AnyView(HabitsStep(s: OnboardingFixtures.habits, onToggle: { _ in }, onCadence: { _ in }, onAddOwn: {}, onBack: {}, onContinue: {}))),
    ("habits_limit", AnyView(HabitsStep(s: OnboardingFixtures.habitsAtLimit, onToggle: { _ in }, onCadence: { _ in }, onAddOwn: {}, onBack: {}, onContinue: {}))),
    ("promise", AnyView(OnboardingPromisePage(s: OnboardingFixtures.promise, onDone: { _ in }, onClose: {}))),
    ("shutdown", AnyView(ShutdownStep(night: NightSetting(enabled: true), onFrom: { _ in }, onUntil: { _ in }, onBack: {}, onContinue: {}, onSkip: {}))),
    ("lock_window", AnyView(LockWindowStep(window: OnboardingFixtures.window, onChange: { _ in }, onBack: {}, onContinue: {}))),
    ("exceptions", AnyView(ExceptionsContent(mode: .onboarding, count: 2, rows: SampleExceptions(names: OnboardingFixtures.exceptions), onChoose: {}, onBack: {}, onContinue: {}))),
    ("permissions_missing", AnyView(permissions(OnboardingFixtures.oneRequiredMissing))),
    ("permissions_all", AnyView(permissions(OnboardingFixtures.allGranted))),
    ("account", AnyView(AccountStep(signIn: .idle, signedInAs: nil, onSignIn: {}, onBack: {}, onContinue: {}, onSkip: {}))),
    ("account_error", AnyView(AccountStep(signIn: SignInUi.failed(cancelled: false, offline: true), signedInAs: nil, onSignIn: {}, onBack: {}, onContinue: {}, onSkip: {}))),
    ("ready", AnyView(ReadyStep(saving: false, hasWeeklyGoal: false, onBack: {}, onStart: {}))),
    ("ready_weekly", AnyView(ReadyStep(saving: false, hasWeeklyGoal: true, onBack: {}, onStart: {}))),
]

@MainActor private func permissions(_ granted: @escaping (PermissionKind) -> Bool) -> some View {
    PermissionsContent(mode: .onboarding, kinds: OnboardingFixtures.onboardingKinds, granted: granted, onGrant: { _ in }, onBack: {}, onContinue: {})
}

/// Renders and fit checks of onboarding for one screen size; `prefix` names it in the golden.
@MainActor
struct OnboardingShots {
    let prefix: String
    let screen: Screen

    static let wide = OnboardingShots(prefix: "", screen: .phone)
    static let narrow = OnboardingShots(prefix: "_360", screen: .narrow)

    func golden(_ name: String, _ fontScale: Double) -> String { "onboarding\(prefix)_\(name)_font\(fontScale)" }

    private func view(_ name: String) -> AnyView {
        guard let screen = onboardingScreens.first(where: { $0.0 == name }) else { fatalError(name) }
        return screen.1
    }

    /// Draws the screen at the golden's size, writes `<golden>.png` and `<golden>_diff.png` to the
    /// render folder (and, with `KEPT_RENDER_DIR` set, `cmp_<golden>.png`: the golden, this
    /// package's drawing and where they differ, side by side), and holds the share of pixels apart
    /// under `limit`.
    func shot(_ name: String, _ fontScale: Double, limit: Double, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let golden = golden(name, fontScale)
        let result = try PageGolden.compare(golden, fontScale: fontScale) { view(name) }
        // The side-by-side picture is for someone looking: only when they said where to put it.
        if ProcessInfo.processInfo.environment["KEPT_RENDER_DIR"]?.isEmpty == false,
           let theirs = result.theirs.image, let ours = result.ours.image,
           let map = PageGolden.load(Render.directory.appendingPathComponent("\(golden)_diff.png")),
           let row = Self.sideBySide([theirs, ours, map]) {
            PageGolden.write(row, Render.directory.appendingPathComponent("cmp_\(golden).png"))
        }
        #expect(result.share < limit, "\(golden): \(result.share * 100)% of pixels apart", sourceLocation: sourceLocation)
    }

    /// The pictures in a row, each 420 pixels wide, on white.
    private static func sideBySide(_ images: [CGImage]) -> CGImage? {
        guard let first = images.first else { return nil }
        let width = 420
        let height = width * first.height / first.width
        let gap = 12
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: images.count * (width + gap) - gap, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        context.interpolationQuality = .high
        for (index, image) in images.enumerated() {
            context.draw(image, in: CGRect(x: index * (width + gap), y: 0, width: width, height: height))
        }
        return context.makeImage()
    }

    // MARK: - Fit checks

    private var width: Double { screen.widthPoints }
    private var height: Double { screen.heightPoints }

    /// Sprig tagged `sprigTag` stands behind the hill whose crest is tagged `crestTag`.
    private func assertBehindHill(_ at: String, _ tags: Tags, _ sprigTag: String, _ crestTag: String) throws {
        let sprig = try tags.frame(sprigTag)
        let crest = try tags.top(crestTag)
        for x in [sprig.minX, sprig.maxX] {
            let hill = HillEdge.topDp(crestDp: crest, screenDp: width, x: x)
            #expect(sprig.maxY >= hill + 1, "\(at): Sprig's bottom \(sprig.maxY) is not behind the hill (\(hill)) at x=\(x)")
        }
        #expect(sprig.minY < crest, "\(at): Sprig's top \(sprig.minY) is under the crest \(crest)")
    }

    private func assertClear(_ at: String, _ sprig: CGRect, _ others: [(String, CGRect)]) {
        for (tag, frame) in others {
            #expect(!sprig.intersects(frame), "\(at): Sprig \(sprig) overlaps \(tag) \(frame)")
        }
    }

    private func assertOnScreen(_ at: String, _ tags: Tags, _ tag: String) throws {
        let b = try tags.frame(tag)
        #expect(b.maxY <= height + 0.5 && b.minY >= 0, "\(at): \(tag) (\(b)) runs off the bottom (\(height))")
    }

    /// A footer button that carries no tag bounds (the Settings bodies' Continue, the promise's
    /// Done): found in a drawing at one pixel to the point as the lowest run of its fill colour
    /// 40pt in from the left, which is inside the pill's round end and before its words, and held
    /// to be whole (a 56pt pill is 53pt tall there, less its two blended edges) and on screen.
    private func assertPillOnScreen(_ at: String, _ what: String, _ pixels: Pixels, fill: UInt32) {
        let x = Int(40 * pixels.scale)
        var bottom: Int?
        var top: Int?
        for y in stride(from: pixels.height - 1, through: 0, by: -1) {
            let match = pixels.argb(x: x, y: y) == fill
            if bottom == nil, match { bottom = y }
            if bottom != nil, !match {
                top = y + 1
                break
            }
        }
        guard let top, let bottom else {
            Issue.record("\(at): \(what) is not on screen")
            return
        }
        let tall = Double(bottom - top + 1) / pixels.scale
        #expect(tall >= 50, "\(at): \(what) is cut off (\(tall)pt of it shows)")
        #expect(Double(bottom + 1) / pixels.scale <= height - 20, "\(at): \(what) runs off the bottom")
    }

    /// The titles of the pages built on `StepPage`, by screen name.
    private static let pageTitles: [String: String] = [
        "habits": OnboardingCopy.habitsTitle, "habits_limit": OnboardingCopy.habitsTitle, "shutdown": OnboardingCopy.shutdownTitle,
        "lock_window": OnboardingCopy.ruleTitle, "exceptions": OnboardingCopy.exceptionsTitle,
        "permissions_missing": OnboardingCopy.permissionsTitle, "permissions_all": OnboardingCopy.permissionsTitle,
        "account": AccountCopy.stepTitle, "account_error": AccountCopy.stepTitle,
    ]

    private func oneLine(_ text: String, _ style: KeptTextStyle, _ fontScale: Double) -> Double {
        Double(style.measure(text: text, width: nil, fontScale: fontScale).height)
    }

    /// At font 1.0, 1.3 and 2.0: headlines never split inside a word; on Welcome and step 7 Sprig
    /// touches no text and its lower body is behind the hill; the welcome text ends above the
    /// crest; each step's footer button is on screen, not under the bottom edge.
    ///
    /// The Android check reads every node from the running screen. Here a view of this folder
    /// reports where it is laid out (`testTag`); what `KeptUI` and the Settings bodies draw carries
    /// no bounds, so the page title is checked from its words and width, the progress bar from the
    /// header row it sits in, and the Settings bodies' Continue and the promise's Done in the drawing.
    func everyStateFits() async throws {
        for f in [1.0, 1.3, 2.0] {
            for (name, view) in onboardingScreens {
                // Lets a test that is waiting for its store take a turn between two layouts.
                await Task.yield()
                let at = "\(name)\(prefix) at font \(f)"
                let tags = Tags.layout(fontScale: f, screen: screen) { view }
                switch name {
                case "welcome":
                    let textWidth = width - 2 * Double(WelcomeLayout.textSideDp)
                    assertNoWordSplit(OnboardingCopy.welcomeHeadline, style: WelcomeStep.headlineStyle(width: textWidth, fontScale: f), width: textWidth, fontScale: f, at)
                    let others = try ["welcome_headline", "welcome_line", "welcome_start", "welcome_caption"].map { ($0, try tags.frame($0)) }
                    assertClear(at, try tags.frame("welcome_sprig"), others)
                    try assertBehindHill(at, tags, "welcome_sprig", "welcome_crest")
                    let crest = try tags.top("welcome_crest")
                    #expect(try tags.bottom("welcome_line") <= crest, "\(at): the line runs into the hill")
                    #expect(try tags.top("welcome_start") > crest, "\(at): the button is above the hill's crest")
                case "ready":
                    let textWidth = Double(ReadySprig.widths(Int(width)).textDp)
                    assertNoWordSplit(OnboardingCopy.readyTitle, style: ReadyStep.titleStyle(width: textWidth, fontScale: f), width: textWidth, fontScale: f, at)
                    // The progress bar: after the 48pt arrow and 10pt, to 20pt from the right, 6pt tall in the row's middle.
                    let header = try tags.frame("ready_header")
                    let progress = CGRect(x: header.minX + 68, y: header.minY + 22 + 21, width: header.width - 88, height: 6)
                    assertClear(at, try tags.frame("ready_sprig"), [("ready_title", try tags.frame("ready_title")), ("step_progress", progress)])
                    try assertBehindHill(at, tags, "ready_sprig", "ready_crest")
                    #expect(try tags.bottom("ready_title") <= (try tags.top("ready_crest")), "\(at): the title runs into the hill")
                    try assertOnScreen(at, tags, "onboarding_finish")
                case "promise":
                    assertPillOnScreen(at, "promise_done", try sketch(view, fontScale: f, width: width, height: height), fill: 0xFF1E_1B3C)
                case "ready_weekly":
                    try assertOnScreen(at, tags, "onboarding_finish")
                default:
                    let title = try #require(Self.pageTitles[name])
                    // As `StepPage` sets it: 24pt each side, stepped down until no word is split.
                    let titleStyle = fitLongestWord(text: title, style: DaybreakType.pageTitle, width: width - 48, fontScale: f)
                    assertNoWordSplit(title, style: titleStyle, width: width - 48, fontScale: f, at)
                    if name.hasPrefix("account") {
                        try assertOnScreen(at, tags, "account_sign_in")
                        try assertOnScreen(at, tags, "account_sign_in_apple")
                    } else if name == "exceptions" || name.hasPrefix("permissions") {
                        // "Continue" is ink; "Continue without the lock" is the muted fill.
                        let fill: UInt32 = name == "permissions_missing" ? 0xFF5C_5878 : 0xFF1E_1B3C
                        assertPillOnScreen(at, "onboarding_next", try sketch(view, fontScale: f, width: width, height: height), fill: fill)
                    } else {
                        try assertOnScreen(at, tags, "onboarding_next")
                    }
                    if name.hasPrefix("shutdown") || name.hasPrefix("account") { try assertOnScreen(at, tags, "onboarding_skip") }
                }
                if name == "shutdown" {
                    for (tag, minute) in [("shutdown_from_time", NightSetting().fromMinute), ("shutdown_until_time", NightSetting().untilMinute)] {
                        let frame = try tags.frame(tag)
                        #expect(Double(frame.height) <= oneLine(NightCopy.big(minute), BigTimeStyle, f) + 0.5, "\(at): \(tag) wraps")
                    }
                }
                if name == "lock_window" {
                    let labels = try (0..<OnboardingCopy.barLabels.count).map { try tags.frame("lock_bar_label_\($0)") }
                    #expect(labels.count == 4, "\(at): four bar labels")
                    for (a, b) in zip(labels, labels.dropFirst()) {
                        #expect(b.minX - a.maxX >= 7.5, "\(at): bar labels touch (\(a), \(b))")
                    }
                    for (row, label) in [("lock_from", OnboardingCopy.lockFrom), ("give_up", OnboardingCopy.giveUp)] {
                        let frame = try tags.frame("\(row)_label")
                        #expect(Double(frame.height) <= oneLine(label, DaybreakType.rowTitle, f) + 0.5, "\(at): the \(row) label wraps beside its stepper")
                    }
                    let valueStyle = DaybreakType.rowTitle.copy(fontWeight: .extraBold, fontFeatureSettings: "tnum")
                    for (tag, value) in [("lock_from_value", OnboardingCopy.time(OnboardingFixtures.window.fromMinute)), ("give_up_value", OnboardingCopy.time(OnboardingFixtures.window.dueMinute))] {
                        let frame = try tags.frame(tag)
                        #expect(Double(frame.height) <= oneLine(value, valueStyle, f) + 0.5, "\(at): \(tag) wraps")
                        #expect(valueStyle.width(text: value, fontScale: f) <= Double(frame.width) + 0.5, "\(at): \(tag) is cut off")
                    }
                }
            }
        }
    }
}
