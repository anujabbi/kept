import Foundation
import KeptAnalytics
import Testing

/// A privacy guard with teeth: no analytics call may say which app (issue #10). Port of
/// `AnalyticsPropertyNamesTest`.
///
/// Every privacy surface KEPT ships — the Settings toggle, the README, the privacy policy, the
/// store's data answers — promises that the apps you open are never sent anywhere. On Android two
/// captures used to break that promise (`lock_shown.blocked_package` and the `package` property on
/// `exception_added`/`exception_removed`), and nothing but a reviewer's eye would have caught the
/// third.
///
/// Android writes property names as literals at each call site, so its test scans every call site.
/// Here the names are the constants in `AnalyticsEvents.swift`, so this test reads that file and
/// fails on a property name that could carry an app, a habit or a goal; and it still scans every
/// Swift source under `ios/` for a literal key written at a call site instead of a constant.
///
/// It is a text scan rather than a runtime assertion on purpose: the leak is in the *source* of a
/// capture, and the one that matters is the one nobody thought to exercise.
struct AnalyticsPropertyNamesTests {

    /// `"package":`, `"blocked_package":`, `"app_bundle_id",` … as a dictionary key, a pair or a
    /// `key:` argument. A bundle identifier is what a package name is on iPhone.
    private let forbiddenKey = #/["'](?:[A-Za-z0-9_]*_)?(?:package|bundle_id|bundle_identifier)["']\s*(?:to\b|,|:|\))/#
        .wordBoundaryKind(.simple)

    /// A line that is part of an `Analytics`/`capture(`/`screen(`/`register(` call.
    ///
    /// `\b` has to be the plain boundary it is in Kotlin. Swift's default one follows Unicode word
    /// breaking, where the dot in `analytics.capture(` does not end a word, and the commonest call
    /// of all would go unseen.
    private let analyticsCall = #/\b(?:capture|screen|register)\s*\(|\bAnalytics\b/#
        .wordBoundaryKind(.simple)

    /// A property name that is, or ends in, a word for the things that never leave the phone:
    /// which app, and what a habit, a goal or an app is called.
    private let forbiddenName = #/(?:[A-Za-z0-9_]*_)?(?:package|bundle_id|bundle_identifier|app|name|title|label)/#

    @Test func noAnalyticsCallSitePassesAPackageNameAsAProperty() throws {
        let named = try propertyNames().filter { $0.wholeMatch(of: forbiddenName) != nil }
        #expect(
            named.isEmpty,
            "A property must never name an app, a habit or a goal. Offending names in AnalyticsEvents.swift: \(named)"
        )

        var offenders: [String] = []
        for file in try mainSources() {
            let text = try String(contentsOf: file, encoding: .utf8)
            if !text.contains(analyticsCall) { continue }
            // A capture can span several lines, so look at a window around each analytics call
            // rather than only the line the key sits on.
            let lines = text.components(separatedBy: .newlines)
            for (i, line) in lines.enumerated() where line.contains(analyticsCall) {
                let window = lines[i..<min(lines.count, i + Self.windowLines)].joined(separator: "\n")
                if let match = window.firstMatch(of: forbiddenKey) {
                    let key = match.output.trimmingCharacters(in: .whitespaces)
                    offenders.append("\(file.path):\(i + 1): \(key) near `\(line.trimmingCharacters(in: .whitespaces))`")
                }
            }
        }
        #expect(
            offenders.isEmpty,
            "Analytics must never carry a package name. Offending call sites:\n\(offenders.joined(separator: "\n"))"
        )
    }

    @Test func theScanActuallyReadsTheAppSource() throws {
        // Guards the guard: a wrong directory would make the test above pass vacuously.
        let files = try mainSources()
        #expect(
            files.contains { !$0.path.contains("/Packages/KeptAnalytics/") },
            "no Swift sources found outside this package"
        )
        #expect(
            files.contains { $0.lastPathComponent == "Analytics.swift" },
            "the analytics wrapper itself was not scanned"
        )

        let names = try propertyNames()
        #expect(names.count >= 24, "the property names were not read from AnalyticsEvents.swift")
        #expect(names.contains(AnalyticsProperties.appVersion))
        #expect(names.contains(AnalyticsProperties.onboardingStep))
    }

    @Test func thePatternCatchesTheLeaksThisTestWasWrittenFor() {
        let samples = [
            // The Android leaks, as they were written there.
            #"analytics.capture("lock_shown", mapOf("blocked_package" to fg))"#,
            #"analytics.capture("exception_added", mapOf("package" to app.packageName))"#,
            #"analytics.capture("x", mapOf("target_package" to pkg))"#,
            // The same leaks as Swift would write them.
            #"analytics.capture(event: "lock_shown", properties: ["blocked_package": fg])"#,
            #"analytics.capture(event: "exception_added", properties: ["bundle_id": app.bundleIdentifier])"#,
            #"analytics.register(key: "app_bundle_identifier", value: id)"#,
        ]
        for sample in samples {
            #expect(sample.contains(forbiddenKey), "\(sample)")
        }
        // Guards the guard: the calls the scan looks around are found where they are written.
        #expect(#"        analytics.capture(event: AnalyticsEvents.lockShown, properties: ["#.contains(analyticsCall))
        #expect(#"    fun reportLockScreenViewed() = analytics.screen(Screens.LOCK)"#.contains(analyticsCall))
        #expect(#"        analytics.register(key: AnalyticsProperties.streak, value: streak)"#.contains(analyticsCall))
        #expect(#"    private let analytics: any Analytics"#.contains(analyticsCall))
        #expect(!#"import KeptAnalytics"#.contains(analyticsCall))
        // `packageName` as a *value*, and a local named package, are not property keys.
        #expect(!#"capture("lock_shown", mapOf("minutes_to_due" to n))"#.contains(forbiddenKey))
        #expect(!#"capture(event: "lock_shown", properties: ["minutes_to_due": n])"#.contains(forbiddenKey))

        for name in ["package", "blocked_package", "bundle_id", "app", "blocked_app", "app_name", "habit_title", "label"] {
            #expect(name.wholeMatch(of: forbiddenName) != nil, "\(name)")
        }
        // A word for one of those things is only a leak at the end of the name.
        for name in ["app_version", "habit_count", "proof_type", "kind"] {
            #expect(name.wholeMatch(of: forbiddenName) == nil, "\(name)")
        }
    }

    /// The value of every constant in `AnalyticsProperties`, read from the source.
    private func propertyNames() throws -> [String] {
        let file = try iosRoot().appendingPathComponent("Packages/KeptAnalytics/Sources/KeptAnalytics/AnalyticsEvents.swift")
        let text = try String(contentsOf: file, encoding: .utf8)
        guard let start = text.range(of: "public enum AnalyticsProperties {"),
              let end = text.range(of: "\n}\n", range: start.upperBound..<text.endIndex)
        else {
            throw ScanError(message: "cannot find AnalyticsProperties in \(file.path)")
        }
        let block = text[start.upperBound..<end.lowerBound]
        let names = block.matches(of: #/static let \w+ = "([^"]*)"/#).map { String($0.output.1) }
        // A constant declared in some other shape would be one this test never looked at.
        guard names.count == block.matches(of: #/static let /#).count else {
            throw ScanError(message: "a constant in AnalyticsProperties is not a plain string literal")
        }
        return names
    }

    /// Every Swift source of the app and its packages. Tests are left out, as on Android: this
    /// file spells out the leaks it is looking for.
    private func mainSources() throws -> [URL] {
        let root = try iosRoot()
        guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey]) else {
            throw ScanError(message: "cannot read \(root.path)")
        }
        var files: [URL] = []
        for case let url as URL in walker {
            let name = url.lastPathComponent
            if try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true {
                // Build output and checked-out dependencies are not KEPT's source.
                if name.hasPrefix(".") || name.hasSuffix("Tests") || Self.buildFolders.contains(name) {
                    walker.skipDescendants()
                }
            } else if url.pathExtension == "swift" {
                files.append(url)
            }
        }
        return files
    }

    /// The repo's `ios` folder: this file is `ios/Packages/KeptAnalytics/Tests/KeptAnalyticsTests/`
    /// deep in it.
    private func iosRoot() throws -> URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 {
            url.deleteLastPathComponent()
        }
        guard FileManager.default.fileExists(atPath: url.appendingPathComponent("Packages/KeptAnalytics/Package.swift").path) else {
            throw ScanError(message: "cannot find the ios folder from \(#filePath)")
        }
        return url
    }

    private struct ScanError: Error {
        let message: String
    }

    private static let windowLines = 8
    private static let buildFolders: Set<String> = ["DerivedData", "Generated", "build"]
}
