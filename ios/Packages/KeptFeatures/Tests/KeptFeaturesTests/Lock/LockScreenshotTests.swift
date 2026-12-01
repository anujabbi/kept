import KeptCore
import SwiftUI
import Testing
@testable import KeptFeatures
@testable import KeptUI

/// The lock screen in Daybreak (`A3-Lock.dc.html`) at 412 × 915, font scale 1.0 and 2.0: the
/// issue's states 0/2, 1/2, 2/2 (open) and 2/10, plus 10/10, each held to its Android golden
/// (`app/src/test/screenshots/lock_*`).
@MainActor
struct LockScreenshotTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let golden: String
        let total: Int
        let done: Int
        var late = 0

        var testDescription: String { golden }
    }

    nonisolated static let cases = [
        Case(golden: "lock_0of2_font1.0", total: 2, done: 0),
        Case(golden: "lock_0of2_font2.0", total: 2, done: 0),
        Case(golden: "lock_1of2_font1.0", total: 2, done: 1),
        Case(golden: "lock_2of2_open_font1.0", total: 2, done: 2),
        Case(golden: "lock_2of2_open_font2.0", total: 2, done: 2),
        Case(golden: "lock_2of10_font1.0", total: 10, done: 2),
        Case(golden: "lock_2of10_font2.0", total: 10, done: 2),
        Case(golden: "lock_2of3_late_font1.0", total: 3, done: 2, late: 1),
        Case(golden: "lock_10of10_open_font1.0", total: 10, done: 10),
    ]

    /// The screen with Android's words in it ("Chrome can wait.", "Open Chrome"), so the layout
    /// can be held to the Android screenshot pixel for pixel. Only "Phone" is then missing.
    static func android(_ state: LockUi) -> LockScreen {
        LockScreen(state: state, actions: LockActions()) { face in
            if face.page == .habits { face.headline = LockCopy.headline(app: "Chrome", open: face.open) }
            if case .open = face.footer { face.footer = .open(LockCopy.openButton("Chrome")) }
        }
    }

    /// What may still be apart once Android's words are in: the edges of the letters, which
    /// Android's renderer and Core Text do not draw alike.
    static func limit(_ golden: String) -> Double { golden.hasSuffix("font2.0") ? 0.045 : 0.03 }

    /// The golden's own size in points.
    static func size(_ golden: String) -> CGSize { golden.contains("_360_") ? CGSize(width: 360, height: 640) : CGSize(width: Shot.width, height: Shot.height) }

    /// Draws `state` twice at the golden's size: with Android's words, held to the golden but for
    /// "Phone"; and as the iPhone screen is, written to `ios_<golden>.png` to be looked at.
    static func check(_ golden: String, _ state: LockUi, limit: Double? = nil) throws {
        let scale: Double = golden.hasSuffix("font2.0") ? 2 : 1
        let size = size(golden)
        let phone = LockShots.phoneButton(width: size.width, height: size.height, fontScale: scale)
        let asAndroid = try LockShots.against(golden, prefix: "android", ignoring: [phone]) { android(state) }
        #expect(asAndroid.share < limit ?? Self.limit(golden), "\(golden): \(asAndroid.share * 100)% of pixels differ from the Android golden")
        // The footer is laid out from the bottom up, whatever the sky does.
        let footer = LockShots.share(asAndroid.golden, asAndroid.mine, ignoring: [phone], rows: (size.height - (scale > 1 ? 120 : 90))..<size.height)
        // On a 360 wide screen at font 2.0 "Break the" is 130.004 wide for a line of 130: Android
        // fits it and breaks before "lock", this breaks before "the".
        let narrowAndLarge = golden.contains("_360_") && scale > 1 && state.mode == .locked
        #expect(footer < (narrowAndLarge ? 0.1 : 0.03), "\(golden): \(footer * 100)% of the footer differs")
        let asIPhone = try LockShots.against(golden, ignoring: [phone]) { LockScreen(state: state, actions: LockActions()) }
        print("SHARE \(golden) android-worded \(asAndroid.share) iphone \(asIPhone.share)")
    }

    @Test(arguments: cases)
    func matchesTheAndroidGolden(_ c: Case) throws {
        try Self.check(c.golden, LockFixtures.state(c.total, c.done, late: c.late))
    }

    @Test func everyStateFits() throws {
        try expectLockFits(width: Shot.width, height: Shot.height)
    }

    /// Android checks every app name it might be given. The iPhone headlines are fixed: none of
    /// them breaks inside a word at font 1.0, 1.3 and 2.0.
    @Test func appNamesNeverBreakInsideAWord() {
        expectHeadlinesWhole(width: Shot.width, height: Shot.height)
    }
}

/// `assertAppNamesWhole` for the headlines the iPhone screen has.
@MainActor
func expectHeadlinesWhole(width: Double, height: Double) {
    #expect(IPhoneCopy.lockedHeadline == "Your apps can wait." && IPhoneCopy.openHeadline == "Apps are open.")
    for f in [1.0, 1.3, 2.0] {
        for (total, done) in [(2, 0), (2, 2)] {
            let g = LockGeometry(LockFixtures.state(total, done), size: CGSize(width: width, height: height), fontScale: f)
            #expect(noWordSplit(g.face.headline, g.frame.headlineStyle, width: g.frame.textWidth, fontScale: f), "\(g.face.headline) at \(f)")
            // The size is only taken down when a word needs it.
            if f == 1 { #expect(g.frame.headlineStyle.fontSize == 38) }
        }
    }
}
