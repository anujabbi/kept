// Port of core/domain/ReviewPrompt.kt.

/// When KEPT asks the App Store for a review (issue #270): after the day-kept celebration is
/// carried on from, and after each Sprig-evolves "Carry on". Each moment asks at most once ever,
/// so a later kept day, or a form reached again after a lost streak, never asks again. Apple
/// decides whether its sheet actually appears; KEPT never looks at the outcome.
public enum ReviewPrompt {
    /// The first kept day's moment (any kept day, until it has asked once).
    public static let keptDay = "kept_day"

    /// A form's moment; none for Sprig, where every streak starts.
    public static func formKey(_ form: SprigForm) -> String? {
        form == .sprig ? nil : "form_\(form)"
    }

    /// What is in front of the user. `lockOrBreak`: the Locked screen or a break covers KEPT, or
    /// KEPT itself is not in front. `overlay`: the celebration or the evolve moment is up.
    public struct Surfaces: Equatable, Sendable {
        public var lockOrBreak: Bool
        public var onboarding: Bool
        public var overlay: Bool

        public init(lockOrBreak: Bool = false, onboarding: Bool = false, overlay: Bool = false) {
            self.lockOrBreak = lockOrBreak
            self.onboarding = onboarding
            self.overlay = overlay
        }
    }

    /// Ask for `moment` now: there is one, it has not asked before, and nothing blocks it.
    public static func shouldAsk(moment: String?, asked: Set<String>, surfaces: Surfaces) -> Bool {
        guard let moment else { return false }
        return !asked.contains(moment) && !surfaces.lockOrBreak && !surfaces.onboarding && !surfaces.overlay
    }
}

/// KEPT's App Store listing, which is what `PlayListing` is on Android (issue #270). "Rate KEPT"
/// opens it on the page that writes a review, the link Apple gives for a rate row. The numeric
/// id is the app's Apple ID in App Store Connect; a build without one has no listing to open.
public enum AppStoreListing {
    /// The write-a-review page for the app with this id, or nil when there is no id.
    public static func reviewUri(_ appId: String?) -> String? {
        guard let id = appId?.filter({ !$0.isWhitespace }), !id.isEmpty, id.allSatisfy(\.isASCIIDigit) else { return nil }
        return "https://apps.apple.com/app/id\(id)?action=write-review"
    }
}

extension Character {
    fileprivate var isASCIIDigit: Bool { isASCII && isNumber }
}
